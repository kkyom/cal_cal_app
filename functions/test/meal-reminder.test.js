const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { test } = require("node:test");

const {
  LUNCH,
  DINNER,
  MEAL_REMINDER_SCHEDULE,
  mealReminderSlotAt,
  mealSlotHasRecord,
  uidsSharingTokens,
  assignTokenOwners,
  mealReminderMessage,
} = require("../meal-reminder.js");
const { MEAL_REMINDER_BODIES, mealReminderBodyFor } = require("../reminder-copy.js");

const food = { name: "김밥", kcal: 400 };
const day = (foodsByName) => ({
  entries: ["아침", "점심", "저녁"].map((name) => ({
    name,
    isFixed: true,
    foods: foodsByName[name] ?? [],
  })),
});

test("12시 30분과 18시 30분에 깨어난다", () => {
  assert.equal(MEAL_REMINDER_SCHEDULE, "30 12,18 * * *");
});

test("깨어난 시각(서울)으로 끼니를 고른다", () => {
  assert.equal(mealReminderSlotAt(new Date("2026-12-25T12:30:00+09:00")), LUNCH);
  assert.equal(mealReminderSlotAt(new Date("2026-12-25T18:30:00+09:00")), DINNER);
  // 예약이 몇 분 늦게 깨어나도 같은 끼니다.
  assert.equal(mealReminderSlotAt(new Date("2026-12-25T12:41:00+09:00")), LUNCH);
});

test("그 끼니 칸이 비었는지만 본다", () => {
  const breakfastOnly = day({ 아침: [food] });
  assert.equal(mealSlotHasRecord(breakfastOnly, LUNCH), false);
  assert.equal(mealSlotHasRecord(breakfastOnly, DINNER), false);

  const lunchOnly = day({ 점심: [food] });
  assert.equal(mealSlotHasRecord(lunchOnly, LUNCH), true);
  assert.equal(mealSlotHasRecord(lunchOnly, DINNER), false);
});

test("이름을 점심으로 바꾼 추가 식사도 점심으로 본다", () => {
  const data = { entries: [{ name: " 점심 ", isCustomNamed: true, foods: [food] }] };
  assert.equal(mealSlotHasRecord(data, LUNCH), true);
});

test("문서가 없거나 모양이 달라도 빈 칸으로 본다", () => {
  for (const data of [undefined, {}, { entries: "x" }, { entries: [null, { name: "점심" }] }]) {
    assert.equal(mealSlotHasRecord(data, LUNCH), false);
  }
});

test("앱의 고정 식사 이름과 같다", () => {
  const source = fs.readFileSync(
    path.join(__dirname, "..", "..", "lib", "firestore_service.dart"),
    "utf8",
  );
  const names = source.match(/_defaultMealNames = \[(.*?)\]/)?.[1];
  assert.ok(names?.includes(`'${LUNCH.mealName}'`));
  assert.ok(names?.includes(`'${DINNER.mealName}'`));
});

test("끼니에 맞는 문구를 담고 3시간 뒤에는 버린다", () => {
  const now = new Date("2026-12-25T12:30:00+09:00");
  const message = mealReminderMessage({
    token: "t",
    slot: LUNCH,
    dateKey: "2026-12-25",
    now,
  });
  assert.equal(message.token, "t");
  assert.equal(message.notification.title, "불꽃이");
  assert.ok(MEAL_REMINDER_BODIES.lunch.includes(message.notification.body));
  assert.equal(message.android.ttl, 3 * 60 * 60 * 1000);
  assert.equal(
    message.apns.headers["apns-expiration"],
    String(Date.parse("2026-12-25T15:30:00+09:00") / 1000),
  );
});

test("날마다 다음 줄로 넘어가 모든 줄을 한 번씩 쓴다", () => {
  for (const [slotKey, bodies] of Object.entries(MEAL_REMINDER_BODIES)) {
    const used = bodies.map((_, i) => mealReminderBodyFor(slotKey, `2026-12-${20 + i}`));
    assert.deepEqual([...used].sort(), [...bodies].sort());
  }
  assert.equal(mealReminderBodyFor("lunch", "?"), MEAL_REMINDER_BODIES.lunch[0]);
});

test("여러 계정에 남은 토큰은 마지막으로 쓴 계정 하나만 갖는다", () => {
  const accounts = [
    { uid: "old", tokens: ["phone", "oldPad"] },
    { uid: "now", tokens: ["phone"] },
    { uid: "other", tokens: ["otherPhone"] },
  ];
  assert.deepEqual(uidsSharingTokens(accounts), ["old", "now"]);
  const owners = assignTokenOwners(accounts, new Map([["old", 1000], ["now", 2000]]));
  assert.deepEqual(Object.fromEntries(owners), {
    now: ["phone"],
    old: ["oldPad"],
    other: ["otherPhone"],
  });
});

test("마지막 사용 시각을 몰라도 토큰 하나에는 계정 하나다", () => {
  const accounts = [
    { uid: "a", tokens: ["phone", "phone"] },
    { uid: "b", tokens: ["phone"] },
  ];
  assert.deepEqual(Object.fromEntries(assignTokenOwners(accounts, new Map())), { a: ["phone"] });
  // 한쪽만 알면 아는 쪽이다(탈퇴해 Auth 에 없는 계정이 이기지 않는다).
  assert.deepEqual(
    Object.fromEntries(assignTokenOwners(accounts, new Map([["b", 1]]))),
    { b: ["phone"] },
  );
});

test("한 계정 안에서 되풀이된 토큰은 겹친 것으로 보지 않는다", () => {
  assert.deepEqual(uidsSharingTokens([{ uid: "a", tokens: ["phone", "phone"] }]), []);
});
