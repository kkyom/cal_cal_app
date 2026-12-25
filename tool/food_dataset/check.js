#!/usr/bin/env node
/**
 * 배포 전 점검: functions/data/foods.bin.gz가 있고, 읽히고, 검색이 되는지.
 *
 * 데이터는 첫 검색 때 적재되므로 `require('./index.js')`만으로는 파일이
 * 빠졌거나 깨진 것을 알 수 없다. 그대로 배포되면 모든 검색이 실패한다.
 * CI와 firebase.json의 functions predeploy에서 이 스크립트를 돌린다.
 *
 * CI는 운영과 같은 Node 버전으로 돈다. 데이터 파일은 로컬 Node로 만들기
 * 때문에, 버전 사이에 유니코드 처리가 달라 생기는 어긋남도 CI에서 잡힌다.
 */
const path = require("path");

const MIN_ROWS = 300000;
const PROBES = ["김밥", "우유", "신라면"];
// 검색 로직 대조에 쓸 표본 행 수. 행마다 검색어를 세 개씩 뽑는다.
const SCAN_SAMPLES = 20;

const dataset = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "food-dataset.js"
));

const {
  OFFICIAL_MENU_NAMES,
  STORE_MENU_CATEGORIES,
  matchNameOf,
  menuHintsIn,
  splitStoreMenuName,
  withChartValues,
  withStoreMenuName,
} = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "store-menu-names.js"
));

const quietLog = console.log;
console.log = () => {};
let loaded;
try {
  loaded = dataset.loadDataset();
} catch (err) {
  console.error(`✖ 식품 데이터를 읽지 못했습니다: ${err?.message ?? err}`);
  console.error("  tool/food_dataset/dump.js로 다시 만들거나 파일이 커밋됐는지 확인하세요.");
  process.exit(1);
} finally {
  console.log = quietLog;
}

const problems = [];
if (loaded.rowCount < MIN_ROWS) {
  problems.push(`행 수가 너무 적습니다: ${loaded.rowCount.toLocaleString()}건`);
}
// 파일에 든 비교용 이름은 만들 때의 matchNameOf 결과다. 그 뒤에 규칙이나 영양정보표의
// 이름(store-menu-names.js)만 고치고 파일을 다시 만들지 않으면 검색어와 이름이 서로
// 다른 규칙으로 정규화돼, 오류 없이 검색 결과만 빠진다.
let staleNames = 0;
const normNames = new Array(loaded.rowCount);
for (let i = 0; i < loaded.rowCount; i++) {
  normNames[i] = dataset.normNameAt(i);
  if (matchNameOf(dataset.foodCodeAt(i), dataset.foodNameAt(i)) !== normNames[i]) {
    staleNames++;
  }
}
if (staleNames > 0) {
  problems.push(
    `비교용 이름 ${staleNames.toLocaleString()}건이 지금의 정규화 규칙과 다릅니다. ` +
      "node tool/food_dataset/dump.js --build-only로 다시 만드세요"
  );
}
for (const probe of PROBES) {
  if (dataset.findFoodsByName(probe).length === 0) {
    problems.push(`"${probe}" 검색 결과가 0건입니다`);
  }
}

// 검색은 이름을 이은 문자열 하나에서 위치를 찾아 행 번호로 바꾼다. 그 계산이
// 어긋나면 오류 없이 일부 행만 빠지므로, 행마다 하나씩 비교하는 단순한
// 방법과 걸리는 행이 같은지 이 파일의 실제 이름들로 확인한다.
const matchedRows = (needles) => {
  const rows = [];
  dataset.forEachFoodNameMatch(needles, (i) => rows.push(i));
  return rows.join(",");
};
const expectedRows = (needles) => {
  const rows = [];
  for (let i = 0; i < normNames.length; i++) {
    if (needles.some((n) => normNames[i].includes(n))) rows.push(i);
  }
  return rows.join(",");
};
const last = loaded.rowCount - 1;
const samples = [...PROBES.map(dataset.stripForMatch), normNames[0], normNames[last]];
for (let k = 1; k <= SCAN_SAMPLES; k++) {
  // 표본 행 이름의 앞·가운데·끝에서 두세 글자씩 떼어 검색어로 쓴다.
  const name = normNames[Math.floor((last * k) / (SCAN_SAMPLES + 1))];
  const mid = Math.floor(name.length / 2);
  samples.push(name.slice(0, 2), name.slice(mid, mid + 3), name.slice(-2));
}
const needles = [...new Set(samples.filter(Boolean))];
const mismatched = needles.filter((n) => matchedRows([n]) !== expectedRows([n]));
for (let k = 0; k + 1 < needles.length; k += 7) {
  const pair = [needles[k], needles[k + 1]];
  if (matchedRows(pair) !== expectedRows(pair)) mismatched.push(pair.join("+"));
}
if (mismatched.length > 0) {
  problems.push(
    `검색어 ${mismatched.length}개에서 걸리는 행이 단순 비교와 다릅니다 ` +
      `(예: "${mismatched[0]}"). functions/food-dataset.js의 검색 로직을 확인하세요`
  );
}
// 원재료 1개 무게 표는 식품코드로 찾는다. 데이터를 새로 받아 코드가 바뀌면
// 오류 없이 무게만 빠지거나, 다른 식품(흰자 등)에 무게가 붙을 수 있다.
const { RAW_FOOD_UNIT_WEIGHTS } = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "raw-food-unit-weights.js"
));
const unitWeightNames = new Map();
for (const { food, grams, unit, rows } of RAW_FOOD_UNIT_WEIGHTS) {
  if (!(Number.isFinite(grams) && grams > 0)) {
    problems.push(`1개 무게 표의 "${food}" 무게가 잘못됐습니다: ${grams}`);
  }
  // 앱이 "1모(300g)"처럼 숫자 뒤에 그대로 붙이므로 한글 한두 글자만 받는다.
  if (unit !== undefined && !/^[가-힣]{1,2}$/.test(unit)) {
    problems.push(`1개 무게 표의 "${food}" 단위가 잘못됐습니다: ${JSON.stringify(unit)}`);
  }
  for (const [code, name] of Object.entries(rows)) {
    if (unitWeightNames.has(code)) {
      problems.push(`1개 무게 표에 식품코드 ${code}가 두 번 있습니다`);
    }
    unitWeightNames.set(code, name);
  }
}
const unitWeightFound = new Set();
for (let i = 0; i < loaded.rowCount; i++) {
  const code = dataset.foodCodeAt(i);
  if (!unitWeightNames.has(code)) continue;
  unitWeightFound.add(code);
  if (dataset.foodNameAt(i) !== unitWeightNames.get(code)) {
    problems.push(
      `1개 무게 표의 ${code}는 "${unitWeightNames.get(code)}"인데 데이터에서는 ` +
        `"${dataset.foodNameAt(i)}"입니다. functions/raw-food-unit-weights.js를 고치세요`
    );
  }
}
for (const [code, name] of unitWeightNames) {
  if (!code.startsWith("R")) {
    problems.push(`1개 무게 표의 ${code}(${name})는 원재료(R) 코드가 아닙니다`);
  }
  if (!unitWeightFound.has(code)) {
    problems.push(
      `1개 무게 표의 ${code}(${name})가 데이터에 없습니다. ` +
        "functions/raw-food-unit-weights.js를 고치세요"
    );
  }
}

