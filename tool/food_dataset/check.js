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

if (problems.length > 0) {
  for (const p of problems) console.error(`✖ ${p}`);
  process.exit(1);
}
console.log(
  `✔ 식품 데이터 ${loaded.rowCount.toLocaleString()}건 (생성 ${loaded.generatedAt ?? "알 수 없음"})`
);
