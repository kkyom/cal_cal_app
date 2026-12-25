/**
 * 음식 검색 로직: 고정(대표 행) → 순위(rankFoodsByName) → 같은 식품 합치기(dedupeItems).
 * 규칙 전체와 그 이유, 고칠 곳은 docs/food-search-rules.md에 있다.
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
const { countStoresByMenu, orderStoreMenus } = require("./store-menu-order");
const {
  FOOD_OVERRIDES,
  RAW_VARIETY_ORDER,
  RAW_DEFAULT_STATE,
  RAW_PART_SEGMENTS,
  RAW_VARIANT_SYNONYMS,
} = require("./raw-food-overrides");
const {
  QUERY_VARIANT_GROUPS,
  BRAND_VARIANT_GROUPS,
  LEADING_MODIFIERS,
  RENAMED_MAKERS,
} = require("./query-variants");
const { withPackServing } = require("./pack-serving-sizes");
const { rawFoodUnitOf } = require("./raw-food-unit-weights");
const { withGramUnit } = require("./food-units");
const {
  MENU_NAME_SEPARATOR,
  OFFICIAL_MENU_NAMES,
  splitStoreMenuName,
  withStoreMenuName,
} = require("./store-menu-names");
const {
  plainMakerBrand,
  resolveBrand,
  stripCorporateSuffix,
} = require("./brand-overrides");
const {
  stripForMatch,
  stripHanjaAnnotations,
  removeRedundantHanja,
  forEachFoodNameMatch,
  forEachFoodByMaker,
  loadDataset,
  foodAt,
  foodNameAt,
  foodCodeAt,
  normNameAt,
  normMakerAt,
} = require("./food-dataset");

const MIN_TOKEN_LEN = 2;
// 한 검색에서 이름으로 조회할 검색어 수: 전체 문장 + 가장 긴 토큰.
const MAX_NAME_QUERIES = 2;
const MAX_RESULT_ITEMS = 20;
// 한 말을 표기가 다른 말로 바꿔 훑을 때의 가짓수 상한. 가짓수마다 전체
// 이름을 한 번씩 훑으므로(한 번에 수 ms) 끝없이 늘리지 않는다. 낱말 하나에
// 묶음이 셋 넘게 걸려야 닿는 수라 보통은 닿지 않는다.
const MAX_SPELLINGS = 12;
// 한 검색에서 훑을 말 전체의 상한. 표기 묶음으로 늘린 말을 상표 표기로 또
// 늘리면 위의 상한이 곱해진다. 표에 있는 말만 늘어놓은 긴 검색어라야 닿는다.
const MAX_NEEDLES = 48;
// 순위를 매길 때 결과 수의 몇 배를 뽑을지. 같은 제품이 제조사마다 여러
// 행으로 들어 있어서, 합친 뒤에도 결과 수를 채우려면 더 뽑아야 한다.
const RANK_OVERFETCH = 3;
// 검색어 길이 상한. App Check를 통과한 요청이라도 수만 자짜리 검색어로 CPU를
// 붙잡아 두지 못하게 한다(정상 검색어는 길어야 수십 자).
const MAX_QUERY_LENGTH = 100;
// 대표 항목(제조사 없는 음식·원재료)에 주는 랭킹 가점. 전체 35만 건 중
// 32만 건이 가공식품이라, 가점이 없으면 "밥"을 쳤을 때 김밥·찰밥보다
// "밥꽃…" 같은 제품명이 먼저 나온다. 크기는 "이름에 포함된 대표 항목
// (1000+4500)"이 "이름이 검색어로 시작하는 제품(5000)"보다 위, "이름이
// 정확히 같은 제품(10000)"보다는 아래가 되도록 잡았다.
const GENERIC_FOOD_BONUS = 4500;
// 토막 일부가 이름이 아니라 제조사에만 있는 행("하림 한입쏙" → 이름 "한입쏙
// 닭가슴살", 제조사 "(주)하림")의 점수. 이름만으로 맞은 행은 아무리 낮아도 98점
// (모든 토막 100 - 이름 길이 최대 2)이라, 언제나 그 아래에 붙는다.
const MAKER_MATCH_SCORE = 50;
// 토막이 이보다 많으면 제조사에서는 찾지 않는다. 토막마다 전체 이름을 훑으므로,
// 낱말만 늘어놓은 긴 검색어가 CPU를 오래 붙잡지 못하게 한다.
const MAX_MAKER_TOKENS = 8;
// 제조사에서 찾지 않는 토막. 수많은 회사 이름에 들어 있는 말이라, 찾으면 "건강
// 식품"에 "○○식품"이 만든 상관없는 상품이 걸린다. 음식 이름이기도 한 말도 넣는다
// ("소금 커피"에 "○○커피"의 소금빵). 토막 전체가 같을 때만 보므로 "메가커피"나
// "서울우유"는 찾는다.
const COMMON_MAKER_WORDS = new Set([
  "식품",
  "푸드",
  "푸드시스템",
  "음료",
  "제과",
  "제빵",
  "유업",
  "농장",
  "농업",
  "농산",
  "수산",
  "축산",
  "공장",
  "회사",
  "주식회사",
  "법인",
  "협동조합",
  "농협",
  "산업",
  "코리아",
  "커피",
  "카페",
  "베이커리",
  "우유",
  "치킨",
  "피자",
  "김치",
  "두부",
  "대두",
]);
// 음식(D) 행의 제조사지만 매장으로 보지 않는 이름. "달콤"은 카페 이름이기 전에 흔한
// 말이라 "새콤달콤"을 찾는 말일 수 있고, "프레시지"는 매장이 아니라 밀키트 회사라 포장
// 상품을 찾는 말이다.
const NOT_STORE_NAMES = new Set(["달콤", "프레시지"]);
// 회사 이름 앞에 붙는 법인의 종류. 이 말이나 그 앞부분("농업회사")만 치면 제조사로
// 채우지 않는다(findFoodsByMaker). 서로 상관없는 회사의 상품이 모인다. 위 표에 넣지
// 않는 이유: "농업회사법인 한우물"처럼 회사 이름을 다 친 검색은 막지 않아야 한다.
const CORPORATE_PREFIXES = [
  "농업회사법인",
  "농업법인",
  "영농조합법인",
  "영어조합법인",
  "어업회사법인",
  "사회복지법인",
  "재단법인",
  "사단법인",
];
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
 * normalize는 비교용 이름에 더 거친 변환(표준 표기로 맞추기)이다. 길이가
 * 달라지는 표기("케익" → "케이크")가 있어 단어마다 같은 변환을 거친다.
 */
