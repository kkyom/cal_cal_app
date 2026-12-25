// nickname.js 단위 테스트. Node 내장 node:test로 돈다(npm test).
const assert = require("node:assert/strict");
const { describe, it } = require("node:test");

const {
  claimNickname,
  isUsableNicknameId,
  nicknameReservationsOf,
  normalizeNickname,
} = require("../nickname");

/**
 * claimNickname이 쓰는 만큼만 흉내 낸 메모리 Firestore. 진짜처럼 트랜잭션에서
 * 쓰기 뒤의 읽기는 거절하고, 쓰기는 함수가 끝난 뒤에 한꺼번에 반영한다. 문서
 * ID에 `/`가 들면 던진다.
 */
function fakeDb(initial = {}) {
  const store = new Map(Object.entries(initial));
  const snapOf = (ref) => ({
    id: ref.id,
    ref,
    exists: store.has(ref.path),
    data: () => store.get(ref.path),
  });
  const collection = (name) => ({
    doc: (id) => {
      assert.ok(id && !id.includes("/"), `문서 ID로 못 쓰는 값: ${id}`);
      return { id, path: `${name}/${id}` };
    },
    where: (field, op, value) => {
      assert.equal(op, "==");
      return {
        get: async () => ({
          docs: [...store.keys()]
            .filter((path) => path.startsWith(`${name}/`))
            .filter((path) => store.get(path)[field] === value)
            .map((path) => snapOf(collection(name).doc(path.split("/")[1]))),
        }),
      };
    },
  });
  return {
    collection,
    runTransaction: async (run) => {
      const writes = [];
      const result = await run({
        get: async (target) => {
          assert.equal(writes.length, 0, "쓰기 뒤에 읽을 수 없다");
          return target.path ? snapOf(target) : target.get();
        },
        delete: (ref) => writes.push(() => store.delete(ref.path)),
        set: (ref, data, options) =>
          writes.push(() =>
            store.set(ref.path, {
              ...(options?.merge ? store.get(ref.path) : {}),
              ...data,
            })
          ),
      });
      writes.forEach((write) => write());
      return result;
    },
    /** 예약을 `닉네임: uid`로 본다. */
    reservations: () =>
      Object.fromEntries(
        [...store]
          .filter(([path]) => path.startsWith("nicknames/"))
          .map(([path, data]) => [path.split("/")[1], data.uid])
      ),
    user: (uid) => store.get(`users/${uid}`),
  };
}

const claim = (db, uid, nickname) =>
  claimNickname(db, { uid, nickname, updatedAt: 0 });

describe("claimNickname", () => {
  it("새 닉네임을 예약하고 전에 쓰던 내 예약은 놓아준다", async () => {
    const db = fakeDb({
      "nicknames/철수": { uid: "me" },
      "users/me": { nickname: "철수", goal: 2000 },
    });
    assert.equal(await claim(db, "me", "영 희"), true);
    assert.deepEqual(db.reservations(), { 영희: "me" });
    assert.deepEqual(db.user("me"), { nickname: "영 희", goal: 2000 });
  });

  it("남이 가진 닉네임이면 아무것도 바꾸지 않는다", async () => {
    const db = fakeDb({
      "nicknames/철수": { uid: "other" },
      "nicknames/영희": { uid: "me" },
      "users/me": { nickname: "영희" },
    });
    assert.equal(await claim(db, "me", "철수"), false);
    assert.deepEqual(db.reservations(), { 철수: "other", 영희: "me" });
    assert.deepEqual(db.user("me"), { nickname: "영희" });
  });

  it("내 문서에 남의 닉네임이 적혀 있어도 남의 예약은 지우지 않는다", async () => {
    const db = fakeDb({
      "nicknames/철수": { uid: "other" },
      "users/me": { nickname: "철수" },
    });
    assert.equal(await claim(db, "me", "영희"), true);
    assert.deepEqual(db.reservations(), { 철수: "other", 영희: "me" });
    assert.equal(await claim(db, "me", "철수"), false);
  });

  it("내 문서의 닉네임을 지워 가며 바꿔도 예약은 하나만 남는다", async () => {
    const db = fakeDb({
      "nicknames/하나": { uid: "me" },
      "nicknames/둘": { uid: "me" },
      "users/me": { nickname: "" },
    });
    assert.equal(await claim(db, "me", "셋"), true);
    assert.deepEqual(db.reservations(), { 셋: "me" });
  });

  it("띄어쓰기·대소문자만 바꾸면 같은 예약을 그대로 쓴다", async () => {
    const db = fakeDb({ "nicknames/kimdev": { uid: "me" } });
    assert.equal(await claim(db, "me", "Kim Dev"), true);
    assert.deepEqual(db.reservations(), { kimdev: "me" });
    assert.equal(db.user("me").nickname, "Kim Dev");
  });

  it("내 문서의 닉네임이 문서 ID로 못 쓰는 값(소셜 이름의 /)이어도 바꿀 수 있다", async () => {
    const db = fakeDb({ "users/me": { nickname: "Kim/Dev" } });
    assert.equal(await claim(db, "me", "영희"), true);
    assert.deepEqual(db.reservations(), { 영희: "me" });
  });
});

describe("nicknameReservationsOf", () => {
  it("그 사용자의 예약만 모두 찾는다", async () => {
    const db = fakeDb({
      "nicknames/하나": { uid: "me" },
      "nicknames/둘": { uid: "me" },
      "nicknames/셋": { uid: "other" },
    });
    const { docs } = await nicknameReservationsOf(db, "me").get();
    assert.deepEqual(docs.map((doc) => doc.id), ["하나", "둘"]);
  });
});

describe("isUsableNicknameId", () => {
  const usable = (nickname) => isUsableNicknameId(normalizeNickname(nickname));

  it("보통 닉네임은 쓸 수 있다", () => {
    for (const nickname of ["철수", "Kim Dev", "a.b", "_나_", "불꽃🔥"]) {
      assert.equal(usable(nickname), true, nickname);
    }
  });

  it("빈 값과 Firestore 문서 ID로 못 쓰는 값은 거절한다", () => {
    for (const nickname of ["", "   ", "Kim/Dev", "/", ".", ". .", "__a__"]) {
      assert.equal(usable(nickname), false, JSON.stringify(nickname));
    }
  });
});
