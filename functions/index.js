const functions = require("firebase-functions/v1");
const axios = require("axios");
const admin = require("firebase-admin");
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const {
  AppStoreServerAPIClient,
  SignedDataVerifier,
  Environment,
} = require("@apple/app-store-server-library");
const {
  RAW_FOOD_OVERRIDES,
  RAW_VARIANT_SYNONYMS,
} = require("./raw-food-overrides");
const { rawFoodUnitGramsOf } = require("./raw-food-unit-weights");
const { brandDisplayNameOf } = require("./brand-overrides");
const {
  DAILY_REMINDER_TITLE,
  dailyReminderBodyFor,
} = require("./reminder-copy");
const {
  decideScanQuota,
  isSubscriptionActive,
  shouldApplyTransaction,
  subscriptionFromTransaction,
} = require("./subscription-status");
const {
  loadDataset,
  stripForMatch,
  stripHanjaAnnotations,
  removeRedundantHanja,
  forEachFoodNameMatch,
  findFoodsByName,
  foodAt,
  foodNameAt,
  foodCodeAt,
  normMakerAt,
} = require("./food-dataset");

if (!admin.apps.length) {
  admin.initializeApp();
}

// --- 음식 검색 ---
// 식약처 식품영양성분DB 전체를 함수에 번들해 메모리에서 찾는다
// (food-dataset.js, 데이터 파일은 tool/food_dataset/dump.js로 생성).
// 예전에는 검색마다 data.go.kr API를 호출했는데, 호출당 4초 안팎으로
// 느린 데다 클라우드 IP에서 간헐적으로 타임아웃이 나서 걷어냈다
// (경과: docs/food-search-latency-log.md).
const MIN_TOKEN_LEN = 2;
// 한 검색에서 이름으로 조회할 검색어 수: 전체 문장 + 가장 긴 토큰.
const MAX_NAME_QUERIES = 2;
const MAX_RESULT_ITEMS = 20;
// 순위를 매길 때 결과 수의 몇 배를 뽑을지. 같은 제품이 제조사마다 여러
// 행으로 들어 있어서, 합친 뒤에도 결과 수를 채우려면 더 뽑아야 한다.
const RANK_OVERFETCH = 3;
// 검색어 길이 상한. 누구나 부를 수 있는 함수라, 수만 자짜리 검색어로 CPU를
// 붙잡아 두지 못하게 한다(정상 검색어는 길어야 수십 자).
const MAX_QUERY_LENGTH = 100;
// 대표 항목(제조사 없는 음식·원재료)에 주는 랭킹 가점. 전체 35만 건 중
// 32만 건이 가공식품이라, 가점이 없으면 "밥"을 쳤을 때 김밥·찰밥보다
// "밥꽃…" 같은 제품명이 먼저 나온다. 크기는 "이름에 포함된 대표 항목
// (1000+4500)"이 "이름이 검색어로 시작하는 제품(5000)"보다 위, "이름이
// 정확히 같은 제품(10000)"보다는 아래가 되도록 잡았다.
const GENERIC_FOOD_BONUS = 4500;
// 이름을 단어로 나누는 구분자. 가점을 줄 때 일치 위치가 단어 경계에
// 닿는지 볼 때 쓴다.
const WORD_SEPARATORS = /[\s_,()/]+/;

function foodNameOf(row) {
  return String(
    row?.FOOD_NM_KR ||
      row?.DESC_KOR ||
      row?.PRDLST_NM ||
      row?.RCP_NM ||
      ""
  ).trim();
}

/** 식품코드 첫 글자: D=음식, R=원재료성, P=가공식품. */
function isRawIngredient(row) {
  return String(row?.FOOD_CD ?? "").startsWith("R");
}

/**
 * 제조사 없는 음식·원재료인가. 음식(D)이라도 약 8할은 프랜차이즈 메뉴라
 * 제조사가 붙어 있으므로, 코드만 보지 않고 제조사가 비었는지도 본다.
 */
function isGenericFoodAt(index) {
  return /^[DR]/.test(foodCodeAt(index)) && normMakerAt(index) === "";
}

/**
 * 원본 이름의 단어 경계가 비교용 이름(특수문자 제거)에서 몇 번째 글자인지.
 * 덧붙인 한자는 나누기 전에 지운다. 괄호로 나누면 "(辛)"이 "辛" 한 단어가
 * 되어 "신"으로 읽히는데, 이름 전체를 정리할 때는 지워지므로 길이가 어긋난다.
 */
function wordEdgeOffsets(rawName) {
  const edges = new Set([0]);
  let pos = 0;
  for (const part of removeRedundantHanja(rawName).split(WORD_SEPARATORS)) {
    pos += stripForMatch(part).length;
    edges.add(pos);
  }
  return edges;
}

/**
 * needle이 단어의 처음이나 끝에 닿게 들어 있는가. "김밥"의 "밥", "배추전"의
 * "배"는 닿지만, "채소 주스"의 "소주"처럼 두 단어에 걸친 우연한 일치는
 * 닿지 않는다.
 */
function touchesWordEdge(nNorm, edges, needle) {
  for (
    let at = nNorm.indexOf(needle);
    at >= 0;
    at = nNorm.indexOf(needle, at + 1)
  ) {
    if (edges.has(at) || edges.has(at + needle.length)) return true;
  }
  return false;
}

function makerNameOf(row) {
  return String(row?.MAKER_NM || row?.MAKER_NAME || "").trim();
}

/**
 * 식약처 DB 원본 표기("달걀_난백_삶은것" 등)의 "_"는 화면에 노출하지
 * 않는다. 괄호 안에 덧붙인 한자도 뺀다("신(辛)라면" → "신라면"). 괄호
 * 밖의 한자("辛당동")는 상품명의 일부라 그대로 둔다. 클라이언트에
 * 내려주기 직전에 이름 관련 필드만 정리한다. 같은 식품 합치기도 이
 * 이름으로 비교하므로, "신(辛)라면"과 "신라면"은 값이 같으면 합쳐진다.
 */
