/**
 * 식약처 원본의 틀린 영양값을 바로잡는 표. dump.js가 데이터 파일을 만들 때 쓴다.
 * 줄을 더하거나 고치면 `node tool/food_dataset/dump.js --build-only`로 데이터
 * 파일을 다시 만든다. 안 만들면 check.js가 잡는다.
 *
 * 원본에는 100g당 값을 봉지 무게로 한 번 더 나눠 적은 상품이 있다. 1kg 봉지면 170kcal가
 * 17kcal로 적힌다. 나눈 만큼 곱하면 포장의 값이 된다. 반대로 한 봉지의 값을 100g당 값으로
 * 적은 상품은 나눈다. 봉지 무게만큼 어긋난 상품은 pack_weight_fixes.js에 한 줄씩 적고, 이
 * 파일에는 근거를 따로 적을 상품과 뺄 상품을 둔다.
 *
 * 적는 법
 * - 키는 식품코드다. name에는 원본의 이름을, wrong에는 원본의 틀린 값을 [열량, 단백질,
 *   지방, 탄수화물] 순서로 글자 그대로 적는다. 하나라도 원본과 달라지면 고치지 않고
 *   dump.js가 알려 준다. 식약처가 값을 바로잡은 뒤에 또 곱하는 일을 막는다. 값이
 *   바로잡혔으면 줄을 지우고, 이름만 바뀌었으면 name을 고친다.
 * - times: 곱할 수. 봉지 무게(g)를 100으로 나눈 값이다. 곱한 열량이 탄수화물, 단백질,
 *   지방으로 셈한 열량과 맞고, 같은 회사의 비슷한 상품과도 어울리는지 본 뒤에 적는다.
 * - exclude: 데이터에서 뺀다. 되살릴 수 없는 상품은 빼지 않고 두기로 했으므로(2026-12-26
 *   사용자 결정) 사용자가 빼기로 정한 상품에만 쓴다. 비슷한 상품의 값으로 채우지 않는다.
 */
const {
  DIVIDED_BY_PACK,
  DIVIDED_BY_PACK_ALONE,
  WHOLE_PACK,
} = require("./pack_weight_fixes.js");

const WRONG_FIELDS = ["AMT_NUM1", "AMT_NUM3", "AMT_NUM4", "AMT_NUM6"];
const FIBER_FIELD = "AMT_NUM8";

const HAND_FIXES = {
  // 500g 봉지. 같은 상품의 본사 행(P117-501050100-2907)이 110kcal, 탄 4, 단 21, 지 1.3으로
  // 나트륨까지 정확히 다섯 배다.
  "P117-501050100-2908": {
    name: "동물복지 IFF 큐브닭가슴살 트러플맛",
    wrong: ["22.00", "4.20", "0.26", "0.80"],
    times: 5,
  },
  // 1kg 봉지. 170kcal(탄단지로 셈하면 170). 같은 회사의 "육식토끼 닭가슴살 큐브"가
  // 177~191kcal다.
  "P117-700050200-0057": {
    name: "오리지널 큐브 닭가슴살",
    wrong: ["17.00", "1.61", "0.63", "1.23"],
    times: 10,
  },
  // 1kg 봉지. 200kcal(탄단지로 셈하면 199). 다른 회사가 만든 같은 이름의 100g 상품은
  // 182kcal다.
  "P117-700050200-0051": {
    name: "씨랩 깻잎야채맛 닭가슴살 스테이크",
    wrong: ["20.00", "1.20", "0.70", "2.20"],
    times: 10,
  },
  // 2kg 봉지. 140kcal(탄단지로 셈하면 151). 원본이 두 자리로 반올림돼 다른 줄보다 덜
  // 맞는다. 같은 회사의 통 닭가슴살이 125~135kcal다.
  "P117-100010100-2078": {
    name: "올썸푸드 닭가슴살 슈레드",
    wrong: ["7.00", "1.00", "0.35", "0.10"],
    times: 20,
  },
  // 1kg 봉지. 원본의 영양값이 모두 0이다. 2026-12-26에 포장의 성분표를 찾지 못했다.
  "P117-501050100-4160": {
    name: "레몬파인닭가슴살",
    wrong: ["0.00", "0.00", "0.00", "0.00"],
    exclude: true,
  },
};

/** pack_weight_fixes.js의 줄을 위의 표와 같은 모양으로 바꾼다. */
const packFixes = (rows, timesOf) =>
  rows.map(([code, name, pack, wrong]) => [code, { name, wrong, pack, times: timesOf(pack) }]);

const SOURCE_FIX_ENTRIES = [
  ...Object.entries(HAND_FIXES),
  ...packFixes([...DIVIDED_BY_PACK, ...DIVIDED_BY_PACK_ALONE], (pack) => pack / 100),
  ...packFixes(WHOLE_PACK, (pack) => 100 / pack),
];
const SOURCE_FIXES = Object.fromEntries(SOURCE_FIX_ENTRIES);
const FIXES_BY_NAME = Map.groupBy(SOURCE_FIX_ENTRIES, ([, { name }]) => name);

/** 원본에 적힌 봉지 무게. "1,000.000g"처럼 천 단위 쉼표가 있다. */
const packWeightOf = (row) => Number.parseFloat(String(row.Z10500 ?? "").replaceAll(",", ""));

/** 원본 행에 맞는 줄. 없으면 null, 원본의 이름, 무게, 값이 달라졌으면 "stale". */
function sourceFixOf(row) {
  const code = String(row?.FOOD_CD ?? "").trim();
  if (!Object.hasOwn(SOURCE_FIXES, code)) return null;
  const fix = SOURCE_FIXES[code];
  const isSame =
    row.FOOD_NM_KR === fix.name &&
    // 배수가 봉지 무게에서 나온 줄은 무게도 그대로여야 한다.
    (fix.pack === undefined || packWeightOf(row) === fix.pack) &&
    WRONG_FIELDS.every((field, i) => row[field] === fix.wrong[i]);
  return isSame ? fix : "stale";
}

/**
 * 표에는 없는 코드인데 이름, 무게, 틀린 값이 표의 줄과 모두 같으면 그 줄의 식품코드.
 * 아니면 null. 식약처가 상품의 식품코드를 바꾸면 틀린 값이 새 코드로 다시 들어온다.
 */
function recodedFixOf(row) {
  if (sourceFixOf(row) !== null) return null;
  const same = (FIXES_BY_NAME.get(row?.FOOD_NM_KR) ?? []).find(
    ([code]) => sourceFixOf({ ...row, FOOD_CD: code }) !== "stale"
  );
  return same ? same[0] : null;
}

/** 영양값에 times를 곱한 행. 빈 값은 그대로 둔다. */
function withSourceFix(row, { times }) {
  const fixed = { ...row };
  for (const field of [...WRONG_FIELDS, FIBER_FIELD]) {
    const value = String(row[field] ?? "").trim();
    if (value !== "") fixed[field] = (Number(value) * times).toFixed(2);
  }
  return fixed;
}

/** 데이터 파일의 행(없으면 undefined)이 이 줄대로인지. check.js가 쓴다. */
function isSourceFixApplied(row, fix) {
  if (fix.exclude) return row === undefined;
  return (
    row?.FOOD_NM_KR === fix.name &&
    WRONG_FIELDS.every(
      (field, i) => row[field] === (Number(fix.wrong[i]) * fix.times).toFixed(2)
    )
  );
}

module.exports = {
  SOURCE_FIXES,
  SOURCE_FIX_ENTRIES,
  isSourceFixApplied,
  recodedFixOf,
  sourceFixOf,
  withSourceFix,
};