// 원본의 틀린 영양값을 바로잡는 표(source_fixes.js)는 데이터 파일을 만들 때 쓴다. 고친
// 뒤 다시 만들지 않았거나, 원본이 바뀌어 dump.js가 고치지 않은 줄을 잡는다.
const { SOURCE_FIXES, isSourceFixApplied } = require("./source_fixes.js");
const sourceFixRows = new Map();
for (let i = 0; i < loaded.rowCount; i++) {
  const code = dataset.foodCodeAt(i);
  if (Object.hasOwn(SOURCE_FIXES, code)) sourceFixRows.set(code, dataset.foodAt(i));
}
for (const [code, fix] of Object.entries(SOURCE_FIXES)) {
  if (!isSourceFixApplied(sourceFixRows.get(code), fix)) {
    problems.push(
      `source_fixes.js의 "${fix.name}"(${code}) 줄이 데이터에 들어 있지 않습니다. ` +
        "node tool/food_dataset/dump.js --build-only로 다시 만드세요. 원본이 달라졌다고 " +
        "나오면, 값이 바로잡혔을 때만 줄을 지우고 이름만 바뀌었으면 name을 고치세요"
    );
  }
}

// 대용량 봉지의 1회분 표는 제조사, 식품 종류, 상품 이름으로 찾는다. 데이터를 새로
// 받아 이름이 바뀌면 오류 없이 봉지 무게로 돌아가므로, 줄마다 걸리는 행이 있는지
// 본다. 쓰이지 않는 except의 말도 잡는다.
const { PACK_SERVINGS, exceptionsOf, matchesPackServing, packServingOf } = require(
  path.resolve(__dirname, "..", "..", "functions", "pack-serving-sizes.js")
);
const packServingPath = "functions/pack-serving-sizes.js";
const packServingRows = new Map(PACK_SERVINGS.map((row) => [row, 0]));
const usedExceptions = new Set();
for (let i = 0; i < loaded.rowCount; i++) {
  const food = dataset.foodAt(i);
  const row = packServingOf(food);
  if (row !== null) packServingRows.set(row, packServingRows.get(row) + 1);
  for (const candidate of PACK_SERVINGS) {
    if (!matchesPackServing(candidate, food)) continue;
    for (const pattern of exceptionsOf(candidate, food)) usedExceptions.add(pattern);
  }
}
for (const [{ label, minPackGrams, grams, unit, except = [] }, count] of packServingRows) {
  const line = `1회분 표의 "${label}" 줄`;
  if (!(grams > 0 && minPackGrams > grams)) {
    problems.push(`${line}: 무게가 잘못됐습니다. ${packServingPath}를 고치세요`);
  }
  // 1개 무게 표와 같이 앱이 숫자 뒤에 그대로 붙인다.
  if (!/^[가-힣]{1,2}$/.test(unit)) {
    problems.push(`${line}: 단위가 잘못됐습니다: ${JSON.stringify(unit)}`);
  }
  if (count === 0) {
    problems.push(`${line}에 걸리는 상품이 데이터에 없습니다. ${packServingPath}를 고치세요`);
  }
  for (const pattern of except) {
    if (!usedExceptions.has(pattern)) {
      problems.push(
        `${line}의 except ${pattern}로 빠지는 상품이 데이터에 없습니다. ${packServingPath}를 고치세요`
      );
    }
  }
}

// 매장 메뉴 이름에서 떼는 분류는 이름 앞에 적힌 글자로 찾는다. 데이터를 새로 받아
// 표기가 바뀌면 오류 없이 "버거 빅맥 버거"로 돌아가므로, 분류마다 걸리는 행이
// 있는지 본다.
// 영양정보표의 이름은 식품코드로 붙인다. 코드가 없어지거나 다른 메뉴에 다시 쓰이면
// 엉뚱한 이름이 보이므로, 데이터의 원래 이름까지 맞는지 본다. 표의 값(chart)은 데이터
// 파일을 만들 때 넣으므로, 고친 뒤 다시 만들지 않은 것도 잡는다.
const officialMenuDbNames = new Map();
const unusedMenuCategories = new Set(Object.keys(STORE_MENU_CATEGORIES));
// 여러 분류가 함께 쓰는 hints가 있어, 분류가 아니라 규칙마다 본다.
const unusedMenuHints = new Map(
  Object.values(STORE_MENU_CATEGORIES).map(({ hints }) => [hints, new Set(hints)])
);
let renamedMenus = 0;
let prefixedMenus = 0;
for (let i = 0; i < loaded.rowCount; i++) {
  const code = dataset.foodCodeAt(i);
  if (!code.startsWith("D")) continue;
  if (Object.hasOwn(OFFICIAL_MENU_NAMES, code)) {
    officialMenuDbNames.set(code, dataset.foodNameAt(i));
    const row = dataset.foodAt(i);
    const expected = withChartValues(row);
    if (Object.keys(expected).some((field) => expected[field] !== row[field])) {
      problems.push(
        `${row.FOOD_NM_KR}(${code})의 값이 OFFICIAL_MENU_NAMES의 chart와 다릅니다. ` +
          "node tool/food_dataset/dump.js --build-only로 다시 만드세요"
      );
    }
  }
  const row = dataset.foodAt(i);
  const parts = splitStoreMenuName(row);
  if (parts === null) continue;
  if (withStoreMenuName(row) === row) prefixedMenus++;
  else renamedMenus++;
  const [category, menu] = parts;
  if (!Object.hasOwn(STORE_MENU_CATEGORIES, category)) continue;
  unusedMenuCategories.delete(category);
  const { hints } = STORE_MENU_CATEGORIES[category];
  for (const hint of menuHintsIn(category, menu)) {
    unusedMenuHints.get(hints).delete(hint);
  }
}
for (const [code, { dbName, name }] of Object.entries(OFFICIAL_MENU_NAMES)) {
  const actual = officialMenuDbNames.get(code);
  if (actual !== dbName) {
    problems.push(
      `OFFICIAL_MENU_NAMES의 "${name}"(${code})는 데이터의 이름이 "${dbName}"이어야 ` +
        `하는데 "${actual ?? "없음"}"입니다. functions/store-menu-names.js를 고치세요`
    );
  }
}
for (const category of unusedMenuCategories) {
  problems.push(
    `이름이 "${category}_"로 시작하는 매장 메뉴가 데이터에 없습니다. ` +
      `functions/store-menu-names.js를 고치세요`
  );
}
for (const [hints, unused] of unusedMenuHints) {
  if (unused.size === 0) continue;
  const [category] = Object.entries(STORE_MENU_CATEGORIES).find(
    ([, rule]) => rule.hints === hints
  );
  problems.push(
    `"${category}" 분류의 hints 가운데 걸리는 매장 메뉴가 없는 말이 있습니다: ` +
      `${[...unused].join(", ")}. functions/store-menu-names.js를 고치세요`
  );
}

