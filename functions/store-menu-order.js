/**
 * 매장 이름만 쳤을 때("이디야") 그 매장의 메뉴를 보여 줄 순서. 대표 메뉴를 앞에 둔다.
 *
 * 판매량 자료가 없어 메뉴 데이터로 짐작한다(2026-12-26 사용자 결정).
 *   1. 매장의 주력 종류를 많이 보여 준다. 메뉴 가짓수의 비율대로 종류를 섞는다. 이름이
 *      짧은 순서로 두면 "이디야"의 첫 화면에 커피가 없고 치즈번과 꿀호떡이 온다.
 *   2. 종류 안에서는 점수(menuScore)가 높은 메뉴가 먼저다. 여러 매장에서 파는 메뉴
 *      ("카페라떼")와 그 매장에 파생 메뉴가 많은 메뉴("와퍼" → "와퍼주니어",
 *      "치즈와퍼")의 점수가 높다. 앞의 것만 보면 버거킹에서 와퍼보다 치즈버거가 먼저다.
 *      이름이 매장 이름으로 끝나는 메뉴(메가커피의 "할메가커피")는 그보다 먼저다.
 *      점수가 같으면 공식 영양정보표를 보고 넣은 메뉴가 표의 순서대로 먼저고, 그다음은
 *      이름이 짧은 순서다. DB에는 지금 팔지 않는 메뉴도 있고, 표는 대체로 간판 메뉴부터
 *      적는다(KFC "오리지널치킨").
 *   3. 크기와 온도만 다른 메뉴는 하나만 앞에 두고 나머지는 모두 뒤로 보낸다.
 *
 * 기록이 많은 메뉴를 위로 올리는 일은 사용자가 늘면 한다. 그때 menuScore에 더한다.
 * 규칙과 이유는 docs/food-search-rules.md 4절에 있다.
 */
const { stripForMatch } = require("./food-dataset");
const {
  STORE_MENU_CATEGORIES,
  splitMenuOption,
  splitStoreMenuName,
  withStoreMenuName,
} = require("./store-menu-names");

// 식품코드의 분류 번호("D220-748000000-0563"의 748 = 커피). 영양정보표로 넣은 메뉴에는
// 이름에 분류가 없는 것이 있어, 이름이 아니라 번호로 종류를 가린다.
const menuKindOf = (code) => code.slice(5, 8);
// 한 종류로 묶어 섞을 번호. DB는 "커피"와 "라떼", "버거"와 "햄버거"를 나눠 적는다.
const SAME_KINDS = { 723: "748", 123: "091" };
// 곁들이는 메뉴의 식품코드(소스와 조미료, 치즈). 다른 메뉴 뒤로 보낸다.
const SIDE_MENU_CODE = /^D\d(?:18-|19-715)/;

/**
 * 메뉴를 견줄 때 쓰는 이름. 크기와 온도, 띄어쓰기는 가리지 않는다.
 *   core  분류를 정리한 이름("와퍼버거")
 *   base  끝의 종류 말까지 뗀 이름("와퍼")
 */
function menuNamesOf(item) {
  const [head] = splitMenuOption(withStoreMenuName(item).FOOD_NM_KR);
  // "카페 아메리카노"와 "아메리카노"는 같은 메뉴다.
  const core = stripForMatch(head).replace(/^카페(?=아메리카노)/, "");
  const category = splitStoreMenuName(item)?.[0] ?? "";
  const suffix = STORE_MENU_CATEGORIES[category]?.suffix ?? "";
  const base =
    suffix !== "" && core.endsWith(suffix) ? core.slice(0, -suffix.length) : core;
  return { core, base };
}

/** 메뉴 이름(core)마다 파는 매장의 수. */
function countStoresByMenu(items) {
  const stores = new Map();
  for (const item of items) {
    const { core } = menuNamesOf(item);
    if (!stores.has(core)) stores.set(core, new Set());
    stores.get(core).add(item.MAKER_NM);
  }
  return new Map([...stores].map(([core, makers]) => [core, makers.size]));
}

/**
 * 대표 메뉴다운 정도. 파는 다른 매장의 수 + 이름을 이어받은 이 매장의 메뉴 수.
 * 매장 이름을 내건 메뉴는 어느 점수보다 높게 둔다.
 */
function menuScore({ otherStores, derivedMenus, hasStoreName }) {
  return otherStores + derivedMenus + (hasStoreName ? 1000 : 0);
}