function cleanDisplayText(value) {
  if (typeof value !== "string") return value;
  return stripHanjaAnnotations(value)
    .replace(/_/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function sanitizeItemForDisplay(item) {
  // Firestore는 undefined 필드를 허용하지 않으므로, 원래 없던 필드에
  // undefined를 새로 추가하지 않도록 존재하는 문자열 필드만 덮어쓴다.
  const sanitized = { ...item };
  for (const key of ["FOOD_NM_KR", "DESC_KOR", "PRDLST_NM", "RCP_NM"]) {
    if (typeof sanitized[key] === "string") {
      sanitized[key] = cleanDisplayText(sanitized[key]);
    }
  }
  sanitized.BRAND_DISPLAY = brandDisplayOf(item);
  return sanitized;
}

/**
 * 원재료 행에 1개 무게(식품중량 Z10500)를 채운다. 원재료 행은 이 값이 비어
 * 있어 앱이 100g을 1개로 보여 주기 때문이다(raw-food-unit-weights.js).
 * UNIT_NAME은 이 무게가 "1개"라는 표시로, 앱 목록이 "1개(55g)"로 보여
 * 준다(예전 앱은 무시하고 "55g"으로 보여 준다).
 * 같은 식품 합치기는 Z10500을 비교하므로, 합친 뒤의 결과에만 적용한다.
 */
function withRawUnitWeight(item) {
  if (!isRawIngredient(item)) return item;
  if (String(item.Z10500 ?? "").trim() !== "") return item;
  const grams = rawFoodUnitGramsOf(item.FOOD_CD);
  if (grams == null) return item;
  return { ...item, Z10500: `${grams}g`, UNIT_NAME: "개" };
}

function itemDedupeKey(row) {
  const code = row?.FOOD_CD ?? row?.foodCd ?? row?.NUM;
  if (code != null && String(code).trim() !== "") return `cd:${code}`;
  return `nm:${stripForMatch(foodNameOf(row))}::${stripForMatch(
    makerNameOf(row)
  )}`;
}

// 내용으로 같은 식품인지 볼 때 빼는 필드. 이름은 따로 정리해서 비교한다.
const PRODUCT_KEY_SKIPPED_FIELDS = new Set(["FOOD_CD", "MAKER_NM", "FOOD_NM_KR"]);
// 영양 수치 필드(AMT_NUM1 에너지, AMT_NUM3 단백질 등). 비교할 때 반올림한다.
const NUTRIENT_FIELD = /^AMT_NUM\d+$/;
// 식이섬유. 값이 비어 있는 행이 많아서, 한쪽만 비어 있으면 같은 식품으로 본다.
const FIBER_FIELD = "AMT_NUM8";

/** 앱(FoodItem.fromApiRow의 firstStr)처럼 빈 값·"null"·"-"는 값이 없다고 본다. */
function hasFieldValue(value) {
  const text = String(value ?? "").trim();
  return text !== "" && text !== "-" && text.toLowerCase() !== "null";
}

/** 소수 첫째 자리까지 반올림한 값(15.38과 15.39는 둘 다 "15.4"). */
function roundedNutrient(value) {
  const number = Number(String(value).replace(/,/g, ""));
  return Number.isFinite(number)
    ? String(Math.round(number * 10) / 10)
    : String(value).trim();
}

/**
 * 같은 제품이 여러 행으로 등록된 경우(위탁 생산으로 제조사마다 따로
 * 등록되거나, 같은 제조사가 거의 같은 값으로 다시 등록한 경우)를 묶는 기준.
 * key가 같고 식이섬유(fiber)가 맞으면 같은 식품이다.
 * - 식품코드·제조사를 뺀 필드를 비교한다. 앱이 쓰지 않는 차이는 무시한다.
 *   - 영양 수치는 소수 첫째 자리까지 반올림해 비교한다(15.38과 15.39).
 *   - 1회 섭취참고량(NUTRI_AMOUNT_SERVING)은 식품중량(Z10500)이 있으면
 *     무시한다. 앱은 식품중량이 있으면 이 값을 쓰지 않는다.
 *   - 식이섬유는 key에서 빼고 fiber로 따로 돌려준다. 한쪽이 비어 있으면
 *     같은 식품이고, 양쪽 값이 다르면 다른 식품이다(dedupeItems가 판단).
 * - 이름은 앱이 보여 주는 표시 이름(cleanDisplayText)을 그대로 비교한다.
 *   마이 식단이 같은 음식을 가리는 기준(MyDietItem.sameFood)도 표시
 *   이름 완전 일치라서, 이보다 느슨하게(특수문자·대소문자 무시) 묶으면
 *   별을 눌러 둔 행이 다른 이름의 행에 묻혀 사라진다.
 */
function productIdentity(row) {
  const hasProductWeight = hasFieldValue(row.Z10500);
  const fields = [];
  let fiber = "";
  for (const key of Object.keys(row)) {
    if (PRODUCT_KEY_SKIPPED_FIELDS.has(key)) continue;
    if (!hasFieldValue(row[key])) continue;
    if (key === "NUTRI_AMOUNT_SERVING" && hasProductWeight) continue;
    const value = NUTRIENT_FIELD.test(key)
      ? roundedNutrient(row[key])
      : String(row[key]).trim();
    if (key === FIBER_FIELD) fiber = value;
    else fields.push([key, value]);
  }
  fields.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  return {
    key: JSON.stringify([cleanDisplayText(foodNameOf(row)), fields]),
    fiber,
  };
}

/** 값이 있는 내용 필드 수. 대표 행을 고를 때 빈칸이 적은 행을 고른다. */
function filledFieldCount(row) {
  return Object.keys(row).filter(
    (key) => !PRODUCT_KEY_SKIPPED_FIELDS.has(key) && hasFieldValue(row[key])
  ).length;
}

/** 제조사 없는 음식·원재료 행인가(isGenericFoodAt의 행 버전). */
function isGenericFoodRow(row) {
  return (
    /^[DR]/.test(String(row?.FOOD_CD ?? "")) &&
    stripForMatch(makerNameOf(row)) === ""
  );
}

/**
 * 묶음의 대표로 a가 b보다 나은가. 검색어마다 대표가 바뀌면 마이 식단의
 * 별이 검색어에 따라 켜졌다 꺼졌다 하므로(반올림으로 합친 행은 값이 조금
 * 다르다), 검색 순위는 보지 않고 행의 데이터만 본다.
 * ① 제조사 없는 음식·원재료 행 ② 브랜드를 보여 주는 행 ③ 빈칸이 적은 행
 * ④ 식품코드가 작은 행.
 * ①이 먼저인 이유: 대표 항목은 순위 가점(GENERIC_FOOD_BONUS)을 받아 같은
 * 묶음의 가공식품보다 한참 위에 있다. 검색어에 따라 가공식품 행은 뽑힌
 * 후보에 들기도 하고 빠지기도 하는데, 대표 항목은 늘 들어 있다. 그래서
 * 대표 항목을 먼저 고르면 어떤 검색어로 찾아도 같은 행이 대표가 된다.
 */
function isBetterRepresentative(a, b) {
  const aGeneric = isGenericFoodRow(a.item);
  if (aGeneric !== isGenericFoodRow(b.item)) return aGeneric;
  if (Boolean(a.brand) !== Boolean(b.brand)) return Boolean(a.brand);
  if (a.filled !== b.filled) return a.filled > b.filled;
  return String(a.item.FOOD_CD ?? "") < String(b.item.FOOD_CD ?? "");
}

function brandDisplayOf(row) {
  return brandDisplayNameOf({
    foodName: foodNameOf(row),
    makerNm: makerNameOf(row),
  });
}

/**
 * 이름 조회에 쓸 검색어 후보 전체 목록(잘라내지 않음): 전체 문장 + 공백 토큰(긴 것 우선).
 * 실제로 몇 개를 쓸지는 호출부(searchFoodItems)가 결정한다.
 */
function buildSearchQueryCandidates(query) {
  const trimmed = query.trim().replace(/\s+/g, " ");
  const tokens = trimmed
    .split(/\s+/)
    .filter((t) => stripForMatch(t).length >= MIN_TOKEN_LEN);
  const queries = [];
  const seen = new Set();
  const add = (q) => {
    const k = String(q ?? "").trim();
    if (!k || seen.has(k)) return;
    seen.add(k);
    queries.push(k);
  };
  add(trimmed);
  [...tokens]
    .sort((a, b) => b.length - a.length)
    .forEach(add);
  return queries;
}

/** 점수 내림차순으로 limit개만 유지한다. 동점이면 먼저 넣은 쪽(DB 등록순)이 앞. */
function insertTopScore(top, index, score, limit) {
  if (top.length === limit && score <= top[top.length - 1].score) return;
  let at = top.length;
  while (at > 0 && top[at - 1].score < score) at--;
  top.splice(at, 0, { index, score });
  if (top.length > limit) top.pop();
}

/**
 * 이름으로 찾아 특수문자 무시 기준으로 엄격 필터·정렬한 상위 limit건.
 * - 노출: 정규화 전체 검색어가 이름에 포함, 또는 모든 토큰이 이름에 포함
 * - 부분 토큰만 맞는 항목은 제외
 * - 정렬: 완전 일치 → 접두 일치 → 포함, 제조사 일치 시 소폭 가점.
 *   제조사 없는 음식·원재료는 일치 위치가 단어 경계에 닿을 때 한 단계 위
 *   제품과 겨룰 만큼 가점을 준다(GENERIC_FOOD_BONUS).
 *
 * 조회는 "전체 문장 + 가장 긴 토큰" 둘로 충분하다: 통과하는 항목은 전체
 * 문장을 포함하거나 모든 토큰을 포함하는데, 후자는 반드시 가장 긴 토큰도
 * 포함한다. 건수 제한 없이 전체를 훑으므로 둘의 합집합이 통과 가능한 전부다.
 */
function rankFoodsByName(query, limit) {
  const qNorm = stripForMatch(query);
  const tokens = [
    ...new Set(
      query
        .trim()
        .split(/\s+/)
        .map(stripForMatch)
        .filter((t) => t.length >= MIN_TOKEN_LEN)
    ),
  ];
  const nameQueries = buildSearchQueryCandidates(query).slice(
    0,
    MAX_NAME_QUERIES
  );

  const top = [];
  forEachFoodNameMatch(nameQueries, (index, nNorm) => {
    const fullHit = qNorm.length > 0 && nNorm.includes(qNorm);
    const allTokens =
      tokens.length > 0 && tokens.every((t) => nNorm.includes(t));
    if (!fullHit && !allTokens) return;

    const exact = qNorm.length > 0 && nNorm === qNorm;
    const prefix = !exact && qNorm.length > 0 && nNorm.startsWith(qNorm);
    const makerNorm = normMakerAt(index);
    const makerFullHit = qNorm.length > 0 && makerNorm.includes(qNorm);
    const makerTokenHits = tokens.filter((t) => makerNorm.includes(t)).length;

    let score = 0;
    if (exact) score += 10000;
    else if (prefix) score += 5000;
    else if (fullHit) score += 1000;
    if (allTokens) score += 100;
    if (makerFullHit) score += 50;
    score += makerTokenHits * 15;
    if (isGenericFoodAt(index)) {
      const edges = wordEdgeOffsets(foodNameAt(index));
      const onWordEdge = fullHit
        ? touchesWordEdge(nNorm, edges, qNorm)
        : tokens.every((t) => touchesWordEdge(nNorm, edges, t));
      if (onWordEdge) score += GENERIC_FOOD_BONUS;
    }
    // 동점이면 짧은 이름이 위로
    score -= Math.min(nNorm.length, 200) * 0.01;
    insertTopScore(top, index, score, limit);
  });

  return top.map((entry) => foodAt(entry.index));
}

// 검색어에 "삶은/구운/찐/볶은/튀김" 같은 상태 표현이 있으면, DB는 그
// 상태의 원재료 표제어("달걀_삶은것" 등)를 따로 갖고 있는 경우가 많다.
// 접미사가 여러 형태로 갈리는 경우(예: 구운것/구운것(팬)/구운것(오븐))엔
// 공통 부분만으로 조회해 한 번에 다 받아오고(이름 부분 문자열 조회),
// acceptSuffixes 중 하나라도 정확히 일치하면 채택한다.
const STATE_RULES = [
  { pattern: /삶은(것)?/, querySuffix: "삶은것", acceptSuffixes: ["삶은것"] },
  { pattern: /찐(것)?/, querySuffix: "찐것", acceptSuffixes: ["찐것"] },
  { pattern: /볶은(것)?/, querySuffix: "볶은것", acceptSuffixes: ["볶은것"] },
  {
    pattern: /튀김|튀긴(것)?/,
    querySuffix: "튀",
    acceptSuffixes: ["튀김", "튀긴것"],
  },
  {
    pattern: /구운(것)?/,
    querySuffix: "구운것",
    acceptSuffixes: ["구운것", "구운것(팬)", "구운것(오븐)"],
  },
];
const DEFAULT_STATE_RULE = { querySuffix: "생것", acceptSuffixes: ["생것"] };

function findRawFoodOverride(query) {
  const qNorm = stripForMatch(query);
  if (!qNorm) return null;
  return (
    RAW_FOOD_OVERRIDES.find((row) =>
      row.queries.some((q) => stripForMatch(q) === qNorm)
    ) ?? null
  );
}

function applyDisplayName(item, displayName) {
  const name = String(displayName ?? "").trim();
  if (!name) return item;
  return { ...item, FOOD_NM_KR: name };
}

/**
 * override.apiName으로 조회한 뒤 그 이름과 정확히 맞는 행만 채택한다.
 */
function findRawFoodOverrideItem(override, originalQuery) {
  if (!override) return null;
  const { apiName, displayName } = override;
  const want = stripForMatch(apiName);
  const match = findFoodsByName(apiName).find(
    (it) => isRawIngredient(it) && stripForMatch(foodNameOf(it)) === want
  );
  if (!match) return null;
  const name =
    (displayName && String(displayName).trim()) ||
    originalQuery.trim().replace(/\s+/g, " ");
  return applyDisplayName(match, name);
}

/**
 * 짧은 순수 식재료명 검색일 때만 원재료 상태 변형(예: "사과_생것",
 * "달걀_삶은것")을 추가로 조회해 최상단에 고정한다. 식약처 DB는 원재료
 * 항목을 상태 접미사로 등록해 두는데, 일반 랭킹만으로는 같은 단어로
 * 시작하는 수많은 가공식품에 묻힌다. 가공식품/조리식품 형태를 가리키는
 * 검색어(가루/즙/주스/잼/통조림/냉동/건조)는 제외한다.
 */
function buildRawVariantQuery(query) {
  const trimmed = query.trim().replace(/\s+/g, "");
  if (!trimmed) return null;
  // 상태 접미사는 한글 식재료명 관례이므로 한글이 없는 검색어(영문
  // 브랜드명 등)는 애초에 매치될 리 없어 API 호출을 아낀다.
  if (!/\p{Script=Hangul}/u.test(trimmed)) return null;
  if (/가루|분말|즙|주스|잼|통조림|냉동|건조/.test(trimmed)) return null;

  const stateRule =
    STATE_RULES.find((rule) => rule.pattern.test(trimmed)) ??
    DEFAULT_STATE_RULE;
  const foodPart =
    stateRule === DEFAULT_STATE_RULE
      ? trimmed
      : trimmed.replace(stateRule.pattern, "");

  // 이 트릭은 정확 일치(또는 엄격한 3세그먼트 품종 매치)로만 채택되므로
  // 오탐 위험이 없어, 다단어 토큰화용 MIN_TOKEN_LEN(2)과 달리 1글자
  // 식재료명("밤", "배" 등)도 허용한다.
  const normalized = stripForMatch(foodPart);
  if (normalized.length < 1 || normalized.length > 8) return null;

  const canonical = RAW_VARIANT_SYNONYMS[foodPart] || foodPart;
  return {
    apiQuery: `${canonical}_${stateRule.querySuffix}`,
    canonical,
    acceptSuffixes: stateRule.acceptSuffixes,
  };
}

// 대표 표제어가 없고 품종별로만 나뉜 식재료(예: 옥수수_단옥수수_생것/
// 메옥수수_생것/찰옥수수_생것)를 자동으로 나열할 때 보여줄 최대 개수.
// RAW_FOOD_OVERRIDES에 수동으로 대표 품종을 지정해 둔 식재료는 이 자동
// 나열을 안 타고 그 지정된 항목 하나만 나온다.
const MAX_VARIETY_CANDIDATES = 3;

/**
 * 상태 변형(예: "_생것") 조회 결과를 두 단계로 채택한다.
 * 1) acceptSuffixes(대표 표제어 + 접미사)와 정확히 일치하는 단일 항목이
 *    있으면 그것만 채택하고, 사용자에게는 검색한 단어 그대로 보여준다.
 * 2) 정확 일치가 없으면, "{대표명}_{품종}_{접미사}"처럼 정확히 3세그먼트
 *    이고 첫 세그먼트가 대표명과 정확히 같은 항목(품종 분화)을 최대
 *    MAX_VARIETY_CANDIDATES개까지 채택한다 — 임의로 하나를 골라 검색어로
 *    뭉개지 않고, 품종명만 보여준다(오탐 방지: 대표 표제어와 무관한
 *    복합어는 첫 세그먼트 완전 일치 조건에서 걸러진다). 이 매칭 방식은
 *    부분 문자열 검색 특성상 품종명이 대표명을 포함하는 경우에만 걸리므로
 *    (예: "단옥수수"는 "옥수수"를 포함), 품종명만 보여줘도 대표명과
 *    동떨어지지 않는다.
 * 둘 다 없으면 빈 배열.
 */
function findRawVariantCandidates(rawVariant, originalQuery) {
  if (!rawVariant) return [];
  const { apiQuery, canonical, acceptSuffixes } = rawVariant;
  // 원재료 표제어만 고정 대상이다. 특수문자를 떼고 비교하다 보니 이름이
  // 우연히 같은 가공식품("야채튀김" 제품 등)도 걸리는데, 그런 행을 최상단에
  // 올리고 이름까지 바꿔 보여주면 안 된다.
  const items = findFoodsByName(apiQuery).filter(isRawIngredient);
  const displayPrefix = originalQuery.trim().replace(/\s+/g, " ");

  const acceptableNorms = acceptSuffixes.map((suffix) =>
    stripForMatch(`${canonical}${suffix}`)
  );
  const exactMatch = items.find((it) =>
    acceptableNorms.includes(stripForMatch(foodNameOf(it)))
  );
  if (exactMatch) {
    // 상태 접미사(및 동의어 치환)는 내부 처리일 뿐이라 사용자에게는
    // 검색한 단어 그대로 보여준다.
    return [applyDisplayName(exactMatch, displayPrefix)];
  }

  const acceptSuffixNorms = acceptSuffixes.map((s) => stripForMatch(s));
  const varieties = [];
  for (const it of items) {
    // 구분자는 "_"와 ","가 섞여 있다(현재 원재료 표제어는 "옥수수,
    // 단옥수수, 생것"처럼 쉼표를 쓴다).
    const segments = foodNameOf(it)
      .split(/[_,]/)
      .map((s) => s.trim());
    if (segments.length !== 3) continue;
    if (segments[0] !== canonical) continue;
    if (!acceptSuffixNorms.includes(stripForMatch(segments[2]))) continue;
    varieties.push(applyDisplayName(it, segments[1]));
    if (varieties.length >= MAX_VARIETY_CANDIDATES) break;
  }
  return varieties;
}

/**
 * 같은 식품을 한 번만 남긴다. 아래 둘 중 하나라도 맞으면 같은 식품이다.
 * - 식품코드: 고정 항목은 이름을 검색어로 바꿔 보여 주므로 내용으로는
 *   원래 행과 겹치지 않는다. 같은 행이 순위 결과에 또 나오면 코드로 거른다.
 * - 내용(productIdentity): key가 같고, 식이섬유가 같거나 한쪽이 비었다.
 * 묶음은 가장 먼저(순위가 높게) 나온 행의 자리에 남고, 보여 줄 행은
 * isBetterRepresentative로 고른다. 앞쪽 pinnedCount개(고정 항목)가 든
 * 묶음은 고정 항목을 그대로 보여 준다.
 */
function dedupeItems(items, pinnedCount = 0) {
  const groups = [];
  const slotByCode = new Map();
  const slotsByProduct = new Map();
  items.forEach((item, i) => {
    const codeKey = itemDedupeKey(item);
    const { key, fiber } = productIdentity(item);
    const productSlots = slotsByProduct.get(key) ?? [];
    let slot = slotByCode.get(codeKey);
    if (slot === undefined) {
      slot = productSlots.find(
        (s) => !fiber || !groups[s].fiber || groups[s].fiber === fiber
      );
    }
    if (slot === undefined) {
      slot = groups.length;
      groups.push({ pinned: i < pinnedCount, fiber: "", rep: null });
    }
    slotByCode.set(codeKey, slot);
    if (!productSlots.includes(slot)) {
      slotsByProduct.set(key, [...productSlots, slot]);
    }

    const group = groups[slot];
    if (fiber && !group.fiber) group.fiber = fiber;
    const member = {
      item,
      brand: brandDisplayOf(item),
      filled: filledFieldCount(item),
    };
    if (!group.rep) group.rep = member;
    else if (!group.pinned && isBetterRepresentative(member, group.rep)) {
      group.rep = member;
    }
  });
  return groups.map((group) => group.rep.item);
}


/** 클라이언트의 기존 파서가 읽을 수 있는 형태로 감싼다. */
function wrapItemsAsClientBody(items) {
  return {
    response: {
      header: { resultCode: "00", resultMsg: "OK" },
      body: { items },
    },
  };
}

function searchFoodItems(query) {
  const override = findRawFoodOverride(query);
  // 예외 표제어가 있으면 "{검색어}_생것" 추정 조회는 생략한다.
  const rawVariant = override ? null : buildRawVariantQuery(query);

  // 예외 표제어 → 상태 변형 정확 매치/품종 후보 순으로 최상단에 고정한다.
  const pinned = [
    findRawFoodOverrideItem(override, query),
    ...findRawVariantCandidates(rawVariant, query),
  ].filter(Boolean);
  // 같은 식품을 합치면 수가 줄어드니, 합친 뒤에도 결과 수를 채우도록
  // 넉넉히 뽑는다. 그래도 모자라면 더 크게 다시 뽑는다. 뽑힌 수가 limit보다
  // 적으면 맞는 행을 다 본 것이다.
  const wanted = MAX_RESULT_ITEMS + pinned.length;
  for (let limit = wanted * RANK_OVERFETCH; ; limit *= 4) {
    const ranked = rankFoodsByName(query, limit);
    const items = dedupeItems([...pinned, ...ranked], pinned.length);
    if (items.length >= MAX_RESULT_ITEMS || ranked.length < limit) {
      return items.slice(0, MAX_RESULT_ITEMS);
    }
  }
}

exports.searchFood = functions
  .region("asia-northeast3")
  // 식품 데이터 전체(약 35만 건)를 메모리에 올리므로 기본 256MB로는 부족하다.
  .runWith({ memory: "512MB" })
  .https.onCall(async (data) => {
  // 미리 깨우기: 앱이 켜질 때와 검색 화면에 들어올 때 앱이 보낸다. 검색은
  // 하지 않고 데이터만 메모리에 올려, 뒤이은 첫 검색이 적재를 기다리지
  // 않게 한다. 이미 올라와 있으면 바로 끝난다.
  if (data?.warmup === true) {
    const warmupStart = Date.now();
    try {
      loadDataset();
    } catch (error) {
      console.error("[search] 식품 데이터 적재 실패(미리 깨우기):", error);
      throw new functions.https.HttpsError(
        "unavailable",
        "식품 정보를 불러오지 못했습니다."
      );
    }
    console.log("[timing] searchFood 미리 깨우기", {
      totalMs: Date.now() - warmupStart,
    });
    return { warmed: true };
  }

  const query = (
    data?.query ??
    data?.searchQuery ??
    data?.data?.query ??
    data?.data?.searchQuery ??
    ""
  )
    .toString()
    .trim()
    .slice(0, MAX_QUERY_LENGTH);
  if (!query) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "검색어를 입력해주세요."
    );
  }

  const handlerStart = Date.now();
  try {
    const items = searchFoodItems(query)
      .map(withRawUnitWeight)
      .map(sanitizeItemForDisplay);
    console.log("[timing] searchFood 전체 처리 시간", {
      query,
      totalMs: Date.now() - handlerStart,
      itemCount: items.length,
    });
    return wrapItemsAsClientBody(items);
  } catch (error) {
    // 데이터 파일이 없거나 깨진 경우뿐이다(배포 누락 등). 클라이언트는
    // "결과 없음"이 아니라 "불러오지 못했어요 / 다시 시도"를 띄운다.
    // 원인(서버 파일 경로 등)은 로그에만 남기고 응답에는 싣지 않는다.
    console.error("[search] 식품 데이터 검색 실패:", error);
    throw new functions.https.HttpsError(
      "unavailable",
      "식품 정보를 불러오지 못했습니다."
    );
  }
});