// 음식의 단위(food-units.js)는 식품코드의 종류 번호로 정한다. 데이터를 새로 받아
// mL로 적힌 처음 보는 종류가 생기면 고체가 mL로 보일 수 있다. 용량 표기가 달라져
// 단위를 바꾸지 못하는 행도 여기서 잡는다.
const {
  GRAM_FOOD_KINDS,
  ML_FOOD_KINDS,
  AMOUNT_FIELDS,
  foodKindOf,
  withGramUnit,
} = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "food-units.js"
));
const unitTablePath = "functions/food-units.js";
const isMlAmount = (value) => /ml|㎖/i.test(String(value ?? ""));
for (const kind of Object.keys(GRAM_FOOD_KINDS)) {
  if (Object.hasOwn(ML_FOOD_KINDS, kind)) {
    problems.push(
      `음식 종류 ${kind}번이 g과 mL 표에 모두 있습니다. ${unitTablePath}를 고치세요`
    );
  }
}
let gramFoodRows = 0;
let mlFoodRows = 0;
const unknownMlKinds = new Map();
for (let i = 0; i < loaded.rowCount; i++) {
  const kind = foodKindOf(dataset.foodCodeAt(i));
  if (kind === null) continue;
  const row = dataset.foodAt(i);
  if (!AMOUNT_FIELDS.some((field) => isMlAmount(row[field]))) continue;
  if (Object.hasOwn(ML_FOOD_KINDS, kind)) {
    mlFoodRows++;
  } else if (!Object.hasOwn(GRAM_FOOD_KINDS, kind)) {
    unknownMlKinds.set(kind, `${row.FOOD_NM_KR}(${row.FOOD_CD})`);
  } else {
    gramFoodRows++;
    const shown = withGramUnit(row);
    const left = AMOUNT_FIELDS.find((field) => isMlAmount(shown[field]));
    if (left) {
      problems.push(
        `${row.FOOD_CD}(${row.FOOD_NM_KR})의 ${left} "${row[left]}"를 g으로 ` +
          `바꾸지 못했습니다. ${unitTablePath}를 고치세요`
      );
    }
  }
}
for (const [kind, example] of unknownMlKinds) {
  problems.push(
    `음식 종류 ${kind}번에 mL로 적힌 행이 있습니다(예: ${example}). g과 mL 중 ` +
      `무엇으로 보일지 ${unitTablePath}에 적으세요`
  );
}

