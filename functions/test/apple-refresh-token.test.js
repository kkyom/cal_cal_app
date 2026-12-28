// apple-refresh-token.js와, 그것을 쓰는 등록·탈퇴 함수의 단위 테스트. Node 내장
// node:test로 돈다(npm test). Apple 서버와 Firebase는 가짜로 바꿔 넣는다.
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const { afterEach, beforeEach, describe, it, mock } = require("node:test");

const admin = require("firebase-admin");
const axios = require("axios");

const {
  readAppleRefreshToken,
  saveAppleRefreshToken,
} = require("../apple-refresh-token");
const { deleteAccount, registerAppleRefreshToken } = require("../index.js");

const TOKEN = "appleRefreshTokens/me";
const USER = "users/me";

/** 여기서 쓰는 만큼만 흉내 낸 메모리 Firestore. */
function fakeDb(initial = {}) {
  const store = new Map(Object.entries(initial));
  const snapOf = (ref) => ({ ref, data: () => store.get(ref.path) });
  const collection = (path) => ({
    doc: (id) => {
      const ref = {
        path: `${path}/${id}`,
        collection: (name) => collection(`${path}/${id}/${name}`),
        get: async () => snapOf(ref),
        set: async (data) => store.set(ref.path, data),
      };
      return ref;
    },
    get: async () => ({
      docs: [...store.keys()]
        .filter((key) => key.slice(0, key.lastIndexOf("/")) === path)
        .map((key) => snapOf(collection(path).doc(key.split("/").pop()))),
    }),
    where: (field, op, value) => ({
      get: async () => ({
        docs: (await collection(path).get()).docs.filter(
          (doc) => doc.data()[field] === value
        ),
      }),
    }),
  });
  return {
    collection,
    batch: () => {
      const paths = [];
      return {
        delete: (ref) => paths.push(ref.path),
        commit: async () => paths.forEach((path) => store.delete(path)),
      };
    },
    all: () => Object.fromEntries(store),
  };
}

describe("saveAppleRefreshToken", () => {
  for (const [name, docs] of [
    ["처음 저장", { [USER]: { goal: 2000 } }],
    [
      "전에 저장한 토큰을 바꿈",
      { [USER]: { goal: 2000 }, [TOKEN]: { refreshToken: "전" } },
    ],
    ["users 문서가 없으면 만들지 않음", {}],
  ]) {
    it(name, async () => {
      const db = fakeDb(docs);
      await saveAppleRefreshToken(db, { uid: "me", refreshToken: "새 값" });
      assert.deepEqual(db.all(), { ...docs, [TOKEN]: { refreshToken: "새 값" } });
    });
  }
});

describe("readAppleRefreshToken", () => {
  it("저장된 토큰을 돌려준다", async () => {
    const db = fakeDb({ [TOKEN]: { refreshToken: "값" } });
    assert.equal(await readAppleRefreshToken(db, "me"), "값");
  });

  it("없으면 undefined", async () => {
    assert.equal(await readAppleRefreshToken(fakeDb(), "me"), undefined);
  });
});

describe("등록·탈퇴 함수", () => {
  const { privateKey } = crypto.generateKeyPairSync("ec", {
    namedCurve: "P-256",
    privateKeyEncoding: { type: "pkcs8", format: "pem" },
    publicKeyEncoding: { type: "spki", format: "pem" },
  });
  const context = { auth: { uid: "me" } };
  let db;
  let deletedUsers;
  let post;

  const useDb = (docs) => {
    db = fakeDb(docs);
  };
  /** Apple 서버로 보낸 요청을 `주소 끝: 토큰`으로 본다. */
  const sentToApple = () =>
    post.mock.calls.map(({ arguments: [url, body] }) => [
      url.split("/").pop(),
      new URLSearchParams(body).get("token"),
    ]);

  beforeEach(() => {
    process.env.APPLE_SIGNIN_KEY_ID = "TESTKEY";
    process.env.APPLE_SIGNIN_PRIVATE_KEY = privateKey;
    deletedUsers = [];
    // admin.firestore·admin.auth는 물려받은 getter라 이 객체에만 덮어쓴다.
    Object.defineProperty(admin, "firestore", {
      configurable: true,
      get: () => () => db,
    });
    Object.defineProperty(admin, "auth", {
      configurable: true,
      get: () => () => ({
        deleteUser: async (uid) => deletedUsers.push(uid),
      }),
    });
    mock.method(console, "log", () => {});
    mock.method(console, "error", () => {});
    post = mock.method(axios, "post", async () => ({
      data: { refresh_token: "새 값" },
    }));
  });
  afterEach(() => {
    mock.restoreAll();
    delete admin.firestore;
    delete admin.auth;
    delete process.env.APPLE_SIGNIN_KEY_ID;
    delete process.env.APPLE_SIGNIN_PRIVATE_KEY;
  });

  it("등록은 토큰만 저장하고 users 문서를 만들지 않는다", async () => {
    useDb({});
    const result = await registerAppleRefreshToken.run(
      { authorizationCode: "code" },
      context
    );
    assert.deepEqual(result, { ok: true });
    assert.deepEqual(db.all(), { [TOKEN]: { refreshToken: "새 값" } });
  });

  for (const [name, docs, token] of [
    ["토큰 있음", { [USER]: {}, [TOKEN]: { refreshToken: "새 값" } }, "새 값"],
    ["토큰 없음", { [USER]: { goal: 2000 } }, null],
    ["users 문서 없음", { [TOKEN]: { refreshToken: "새 값" } }, "새 값"],
  ]) {
    it(`탈퇴(${name}): 문서를 모두 지우고 Apple 연결을 끊는다`, async () => {
      useDb({ ...docs, "users/me/meals/2026-12-28": {}, "users/other": {} });
      assert.deepEqual(await deleteAccount.run({}, context), { ok: true });
      assert.deepEqual(db.all(), { "users/other": {} });
      assert.deepEqual(sentToApple(), token ? [["revoke", token]] : []);
      assert.deepEqual(deletedUsers, ["me"]);
    });
  }

  it("Apple 연결 끊기가 실패해도 탈퇴는 끝난다", async () => {
    useDb({ [USER]: {}, [TOKEN]: { refreshToken: "새 값" } });
    post.mock.mockImplementation(async () => {
      throw new Error("Apple 서버 오류");
    });
    assert.deepEqual(await deleteAccount.run({}, context), { ok: true });
    assert.deepEqual(db.all(), {});
    assert.deepEqual(sentToApple(), [["revoke", "새 값"]]);
    assert.deepEqual(deletedUsers, ["me"]);
  });
});
