const { describe, it } = require("node:test");
const assert = require("node:assert/strict");

const { countStoresByMenu, orderStoreMenus } = require("../store-menu-order");

const BURGER = "D213-091000000";
const COFFEE = "D220-748000000";
const LATTE = "D220-723000000";
const CAKE = "D202-086000000";
const CHICKEN = "D212-549000000";
const SAUCE = "D218-705000000";

let nextCode = 0;
/** 매장 메뉴 한 행. 번호를 안 주면 만든 순서대로 붙는다. */
function menu(store, kind, name, { code, carbs = "10.0" } = {}) {
  nextCode += 1;
  return {
    MAKER_NM: store,
    FOOD_CD: `${kind}-${code ?? String(nextCode).padStart(4, "0")}`,
    FOOD_NM_KR: name,
    AMT_NUM4: "5.0",
    AMT_NUM6: carbs,
  };
}

/** store의 메뉴를 보여 줄 순서의 이름들. */
function namesInOrder(store, rows, storeNames = [store]) {
  const ordered = orderStoreMenus(
    rows.filter((row) => row.MAKER_NM === store),
    { storeNames, storeCounts: countStoresByMenu(rows) }
  );
  return ordered.map((row) => row.FOOD_NM_KR);
}

describe("매장 메뉴 순서(orderStoreMenus)", () => {
  it("여러 매장에서 파는 메뉴가 먼저다", () => {
    const rows = [
      menu("가", COFFEE, "꿀커피"),
      menu("가", COFFEE, "카페모카"),
      menu("나", COFFEE, "카페모카"),
    ];
    assert.deepEqual(namesInOrder("가", rows), ["카페모카", "꿀커피"]);
  });

  it("파생 메뉴가 많은 메뉴가 먼저다", () => {
    const rows = [
      menu("가", BURGER, "치즈버거"),
      menu("나", BURGER, "치즈버거"),
      menu("가", BURGER, "와퍼주니어"),
      menu("가", BURGER, "불고기와퍼"),
      menu("가", BURGER, "와퍼"),
    ];
    assert.equal(namesInOrder("가", rows)[0], "와퍼");
  });

  it("크기와 온도만 다른 메뉴는 하나만 앞에 두고, 빠지는 행은 없다", () => {
    const rows = [
      menu("가", COFFEE, "아메리카노 아이스(ICED)"),
      menu("가", COFFEE, "아메리카노 핫(HOT)"),
      menu("가", COFFEE, "콜드브루커피 아이스(ICED)"),
    ];
    const names = namesInOrder("가", rows);
    assert.equal(names.length, 3);
    assert.equal(names[2], "아메리카노 핫(HOT)");
  });

  it("종류를 가짓수의 비율대로 섞고, 커피와 라떼는 한 종류로 본다", () => {
    const rows = [
      menu("가", CAKE, "당근케이크"),
      menu("가", CAKE, "생크림케이크"),
      menu("가", COFFEE, "카페모카"),
      menu("가", COFFEE, "아메리카노"),
      menu("가", LATTE, "고구마라떼"),
      menu("가", LATTE, "카페라떼"),
    ];
    const isCake = namesInOrder("가", rows).map((name) => name.endsWith("케이크"));
    assert.deepEqual(isCake, [false, false, true, false, false, true]);
  });

  it("한 메뉴로 묶인 행의 이름이 달라도 행의 순서와 상관없이 점수가 같다", () => {
    const rows = [
      menu("가", CAKE, "케이크_뉴욕치즈 케이크 케이크"),
      menu("가", CAKE, "케이크_뉴욕치즈 케이크"),
      menu("나", CAKE, "케이크_뉴욕치즈 케이크"),
      menu("가", CAKE, "케이크_당근 케이크"),
    ];
    for (const input of [rows, [...rows].reverse()]) {
      assert.match(namesInOrder("가", input)[0], /뉴욕치즈/);
    }
  });

  it("소스는 맨 뒤다", () => {
    const rows = [
      menu("가", SAUCE, "칠리"),
      menu("가", BURGER, "아주긴이름의버거"),
      menu("가", BURGER, "불고기버거"),
    ];
    assert.equal(namesInOrder("가", rows)[2], "칠리");
  });

  it("이름이 매장 이름으로 끝나는 메뉴가 먼저다", () => {
    const rows = [
      menu("메가MGC커피", COFFEE, "카페모카"),
      menu("나", COFFEE, "카페모카"),
      menu("메가MGC커피", COFFEE, "할메가커피"),
    ];
    assert.deepEqual(namesInOrder("메가MGC커피", rows, ["메가커피", "메가mgc커피"]), [
      "할메가커피",
      "카페모카",
    ]);
  });

  it("점수가 같으면 공식 표를 보고 넣은 메뉴가 표의 순서대로 먼저다", () => {
    const rows = [
      menu("가", CHICKEN, "텐더"),
      menu("가", CHICKEN, "핫윙", { code: "X005" }),
      menu("가", CHICKEN, "오리지널치킨", { code: "X001" }),
    ];
    assert.deepEqual(namesInOrder("가", rows), ["오리지널치킨", "핫윙", "텐더"]);
  });

  it("같은 메뉴가 두 번 있으면 탄수화물이 있는 행을 앞에 둔다", () => {
    const rows = [
      menu("가", BURGER, "불고기버거 (R)", { carbs: "" }),
      menu("가", BURGER, "불고기버거 (L)"),
    ];
    assert.deepEqual(namesInOrder("가", rows), ["불고기버거 (L)", "불고기버거 (R)"]);
  });
});