function wordEdgeOffsets(rawName, normalize = (text) => text) {
  const edges = new Set([0]);
  let pos = 0;
  for (const part of removeRedundantHanja(rawName).split(WORD_SEPARATORS)) {
    pos += normalize(stripForMatch(part)).length;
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
 * UNIT_NAME은 이 무게를 세는 말("개", 두부는 "모")로, 앱 목록이 "1개(55g)"로
 * 보여 준다(예전 앱은 무시하고 "55g"으로 보여 준다).
 * 같은 식품 합치기는 Z10500을 비교하므로, 합친 뒤의 결과에만 적용한다.
 */
function withRawUnitWeight(item) {
  if (!isRawIngredient(item)) return item;
  if (String(item.Z10500 ?? "").trim() !== "") return item;
  const rawUnit = rawFoodUnitOf(item.FOOD_CD);
  if (rawUnit == null) return item;
  return { ...item, Z10500: `${rawUnit.grams}g`, UNIT_NAME: rawUnit.unit };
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
// 영양정보표와 이은 매장 메뉴를 견줄 때 빼는 필드(단백질, 지방, 탄수화물).
const OFFICIAL_MENU_SKIPPED_FIELDS = new Set([
  "AMT_NUM3",
  "AMT_NUM4",
  "AMT_NUM6",
]);
// 매장 메뉴에서 한쪽만 비어 있으면 같은 메뉴로 보는 필드(지방, 탄수화물).
const STORE_MENU_BLANKABLE_FIELDS = new Set(["AMT_NUM4", "AMT_NUM6"]);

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
 *   식품코드 없이 저장된 마이 식단 항목은 앱(FoodItem.isSameFood)도 표시
 *   이름 완전 일치로 가리므로, 이보다 느슨하게(특수문자·대소문자 무시)
 *   묶으면 별을 눌러 둔 행이 다른 이름의 행에 묻혀 사라진다.
 * - 영양정보표와 이은 매장 메뉴(OFFICIAL_MENU_NAMES)는 표의 이름, 무게, 열량만
 *   본다. 식약처 DB에 "싸이 버거"(탄수화물 19.13g, 단백질 12.17g)와 "싸이버거"
 *   (탄수화물 빈칸, 단백질 12.03g)가 따로 있어 똑같은 줄이 두 번 보인다. 단백질은
 *   한 개에 0.5g이 안 되는 반올림 차이다. 무게나 열량이 다르면 리뉴얼일 수 있어
 *   합치지 않는다.
 * - 그 밖의 매장 메뉴는 분류를 뗀 이름(withStoreMenuName)으로 비교한다. 배스킨라빈스의
 *   "아이스크림_월넛"과 "아이스크림_월넛 아이스크림"이 똑같은 줄로 두 번 보이기
 *   때문이다. 둘은 지방과 탄수화물이 한쪽만 비어 있다. 이 두 값은 key에서 빼고
 *   macros로 돌려주며, 같은 매장이고 한쪽이 비었을 때만 같다고 본다
 *   (isSameProduct). 양쪽 값이 다르면 리뉴얼일 수 있어 합치지 않는다.
 */
function productIdentity(row) {
  const hasProductWeight = hasFieldValue(row.Z10500);
  const isStoreMenu = splitStoreMenuName(row) !== null;
  const macros = {};
  const officialMenu = OFFICIAL_MENU_NAMES[row.FOOD_CD];
  const fields = officialMenu ? [["MAKER_NM", makerNameOf(row)]] : [];
  let fiber = "";
  for (const key of Object.keys(row)) {
    if (PRODUCT_KEY_SKIPPED_FIELDS.has(key)) continue;
    if (!hasFieldValue(row[key])) continue;
    if (key === "NUTRI_AMOUNT_SERVING" && hasProductWeight) continue;
    if (officialMenu && OFFICIAL_MENU_SKIPPED_FIELDS.has(key)) continue;
    const value = NUTRIENT_FIELD.test(key)
      ? roundedNutrient(row[key])
      : String(row[key]).trim();
    if (key === FIBER_FIELD) fiber = value;
    else if (isStoreMenu && !officialMenu && STORE_MENU_BLANKABLE_FIELDS.has(key))
      macros[key] = value;
    else fields.push([key, value]);
  }
  fields.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  return {
    key: JSON.stringify([
      officialMenu?.name ??
        cleanDisplayText(foodNameOf(isStoreMenu ? withStoreMenuName(row) : row)),
      fields,
    ]),
    fiber,
    macros,
    maker: isStoreMenu ? makerNameOf(row) : "",
  };
}

/** key가 같은 두 식품의 나머지 값도 맞는가. */
function isSameProduct(a, b) {
  if (a.fiber && b.fiber && a.fiber !== b.fiber) return false;
  const mayBeBlank = a.maker !== "" && a.maker === b.maker;
  return [...STORE_MENU_BLANKABLE_FIELDS].every((field) => {
    const [left, right] = [a.macros[field], b.macros[field]];
    if (left === right) return true;
    return mayBeBlank && (left === undefined || right === undefined);
  });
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
 * ① 제조사 없는 음식·원재료 행 ② 브랜드 표 없이도 브랜드가 보이는 행(ownBrandOf)
 * ③ 빈칸이 적은 행 ④ 식품코드가 작은 행.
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

function brandOf(row) {
  return resolveBrand({
    foodName: foodNameOf(row),
    makerNm: makerNameOf(row),
    foodCode: row?.FOOD_CD,
  });
}

/** 화면에 보일 브랜드(BRAND_DISPLAY). */
function brandDisplayOf(row) {
  return brandOf(row).brand;
}

/**
 * 대표 행을 고를 때 보는 브랜드. 브랜드 표(상품 이름 키워드, 제조사 예외
 * 표)를 쓰지 않고 제조사 이름만으로 보이는 이름이다. 표로 정한 브랜드까지
 * 치면 표에 줄을 더할 때마다 대표 행(식품코드)이 바뀌어 마이 식단의 별이
 * 꺼진다. 대표가 된 행의 브랜드는 표로 정한 것까지 그대로 다 보인다
 * (brandDisplayOf).
 */
function ownBrandOf(row) {
  return plainMakerBrand(makerNameOf(row));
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

/** 글에 든 말이 있는 표기 묶음(QUERY_VARIANT_GROUPS의 줄)들. */
function variantGroupsIn(text) {
  return QUERY_VARIANT_GROUPS.filter((group) =>
    group.some((word) => text.includes(word))
  );
}

/** 묶음의 말을 모두 그 줄의 첫 말(표준 표기)로 바꾼다("치즈돈까스" → "치즈돈가스"). */
function toStandardSpelling(text, groups) {
  let out = text;
  for (const [standard, ...others] of groups) {
    for (const other of others) {
      if (out.includes(other)) out = out.replaceAll(other, standard);
    }
  }
  return out;
}

/**
 * 표준 표기로 적힌 말을 실제 이름에 쓰였을 수 있는 표기들로 늘린다
 * ("초코케이크" → 초코케이크·쵸코케이크·초코케익·…). 데이터의 이름은 표기가
 * 제각각이라, 이름을 훑을 때는 이 말들을 모두 찾아야 한다.
 */
function spellingsOf(standardText, groups) {
  const spellings = [standardText];
  for (const [standard, ...others] of groups) {
    for (const spelling of [...spellings]) {
      if (!spelling.includes(standard)) continue;
      for (const other of others) {
        if (spellings.length >= MAX_SPELLINGS) return spellings;
        spellings.push(spelling.replaceAll(standard, other));
      }
    }
  }
  return spellings;
}

/**
 * 상표 표기 하나(BRAND_VARIANT_GROUPS의 말)를 글에서 찾는 정규식.
 * - 낱말 첫머리에서만 걸린다. "피빅"은 "크리스피빅도그"에 걸리지 않는다.
 * - 표기에 띄어 적은 자리만 글에서도 띄어 쓸 수 있다. "no brand"는 "No Brand"와
 *   "nobrand"에 걸리고, "피빅"은 "피 빅사이즈"에 걸리지 않는다.
 * - 띄어 쓴 영문은 뒤에 영문이 더 이어지면 걸리지 않는다("choice l"과 "choice
 *   latte"). 붙여 쓴 것은 이어져도 걸린다("REALPriceE우유식빵").
 */
function brandWordPattern(word) {
  const wordStart = "(?<![\\p{L}\\p{N}])";
  const parts = word.split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  const joined = parts.join("");
  if (parts.length === 1) return new RegExp(wordStart + joined, "giu");
  const spaced = parts.join("[^\\p{L}\\p{N}]+");
  const wordEnd = /\p{Script=Latin}$/u.test(joined)
    ? "(?!\\p{Script=Latin})"
    : "";
  return new RegExp(`${wordStart}(?:${joined}|${spaced}${wordEnd})`, "giu");
}

// norms는 비교용 이름(stripForMatch)에서의 표기들이고, 첫 말이 표준 표기다.
const BRAND_GROUPS = BRAND_VARIANT_GROUPS.map((words) => ({
  norms: words.map(stripForMatch),
  patterns: words.map(brandWordPattern),
}));

/** 글에 든 상표의 표기 묶음들. */
function brandGroupsIn(text) {
  const composed = text.normalize("NFC");
  return BRAND_GROUPS.filter(({ patterns }) =>
    patterns.some((pattern) => composed.search(pattern) >= 0)
  );
}

/**
 * 글에 든 상표를 표준 표기로 바꾼다("헤이루 커피" → "heyroo 커피"). 낱말
 * 첫머리를 봐야 하므로 비교용 이름이 아니라 띄어쓰기가 남은 글을 받는다.
 * 첫 말도 함께 바꾼다. 띄어 쓴 첫 말("7 select")이 토막으로 갈리면 붙여 쓴
 * 것과 결과가 달라진다.
 */
function toStandardBrand(text, brandGroups) {
  let out = text;
  for (const { norms, patterns } of brandGroups) {
    for (const pattern of patterns) {
      out = out.normalize("NFC").replace(pattern, norms[0]);
    }
  }
  return out;
}

/**
 * 검색어를 이름과 비교할 모양으로 만든다.
 * - qNorm, tokens: 전체 문장과 토막(특수문자 제거)
 * - normalize: 이름·제조사를 비교하기 전에 거칠 변환(없으면 그대로)
 * - needles: 이 검색어에 맞을 수 있는 행을 모두 훑어 낼 말
 *
 * needles는 "전체 문장 + 가장 긴 토막" 둘로 충분하다: 이름만으로 통과하는 항목은
 * 전체 문장을 포함하거나 모든 토막을 포함하는데, 후자는 반드시 가장 긴 토막도
 * 포함한다. 건수 제한 없이 전체를 훑으므로 둘의 합집합이 통과 가능한 전부다.
 * 토막 일부가 제조사에 있는 항목은 이름에 어느 토막이 있을지 모르므로 따로
 * 훑는다(makerNeedlesOf).
 */
function buildNameMatcher(query) {
  return {
    qNorm: stripForMatch(query),
    tokens: [
      ...new Set(
        query
          .trim()
          .split(/\s+/)
          .map(stripForMatch)
          .filter((t) => t.length >= MIN_TOKEN_LEN)
      ),
    ],
    normalize: (text) => text,
    needles: buildSearchQueryCandidates(query).slice(0, MAX_NAME_QUERIES),
  };
}

/**
 * 표기를 가리지 않는 비교: 검색어와 이름을 둘 다 표준 표기로 맞춘 뒤 견준다.
 * 검색어에 표기 묶음의 말이 없으면 null(평소 비교만 하면 된다).
 *
 * 검색어를 여러 표기로 늘려 하나씩 견주지 않는 이유: 묶음이 여럿 걸리면
 * 가짓수가 곱으로 늘어 상한에서 잘리고, 그러면 "카라멜 케익"과 "캐러멜
 * 케이크"의 결과가 달라진다. 양쪽을 표준 표기로 맞추면 견줄 것이 하나라
 * 어느 표기로 쳐도 점수가 같다.
 *
 * 이름을 훑을 말은 늘려야 한다(이름은 원래 표기로 색인돼 있다). 가장 긴
 * 토막 하나만 늘리면 되고, 묶음의 말이 띄어쓰기에 걸쳐 있어("돈 까스")
 * 토막에는 없을 때만 전체 문장도 늘린다.
 */
function buildSpellingMatcher({ qNorm, tokens }) {
  const groups = variantGroupsIn(qNorm);
  if (groups.length === 0) return null;
  const normalize = (text) => toStandardSpelling(text, groups);
  const standardTokens = [...new Set(tokens.map(normalize))];
  const standardQuery = normalize(qNorm);

  const longest = standardTokens.reduce(
    (best, token) => (token.length > best.length ? token : best),
    ""
  );
  const tokensCoverGroups = groups.every(([standard]) =>
    standardTokens.some((token) => token.includes(standard))
  );
  const needles = [
    ...(longest ? spellingsOf(longest, groups) : []),
    ...(longest && tokensCoverGroups ? [] : spellingsOf(standardQuery, groups)),
  ];
  return { qNorm: standardQuery, tokens: standardTokens, normalize, needles };
}

/**
 * 검색어 맨 앞의 꾸미는 말(LEADING_MODIFIERS)을 떼어 낸다("제로콜라" →
 * 제로 + 콜라). 붙여 썼든 띄어 썼든 같다. 아래는 떼지 않는다(null).
 * - 표의 말로 시작하지 않는다.
 * - 나머지가 except의 말로 시작한다("제로슈가").
 * - 바로 뒤 낱말이 한 글자다("저당밥", "저당빵 초코"). 한 글자는 토막으로 치지
 *   않아서, 떼면 "저당"이나 "저당 초코"만 든 이름이 모두 걸린다.
 * - 나머지가 같은 말뿐이다("제로제로").
 */
function splitLeadingModifier(query) {
  const text = trimEdgePunctuation(query.normalize("NFC"));
  const row = LEADING_MODIFIERS.find(({ word }) => text.startsWith(word));
  if (!row) return null;
  const rest = text.slice(row.word.length);
  const restNorm = stripForMatch(rest);
  if ((row.except ?? []).some((word) => restNorm.startsWith(word))) return null;
  const firstWord = rest.split(/\s+/).map(stripForMatch).find(Boolean) ?? "";
  if (firstWord.length < MIN_TOKEN_LEN) return null;
  if (restNorm.replaceAll(row.word, "") === "") return null;
  return { modifier: row.word, rest };
}

/**
 * 꾸미는 말을 뒤로 보낸 검색어의 비교들("제로콜라" → "콜라제로"). DB 이름은
 * "코카·콜라 제로"처럼 꾸미는 말을 뒤에 적은 것이 많다.
 *
 * reordered는 친 말과 순서가 다르다는 표시다. scoreNameMatch가 "들어 있다"까지만
 * 점수를 준다. "아이스티제로 자몽"이 "제로아이스티 레몬맛"보다 위로 가지 않고,
 * 친 말 그대로인 이름이 20개 밖으로 밀려나지 않게 하려는 것이다.
 *
 * 맞는 이름에는 꾸미는 말이 꼭 들어 있으므로 그 말만 훑으면 된다. 많아야 2천
 * 행쯤이라, "초코"처럼 흔한 나머지를 훑는 것보다 가볍다.
 */
function buildReorderedMatchers(modifier, rest) {
  const { qNorm, tokens, normalize } = buildNameMatcher(rest);
  const literal = {
    qNorm: qNorm + modifier,
    tokens: [...new Set([...tokens, modifier])],
    normalize,
  };
  return [literal, buildSpellingMatcher(literal)]
    .filter(Boolean)
    .map((matcher) => ({ ...matcher, needles: [modifier], reordered: true }));
}

const RENAMED_MAKER_NORMS = RENAMED_MAKERS.map((names) =>
  names.map(stripForMatch)
);

/** 이름이 바뀐 매장이면 앞 이름을 덧붙인다("메가mgc커피" → "메가mgc커피 메가커피"). */
function withFormerMakerName(makerNorm) {
  const renamed = RENAMED_MAKER_NORMS.find(([now]) => makerNorm === now);
  return renamed ? renamed.join(" ") : makerNorm;
}

/** 제조사와 나눠 맞춰 볼 검색어인가. 토막이 하나면 나눌 수 없다. */
function canMatchMaker(tokens) {
  return tokens.length >= 2 && tokens.length <= MAX_MAKER_TOKENS;
}

/**
 * 토막 일부가 제조사에 있는 행을 훑어 낼 말. 그런 행도 이름에 토막이 하나는
 * 있어야 하므로 토막을 모두 훑는다.
 * 이름은 원래 표기로 색인돼 있어 표기 묶음의 말은 표기마다 늘린다.
 */
function makerNeedlesOf({ tokens }) {
  if (!canMatchMaker(tokens)) return [];
  return tokens.flatMap((token) => spellingsOf(token, variantGroupsIn(token)));
}

/**
 * 토막이 이름과 제조사에 나뉘어 모두 들어 있는가("하림 한입쏙"). 적어도 하나는
 * 이름에 있어야 한다. 제조사만 맞으면 그 회사의 모든 상품이 걸린다.
 */
function matchesWithMaker(tokens, nNorm, makerNorm) {
  if (!canMatchMaker(tokens) || makerNorm === "") return false;
  const rest = tokens.filter((t) => !nNorm.includes(t));
  return (
    rest.length < tokens.length &&
    rest.every((t) => !COMMON_MAKER_WORDS.has(t) && makerNorm.includes(t))
  );
}

/**
 * 이름이 검색어에 맞으면 점수, 아니면 null.
 * - 맞는 조건: 정규화 전체 검색어가 이름에 포함, 또는 모든 토큰이 이름에 포함.
 *   이름에 없는 토큰이 모두 제조사에 있으면 MAKER_MATCH_SCORE로 맨 아래에
 *   붙인다(matchesWithMaker). 그 밖에 부분 토큰만 맞는 항목은 제외한다.
 * - 점수: 완전 일치 → 접두 일치 → 포함, 제조사 일치 시 소폭 가점.
 *   꾸미는 말을 뒤로 보낸 검색어(reordered)는 포함까지만 친다.
 *   제조사 없는 음식·원재료는 일치 위치가 단어 경계에 닿을 때 한 단계 위
 *   제품과 겨룰 만큼 가점을 준다(GENERIC_FOOD_BONUS).
 * rawNorm은 name을 비교용으로 정리한 이름이다. 상표를 표준 표기로 바꾼
 * 이름을 견줄 때는 둘 다 바꾼 것을 받는다. standardMaker는 제조사의 상표도 같은
 * 표기로 바꾼다("홈플러스주식회사" → "homeplus주식회사"). 제조사 가점에는 쓰지
 * 않는다. 쓰면 이름으로 맞은 행의 순서가 바뀐다.
 */
function scoreNameMatch(
  { qNorm, tokens, normalize, reordered },
  index,
  rawNorm,
  name,
  standardMaker = (makerNorm) => makerNorm
) {
  const nNorm = normalize(rawNorm);
  const fullHit = qNorm.length > 0 && nNorm.includes(qNorm);
  const allTokens = tokens.length > 0 && tokens.every((t) => nNorm.includes(t));
  const makerNorm = normalize(normMakerAt(index));
  if (!fullHit && !allTokens) {
    return matchesWithMaker(tokens, nNorm, standardMaker(makerNorm))
      ? MAKER_MATCH_SCORE
      : null;
  }

  // 순서를 바꾼 말(reordered)은 이름이 그 말로 시작해도 "들어 있다"로 친다.
  const inOrder = qNorm.length > 0 && !reordered;
  const exact = inOrder && nNorm === qNorm;
  const prefix = !exact && inOrder && nNorm.startsWith(qNorm);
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
    const edges = wordEdgeOffsets(name, normalize);
    const onWordEdge = fullHit
      ? touchesWordEdge(nNorm, edges, qNorm)
      : tokens.every((t) => touchesWordEdge(nNorm, edges, t));
    if (onWordEdge) score += GENERIC_FOOD_BONUS;
  }
  return score;
}

/**
 * 겹친 말과, 다른 말을 품은 말을 뺀다. "제로콜라"가 든 행은 "제로"를 훑을 때
 * 이미 나온다.
 */
function dropCoveredWords(list) {
  const words = [...new Set(list)].filter(Boolean);
  return words.filter(
    (word) => !words.some((w) => w !== word && word.includes(w))
  );
}

/**
 * 이름으로 찾아 특수문자 무시 기준으로 엄격 필터·정렬한 상위 limit건.
 * 맞는 조건과 점수는 scoreNameMatch에 있다.
 *
 * 검색어에 표기 묶음의 말이 있으면("돈까스") 표기를 가리지 않는 비교
 * (buildSpellingMatcher)도 함께 하고, 행마다 높은 점수를 쓴다. "돈까스"와
 * "돈가스"는 같은 음식이므로 어느 쪽으로 쳐도 결과와 순서가 같다. 글자
 * 그대로의 비교를 남겨 두는 것은 묶음의 말을 일부만 친 검색어("까스")가
 * 전처럼 걸리게 하려는 것이다.
 *
 * 검색어에 상표가 있으면(BRAND_VARIANT_GROUPS) 견주기 전에 검색어와 이름의
 * 상표를 표준 표기로 바꾼다. "헤이루"와 "heyroo"가 같은 검색어가 되므로
 * 결과와 순서가 같다. 표기 묶음과 달리 글자 그대로의 비교를 남기지 않는다.
 * 남기면 "피빅"에 "크리스피빅도그"가 걸린다. 이름 길이도 바꾼 뒤에 잰다.
 * 원래 길이로 재면 짧은 표기("유어스")로 적힌 상품만 위에 모인다.
 *
 * 검색어가 꾸미는 말로 시작하면("제로콜라") 그 말을 뒤로 보낸 "콜라제로"로도
 * 견준다(buildReorderedMatchers). 이때도 행마다 높은 점수를 쓴다.
 *
 * 토막 일부가 이름이 아니라 제조사에만 있는 행("하림 한입쏙")은 이름만으로 맞은
 * 행 아래에 붙인다(matchesWithMaker).
 */
function rankFoodsByName(query, limit) {
  // 상표는 낱말 첫머리에서만 찾으므로 꾸미는 말을 먼저 떼고 본다("제로헤이루").
  const { modifier, rest } = splitLeadingModifier(query) ?? {
    modifier: "",
    rest: query,
  };
  const brandGroups = brandGroupsIn(rest);
  const standardRest = toStandardBrand(rest, brandGroups);
  const literal = buildNameMatcher(modifier + standardRest);
  const matchers = [
    literal,
    buildSpellingMatcher(literal),
    ...(modifier ? buildReorderedMatchers(modifier, standardRest) : []),
  ].filter(Boolean);
  // 이름은 원래 표기로 색인돼 있으므로, 훑을 말은 상표의 표기마다 늘린다.
  // 친 글자 그대로도 훑는다. 늘린 말에는 두 표기가 섞인 이름("PBICK(피빅)
  // 참치김밥")이 없다.
  const brandNorms = brandGroups.map(({ norms }) => norms);
  const typed = buildNameMatcher(query).needles.map(stripForMatch);
  const expand = (needles) =>
    needles.flatMap((needle) => spellingsOf(stripForMatch(needle), brandNorms));
  const byName = [
    ...typed,
    ...expand(matchers.flatMap((matcher) => matcher.needles)),
  ];
  const byMaker = expand(matchers.flatMap(makerNeedlesOf));
  // 이름으로 찾을 말을 먼저 채우고, 제조사로 찾을 말은 남은 자리에만 넣는다.
  // 상한을 넘겨도 이름으로 맞는 행은 빠지지 않는다.
  const nameNeedles = dropCoveredWords(byName).slice(0, MAX_NEEDLES);
  const needles = dropCoveredWords(
    [...new Set([...nameNeedles, ...byMaker])].slice(0, MAX_NEEDLES)
  );

  const standardMaker = (makerNorm) =>
    toStandardSpelling(withFormerMakerName(makerNorm), brandNorms);

  const bestScoreOf = (index, rawName, rawNorm) => {
    let name = rawName;
    let nNorm = rawNorm;
    // 바꿀 표기가 든 이름만 바꾼다(흔한 토막은 수만 행이 걸린다).
    if (
      brandNorms.some(([, ...others]) =>
        others.some((other) => rawNorm.includes(other))
      )
    ) {
      name = toStandardBrand(name, brandGroups);
      nNorm = stripForMatch(name);
    }
    let score = null;
    for (const matcher of matchers) {
      const matched = scoreNameMatch(
        matcher,
        index,
        nNorm,
        name,
        standardMaker
      );
      if (matched !== null && (score === null || matched > score)) {
        score = matched;
      }
    }
    // 동점이면 짧은 이름이 위로
    return score === null ? null : score - Math.min(nNorm.length, 200) * 0.01;
  };

  const top = [];
  forEachFoodNameMatch(needles, (index, norms) => {
    // 매장 메뉴에는 영양정보표의 이름이 덧붙어 있기도 하다(matchNameOf). 이름마다
    // 따로 견주어 높은 점수를 쓴다. 이어서 견주면 이름이 길어져 순위가 밀린다.
    const at = norms.indexOf(MENU_NAME_SEPARATOR);
    let score = bestScoreOf(
      index,
      foodNameAt(index),
      at < 0 ? norms : norms.slice(0, at)
    );
    if (at >= 0) {
      const officialNorm = norms.slice(at + 1);
      const official = bestScoreOf(index, officialNorm, officialNorm);
      if (official !== null && (score === null || official > score)) {
        score = official;
      }
    }
    if (score !== null) insertTopScore(top, index, score, limit);
  });

  return top.map((entry) => foodAt(entry.index));
}

/**
 * 제조사 이름과 견줄 검색어. 제조사로 찾지 않는 말이면 null.
 * wanted는 상표와 표기 묶음을 표준 표기로 바꾼 검색어이고, groups는 그때 쓴 묶음이다.
 */
function makerQueryOf(query) {
  const brandGroups = brandGroupsIn(query);
  const typed = stripForMatch(toStandardBrand(query, brandGroups));
  if (typed.length < MIN_TOKEN_LEN || COMMON_MAKER_WORDS.has(typed)) return null;
  if (CORPORATE_PREFIXES.some((prefix) => prefix.startsWith(typed))) return null;
  const groups = [
    ...brandGroups.map(({ norms }) => norms),
    ...variantGroupsIn(typed),
  ];
  return { wanted: toStandardSpelling(typed, groups), groups };
}

/** 비교용 이름이 짧을수록 높은 점수. 영양정보표의 이름이 덧붙어 있으면 앞의 이름만 잰다. */
function shortNameScore(index) {
  const [rawNorm] = normNameAt(index).split(MENU_NAME_SEPARATOR);
  return -Math.min(rawNorm.length, 200);
}

/**
 * 제조사 이름이 검색어로 시작하는 식품("메가커피", "지정환피자"). 식약처 DB의 매장
 * 메뉴는 매장 이름이 제조사 칸에만 있다. 이름으로 찾은 결과가 모자랄 때 그 아래를
 * 채우는 데만 쓴다(searchFoodItems).
 *
 * 법인 표기("(주)")를 떼고 첫머리만 본다. 좁혀 줄 다른 낱말이 없어서, 회사 이름
 * 중간에 우연히 든 말까지 걸리면 상관없는 상품이 붙는다. 띄어 쓴 매장 이름("파리
 * 바게뜨")도 찾도록 검색어는 토막 내지 않고 통째로 견준다. 이름과 마찬가지로 짧은
 * 이름이 위로 온다.
 */
function findFoodsByMaker(query, limit) {
  const target = makerQueryOf(query);
  if (target === null) return [];
  const { wanted, groups } = target;
  const standard = (text) => toStandardSpelling(text, groups);

  const top = [];
  forEachFoodByMaker(
    (makerNorm, maker) =>
      // 법인 표기 떼기는 느려서, 검색어가 든 제조사만 뗀다.
      standard(withFormerMakerName(makerNorm)).includes(wanted) &&
      withFormerMakerName(stripForMatch(stripCorporateSuffix(maker)))
        .split(" ")
        .some((name) => standard(name).startsWith(wanted)),
    (index) => insertTopScore(top, index, shortNameScore(index), limit)
  );
  return top.map((entry) => foodAt(entry.index));
}

// 데이터마다 한 번만 셈하는 값. 매장 메뉴를 모두 훑으므로 매장 이름을 처음 칠 때 만든다.
const storeMenuCaches = new WeakMap();

function storeMenuCache() {
  const dataset = loadDataset();
  if (!storeMenuCaches.has(dataset)) {
    const menus = [];
    forEachFoodByMaker(
      () => true,
      (index) => {
        if (foodCodeAt(index).startsWith("D")) menus.push(foodAt(index));
      }
    );
    storeMenuCaches.set(dataset, {
      menusByStores: countStoresByMenu(menus),
      orders: new Map(),
    });
  }
  return storeMenuCaches.get(dataset);
}

/**
 * 검색어가 매장 이름과 똑같으면 그 매장의 메뉴("kfc", "스타벅스"). 이름으로 찾은 결과보다
 * 위에 둔다. 두지 않으면 이름에 매장 이름이 든 납품용 소스와 파우더("KFC그레이비")가
 * 먼저 나오고, 메뉴는 남은 자리에만 나온다.
 *
 * 매장 이름의 일부("스타벅")나 다른 말이 붙은 검색어("kfc 치킨")에는 하지 않는다. 앞은
 * 다른 상품을 찾는 말일 수 있고, 뒤는 이름으로 찾는다.
 * 대표 메뉴가 먼저 온다(store-menu-order.js).
 *
 * 그 매장의 메뉴를 모두 돌려준다. 앞의 몇 개만 뽑으면 두 번 등록된 메뉴의 짝이 빠져,
 * 탄수화물이 빈 행이 보일 때가 있다(배스킨라빈스 "러브미").
 */
function findStoreMenus(query) {
  const target = makerQueryOf(query);
  if (target === null || NOT_STORE_NAMES.has(target.wanted)) return [];
  // 매장이 아닌 검색어에서도 모든 제조사와 견주므로, 제조사 이름은 바꾸지 않고 검색어의
  // 표기를 늘려 글자 그대로 견준다. 매장 이름에는 법인 표기가 없다.
  const typedNames = spellingsOf(target.wanted, target.groups);
  const storeNames = [
    ...typedNames,
    ...RENAMED_MAKER_NORMS.filter(([, former]) =>
      typedNames.includes(former)
    ).map(([now]) => now),
  ];

  const rows = [];
  forEachFoodByMaker(
    (makerNorm) => storeNames.includes(makerNorm),
    (index) => {
      if (foodCodeAt(index).startsWith("D")) rows.push(index);
    }
  );
  if (rows.length === 0) return [];
  // 순서를 정하는 데 드는 시간을 매장 이름마다 한 번만 쓴다.
  const { menusByStores, orders } = storeMenuCache();
  const key = storeNames.join("|");
  if (!orders.has(key)) {
    orders.set(
      key,
      orderStoreMenus(rows.map(foodAt), { storeNames, storeCounts: menusByStores })
    );
  }
  return orders.get(key);
}

// 검색어에 "삶은/구운/찐/볶은/튀김" 같은 상태 표현이 있으면, DB는 그
// 상태의 원재료 표제어("달걀, 삶은것" 등)를 따로 갖고 있는 경우가 많다.
// 접미사가 여러 형태로 갈리는 경우(예: 구운것/구운것(팬)/구운것(오븐))엔
// 공통 부분(querySuffix)이 든 이름을 한 번에 훑고, 마지막 조각이
// acceptSuffixes 중 하나와 같은 행만 채택한다(특수문자를 떼고 비교한다).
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

/**
 * DB 이름을 조각으로 나눈다("소고기, 한우, 등심, 생것" → 네 조각).
 * 구분자는 "_"와 ","가 섞여 있다(지금 원재료 표제어는 쉼표를 쓴다).
 */
function nameSegments(name) {
  return String(name ?? "")
    .split(/[_,]/)
    .map((segment) => segment.trim());
}

function findFoodOverride(query) {
  const qNorm = stripForMatch(query);
  if (!qNorm) return null;
  return (
    FOOD_OVERRIDES.find((row) =>
      row.queries.some((q) => stripForMatch(q) === qNorm)
    ) ?? null
  );
}

/**
 * 검색어 앞뒤에 붙은 문장부호를 뗀다("감자." → "감자"). iOS는 띄어쓰기를 두
 * 번 치면 "."을 넣는다. 떼지 않으면 표(동의어·대표 품종)와 이름 조각 비교가
 * 어긋나 고정이 사라지고, 고정된 행이 "배."라는 이름으로 기록된다. 닫는
 * 괄호는 이름의 일부라 남긴다("염교(락교)").
 */
function trimEdgePunctuation(text) {
  return text.replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N})\]]+$/gu, "");
}

