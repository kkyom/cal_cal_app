/**
 * 음식 검색 로직: 고정(원재료 표제어) → 순위(rankFoodsByName) → 같은 식품 합치기(dedupeItems).
 *
 * firebase 모듈을 불러오지 않는다. 그래서 node_modules 없이도 테스트
 * (test/food-search-eval.test.js)와 전후 비교 도구
 * (tool/food_dataset/search_snapshot.js)가 이 파일만 불러 검색을 돌릴 수 있다.
 * 함수 등록(exports.searchFood)과 요청 처리는 index.js에 있다.
 *
 * 식약처 식품영양성분DB 전체를 함수에 번들해 메모리에서 찾는다
 * (food-dataset.js, 데이터 파일은 tool/food_dataset/dump.js로 생성).
 * 예전에는 검색마다 data.go.kr API를 호출했는데, 호출당 4초 안팎으로
 * 느린 데다 클라우드 IP에서 간헐적으로 타임아웃이 나서 걷어냈다
 * (경과: docs/food-search-latency-log.md).
 */
const {
  RAW_FOOD_OVERRIDES,
  RAW_VARIANT_SYNONYMS,
} = require("./raw-food-overrides");
const { rawFoodUnitGramsOf } = require("./raw-food-unit-weights");
const { brandDisplayNameOf } = require("./brand-overrides");
const {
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

/**
 * 앱에 내려 주는 모양의 검색 결과(최대 MAX_RESULT_ITEMS건).
 * 합치기가 끝난 결과에 1개 무게를 채우고, 표시 이름과 브랜드를 정리한다.
 */
function searchFoodForClient(query) {
  return searchFoodItems(query)
    .map(withRawUnitWeight)
    .map(sanitizeItemForDisplay);
}

module.exports = {
  MAX_QUERY_LENGTH,
  MAX_RESULT_ITEMS,
  searchFoodItems,
  searchFoodForClient,
};
