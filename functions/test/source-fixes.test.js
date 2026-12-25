const test = require("node:test");
const assert = require("node:assert/strict");

const {
  SOURCE_FIXES,
  isSourceFixApplied,
  sourceFixOf,
  withSourceFix,
} = require("../../tool/food_dataset/source_fixes.js");

const truffle = {
  FOOD_CD: "P117-501050100-2908",
  FOOD_NM_KR: "동물복지 IFF 큐브닭가슴살 트러플맛",
  Z10500: "500.000g",
  AMT_NUM1: "22.00",
  AMT_NUM3: "4.20",
  AMT_NUM4: "0.26",
  AMT_NUM6: "0.80",
  AMT_NUM8: null,
};

test("봉지 무게로 한 번 더 나눈 영양값을 되돌리고, 무게와 빈 값은 그대로 둔다", () => {
  assert.deepEqual(withSourceFix(truffle, sourceFixOf(truffle)), {
    ...truffle,
    AMT_NUM1: "110.00",
    AMT_NUM3: "21.00",
    AMT_NUM4: "1.30",
    AMT_NUM6: "4.00",
  });
});

test("원본의 값이나 이름이 달라지면 고치지 않는다", () => {
  assert.equal(sourceFixOf({ ...truffle, AMT_NUM1: "110.000" }), "stale");
  assert.equal(sourceFixOf({ ...truffle, AMT_NUM3: "21.00" }), "stale");
  assert.equal(sourceFixOf({ ...truffle, FOOD_NM_KR: "다른 상품" }), "stale");
});

test("이미 고친 행은 또 곱하지 않는다", () => {
  const fixed = withSourceFix(truffle, sourceFixOf(truffle));
  assert.equal(sourceFixOf(fixed), "stale");
});

test("데이터 파일에 고친 값이 들어갔는지, 뺄 상품이 빠졌는지 본다", () => {
  const fix = SOURCE_FIXES[truffle.FOOD_CD];
  assert.equal(isSourceFixApplied(withSourceFix(truffle, fix), fix), true);
  assert.equal(isSourceFixApplied(truffle, fix), false);
  assert.equal(isSourceFixApplied(undefined, fix), false);
  const excluded = SOURCE_FIXES["P117-501050100-4160"];
  assert.equal(isSourceFixApplied(undefined, excluded), true);
  assert.equal(isSourceFixApplied({}, excluded), false);
});

test("표에 없는 상품은 건드리지 않는다", () => {
  assert.equal(sourceFixOf({ ...truffle, FOOD_CD: "P117-501050100-2907" }), null);
  assert.equal(sourceFixOf(undefined), null);
});

test("줄마다 곱하거나 빼거나 하나만 한다", () => {
  for (const [code, { name, wrong, times, exclude }] of Object.entries(SOURCE_FIXES)) {
    assert.ok(name, code);
    assert.equal(wrong.length, 4, code);
    assert.notEqual(times > 1, exclude === true, code);
  }
});