/**
 * 카카오 로그인 커스텀 토큰 발급.
 *
 * Firebase Auth는 카카오를 기본 제공업체로 지원하지 않으므로, 클라이언트에서
 * 카카오 SDK로 로그인해 얻은 액세스 토큰을 이 함수로 전달하면:
 *   1) 카카오 사용자 API로 액세스 토큰을 검증하고
 *   2) 카카오 회원번호 기반의 고정 uid(`kakao:{id}`)로 Firebase 사용자를 조회/생성한 뒤
 *   3) 해당 uid의 Firebase 커스텀 토큰을 발급해 반환한다.
 * 클라이언트는 반환된 커스텀 토큰으로 `signInWithCustomToken`을 호출해 로그인한다.
 */
exports.kakaoSignIn = functions
  .region("asia-northeast3")
  .https.onCall(async (data) => {
    const accessToken = (
      data?.accessToken ??
      data?.data?.accessToken ??
      ""
    )
      .toString()
      .trim();

    if (!accessToken) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "카카오 액세스 토큰이 필요합니다."
      );
    }

    let kakaoUser;
    try {
      const response = await axios.get("https://kapi.kakao.com/v2/user/me", {
        headers: { Authorization: `Bearer ${accessToken}` },
        timeout: 15000,
        validateStatus: () => true,
      });
      if (response.status !== 200) {
        throw new Error(`카카오 사용자 조회 실패 (${response.status})`);
      }
      kakaoUser = response.data;
    } catch (error) {
      console.error("카카오 토큰 검증 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "unauthenticated",
        "카카오 액세스 토큰 검증에 실패했습니다."
      );
    }

    const kakaoId = kakaoUser?.id;
    if (!kakaoId) {
      throw new functions.https.HttpsError(
        "internal",
        "카카오 사용자 ID를 확인할 수 없습니다."
      );
    }

    const uid = `kakao:${kakaoId}`;
    const email = kakaoUser?.kakao_account?.email;
    const nickname = kakaoUser?.kakao_account?.profile?.nickname;

    try {
      await admin.auth().getUser(uid);
    } catch (error) {
      if (error.code === "auth/user-not-found") {
        await admin.auth().createUser({
          uid,
          email: email || undefined,
          displayName: nickname || undefined,
        });
      } else {
        console.error("카카오 Firebase 사용자 조회/생성 실패:", error);
        throw new functions.https.HttpsError(
          "internal",
          "사용자 생성 중 문제가 발생했습니다."
        );
      }
    }

    const customToken = await admin.auth().createCustomToken(uid);
    return { customToken };
  });