function applyDisplayName(item, displayName) {
  const name = String(displayName ?? "").trim();
  if (!name) return item;
  return { ...item, FOOD_NM_KR: name };
}

/**
 * override가 식품코드로 가리키는 행. 식품코드로 바로 찾는 색인은 없어서
 * 이름이 든 행을 훑어 코드가 같은 행을 고른다.
 */
function findFoodOverrideItem(override) {
  if (!override) return null;
  const { code, name, displayName } = override;
  let found = -1;
  forEachFoodNameMatch([name], (index) => {
    if (found < 0 && foodCodeAt(index) === code) found = index;
  });
  if (found < 0) return null;
  return applyDisplayName(foodAt(found), displayName);
}

/**
 * 짧은 순수 식재료명 검색일 때만 원재료 표제어(예: "사과, 생것",
 * "달걀, 삶은것")를 따로 찾아 최상단에 고정한다. 식약처 DB는 원재료
 * 항목을 "식품, 품종…, 상태" 조각으로 등록해 두는데, 일반 랭킹만으로는
 * 같은 단어로 시작하는 수많은 가공식품에 묻힌다. 가공식품/조리식품 형태를
 * 가리키는 검색어(가루/즙/주스/잼/통조림/냉동/건조)는 제외한다.
 *
 * 돌려주는 값은 찾을 대상의 목록이다. 보통 하나이고, 동의어 표가 여러
 * 식품을 가리키면 여럿이다("등심" → 돼지고기 등심, 소고기 한우 등심).
 * 걸리지 않는 검색어면 빈 배열. 대상마다 head는 찾을 이름의 앞 조각들(식품,
 * 동의어 표가 품종까지 정하면 품종 포함), stateRule은 마지막 조각(상태)을
 * 고르는 규칙이다. 검색어에 상태 표현이 없으면 생것이다(RAW_DEFAULT_STATE에
 * 적어 둔 식품은 그 상태). label은 대상이 여럿일 때 서로 가려 보여 줄
 * 이름이고("돼지고기 등심"), 하나면 null이다(검색어 그대로 보여 준다).
 */
