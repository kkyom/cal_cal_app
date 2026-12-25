/**
 * 덜어 먹는 대용량 봉지의 1회분.
 *
 * 앱은 식품중량(Z10500)을 상품 1개로 읽는다. 낱개 포장에는 맞지만, 800g짜리
 * 냉동 닭가슴살은 검색 결과에서 바로 추가하면 한 봉지(840kcal)가 기록된다.
 * 여기 적은 상품은 봉지 무게 대신 1회분 무게를 보내, 앱이 "1회분(100g)"으로
 * 보여 준다. 앱 업데이트 없이 반영된다.
 *
 * 상품은 식품코드가 아니라 아래 조건으로 찾는다. 새 맛이 나와도 같은 기준으로
 * 보이게 하려는 것이다. 적은 조건을 모두 만족해야 하고, 이름과 제조사는
 * 띄어쓰기를 지우고 본다.
 *
 * label: check.js가 찍는 이름.
 * maker: 제조사 칸에 들어 있어야 하는 말.
 * code: 식품코드가 맞아야 하는 모양. 식품 종류를 좁힐 때 쓴다.
 * name: 상품 이름이 맞아야 하는 모양.
 * except: 이 가운데 하나라도 이름에 맞으면 뺀다.
 * minPackGrams: 봉지가 이 무게 이상일 때만 바꾼다. 한 번에 다 먹는 작은 포장은
 *   한 봉지가 1개인 것이 맞다.
 * grams: 1회분 무게(g). 포장 성분표의 기준량이나 식약처 1회 섭취참고량으로 정한다.
 * unit: 세는 말. 앱이 "1회분(100g)"처럼 숫자 뒤에 붙인다. "개"로 적으면 한 조각이
 *   100g인 것처럼 읽힌다.
 *
 * 줄마다 걸리는 행이 있는지, except의 말마다 빼는 행이 있는지는
 * tool/food_dataset/check.js가 본다. 줄을 더하거나 데이터를 새로 받으면 걸리는
 * 상품을 모두 훑어 다른 상품이 섞이지 않는지 직접 본다.
 */
const PACK_SERVINGS = [
  // 350g~1kg 봉지. 포장 성분표가 100g 기준이고 닭 제품은 1회 섭취참고량도 100g이다.
  // 큐브허브훈제정육만 참고량이 30g인데, 같은 시리즈라 100g으로 맞췄다
  // (2026-12-25 사용자 결정). 이름만으로는 다른 회사 상품이 섞인다
  // ("한입쏙츄러스" 1kg).
  {
    label: "하림 한입쏙",
    maker: "하림",
    name: /한입쏙/,
    minPackGrams: 300,
    grams: 100,
    unit: "회분",
  },
  // 닭가슴살 살코기와 스테이크(2026-12-25 사용자 결정). 낱개로 파는 닭가슴살은
  // 한 팩이 100g인 것이 가장 많아(300g 미만 1,608행 가운데 1,276행) 대용량도 100g으로 맞췄다.
  // 식육 가공품(P117)만 본다. 도시락, 볶음밥, 샐러드는 다른 종류이고 대개 한 팩이 한
  // 끼다. 소시지(P117-2)와 튀김은 개수로 세어 먹고 하나의 무게가 제각각이라 뺀다.
  {
    label: "닭가슴살 살코기와 스테이크",
    code: /^P117-(?!2)/,
    name: /닭가슴살|닭안심|치킨가슴살|치킨브레스트/,
    except: [
      /햄/,
      // 튀김, 전, 완자. "가아라게"는 데이터의 오타다.
      /너겟/,
      /까스/,
      /가라아게/,
      /가아라게/,
      /탕수육/,
      /꿔바로우/,
      /유린기/,
      /순살치킨/,
      /팝콘/,
      /미니팝/,
      /완자/,
      /두부전/,
      /동그랑땡/,
      /함박/,
      /계란옷/,
      // 볼과 바. "닭가슴살 볼케이노", "닭가슴살 바질", "닭가슴살 바비큐"는 살코기다.
      /치킨볼/,
      /닭가슴살볼(?!케이노)/,
      /닭가슴살바(?!질|비큐|베큐)/,
      // 요리와 국물. 닭갈비는 아래 줄에서 찾는다. "닭갈비맛"은 살코기의 맛이다.
      /닭갈비(?!맛)/,
      /닭발/,
      /꼬치/,
      /국물/,
      /삼계탕/,
      /곰탕/,
    ],
    minPackGrams: 300,
    grams: 100,
    unit: "회분",
  },
  // 닭갈비(2026-12-26 사용자 결정). 1회 섭취참고량이 적힌 상품은 거의 모두 100g이고,
  // 300g 미만 129행 가운데 84행이 한 팩 100g이다. 소시지(P117-2)는 닭갈비맛 소시지라
  // 뺀다. 떡볶이와 다 조리해 파는 350g짜리는 한 끼 요리라 포장 무게 그대로 둔다.
  // "닭갈비(떡볶이용)"는 닭갈비다.
  {
    label: "닭갈비",
    code: /^P117-(?!2)/,
    name: /닭불?갈비/,
    except: [/떡볶이(?!용)/, /완조리/],
    minPackGrams: 300,
    grams: 100,
    unit: "회분",
  },
];

const withoutSpaces = (value) => String(value ?? "").replace(/\s+/g, "");

/** "800.000g" → 800. g으로 적힌 무게가 아니면 null. */
function gramsOf(value) {
  const match = /^([\d.]+)g$/i.exec(withoutSpaces(value));
  return match ? Number(match[1]) : null;
}

/** except를 뺀 나머지 조건에 맞는지. check.js가 except의 말을 점검할 때도 쓴다. */
function matchesPackServing(row, item) {
  const packGrams = gramsOf(item?.Z10500);
  return (
    packGrams !== null &&
    packGrams >= row.minPackGrams &&
    (row.maker === undefined || withoutSpaces(item.MAKER_NM).includes(row.maker)) &&
    (row.code === undefined || row.code.test(String(item.FOOD_CD ?? ""))) &&
    row.name.test(withoutSpaces(item.FOOD_NM_KR))
  );
}

/** 상품 이름에 맞는 except의 말들. */
function exceptionsOf(row, item) {
  const name = withoutSpaces(item?.FOOD_NM_KR);
  return (row.except ?? []).filter((pattern) => pattern.test(name));
}

/** 이 상품에 맞는 PACK_SERVINGS 줄. 없으면 null. */
function packServingOf(item) {
  return (
    PACK_SERVINGS.find(
      (row) => matchesPackServing(row, item) && exceptionsOf(row, item).length === 0
    ) ?? null
  );
}

/**
 * 대용량 봉지의 식품중량을 1회분 무게로 바꾼다. 같은 식품 합치기는 Z10500을
 * 비교하므로, 합친 뒤의 결과에만 적용한다.
 *
 * 원래 봉지 무게는 PACK_WEIGHT로 따로 보낸다. 앱 상세 화면이 "한 봉지 800g"
 * 버튼으로 보여 준다. 이 칸을 모르는 예전 앱은 무시한다.
 */
function withPackServing(item) {
  const serving = packServingOf(item);
  if (serving === null) return item;
  return {
    ...item,
    Z10500: `${serving.grams}g`,
    UNIT_NAME: serving.unit,
    PACK_WEIGHT: `${gramsOf(item.Z10500)}g`,
  };
}

module.exports = {
  PACK_SERVINGS,
  exceptionsOf,
  matchesPackServing,
  packServingOf,
  withPackServing,
};