// 맨 위 고정 표(raw-food-overrides.js)는 DB 이름으로 행을 찾는다. 데이터를 새로
// 받아 이름이나 코드가 바뀌면 오류 없이 고정만 사라지므로, 표가 가리키는 행이
// 데이터에 있는지 확인한다.
const {
  FOOD_OVERRIDES,
  RAW_VARIETY_ORDER,
  RAW_DEFAULT_STATE,
  RAW_VARIANT_SYNONYMS,
} = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "raw-food-overrides.js"
));
const { brandWordPattern, searchFoodItems } = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "food-search.js"
));
const segmentsOf = (name) => name.split(/[_,]/).map((part) => part.trim());
const nameByCode = new Map();
// 원재료 이름에서 상태(마지막 조각)를 뗀 앞부분: "오이|다다기", "소고기|한우|등심"
const rawStems = new Set();
// 원재료 이름의 첫 조각(식품 이름)과, 조각을 모두 이은 이름
const rawHeads = new Set();
const rawNames = new Set();
for (let i = 0; i < loaded.rowCount; i++) {
  const code = dataset.foodCodeAt(i);
  nameByCode.set(code, dataset.foodNameAt(i));
  if (!code.startsWith("R")) continue;
  const segments = segmentsOf(dataset.foodNameAt(i));
  rawNames.add(segments.join("|"));
  if (segments.length < 2) continue;
  rawStems.add(segments.slice(0, -1).join("|"));
  rawHeads.add(segments[0]);
}
const tablePath = "functions/raw-food-overrides.js";
for (const { queries, code, name } of FOOD_OVERRIDES) {
  if (!Array.isArray(queries) || queries.length === 0) {
    problems.push(`FOOD_OVERRIDES의 ${code}(${name})에 검색어가 없습니다`);
  }
  if (nameByCode.get(code) !== name) {
    problems.push(
      `FOOD_OVERRIDES의 ${code}는 "${name}"인데 데이터에서는 ` +
        `"${nameByCode.get(code) ?? "없음"}"입니다. ${tablePath}를 고치세요`
    );
    continue;
  }
  for (const query of queries ?? []) {
    if (searchFoodItems(query)[0]?.FOOD_CD !== code) {
      problems.push(`"${query}" 검색의 1위가 FOOD_OVERRIDES의 ${code}(${name})가 아닙니다`);
    }
  }
}
for (const [food, varieties] of Object.entries(RAW_VARIETY_ORDER)) {
  if (!Array.isArray(varieties) || varieties.length === 0) {
    problems.push(`RAW_VARIETY_ORDER의 "${food}"에 품종이 없습니다`);
    continue;
  }
  const varietyNames = varieties.map((entry) => entry?.variety ?? entry);
  for (const variety of varietyNames) {
    const stem = [...segmentsOf(food), ...segmentsOf(variety)].join("|");
    if (!rawStems.has(stem)) {
      problems.push(
        `RAW_VARIETY_ORDER의 "${food}" 품종 "${variety}"에 맞는 원재료 행이 ` +
          `데이터에 없습니다("${food}, ${variety}, {상태}"). ${tablePath}를 고치세요`
      );
    }
  }
  // 행이 있어도 표의 줄이 쓰이지 않을 수 있다("{식품}, 생것" 행이 있으면 그
  // 행이 이긴다). 실제로 검색해서 1위가 표에 적은 품종인지 본다. 검색어에
  // 상태가 없을 때의 상태(보통 생것)로 등록된 품종이 하나도 없으면 고정할
  // 행이 없으니 보지 않는다(당면).
  const state = RAW_DEFAULT_STATE[food] ?? "생것";
  const expected = varietyNames
    .map((variety) =>
      [...segmentsOf(food), ...segmentsOf(variety), state].join("|")
    )
    .find((name) => rawNames.has(name));
  // 키가 품종까지 포함하면("상추, 결구(양상추)") 동의어로만 닿으므로 건너뛴다.
  if (expected && !food.includes(",")) {
    const top = searchFoodItems(food)[0];
    const topName = segmentsOf(nameByCode.get(top?.FOOD_CD) ?? "").join("|");
    if (topName !== expected) {
      problems.push(
        `RAW_VARIETY_ORDER의 "${food}": "${food}" 검색의 1위가 ` +
          `"${expected.replaceAll("|", ", ")}"가 아니라 ` +
          `"${nameByCode.get(top?.FOOD_CD) ?? "없음"}"입니다. 표의 줄이 쓰이지 ` +
          `않습니다. ${tablePath}를 고치세요`
      );
    }
  }
}
// 값이 배열이면 여러 식품을 가리키는 말이다(등심 → 돼지고기 등심, 소고기 등심).
const synonymRows = Object.entries(RAW_VARIANT_SYNONYMS).flatMap(
  ([word, targets]) => [targets].flat().map((target) => [word, target])
);
for (const [word, target] of synonymRows) {
  const segments = segmentsOf(target);
  // 검색어는 띄어쓰기를 떼고 표에서 찾으므로, 띄어쓰기나 특수문자가 든
  // 키는 영영 쓰이지 않는다.
  if (dataset.stripForMatch(word) !== word) {
    problems.push(
      `RAW_VARIANT_SYNONYMS의 키 "${word}"에 띄어쓰기나 특수문자가 있어 ` +
        `검색어와 맞지 않습니다. ${tablePath}를 고치세요`
    );
  }
  // 식품 이름만 바꾸는 줄(계란 → 달걀)은 그 이름으로 시작하는 원재료 행이
  // 있어야 한다. 없는 이름으로 바꾸면 고정이 조용히 사라진다.
  if (segments.length === 1 && !rawHeads.has(segments[0])) {
    problems.push(
      `RAW_VARIANT_SYNONYMS의 "${word}" → "${target}": "${target}"로 시작하는 ` +
        `원재료 행이 데이터에 없습니다. ${tablePath}를 고치세요`
    );
  }
  // 품종까지 적은 줄은 그 조각들로 시작하는 행이 있어야 한다. 품종 조각이
  // 더 이어질 수 있다("상추, 결구(양상추)" → "상추, 결구(양상추), 녹색, 생것").
  const stem = segments.join("|");
  if (
    segments.length >= 2 &&
    ![...rawStems].some((raw) => raw === stem || raw.startsWith(`${stem}|`))
  ) {
    problems.push(
      `RAW_VARIANT_SYNONYMS의 "${word}" → "${target}"에 맞는 원재료 행이 ` +
        `데이터에 없습니다. ${tablePath}를 고치세요`
    );
  }
}
// 행이 있어도 줄이 쓰이지 않을 수 있다(FOOD_OVERRIDES가 먼저 걸리는 등).
// 실제로 검색해서 맨 위부터 적은 순서대로 그 식품의 행이 오는지 본다.
// 상태 조각이 없는 이름("들깻잎장아찌")은 원재료 표제어가 아니라서 뺀다.
for (const [word, targets] of Object.entries(RAW_VARIANT_SYNONYMS)) {
  const results = searchFoodItems(word);
  [targets].flat().forEach((target, rank) => {
    const stem = segmentsOf(target).join("|");
    const found = segmentsOf(
      nameByCode.get(results[rank]?.FOOD_CD) ?? ""
    ).join("|");
    if (!found.startsWith(`${stem}|`)) {
      problems.push(
        `RAW_VARIANT_SYNONYMS의 "${word}": "${word}" 검색의 ${rank + 1}위가 ` +
          `"${target}"의 행이 아니라 "${found.replaceAll("|", ", ") || "없음"}"` +
          `입니다. ${tablePath}를 고치세요`
      );
    }
  });
}
for (const [food, state] of Object.entries(RAW_DEFAULT_STATE)) {
  // 상태 이름이 검색 로직이 모르는 말이면 조용히 생것으로 찾는다. 실제로
  // 검색해서 1위가 그 상태의 행인지 본다.
  const top = searchFoodItems(food)[0];
  const topSegments = segmentsOf(nameByCode.get(top?.FOOD_CD) ?? "");
  if (
    topSegments[0] !== food ||
    !topSegments[topSegments.length - 1].startsWith(state)
  ) {
    problems.push(
      `RAW_DEFAULT_STATE의 "${food}": "${state}"인데 "${food}" 검색의 1위가 ` +
        `"${nameByCode.get(top?.FOOD_CD) ?? "없음"}"입니다. ${tablePath}를 고치세요`
    );
  }
}

// 직접 넣은 상품(extra_foods.js)이 데이터 파일에 그대로 들어 있는지.
const { EXTRA_FOODS, EXTRA_CODE_PATTERN } = require("./extra_foods.js");
const extraRows = new Map();
for (let i = 0; i < loaded.rowCount; i++) {
  const code = dataset.foodCodeAt(i);
  if (EXTRA_CODE_PATTERN.test(code)) extraRows.set(code, dataset.foodAt(i));
}
const extraCodes = new Set(EXTRA_FOODS.map(({ row }) => row.FOOD_CD));
if (extraCodes.size !== EXTRA_FOODS.length) {
  problems.push("extra_foods.js에 같은 FOOD_CD가 두 번 있습니다");
}
for (const { reportNo, row } of EXTRA_FOODS) {
  const label = `extra_foods.js의 "${row.FOOD_NM_KR}"`;
  // 매장 메뉴(D)는 품목보고번호가 없다. 대신 어느 매장인지 있어야 한다.
  const hasSource = row.FOOD_CD.startsWith("D")
    ? reportNo === undefined && Boolean(row.MAKER_NM)
    : /^\d+$/.test(reportNo ?? "");
  if (!EXTRA_CODE_PATTERN.test(row.FOOD_CD) || !hasSource) {
    problems.push(`${label}: FOOD_CD, reportNo, 제조사 가운데 모양이 다른 것이 있습니다`);
    continue;
  }
  const actual = extraRows.get(row.FOOD_CD) ?? {};
  const fields = new Set([...Object.keys(row), ...Object.keys(actual)]);
  if ([...fields].some((field) => row[field] !== actual[field])) {
    problems.push(
      `${label}: 데이터 파일과 다릅니다. ` +
        "node tool/food_dataset/dump.js --build-only로 다시 만드세요"
    );
  }
}
for (const code of extraRows.keys()) {
  if (!extraCodes.has(code)) {
    problems.push(
      `${code}가 데이터 파일에만 있고 extra_foods.js에 없습니다. ` +
        "node tool/food_dataset/dump.js --build-only로 다시 만드세요"
    );
  }
}