function buildRawVariantQueries(query) {
  const trimmed = trimEdgePunctuation(query.trim().replace(/\s+/g, ""));
  if (!trimmed) return [];
  // 상태 조각은 한글 식재료명 관례이므로 한글이 없는 검색어(영문 브랜드명
  // 등)는 애초에 걸릴 리 없어 훑지 않는다.
  if (!/\p{Script=Hangul}/u.test(trimmed)) return [];
  if (/가루|분말|즙|주스|잼|통조림|냉동|건조/.test(trimmed)) return [];

  const statedRule = STATE_RULES.find((rule) => rule.pattern.test(trimmed));
  const foodPart = statedRule
    ? trimmed.replace(statedRule.pattern, "")
    : trimmed;

  // 앞 조각이 식품 이름과 정확히 같은 원재료 행만 채택하므로 오탐 위험이
  // 없어, 다단어 토큰화용 MIN_TOKEN_LEN(2)과 달리 1글자 식재료명("밤",
  // "배" 등)도 허용한다.
  const normalized = stripForMatch(foodPart);
  if (normalized.length < 1 || normalized.length > 8) return [];

  const targets = [
    Object.hasOwn(RAW_VARIANT_SYNONYMS, foodPart)
      ? RAW_VARIANT_SYNONYMS[foodPart]
      : foodPart,
  ].flat();
  return targets.map((target) => {
    const head = nameSegments(target);
    return {
      head,
      stateRule: statedRule ?? defaultStateRuleOf(head),
      hasStatedState: Boolean(statedRule),
      label: targets.length > 1 ? head.join(" ") : null,
    };
  });
}