const NICKNAME_MAX_LEN = 20;

/** 닉네임 중복확인/저장용 정규화: 트림 + 소문자 + 공백 제거. */
function normalizeNickname(nickname) {
  return String(nickname ?? "")
    .trim()
    .toLowerCase()
    .replace(/\s+/g, "");
}

/**
 * 닉네임 수정.
 * `nicknames/{normalized}` 컬렉션을 고유 인덱스로 써서 트랜잭션으로
 * 원자적 중복확인 + 반영을 하고, 기존 닉네임의 인덱스는 해제한다.
 * 클라이언트는 타이핑 중엔 `nicknames/{normalized}` 문서를 직접 읽어
 * (firestore.rules에서 읽기 허용) 가벼운 실시간 중복 힌트를 보여주고,
 * 실제 저장은 항상 이 함수를 거쳐 경합 상황에서도 중복을 막는다.
 */
exports.updateNickname = functions
  .region("asia-northeast3")
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const uid = context.auth.uid;
    const nickname = String(data?.nickname ?? "").trim();
    if (!nickname || nickname.length > NICKNAME_MAX_LEN) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        `닉네임을 1~${NICKNAME_MAX_LEN}자로 입력해 주세요.`
      );
    }
    const normalized = normalizeNickname(nickname);
    if (!normalized) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "닉네임을 입력해 주세요."
      );
    }

    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);
    const nicknameRef = db.collection("nicknames").doc(normalized);

    try {
      await db.runTransaction(async (tx) => {
        const [nicknameSnap, userSnap] = await Promise.all([
          tx.get(nicknameRef),
          tx.get(userRef),
        ]);
        if (nicknameSnap.exists && nicknameSnap.data().uid !== uid) {
          throw new functions.https.HttpsError(
            "already-exists",
            "이미 사용 중인 닉네임이에요."
          );
        }

        const oldNickname = userSnap.exists ? userSnap.data().nickname : null;
        if (oldNickname) {
          const oldNormalized = normalizeNickname(oldNickname);
          if (oldNormalized && oldNormalized !== normalized) {
            tx.delete(db.collection("nicknames").doc(oldNormalized));
          }
        }

        tx.set(nicknameRef, {
          uid,
          nickname,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        tx.set(userRef, { nickname }, { merge: true });
      });

      await admin.auth().updateUser(uid, { displayName: nickname });
      console.log("닉네임 수정 완료", { uid });
      return { ok: true };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("닉네임 수정 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "닉네임 수정 중 문제가 발생했습니다."
      );
    }
  });

// --- Apple 로그인 토큰 관리 (탈퇴 시 revoke 용) -----------------
// Apple Sign in with Apple 가이드라인상, 앱이 계정 삭제를 지원하면
// 삭제 시점에 Apple 쪽 토큰도 revoke해야 한다. authorizationCode는
// 1회용·5분 제한이라 탈퇴 시점엔 이미 쓸 수 없으므로, 로그인 직후
// refresh_token으로 교환해 users/{uid}에 저장해뒀다가 탈퇴 시 사용한다.

const APPLE_BUNDLE_ID = "com.kyom.calCalApp";
const APPLE_TEAM_ID = "3LDWS3M88X";

function base64url(input) {
  return Buffer.from(input).toString("base64url");
}

/** Secret Manager에 보관한 Sign in with Apple 키(.p8)로 client_secret JWT 생성. */
function createAppleClientSecret() {
  const keyId = process.env.APPLE_SIGNIN_KEY_ID;
  const privateKey = process.env.APPLE_SIGNIN_PRIVATE_KEY;
  if (!keyId || !privateKey) {
    throw new Error(
      "APPLE_SIGNIN_KEY_ID / APPLE_SIGNIN_PRIVATE_KEY가 설정되지 않았습니다. " +
        "Secret Manager에 값을 넣었는지 확인하세요."
    );
  }
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "ES256", kid: keyId };
  const payload = {
    iss: APPLE_TEAM_ID,
    iat: now,
    // 매 요청마다 새로 만들어 바로 쓰므로 길게 잡을 필요 없다.
    exp: now + 300,
    aud: "https://appleid.apple.com",
    sub: APPLE_BUNDLE_ID,
  };
  const signingInput =
    `${base64url(JSON.stringify(header))}.` +
    base64url(JSON.stringify(payload));
  const signature = crypto.sign("sha256", Buffer.from(signingInput), {
    // Secret Manager에 .p8 내용을 한 줄로 넣었을 경우를 대비해 \n을 복원.
    key: privateKey.replace(/\\n/g, "\n"),
    dsaEncoding: "ieee-p1363",
  });
  return `${signingInput}.${base64url(signature)}`;
}

/**
 * 애플 로그인 직후 클라이언트가 호출. authorizationCode를 Apple 토큰
 * 엔드포인트와 교환해 refresh_token을 받아 users/{uid}에 저장한다.
 * 실패해도 로그인 자체를 막을 필요는 없으므로 클라이언트에서 best-effort로
 * 처리한다.
 */
exports.registerAppleRefreshToken = functions
  .region("asia-northeast3")
  .runWith({ secrets: ["APPLE_SIGNIN_KEY_ID", "APPLE_SIGNIN_PRIVATE_KEY"] })
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const authorizationCode = data?.authorizationCode;
    if (!authorizationCode || typeof authorizationCode !== "string") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "authorizationCode가 필요합니다."
      );
    }

    try {
      const response = await axios.post(
        "https://appleid.apple.com/auth/token",
        new URLSearchParams({
          grant_type: "authorization_code",
          code: authorizationCode,
          client_id: APPLE_BUNDLE_ID,
          client_secret: createAppleClientSecret(),
        }).toString(),
        { headers: { "Content-Type": "application/x-www-form-urlencoded" } }
      );
      const refreshToken = response.data?.refresh_token;
      if (!refreshToken) {
        throw new Error("Apple 응답에 refresh_token이 없습니다.");
      }
      await admin
        .firestore()
        .collection("users")
        .doc(context.auth.uid)
        .set({ appleRefreshToken: refreshToken }, { merge: true });
      console.log("Apple refresh token 저장 완료", { uid: context.auth.uid });
      return { ok: true };
    } catch (error) {
      console.error(
        "Apple refresh token 등록 실패:",
        error?.response?.data ?? error?.message ?? error
      );
      throw new functions.https.HttpsError(
        "internal",
        "Apple 로그인 토큰 등록에 실패했습니다."
      );
    }
  });

