/**
 * 공지 파일(notices.json) 검사와 Firestore 문서 모양.
 *
 * upload.js 가 올리기 전에 부르고, functions/test/notices.test.js 가 CI 에서
 * 저장소의 notices.json 을 같은 규칙으로 검사한다. 앱이 읽는 쪽은
 * lib/notice.dart 의 Notice.fromMap 이다. 칸 이름을 바꾸면 둘을 같이 고친다.
 */

/** 앱이 여는 앱 안 화면. lib/notice.dart 의 NoticeAppTarget 과 같아야 한다. */
const APP_TARGETS = ["paywall", "terms", "privacy"];

const MAX_TITLE = 40;
const MAX_BODY = 1000;
const MAX_LINK_LABEL = 20;

const KEYS = ["id", "publishedAt", "visible", "title", "body", "linkLabel", "link"];
const ID_PATTERN = /^[a-z0-9][a-z0-9-]{2,59}$/;
// 시간대가 붙은 ISO 시각만 받는다. 시간대가 없으면 올리는 컴퓨터에 따라 달라진다.
const TIME_PATTERN = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$/;

function isLinkOk(link) {
  if (link.startsWith("app:")) return APP_TARGETS.includes(link.slice(4));
  try {
    const url = new URL(link);
    return url.protocol === "https:" && url.hostname.length > 0;
  } catch (_) {
    return false;
  }
}

/**
 * 공지 목록을 검사한다. 문제를 사람이 읽을 문장으로 모아 돌려준다(없으면 빈 배열).
 */
function validateNotices(notices) {
  const errors = [];
  if (!Array.isArray(notices)) return ["맨 바깥은 배열이어야 해요."];
  const seen = new Set();
  const visibleTimes = new Map();
  notices.forEach((n, i) => {
    const where = `${i + 1}번째 글${n && n.id ? ` (${n.id})` : ""}`;
    const err = (msg) => errors.push(`${where}: ${msg}`);
    if (n === null || typeof n !== "object" || Array.isArray(n)) {
      return err("객체가 아니에요.");
    }
    for (const key of Object.keys(n)) {
      if (!KEYS.includes(key)) err(`모르는 칸 "${key}". 쓸 수 있는 칸: ${KEYS.join(", ")}`);
    }
    if (typeof n.id !== "string" || !ID_PATTERN.test(n.id)) {
      err("id 는 영어 소문자·숫자·하이픈 3~60자예요. 예: 2026-12-19-meal-icons");
    } else if (seen.has(n.id)) {
      err("id 가 다른 글과 겹쳐요.");
    } else {
      seen.add(n.id);
    }
    if (typeof n.publishedAt !== "string" || !TIME_PATTERN.test(n.publishedAt) ||
        Number.isNaN(Date.parse(n.publishedAt))) {
      err('publishedAt 은 시간대가 붙은 시각이에요. 예: "2026-12-19T09:00:00+09:00"');
    }
    else if (n.visible === true) {
      // 앱은 "마지막으로 본 시각보다 뒤"인 글만 새 글로 알린다. 시각이 같은 글이
      // 둘이면 하나를 본 사람에게 다른 하나가 알려지지 않는다.
      const at = Date.parse(n.publishedAt);
      if (visibleTimes.has(at)) {
        err(`publishedAt 이 ${visibleTimes.get(at)} 과 같아요. 보이는 글끼리는 시각을 다르게 써요.`);
      } else {
        visibleTimes.set(at, n.id);
      }
    }
    if (typeof n.visible !== "boolean") err("visible 은 true 또는 false 예요.");
    for (const [key, max] of [["title", MAX_TITLE], ["body", MAX_BODY]]) {
      const v = n[key];
      if (typeof v !== "string" || v.trim().length === 0) {
        err(`${key} 가 비어 있어요.`);
      } else {
        if (v !== v.trim()) err(`${key} 앞뒤에 빈칸이 있어요.`);
        if ([...v].length > max) err(`${key} 는 ${max}자까지예요(지금 ${[...v].length}자).`);
        // 화면 문구 규칙(docs/DESIGN_RULES.md 8절): "AI"라는 말을 쓰지 않는다.
        if (/(^|[^A-Za-z])AI([^A-Za-z]|$)/.test(v)) err(`${key} 에 "AI"가 들어 있어요.`);
      }
    }
    const hasLabel = n.linkLabel !== undefined;
    const hasLink = n.link !== undefined;
    if (hasLabel !== hasLink) {
      err("linkLabel 과 link 는 둘 다 쓰거나 둘 다 빼요.");
    } else if (hasLink) {
      if (typeof n.linkLabel !== "string" || n.linkLabel.trim().length === 0 ||
          [...n.linkLabel].length > MAX_LINK_LABEL) {
        err(`linkLabel 은 1~${MAX_LINK_LABEL}자예요.`);
      }
      if (typeof n.linkLabel === "string" && /(^|[^A-Za-z])AI([^A-Za-z]|$)/.test(n.linkLabel)) {
        err('linkLabel 에 "AI"가 들어 있어요.');
      }
      if (typeof n.link !== "string" || !isLinkOk(n.link)) {
        err(`link 는 https:// 주소이거나 ${APP_TARGETS.map((t) => `app:${t}`).join(", ")} 중 하나예요.`);
      }
    }
  });
  return errors;
}