/** 탄수화물과 지방이 있는 행을 먼저 보여 준다. */
function hasAllMacros(item) {
  return [item.AMT_NUM4, item.AMT_NUM6].every(
    (value) => String(value ?? "").trim() !== ""
  );
}

/** 공식 영양정보표를 보고 넣은 메뉴의 표 순서("D212-549000000-X001"은 1). 아니면 맨 뒤. */
function chartOrderOf(item) {
  const order = /-X(\d+)$/.exec(item.FOOD_CD)?.[1];
  return order === undefined ? Number.MAX_SAFE_INTEGER : Number(order);
}

function compareRows(a, b) {
  return (
    Number(hasAllMacros(b)) - Number(hasAllMacros(a)) ||
    (a.FOOD_CD < b.FOOD_CD ? -1 : 1)
  );
}

/**
 * 한 매장의 메뉴(items)를 보여 줄 순서로 돌려준다. 빠지는 행은 없다.
 * storeNames는 stripForMatch를 거친 매장 이름들, storeCounts는 모든 매장의 메뉴로 만든
 * countStoresByMenu의 결과다.
 */
function orderStoreMenus(items, { storeNames, storeCounts }) {
  const sides = [];
  const menus = new Map();
  for (const item of items) {
    if (SIDE_MENU_CODE.test(item.FOOD_CD)) {
      sides.push(item);
      continue;
    }
    const { core, base } = menuNamesOf(item);
    const otherStores = (storeCounts.get(core) ?? 1) - 1;
    // 이 매장에만 있는 이름이면 종류 말을 떼고 본다. "와퍼"와 "와퍼 버거"가 한 메뉴가
    // 되고, "불싸이버거"는 "싸이버거"의 파생 메뉴로 센다. 여러 매장에 있는 "치즈버거"는
    // 떼지 않는다. "치즈"가 든 메뉴를 모두 파생 메뉴로 세게 된다.
    const name = otherStores === 0 && base.length >= 2 ? base : core;
    const kindNumber = menuKindOf(item.FOOD_CD);
    const kind = SAME_KINDS[kindNumber] ?? kindNumber;
    const key = `${kind}|${name}`;
    if (!menus.has(key)) {
      menus.set(key, { name, kind, otherStores: 0, hasStoreName: false, rows: [] });
    }
    // 이름이 조금 다른 행이 한 메뉴로 묶이기도 한다("뉴욕치즈 케이크 케이크"와 "뉴욕치즈
    // 케이크"). 어느 행이 먼저 오든 같은 점수가 되게 큰 쪽을 쓴다.
    const menu = menus.get(key);
    menu.otherStores = Math.max(menu.otherStores, otherStores);
    menu.hasStoreName ||= storeNames.some((store) => core.endsWith(store));
    menu.rows.push(item);
  }

  const names = [...new Set([...menus.values()].map((menu) => menu.name))];
  const kinds = new Map();
  for (const menu of menus.values()) {
    menu.rows.sort(compareRows);
    menu.score = menuScore({
      otherStores: menu.otherStores,
      hasStoreName: menu.hasStoreName,
      derivedMenus: names.filter(
        (name) => name !== menu.name && name.includes(menu.name)
      ).length,
    });
    if (!kinds.has(menu.kind)) kinds.set(menu.kind, []);
    kinds.get(menu.kind).push(menu);
  }

  // 종류마다 k번째 메뉴의 차례는 k ÷ 가짓수다. 작은 차례부터 놓으면 앞의 몇 개를 잘라도
  // 종류가 가짓수의 비율대로 섞인다.
  const ordered = [];
  for (const kindMenus of kinds.values()) {
    kindMenus.sort(
      (a, b) =>
        b.score - a.score ||
        chartOrderOf(a.rows[0]) - chartOrderOf(b.rows[0]) ||
        a.name.length - b.name.length ||
        compareRows(a.rows[0], b.rows[0])
    );
    kindMenus.forEach((menu, k) => {
      ordered.push({ menu, turn: (k + 1) / kindMenus.length, size: kindMenus.length });
    });
  }
  ordered.sort(
    (a, b) =>
      a.turn - b.turn ||
      b.size - a.size ||
      compareRows(a.menu.rows[0], b.menu.rows[0])
  );
  sides.sort(
    (a, b) => a.FOOD_NM_KR.length - b.FOOD_NM_KR.length || compareRows(a, b)
  );
  return [
    ...ordered.map(({ menu }) => menu.rows[0]),
    ...ordered.flatMap(({ menu }) => menu.rows.slice(1)),
    ...sides,
  ];
}

module.exports = { countStoresByMenu, orderStoreMenus };