/**
 * 회원 탈퇴.
 * 1) 호출자의 Firestore `users/{uid}` 및 `meals` 하위 문서,
 *    그리고 uid를 참조하는 색인 문서(nicknames, appAccountTokens,
 *    nutritionScanQuota)를 삭제하고
 * 2) Firebase Auth 사용자를 Admin SDK로 삭제한다.
 * subscriptions/{uid}는 전자상거래법상 결제 기록 보존 의무 때문에 남겨둔다.
 * Apple 로그인 사용자는 저장해둔 refresh_token으로 Apple 쪽 토큰도 revoke한다
 * (Sign in with Apple 가이드라인 요구사항). revoke 실패는 탈퇴 자체를 막지 않는다.
 * 클라이언트는 로그인된 상태에서 호출한 뒤, 로컬 소셜 세션을 정리하면 된다.
 */
exports.deleteAccount = functions
  .region("asia-northeast3")
  .runWith({ secrets: ["APPLE_SIGNIN_KEY_ID", "APPLE_SIGNIN_PRIVATE_KEY"] })
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }

    const uid = context.auth.uid;
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);

    try {
      const [mealsSnap, dataSnap, userSnap] = await Promise.all([
        userRef.collection("meals").get(),
        userRef.collection("data").get(),
        userRef.get(),
      ]);
      const userData = userSnap.data();

      let batch = db.batch();
      let ops = 0;

      const commitIfNeeded = async (force = false) => {
        if (ops === 0) return;
        if (!force && ops < 400) return;
        await batch.commit();
        batch = db.batch();
        ops = 0;
      };

      for (const doc of [...mealsSnap.docs, ...dataSnap.docs]) {
        batch.delete(doc.ref);
        ops += 1;
        await commitIfNeeded();
      }

      const nickname = userData?.nickname;
      if (nickname) {
        const nicknameRef = db
          .collection("nicknames")
          .doc(normalizeNickname(nickname));
        const nicknameSnap = await nicknameRef.get();
        if (nicknameSnap.exists && nicknameSnap.data()?.uid === uid) {
          batch.delete(nicknameRef);
          ops += 1;
          await commitIfNeeded();
        }
      }

      const appAccountToken = userData?.appAccountToken;
      if (appAccountToken) {
        batch.delete(db.collection("appAccountTokens").doc(appAccountToken));
        ops += 1;
        await commitIfNeeded();
      }

      batch.delete(db.collection(NUTRITION_SCAN_QUOTA_COLLECTION).doc(uid));
      ops += 1;
      await commitIfNeeded();

      batch.delete(userRef);
      ops += 1;
      await commitIfNeeded(true);

      const appleRefreshToken = userData?.appleRefreshToken;
      if (appleRefreshToken) {
        try {
          await axios.post(
            "https://appleid.apple.com/auth/revoke",
            new URLSearchParams({
              client_id: APPLE_BUNDLE_ID,
              client_secret: createAppleClientSecret(),
              token: appleRefreshToken,
              token_type_hint: "refresh_token",
            }).toString(),
            { headers: { "Content-Type": "application/x-www-form-urlencoded" } }
          );
          console.log("Apple 토큰 revoke 완료", { uid });
        } catch (error) {
          // revoke 실패는 탈퇴 자체를 막지 않는다 (이미 만료/철회된 토큰일 수 있음).
          console.error(
            "Apple 토큰 revoke 실패(탈퇴는 계속 진행):",
            error?.response?.data ?? error?.message ?? error
          );
        }
      }

      await admin.auth().deleteUser(uid);
      console.log("회원 탈퇴 완료", { uid });
      return { ok: true };
    } catch (error) {
      console.error("회원 탈퇴 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "회원 탈퇴 처리 중 문제가 발생했습니다."
      );
    }
  });

// --- 영양성분표 인식 (Gemini 3.1 Flash-Lite) -----------------
// gemini-2.5-flash-lite는 작은 kcal 숫자를 자주 놓쳤고,
// gemini-2.5-flash는 이 프로젝트에 더 이상 제공되지 않아(404) 쓸 수 없다.
// 3.1세대 lite로 올려 비용 부담은 적게 유지하면서 인식률 개선을 노린다.

const GEMINI_MODEL = "gemini-3.1-flash-lite";
const GEMINI_URL = `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent`;
const MAX_IMAGE_BYTES = 4 * 1024 * 1024; // callable 페이로드·비용 상한

// 생각(thinking) 수준을 직접 고정한다. 3.1 Flash-Lite는 기본값이 minimal이라
// 지금은 결과가 같지만, 모델마다 기본값이 달라(예: 3.5 Flash는 MEDIUM) 모델만
// 바꾸면 비용과 대기 시간이 몇 배로 늘 수 있다. 2026-12-16 성분표 실측:
// minimal 생각 토큰 0·약 2.5초, high 생각 토큰 610·약 17초, 인식 결과는 같았다.
const GEMINI_THINKING_CONFIG = { thinkingLevel: "minimal" };

const NUTRITION_LABEL_PROMPT = `You read a Korean packaged-food nutrition facts label (영양성분표) from a photo.
Return ONLY JSON with this exact schema:
{
  "name": string|null,
  "kcal": number|null,
  "carb": number|null,
  "protein": number|null,
  "fat": number|null,
  "fiber": number|null,
  "isPerHundred": boolean,
  "isPerPiece": boolean,
  "basisLabel": string|null,
  "basisAmount": number|null,
  "basisUnit": "g"|"ml"|"개"|"봉"|"봉지"|"포"|"팩"|null,
  "totalContentAmount": number|null,
  "totalContentUnit": "g"|"ml"|null
}

Rules:
- carb/protein/fat/fiber are grams as printed on the label. carb is total carbohydrate BEFORE subtracting fiber.
- fat means 지방 only. Do NOT use 포화지방 or 트랜스지방 as fat.
- Ignore % daily values (1일 영양성분 기준치).
- Priority for nutrient basis:
  1) If the label shows "100g당", "100그램당", or "100ml당" (e.g. "100그램당 열량(kcal) 250"), set isPerHundred=true, isPerPiece=false, basisAmount=100, basisUnit accordingly. Nutrient numbers are per 100 unit. kcal MUST be that header energy.
  2) Else if individually wrapped / per-piece text appears such as "1개당", "1봉당", "1봉지당", "1포당", "1팩당" (e.g. "1봉당 80kcal", "1개당 20g 100kcal"), set isPerPiece=true, isPerHundred=false. In this case carb/protein/fat/fiber/kcal are for ONE piece (same basis as that header). Set basisLabel to the matched text like "1개당"/"1봉당". If piece weight is given (e.g. 20g), basisAmount=that weight and basisUnit=g/ml; otherwise basisAmount=1 and basisUnit=개/봉/포/etc. kcal MUST be the per-piece energy.
  3) Else nutrient numbers are for 총 내용량: isPerHundred=false, isPerPiece=false, basisAmount=totalContentAmount, basisUnit=totalContentUnit, kcal for that amount.
- totalContentAmount is 총 내용량 when present (package total), even for per-piece labels.
- Prefer 1회 제공량 only when none of the above apply.
- name is product name if visible; otherwise null.
- kcal is required whenever any energy number is visible near 열량/칼로리/에너지 on the label — always extract it, even if the layout is unusual (line-wrapped, parenthesized unit like "열량(kcal)", or written as "약 250kcal"). Only use null for kcal if no energy number appears anywhere on the label.
- Use null for unreadable fields. Numbers must be non-negative plain numbers (no unit suffix).`;

// 위 프롬프트의 JSON 형식을 Gemini 구조화 출력(responseSchema)으로도
// 강제한다. 필드 이름이 바뀌거나 형식이 어긋나 해석에 실패하는 일을 줄인다.
// 필드를 바꿀 때는 프롬프트와 lib/nutrition_label_ocr.dart의 fromAiMap도
// 함께 맞춰야 한다.
const nullableNumber = { type: "NUMBER", nullable: true };
const NUTRITION_LABEL_RESPONSE_SCHEMA = {
  type: "OBJECT",
  properties: {
    name: { type: "STRING", nullable: true },
    kcal: nullableNumber,
    carb: nullableNumber,
    protein: nullableNumber,
    fat: nullableNumber,
    fiber: nullableNumber,
    isPerHundred: { type: "BOOLEAN" },
    isPerPiece: { type: "BOOLEAN" },
    basisLabel: { type: "STRING", nullable: true },
    basisAmount: nullableNumber,
    basisUnit: {
      type: "STRING",
      format: "enum",
      enum: ["g", "ml", "개", "봉", "봉지", "포", "팩"],
      nullable: true,
    },
    totalContentAmount: nullableNumber,
    totalContentUnit: {
      type: "STRING",
      format: "enum",
      enum: ["g", "ml"],
      nullable: true,
    },
  },
  required: [
    "name",
    "kcal",
    "carb",
    "protein",
    "fat",
    "fiber",
    "isPerHundred",
    "isPerPiece",
    "basisLabel",
    "basisAmount",
    "basisUnit",
    "totalContentAmount",
    "totalContentUnit",
  ],
};

