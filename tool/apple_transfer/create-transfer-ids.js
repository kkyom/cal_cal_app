#!/usr/bin/env node
/**
 * 앱을 다른 Apple 팀으로 이전하기 전에, Apple 로그인 사용자마다 이전용
 * ID(transfer_sub)를 만든다.
 *
 *   node tool/apple_transfer/create-transfer-ids.js --target <받을 팀 ID>          # 확인만
 *   node tool/apple_transfer/create-transfer-ids.js --target <받을 팀 ID> --apply  # 만든다
 *
 * Apple 의 사용자 ID(sub)는 팀마다 다르다. 이전한 뒤 새 팀이 이 이전용 ID 를 새
 * sub 로 바꿔 Firebase 계정에 다시 이어야, 같은 사람이 새 계정으로 갈라지지
 * 않는다. 바꾸는 일은 이전 뒤 60일 안에만 된다.
 * https://developer.apple.com/documentation/technotes/tn3159-migrating-sign-in-with-apple-users-for-an-app-transfer
 *
 * Firebase 와 Firestore 는 읽기만 한다. 결과에는 사용자를 알아볼 수 있는 값이
 * 있어 저장소 밖(~/.calcal-apple-transfer/)에 이 컴퓨터 사용자만 읽게 둔다.
 * 다시 실행하면 아직 없는 사용자만 만든다. 이전 직전에 한 번 더 실행해 그사이
 * 가입한 사람을 채운다.
 *
 * 인증은 공지 올리기와 같다(tool/notices/firebase-login.js).
 */
const fs = require("fs");
const os = require("os");
const path = require("path");
const { parseArgs } = require("util");

const { resolveCredential } = require("../notices/firebase-login.js");
const {
  APPLE_AUDIENCE,
  TEAM_ID_PATTERN,
  appleUsersOf,
  assertSameTransfer,
  createClientSecret,
  emptyRecord,
  pendingUsers,
} = require("./apple-transfer-lib.js");

const PROJECT_ID = "cal-cal-app";
const CLIENT_ID = "com.kyom.calCalApp";
/** 지금 앱을 가진 팀. functions/index.js 의 APPLE_TEAM_ID 와 같다(이전 전). */
const SOURCE_TEAM_ID = "3LDWS3M88X";
const MODULES = path.resolve(__dirname, "..", "..", "functions", "node_modules");
const OUT_DIR = path.join(os.homedir(), ".calcal-apple-transfer");

function stop(message) {
  console.error(message);
  process.exit(1);
}

function readOptions() {
  let values;
  try {
    ({ values } = parseArgs({
      options: {
        target: { type: "string" },
        apply: { type: "boolean", default: false },
      },
    }));
  } catch (e) {
    stop(e.message);
  }
  if (!TEAM_ID_PATTERN.test(values.target ?? "")) {
    stop("받을 팀 ID(영문 대문자·숫자 10자리)를 --target 으로 적어주세요.");
  }
  if (values.target === SOURCE_TEAM_ID) stop("--target 이 지금 팀이에요. 받을 팀의 ID 를 적어주세요.");
  return values;
}

/** Firebase 로그인으로 Google API 를 부르는 함수. */
async function googleClient() {
  let googleAuth;
  try {
    googleAuth = require(path.join(MODULES, "google-auth-library"));
  } catch (_) {
    stop("패키지가 없어요. 먼저 실행하세요: (cd functions && npm ci)");
  }
  const credential = resolveCredential();
  console.log(`인증: ${credential.label}`);
  const auth = new googleAuth.GoogleAuth({
    projectId: PROJECT_ID,
    credentials: credential.credentials,
    scopes: "https://www.googleapis.com/auth/cloud-platform",
  });
  const client = await auth.getClient();
  return async (url) =>
    (await client.request({ url, headers: { "x-goog-user-project": PROJECT_ID } })).data;
}

async function listUsers(get) {
  const users = [];
  let pageToken;
  do {
    const query = new URLSearchParams({ maxResults: "500" });
    if (pageToken) query.set("nextPageToken", pageToken);
    const page = await get(
      `https://identitytoolkit.googleapis.com/v1/projects/${PROJECT_ID}/accounts:batchGet?${query}`,
    );
    users.push(...(page.users ?? []));
    pageToken = page.nextPageToken;
  } while (pageToken);
  return users;
}

