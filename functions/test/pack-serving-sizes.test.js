const assert = require("node:assert/strict");
const { test } = require("node:test");

const { withPackServing } = require("../pack-serving-sizes");

const pack = (fields) => ({
  FOOD_CD: "P117-501050100-2304",
  FOOD_NM_KR: "한입쏙 닭가슴살 스파이시",
  MAKER_NM: "(주)하림",
  SERVING_SIZE: "100g",
  Z10500: "800.000g",
  AMT_NUM1: "105.000",
  ...fields,
});

test("대용량 봉지는 1회분으로 바꾸고 다른 값은 그대로 둔다", () => {
  const item = pack();
  assert.deepEqual(withPackServing(item), {
    ...item,
    Z10500: "100g",
    UNIT_NAME: "회분",
  });
  assert.equal(item.Z10500, "800.000g");
});

test("이름의 띄어쓰기와 공장 이름이 달라도 바꾼다", () => {
  for (const fields of [
    { FOOD_NM_KR: "IFF한입 쏙 닭안심 불고기" },
    { MAKER_NM: "(주)하림 정읍공장" },
    { Z10500: "300g" },
  ]) {
    assert.equal(withPackServing(pack(fields)).Z10500, "100g");
  }
});

test("작은 포장, 다른 회사, 다른 상품, 무게를 모르는 행은 바꾸지 않는다", () => {
  for (const fields of [
    { Z10500: "130.000g" },
    { Z10500: "" },
    { Z10500: undefined },
    { Z10500: "800mL" },
    { MAKER_NM: "주식회사에이앤인니푸드", FOOD_NM_KR: "한입쏙츄러스" },
    { MAKER_NM: undefined },
    { FOOD_NM_KR: "하림 치킨너겟" },
  ]) {
    const item = pack(fields);
    assert.equal(withPackServing(item), item);
  }
});
