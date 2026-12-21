#!/usr/bin/env node
/**
 * 공지사항 올리기: tool/notices/notices.json → Firestore `notices` 컬렉션.
 *
 *   node tool/notices/upload.js           # 검사하고 무엇이 바뀔지만 보여 준다
 *   node tool/notices/upload.js --apply   # 실제로 올린다
 *
 * 파일의 글마다 문서 하나(문서 id = 글의 id)를 통째로 덮어쓴다. 파일에서 뺀
 * 글은 지우지 않고 알려만 준다. 내리려면 지우지 말고 visible 을 false 로
 * 바꿔 올린다(앱은 숨긴 글을 읽지 못한다).
 *
 * 인증은 이 컴퓨터의 `firebase login` 을 쓴다(gcloud 기본 자격 증명이 있으면
 * 그것이 먼저다). firebase-login.js 참고.
 * Firestore 클라이언트는 functions/ 에 깔린 것을 쓴다(functions 에서 npm ci).
 */
const fs = require("fs");
const path = require("path");

const { resolveCredential } = require("./firebase-login.js");
const { validateNotices, toDocument, reviewUpload } = require("./notices-lib.js");

const PROJECT_ID = "cal-cal-app";
const COLLECTION = "notices";
const FILE = path.join(__dirname, "notices.json");

async function main() {
  const apply = process.argv.includes("--apply");
  const notices = JSON.parse(fs.readFileSync(FILE, "utf8"));
  const errors = validateNotices(notices);
  if (errors.length > 0) {
    console.error("notices.json 에 고칠 곳이 있어요:\n" + errors.map((e) => `  - ${e}`).join("\n"));
    process.exit(1);
  }

  let firestore;
  try {
    firestore = require(
      path.resolve(__dirname, "..", "..", "functions", "node_modules", "@google-cloud", "firestore"),
    );
  } catch (_) {
    console.error("Firestore 클라이언트가 없어요. 먼저 실행하세요: (cd functions && npm ci)");
    process.exit(1);
  }
  let auth;
  try {
    auth = resolveCredential();
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }
  const db = new firestore.Firestore({ projectId: PROJECT_ID, credentials: auth.credentials });
  console.log(`인증: ${auth.label}`);
  const col = db.collection(COLLECTION);

  const existing = new Map();
  (await col.get()).forEach((doc) => existing.set(doc.id, doc.data()));

  const sameDoc = (a, b) =>
    a !== undefined &&
    ["type", "title", "body", "visible", "linkLabel", "link"].every((k) => a[k] === b[k]) &&
    a.publishedAt && a.publishedAt.toMillis() === b.publishedAt.getTime();

  const review = reviewUpload(
    notices,
    new Map([...existing].map(([id, d]) => [
      id,
      { visible: d.visible, publishedAtMs: d.publishedAt ? d.publishedAt.toMillis() : NaN },
    ])),
    new Date(),
  );
  if (review.errors.length > 0) {
    console.error("올릴 수 없어요:\n" + review.errors.map((e) => `  - ${e}`).join("\n"));
    process.exit(1);
  }

  const changes = [];
  for (const notice of notices) {
    const doc = toDocument(notice);
    const before = existing.get(notice.id);
    const kind = before === undefined ? "새 글" : sameDoc(before, doc) ? null : "고침";
    if (kind) changes.push({ id: notice.id, doc, kind });
  }
  const fileIds = new Set(notices.map((n) => n.id));
  const orphans = [...existing.keys()].filter((id) => !fileIds.has(id));

  console.log(`프로젝트 ${PROJECT_ID} / ${COLLECTION}: 파일 ${notices.length}개, 서버 ${existing.size}개`);
  if (changes.length === 0) console.log("바뀐 글이 없어요.");
  for (const c of changes) {
    console.log(`  ${c.kind}: ${c.id} "${c.doc.title}" (${c.doc.visible ? "보임" : "숨김"})`);
  }
  for (const id of orphans) {
    console.log(`  파일에 없는 서버 글: ${id} (지우지 않아요. 내리려면 파일에 두고 visible 을 false 로)`);
  }
  for (const w of review.warnings) console.log(`  주의: ${w}`);
  if (!apply) {
    if (changes.length > 0) console.log("\n올리려면 --apply 를 붙여 다시 실행하세요.");
    return;
  }
  // 한 묶음으로 써서 중간에 실패해도 일부만 올라가지 않게 한다.
  const batch = db.batch();
  for (const c of changes) {
    batch.set(col.doc(c.id), {
      ...c.doc,
      publishedAt: firestore.Timestamp.fromDate(c.doc.publishedAt),
      updatedAt: firestore.FieldValue.serverTimestamp(),
    });
  }
  if (changes.length > 0) await batch.commit();
  console.log(`\n${changes.length}개 올렸어요.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
