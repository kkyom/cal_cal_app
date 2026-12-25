// 음식(D)의 용량 단위(food-units.js). 실제 데이터 파일의 음식 행을 모두 훑는다.
const { describe, it, before } = require("node:test");
const assert = require("node:assert/strict");

const dataset = require("../food-dataset");
const {
  GRAM_FOOD_KINDS,
  ML_FOOD_KINDS,
  AMOUNT_FIELDS,
  foodKindOf,
  withGramUnit,
} = require("../food-units");

const isMl = (value) => /ml|㎖/i.test(String(value ?? ""));

describe("음식의 용량 단위: 한 행", () => {
  const row = (code, amounts = {}) => ({
    FOOD_CD: code,
    FOOD_NM_KR: "이름",
    SERVING_SIZE: "100mL",
    Z10500: "150.000mL",
    AMT_NUM1: "158.000",
    ...amounts,
  });

  it("고체, 국, 소스는 기준량과 식품중량이 모두 g이 되고 숫자는 그대로다", () => {
    for (const code of [
      "D402-077000000-0001", // 계란빵
      "D606-275000000-0001", // 된장찌개
      "D418-707000000-0001", // 카레소스
      "D202-110000000-0556", // 카페의 케이크
    ]) {
      assert.deepEqual(
        withGramUnit(row(code)),
        row(code, { SERVING_SIZE: "100g", Z10500: "150.000g" })
      );
    }
  });

  it("음료, 빙수, 원재료, 가공식품은 그대로다", () => {
    for (const code of [
      "D220-748080000-0001", // 커피
      "D420-758000000-0001", // 수박화채
      "D419-716000000-0001", // 팥빙수
      "R110-003000001-0000",
      "P102-301030000-0650",
      "P109-201020000-0215",
    ]) {
      assert.deepEqual(withGramUnit(row(code)), row(code));
    }
  });

  it("표에 없는 종류와 식품코드가 없는 행은 그대로다", () => {
    assert.deepEqual(withGramUnit(row("D299-000000000-0001")), row("D299-000000000-0001"));
    assert.deepEqual(withGramUnit({ Z10500: "10mL" }), { Z10500: "10mL" });
  });

  it("㎖와 띄어 쓴 단위도 바꾸고, 없던 필드를 만들지 않는다", () => {
    const converted = withGramUnit({
      FOOD_CD: "D402-077000000-0001",
      SERVING_SIZE: "100㎖",
      Z10500: "1,056 ml",
    });
    assert.deepEqual(converted, {
      FOOD_CD: "D402-077000000-0001",
      SERVING_SIZE: "100g",
      Z10500: "1,056 g",
    });
  });
});

// 아래 전체 행 검사는 표를 기준으로 본다. 종류를 다른 표로 잘못 옮기면 그
// 검사로는 잡히지 않으므로, 정한 목록을 여기 따로 적어 둔다.
describe("음식의 용량 단위: 정한 종류", () => {
  it("음료와 빙수류만 mL이고 나머지는 g이다", () => {
    assert.deepEqual(Object.keys(ML_FOOD_KINDS).sort(), ["19", "20"]);
    assert.deepEqual(Object.keys(GRAM_FOOD_KINDS).sort(), [
      "01", "02", "03", "04", "05", "06", "07", "08", "09",
      "10", "11", "12", "13", "14", "15", "16", "17", "18",
      "24", "26", "27",
    ]);
  });
});

describe("음식의 용량 단위: 데이터의 음식 행 전체", () => {
  const foods = [];
  before(() => {
    const log = console.log;
    console.log = () => {};
    try {
      const { rowCount } = dataset.loadDataset();
      for (let i = 0; i < rowCount; i++) {
        if (foodKindOf(dataset.foodCodeAt(i)) !== null) foods.push(dataset.foodAt(i));
      }
    } finally {
      console.log = log;
    }
  });

  it("g으로 보일 종류에는 mL가 남지 않고, 다른 값은 바뀌지 않는다", () => {
    let changed = 0;
    for (const food of foods) {
      const shown = withGramUnit(food);
      if (Object.hasOwn(GRAM_FOOD_KINDS, foodKindOf(food.FOOD_CD))) {
        assert.ok(!AMOUNT_FIELDS.some((f) => isMl(shown[f])), food.FOOD_CD);
      }
      if (AMOUNT_FIELDS.some((f) => shown[f] !== food[f])) changed++;
      for (const field of AMOUNT_FIELDS) {
        if (shown[field] === food[field]) continue;
        assert.equal(shown[field], food[field].replace("mL", "g"), food.FOOD_CD);
      }
      assert.deepEqual({ ...shown, SERVING_SIZE: 0, Z10500: 0 }, { ...food, SERVING_SIZE: 0, Z10500: 0 });
    }
    // 한 행도 걸리지 않는데 통과하는 일을 막는다.
    assert.ok(changed > 0);
  });

  it("mL로 적힌 행의 종류는 두 표 중 하나에만 있다", () => {
    const kinds = new Set(
      foods
        .filter((food) => AMOUNT_FIELDS.some((f) => isMl(food[f])))
        .map((food) => foodKindOf(food.FOOD_CD))
    );
    for (const kind of kinds) {
      const tables = [GRAM_FOOD_KINDS, ML_FOOD_KINDS].filter((t) => Object.hasOwn(t, kind));
      assert.equal(tables.length, 1, `종류 ${kind}`);
    }
  });
});