// 표기가 다른 말의 묶음(functions/query-variants.js).
const {
  QUERY_VARIANT_GROUPS,
  BRAND_VARIANT_GROUPS,
  LEADING_MODIFIERS,
  RENAMED_MAKERS,
  TYPED_ONLY_BRAND_WORDS,
} = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "query-variants.js"
));
const variantsPath = "functions/query-variants.js";
const codesOf = (query) =>
  searchFoodItems(query)
    .map((item) => item.FOOD_CD)
    .join(" ");
const seenVariantWords = new Map();
QUERY_VARIANT_GROUPS.forEach((group, row) => {
  const label = `QUERY_VARIANT_GROUPS의 ${row + 1}번째 줄(${group.join("/")})`;
  if (!Array.isArray(group) || group.length < 2) {
    problems.push(`${label}에 말이 둘 이상 있어야 합니다. ${variantsPath}를 고치세요`);
    return;
  }
  for (const word of group) {
    // 검색어 글자 그대로에서 찾아 바꾸므로, 특수문자가 든 말은 쓰이지 않는다.
    if (dataset.stripForMatch(word) !== word || word.length < 2) {
      problems.push(
        `${label}의 "${word}"는 띄어쓰기·특수문자 없이 두 글자 이상이어야 ` +
          `합니다. ${variantsPath}를 고치세요`
      );
    }
    // 한 말이 다른 말에 들어 있으면 바꾼 검색어가 다시 걸려 엉뚱하게 바뀐다.
    // 다른 줄의 말과 겹쳐도 어느 줄이 먼저 걸리느냐에 따라 결과가 달라진다.
    for (const [other, otherRow] of seenVariantWords) {
      if (other.includes(word) || word.includes(other)) {
        problems.push(
          `${label}의 "${word}"가 ${otherRow + 1}번째 줄의 "${other}"와 ` +
            `겹칩니다. ${variantsPath}를 고치세요`
        );
      }
    }
    seenVariantWords.set(word, row);
  }
  // 묶음의 어느 말로 쳐도 결과가 같아야 한다. 다르면 원재료 고정 표
  // (raw-food-overrides.js)가 한쪽 말만 알고 있는 것이다.
  const first = codesOf(group[0]);
  for (const word of group.slice(1)) {
    if (codesOf(word) !== first) {
      problems.push(
        `${label}: "${group[0]}"와 "${word}"의 검색 결과가 다릅니다. ` +
          `${tablePath}의 표가 한쪽 말만 알고 있는지 보세요`
      );
    }
  }
  // 묶음 둘이 함께 걸리는 검색어도 표기와 상관없이 결과가 같아야 한다.
  // 다음 줄과 짝지어, 첫 말끼리와 끝 말끼리를 견준다.
  const next = QUERY_VARIANT_GROUPS[(row + 1) % QUERY_VARIANT_GROUPS.length];
  const standardPair = `${group[0]} ${next[0]}`;
  const otherPair = `${group.at(-1)} ${next.at(-1)}`;
  if (codesOf(standardPair) !== codesOf(otherPair)) {
    problems.push(
      `QUERY_VARIANT_GROUPS: "${standardPair}"와 "${otherPair}"의 검색 결과가 ` +
        `다릅니다. 표기만 다른 검색어는 결과가 같아야 합니다`
    );
  }
});

// 이름이 바뀐 매장(RENAMED_MAKERS). 지금 이름은 제조사 칸에 있어야 하고, 앞 이름은
// 없어야 한다. 앞 이름이 있으면 원본이 되돌아갔거나 다른 회사다.
const makerNorms = new Set();
for (let i = 0; i < loaded.rowCount; i++) makerNorms.add(dataset.normMakerAt(i));
for (const [now, former] of RENAMED_MAKERS) {
  if (
    !makerNorms.has(dataset.stripForMatch(now)) ||
    makerNorms.has(dataset.stripForMatch(former))
  ) {
    problems.push(
      `RENAMED_MAKERS의 ${now}/${former} 줄이 데이터의 제조사와 맞지 않습니다. ` +
        `${variantsPath}를 고치세요`
    );
  }
}

