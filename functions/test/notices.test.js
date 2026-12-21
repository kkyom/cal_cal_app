const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const { validateNotices, toDocument, reviewUpload } = require("../../tool/notices/notices-lib.js");

const TOOL_DIR = path.join(__dirname, "..", "..", "tool", "notices");

const base = {
  id: "2026-12-19-meal-icons",
  publishedAt: "2026-12-19T09:00:00+09:00",
  visible: true,
  title: "식사 아이콘이 새로워졌어요",
  body: "홈 식단 기록의 아이콘을 더 크고 또렷하게 바꿨어요.",
};

test("저장소의 notices.json 은 규칙에 맞는다", () => {
  const notices = JSON.parse(fs.readFileSync(path.join(TOOL_DIR, "notices.json"), "utf8"));
  assert.deepEqual(validateNotices(notices), []);
});

test("맞는 글은 통과한다", () => {
  assert.deepEqual(validateNotices([base]), []);
  assert.deepEqual(
    validateNotices([{ ...base, linkLabel: "구독 살펴보기", link: "app:paywall" }]),
    [],
  );
  assert.deepEqual(
    validateNotices([{ ...base, linkLabel: "자세히 보기", link: "https://example.com/a" }]),
    [],
  );
});

test("틀린 칸을 문장으로 알려 준다", () => {
  const bad = (over) => validateNotices([{ ...base, ...over }]);
  assert.match(bad({ id: "공지" })[0], /id/);
  assert.match(bad({ publishedAt: "2026-12-19" })[0], /publishedAt/);
  assert.match(bad({ publishedAt: "2026-12-19T09:00:00" })[0], /시간대/);
  assert.match(bad({ visible: "true" })[0], /visible/);
  assert.match(bad({ title: "  " })[0], /title/);
  assert.match(bad({ title: "가".repeat(41) })[0], /40자/);
  assert.match(bad({ body: "AI가 분석해요." })[0], /AI/);
  assert.match(bad({ pinned: true })[0], /모르는 칸/);
  assert.match(bad({ link: "app:paywall" })[0], /둘 다/);
  assert.match(bad({ linkLabel: "보기", link: "http://example.com" })[0], /link/);
  assert.match(bad({ linkLabel: "보기", link: "app:store" })[0], /link/);
});

test("id 가 겹치면 알린다", () => {
  assert.match(validateNotices([base, base])[0], /겹쳐요/);
});

test("보이는 글끼리 게시 시각이 같으면 알린다", () => {
  const other = { ...base, id: "2026-12-19-second" };
  assert.match(validateNotices([base, other])[0], /시각을 다르게/);
  // 시간대 표기가 달라도 같은 순간이면 잡는다.
  assert.match(
    validateNotices([base, { ...other, publishedAt: "2026-12-19T00:00:00Z" }])[0],
    /시각을 다르게/,
  );
  assert.deepEqual(validateNotices([base, { ...other, visible: false }]), []);
});

test("버튼 문구의 AI 도 잡는다", () => {
  assert.match(
    validateNotices([{ ...base, linkLabel: "AI 보기", link: "app:paywall" }])[0],
    /linkLabel/,
  );
});

test("올리기 전에 서버와 견주어 알린다", () => {
  const at = Date.parse(base.publishedAt);
  const now = new Date(at + 60_000);
  const none = new Map();
  assert.deepEqual(reviewUpload([base], none, now), { errors: [], warnings: [] });
  // 보이는 글의 시각이 지금보다 뒤면 막는다. 숨긴 글은 괜찮다.
  assert.equal(reviewUpload([base], none, new Date(at - 1)).errors.length, 1);
  assert.equal(reviewUpload([{ ...base, visible: false }], none, new Date(at - 1)).errors.length, 0);
  // 숨겼다가 보이게 하는 글이 서버의 새 글보다 이르면 주의를 준다.
  const server = new Map([
    [base.id, { visible: false, publishedAtMs: at }],
    ["newer", { visible: true, publishedAtMs: at + 1000 }],
  ]);
  assert.equal(reviewUpload([base], server, now).warnings.length, 1);
  // 이미 보이던 글을 고치는 것은 주의 대상이 아니다.
  server.set(base.id, { visible: true, publishedAtMs: at });
  assert.equal(reviewUpload([base], server, now).warnings.length, 0);
});

test("문서 값은 앱이 읽는 칸 이름과 종류를 쓴다", () => {
  const doc = toDocument({ ...base, linkLabel: "약관 보기", link: "app:terms" });
  assert.equal(doc.type, "app");
  assert.equal(doc.visible, true);
  assert.equal(doc.publishedAt.toISOString(), "2026-12-19T00:00:00.000Z");
  assert.equal(doc.link, "app:terms");
  assert.equal("linkLabel" in toDocument(base), false);
});

test("앱 안 화면 이름은 앱 코드와 같다", () => {
  const dart = fs.readFileSync(path.join(__dirname, "..", "..", "lib", "notice.dart"), "utf8");
  const block = dart.match(/enum NoticeAppTarget \{([\s\S]*?);/)[1];
  const keys = [...block.matchAll(/\('([a-z]+)'\)/g)].map((m) => m[1]);
  const { APP_TARGETS } = require("../../tool/notices/notices-lib.js");
  assert.deepEqual(keys, APP_TARGETS);
});
