const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const { test } = require("node:test");

const {
  appleUsersOf,
  assertSameTransfer,
  createClientSecret,
  emptyRecord,
  pendingUsers,
} = require("../../tool/apple_transfer/apple-transfer-lib.js");

const transfer = { clientId: "com.example.app", sourceTeamId: "AAAAAAAAAA", targetTeamId: "BBBBBBBBBB" };

test("client_secret 은 보내는 팀 이름으로 서명한 ES256 JWT 다", () => {
  const { privateKey, publicKey } = crypto.generateKeyPairSync("ec", { namedCurve: "P-256" });
  const pem = privateKey.export({ type: "pkcs8", format: "pem" });
  const now = new Date("2026-12-25T00:00:00Z");
  // Secret Manager 에 한 줄로 넣은 키(\n 이 글자)도 읽는다.
  for (const key of [pem, pem.replace(/\n/g, "\\n")]) {
    const jwt = createClientSecret({
      teamId: "AAAAAAAAAA", keyId: "KEY1234567", privateKey: key, clientId: "com.example.app", now,
    });
    const [header, payload, signature] = jwt.split(".");
    const decode = (part) => JSON.parse(Buffer.from(part, "base64url").toString("utf8"));
    assert.deepEqual(decode(header), { alg: "ES256", kid: "KEY1234567" });
    const iat = now.getTime() / 1000;
    assert.deepEqual(decode(payload), {
      iss: "AAAAAAAAAA", iat, exp: iat + 300, aud: "https://appleid.apple.com", sub: "com.example.app",
    });
    assert.ok(crypto.verify(
      "sha256",
      Buffer.from(`${header}.${payload}`),
      { key: publicKey, dsaEncoding: "ieee-p1363" },
      Buffer.from(signature, "base64url"),
    ));
  }
});

test("Apple 로그인이 연결된 계정만 뽑는다", () => {
  const users = [
    { localId: "guest" },
    { localId: "google", providerUserInfo: [{ providerId: "google.com", rawId: "g1" }] },
    { localId: "apple", providerUserInfo: [{ providerId: "apple.com", rawId: "a1" }] },
    {
      localId: "both",
      providerUserInfo: [
        { providerId: "google.com", rawId: "g2" },
        { providerId: "apple.com", rawId: "a2" },
      ],
    },
  ];
  assert.deepEqual(appleUsersOf(users), [
    { uid: "apple", sub: "a1" },
    { uid: "both", sub: "a2" },
  ]);
});

test("이미 만든 사용자는 건너뛰고, sub 가 달라졌으면 다시 만든다", () => {
  const record = emptyRecord(transfer);
  record.users.done = { sub: "a1", transferSub: "t1" };
  record.users.relinked = { sub: "old", transferSub: "t2" };
  const users = [
    { uid: "done", sub: "a1" },
    { uid: "relinked", sub: "new" },
    { uid: "fresh", sub: "a3" },
  ];
  assert.deepEqual(pendingUsers(users, record).map((u) => u.uid), ["relinked", "fresh"]);
});

test("다른 이전의 결과 파일에는 이어 쓰지 않는다", () => {
  assert.doesNotThrow(() => assertSameTransfer(emptyRecord(transfer), transfer));
  assert.throws(() => assertSameTransfer(emptyRecord({ ...transfer, targetTeamId: "CCCCCCCCCC" }), transfer));
  assert.throws(() => assertSameTransfer({ ...transfer }, transfer));
  assert.throws(() => assertSameTransfer(null, transfer));
});