/** 검색어에 상태가 없을 때의 상태 규칙. 보통 생것이고, 표에 있으면 그 상태. */
function defaultStateRuleOf(head) {
  const food = head.join(", ");
  if (!Object.hasOwn(RAW_DEFAULT_STATE, food)) return DEFAULT_STATE_RULE;
  const state = stripForMatch(RAW_DEFAULT_STATE[food]);
  return (
    STATE_RULES.find((rule) =>
      rule.acceptSuffixes.some((suffix) => stripForMatch(suffix) === state)
    ) ?? DEFAULT_STATE_RULE
  );
}

// 대표 표제어가 없고 품종별로만 나뉜 식재료(예: "옥수수, 단옥수수, 생것"/
// 메옥수수/찰옥수수)를 DB 등록순으로 나열할 때 보여줄 최대 개수.
// RAW_VARIETY_ORDER에 대표 품종을 적어 둔 식품은 적어 둔 품종만 나온다.
const MAX_VARIETY_CANDIDATES = 3;

/**
 * 품종 행을 보여 줄 이름. 품종 이름에 식품 이름이 들어 있으면 품종만
 * ("단옥수수", "늙은오이"), 아니면 식품 이름을 앞에 붙인다("돼지고기 삼겹살",
 * "소고기 한우 등심"). 품종만 보여 주면 "앞다리"처럼 무엇인지 알 수 없다.
 * 생것이 아닌 상태는 끝에 붙인다("돼지고기 삼겹살 삶은것"). 붙이지 않으면
 * 영양값이 다른 생것 행과 이름이 같아 기록·마이 식단에서 구분되지 않고,
 * "국수, 말린것, 삶은것"이 "국수 말린것"으로 보여 삶은 것인지 알 수 없다.
 */