async function readSecret(get, name) {
  const data = await get(
    `https://secretmanager.googleapis.com/v1/projects/${PROJECT_ID}/secrets/${name}/versions/latest:access`,
  );
  return Buffer.from(data.payload.data, "base64").toString("utf8").trim();
}

/** Apple 에 폼으로 보낸다. 오류에는 Apple 이 준 코드만 담는다(비밀 값 제외). */
async function postApple(pathname, form, accessToken) {
  const response = await fetch(`${APPLE_AUDIENCE}${pathname}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/x-www-form-urlencoded",
      ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
    },
    body: new URLSearchParams(form),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    const detail = [body.error, body.error_description].filter(Boolean).join(": ");
    throw new Error(`Apple ${response.status} ${detail}`.trim());
  }
  return body;
}

function loadRecord(file, transfer) {
  if (!fs.existsSync(file)) return emptyRecord(transfer);
  const record = JSON.parse(fs.readFileSync(file, "utf8"));
  assertSameTransfer(record, transfer);
  return record;
}

/** 중간에 꺼져도 파일이 깨지지 않게 옆에 쓰고 이름을 바꾼다. */
function saveRecord(file, record) {
  fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
  const temp = `${file}.tmp`;
  fs.writeFileSync(temp, `${JSON.stringify(record, null, 2)}\n`, { mode: 0o600 });
  fs.renameSync(temp, file);
}

async function main() {
  const { target, apply } = readOptions();
  const transfer = { clientId: CLIENT_ID, sourceTeamId: SOURCE_TEAM_ID, targetTeamId: target };
  const file = path.join(OUT_DIR, `transfer-ids-${target}.json`);
  const record = loadRecord(file, transfer);

  const get = await googleClient();
  const users = await listUsers(get);
  const appleUsers = appleUsersOf(users);
  const pending = pendingUsers(appleUsers, record);
  console.log(`전체 계정 ${users.length}개, Apple 로그인 ${appleUsers.length}개`);
  console.log(`이전용 ID: 있음 ${appleUsers.length - pending.length}개, 만들 것 ${pending.length}개`);

  const keyId = await readSecret(get, "APPLE_SIGNIN_KEY_ID");
  const privateKey = await readSecret(get, "APPLE_SIGNIN_PRIVATE_KEY");
  // 서명은 5분 뒤 만료되므로 요청마다 새로 만든다.
  const client = () => ({
    client_id: CLIENT_ID,
    client_secret: createClientSecret({
      teamId: SOURCE_TEAM_ID,
      keyId,
      privateKey,
      clientId: CLIENT_ID,
    }),
  });
  const { access_token: accessToken } = await postApple("/auth/token", {
    grant_type: "client_credentials",
    scope: "user.migration",
    ...client(),
  });
  if (!accessToken) stop("Apple 이 access_token 을 주지 않았어요.");
  console.log("Apple 키 확인: 정상");

  if (!apply) {
    console.log("\n확인만 했어요. 만들려면 --apply 를 붙여 다시 실행하세요.");
    return;
  }

  let failed = 0;
  for (const { uid, sub } of pending) {
    try {
      const { transfer_sub: transferSub } = await postApple(
        "/auth/usermigrationinfo",
        { sub, target, ...client() },
        accessToken,
      );
      if (!transferSub) throw new Error("응답에 transfer_sub 가 없어요");
      record.users[uid] = { sub, transferSub, createdAt: new Date().toISOString() };
      saveRecord(file, record);
    } catch (e) {
      failed += 1;
      console.error(`…${uid.slice(-6)}: 실패 ${e.message}`);
    }
  }
  console.log(`\n${pending.length - failed}개 만들었어요. 실패 ${failed}개.`);
  if (pending.length > failed) console.log(`저장한 곳: ${file}`);
  if (failed > 0) process.exitCode = 1;
}

main().catch((e) => {
  // 요청 오류 객체에는 인증 토큰이 들어 있어 통째로 찍지 않는다.
  stop(`실패: ${e.response?.data?.error?.message ?? e.message}`);
});
