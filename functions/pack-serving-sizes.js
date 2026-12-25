/**
 * 덜어 먹는 대용량 봉지의 1회분.
 *
 * 앱은 식품중량(Z10500)을 상품 1개로 읽는다. 낱개 포장에는 맞지만, 800g짜리
 * 냉동 닭가슴살은 검색 결과에서 바로 추가하면 한 봉지(840kcal)가 기록된다.
 * 여기 적은 상품은 봉지 무게 대신 1회분 무게를 보내, 앱이 "1회분(100g)"으로
 * 보여 준다. 앱 업데이트 없이 반영된다.
 *
 * maker, name: 제조사 칸과 상품 이름에 이 말이 모두 들어 있어야 한다(띄어쓰기는
 *   보지 않는다). 식품코드로 적지 않는 것은 새 맛이 나와도 같은 기준으로 보이게
 *   하려는 것이다. 이름만으로는 다른 회사 상품이 섞인다("한입쏙츄러스" 1kg).
 * minPackGrams: 봉지가 이 무게 이상일 때만 바꾼다. 한 번에 다 먹는 작은 포장은
 *   한 봉지가 1개인 것이 맞다.
 * grams: 1회분 무게(g). 포장 성분표의 기준량이나 식약처 1회 섭취참고량으로 정한다.
 * unit: 세는 말. 앱이 "1회분(100g)"처럼 숫자 뒤에 붙인다. "개"로 적으면 한 조각이
 *   100g인 것처럼 읽힌다.
 *
 * 줄마다 걸리는 행이 있는지는 tool/food_dataset/check.js가 본다. 줄을 더할 때는
 * 걸리는 상품을 모두 훑어 다른 상품이 섞이지 않는지 직접 본다.
 */
const PACK_SERVINGS = [
  // 350g~1kg 봉지. 포장 성분표가 100g 기준이고 닭 제품은 1회 섭취참고량도 100g이다.
  // 큐브허브훈제정육만 참고량이 30g인데, 같은 시리즈라 100g으로 맞췄다
  // (2026-12-25 사용자 결정).
  { maker: "하림", name: "한입쏙", minPackGrams: 300, grams: 100, unit: "회분" },
];

const withoutSpaces = (value) => String(value ?? "").replace(/\s+/g, "");

/** "800.000g" → 800. g으로 적힌 무게가 아니면 null. */
function gramsOf(value) {
  const match = /^([\d.]+)g$/i.exec(withoutSpaces(value));
  return match ? Number(match[1]) : null;
}

/** 이 상품에 맞는 PACK_SERVINGS 줄. 없으면 null. */
function packServingOf(item) {
  const packGrams = gramsOf(item?.Z10500);
  if (packGrams === null) return null;
  const maker = withoutSpaces(item.MAKER_NM);
  const name = withoutSpaces(item.FOOD_NM_KR);
  return (
    PACK_SERVINGS.find(
      (row) =>
        packGrams >= row.minPackGrams &&
        maker.includes(row.maker) &&
        name.includes(row.name)
    ) ?? null
  );
}

/**
 * 대용량 봉지의 식품중량을 1회분 무게로 바꾼다. 같은 식품 합치기는 Z10500을
 * 비교하므로, 합친 뒤의 결과에만 적용한다.
 */
function withPackServing(item) {
  const serving = packServingOf(item);
  if (serving === null) return item;
  return { ...item, Z10500: `${serving.grams}g`, UNIT_NAME: serving.unit };
}

module.exports = {
  PACK_SERVINGS,
  packServingOf,
  withPackServing,
};