function varietyDisplayName(head, variety, state) {
  const label = nameSegments(variety).join(" ");
  const name = label.includes(head[0]) ? label : `${head.join(" ")} ${label}`;
  return state ? `${name} ${state}` : name;
}

/**
 * 원재료 표제어를 이름 조각 단위로 찾아 두 단계로 채택한다.
 * 1) "{식품}, {상태}"처럼 앞 조각 바로 뒤가 상태인 행이 있으면 그것만
 *    채택하고, 사용자에게는 검색한 단어 그대로 보여 준다. 검색어가 여러
 *    식품을 가리키면(label이 있음) 식품이 드러나는 이름으로 보여 준다
 *    ("등심" → "돼지고기 등심", "소고기 한우 등심").
 * 2) 없으면 "{식품}, {품종…}, {상태}"처럼 사이에 품종 조각이 낀 행(품종
 *    분화)을 채택한다. 품종 조각 수는 가리지 않는다("소고기, 한우, 등심,
 *    생것"은 둘).
 *    - RAW_VARIETY_ORDER에 식품이 있으면 적어 둔 품종만 그 순서로. 품종을
 *      하나만 적어 둔 식품은 검색한 단어 그대로 보여 준다.
 *    - 없으면 가장 일반적인 이름만 DB 등록순으로 MAX_VARIETY_CANDIDATES개
 *      까지. 부위 조각(RAW_PART_SEGMENTS)이 든 행은 품종이 아니라서 빼고
 *      ("호박, 잎, 생것"), 남은 것 중 품종 조각이 가장 적은 행들만 받는다
 *      ("굴, 참굴, 생것"은 받고 "굴, 참굴, 양식, 생것"은 받지 않는다).
 * 앞 조각이 식품 이름과 완전히 같아야 하므로 이름이 그 글자로 시작할 뿐인
 * 복합어("오이고추" 등)는 걸리지 않는다. 둘 다 없으면 빈 배열.
 *
 * 상태 조각이 든 이름만 훑고(생것은 1,400행쯤) 그중 식품 이름으로 시작하는
 * 원재료 행을 고른다. 원재료 표제어만 고정 대상이다. 특수문자를 떼고
 * 비교하다 보니 이름이 우연히 같은 가공식품("야채튀김" 제품 등)도 걸리는데,
 * 그런 행을 최상단에 올리고 이름까지 바꿔 보여 주면 안 된다.
 */
