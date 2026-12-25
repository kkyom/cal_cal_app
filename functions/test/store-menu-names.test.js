const assert = require("node:assert/strict");
const { test } = require("node:test");

const {
  matchNameOf,
  withChartValues,
  withStoreMenuName,
} = require("../store-menu-names");

// 영양정보표를 받지 않은 매장의 메뉴.
const menu = (fields) => ({
  FOOD_CD: "D202-091000000-9999",
  FOOD_NM_KR: "버거_데리 버거",
  MAKER_NM: "버거집",
  AMT_NUM1: "261.000",
  ...fields,
});
const shownName = (name) =>
  withStoreMenuName(menu({ FOOD_NM_KR: name })).FOOD_NM_KR;

test("버거 메뉴는 앞의 분류를 떼고 다른 값은 그대로 둔다", () => {
  const item = menu();
  assert.deepEqual(withStoreMenuName(item), {
    ...item,
    FOOD_NM_KR: "데리 버거",
  });
  assert.equal(item.FOOD_NM_KR, "버거_데리 버거");
});

test("떼어도 무엇인지 아는 이름은 메뉴 이름만 보인다", () => {
  for (const [name, expected] of [
    ["버거_햄버거", "햄버거"],
    ["햄버거_와퍼", "와퍼"],
    ["버거_갓양념징거", "갓양념징거"],
    ["버거_케이준비프 스낵랩", "케이준비프 스낵랩"],
    ["버거_스위트 핫도그", "스위트 핫도그"],
  ]) {
    assert.equal(shownName(name), expected);
  }
});

test("메뉴 이름에 분류의 말이 있으면 어느 분류든 뗀다", () => {
  for (const [name, expected] of [
    ["피자_불고기 피자 (L)", "불고기 피자 (L)"],
    ["커피_커피 스타벅스 더블 샷", "커피 스타벅스 더블 샷"],
    ["비스킷/쿠키/크래커_약과 쿠키", "약과 쿠키"],
    ["크로켓(고로케)_감자고로케", "감자고로케"],
    ["김치 볶음밥_치즈오븐김치볶음밥", "치즈오븐김치볶음밥"],
    ["낙지전골_간편조리세트_낙곱새", "간편조리세트_낙곱새"],
    ["기타음료_라임 모히또", "라임 모히또"],
  ]) {
    assert.equal(shownName(name), expected);
  }
});

test("분류의 말이 없어도 무엇인지 아는 이름은 뗀다", () => {
  for (const [name, expected] of [
    ["스프_단호박 크림 수프", "단호박 크림 수프"],
    ["커피_카페모카 핫(HOT)", "카페모카 핫(HOT)"],
    ["크림빵_티라미수 크림 데니쉬", "티라미수 크림 데니쉬"],
  ]) {
    assert.equal(shownName(name), expected);
  }
});

test("무엇인지 모르는 이름은 분류를 크기와 온도 표기 앞에 붙인다", () => {
  for (const [name, expected] of [
    ["아이스크림_월넛", "월넛 아이스크림"],
    ["피자_야채(R)", "야채 피자(R)"],
    ["커피_헤이즐넛 핫(HOT) (Tall)", "헤이즐넛 커피 핫(HOT) (Tall)"],
    ["닭튀김_간편조리세트_콤보", "간편조리세트_콤보 치킨"],
  ]) {
    assert.equal(shownName(name), expected);
  }
});

test("다른 낱말이나 크기 표기에 우연히 든 말은 도움말로 보지 않는다", () => {
  for (const [name, expected] of [
    ["치즈빵_트리플치즈캐슈넛", "트리플치즈캐슈넛 빵"],
    ["커피_싱글오리진 디카페인", "싱글오리진 디카페인 커피"],
    ["기타차_레몬민트 아이스(ICED) (더벤티)", "레몬민트 차 아이스(ICED) (더벤티)"],
  ]) {
    assert.equal(shownName(name), expected);
  }
});

test("떼면 버거인지 알 수 없는 이름은 뒤에 버거를 붙인다", () => {
  assert.equal(shownName("햄버거_치즈"), "치즈 버거");
  assert.equal(shownName("햄버거_한우불고기"), "한우불고기 버거");
});

test("영양정보표에 있는 메뉴는 표의 이름으로 보인다", () => {
  for (const [code, name, expected] of [
    ["D202-083000000-0019", "또띠아_트위스터", "트위스터"],
    ["D202-091000000-0284", "버거_징거타워버거", "징거타워"],
    ["D202-091000000-0056", "버거_빅맥 버거", "빅맥"],
  ]) {
    const item = menu({ FOOD_CD: code, FOOD_NM_KR: name });
    assert.equal(withStoreMenuName(item).FOOD_NM_KR, expected);
  }
});

test("직접 넣은 메뉴는 어느 분류든 떼고 표의 이름만 보인다", () => {
  for (const [code, name, expected] of [
    ["D202-091000000-X006", "버거_켄터키마요", "켄터키마요"],
    ["D218-705000000-X009", "소스/드레싱_디핑 소스 케이준", "디핑 소스 케이준"],
    ["D202-096000000-X011", "써브웨이_참치 샌드위치", "참치 샌드위치"],
    ["D212-549000000-X001", "오리지널치킨", "오리지널치킨"],
  ]) {
    const item = menu({ FOOD_CD: code, FOOD_NM_KR: name });
    assert.equal(withStoreMenuName(item).FOOD_NM_KR, expected);
  }
});

test("영양정보표와 값이 다른 메뉴는 무게, 열량, 단백질만 표의 값으로 바꾼다", () => {
  const item = menu({
    FOOD_CD: "D202-091000000-0287",
    FOOD_NM_KR: "버거_치즈징거통다리",
    Z10500: "270.000g",
    AMT_NUM1: "274.000",
    AMT_NUM3: "11.110",
    AMT_NUM4: "13.000",
  });
  const fixed = withChartValues(item);
  assert.deepEqual(fixed, { ...item, AMT_NUM1: "259.26", AMT_NUM3: "9.63" });
  assert.deepEqual(withChartValues(fixed), fixed);
});

test("표의 값을 적지 않은 메뉴는 값을 바꾸지 않는다", () => {
  for (const code of ["D202-091000000-0056", "D202-091000000-9999"]) {
    const item = menu({ FOOD_CD: code });
    assert.equal(withChartValues(item), item);
  }
});

test("비교용 이름에는 데이터의 이름에 없는 표의 이름만 덧붙인다", () => {
  assert.equal(
    matchNameOf("D202-091000000-0170", "버거_디럭스불고기 버거"),
    "버거디럭스불고기버거|버거더블불고기버거"
  );
  assert.equal(matchNameOf("D202-091000000-0056", "버거_빅맥 버거"), "버거빅맥버거");
  assert.equal(matchNameOf("D202-091000000-9999", "버거_데리 버거"), "버거데리버거");
});

test("붙일 말을 정하지 않은 분류, 제조사 없는 음식, 포장 상품, 분류가 없는 이름은 바꾸지 않는다", () => {
  for (const fields of [
    { FOOD_NM_KR: "과일_하루 한 컵 RED" },
    { FOOD_NM_KR: "베이글_카야 크림치즈" },
    { FOOD_NM_KR: "햄버거_치즈", MAKER_NM: undefined },
    { FOOD_NM_KR: "버거_소스", FOOD_CD: "P113-206020400-0001" },
    { FOOD_NM_KR: "버거" },
    { FOOD_NM_KR: "버거_" },
    { FOOD_NM_KR: undefined },
  ]) {
    const item = menu(fields);
    assert.equal(withStoreMenuName(item), item);
  }
});
