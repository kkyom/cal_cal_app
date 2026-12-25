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
    { MAKER_NM: undefined, FOOD_NM_KR: "한입쏙 큐브허브훈제정육" },
    { FOOD_NM_KR: "하림 치킨너겟" },
  ]) {
    const item = pack(fields);
    assert.equal(withPackServing(item), item);
  }
});

test("닭가슴살 살코기와 스테이크 대용량을 바꾼다", () => {
  for (const [FOOD_NM_KR, FOOD_CD] of [
    ["수지스 닭가슴살 통살", "P117-100010100-0001"],
    ["한입 닭안심 블랙페퍼", "P117-501050100-0001"],
    ["하얀속살치킨브레스트", "P117-100010100-0002"],
    ["The더건강한 닭가슴살 스테이크", "P117-501050200-0001"],
    // except의 말과 앞부분이 겹치는 살코기
    ["사조안심 닭가슴살 바질", "P117-100010100-0003"],
    ["동물복지 IFF 큐브닭가슴살 바비큐", "P117-501050100-0002"],
    ["한입닭가슴살 볼케이노", "P117-100010100-0004"],
    ["렌지쿡 닭가슴살 닭갈비맛", "P117-501050100-0003"],
  ]) {
    const item = pack({ FOOD_NM_KR, FOOD_CD, MAKER_NM: "(주)아무회사" });
    assert.equal(withPackServing(item).UNIT_NAME, "회분", FOOD_NM_KR);
  }
});

test("닭가슴살이라도 한 팩짜리, 소시지, 햄, 튀김, 요리, 도시락은 바꾸지 않는다", () => {
  for (const [FOOD_NM_KR, FOOD_CD, Z10500 = "1000.000g"] of [
    ["수지스 닭가슴살 통살", "P117-100010100-0001", "100.000g"],
    ["닭가슴살 동글비엔나", "P117-201020100-0001"],
    ["델리 치킨 브레스트", "P117-201020100-0002"],
    ["닭가슴살 슬라이스햄", "P117-100010300-0001"],
    ["닭가슴살알파벳너겟", "P117-501050200-0001"],
    ["뉴골든닭가슴살가아라게", "P117-501050200-0002"],
    ["미소 일주일 닭가슴살바 매콤청양", "P117-501050200-0003"],
    ["미소 일주일 닭가슴살볼 치즈불닭", "P117-501050200-0004"],
    ["닭가슴살 닭갈비(매운맛)", "P117-501050100-0001"],
    ["닭가슴살 삼계곰탕", "P117-800060000-0001"],
    ["닭가슴살 볶음밥", "P123-201020300-0001"],
    ["닭고기 가슴살", "R109-008000401-0000"],
  ]) {
    const item = pack({ FOOD_NM_KR, FOOD_CD, Z10500, MAKER_NM: "(주)아무회사" });
    assert.equal(withPackServing(item), item, FOOD_NM_KR);
  }
});