// --- 무료 사용량 제한 ---
// scanDate/scanCount는 `nutritionScanQuota/{uid}`에 Admin SDK로만 쓴다.
// (firestore.rules에서 클라이언트 쓰기를 막아, 클라이언트가 직접 횟수를
// 조작할 수 없게 한다.) 구독 중인지는 이 문서가 아니라 `subscriptions/{uid}`
// (isPro, expiresAt)를 직접 읽어 정한다(subscription-status.js). 예전 문서에
// 남은 tier 필드는 더 이상 보지 않는다.
const NUTRITION_SCAN_QUOTA_COLLECTION = "nutritionScanQuota";
// lib/nutrition_scan_quota.dart의 kFreeDailyScanLimit과 같아야 한다. 이 값을 바꿔
// 배포하면 이미 나가 있는 앱(옛 한도를 화면에 보여 주는)에도 바로 적용되므로,
// 배포는 새 한도를 담은 앱 출시에 맞춘다.
const FREE_DAILY_SCAN_LIMIT = 5;

/** Asia/Seoul 기준 오늘 날짜(YYYY-MM-DD). 하루 한도 리셋 기준. */
function todayInSeoul() {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Seoul" }).format(
    new Date()
  );
}

/**
 * 하루 무료 한도를 확인하고, 통과하면 원자적으로 1 증가시킨다. 구독 중
 * (subscriptions/{uid}의 isPro가 켜져 있고 만료일이 지나지 않음)이면 세지
 * 않는다. 한도 초과 시 resource-exhausted를 던진다.
 *
 * 차감했으면 그 날짜(scanDate)를, 구독 중이라 차감하지 않았으면 null을
 * 돌려준다. [refundNutritionScanQuota]가 같은 날짜일 때만 되돌리는 데 쓴다.
 */
async function consumeNutritionScanQuota(uid) {
  const db = admin.firestore();
  const quotaRef = db.collection(NUTRITION_SCAN_QUOTA_COLLECTION).doc(uid);
  const subscriptionRef = db.collection("subscriptions").doc(uid);
  const today = todayInSeoul();

  return db.runTransaction(async (tx) => {
    const [quotaSnap, subscriptionSnap] = await tx.getAll(
      quotaRef,
      subscriptionRef
    );
    const decision = decideScanQuota({
      quotaData: quotaSnap.exists ? quotaSnap.data() : null,
      subscriptionData: subscriptionSnap.exists ? subscriptionSnap.data() : null,
      today,
      nowMillis: Date.now(),
      limit: FREE_DAILY_SCAN_LIMIT,
    });
    if (decision.kind === "unlimited") return null;
    if (decision.kind === "exhausted") {
      throw new functions.https.HttpsError(
        "resource-exhausted",
        `무료 이용은 하루 ${FREE_DAILY_SCAN_LIMIT}회까지예요. 내일 다시 시도해 주세요.`
      );
    }

    tx.set(
      quotaRef,
      { scanDate: today, scanCount: decision.nextCount },
      { merge: true }
    );
    return today;
  });
}

/**
 * Gemini가 오류로 응답했거나 네트워크·시간 초과로 결과를 못 받았을 때
 * [consumeNutritionScanQuota]로 차감한 1회를 되돌린다. 이런 실패는
 * Gemini 비용이 (거의) 나가지 않았는데 사용자 횟수만 줄어드는 경우다.
 *
 * 차감한 날짜([scanDate])와 지금 문서의 날짜가 같을 때만 되돌린다 —
 * 자정을 넘겨 새 날의 횟수를 깎는 일을 막는다. 실패해도 원래 오류를
 * 가리지 않도록 예외는 로그만 남긴다.
 */
async function refundNutritionScanQuota(uid, scanDate) {
  if (!scanDate) return;
  const db = admin.firestore();
  const quotaRef = db.collection(NUTRITION_SCAN_QUOTA_COLLECTION).doc(uid);
  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(quotaRef);
      const data = snap.exists ? snap.data() : {};
      if (data.scanDate !== scanDate) return;
      const count = data.scanCount || 0;
      if (count <= 0) return;
      tx.update(quotaRef, { scanCount: count - 1 });
    });
  } catch (error) {
    console.error("스캔 횟수 환불 실패:", error?.message ?? error);
  }
}

function extractGeminiJsonText(data) {
  const parts = data?.candidates?.[0]?.content?.parts;
  if (!Array.isArray(parts)) return null;
  const text = parts
    .map((p) => (typeof p?.text === "string" ? p.text : ""))
    .join("")
    .trim();
  return text || null;
}

function parseGeminiJson(text) {
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch (_) {
    const start = text.indexOf("{");
    const end = text.lastIndexOf("}");
    if (start < 0 || end <= start) return null;
    try {
      return JSON.parse(text.slice(start, end + 1));
    } catch (_) {
      return null;
    }
  }
}

/**
 * callable 요청에서 이미지(base64)와 MIME 타입을 꺼내 검증한다.
 * 영양성분표 인식과 음식 사진 분석이 같은 규칙을 쓴다.
 */
function readImagePayload(data) {
  const imageBase64 = (
    data?.imageBase64 ??
    data?.data?.imageBase64 ??
    ""
  )
    .toString()
    .replace(/^data:image\/[a-zA-Z0-9.+-]+;base64,/, "")
    .replace(/\s+/g, "");
  if (!imageBase64) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "이미지 데이터가 없습니다."
    );
  }

  const approxBytes = Math.floor((imageBase64.length * 3) / 4);
  if (approxBytes > MAX_IMAGE_BYTES) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "이미지가 너무 큽니다. 다시 촬영해 주세요."
    );
  }

  let mimeType = (
    data?.mimeType ??
    data?.data?.mimeType ??
    "image/jpeg"
  )
    .toString()
    .trim()
    .toLowerCase();
  if (!["image/jpeg", "image/jpg", "image/png", "image/webp"].includes(mimeType)) {
    mimeType = "image/jpeg";
  }
  if (mimeType === "image/jpg") mimeType = "image/jpeg";

  return { imageBase64, mimeType };
}

/**
 * 영양성분표 사진을 Gemini([GEMINI_MODEL])로 구조화 추출한다.
 *
 * data: { imageBase64: string, mimeType?: string }
 * 로그인 사용자만 호출 가능하고, 정식 앱(App Check 통과)에서만 호출 가능
 * (비용 남용 방지). App Check 미통과 요청은 여기 도달하기 전에 거부된다.
 * free 등급은 하루 [FREE_DAILY_SCAN_LIMIT]회로 제한(consumeNutritionScanQuota).
 */
exports.parseNutritionLabel = functions
  .region("asia-northeast3")
  .runWith({ timeoutSeconds: 60, memory: "512MB", enforceAppCheck: true })
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }

    const { imageBase64, mimeType } = readImagePayload(data);

    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) {
      throw new functions.https.HttpsError(
        "failed-precondition",
        "GEMINI_API_KEY가 Functions 환경변수에 없습니다."
      );
    }

    const chargedScanDate = await consumeNutritionScanQuota(context.auth.uid);

    const started = Date.now();
    try {
      const response = await axios.post(
        GEMINI_URL,
        {
          contents: [
            {
              role: "user",
              parts: [
                { text: NUTRITION_LABEL_PROMPT },
                {
                  // REST JSON은 camelCase / snake_case 모두 허용되는 경우가 많아
                  // Google AI 문서·클라이언트와 맞춘 camelCase를 쓴다.
                  inlineData: {
                    mimeType: mimeType,
                    data: imageBase64,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0,
            responseMimeType: "application/json",
            responseSchema: NUTRITION_LABEL_RESPONSE_SCHEMA,
            thinkingConfig: GEMINI_THINKING_CONFIG,
          },
        },
        {
          timeout: 45000,
          // 키를 URL(?key=)에 붙이면 프록시·오류 로그에 남기 쉬워서
          // Google 권장대로 헤더로 보낸다.
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": apiKey,
          },
          validateStatus: () => true,
        }
      );

      if (response.status >= 400) {
        const apiMsg =
          response.data?.error?.message ||
          response.data?.message ||
          `HTTP ${response.status}`;
        console.error("Gemini 영양성분표 인식 실패:", {
          status: response.status,
          apiMsg,
        });
        // Gemini 오류 응답은 과금되지 않으므로 사용자 횟수도 돌려준다.
        await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
        throw new functions.https.HttpsError(
          "internal",
          `영양성분표 인식에 실패했습니다: ${apiMsg}`
        );
      }

      const jsonText = extractGeminiJsonText(response.data);
      const parsed = parseGeminiJson(jsonText);
      if (!parsed || typeof parsed !== "object") {
        console.error("Gemini 응답 JSON 파싱 실패:", {
          preview: jsonText?.slice(0, 300),
        });
        throw new functions.https.HttpsError(
          "internal",
          "영양성분표 인식 결과를 해석하지 못했습니다."
        );
      }

      const usage = response.data?.usageMetadata;
      console.log("[timing] parseNutritionLabel", {
        uid: context.auth.uid,
        ms: Date.now() - started,
        promptTokens: usage?.promptTokenCount,
        outputTokens: usage?.candidatesTokenCount,
        thoughtsTokens: usage?.thoughtsTokenCount ?? 0,
        totalTokens: usage?.totalTokenCount,
      });

      return { ok: true, reading: parsed };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("parseNutritionLabel 예외:", error?.message ?? error);
      // 네트워크 끊김·시간 초과 등으로 결과를 받지 못했다. 응답을 받고
      // 해석만 실패한 경우(HttpsError로 위에서 다시 던짐)는 과금됐으므로
      // 되돌리지 않는다.
      await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
      throw new functions.https.HttpsError(
        "internal",
        `영양성분표 인식 중 문제가 발생했습니다: ${
          error?.message ?? "unknown"
        }`
      );
    }
  });

// --- 음식 사진 AI 분석 -------------------------------------------------
// 영양성분표가 아니라 접시·음식 사진에서 음식 종류와 먹은 양을 추정한다.
// 무료 일일 한도는 영양성분표 인식과 같은 nutritionScanQuota를 함께 쓴다.

const FOOD_PHOTO_PROMPT = `You estimate the nutrition of a meal from a photo, for a Korean calorie-tracking app.
Identify each distinct food or dish that is visible and estimate the amount that appears to be served.
Return ONLY JSON with this exact schema:
{
  "isFood": boolean,
  "foods": [
    {
      "name": string,
      "portion": string,
      "grams": number,
      "kcal": number,
      "carb": number,
      "protein": number,
      "fat": number
    }
  ]
}

Rules:
- name: common Korean food name (e.g. "김치찌개", "공기밥", "계란말이", "아메리카노"). Do not include brand names unless clearly printed.
- portion: short Korean portion description as seen (e.g. "1인분", "1공기", "2조각", "1잔").
- grams: estimated edible weight (ml for drinks) of the visible portion. Must be > 0.
- kcal/carb/protein/fat: totals for that estimated portion. carb/protein/fat are grams.
- Treat side dishes (반찬) as separate foods only when they are clearly distinct; merge tiny garnishes into the main dish.
- List at most 8 foods, largest calorie contributors first.
- If the photo does not contain food or drink, set isFood=false and foods=[].
- Numbers must be non-negative plain numbers (no unit suffix).`;

const FOOD_PHOTO_RESPONSE_SCHEMA = {
  type: "OBJECT",
  properties: {
    isFood: { type: "BOOLEAN" },
    foods: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          name: { type: "STRING" },
          portion: { type: "STRING" },
          grams: { type: "NUMBER" },
          kcal: { type: "NUMBER" },
          carb: { type: "NUMBER" },
          protein: { type: "NUMBER" },
          fat: { type: "NUMBER" },
        },
        required: ["name", "portion", "grams", "kcal", "carb", "protein", "fat"],
      },
    },
  },
  required: ["isFood", "foods"],
};

