#!/usr/bin/env node
/**
 * 배포 전 점검: functions/data/foods.bin.gz가 있고, 읽히고, 검색이 되는지.
 *
 * 데이터는 첫 검색 때 적재되므로 `require('./index.js')`만으로는 파일이
 * 빠졌거나 깨진 것을 알 수 없다. 그대로 배포되면 모든 검색이 실패한다.
 * CI와 firebase.json의 functions predeploy에서 이 스크립트를 돌린다.
 */
const path = require("path");

const MIN_ROWS = 300000;
const PROBES = ["김밥", "우유", "신라면"];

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
for (let i = 0; i < loaded.rowCount; i++) {
  if (dataset.stripForMatch(dataset.foodNameAt(i)) !== dataset.normNameAt(i)) {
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
if (problems.length > 0) {
  for (const p of problems) console.error(`✖ ${p}`);
  process.exit(1);
}
console.log(
  `✔ 식품 데이터 ${loaded.rowCount.toLocaleString()}건 (생성 ${loaded.generatedAt ?? "알 수 없음"})`
);