/**
 * 글 하나를 Firestore 문서 값으로 바꾼다. publishedAt 은 Date 로 넘기고,
 * 쓰는 쪽(Admin SDK)이 Timestamp 로 저장한다.
 */
function toDocument(notice) {
  const doc = {
    type: "app",
    title: notice.title,
    body: notice.body,
    publishedAt: new Date(notice.publishedAt),
    visible: notice.visible,
  };
  if (notice.link !== undefined) {
    doc.linkLabel = notice.linkLabel;
    doc.link = notice.link;
  }
  return doc;
}

/**
 * 올리기 전에 서버 상태와 견주어 알릴 것을 문장으로 돌려준다.
 *
 * - errors: 올리면 안 되는 것. 보이는 글의 게시 시각이 [now] 보다 뒤면 앱이 그
 *   시각을 "마지막으로 본 시각"으로 남겨, 그때까지 올라오는 글이 알려지지 않는다.
 * - warnings: 올릴 수는 있지만 뜻과 다를 수 있는 것. 새로 보이게 되는 글이
 *   서버의 보이는 글보다 이르면 이미 더 새 글을 본 사람에게 알려지지 않는다.
 *
 * [existing]은 문서 id → { visible, publishedAtMs } 이다.
 */
function reviewUpload(notices, existing, now) {
  const errors = [];
  const warnings = [];
  let latestVisible = -Infinity;
  for (const doc of existing.values()) {
    if (doc.visible === true && doc.publishedAtMs > latestVisible) latestVisible = doc.publishedAtMs;
  }
  for (const n of notices) {
    if (n.visible !== true) continue;
    const at = Date.parse(n.publishedAt);
    if (at > now.getTime()) {
      errors.push(`${n.id}: publishedAt 이 지금보다 뒤예요. 예약 게시는 없어요. 숨겨 두었다가 올리는 날 시각을 고쳐요.`);
    }
    const before = existing.get(n.id);
    const becomesVisible = before === undefined || before.visible !== true;
    if (becomesVisible && at < latestVisible) {
      warnings.push(`${n.id}: 서버의 가장 새 글보다 이른 시각이에요. 새 공지로 알려지지 않고 목록 아래에 놓여요. 알리려면 publishedAt 을 올리는 시각으로 고쳐요.`);
    }
  }
  return { errors, warnings };
}

module.exports = { APP_TARGETS, validateNotices, toDocument, reviewUpload };
