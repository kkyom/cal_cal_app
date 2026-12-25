/**
 * Apple 로그인 사용자 이전 도구의 순수 함수(네트워크 없음).
 * 테스트: functions/test/apple-transfer.test.js
 */
const crypto = require("crypto");

const APPLE_AUDIENCE = "https://appleid.apple.com";
const TEAM_ID_PATTERN = /^[A-Z0-9]{10}$/;

/** 팀 [teamId]의 Sign in with Apple 키로 서명한 client_secret(ES256 JWT). */
function createClientSecret({ teamId, keyId, privateKey, clientId, now = new Date() }) {
  const iat = Math.floor(now.getTime() / 1000);
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const input =
    `${encode({ alg: "ES256", kid: keyId })}.` +
    encode({ iss: teamId, iat, exp: iat + 300, aud: APPLE_AUDIENCE, sub: clientId });
  const signature = crypto.sign("sha256", Buffer.from(input), {
    // Secret Manager 에 .p8 을 한 줄로 넣었으면 \n 이 글자로 들어 있다.
    key: privateKey.replace(/\\n/g, "\n"),
    dsaEncoding: "ieee-p1363",
  });
  return `${input}.${signature.toString("base64url")}`;
}

/** Firebase Auth 사용자 목록(REST 모양)에서 Apple 로그인이 연결된 계정만 뽑는다. */
function appleUsersOf(users) {
  const result = [];
  for (const user of users) {
    const apple = (user.providerUserInfo ?? []).find((p) => p.providerId === "apple.com");
    if (apple?.rawId) result.push({ uid: user.localId, sub: apple.rawId });
  }
  return result;
}

/** 빈 결과 파일. 만든 팀과 받을 팀을 함께 적어 다른 이전의 결과와 섞이지 않게 한다. */
function emptyRecord({ clientId, sourceTeamId, targetTeamId }) {
  return { clientId, sourceTeamId, targetTeamId, users: {} };
}

/** 읽어 온 결과 파일이 이번 이전의 것인지 확인한다. 아니면 던진다. */
function assertSameTransfer(record, { clientId, sourceTeamId, targetTeamId }) {
  if (
    record?.clientId !== clientId ||
    record?.sourceTeamId !== sourceTeamId ||
    record?.targetTeamId !== targetTeamId ||
    typeof record?.users !== "object" ||
    record.users === null
  ) {
    throw new Error("결과 파일이 다른 이전의 것이거나 깨졌어요. 파일을 확인하세요.");
  }
}

/** 아직 이전용 ID 가 없는 사용자. sub 가 달라졌으면(다시 연결) 새로 만든다. */
function pendingUsers(appleUsers, record) {
  return appleUsers.filter(({ uid, sub }) => {
    const saved = record.users[uid];
    return !saved?.transferSub || saved.sub !== sub;
  });
}

module.exports = {
  APPLE_AUDIENCE,
  TEAM_ID_PATTERN,
  appleUsersOf,
  assertSameTransfer,
  createClientSecret,
  emptyRecord,
  pendingUsers,
};