function findRawVariantCandidates(rawVariant, originalQuery) {
  const { head, stateRule, hasStatedState, label } = rawVariant;
  const headNorm = stripForMatch(head.join(""));
  const stateNorms = stateRule.acceptSuffixes.map(stripForMatch);
  const exactNorms = stateNorms.map((state) => headNorm + state);

  // 특수문자를 떼면 같아지는 이름이 있다("한우(1등급)"과 "한우(1++등급)").
  // 조각까지 글자 그대로 같은 행(exactIndex)을 먼저 쓰고, 없으면 특수문자를
  // 뗀 이름이 같은 첫 행(looseExactIndex)을 쓴다("넙치광어" → "넙치(광어)").
  let exactIndex = -1;
  let looseExactIndex = -1;
  const varieties = [];
  forEachFoodNameMatch([stateRule.querySuffix], (index, nNorm) => {
    if (exactIndex >= 0 || !nNorm.startsWith(headNorm)) return;
    if (!foodCodeAt(index).startsWith("R")) return;
    const segments = nameSegments(foodNameAt(index));
    if (exactNorms.includes(nNorm)) {
      if (
        segments.length === head.length + 1 &&
        head.every((part, k) => segments[k] === part)
      ) {
        exactIndex = index;
      } else if (looseExactIndex < 0) {
        looseExactIndex = index;
      }
      return;
    }
    const middle = segments.slice(head.length, -1);
    if (middle.length === 0) return;
    if (!head.every((part, k) => segments[k] === part)) return;
    if (!stateNorms.includes(stripForMatch(segments[segments.length - 1]))) {
      return;
    }
    varieties.push({
      index,
      variety: middle.join(", "),
      // 생것은 이름에 붙이지 않는다.
      state:
        stateRule === DEFAULT_STATE_RULE ? "" : segments[segments.length - 1],
      depth: middle.length,
      isPart: middle.some((segment) => RAW_PART_SEGMENTS.has(segment)),
    });
  });

  // 상태 조각과 동의어 치환은 내부 처리일 뿐이라, 행이 하나로 정해지면
  // 사용자에게는 검색한 단어 그대로 보여 준다.
  const displayQuery = trimEdgePunctuation(
    originalQuery.trim().replace(/\s+/g, " ")
  );
  if (exactIndex < 0) exactIndex = looseExactIndex;
  if (exactIndex >= 0) {
    if (!label) return [applyDisplayName(foodAt(exactIndex), displayQuery)];
    // 생것은 이름에 붙이지 않는다(품종 행과 같은 규칙).
    const state =
      stateRule === DEFAULT_STATE_RULE
        ? ""
        : nameSegments(foodNameAt(exactIndex)).pop();
    return [
      applyDisplayName(
        foodAt(exactIndex),
        [label, state].filter(Boolean).join(" ")
      ),
    ];
  }

  const food = head.join(", ");
  if (Object.hasOwn(RAW_VARIETY_ORDER, food)) {
    // 표의 줄은 품종 이름이거나 { variety, name }(보여 줄 이름을 따로 적음).
    const order = RAW_VARIETY_ORDER[food].map((entry) => ({
      variety: nameSegments(entry.variety ?? entry).join(", "),
      name: entry.name ?? null,
    }));
    const listed = order
      .map(({ variety, name }) => {
        const row = varieties.find(
          (candidate) => candidate.variety === variety
        );
        if (!row) return null;
        if (order.length === 1) {
          // 검색어가 여러 식품을 가리키면 검색어 그대로는 서로 가릴 수 없다.
          const single = label
            ? [label, row.state].filter(Boolean).join(" ")
            : displayQuery;
          return applyDisplayName(foodAt(row.index), single);
        }
        const displayName = name
          ? [name, row.state].filter(Boolean).join(" ")
          : varietyDisplayName(head, variety, row.state);
        return applyDisplayName(foodAt(row.index), displayName);
      })
      .filter(Boolean);
    // 상태를 함께 친 검색어인데 표의 품종에 그 상태의 행이 하나도 없으면
    // 아래 기본 규칙으로 찾는다("찐 새우" → 꽃새우 찐것). 상태가 없는
    // 검색어는 표에 적은 품종만 보인다("당면"에 분모자를 올리지 않는다).
    if (listed.length > 0 || !hasStatedState) return listed;
  }
  // 한 글자만 친 검색어("맛", "피", "조")는 다른 말을 치다가 지나가는 글자인
  // 경우가 많다. 표에 없으면 품종 조각이 하나이고 그 이름이 식품 이름으로
  // 끝나는 행만 받는다("굴" → 석굴·참굴, "감" → 단감, "게" → 꽃게).
  // "맛, 붉은맛(큰죽합)"이나 "피, IEC525(NO.5), 도정", "조, 메조, 도정" 같은
  // 행이 한 글자 검색의 맨 위에 오지 않는다. 상태를 함께 친 검색어("삶은
  // 팥")는 식품을 찾는 것이 분명하므로 가리지 않는다.
  const isBareOneChar = headNorm.length === 1 && !hasStatedState;
  const general = varieties.filter(
    (row) =>
      !row.isPart &&
      (!isBareOneChar ||
        (row.depth === 1 && stripForMatch(row.variety).endsWith(headNorm)))
  );
  const fewest = Math.min(...general.map((row) => row.depth));
  return general
    .filter((row) => row.depth === fewest)
    .slice(0, MAX_VARIETY_CANDIDATES)
    .map(({ index, variety, state }) =>
      applyDisplayName(foodAt(index), varietyDisplayName(head, variety, state))
    );
}

