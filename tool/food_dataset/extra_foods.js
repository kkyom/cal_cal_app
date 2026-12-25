/**
 * 식약처 DB에 없어서 직접 넣는 상품. dump.js가 데이터 파일을 만들 때 덧붙인다.
 * 줄을 더하거나 고치면 `node tool/food_dataset/dump.js --build-only`로 데이터
 * 파일을 다시 만든다. 안 만들면 check.js가 잡는다.
 *
 * 적는 법
 * - 포장의 영양성분표나 매장이 공개한 공식 영양정보표를 직접 본 것만 넣는다. 다른
 *   앱이나 블로그의 값은 넣지 않는다.
 * - 값은 식약처 DB와 같은 모양의 문자열로 적는다. 영양값은 100g(100mL)당이다.
 * - FOOD_CD는 같은 종류 상품의 앞자리에 X와 세 자리 번호를 붙인다. 식약처 코드는
 *   끝이 숫자 네 자리라 겹치지 않는다. 마이 식단의 별이 이 코드로 같은 음식을
 *   알아보므로, 한번 배포한 코드는 바꾸거나 다시 쓰지 않는다.
 * - reportNo는 포장의 품목보고번호다. 식약처 DB에 같은 번호가 등록되면 dump.js가
 *   알려 준다. 그때 이 줄을 지울지 정한다.
 * - 매장 메뉴는 extra_store_menus.js에 매장별로 적는다. 품목보고번호가 없어서, 같은
 *   매장의 같은 메뉴 이름이 등록되면 dump.js가 알려 준다.
 */
const { EXTRA_STORE_MENUS } = require("./extra_store_menus.js");

const EXTRA_FOODS = [
  {
    // 포장 성분표(총 내용량 800g, 100g당 105kcal). 2026-12-25 사용자 확인.
    reportNo: "199804760021596",
    row: {
      FOOD_CD: "P117-501050100-X001",
      FOOD_NM_KR: "한입쏙 닭안심 블랙페퍼",
      MAKER_NM: "(주)하림",
      SERVING_SIZE: "100g",
      Z10500: "800.000g",
      NUTRI_AMOUNT_SERVING: "100g",
      AMT_NUM1: "105.000",
      AMT_NUM3: "19.00",
      AMT_NUM4: "2.60",
      AMT_NUM6: "1.00",
    },
  },
  ...EXTRA_STORE_MENUS.map((row) => ({ row })),
];

/** 포장 상품(P)과 매장 메뉴(D). */
const EXTRA_CODE_PATTERN = /^[PD]\d{3}-\d{9}-X\d{3}$/;

module.exports = { EXTRA_FOODS, EXTRA_CODE_PATTERN };
