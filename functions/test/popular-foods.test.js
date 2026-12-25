const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const {
  MIN_RECORDS,
  MIN_USERS,
  RECORD_BADGE_LABEL,
  createFoodRecordTally,
  createPopularFoodsCache,
  findPopularFoods,
  recordWindow,
  withRecordBadges,
} = require("../popular-foods.js");

const food = (foodCode) => ({ name: "음식", sourceFoodItemJson: { foodCode } });
const day = (...foods) => ({ entries: [{ name: "점심", foods }] });
const never = () => new Promise(() => {});

test("30일에 100회 이상, 서로 다른 사용자 20명 이상인 음식만 고른다", () => {
  assert.equal(MIN_RECORDS, 100);
  assert.equal(MIN_USERS, 20);
  const tally = createFoodRecordTally();
  const record = (code, records, users) => {
    for (let i = 0; i < records; i += 1) {
      tally.add(`u${i % users}`, day(food(code)));
    }
  };
  record("딱 맞음", 100, 20);
  record("횟수 모자람", 99, 20);
  record("사람 모자람", 100, 19);
  // 한 사람이 아무리 많이 기록해도 붙지 않는다.
  record("혼자 많이", 500, 1);
  assert.deepEqual(tally.pick(), ["딱 맞음"]);
  assert.equal(tally.foodCount, 4);
});

test("기록 횟수가 많은 순으로 정해진 수까지만 고르고, 같으면 순서가 늘 같다", () => {
  const tally = createFoodRecordTally();
  tally.add("u1", day(food("B"), food("A"), food("C"), food("C")));
  tally.add("u2", day(food("B"), food("A"), food("C")));
  const low = { minRecords: 1, minUsers: 2 };
  assert.deepEqual(tally.pick({ ...low, limit: 9 }), ["C", "A", "B"]);
  assert.deepEqual(tally.pick({ ...low, limit: 1 }), ["C"]);
});

test("식품코드가 없거나 모양이 다른 기록은 건너뛴다", () => {
  const tally = createFoodRecordTally();
  tally.add("u1", day({ name: "직접 입력" }, food(""), food(3), null));
  tally.add("u1", { entries: [null, { name: "점심" }] });
  tally.add("u1", {});
  tally.add("u1", undefined);
  assert.equal(tally.foodCount, 0);
  assert.deepEqual(tally.pick({ minRecords: 1, minUsers: 1 }), []);
});

test("서울 날짜로 30일 전 0시부터 오늘까지 센다", () => {
  assert.deepEqual(recordWindow(new Date("2026-12-31T04:00:00+09:00")), {
    firstDay: "2026-12-01",
    lastDay: "2026-12-31",
    since: new Date("2026-12-01T00:00:00+09:00"),
  });
});

test("기간 안의 식사 문서만 세고, 이어 읽는 데 필요한 저장 시각도 함께 읽는다", async () => {
  const calls = [];
  const doc = (uid, id, code) => ({
    id,
    ref: { parent: { parent: { id: uid } } },
    data: () => day(food(code)),
  });
  const docs = [];
  for (let i = 0; i < 100; i += 1) {
    docs.push(doc(`u${i % 20}`, "2026-12-01", "첫날"));
    docs.push(doc(`u${i % 20}`, "2026-12-31", "오늘"));
    docs.push(doc(`u${i % 20}`, "2026-11-30", "기간 전"));
    docs.push(doc(`u${i % 20}`, "2027-01-01", "앞날"));
  }
  const query = {
    where: (...args) => (calls.push(["where", ...args]), query),
    select: (...args) => (calls.push(["select", ...args]), query),
    stream: async function* () {
      yield* docs;
    },
  };
  const result = await findPopularFoods(
    { collectionGroup: (name) => (calls.push(["group", name]), query) },
    new Date("2026-12-31T04:00:00+09:00")
  );
  assert.deepEqual(result, { codes: ["오늘", "첫날"], days: 200, foods: 2 });
  assert.deepEqual(calls, [
    ["group", "meals"],
    ["where", "updatedAt", ">=", new Date("2026-12-01T00:00:00+09:00")],
    ["select", "entries", "updatedAt"],
  ]);
});

test("고른 음식에만 뱃지 글자를 싣고, 순서와 다른 값은 그대로 둔다", () => {
  const items = [{ FOOD_CD: "A", n: 1 }, { FOOD_CD: "B", n: 2 }];
  assert.deepEqual(withRecordBadges(items, new Set(["B"])), [
    { FOOD_CD: "A", n: 1 },
    { FOOD_CD: "B", n: 2, RECORD_BADGE: RECORD_BADGE_LABEL },
  ]);
  assert.equal(withRecordBadges(items, new Set()), items);
});

test("목록을 못 읽어도 던지지 않고, 잠시 뒤에 다시 읽는다", async () => {
  let time = 0;
  let calls = 0;
  const errors = [];
  const cache = createPopularFoodsCache({
    now: () => time,
    retryMs: 100,
    onError: (e) => errors.push(e.message),
    load: async () => {
      calls += 1;
      if (calls === 1) throw new Error("끊김");
      return ["A"];
    },
  });
  assert.equal((await cache.get(50)).size, 0);
  assert.equal((await cache.get(50)).size, 0);
  assert.equal(calls, 1);
  time = 100;
  assert.deepEqual([...(await cache.get(50))], ["A"]);
  assert.deepEqual(errors, ["끊김"]);
});

test("읽기가 늦으면 정해진 시간만 기다린다", async () => {
  const cache = createPopularFoodsCache({ load: never });
  const start = Date.now();
  assert.equal((await cache.get(20)).size, 0);
  assert.ok(Date.now() - start < 1000);
});

test("한 번 늦은 읽기는 다시 기다리지 않고, 끝나면 그 목록을 쓴다", async () => {
  let finish;
  const cache = createPopularFoodsCache({
    load: () => new Promise((resolve) => (finish = resolve)),
  });
  await cache.get(20);
  const start = Date.now();
  assert.equal((await cache.get(5000)).size, 0);
  assert.ok(Date.now() - start < 1000);
  finish(["A"]);
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual([...(await cache.get(20))], ["A"]);
});

test("한꺼번에 불러도 한 번만 읽고, 오래되면 옛 목록을 바로 주며 새로 읽는다", async () => {
  let time = 0;
  const lists = [["A"], ["B"]];
  let calls = 0;
  const cache = createPopularFoodsCache({
    now: () => time,
    ttlMs: 1000,
    load: async () => lists[calls++],
  });
  await Promise.all([cache.get(50), cache.get(50)]);
  assert.equal(calls, 1);
  time = 1000;
  assert.deepEqual([...(await cache.get(50))], ["A"]);
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual([...(await cache.get(50))], ["B"]);
  assert.equal(calls, 2);
});

test("집계 쿼리의 색인이 있고, 앱이 쓰는 기본 색인도 남아 있다", () => {
  const { fieldOverrides } = JSON.parse(
    fs.readFileSync(path.join(__dirname, "../../firestore.indexes.json"), "utf8")
  );
  const meals = fieldOverrides.find(
    (o) => o.collectionGroup === "meals" && o.fieldPath === "updatedAt"
  );
  const has = (queryScope, order) =>
    meals.indexes.some((i) => i.queryScope === queryScope && i.order === order);
  assert.ok(has("COLLECTION_GROUP", "ASCENDING"));
  // 재정의하면 기본 색인이 사라진다. 앱의 기록 동기화(updatedAt >=)가 쓴다.
  assert.ok(has("COLLECTION", "ASCENDING"));
  assert.ok(has("COLLECTION", "DESCENDING"));
});
