/**
 * 음식(식품코드 D) 행의 용량 단위.
 *
 * 식약처 DB의 음식 행 가운데 5,783개는 기준량과 식품중량이 mL로 적혀 있다.
 * 음료만이 아니라 밥, 구이, 나물까지 mL라서 계란빵이 "150mL"로 보였다.
 * 같은 DB의 다른 묶음은 같은 음식을 g으로 적는다(된장찌개는 D106이 g, D606이
 * mL). 고체 음식과 국, 찌개, 죽은 g으로 보여 준다. 숫자는 그대로 두고 단위만
 * 바꾼다(1mL를 1g으로 본다). 밀도 값이 데이터에 없어 환산할 수 없다.
 *
 * 가르는 기준은 식품코드 3~4번째 자리(음식 종류)다. "D402-…"의 "02"가 빵이다.
 * 두 번째 자리(묶음)는 보지 않는다. 카페 음료 묶음(D2)에도 케이크가 mL로 적힌
 * 행이 있다.
 *
 * 종류를 적는 법: mL로 적힌 행이 있는 종류는 아래 두 표 중 하나에 적는다. 어느
 * 표에도 없는 종류는 데이터에 적힌 단위 그대로 보이고, check.js가 배포 전에
 * 알려 준다. 데이터를 새로 받아 종류가 생기면 그 종류의 행을 훑고 정한다.
 */

/** g으로 보여 줄 종류. */
const GRAM_FOOD_KINDS = {
  "01": "밥",
  "02": "빵, 햄버거, 피자",
  "03": "면, 만두",
  "04": "죽, 스프",
  "05": "국, 탕",
  "06": "찌개, 전골",
  "07": "찜",
  "08": "구이",
  "09": "전, 부침",
  "10": "볶음",
  "11": "조림",
  "12": "튀김",
  "13": "나물",
  "14": "무침, 샐러드",
  "15": "김치",
  "16": "젓갈",
  "17": "장아찌",
  "18": "소스, 양념장",
  "24": "감자범벅",
  "26": "파강회",
  "27": "회",
};

/** 데이터에 mL로 적혀 있으면 mL 그대로 둘 종류. */
const ML_FOOD_KINDS = {
  "19": "빙수, 아이스크림, 액상 요구르트",
  "20": "음료(수박화채, 아포가토 포함)",
};

// 앱이 용량을 읽는 필드(FoodItem.fromApiRow). 하나라도 mL로 남으면 앱이 mL로
// 보여 주므로 모두 바꾼다.
const AMOUNT_FIELDS = ["SERVING_SIZE", "Z10500", "NUTRI_AMOUNT_SERVING"];
const ML_AMOUNT = /^(\s*[\d.,]+\s*)(?:ml|㎖)\s*$/i;

/** 음식 종류(식품코드 3~4번째 자리). 음식(D)이 아니면 null. */
function foodKindOf(code) {
  return /^D\d(\d\d)/.exec(String(code ?? ""))?.[1] ?? null;
}

/**
 * g으로 보여 줄 종류의 행이면 mL로 적힌 용량의 단위를 g으로 바꾼다.
 * 같은 식품 합치기는 용량을 글자 그대로 비교하므로, 합친 뒤의 결과에만
 * 적용한다. 합치기 전에 바꾸면 묶음이 달라진다.
 */
function withGramUnit(item) {
  if (!Object.hasOwn(GRAM_FOOD_KINDS, foodKindOf(item?.FOOD_CD) ?? "")) {
    return item;
  }
  const converted = { ...item };
  for (const field of AMOUNT_FIELDS) {
    if (typeof converted[field] === "string") {
      converted[field] = converted[field].replace(ML_AMOUNT, "$1g");
    }
  }
  return converted;
}

module.exports = {
  GRAM_FOOD_KINDS,
  ML_FOOD_KINDS,
  AMOUNT_FIELDS,
  foodKindOf,
  withGramUnit,
};