/**
 * 같은 식품을 한 번만 남긴다. 아래 둘 중 하나라도 맞으면 같은 식품이다.
 * - 식품코드: 고정 항목은 이름을 검색어로 바꿔 보여 주므로 내용으로는
 *   원래 행과 겹치지 않는다. 같은 행이 순위 결과에 또 나오면 코드로 거른다.
 * - 내용(productIdentity): key가 같고, 나머지 값도 맞는다(isSameProduct).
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
    const { key, ...rest } = productIdentity(item);
    const productSlots = slotsByProduct.get(key) ?? [];
    let slot = slotByCode.get(codeKey);
    if (slot === undefined) {
      slot = productSlots.find((s) => isSameProduct(groups[s].identity, rest));
    }
    if (slot === undefined) {
      slot = groups.length;
      groups.push({ pinned: i < pinnedCount, identity: rest, rep: null });
    }
    slotByCode.set(codeKey, slot);
    if (!productSlots.includes(slot)) {
      slotsByProduct.set(key, [...productSlots, slot]);
    }

    const group = groups[slot];
    // 비어 있던 값은 합친 행의 값으로 채워, 값이 다른 세 번째 행이 섞이지 않게 한다.
    group.identity = {
      ...group.identity,
      fiber: group.identity.fiber || rest.fiber,
      macros: { ...rest.macros, ...group.identity.macros },
    };
    const member = {
      item,
      brand: ownBrandOf(item),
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
  const override = findFoodOverride(query);
  // 식품코드로 지정한 행이 있으면 원재료 표제어 찾기는 생략한다.
  const rawVariants = override ? [] : buildRawVariantQueries(query);

  // 지정한 행 → 원재료 표제어(상태 정확 일치/품종 후보) 순으로 최상단에 고정한다.
  // 그 아래에 매장 메뉴(매장 이름만 친 검색어), 이름으로 찾은 행이 온다.
  const pinned = [
    findFoodOverrideItem(override),
    ...rawVariants.flatMap((rawVariant) =>
      findRawVariantCandidates(rawVariant, query)
    ),
  ].filter(Boolean);
  // 같은 식품을 합치면 수가 줄어드니, 합친 뒤에도 결과 수를 채우도록
  // 넉넉히 뽑는다. 그래도 모자라면 더 크게 다시 뽑는다. 뽑힌 수가 limit보다
  // 적으면 맞는 행을 다 본 것이다.
  const wanted = MAX_RESULT_ITEMS + pinned.length;
  const storeMenus = findStoreMenus(query);
  for (let limit = wanted * RANK_OVERFETCH; ; limit *= 4) {
    const ranked = rankFoodsByName(query, limit);
    const found = [...pinned, ...storeMenus, ...ranked];
    const items = dedupeItems(found, pinned.length);
    if (items.length >= MAX_RESULT_ITEMS) return items.slice(0, MAX_RESULT_ITEMS);
    if (ranked.length < limit) {
      // 원재료나 대표 음식이 나왔으면 매장이 아니라 음식을 찾는 말이다. "대하"(새우)를
      // "(주)대하"의 빵으로 채우지 않는다.
      if (items.some(isGenericFoodRow)) return items;
      return fillWithMakerFoods(query, found, pinned.length);
    }
  }
}

/** 이름으로 찾은 결과(found) 아래의 빈자리를 제조사로 찾은 상품으로 채운다. */
function fillWithMakerFoods(query, found, pinnedCount) {
  for (let limit = MAX_RESULT_ITEMS * RANK_OVERFETCH; ; limit *= 4) {
    const byMaker = findFoodsByMaker(query, limit);
    const items = dedupeItems([...found, ...byMaker], pinnedCount);
    if (items.length >= MAX_RESULT_ITEMS || byMaker.length < limit) {
      return items.slice(0, MAX_RESULT_ITEMS);
    }
  }
}

/**
 * 앱에 내려 주는 모양의 검색 결과(최대 MAX_RESULT_ITEMS건).
 * 합치기가 끝난 결과에 1개 무게를 채우고, 대용량 봉지의 1회분
 * (pack-serving-sizes.js), 음식의 단위(food-units.js), 매장 메뉴 이름
 * (store-menu-names.js), 표시 이름, 브랜드를 정리한다.
 */
function searchFoodForClient(query) {
  return searchFoodItems(query)
    .map(withRawUnitWeight)
    .map(withPackServing)
    .map(withGramUnit)
    .map(withStoreMenuName)
    .map(sanitizeItemForDisplay);
}

module.exports = {
  MAX_QUERY_LENGTH,
  MAX_RESULT_ITEMS,
  brandWordPattern,
  splitLeadingModifier,
  searchFoodItems,
  searchFoodForClient,
};
