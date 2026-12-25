const test = require("node:test");
const assert = require("node:assert/strict");

const {
  SOURCE_FIXES,
  SOURCE_FIX_ENTRIES,
  isSourceFixApplied,
  recodedFixOf,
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

test("한 봉지의 값을 100g당 값으로 적은 상품은 봉지 무게로 나눈다", () => {
  const galbitang = {
    FOOD_CD: "P117-700060000-0080",
    FOOD_NM_KR: "오프라이스 삼원가든 진한갈비탕",
    Z10500: "800.000g",
    AMT_NUM1: "610.000",
    AMT_NUM3: "31.00",
    AMT_NUM4: "46.00",
    AMT_NUM6: "17.00",
    AMT_NUM8: null,
  };
  assert.deepEqual(withSourceFix(galbitang, sourceFixOf(galbitang)), {
    ...galbitang,
    AMT_NUM1: "76.25",
    AMT_NUM3: "3.88",
    AMT_NUM4: "5.75",
    AMT_NUM6: "2.13",
  });
  // 배수가 봉지 무게에서 나오므로 무게가 달라져도 고치지 않는다.
  assert.equal(sourceFixOf({ ...galbitang, Z10500: "100.000g" }), "stale");
});

test("천 단위 쉼표가 있는 봉지 무게도 읽는다", () => {
  const hamburg = {
    FOOD_CD: "P117-800050200-0959",
    FOOD_NM_KR: "맛있닭 닭가슴살 미니함박 대파맛",
    Z10500: "1,000.000g",
    AMT_NUM1: "16.00",
    AMT_NUM3: "2.07",
    AMT_NUM4: "0.59",
    AMT_NUM6: "0.66",
  };
  assert.equal(withSourceFix(hamburg, sourceFixOf(hamburg)).AMT_NUM1, "160.00");
});

test("식품코드만 바뀌어 다시 들어온 틀린 값을 찾는다", () => {
  const recoded = { ...truffle, FOOD_CD: "P117-501050100-X999" };
  assert.equal(recodedFixOf(recoded), truffle.FOOD_CD);
  assert.equal(recodedFixOf(truffle), null);
  assert.equal(recodedFixOf({ ...recoded, AMT_NUM1: "110.000" }), null);
  assert.equal(recodedFixOf({ ...recoded, FOOD_NM_KR: "다른 상품" }), null);
});

test("식품코드를 두 번 적지 않는다", () => {
  assert.equal(SOURCE_FIX_ENTRIES.length, Object.keys(SOURCE_FIXES).length);
});

test("고친 값이 음식의 100g당 값일 수 있다", () => {
  for (const [code, { wrong, times, exclude }] of SOURCE_FIX_ENTRIES) {
    if (exclude) continue;
    const [kcal, protein, fat, carbs] = wrong.map((value) => Number(value) * times);
    // 원본의 열량은 정수로 반올림돼 있어, 곱한 만큼 오차가 커진다.
    const rounding = 0.5 * times;
    const fromMacros = 4 * protein + 9 * fat + 4 * carbs;
    assert.ok(protein + fat + carbs <= 100, code);
    assert.ok(kcal >= 15 && kcal <= 500, `${code} ${kcal}kcal`);
    assert.ok(
      Math.abs(kcal - fromMacros) <= rounding + 0.2 * fromMacros,
      `${code} ${kcal}kcal, 탄단지로 셈하면 ${fromMacros}kcal`
    );
  }
});

test("줄마다 곱하거나 나누거나 빼거나 하나만 한다", () => {
  for (const [code, { name, wrong, times, exclude }] of SOURCE_FIX_ENTRIES) {
    assert.ok(name, code);
    assert.equal(wrong.length, 4, code);
    assert.notEqual(times > 0 && times !== 1, exclude === true, code);
  }
});