/**
 * 음식 사진을 Gemini([GEMINI_MODEL])로 분석해 음식별 추정 양·영양소를 돌려준다.
 *
 * data: { imageBase64: string, mimeType?: string }
 * 로그인 + App Check 통과 요청만 받고, free 등급은 영양성분표 인식과 합쳐
 * 하루 [FREE_DAILY_SCAN_LIMIT]회로 제한한다.
 * 반환: { ok: true, analysis: { isFood, foods: [...] } }
 */
exports.analyzeFoodPhoto = functions
  .region("asia-northeast3")
  .runWith({ timeoutSeconds: 60, memory: "512MB", enforceAppCheck: true })
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }

    const { imageBase64, mimeType } = readImagePayload(data);

    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) {
      throw new functions.https.HttpsError(
        "failed-precondition",
        "GEMINI_API_KEY가 Functions 환경변수에 없습니다."
      );
    }

    const chargedScanDate = await consumeNutritionScanQuota(context.auth.uid);

    const started = Date.now();
    try {
      const response = await axios.post(
        GEMINI_URL,
        {
          contents: [
            {
              role: "user",
              parts: [
                { text: FOOD_PHOTO_PROMPT },
                { inlineData: { mimeType: mimeType, data: imageBase64 } },
              ],
            },
          ],
          generationConfig: {
            temperature: 0,
            responseMimeType: "application/json",
            responseSchema: FOOD_PHOTO_RESPONSE_SCHEMA,
            thinkingConfig: GEMINI_THINKING_CONFIG,
          },
        },
        {
          timeout: 45000,
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": apiKey,
          },
          validateStatus: () => true,
        }
      );

      if (response.status >= 400) {
        const apiMsg =
          response.data?.error?.message ||
          response.data?.message ||
          `HTTP ${response.status}`;
        console.error("Gemini 음식 사진 분석 실패:", {
          status: response.status,
          apiMsg,
        });
        await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
        throw new functions.https.HttpsError(
          "internal",
          `음식 사진 분석에 실패했습니다: ${apiMsg}`
        );
      }

      const jsonText = extractGeminiJsonText(response.data);
      const parsed = parseGeminiJson(jsonText);
      if (!parsed || typeof parsed !== "object") {
        console.error("Gemini 음식 사진 응답 JSON 파싱 실패:", {
          preview: jsonText?.slice(0, 300),
        });
        throw new functions.https.HttpsError(
          "internal",
          "음식 사진 분석 결과를 해석하지 못했습니다."
        );
      }

      const usage = response.data?.usageMetadata;
      console.log("[timing] analyzeFoodPhoto", {
        uid: context.auth.uid,
        ms: Date.now() - started,
        foods: Array.isArray(parsed.foods) ? parsed.foods.length : 0,
        promptTokens: usage?.promptTokenCount,
        outputTokens: usage?.candidatesTokenCount,
        thoughtsTokens: usage?.thoughtsTokenCount ?? 0,
        totalTokens: usage?.totalTokenCount,
      });

      return { ok: true, analysis: parsed };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("analyzeFoodPhoto 예외:", error?.message ?? error);
      await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
      throw new functions.https.HttpsError(
        "internal",
        `음식 사진 분석 중 문제가 발생했습니다: ${
          error?.message ?? "unknown"
        }`
      );
    }
  });

// --- 하루 기록 리마인더 (매일 저녁 8시, 서버가 기록 여부를 직접 확인) -----

const FCM_SEND_CHUNK_SIZE = 500; // admin.messaging().sendEach 1회 상한

/** 서버 시각과 무관하게 Asia/Seoul 기준 "YYYY-MM-DD" 키를 만든다.
 * lib/firestore_service.dart의 dateStorageKey()와 형식을 맞춰야 한다. */
function seoulDateKey(date) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Seoul",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(date);
  const map = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  return `${map.year}-${map.month}-${map.day}`;
}

/** entries 중 하나라도 foods가 비어있지 않으면 그날 기록이 있는 것으로 본다. */
function mealDocHasRecord(data) {
  const entries = data?.entries;
  if (!Array.isArray(entries)) return false;
  return entries.some(
    (m) => Array.isArray(m?.foods) && m.foods.length > 0
  );
}

/**
 * 매일 저녁 8시(Asia/Seoul), "하루 기록 리마인더"를 켜둔 사용자 중
 * 그날 식사 기록이 없는 사람에게만 FCM 푸시를 보낸다.
 * 로컬 알림이 아니라 서버가 직접 판단하므로, 앱을 그날 한 번도 열지 않았거나
 * 다른 기기로 기록했어도 정확하게 동작한다.
 */
exports.sendDailyReminderPush = functions
  .region("asia-northeast3")
  .pubsub.schedule("every day 20:00")
  .timeZone("Asia/Seoul")
  .onRun(async () => {
    const db = admin.firestore();
    const todayKey = seoulDateKey(new Date());
    // 문구는 불꽃이 말투로 날마다 다음 줄을 쓴다(reminder-copy.js).
    const body = dailyReminderBodyFor(todayKey);

    const usersSnap = await db
      .collection("users")
      .where("dailyReminderEnabled", "==", true)
      .get();

    if (usersSnap.empty) {
      console.log("하루 기록 리마인더: 대상 사용자 없음");
      return null;
    }

    const messages = [];

    await Promise.all(
      usersSnap.docs.map(async (userDoc) => {
        const tokens = userDoc.data().fcmTokens;
        if (!Array.isArray(tokens) || tokens.length === 0) return;

        const mealDoc = await userDoc.ref
          .collection("meals")
          .doc(todayKey)
          .get();
        if (mealDoc.exists && mealDocHasRecord(mealDoc.data())) return;

        for (const token of tokens) {
          messages.push({
            token,
            notification: {
              title: DAILY_REMINDER_TITLE,
              body,
            },
          });
        }
      })
    );

    if (messages.length === 0) {
      console.log("하루 기록 리마인더: 이미 다 기록해서 보낼 알림 없음");
      return null;
    }

    const staleTokens = [];
    for (let i = 0; i < messages.length; i += FCM_SEND_CHUNK_SIZE) {
      const chunk = messages.slice(i, i + FCM_SEND_CHUNK_SIZE);
      const response = await admin.messaging().sendEach(chunk);
      response.responses.forEach((res, idx) => {
        if (res.success) return;
        const code = res.error?.code;
        if (
          code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token"
        ) {
          staleTokens.push(chunk[idx].token);
        } else {
          console.error("FCM 발송 실패:", res.error?.message ?? res.error);
        }
      });
    }

    if (staleTokens.length > 0) {
      await Promise.all(
        usersSnap.docs.map((userDoc) => {
          const tokens = userDoc.data().fcmTokens || [];
          const toRemove = tokens.filter((t) => staleTokens.includes(t));
          if (toRemove.length === 0) return null;
          return userDoc.ref.update({
            fcmTokens: admin.firestore.FieldValue.arrayRemove(...toRemove),
          });
        })
      );
    }

    console.log(
      `하루 기록 리마인더 발송 완료: ${messages.length}건, 만료 토큰 정리: ${staleTokens.length}건`
    );
    return null;
  });

/**
 * 구독(Pro) 결제-uid 매핑용 appAccountToken(UUID) 발급.
 * StoreKit2 구매 요청에 이 토큰을 실어 보내면, App Store Server
 * Notifications 웹훅이 어떤 uid의 구독인지 역추적할 수 있다(appAccountTokens
 * 인덱스). 이미 발급된 토큰이 있으면 그대로 재사용(멱등)한다.
 */
exports.getOrCreateAppAccountToken = functions
  .region("asia-northeast3")
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const uid = context.auth.uid;
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);

    try {
      const token = await db.runTransaction(async (tx) => {
        const userSnap = await tx.get(userRef);
        const existing = userSnap.exists
          ? userSnap.data().appAccountToken
          : null;
        if (existing) return existing;

        const newToken = crypto.randomUUID();
        tx.set(
          userRef,
          { appAccountToken: newToken },
          { merge: true }
        );
        tx.set(db.collection("appAccountTokens").doc(newToken), {
          uid,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return newToken;
      });

      return { appAccountToken: token };
    } catch (error) {
      console.error("appAccountToken 발급 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "구독 준비 중 문제가 발생했습니다."
      );
    }
  });

