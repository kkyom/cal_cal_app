// apple-refresh-token.js와, 그것을 쓰는 등록·탈퇴 함수의 단위 테스트. Node 내장
// node:test로 돈다(npm test). Apple 서버와 Firebase는 가짜로 바꿔 넣는다.
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const { afterEach, beforeEach, describe, it, mock } = require("node:test");

const admin = require("firebase-admin");
const { FieldValue } = require("firebase-admin/firestore");
const axios = require("axios");

const {
  moveLegacyAppleRefreshToken,
  readAppleRefreshToken,
  saveAppleRefreshToken,
} = require("../apple-refresh-token");
const { deleteAccount, registerAppleRefreshToken } = require("../index.js");

const NEW = "appleRefreshTokens/me";
const USER = "users/me";

/**
 * 여기서 쓰는 만큼만 흉내 낸 메모리 Firestore. 진짜처럼 트랜잭션에서 쓰기 뒤의 읽기를
 * 거절하고, 쓰기는 함수가 끝난 뒤에 한꺼번에 반영하며, 없는 문서의 update는 던진다.
 * [afterTransaction]은 트랜잭션이 끝날 때마다 몇 번째였는지와 함께 불린다.
 */
function fakeDb(initial = {}, { afterTransaction } = {}) {
  const store = new Map(Object.entries(initial));
  let transactions = 0;

  const snapOf = (ref) => ({
    ref,
    exists: store.has(ref.path),
    data: () => store.get(ref.path),
  });
  const collection = (path) => ({
    doc: (id) => {
      const ref = {
        path: `${path}/${id}`,
        collection: (name) => collection(`${path}/${id}/${name}`),
        get: async () => snapOf(ref),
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
  const writer = (writes) => ({
    delete: (ref) => writes.push(() => store.delete(ref.path)),
    set: (ref, data) => writes.push(() => store.set(ref.path, data)),
    update: (ref, data) =>
      writes.push(() => {
        assert.ok(store.has(ref.path), `없는 문서를 고칠 수 없다: ${ref.path}`);
        const next = { ...store.get(ref.path) };
        for (const [key, value] of Object.entries(data)) {
          if (FieldValue.delete().isEqual(value)) delete next[key];
          else next[key] = value;
        }
        store.set(ref.path, next);
      }),
  });

  return {
    collection,
    batch: () => {
      const writes = [];
      return {
        ...writer(writes),
        commit: async () => writes.forEach((write) => write()),
      };
    },
    runTransaction: async (run) => {
      const writes = [];
      const result = await run({
        ...writer(writes),
        get: async (ref) => {
          assert.equal(writes.length, 0, "쓰기 뒤에 읽을 수 없다");
          return snapOf(ref);
        },
      });
      writes.forEach((write) => write());
      transactions += 1;
      afterTransaction?.(store, transactions);
      return result;
    },
    all: () => Object.fromEntries(store),
  };
}

const read = async (db) =>
  readAppleRefreshToken(db, {
    uid: "me",
    userSnap: await db.collection("users").doc("me").get(),
  });

describe("saveAppleRefreshToken", () => {
  const save = (db) =>
    saveAppleRefreshToken(db, { uid: "me", refreshToken: "새 값" });

  it("새 위치에만 저장하고 옛 필드를 지운다", async () => {
    const db = fakeDb({ [USER]: { goal: 2000, appleRefreshToken: "옛 값" } });
    await save(db);
    assert.deepEqual(db.all(), {
      [USER]: { goal: 2000 },
      [NEW]: { refreshToken: "새 값" },
    });
  });

  it("전에 저장한 토큰을 새 토큰으로 바꾼다", async () => {
    const db = fakeDb({ [USER]: { goal: 2000 }, [NEW]: { refreshToken: "전" } });
    await save(db);
    assert.deepEqual(db.all(), {
      [USER]: { goal: 2000 },
      [NEW]: { refreshToken: "새 값" },
    });
  });

  it("users 문서가 없으면 만들지 않는다", async () => {
    const db = fakeDb();
    await save(db);
    assert.deepEqual(db.all(), { [NEW]: { refreshToken: "새 값" } });
  });
});

describe("readAppleRefreshToken", () => {
  for (const [name, docs, expected] of [
    ["새 위치만 있음", { [USER]: {}, [NEW]: { refreshToken: "새 값" } }, "새 값"],
    ["옛 필드만 있음", { [USER]: { appleRefreshToken: "옛 값" } }, "옛 값"],
    [
      "둘 다 있으면 새 위치",
      { [USER]: { appleRefreshToken: "옛 값" }, [NEW]: { refreshToken: "새 값" } },
      "새 값",
    ],
    ["둘 다 없음", { [USER]: { goal: 2000 } }, undefined],
    ["users 문서 없음", {}, undefined],
    ["users 문서는 없고 새 위치만 있음", { [NEW]: { refreshToken: "새 값" } }, "새 값"],
    ["문자열이 아닌 옛 필드", { [USER]: { appleRefreshToken: 1 } }, undefined],
  ]) {
    it(name, async () => assert.equal(await read(fakeDb(docs)), expected));
  }

  it("users 문서를 읽은 뒤에 토큰이 옮겨져도 놓치지 않는다", async () => {
    const db = fakeDb({ [USER]: { appleRefreshToken: "옛 값" } });
    const userSnap = await db.collection("users").doc("me").get();
    await moveLegacyAppleRefreshToken(db, "me");
    assert.equal(
      await readAppleRefreshToken(db, { uid: "me", userSnap }),
      "옛 값"
    );
  });
});

describe("moveLegacyAppleRefreshToken", () => {
  const move = (db) => moveLegacyAppleRefreshToken(db, "me");

  it("옛 필드만 있으면 옮기고, 다시 돌려도 그대로다", async () => {
    const db = fakeDb({ [USER]: { goal: 2000, appleRefreshToken: "옛 값" } });
    assert.equal(await move(db), "moved");
    const moved = { [USER]: { goal: 2000 }, [NEW]: { refreshToken: "옛 값" } };
    assert.deepEqual(db.all(), moved);
    assert.equal(await move(db), "none");
    assert.deepEqual(db.all(), moved);
  });

  it("둘 다 있으면 새 토큰을 두고 옛 필드만 지운다", async () => {
    const db = fakeDb({
      [USER]: { appleRefreshToken: "옛 값" },
      [NEW]: { refreshToken: "새 값" },
    });
    assert.equal(await move(db), "kept");
    assert.deepEqual(db.all(), { [USER]: {}, [NEW]: { refreshToken: "새 값" } });
  });

  for (const [name, docs] of [
    ["새 위치만 있음", { [USER]: {}, [NEW]: { refreshToken: "새 값" } }],
    ["둘 다 없음", { [USER]: { goal: 2000 } }],
    ["users 문서 없음", {}],
  ]) {
    it(`${name}: 아무것도 바꾸지 않는다`, async () => {
      const db = fakeDb(docs);
      assert.equal(await move(db), "none");
      assert.deepEqual(db.all(), docs);
    });
  }

  it("쓸 수 없는 옛 값은 옮기지도 지우지도 않는다", async () => {
    const docs = { [USER]: { appleRefreshToken: "" } };
    const db = fakeDb(docs);
    assert.equal(await move(db), "invalid");
    assert.deepEqual(db.all(), docs);
  });

  it("옮기는 사이에 다시 로그인하면 새 토큰이 남는다", async () => {
    const db = fakeDb(
      { [USER]: { appleRefreshToken: "옛 값" } },
      {
        afterTransaction: (store, count) => {
          if (count === 1) store.set(NEW, { refreshToken: "새 값" });
        },
      }
    );
    await move(db);
    assert.deepEqual(db.all(), { [USER]: {}, [NEW]: { refreshToken: "새 값" } });
  });

  it("새 위치에 저장되지 않았으면 옛 필드를 지우지 않는다", async () => {
    const db = fakeDb(
      { [USER]: { appleRefreshToken: "옛 값" } },
      {
        afterTransaction: (store, count) => {
          if (count === 1) store.delete(NEW);
        },
      }
    );
    await assert.rejects(move(db));
    assert.deepEqual(db.all(), { [USER]: { appleRefreshToken: "옛 값" } });
  });

  it("옮기는 사이에 탈퇴하면 토큰이 되살아나지 않는다", async () => {
    const db = fakeDb(
      { [USER]: { appleRefreshToken: "옛 값" } },
      { afterTransaction: (store) => store.clear() }
    );
    await move(db);
    assert.deepEqual(db.all(), {});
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

  it("등록은 새 위치에 저장하고 users 문서를 만들지 않는다", async () => {
    useDb({});
    const result = await registerAppleRefreshToken.run(
      { authorizationCode: "code" },
      context
    );
    assert.deepEqual(result, { ok: true });
    assert.deepEqual(db.all(), { [NEW]: { refreshToken: "새 값" } });
  });

  for (const [name, docs, token] of [
    ["새 위치만 있음", { [USER]: {}, [NEW]: { refreshToken: "새 값" } }, "새 값"],
    ["옛 필드만 있음", { [USER]: { appleRefreshToken: "옛 값" } }, "옛 값"],
    [
      "둘 다 있음",
      { [USER]: { appleRefreshToken: "옛 값" }, [NEW]: { refreshToken: "새 값" } },
      "새 값",
    ],
    ["둘 다 없음", { [USER]: { goal: 2000 } }, null],
    ["users 문서 없음", { [NEW]: { refreshToken: "새 값" } }, "새 값"],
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
    useDb({ [USER]: {}, [NEW]: { refreshToken: "새 값" } });
    post.mock.mockImplementation(async () => {
      throw new Error("Apple 서버 오류");
    });
    assert.deepEqual(await deleteAccount.run({}, context), { ok: true });
    assert.deepEqual(db.all(), {});
    assert.deepEqual(sentToApple(), [["revoke", "새 값"]]);
    assert.deepEqual(deletedUsers, ["me"]);
  });
});
