/**
 * 올리기 스크립트의 인증.
 *
 * 1) GOOGLE_APPLICATION_CREDENTIALS 나 gcloud 기본 자격 증명이 있으면 그것을 쓴다.
 * 2) 없으면 이 컴퓨터의 `firebase login` 을 쓴다. firebase CLI 가 저장해 둔
 *    로그인 정보를 CLI 자신의 모듈로 읽어 Firestore 클라이언트에 넘긴다. 파일로
 *    내보내거나 화면에 찍지 않는다.
 *
 * 서버용 클라이언트는 보안 규칙을 건너뛰므로, 로그인한 계정이 프로젝트에 가진
 * 권한 그대로 쓴다. firebase-admin 의 Firestore 는 사용자 로그인 인증을 받지
 * 않아서(invalid-credential) @google-cloud/firestore 를 바로 쓴다.
 */
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync } = require("child_process");

function hasDefaultCredentials() {
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS) return true;
  const dir = process.env.CLOUDSDK_CONFIG || path.join(os.homedir(), ".config", "gcloud");
  return fs.existsSync(path.join(dir, "application_default_credentials.json"));
}

/** PATH 의 firebase 실행 파일에서 firebase-tools 패키지 폴더를 찾는다. */
function findFirebaseTools() {
  let bin;
  try {
    bin = execFileSync("which", ["firebase"], { encoding: "utf8" }).trim();
  } catch (_) {
    return null;
  }
  let dir = path.dirname(fs.realpathSync(bin));
  for (let i = 0; i < 6; i++) {
    const pkg = path.join(dir, "package.json");
    if (fs.existsSync(pkg) && JSON.parse(fs.readFileSync(pkg, "utf8")).name === "firebase-tools") {
      return dir;
    }
    dir = path.dirname(dir);
  }
  return null;
}

/**
 * Firestore 클라이언트에 넘길 credentials(기본 자격 증명이면 undefined)와, 어떤
 * 인증을 쓰는지 알리는 문장을 돌려준다.
 * 쓸 수 있는 인증이 없으면 사람이 읽을 문장으로 던진다.
 */
function resolveCredential() {
  if (hasDefaultCredentials()) {
    return { credentials: undefined, label: "기본 자격 증명" };
  }
  const root = findFirebaseTools();
  if (root === null) {
    throw new Error("인증이 없어요. firebase CLI 를 깔고 `firebase login` 을 하세요.");
  }
  let account;
  let api;
  try {
    account = require(path.join(root, "lib", "auth.js")).getGlobalDefaultAccount();
    api = require(path.join(root, "lib", "api.js"));
  } catch (e) {
    throw new Error(`firebase CLI 의 로그인 정보를 읽지 못했어요(${e.message}). CLI 를 최신으로 올려 보세요.`);
  }
  const refreshToken = account && account.tokens && account.tokens.refresh_token;
  if (!refreshToken) {
    throw new Error("firebase CLI 에 로그인돼 있지 않아요. `firebase login` 을 먼저 하세요.");
  }
  return {
    credentials: {
      type: "authorized_user",
      client_id: api.clientId(),
      client_secret: api.clientSecret(),
      refresh_token: refreshToken,
    },
    label: `firebase login (${account.user && account.user.email ? account.user.email : "계정"})`,
  };
}

module.exports = { resolveCredential };
