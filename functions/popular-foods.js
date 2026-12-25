/**
 * "많이 기록한 음식" 뱃지: 무엇을 세고, 어떤 음식에 붙이고, 검색 응답에 어떻게
 * 싣는지. 규칙과 이유는 docs/food-search-rules.md 7절에 있다.
 *
 * firebase 모듈을 불러오지 않는다(test/popular-foods.test.js가 이 파일만 부른다).
 * 기록 읽기와 저장은 index.js의 updatePopularFoods가 한다.
 */

/** 뱃지 글자. 앱은 받은 글자를 그대로 보여 주므로 여기만 고치면 바뀐다. */
const RECORD_BADGE_LABEL = "많이 기록한 음식";

/** 매일 새벽 4시(서울). 기록이 거의 없는 시간이다. */
const POPULAR_FOODS_SCHEDULE = "0 4 * * *";

/** 최근 며칠의 기록을 세는지. */
const WINDOW_DAYS = 30;
/**
 * 그동안 이만큼은 기록돼야 "많이"라고 부른다. 사용자가 적은 동안은 어떤 음식도
 * 넘지 못해 뱃지가 아예 보이지 않는다.
 */
const MIN_RECORDS = 100;
/**
 * 서로 다른 사용자도 이만큼은 있어야 한다. 몇 사람이 날마다 기록한 음식에 붙거나,
 * 그 몇 사람의 기록이 드러나지 않게 하는 하한이다.
 */
const MIN_USERS = 20;
/** 하한을 넘은 음식이 많으면 기록 횟수가 많은 순으로 이만큼만 붙인다. */
const MAX_POPULAR_FOODS = 100;

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * 최근 기록만 세는 집계. 하루치 식사 문서를 하나씩 [add]에 넣고 [pick]으로
 * 뱃지를 붙일 식품코드를 받는다.
 *
 * 식품코드가 없는 기록(직접 입력, 사진 분석, #150 전 앱의 기록)은 세지 않는다.
 */
function createFoodRecordTally() {
  const byCode = new Map();
  return {
    add(uid, mealDoc) {
      const entries = Array.isArray(mealDoc?.entries) ? mealDoc.entries : [];
      for (const entry of entries) {
        const foods = Array.isArray(entry?.foods) ? entry.foods : [];
        for (const food of foods) {
          const code = food?.sourceFoodItemJson?.foodCode;
          if (typeof code !== "string" || code === "") continue;
          const counted = byCode.get(code) ?? { records: 0, users: new Set() };
          counted.records += 1;
          counted.users.add(uid);
          byCode.set(code, counted);
        }
      }
    },
    /** 세어 본 음식 가짓수(로그용). */
    get foodCount() {
      return byCode.size;
    },
    pick({
      minRecords = MIN_RECORDS,
      minUsers = MIN_USERS,
      limit = MAX_POPULAR_FOODS,
    } = {}) {
      return [...byCode]
        .filter(
          ([, { records, users }]) =>
            records >= minRecords && users.size >= minUsers
        )
        .sort(
          ([codeA, a], [codeB, b]) =>
            b.records - a.records ||
            b.users.size - a.users.size ||
            (codeA < codeB ? -1 : 1)
        )
        .slice(0, limit)
        .map(([code]) => code);
    },
  };
}

/** 세는 기간의 첫 순간. 식사 문서의 저장 시각과 날짜를 모두 이것으로 거른다. */
function windowStart(now) {
  return new Date(now.getTime() - WINDOW_DAYS * DAY_MS);
}

/**
 * 뱃지 목록을 인스턴스 메모리에 두고 쓴다. 검색은 이 값을 기다리느라 느려지거나
 * 실패하면 안 되므로 [get]은 절대 던지지 않고, 목록이 없으면 빈 묶음을 준다.
 * - 처음: 최대 maxWaitMs만 기다린다. 늦으면 이번 응답에는 뱃지가 없다.
 * - 오래됨(ttlMs 지남): 옛 목록을 바로 주고 뒤에서 새로 읽는다.
 * - 읽기 실패: retryMs 뒤에 다시 읽는다. 그동안은 가진 목록을 쓴다.
 */
function createPopularFoodsCache({
  load,
  now = Date.now,
  ttlMs = 60 * 60 * 1000,
  retryMs = 60 * 1000,
  onError = () => {},
}) {
  let codes = null;
  let nextLoadAt = 0;
  let loading = null;

  function refresh() {
    loading ??= (async () => {
      try {
        codes = new Set(await load());
        nextLoadAt = now() + ttlMs;
      } catch (error) {
        nextLoadAt = now() + retryMs;
        onError(error);
      } finally {
        loading = null;
      }
    })();
    return loading;
  }

  return {
    async get(maxWaitMs) {
      const pending = loading ?? (now() >= nextLoadAt ? refresh() : null);
      if (codes === null && pending !== null) {
        let timer;
        await Promise.race([
          pending,
          new Promise((resolve) => {
            timer = setTimeout(resolve, maxWaitMs);
          }),
        ]);
        clearTimeout(timer);
      }
      return codes ?? new Set();
    },
  };
}

/** 검색 결과 중 뱃지를 붙일 음식에만 RECORD_BADGE를 채운다. 순서는 그대로다. */
function withRecordBadges(items, popularCodes) {
  if (popularCodes.size === 0) return items;
  return items.map((item) =>
    popularCodes.has(item.FOOD_CD)
      ? { ...item, RECORD_BADGE: RECORD_BADGE_LABEL }
      : item
  );
}

module.exports = {
  MAX_POPULAR_FOODS,
  MIN_RECORDS,
  MIN_USERS,
  POPULAR_FOODS_SCHEDULE,
  RECORD_BADGE_LABEL,
  WINDOW_DAYS,
  createFoodRecordTally,
  createPopularFoodsCache,
  windowStart,
  withRecordBadges,
};
