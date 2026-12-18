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
// 파일에 든 비교용 이름은 만들 때의 stripForMatch 결과다. 그 뒤에 규칙만
// 고치고 파일을 다시 만들지 않으면 검색어와 이름이 서로 다른 규칙으로
// 정규화돼, 오류 없이 검색 결과만 빠진다.
let staleNames = 0;
const normNames = new Array(loaded.rowCount);
for (let i = 0; i < loaded.rowCount; i++) {
  normNames[i] = dataset.normNameAt(i);
  if (dataset.stripForMatch(dataset.foodNameAt(i)) !== normNames[i]) {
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
for (const { food, grams, rows } of RAW_FOOD_UNIT_WEIGHTS) {
  if (!(Number.isFinite(grams) && grams > 0)) {
    problems.push(`1개 무게 표의 "${food}" 무게가 잘못됐습니다: ${grams}`);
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
const { searchFoodItems } = require(path.resolve(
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

// 표기가 다른 말의 묶음(functions/query-variants.js).
const { QUERY_VARIANT_GROUPS } = require(path.resolve(
  __dirname,
  "..",
  "..",
  "functions",
  "query-variants.js"
));
const variantsPath = "functions/query-variants.js";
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
  const codesOf = (query) =>
    searchFoodItems(query)
      .map((item) => item.FOOD_CD)
      .join(" ");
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

if (problems.length > 0) {
  for (const p of problems) console.error(`✖ ${p}`);
  process.exit(1);
}
console.log(
  `✔ 식품 데이터 ${loaded.rowCount.toLocaleString()}건 (생성 ${loaded.generatedAt ?? "알 수 없음"})`
);