// 상표의 한글·영문 표기 묶음(functions/query-variants.js).
// 표준 표기로 바꾼 검색어는 이름 안 어디서든 찾으므로, 표준 표기가 낱말
// 중간에 든 이름은 다른 표기로 쳐도 걸린다. 그런 이름이 있는 줄은 표준 표기를
// 바꾸거나 뺀다. 아래는 확인하고 그대로 둔 이름이다. "yorihada"만 쳐서는
// 20위 안에 오지 않지만, "yorihada 오징어"처럼 그 이름의 말을 함께 치면
// 나온다. 첫 말을 "yorihada"로 바꾸면 "바다를 요리하다"로 이 상품을 찾지
// 못한다.
const KNOWN_MIDWORD_NAMES = new Set(["바다를요리하다.황토구이오징어"]);
const seenBrandWords = new Map();
BRAND_VARIANT_GROUPS.forEach((group, row) => {
  if (!Array.isArray(group) || group.length < 2) {
    problems.push(
      `BRAND_VARIANT_GROUPS의 ${row + 1}번째 줄에 표기가 둘 이상 있어야 ` +
        `합니다. ${variantsPath}를 고치세요`
    );
    return;
  }
  const label = `BRAND_VARIANT_GROUPS의 ${group.join("/")} 줄`;
  group.forEach((word, k) => {
    const norm = dataset.stripForMatch(word);
    if (norm.length < 2) {
      problems.push(
        `${label}의 "${word}"는 한글·영문·숫자로 두 글자 이상이어야 합니다. ` +
          `${variantsPath}를 고치세요`
      );
      return;
    }
    for (const [other, otherLabel] of seenBrandWords) {
      if (other.includes(norm) || norm.includes(other)) {
        problems.push(
          `${label}의 "${word}"가 ${otherLabel}의 "${other}"와 겹칩니다. ` +
            `${variantsPath}를 고치세요`
        );
      }
    }
    seenBrandWords.set(norm, label);

    const pattern = brandWordPattern(word);
    // 낱말 첫머리에서 시작하지만 표에 붙여 적은 자리가 띄어져 있어 안 걸리는
    // 이름을 찾는다("choicel"로 적으면 "CHOICE L 소면"이 빠진다).
    const spacedAnywhere = new RegExp(
      `(?<![\\p{L}\\p{N}])${[...norm].join("[^\\p{L}\\p{N}]*")}` +
        (/\p{Script=Latin}$/u.test(norm) ? "(?!\\p{Script=Latin})" : ""),
      "iu"
    );
    let branded = 0;
    const midword = [];
    const spaced = [];
    dataset.forEachFoodNameMatch([norm], (i) => {
      const name = dataset.foodNameAt(i).normalize("NFC");
      if (name.search(pattern) >= 0) branded++;
      else if (spacedAnywhere.test(name)) spaced.push(name);
      else if (!KNOWN_MIDWORD_NAMES.has(name)) midword.push(name);
    });
    // 매장 이름은 이름이 아니라 제조사 칸에만 있을 때가 있다("배스킨라빈스").
    dataset.forEachFoodByMaker(
      (makerNorm) => makerNorm.startsWith(norm),
      () => branded++
    );
    const typedOnly = TYPED_ONLY_BRAND_WORDS.includes(word);
    if (typedOnly && branded > 0) {
      problems.push(
        `TYPED_ONLY_BRAND_WORDS의 "${word}"로 적힌 상품이 데이터에 있습니다. ` +
          `${variantsPath}에서 그 말을 빼세요`
      );
    }
    if (branded === 0 && !typedOnly) {
      problems.push(
        `${label}의 "${word}"로 적힌 상품이 데이터에 없습니다. 쓰이지 않는 ` +
          `표기입니다. ${variantsPath}를 고치세요`
      );
    }
    if (spaced.length > 0) {
      problems.push(
        `${label}: "${word}"를 띄어 쓴 이름이 걸리지 않습니다("${spaced[0]}" ` +
          `등 ${spaced.length}행). 같은 상표면 표에도 띄어 적고, 다른 상품이면 ` +
          `이 줄을 다시 보세요. ${variantsPath}를 고치세요`
      );
    }
    if (k === 0 && midword.length > 0) {
      problems.push(
        `${label}: 표준 표기 "${word}"가 다른 이름에도 들어 있습니다` +
          `("${midword[0]}" 등 ${midword.length}행). 다른 표기를 첫 말로 ` +
          `두세요. ${variantsPath}를 고치세요`
      );
    }
    // 띄어 쓰거나 붙여 써도, 어느 표기로 쳐도 결과가 같아야 한다.
    for (const query of [word, norm]) {
      if (codesOf(query) !== codesOf(group[0])) {
        problems.push(
          `${label}: "${group[0]}"와 "${query}"의 검색 결과가 다릅니다`
        );
      }
    }
  });
});

// 검색어 앞에 붙여 치는 꾸미는 말(functions/query-variants.js). 떼고 남은 말과 꾸미는
// 말이 다 든 이름을 찾으므로, 데이터에 그런 이름이 없으면 줄이 쓰이지 않는다.
const MODIFIER_SAMPLES = 5;
const spellingWords = [...QUERY_VARIANT_GROUPS, ...BRAND_VARIANT_GROUPS]
  .flat()
  .map(dataset.stripForMatch);
LEADING_MODIFIERS.forEach(({ word, except = [] }, row) => {
  const label = `LEADING_MODIFIERS의 "${word}" 줄`;
  const fix = `${variantsPath}를 고치세요`;
  if (dataset.stripForMatch(word) !== word || word.length < 2) {
    problems.push(
      `${label}: 띄어쓰기·특수문자 없이 두 글자 이상이어야 합니다. ${fix}`
    );
    return;
  }
  // 위에서부터 먼저 맞는 줄을 쓰므로, 첫머리가 겹치면 한쪽이 가려진다.
  for (const { word: other } of LEADING_MODIFIERS.slice(0, row)) {
    if (word.startsWith(other) || other.startsWith(word)) {
      problems.push(`${label}이 "${other}" 줄과 겹칩니다. ${fix}`);
    }
  }
  // 표기 묶음이 이름 속의 꾸미는 말을 바꾸면 그 이름을 놓친다.
  const clash = spellingWords.find((w) => w.includes(word) || word.includes(w));
  if (clash) {
    problems.push(`${label}이 표기 묶음의 "${clash}"와 겹칩니다. ${fix}`);
  }
  for (const rest of except) {
    if (dataset.stripForMatch(rest) !== rest || rest === "") {
      problems.push(
        `${label}: except의 "${rest}"에 띄어쓰기나 특수문자가 있습니다. ${fix}`
      );
    } else if (!normNames.some((name) => name.includes(word + rest))) {
      problems.push(
        `${label}: except의 "${word}${rest}"가 든 이름이 데이터에 없습니다. ${fix}`
      );
    }
  }
  // "환타 제로"처럼 낱말 하나 뒤에 꾸미는 말이 붙은 이름을 뒤집어 쳐 본다.
  const foods = new Set();
  for (let i = 0; i < loaded.rowCount && foods.size < MODIFIER_SAMPLES; i++) {
    if (!normNames[i].endsWith(word)) continue;
    const words = dataset.foodNameAt(i).split(/[^\p{L}\p{N}]+/u).filter(Boolean);
    const food = words.at(-2);
    if (words.at(-1) !== word || !/^\p{Script=Hangul}{2,}$/u.test(food)) continue;
    if (!except.some((rest) => food.startsWith(rest))) foods.add(food);
  }
  if (foods.size === 0) {
    problems.push(`${label}: 이 말로 끝나는 이름이 데이터에 없습니다. ${fix}`);
  }
  for (const food of foods) {
    const found = searchFoodItems(word + food).some((item) => {
      const name = dataset.stripForMatch(nameByCode.get(item.FOOD_CD) ?? "");
      return name.includes(food + word);
    });
    if (!found) {
      problems.push(
        `${label}: "${word}${food}"로 쳐도 "${food} ${word}"가 든 상품이 ` +
          "나오지 않습니다"
      );
    }
  }
});