// --- 구독(Pro) 검증: App Store Server API / Notifications V2 ---
//
// 이 앱의 번들 ID. App Store Connect에 등록한 값과 반드시 일치해야 하며,
// SignedDataVerifier가 이 값과 다른 앱의 트랜잭션을 자동으로 거부한다.
const APP_STORE_BUNDLE_ID = "com.kyom.calCalApp";

function appStoreEnvironment() {
  // 배포 전 실기기 테스트는 전부 Sandbox. 프로덕션 심사 통과 후에만
  // APP_STORE_ENVIRONMENT=production으로 바꾼다(잘못 바꾸면 실제 결제
  // 트랜잭션 검증이 전부 실패한다).
  return process.env.APP_STORE_ENVIRONMENT === "production"
    ? Environment.PRODUCTION
    : Environment.SANDBOX;
}

/**
 * 애플 루트 인증서(DER, .cer)를 functions/certs/에서 읽어온다.
 * https://www.apple.com/certificateauthority/ 에서 다운로드해 넣어야 한다
 * (AppleRootCA-G3.cer 등). 아직 준비되지 않았다면 여기서 명확한 에러로 막는다.
 */
function loadAppleRootCertificates() {
  const certsDir = path.join(__dirname, "certs");
  if (!fs.existsSync(certsDir)) {
    throw new Error(
      "functions/certs/ 가 없습니다. https://www.apple.com/certificateauthority/ 에서 " +
        "애플 루트 인증서(.cer)를 받아 그 폴더에 넣어주세요."
    );
  }
  const files = fs
    .readdirSync(certsDir)
    .filter((f) => f.toLowerCase().endsWith(".cer"));
  if (files.length === 0) {
    throw new Error("functions/certs/에 .cer 파일이 없습니다.");
  }
  return files.map((f) => fs.readFileSync(path.join(certsDir, f)));
}

function createSignedDataVerifier() {
  return new SignedDataVerifier(
    loadAppleRootCertificates(),
    true, // enableOnlineChecks: 인증서 폐기 여부까지 온라인으로 확인
    appStoreEnvironment(),
    APP_STORE_BUNDLE_ID
  );
}

/** Secret Manager에 보관한 In-App Purchase 키(Issuer ID/Key ID/.p8)로 클라이언트 생성. */
function createAppStoreServerAPIClient() {
  const issuerId = process.env.APP_STORE_ISSUER_ID;
  const keyId = process.env.APP_STORE_KEY_ID;
  const signingKey = process.env.APP_STORE_PRIVATE_KEY;
  if (!issuerId || !keyId || !signingKey) {
    throw new Error(
      "APP_STORE_ISSUER_ID / APP_STORE_KEY_ID / APP_STORE_PRIVATE_KEY가 " +
        "설정되지 않았습니다. Secret Manager에 값을 넣었는지 확인하세요."
    );
  }
  return new AppStoreServerAPIClient(
    // Secret Manager에 .p8 내용을 한 줄로 넣었을 경우를 대비해 \n을 복원.
    signingKey.replace(/\\n/g, "\n"),
    keyId,
    issuerId,
    APP_STORE_BUNDLE_ID,
    appStoreEnvironment()
  );
}

/**
 * 검증된 트랜잭션(JWSTransactionDecodedPayload)으로 subscriptions/{uid}를 갱신한다.
 * appAccountToken -> uid 역방향 인덱스(appAccountTokens)로 소유자를 찾는다.
 * 토큰이 없거나 매핑을 못 찾으면 아무도 갱신하지 않고 로그만 남긴다 —
 * 여기서 uid를 함부로 추측해 잘못된 유저에게 Pro를 부여하면 안 되기 때문이다.
 *
 * 저장된 거래보다 먼저 구매된 옛 거래는 쓰지 않는다(shouldApplyTransaction).
 * 순서가 바뀐 알림이나 다시 확인하러 온 옛 거래가 살아 있는 구독을 끄지 않게
 * 하려는 것이다. 읽고 쓰기를 한 트랜잭션에서 해 verifyPurchase와 알림이 겹쳐도
 * 맞는다.
 */
async function upsertSubscriptionFromTransaction(payload) {
  const token = payload.appAccountToken;
  if (!token) {
    console.warn("트랜잭션에 appAccountToken이 없어 uid를 찾을 수 없음", {
      transactionId: payload.transactionId,
    });
    return null;
  }

  const db = admin.firestore();
  const mappingSnap = await db
    .collection("appAccountTokens")
    .doc(token)
    .get();
  if (!mappingSnap.exists) {
    console.warn("appAccountToken에 대응하는 uid 매핑을 찾지 못함", { token });
    return null;
  }
  const uid = mappingSnap.data().uid;

  const next = subscriptionFromTransaction(payload, Date.now());
  const subscriptionRef = db.collection("subscriptions").doc(uid);
  const applied = await db.runTransaction(async (tx) => {
    const storedSnap = await tx.get(subscriptionRef);
    const stored = storedSnap.exists ? storedSnap.data() : null;
    if (!shouldApplyTransaction(stored, next.purchaseMillis)) return false;
    tx.set(
      subscriptionRef,
      {
        isPro: next.isPro,
        productId: next.productId,
        originalTransactionId: next.originalTransactionId,
        expiresAt:
          next.expiresMillis == null
            ? null
            : admin.firestore.Timestamp.fromMillis(next.expiresMillis),
        // 이 문서를 마지막으로 쓴 거래의 구매 시각. 늦게 온 옛 거래를 거르는 기준.
        purchasedAt:
          next.purchaseMillis == null
            ? null
            : admin.firestore.Timestamp.fromMillis(next.purchaseMillis),
        store: "appstore",
        environment: next.environment,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    return true;
  });

  if (applied) {
    console.log("구독 상태 갱신", {
      uid,
      isPro: next.isPro,
      productId: next.productId,
    });
  } else {
    console.log("저장된 거래보다 먼저 구매된 거래라 건너뜀", {
      uid,
      transactionId: payload.transactionId,
      productId: next.productId,
    });
  }
  return uid;
}

/**
 * 클라이언트가 StoreKit2 결제 직후 호출. transactionId로 App Store Server
 * API에서 서명된 트랜잭션을 받아 검증하고, appAccountToken이 호출자 본인
 * 것인지 확인한 뒤에만 subscriptions/{uid}를 갱신한다(다른 사람 transactionId를
 * 넣어 자기 계정을 Pro로 만드는 걸 막는 핵심 검사).
 */
exports.verifyPurchase = functions
  .region("asia-northeast3")
  .runWith({
    secrets: [
      "APP_STORE_ISSUER_ID",
      "APP_STORE_KEY_ID",
      "APP_STORE_PRIVATE_KEY",
    ],
  })
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const uid = context.auth.uid;
    const transactionId = String(data?.transactionId ?? "").trim();
    if (!transactionId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "transactionId가 필요합니다."
      );
    }

    try {
      const apiClient = createAppStoreServerAPIClient();
      const verifier = createSignedDataVerifier();

      const { signedTransactionInfo } = await apiClient.getTransactionInfo(
        transactionId
      );
      const payload = await verifier.verifyAndDecodeTransaction(
        signedTransactionInfo
      );

      if (!payload.appAccountToken) {
        throw new functions.https.HttpsError(
          "failed-precondition",
          "이 트랜잭션에는 소유자를 확인할 appAccountToken이 없습니다."
        );
      }
      const mappingSnap = await admin
        .firestore()
        .collection("appAccountTokens")
        .doc(payload.appAccountToken)
        .get();
      if (!mappingSnap.exists || mappingSnap.data().uid !== uid) {
        throw new functions.https.HttpsError(
          "permission-denied",
          "이 트랜잭션은 현재 로그인된 사용자의 구매가 아닙니다."
        );
      }

      await upsertSubscriptionFromTransaction(payload);
      const subSnap = await admin
        .firestore()
        .collection("subscriptions")
        .doc(uid)
        .get();
      // 앱은 이 값으로 구독이 켜졌는지 안다. 횟수 제한·앱 화면과 같은 기준
      // (isPro와 만료일)으로 답한다.
      return {
        ok: true,
        isPro: isSubscriptionActive(subSnap.data(), Date.now()),
      };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("구매 검증 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "구매 검증 중 문제가 발생했습니다."
      );
    }
  });

/**
 * App Store Server Notifications V2 웹훅. 구독 갱신/해지/환불/유예 등
 * 상태가 바뀔 때마다 애플이 호출한다. App Store Connect > App Information
 * > App Store Server Notifications에 이 함수의 URL을 등록해야 한다.
 */
exports.appStoreServerNotifications = functions
  .region("asia-northeast3")
  .https.onRequest(async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).send("Method Not Allowed");
      return;
    }
    const signedPayload = req.body?.signedPayload;
    if (!signedPayload || typeof signedPayload !== "string") {
      res.status(400).send("signedPayload가 없습니다.");
      return;
    }

    try {
      const verifier = createSignedDataVerifier();
      const notification = await verifier.verifyAndDecodeNotification(
        signedPayload
      );

      const signedTransactionInfo = notification.data?.signedTransactionInfo;
      if (signedTransactionInfo) {
        const payload = await verifier.verifyAndDecodeTransaction(
          signedTransactionInfo
        );
        await upsertSubscriptionFromTransaction(payload);
      } else {
        console.log("트랜잭션 정보 없는 알림 수신", {
          type: notification.notificationType,
          subtype: notification.subtype,
        });
      }

      res.status(200).send("OK");
    } catch (error) {
      // 검증 실패(위조 등)든 우리 쪽 일시 장애든 5xx로 응답해 애플이 재시도하게
      // 둔다 — 200을 잘못 돌려주면 애플이 재전송을 멈춰 상태가 영영 안 바뀐다.
      console.error("App Store 알림 처리 실패:", error?.message ?? error);
      res.status(500).send("Internal Error");
    }
  });
