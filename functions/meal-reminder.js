/**
 * 식사 기록 리마인더의 판단(언제·누구에게·무엇을). Firebase 를 부르지 않아
 * 테스트로 바로 확인한다. 읽고 보내는 일은 index.js 의 sendDailyReminderPush 가
 * 한다.
 */
const { MEAL_REMINDER_TITLE, mealReminderBodyFor } = require("./reminder-copy");

/** 낮 12시 30분과 저녁 6시 30분(unix-cron, Asia/Seoul). */
const MEAL_REMINDER_SCHEDULE = "30 12,18 * * *";

/** 예약 하나로 두 끼를 보내므로, 깨어난 시각이 이 시(서울)보다 앞이면 점심이다. */
const DINNER_FROM_HOUR = 15;

/**
 * 보낸 뒤 이 시간 안에 기기에 닿지 못하면 버린다. 꺼져 있던 기기가 밤이나 다음
 * 날 켜져 "점심시간이다!"를 받지 않게 한다.
 */
const MEAL_REMINDER_TTL_MS = 3 * 60 * 60 * 1000;

/** mealName 은 앱의 고정 식사 이름(lib/firestore_service.dart 의
 * _defaultMealNames)과 같아야 한다. */
const LUNCH = { key: "lunch", mealName: "점심" };
const DINNER = { key: "dinner", mealName: "저녁" };

/** 지금(서울) 챙길 끼니. */
function mealReminderSlotAt(date) {
  const hour = Number(
    new Intl.DateTimeFormat("en-US", {
      timeZone: "Asia/Seoul",
      hour: "numeric",
      hourCycle: "h23",
    }).format(date)
  );
  return hour < DINNER_FROM_HOUR ? LUNCH : DINNER;
}

/**
 * 그날 식사 문서(users/{uid}/meals/{날짜})에 그 끼니의 음식이 하나라도 있는지.
 * 간식처럼 추가한 식사도 이름을 "점심"으로 바꿨으면 점심으로 본다.
 */
function mealSlotHasRecord(data, slot) {
  const entries = data?.entries;
  if (!Array.isArray(entries)) return false;
  return entries.some(
    (m) =>
      typeof m?.name === "string" &&
      m.name.trim() === slot.mealName &&
      Array.isArray(m.foods) &&
      m.foods.length > 0
  );
}

/** 둘 이상의 계정에 함께 등록된 토큰을 가진 계정들의 uid. */
function uidsSharingTokens(accounts) {
  const uidsByToken = new Map();
  for (const { uid, tokens } of accounts) {
    for (const token of new Set(tokens)) {
      uidsByToken.set(token, [...(uidsByToken.get(token) ?? []), uid]);
    }
  }
  const shared = [...uidsByToken.values()].filter((uids) => uids.length > 1);
  return [...new Set(shared.flat())];
}

/**
 * 토큰마다 주인 계정 하나를 정해 uid → 토큰 목록으로 돌려준다. 폰 하나에서
 * 계정을 바꿔 쓰면 로그아웃한 계정에도 같은 토큰이 남을 수 있는데, 그대로 두면
 * 한 폰에 여러 번 가고 지금 계정에 기록했어도 간다. 마지막으로 쓴 계정이
 * 주인이다(시각이 같거나 모르면 먼저 나온 계정).
 *
 * @param {{uid: string, tokens: string[]}[]} accounts
 * @param {Map<string, number>} lastUsedMs uid → 마지막으로 쓴 시각(ms)
 */
function assignTokenOwners(accounts, lastUsedMs) {
  const usedAt = (uid) => lastUsedMs.get(uid) ?? -1;
  const ownerByToken = new Map();
  for (const { uid, tokens } of accounts) {
    for (const token of tokens) {
      const owner = ownerByToken.get(token);
      if (owner === undefined || usedAt(uid) > usedAt(owner)) {
        ownerByToken.set(token, uid);
      }
    }
  }
  const tokensByUid = new Map();
  for (const [token, uid] of ownerByToken) {
    tokensByUid.set(uid, [...(tokensByUid.get(uid) ?? []), token]);
  }
  return tokensByUid;
}

/** 기기 하나에 보낼 FCM 메시지. dateKey 는 서울 기준 "YYYY-MM-DD". */
function mealReminderMessage({ token, slot, dateKey, now }) {
  const expiresAtSeconds = Math.floor(
    (now.getTime() + MEAL_REMINDER_TTL_MS) / 1000
  );
  return {
    token,
    notification: {
      title: MEAL_REMINDER_TITLE,
      body: mealReminderBodyFor(slot.key, dateKey),
    },
    android: { ttl: MEAL_REMINDER_TTL_MS },
    apns: { headers: { "apns-expiration": String(expiresAtSeconds) } },
  };
}

module.exports = {
  LUNCH,
  DINNER,
  MEAL_REMINDER_SCHEDULE,
  MEAL_REMINDER_TTL_MS,
  mealReminderSlotAt,
  mealSlotHasRecord,
  uidsSharingTokens,
  assignTokenOwners,
  mealReminderMessage,
};