// 브랜드 표(functions/brand-overrides.js). 줄을 잘못 적어도 오류 없이 브랜드만
// 비거나 엉뚱한 줄이 걸리므로, 표의 모양과 실제 데이터에서의 쓰임을 본다.
const {
  BRAND_KEYWORDS,
  BRAND_OVERRIDES,
  normalizeKey,
  normalizeForMatch,
  exceptHits,
  matchBrandKeyword,
  resolveBrand,
} = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "brand-overrides.js"
));
const brandPath = "functions/brand-overrides.js";
// 같은 상표를 덮어쓰는 줄과 채우는 줄로 따로 적을 수 있다("셀렉스"). 그래서
// 줄은 (덮어쓰는 줄인지, 키워드)로 가린다.
const keywordRowId = (keyword, override) =>
  `${override ? "덮어쓰는" : "채우는"} ${normalizeForMatch(keyword)}`;
// 줄의 범위(scope)에 드는 시험용 식품코드.
const probeCodeOf = (row) =>
  row.scope === "drinks" ? "P109-000000000-0000" : "P101-000000000-0000";
const seenKeywords = new Set();
const brandOfKeyword = new Map();
for (const row of BRAND_KEYWORDS) {
  const label = `BRAND_KEYWORDS의 "${row.keyword}" 줄`;
  const norm = normalizeForMatch(row.keyword);
  // 한 글자 키워드는 다른 이름의 첫머리에 너무 쉽게 걸린다.
  if (typeof row.keyword !== "string" || norm.length < 2) {
    problems.push(
      `${label}: 키워드는 한글·영문·숫자로 두 글자 이상이어야 합니다. ` +
        `${brandPath}를 고치세요`
    );
    continue;
  }
  if (typeof row.brand !== "string" || row.brand.trim() === "") {
    problems.push(`${label}에 브랜드가 없습니다. ${brandPath}를 고치세요`);
  }
  if (row.override !== undefined && row.override !== true) {
    problems.push(
      `${label}: override는 true로 적거나 아예 적지 않습니다. ${brandPath}를 고치세요`
    );
  }
  if (row.where !== undefined && !["leading", "anywhere"].includes(row.where)) {
    problems.push(
      `${label}: where는 "leading"이나 "anywhere"만 됩니다. ${brandPath}를 고치세요`
    );
  }
  // 이름 어디에 있어도 걸리는 줄은 우연한 일치가 많다("여에스더 단백질"의
  // "더단백"). 처음부터 있던 닥터유 줄과, 이름 끝에 붙여 쓰는 득템 줄
  // ("라면득템")만 그렇게 둔다. 줄을 더하려면 걸리는 행을 모두 훑은 뒤에
  // 이 목록을 고친다.
  if (row.where === "anywhere" && !["닥터유", "득템"].includes(row.keyword)) {
    problems.push(
      `${label}: where: "anywhere"는 새 줄에 쓰지 않습니다. 낱말 첫머리에서 ` +
        `찾게 두거나 "leading"을 쓰세요. ${brandPath}를 고치세요`
    );
  }
  if (row.basis !== undefined && row.basis !== "user") {
    problems.push(
      `${label}: basis는 "user"만 됩니다. ${brandPath}를 고치세요`
    );
  }
  if (row.scope !== undefined && row.scope !== "drinks") {
    problems.push(
      `${label}: scope는 "drinks"만 됩니다. ${brandPath}를 고치세요`
    );
  }
  if (
    row.except !== undefined &&
    !(
      Array.isArray(row.except) &&
      row.except.length > 0 &&
      row.except.every(
        (word) => typeof word === "string" && normalizeForMatch(word).length >= 2
      )
    )
  ) {
    problems.push(
      `${label}: except는 두 글자 이상인 말의 목록이어야 합니다. ${brandPath}를 고치세요`
    );
  }
  const rowId = keywordRowId(row.keyword, row.override);
  if (seenKeywords.has(rowId)) {
    problems.push(`${label}이 두 번 적혀 있습니다. ${brandPath}를 고치세요`);
    continue;
  }
  seenKeywords.add(rowId);
  // 덮어쓰는 줄과 채우는 줄로 나눠 적은 상표는 브랜드가 같아야 한다.
  if (brandOfKeyword.has(norm) && brandOfKeyword.get(norm) !== row.brand) {
    problems.push(
      `${label}: 같은 키워드의 다른 줄과 브랜드가 다릅니다` +
        `("${brandOfKeyword.get(norm)}"와 "${row.brand}"). ${brandPath}를 고치세요`
    );
  }
  brandOfKeyword.set(norm, row.brand);
  // 먼저 맞은 줄을 쓴다. 키워드 자체를 이름으로 넣었을 때 다른 줄이 걸리면
  // 이 줄은 그 줄에 가려진 것이다("오뚜기" 아래에 적은 "오뚜기 카레").
  // 덮어쓰는 줄은 채우는 줄보다 먼저 보므로, 범위(scope) 없는 덮어쓰는 줄과
  // 같은 키워드의 채우는 줄도 여기서 잡힌다.
  const hit = matchBrandKeyword(row.keyword, probeCodeOf(row));
  if (
    hit?.keyword !== row.keyword ||
    Boolean(hit?.override) !== Boolean(row.override)
  ) {
    problems.push(
      `${label}은 "${hit?.keyword}" 줄에 가려집니다. 구체적인 상표를 위에, ` +
        `넓은 상표를 아래에 두세요. ${brandPath}를 고치세요`
    );
  }
}
for (const [key, brand] of Object.entries(BRAND_OVERRIDES)) {
  // 제조사 이름에서 공백만 떼고 찾으므로, 공백이 든 키는 영영 쓰이지 않는다.
  if (normalizeKey(key) !== key) {
    problems.push(
      `BRAND_OVERRIDES의 키 "${key}"에 공백이 있어 제조사 이름과 맞지 ` +
        `않습니다. ${brandPath}를 고치세요`
    );
  }
  if (typeof brand !== "string" || brand.trim() === "") {
    problems.push(
      `BRAND_OVERRIDES의 "${key}" 줄에 브랜드가 없습니다. ${brandPath}를 고치세요`
    );
  }
}
// 실제 데이터에서 줄마다 몇 행의 브랜드를 정하는지, 그 브랜드 이름의 근거가
// 되는 행이 있는지 센다.
const keywordDecided = new Map();
const keywordEvidence = new Set();
const brandKeyOf = new Map(
  BRAND_KEYWORDS.map((row) => [row.keyword, normalizeKey(row.brand)])
);
// except에 적은 말마다, 그 말 때문에 그 줄이 걸리지 않은 행 수. 실제 맞춤
// 함수로 센다(낱말 첫머리, 줄의 범위).
const exceptUsed = new Map();
const makerKeys = new Set();
let processedRows = 0;
let blankProcessedRows = 0;
for (let i = 0; i < loaded.rowCount; i++) {
  const row = dataset.foodAt(i);
  const maker = String(row.MAKER_NM ?? "").trim();
  const makerKey = normalizeKey(maker);
  if (makerKey) makerKeys.add(makerKey);
  const resolved = resolveBrand({
    foodName: row.FOOD_NM_KR,
    makerNm: maker,
    foodCode: row.FOOD_CD,
  });
  if (resolved.keyword) {
    const rowId = keywordRowId(
      resolved.keyword,
      resolved.source === "override-keyword"
    );
    keywordDecided.set(rowId, (keywordDecided.get(rowId) ?? 0) + 1);
  }
  // 근거: 그 키워드가 걸리는 상품 가운데 제조사 칸에 그 브랜드 이름이 든 행.
  // 덮어쓰는 줄과 채우는 줄로 나눠 적은 상표는 근거를 같이 쓴다.
  const hit = makerKey
    ? matchBrandKeyword(row.FOOD_NM_KR, row.FOOD_CD, maker)
    : null;
  if (hit && makerKey.includes(brandKeyOf.get(hit.keyword))) {
    keywordEvidence.add(hit.keyword);
  }
  for (const blocked of exceptHits(row.FOOD_NM_KR, row.FOOD_CD, maker)) {
    const id = `${blocked.keyword}\u0000${blocked.word}`;
    exceptUsed.set(id, (exceptUsed.get(id) ?? 0) + 1);
  }
  if (String(row.FOOD_CD ?? "").startsWith("P")) {
    processedRows++;
    if (!resolved.brand) blankProcessedRows++;
  }
}
for (const row of BRAND_KEYWORDS) {
  // 데이터를 새로 받아 상품이 빠졌거나, 앞 줄에 가려졌거나, 제조사 칸에서
  // 이미 브랜드가 나와 채울 행이 없는 줄이다.
  for (const word of Array.isArray(row.except) ? row.except : []) {
    if (!exceptUsed.has(`${row.keyword}\u0000${word}`)) {
      problems.push(
        `BRAND_KEYWORDS의 "${row.keyword}" 줄: except의 "${word}"가 빼는 ` +
          `행이 데이터에 없습니다(줄의 범위 안에서 본다). 쓰이지 않는 말입니다. ` +
          `${brandPath}를 고치세요`
      );
    }
  }
  if (!keywordDecided.has(keywordRowId(row.keyword, row.override))) {
    problems.push(
      `BRAND_KEYWORDS의 ${row.override ? "덮어쓰는" : "채우는"} "${row.keyword}" 줄로 브랜드가 정해지는 행이 ` +
        `데이터에 없습니다. 쓰이지 않는 줄입니다. ${brandPath}를 고치세요`
    );
    continue;
  }
  // 브랜드는 데이터 안의 근거로만 정한다. 그 상표의 상품 어디에도 제조사로
  // 적혀 있지 않은 이름이면 오타이거나("해태제과 식품"), 기억으로 적었거나,
  // 다른 회사 이름을 잘못 붙인 것이다.
  // 사용자가 확인한 줄(basis: "user")은 데이터 근거를 요구하지 않는다.
  if (row.basis !== "user" && !keywordEvidence.has(row.keyword)) {
    problems.push(
      `BRAND_KEYWORDS의 "${row.keyword}" 줄: 이 상표가 걸리는 상품 가운데 ` +
        `브랜드 이름("${row.brand}")이 제조사 칸에 든 행이 없습니다. 제조사 ` +
        `칸에 적힌 이름으로 적으세요. ${brandPath}를 고치세요`
    );
  }
}
const makerKeyList = [...makerKeys];
for (const [key, brand] of Object.entries(BRAND_OVERRIDES)) {
  if (!makerKeys.has(key)) {
    problems.push(
      `BRAND_OVERRIDES의 "${key}" 줄과 같은 제조사 이름이 데이터에 없습니다. ` +
        `${brandPath}를 고치세요`
    );
  }
  // 보여 줄 이름도 데이터의 제조사 칸에 있는 이름이어야 한다.
  if (typeof brand !== "string" || brand.trim() === "") continue;
  const brandKey = normalizeKey(brand);
  if (!makerKeyList.some((maker) => maker.includes(brandKey))) {
    problems.push(
      `BRAND_OVERRIDES의 "${key}" 줄에 적은 브랜드 이름("${brand}")이 ` +
        `데이터의 어떤 제조사 이름에도 들어 있지 않습니다. 제조사 칸에 적힌 ` +
        `이름으로 적으세요. ` +
        `${brandPath}를 고치세요`
    );
  }
}

if (problems.length > 0) {
  for (const p of problems) console.error(`✖ ${p}`);
  process.exit(1);
}
console.log(
  `✔ 식품 데이터 ${loaded.rowCount.toLocaleString()}건 (생성 ${loaded.generatedAt ?? "알 수 없음"})`
);
// 브랜드 표를 고친 효과를 전후로 견줄 수 있게 남긴다.
console.log(
  `✔ 브랜드 표: 키워드 ${BRAND_KEYWORDS.length}줄, 제조사 예외 ` +
    `${Object.keys(BRAND_OVERRIDES).length}줄. 브랜드가 비는 가공식품 ` +
    `${blankProcessedRows.toLocaleString()}건 ` +
    `(${((blankProcessedRows / processedRows) * 100).toFixed(2)}%)`
);
console.log(
  `✔ 음식 단위: mL로 적힌 음식 ${(gramFoodRows + mlFoodRows).toLocaleString()}건 가운데 ` +
    `g으로 보이는 것 ${gramFoodRows.toLocaleString()}건, mL 그대로 ${mlFoodRows.toLocaleString()}건`
);
console.log(
  `✔ 원본의 틀린 영양값: ${sourceFixRows.size}건 고침, ` +
    `${Object.keys(SOURCE_FIXES).length - sourceFixRows.size}건 뺌`
);
console.log(
  `✔ 대용량 봉지의 1회분: ${[...packServingRows]
    .map(([{ label }, count]) => `${label} ${count}건`)
    .join(", ")}`
);
console.log(
  `✔ 분류를 떼거나 뒤로 옮긴 매장 메뉴: ${renamedMenus.toLocaleString()}건, ` +
    `분류가 앞에 남은 매장 메뉴: ${prefixedMenus.toLocaleString()}건`
);
