/**
 * 음식 검색 평가 세트의 표. 판정은 food-search-judge.js, 실행은
 * food-search-eval.test.js가 한다(`npm test`). 검색을 고칠 때는 이 표에 줄만
 * 더하거나 status를 바꾼다.
 *
 * 한 줄 = 검색어 하나와 그 결과에 거는 기대.
 *
 *   query   검색어(앱이 보내는 그대로)
 *   title   무엇을 지키는지 한 줄. 테스트 이름이 된다
 *   status  "pass"    가. 지금 통과한다. 깨지면 CI가 실패한다
 *           "fail"    나. 지금 실패한다(아직 못 고친 문제). 실패하는 동안은 CI가
 *                     통과하고, 고쳐져서 기대가 모두 맞으면 CI가 실패하며
 *                     "pass"로 바꾸라고 알려 준다
 *           "pending" 결정 대기. 정답이 정해지지 않아 판정하지 않는다(건너뜀).
 *                     decide에 정할 것을, candidates에 후보 행을 적는다
 *   issue   docs/food-search-known-issues.md의 절 번호나 고친 PR 번호
 *   expect  기대 목록. 모두 맞아야 통과다
 *
 * 기대의 모양(순위는 1부터, 결과는 최대 20개):
 *   { code, name, within }           그 행이 within위 안에 있다
 *   { anyOf: [{ code, name }], within }  그중 하나라도 within위 안에 있다
 *   { codePattern, note, within }    식품코드가 정규식에 맞는 행이 within위 안에 있다
 *   { absent: [{ code, name }] }     그 행들은 결과(20개)에 없다(다른 행에 합쳐졌다)
 *   fields: { 필드: 값 }             code·anyOf·codePattern으로 찾은 행의 응답 필드.
 *                                    값 대신 { notEmpty: true }면 비어 있지 않은지만 본다
 *
 * name은 데이터 파일의 원래 이름(FOOD_NM_KR)이다. 테스트가 식품코드와 이름이
 * 데이터와 맞는지 대조하므로, 오타나 데이터 갱신으로 코드가 바뀐 것을 잡는다.
 * 화면에 보이는 이름은 다를 수 있다(고정 항목은 검색어로 바꿔 보여 준다).
 *
 * 전체 목록 완전 일치로 적지 않는다. 작은 변경에도 모두 깨진다. 결과 전체가
 * 어떻게 달라졌는지는 tool/food_dataset/search_snapshot.js로 본다.
 */

// 여러 줄에서 쓰는 행.
// 쌀밥 행은 셋이다(D301 100g, D501 250mL, D601 450mL). 대표는 100g 기준 행.
const RICE_D301 = { code: "D301-022000000-0001", name: "쌀밥" };

const EGG_RAW = { code: "R110-003000001-0000", name: "달걀, 생것" };
const GIMBAP = { code: "D101-007000000-0001", name: "김밥" };
const SHIN_RAMYUN = { code: "P108-003000400-0970", name: "신라면" };
const SHIN_CUP = { code: "P108-003000400-0975", name: "신라면컵" };
const SHIN_CUP_MERGED = [
  { code: "P108-003000400-0144", name: "신라면컵" },
  { code: "P108-003000400-0864", name: "신라면컵" },
  { code: "P108-003000400-0865", name: "신라면컵" },
  { code: "P108-003000400-0923", name: "신(辛)라면컵" },
];
const SINDANGDONG = {
  code: "P101-106000100-7624",
  name: "辛당동 우리할매떡볶이",
};
const COKE_ZERO = [
  { code: "P109-401040100-0478", name: "코카·콜라 제로" },
  { code: "P109-401040100-0482", name: "코카·콜라 제로" },
  { code: "P109-401040100-2380", name: "코카·콜라 제로" },
];
const PEPSI_ZERO = [
  { code: "P109-401040100-0984", name: "펩시제로슈거" },
  { code: "P109-401040100-0985", name: "펩시제로슈거" },
  { code: "P109-401040100-2186", name: "펩시제로슈거" },
  { code: "P109-401040100-2418", name: "펩시제로슈거" },
];
const HALLABONG = {
  code: "R108-010010001-0000",
  name: "귤, 만감류, 한라봉, 생것",
};
const ONION_RAW = { code: "R106-132000001-0000", name: "양파, 생것" };

const FOOD_SEARCH_CASES = [
  // ───────── 가. 지금 통과하는 것: 이미 고친 동작과 기존 규칙 ─────────

  // 원재료 고정(RAW_VARIETY_ORDER, RAW_VARIANT_SYNONYMS, "{식품}, {상태}")
  {
    query: "감자",
    title: "감자 → 수미 감자가 1위, 이름은 '감자'",
    status: "pass",
    issue: "기존 규칙(RAW_VARIETY_ORDER)",
    expect: [
      {
        code: "R102-001140001-0000",
        name: "감자, 수미, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "감자" },
      },
    ],
  },
  {
    query: "계란",
    title: "계란 → 달걀 생것이 1위, 1개 55g",
    status: "pass",
    issue: "기존 규칙(동의어) · #29",
    expect: [
      {
        ...EGG_RAW,
        within: 1,
        fields: { FOOD_NM_KR: "계란", Z10500: "55g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "달걀",
    title: "달걀 → 달걀 생것이 1위, 1개 55g",
    status: "pass",
    issue: "기존 규칙 · #29",
    expect: [
      {
        ...EGG_RAW,
        within: 1,
        fields: { FOOD_NM_KR: "달걀", Z10500: "55g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "삶은 계란",
    title: "삶은 계란 → 달걀 삶은것이 1위(상태 규칙 + 동의어)",
    status: "pass",
    issue: "기존 규칙(STATE_RULES) · #29",
    expect: [
      {
        code: "R110-003000046-0000",
        name: "달걀, 삶은것",
        within: 1,
        fields: { FOOD_NM_KR: "삶은 계란", Z10500: "55g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "사과",
    title: "사과 → 사과 생것이 1위, 1개 250g",
    status: "pass",
    issue: "기존 규칙 · #29",
    expect: [
      {
        code: "R108-050000001-0000",
        name: "사과, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "사과", Z10500: "250g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "바나나",
    title: "바나나 → 바나나 생것이 1위, 1개 100g",
    status: "pass",
    issue: "기존 규칙 · #29",
    expect: [
      {
        code: "R108-037000001-0000",
        name: "바나나, 생것",
        within: 1,
        fields: { Z10500: "100g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "배",
    title: "배 → 한 글자 검색어도 배 생것이 1위",
    status: "pass",
    issue: "기존 규칙(1글자 식재료)",
    expect: [
      { code: "R108-038000001-0000", name: "배, 생것", within: 1 },
    ],
  },
  {
    query: "양파",
    title: "양파 → 양파 생것이 1위",
    status: "pass",
    issue: "기존 규칙",
    expect: [{ ...ONION_RAW, within: 1 }],
  },
  {
    query: "고구마",
    title: "고구마 → 고구마 생것이 1위",
    status: "pass",
    issue: "기존 규칙",
    expect: [
      { code: "R102-006000001-0000", name: "고구마, 생것", within: 1 },
    ],
  },
  {
    query: "찐고구마",
    title: "찐고구마 → 고구마 찐것이 1위, 1개 150g",
    status: "pass",
    issue: "기존 규칙(STATE_RULES) · #29",
    expect: [
      {
        code: "R102-006000049-0000",
        name: "고구마, 찐것",
        within: 1,
        fields: { Z10500: "150g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "구운 고구마",
    title: "구운 고구마 → 고구마 구운것이 1위",
    status: "pass",
    issue: "기존 규칙(STATE_RULES)",
    expect: [
      { code: "R102-006000050-0000", name: "고구마, 구운것", within: 1 },
    ],
  },
  {
    query: "옥수수",
    title: "옥수수 → 품종 셋(단·메·찰)이 3위 안",
    status: "pass",
    issue: "기존 규칙(품종 후보)",
    expect: [
      { code: "R101-030020001-0000", name: "옥수수, 단옥수수, 생것", within: 3 },
      { code: "R101-030030001-0000", name: "옥수수, 메옥수수, 생것", within: 3 },
      { code: "R101-030070001-0000", name: "옥수수, 찰옥수수, 생것", within: 3 },
    ],
  },

  // 대표 행 고정(#107): 표로 정한 대표(FOOD_OVERRIDES, RAW_VARIETY_ORDER),
  // 동의어, 이름 조각 단위 품종 찾기. 순서는 within을 1, 2, 3으로 적어 지킨다.
  {
    query: "밥",
    title: "밥 → 쌀밥(100g 기준)이 1위",
    status: "pass",
    issue: "#107 (1-2)",
    expect: [{ ...RICE_D301, within: 1, fields: { FOOD_NM_KR: "쌀밥" } }],
  },
  {
    query: "공기밥",
    title: "공기밥 → 쌀밥(100g 기준)이 1위",
    status: "pass",
    issue: "#107 (1-2)",
    expect: [{ ...RICE_D301, within: 1, fields: { FOOD_NM_KR: "쌀밥" } }],
  },
  {
    query: "흰밥",
    title: "흰밥 → 쌀밥(100g 기준)이 1위",
    status: "pass",
    issue: "#107 (1-2)",
    expect: [{ ...RICE_D301, within: 1, fields: { FOOD_NM_KR: "쌀밥" } }],
  },
  {
    query: "돼지고기",
    title: "돼지고기 → 삼겹살·목심·앞다리 생것 순",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      {
        code: "R109-014006601-0000",
        name: "돼지고기, 삼겹살, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "돼지고기 삼겹살" },
      },
      { code: "R109-014008401-0000", name: "돼지고기, 목심, 생것", within: 2 },
      { code: "R109-014008801-0000", name: "돼지고기, 앞다리, 생것", within: 3 },
    ],
  },
  {
    query: "소고기",
    title: "소고기 → 한우 등심·양지·갈비 생것 순",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      {
        code: "R109-027038301-0000",
        name: "소고기, 한우, 등심, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "소고기 한우 등심" },
      },
      { code: "R109-027031801-0000", name: "소고기, 한우, 양지, 생것", within: 2 },
      { code: "R109-027038101-0000", name: "소고기, 한우, 갈비, 생것", within: 3 },
    ],
  },
  {
    query: "쇠고기",
    title: "쇠고기 → 소고기와 같은 대표 행(동의어)",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      { code: "R109-027038301-0000", name: "소고기, 한우, 등심, 생것", within: 1 },
    ],
  },
  {
    query: "닭가슴살",
    title: "닭가슴살 → 닭고기 가슴 생것이 1위, 이름은 '닭가슴살'",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      {
        code: "R109-008000401-0000",
        name: "닭고기, 가슴, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "닭가슴살" },
      },
    ],
  },
  {
    query: "삶은 닭가슴살",
    title: "삶은 닭가슴살 → 닭고기 가슴 삶은것이 1위(동의어 + 상태 규칙)",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      {
        code: "R109-008000446-0000",
        name: "닭고기, 가슴, 삶은것",
        within: 1,
        fields: { FOOD_NM_KR: "삶은 닭가슴살" },
      },
    ],
  },
  {
    query: "닭고기",
    title: "닭고기 → 생 닭고기 부위 행이 1위(표 없이 조각 단위로 찾음)",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      {
        // 가운데 묶음의 끝 두 자리 01 = 생것(예: R109-008000401 가슴, 생것)
        codePattern: "^R109-008\\d{4}01-",
        note: "닭고기, {부위}, 생것",
        within: 1,
      },
    ],
  },
  {
    query: "귤",
    title: "귤 → 온주밀감이 1위, 이름은 '귤', 1개 80g",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R108-010020001-0000",
        name: "귤, 온주밀감, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "귤", Z10500: "80g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "오이",
    title: "오이 → 다다기가 1위, 이름은 '오이', 1개 200g",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R106-148010001-0000",
        name: "오이, 다다기, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "오이", Z10500: "200g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "포도",
    title: "포도 → 거봉·캠벨얼리 순",
    status: "pass",
    issue: "#107 (1-6)",
    expect: [
      {
        code: "R108-098010001-0000",
        name: "포도, 거봉, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "포도 거봉" },
      },
      { code: "R108-098070001-0000", name: "포도, 캠벨얼리, 생것", within: 2 },
    ],
  },
  {
    query: "고추",
    title: "고추 → 풋고추·청양고추·빨간 고추 순, 표에 적은 이름으로 보임",
    status: "pass",
    issue: "#107 (1-6)",
    expect: [
      { code: "R106-018003101-0000", name: "고추, 풋고추, 생것", within: 1 },
      { code: "R106-018080001-0000", name: "고추, 청양고추, 생것", within: 2 },
      {
        code: "R106-018008101-0000",
        name: "고추, 빨간색, 생것",
        within: 3,
        fields: { FOOD_NM_KR: "빨간 고추(홍고추)" },
      },
    ],
  },
  {
    query: "장어",
    title: "장어 → 뱀장어가 1위, 이름은 '뱀장어(민물)'",
    status: "pass",
    issue: "#107 (1-6)",
    expect: [
      {
        code: "R211-217073901-0000",
        name: "장어, 뱀장어, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "뱀장어(민물)" },
      },
    ],
  },
  {
    query: "보리",
    title: "보리 → 쌀보리가 1위, 이름은 '보리'('도정'이 보이지 않음)",
    status: "pass",
    issue: "#107 (1-6)",
    expect: [
      {
        code: "R101-025050101-0000",
        name: "보리, 쌀보리, 도정, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "보리" },
      },
    ],
  },
  {
    // 이름이 식품 이름 그대로인 원재료 행이 품종 행보다 먼저다(main과 같음).
    query: "방어",
    title: "방어 → 이름이 '방어'인 원재료 행이 1위",
    status: "pass",
    issue: "#107 (1-6)",
    expect: [{ code: "R211-127013900-0000", name: "방어", within: 1 }],
  },
  {
    query: "대파",
    title: "대파 → 생 대파가 1위, 이름은 '대파'(품종 이름 검색)",
    status: "pass",
    issue: "#107 (1-5)",
    expect: [
      {
        code: "R106-191040001-0000",
        name: "파, 대파, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "대파" },
      },
    ],
  },
  {
    query: "광어",
    title: "광어 → 넙치(광어) 생것이 1위(DB 이름이 다른 식품)",
    status: "pass",
    issue: "#107 (1-5)",
    expect: [
      {
        code: "R211-043013901-0001",
        name: "넙치(광어), 생것",
        within: 1,
        fields: { FOOD_NM_KR: "광어" },
      },
    ],
  },
  {
    query: "오트밀",
    title: "오트밀 → 원재료 오트밀이 1위",
    status: "pass",
    issue: "#107 (1-5)",
    expect: [
      {
        code: "R101-001000000-0000",
        name: "귀리, 오트밀",
        within: 1,
        fields: { FOOD_NM_KR: "오트밀" },
      },
    ],
  },
  {
    query: "복숭아",
    title: "복숭아 → 백도·황도가 3위 안, 1개 200g",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R108-043020001-0000",
        name: "복숭아, 백도, 생것",
        within: 3,
        fields: { FOOD_NM_KR: "복숭아 백도", Z10500: "200g", UNIT_NAME: "개" },
      },
      { code: "R108-043080001-0000", name: "복숭아, 황도, 생것", within: 3 },
    ],
  },
  {
    query: "방울토마토",
    title: "방울토마토 → 생 방울토마토가 1위, 1개 15g",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R106-186010001-0001",
        name: "토마토, 방울토마토, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "방울토마토", Z10500: "15g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "당근",
    title: "당근 → 당근 뿌리 생것이 1위, 이름은 '당근'",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R106-041007601-0000",
        name: "당근, 뿌리, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "당근" },
      },
    ],
  },
  {
    query: "상추",
    title: "상추 → 품종 이름 없는 잎상추가 1위, 이름은 '상추'",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R106-101173701-0000",
        name: "상추, 잎상추, 적색, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "상추" },
      },
    ],
  },
  {
    query: "삶은 감자",
    title: "삶은 감자 → 수미 감자 삶은것이 1위(대표 품종은 상태가 달라도 같음)",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R102-001140046-0000",
        name: "감자, 수미, 삶은것",
        within: 1,
        fields: { FOOD_NM_KR: "삶은 감자", Z10500: "140g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "삶은 돼지고기",
    title: "삶은 돼지고기 → 삼겹살·목심 삶은것 순, 이름에 상태가 보임",
    status: "pass",
    issue: "#107 (1-1)",
    expect: [
      {
        code: "R109-014006646-0000",
        name: "돼지고기, 삼겹살, 삶은것",
        within: 1,
        fields: { FOOD_NM_KR: "돼지고기 삼겹살 삶은것" },
      },
      { code: "R109-014008446-0000", name: "돼지고기, 목심, 삶은것", within: 2 },
    ],
  },
  {
    query: "삶은 옥수수",
    title: "삶은 옥수수 → 품종 이름에 상태가 보임(생것 행과 구분)",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R101-030020046-0000",
        name: "옥수수, 단옥수수, 삶은것",
        within: 3,
        fields: { FOOD_NM_KR: "단옥수수 삶은것" },
      },
    ],
  },
  {
    // 김은 구운것이 기본 상태다(RAW_DEFAULT_STATE). 생 참김(물김)이 1위면 안 된다.
    // 둘의 순서는 정하지 않았으므로 둘 다 2위 안이면 받는다.
    query: "김",
    title: "김 → 구운 참김·조미김이 2위 안, 이름에 상태가 보임",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      {
        code: "R212-813133950-0000",
        name: "김, 참김, 구운것",
        within: 2,
        fields: { FOOD_NM_KR: "참김 구운것" },
      },
      { code: "R212-813133996-0000", name: "김, 조미김, 구운것", within: 2 },
    ],
  },
  {
    // "호박, 잎, 생것"(부위)이 품종보다 앞 코드라, 부위를 거르지 않으면 1위가 된다.
    // 어느 품종이 1위인지는 정하지 않았으므로 품종 행이면 받는다.
    query: "호박",
    title: "호박 → 애호박·단호박·늙은호박 순",
    status: "pass",
    issue: "#107 (1-6)",
    expect: [
      { code: "R106-198050001-0000", name: "호박, 애호박, 생것", within: 1 },
      { code: "R106-198040001-0000", name: "호박, 단호박, 생것", within: 2 },
      { code: "R106-198030001-0000", name: "호박, 늙은호박, 생것", within: 3 },
    ],
  },
  {
    // iOS는 띄어쓰기를 두 번 치면 "."을 넣는다. 이름에 "."이 남지 않는다.
    query: "감자.",
    title: "감자. → 끝에 문장부호가 붙어도 수미 감자가 1위, 이름은 '감자'",
    status: "pass",
    issue: "#107 (리뷰)",
    expect: [
      {
        code: "R102-001140001-0000",
        name: "감자, 수미, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "감자" },
      },
    ],
  },
  {
    // "맛, 붉은맛(큰죽합), 생것"(조개) 같은 품종 행이 한 글자 검색의 맨 위에
    // 고정되지 않는다. "굴"·"귤"처럼 고정하는 한 글자 식품은 따로 지킨다.
    query: "맛",
    title: "맛 → 한 글자 검색어에 엉뚱한 품종 행이 고정되지 않음(1위는 맛술)",
    status: "pass",
    issue: "#107 (리뷰)",
    expect: [{ code: "R121-033030000-0000", name: "맛술", within: 1 }],
  },
  {
    // "굴, 참굴, 양식, 생것"처럼 조각이 더 많은 행이 품종 자리를 차지하지 않는다.
    query: "굴",
    title: "굴 → 석굴·참굴·토굴이 3위 안(조각이 가장 적은 품종만)",
    status: "pass",
    issue: "#107 (1-3)",
    expect: [
      { code: "R211-473053901-0000", name: "굴, 석굴, 생것", within: 3 },
      { code: "R211-473073901-0000", name: "굴, 참굴, 생것", within: 3 },
      { code: "R211-473093901-0000", name: "굴, 토굴, 생것", within: 3 },
    ],
  },

  // 순위(대표 음식·원재료 가점, 단어 경계)
  {
    query: "김밥",
    title: "김밥 → 대표 음식 김밥이 1위",
    status: "pass",
    issue: "기존 규칙(GENERIC_FOOD_BONUS)",
    expect: [{ ...GIMBAP, within: 1 }],
  },
  {
    query: "밥",
    title: "밥 → 대표 음식 김밥이 5위 안(상품 이름에 밀리지 않음)",
    status: "pass",
    issue: "기존 규칙(GENERIC_FOOD_BONUS)",
    expect: [{ ...GIMBAP, within: 5 }],
  },
  {
    query: "우유",
    title: "우유 → 원재료 우유가 1위",
    status: "pass",
    issue: "기존 규칙(GENERIC_FOOD_BONUS)",
    expect: [{ code: "R113-009000000-0000", name: "우유", within: 1 }],
  },
  {
    query: "소주",
    title: "소주 → 소주가 3위 안('채소 주스' 같은 우연한 일치가 위에 없음)",
    status: "pass",
    issue: "기존 규칙(단어 경계)",
    expect: [
      {
        code: "R121-035060400-0000",
        name: "증류주, 소주, 희석식, 알코올 25%",
        within: 3,
      },
    ],
  },
  {
    query: "코카콜라 제로",
    title: "코카콜라 제로 → 코카·콜라 제로가 3위 안(특수문자 무시)",
    status: "pass",
    issue: "기존 규칙(stripForMatch)",
    expect: [{ anyOf: COKE_ZERO, within: 3 }],
  },
  {
    query: "코카콜라제로",
    title: "코카콜라제로 → 붙여 써도 어순이 같으면 3위 안",
    status: "pass",
    issue: "기존 규칙(stripForMatch)",
    expect: [{ anyOf: COKE_ZERO, within: 3 }],
  },

  // 꾸미는 말을 앞에 붙인 검색어(LEADING_MODIFIERS). DB 이름은 꾸미는 말을 뒤에
  // 적은 것이 많다("코카·콜라 제로").
  {
    query: "제로콜라",
    title: "제로콜라 → 이름 그대로인 상품이 먼저, 코카·콜라 제로가 5위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P109-401040100-1209", name: "제로 콜라", within: 1 },
      { code: "P109-401040100-1122", name: "제로콜라 라임향", within: 2 },
      { anyOf: COKE_ZERO, within: 5 },
    ],
  },
  {
    query: "제로 콜라",
    title: "제로 콜라 → 띄어 써도 코카·콜라 제로가 5위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P109-401040100-1209", name: "제로 콜라", within: 1 },
      { anyOf: COKE_ZERO, within: 5 },
    ],
  },
  {
    query: "제로사이다",
    title: "제로사이다 → 칠성사이다제로가 5위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      {
        anyOf: [
          { code: "P109-401040100-1039", name: "칠성사이다제로" },
          { code: "P109-401040100-1040", name: "칠성사이다제로" },
          { code: "P109-401040100-2367", name: "칠성사이다제로" },
          { code: "P109-401040100-2815", name: "칠성사이다제로" },
        ],
        within: 5,
      },
    ],
  },
  {
    query: "제로펩시",
    title: "제로펩시 → 펩시제로슈거가 1위",
    status: "pass",
    issue: "1-4",
    expect: [{ anyOf: PEPSI_ZERO, within: 1 }],
  },
  {
    query: "제로환타",
    title: "제로환타 → 환타 제로가 3위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P109-401040100-1061", name: "환타 제로 오렌지", within: 3 },
    ],
  },
  {
    query: "무설탕사탕",
    title: "무설탕사탕 → 두 말이 떨어져 있어도(무설탕 막대사탕) 찾음",
    status: "pass",
    issue: "1-4",
    expect: [
      {
        code: "P101-203000200-0826",
        name: "졸리팝 무설탕 막대사탕",
        within: 3,
      },
    ],
  },
  {
    query: "저지방요거트",
    title: "저지방요거트 → 플레인요거트 저지방이 5위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      {
        code: "P119-202040200-0543",
        name: "플레인요거트 저지방",
        within: 5,
      },
    ],
  },
  {
    query: "무가당두유",
    title: "무가당두유 → 검색어로 시작하는 이름이 1위, 원재료 두유가 3위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P109-500050200-0430", name: "무가당 두유 99", within: 1 },
      { code: "R121-029040400-0000", name: "두유, 대두, 무가당", within: 3 },
    ],
  },
  {
    query: "저당아이스크림",
    title: "저당아이스크림 → 저당 그릭 모나카 아이스크림이 3위 안",
    status: "pass",
    issue: "1-4",
    expect: [
      {
        code: "P102-101010300-0007",
        name: "저당 그릭 모나카 아이스크림",
        within: 3,
      },
    ],
  },
  {
    query: "제로아이스티",
    title: "제로아이스티 → 검색어로 시작하는 이름이 뒤집은 이름보다 위",
    status: "pass",
    issue: "1-4",
    expect: [
      {
        code: "P109-103010300-0333",
        name: "제로아이스티 레몬맛",
        within: 1,
      },
      {
        code: "P109-802080200-0491",
        name: "제로 아이스티 피치망고맛",
        within: 6,
      },
    ],
  },
  {
    query: "제로초콜렛",
    title: "제로초콜렛 → 표기 묶음과 함께 걸려도 제로 초콜릿칩 쿠키가 1위",
    status: "pass",
    issue: "1-4",
    expect: [
      {
        code: "P101-103000400-1315",
        name: "제로 초콜릿칩 쿠키",
        within: 1,
      },
      { code: "P103-101020100-0505", name: "제로마일드초콜릿", within: 8 },
    ],
  },
  {
    query: "제로슈가",
    title: "제로슈가 → 검색어로 시작하는 이름이 1위",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P123-217020300-0670", name: "제로슈가 떡볶이", within: 1 },
    ],
  },
  {
    query: "제로칼로리",
    title: "제로칼로리 → 검색어로 시작하는 이름이 1위",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P109-401040100-0417", name: "제로칼로리콜라", within: 1 },
    ],
  },
  {
    query: "펩시제로",
    title: "펩시제로 → 꾸미는 말이 뒤에 있으면 전과 같음",
    status: "pass",
    issue: "기존 규칙(stripForMatch)",
    expect: [{ anyOf: PEPSI_ZERO, within: 1 }],
  },
  {
    query: "저당밥",
    title: "저당밥 → 나머지가 한 글자면 떼지 않음(저당만 든 상품이 안 섞임)",
    status: "pass",
    issue: "1-4",
    expect: [
      { code: "P123-201020300-4426", name: "파로저당밥", within: 1 },
      { absent: [{ code: "P104-601060100-0145", name: "저당" }] },
    ],
  },
  {
    query: "저당빵 초코",
    title: "저당빵 초코 → 한 글자('빵')를 버리고 저당 초코볼을 내지 않음",
    status: "pass",
    issue: "1-4",
    expect: [{ absent: [{ code: "P103-102020500-0813", name: "저당 초코볼" }] }],
  },
  {
    query: "제로심플러스",
    title: "제로심플러스 → 꾸미는 말에 상표를 붙여 써도 simplus 상품을 찾음",
    status: "pass",
    issue: "1-4",
    expect: [{ code: "P109-401040100-2291", name: "simplus 제로콜라", within: 3 }],
  },

  // 같은 식품 합치기(#25·#28)
  {
    query: "더단백",
    title: "더단백 → 더단백드링크 커피는 빙그레 행 하나만",
    status: "pass",
    issue: "#25 · #28",
    expect: [
      {
        code: "P109-201020000-2118",
        name: "더단백드링크 커피",
        within: 3,
        fields: { BRAND_DISPLAY: "빙그레" },
      },
      {
        absent: [
          // 제조사만 다른 행(#25)
          { code: "P109-201020000-1167", name: "더단백드링크 커피" },
          { code: "P109-201020000-2560", name: "더단백드링크 커피" },
          // 1회 섭취참고량만 다른 행(#28)
          { code: "P119-204020400-0942", name: "더단백드링크 커피" },
        ],
      },
    ],
  },
  {
    query: "신라면",
    title: "신라면 → 신라면·신라면컵이 한 줄씩, 한자 이름 행도 합쳐짐",
    status: "pass",
    issue: "#28 · #33",
    expect: [
      { ...SHIN_RAMYUN, within: 1, fields: { BRAND_DISPLAY: "농심" } },
      { ...SHIN_CUP, within: 3 },
      {
        absent: [
          // 식이섬유가 한쪽에만 있는 행(#28)
          { code: "P108-003000400-0138", name: "신라면" },
          // 반올림 차이(#28), 괄호 안 한자를 지우면 같은 이름(#33)
          ...SHIN_CUP_MERGED,
        ],
      },
    ],
  },
  {
    query: "신라면컵",
    title: "신라면컵 → 한 줄만 1위",
    status: "pass",
    issue: "#28 · #33",
    expect: [{ ...SHIN_CUP, within: 1 }, { absent: SHIN_CUP_MERGED }],
  },
  {
    query: "계란빵",
    title: "계란빵 → 값이 같은 음식 행(D402·D502)은 한 줄",
    status: "pass",
    issue: "#25",
    expect: [
      // D402와 D702는 영양값이 달라 둘 다 나온다(2-1). 어느 쪽이 먼저든 받는다.
      {
        anyOf: [
          { code: "D402-077000000-0001", name: "계란빵" },
          { code: "D702-077000000-0001", name: "계란빵" },
        ],
        within: 2,
      },
      { absent: [{ code: "D502-077000000-0001", name: "계란빵" }] },
    ],
  },

  // 한자 이름 검색(#33)
  {
    query: "신당동",
    title: "신당동 → 한자 이름 '辛당동 우리할매떡볶이'가 결과에 있음",
    status: "pass",
    issue: "#33",
    expect: [{ ...SINDANGDONG, within: 20 }],
  },

  // 부위 이름으로 찾기(RAW_VARIANT_SYNONYMS)
  {
    query: "삼겹살",
    title: "삼겹살 → 돼지고기 삼겹살 생것이 1위, 이름은 '삼겹살'",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      {
        code: "R109-014006601-0000",
        name: "돼지고기, 삼겹살, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "삼겹살" },
      },
    ],
  },
  {
    // DB의 부위 이름은 "목심"이다.
    query: "목살",
    title: "목살 → 돼지고기 목심 생것이 1위, 이름은 '목살'",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      {
        code: "R109-014008401-0000",
        name: "돼지고기, 목심, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "목살" },
      },
    ],
  },
  {
    query: "등심",
    title: "등심 → 돼지고기 등심·소고기 한우 등심 순, 이름에 식품이 보임",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      {
        code: "R109-014008301-0000",
        name: "돼지고기, 등심, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "돼지고기 등심" },
      },
      {
        code: "R109-027038301-0000",
        name: "소고기, 한우, 등심, 생것",
        within: 2,
        fields: { FOOD_NM_KR: "소고기 한우 등심" },
      },
    ],
  },
  {
    query: "구운 등심",
    title: "구운 등심 → 돼지고기 등심 구운것이 1위, 이름에 상태가 보임",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      {
        code: "R109-014008351-0000",
        name: "돼지고기, 등심, 구운것(팬)",
        within: 1,
        fields: { FOOD_NM_KR: "돼지고기 등심 구운것(팬)" },
      },
    ],
  },
  {
    // "한우(1등급)"과 "한우(1++등급)"은 특수문자를 떼면 같은 이름이다.
    // 표에 적은 1등급 행이 걸려야 한다.
    query: "안심",
    title: "안심 → 돼지고기 안심·소고기 한우(1등급) 안심 순",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      { code: "R109-014008701-0000", name: "돼지고기, 안심, 생것", within: 1 },
      {
        code: "R109-027068701-0000",
        name: "소고기, 한우(1등급), 안심, 생것",
        within: 2,
        fields: { FOOD_NM_KR: "소고기 한우(1등급) 안심" },
      },
    ],
  },
  {
    query: "닭다리",
    title: "닭다리 → 닭고기 아랫다리·넓적다리 생것 순",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      {
        code: "R109-008006301-0000",
        name: "닭고기, 다리(아랫다리), 생것",
        within: 1,
        fields: { FOOD_NM_KR: "닭고기 다리(아랫다리)" },
      },
      {
        code: "R109-008000701-0000",
        name: "닭고기, 다리(넓적다리), 생것",
        within: 2,
      },
    ],
  },
  {
    query: "깻잎",
    title: "깻잎 → 들깻잎 생것이 1위, 이름은 '깻잎'",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      {
        code: "R106-207007801-0000",
        name: "들깻잎, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "깻잎" },
      },
    ],
  },

  // 표기가 다른 말로도 찾기(QUERY_VARIANT_GROUPS)
  {
    query: "돈까스",
    title: "돈까스 → 음식 '돈가스'가 1위, 상품 '돈까스'도 10위 안",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      { code: "D312-550000000-0002", name: "돈가스", within: 1 },
      { code: "P117-700080000-0143", name: "돈까스", within: 10 },
    ],
  },
  {
    query: "돈가스",
    title: "돈가스 → 돈까스와 같은 결과(음식 '돈가스' 1위, 상품 '돈까스' 10위 안)",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      { code: "D312-550000000-0002", name: "돈가스", within: 1 },
      { code: "P117-700080000-0143", name: "돈까스", within: 10 },
    ],
  },
  {
    query: "치즈돈까스",
    title: "치즈돈까스 → 낱말 안의 표기도 바꿔 '치즈돈가스'를 찾음",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      { code: "P117-100050200-F039-002", name: "치즈돈가스", within: 3 },
    ],
  },
  {
    query: "계란말이",
    title: "계란말이 → 음식 '달걀말이'가 3위 안",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [{ code: "D109-416000000-0001", name: "달걀말이", within: 3 }],
  },
  {
    query: "짜장면",
    title: "짜장면 → 음식 '자장면'과 '짜장면'이 함께 5위 안",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [
      { code: "D103-168000000-0001", name: "자장면", within: 5 },
      { code: "D403-197000000-0001", name: "짜장면", within: 5 },
    ],
  },
  {
    query: "김치찌게",
    title: "김치찌게 → 맞춤법이 틀려도 음식 '김치찌개'가 1위",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [{ code: "D306-266000000-0001", name: "김치찌개", within: 1 }],
  },
  {
    query: "카페라테",
    title: "카페라테 → 음식 '카페라떼'가 1위",
    status: "pass",
    issue: "#111 (1-5)",
    expect: [{ code: "D420-762000000-0001", name: "카페라떼", within: 1 }],
  },

  // 브랜드(functions/brand-overrides.js). 제조사 칸이 공장 이름이라 브랜드가
  // 비던 행을 상품 이름 키워드(BRAND_KEYWORDS)로 채운다.
  {
    query: "오양",
    title: "오양 → 오양 찐만두(사조오양 임실공장)에 사조오양이 보임",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        code: "P123-302030100-2105",
        name: "오양 찐만두",
        within: 20,
        fields: { BRAND_DISPLAY: "사조오양" },
      },
    ],
  },
  {
    query: "더단백드링크 바나나",
    title: "더단백드링크 바나나 → 위탁 공장 행에 빙그레가 보임",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        // 값이 같은 두 행(함소아제약 익산공장 0527, 빙그레김해공장 0978)이
        // 한 줄로 합쳐진다. 키워드로 채운 브랜드는 대표 행 고르기에서 치지
        // 않으므로 대표 행은 채우기 전과 같은 0527이다.
        code: "P119-204020400-0527",
        name: "더단백드링크 바나나",
        within: 1,
        fields: { BRAND_DISPLAY: "빙그레" },
      },
    ],
  },
  {
    query: "요플레",
    title: "요플레 → 위탁 공장(우리에프엔비) 행에 빙그레가 보임",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        code: "P119-202040200-0823",
        name: "요플레 욥 딸기",
        within: 20,
        fields: { BRAND_DISPLAY: "빙그레" },
      },
    ],
  },
  {
    query: "The미식",
    title: "The미식 → 빈칸만 하림으로 채우고 보이던 브랜드는 그대로",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        // 하림산업 함열식품 공장 행
        code: "P123-201020300-4522",
        name: "The미식 찰밥",
        within: 20,
        fields: { BRAND_DISPLAY: "하림" },
      },
      {
        // 제조사 칸에서 브랜드가 나오는 행은 키워드가 걸려도 바꾸지 않는다.
        code: "P123-201020300-0157",
        name: "The미식 백미밥",
        within: 20,
        fields: { BRAND_DISPLAY: "에이치에스푸드" },
      },
    ],
  },
  {
    query: "닥터유",
    title: "닥터유 → 덮어쓰는 키워드는 제조사 이름이 보여도 오리온",
    status: "pass",
    issue: "기존 규칙(BRAND_KEYWORDS override)",
    expect: [
      {
        // 제조사 칸은 "(주)바이오셀"이다.
        code: "P110-500050000-0381",
        name: "닥터유 프로 단백질 파우더 곡물",
        within: 20,
        fields: { BRAND_DISPLAY: "오리온" },
      },
    ],
  },
  {
    query: "남양주",
    title: "남양주 → 남양주 쫄 떡볶이는 남양유업이 아니라 빈칸",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        // "남양"을 키워드로 넣으면 이 행에 남양유업이 붙는다. 그래서 남양유업은
        // 상품 이름(프렌치카페, 불가리스)으로 적었다.
        code: "P123-217020300-0412",
        name: "남양주 쫄 떡볶이",
        within: 20,
        fields: { BRAND_DISPLAY: "" },
      },
    ],
  },
  {
    query: "종가시도토리",
    title: "종가시도토리 → 원재료 행에는 키워드(종가)로 브랜드를 채우지 않음",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        code: "R105-002020006-0000",
        name: "도토리, 가루, 종가시도토리",
        within: 1,
        fields: { BRAND_DISPLAY: "" },
      },
    ],
  },
  // 공장이 아닌데 "음료"로 끝나 숨겨지던 회사 이름(BRAND_OVERRIDES)
  {
    query: "칠성사이다",
    title: "칠성사이다 → 롯데칠성음료가 보임",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        code: "P109-401040100-0445",
        name: "칠성사이다",
        within: 1,
        fields: { BRAND_DISPLAY: "롯데칠성음료" },
      },
    ],
  },
  {
    query: "코카콜라",
    title: "코카콜라 → 코카콜라음료가 보임",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        code: "P109-401040100-0479",
        name: "코카콜라",
        within: 3,
        fields: { BRAND_DISPLAY: "코카콜라음료" },
      },
    ],
  },
  {
    query: "상하치즈",
    title: "상하치즈 → 치즈는 매일유업, 상하치즈를 넣은 닭주물럭은 만든 회사",
    status: "pass",
    issue: "#138 (2-2)",
    expect: [
      {
        // 제조사 칸은 "매일유업(주) 상하공장"이다. 키워드로 채운다.
        code: "P119-900090100-0183",
        name: "상하치즈 브리",
        within: 5,
        fields: { BRAND_DISPLAY: "매일유업" },
      },
      {
        // 재료 이름이 키워드에 걸리는 다른 회사 상품이다. 제조사
        // "(주)케이지에프앤비"가 "에프앤비"로 숨겨지면 매일유업으로 채워지므로
        // 회사 이름을 BRAND_OVERRIDES로 살렸다.
        code: "P117-501050100-3077",
        name: "상하치즈 담은 닭주물럭",
        within: 20,
        fields: { BRAND_DISPLAY: "케이지에프앤비" },
      },
    ],
  },
  // 덮어쓰는 키워드. 제조사 칸에 위탁 회사 이름이 보이는 행도 상표 회사로
  // 맞춘다. 대표 행(식품코드)은 덮기 전과 같다.
  {
    query: "더단백",
    title: "더단백 → 위탁 회사 이름이 보이던 행도 빙그레, 다른 회사 상품은 그대로",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "(주)자연과사람들"이다.
        code: "P119-204020400-0894",
        name: "더단백드링크 초코",
        within: 20,
        fields: { BRAND_DISPLAY: "빙그레" },
      },
      {
        // 음료가 아닌 과자도 빙그레 상표다. 제조사 칸은 "(주)삼아인터내셔날".
        code: "P103-102020500-0375",
        name: "더단백 크런치바 초코",
        within: 20,
        fields: { BRAND_DISPLAY: "빙그레" },
      },
      {
        // 이름이 비슷한 다른 회사 상품. 낱말을 넘어 걸리지 않는다.
        code: "P116-705070200-2943",
        name: "더 단백질 미숫가루",
        within: 20,
        fields: { BRAND_DISPLAY: "삼진" },
      },
    ],
  },
  // 편의점 음료(RTD). 제조사 칸에 위탁 회사 이름이 보이던 행을 상표 회사로
  // 덮는다(scope: "drinks"). 음료가 아닌 협업 상품과 수입 상품은 그대로다.
  // 브랜드 표에 줄을 더해도 합친 묶음의 대표 행(식품코드)은 그대로다. 대표가
  // 바뀌면 마이 식단의 별이 꺼진다.
  {
    query: "조지아 오리지널",
    title: "조지아 오리지널 → 위탁 회사 행도 코카콜라음료, 대표 행은 그대로",
    status: "pass",
    issue: "#138 · #141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "(주)자연과사람들"이다. 대표 행은 덮기 전과 같다.
        code: "P109-201020000-2591",
        name: "조지아 오리지널",
        within: 1,
        fields: { BRAND_DISPLAY: "코카콜라음료" },
      },
    ],
  },
  {
    query: "킨 사이다",
    title: "킨 사이다 → 위탁 회사 행도 코카콜라음료, 대표 행은 그대로",
    status: "pass",
    issue: "#138 · #141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "해태에이치티비주식회사"다.
        code: "P109-401040100-2393",
        name: "킨 사이다",
        within: 2,
        fields: { BRAND_DISPLAY: "코카콜라음료" },
      },
    ],
  },
  {
    query: "조지아",
    title: "조지아 → 수입 상품과 다른 회사 상품은 덮지 않음",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 일본에서 들여온 상품. 제조사 칸이 해외 회사면 덮지 않는다.
        code: "P109-201020000-2284",
        name: "조지아 더 라떼",
        within: 20,
        fields: { BRAND_DISPLAY: "HOKKAIDOCOCACOLABOTTLING" },
      },
      {
        // 다른 회사의 커피 가루. 조지아 줄의 except에 적었다.
        code: "P109-203020000-0107",
        name: "조지아 블렌드",
        within: 20,
        fields: { BRAND_DISPLAY: "에이엠씨" },
      },
    ],
  },
  {
    query: "미닛메이드",
    title: "미닛메이드 → 위탁 회사(튤립인터내셔널) 행에 코카콜라음료가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        code: "P109-303030300-1618",
        name: "미닛메이드 망고",
        within: 20,
        fields: { BRAND_DISPLAY: "코카콜라음료" },
      },
    ],
  },
  {
    query: "비타500",
    title: "비타500 → 음료는 광동제약, 협업 젤리는 만든 회사 그대로",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "주식회사 대웅생명과학"이다.
        code: "P109-801080100-0632",
        name: "비타500",
        within: 20,
        fields: { BRAND_DISPLAY: "광동제약" },
      },
      {
        // 음료가 아닌 행(과자류)은 덮지 않는다.
        code: "P101-205000200-0438",
        name: "비타500젤리",
        within: 20,
        fields: { BRAND_DISPLAY: "청우식품" },
      },
    ],
  },
  {
    query: "셀렉스",
    title: "셀렉스 → 음료도 프로틴바도 매일유업, 이름이 비슷한 수입 주류는 그대로",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "노비스바이오(주)"다.
        code: "P109-802080200-1530",
        name: "셀렉스 프로핏 레몬",
        within: 20,
        fields: { BRAND_DISPLAY: "매일유업" },
      },
      {
        // 과자 행. 제조사 칸은 "(주)힘내고"다. 식품 종류를 가리지 않고 덮는다.
        code: "P101-106000100-3585",
        name: "셀렉스 프로틴 너츠바",
        within: 20,
        fields: { BRAND_DISPLAY: "매일유업" },
      },
      {
        // 같은 글자로 시작하는 수입 주류. 셀렉스 줄의 except에 적었다.
        code: "P109-602060200-0033",
        name: "셀렉스티알 씬",
        within: 20,
        fields: { BRAND_DISPLAY: "B&BBREWANDSPIRITS,SL" },
      },
    ],
  },
  {
    query: "하이뮨",
    title: "하이뮨 → 위탁 회사 행(음료, 분말)에 일동후디스가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "주식회사 연두"다.
        code: "P109-801080100-1600",
        name: "하이뮨프로틴밸런스",
        within: 20,
        fields: { BRAND_DISPLAY: "일동후디스" },
      },
      {
        // 음료가 아닌 행. 제조사 칸은 "서강유업(주)"다.
        code: "P124-200020000-0687",
        name: "하이뮨 포뮬러",
        within: 20,
        fields: { BRAND_DISPLAY: "일동후디스" },
      },
    ],
  },
  // 사용자가 정한 브랜드(2026-12-21). 가공식품 행의 제조사 칸에는 나오지
  // 않는 이름이다(편의점 자체 상표, 상표 이름으로 보이는 랩노쉬와 스타벅스).
  {
    query: "유어스",
    title: "유어스 → 편의점 자체 상표는 만든 회사 대신 유어스가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "(주)팔도"다.
        code: "P108-003000400-0211",
        name: "유어스육칼",
        within: 20,
        fields: { BRAND_DISPLAY: "유어스" },
      },
    ],
  },
  {
    query: "youus",
    title: "youus → 이름에 다른 상표(초록매실)가 있어도 유어스가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "웅진식품(주)"다.
        code: "P109-303030300-1805",
        name: "youus 초록매실",
        within: 20,
        fields: { BRAND_DISPLAY: "유어스" },
      },
    ],
  },
  {
    query: "delaffe",
    title: "delaffe → 편의점 자체 상표 delaffe가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        code: "P109-801080100-5800",
        name: "delaffe 아샷추",
        within: 20,
        fields: { BRAND_DISPLAY: "delaffe" },
      },
    ],
  },
  {
    query: "헤이루",
    title: "헤이루 → 편의점 자체 상표 HEYROO가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        code: "P123-217020300-0500",
        name: "헤이루 떡볶이 매운맛",
        within: 20,
        fields: { BRAND_DISPLAY: "HEYROO" },
      },
    ],
  },
  {
    query: "랩노쉬",
    title: "랩노쉬 → 회사가 아니라 상표 이름 랩노쉬가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "자연그대로(주)"다.
        code: "P109-802080200-0882",
        name: "랩노쉬 헤이워터 데일리",
        within: 20,
        fields: { BRAND_DISPLAY: "랩노쉬" },
      },
    ],
  },
  {
    query: "스타벅스 쿠키",
    title: "스타벅스 쿠키 → 만든 회사가 달라도 스타벅스가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "(주)금촌베이커리"다.
        code: "P101-103000100-1124",
        name: "스타벅스 너티 쿠키",
        within: 20,
        fields: { BRAND_DISPLAY: "스타벅스" },
      },
    ],
  },
  {
    query: "얼티브",
    title: "얼티브 → 위탁 회사(자연과사람들) 행에 씨제이제일제당이 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        code: "P109-801080100-2249",
        name: "얼티브 프로틴 밤맛",
        within: 20,
        fields: { BRAND_DISPLAY: "씨제이제일제당" },
      },
    ],
  },
  {
    query: "하늘보리",
    title: "하늘보리 → 웅진식품이 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        code: "P109-102010200-0496",
        name: "하늘보리",
        within: 1,
        fields: { BRAND_DISPLAY: "웅진식품" },
      },
    ],
  },
  {
    query: "썬키스트 오렌지 소다",
    title: "썬키스트 오렌지 소다 → 음료는 지금 상표 회사인 광동제약이 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 위탁 회사 "오케이에프음료(주)"다.
        code: "P109-401040100-0743",
        name: "썬키스트 오렌지 소다",
        within: 3,
        fields: { BRAND_DISPLAY: "광동제약" },
      },
    ],
  },
  {
    query: "썬키스트",
    title: "썬키스트 → 음료가 아닌 썬키스트(사탕)는 덮지 않음",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "해태제과식품(주) 광주공장"이다. 공장 이름이라 빈칸이다.
        code: "P101-203000200-0608",
        name: "썬키스트",
        within: 20,
        fields: { BRAND_DISPLAY: "" },
      },
    ],
  },
  {
    query: "커클랜드 아몬드",
    title: "커클랜드 아몬드 → 해외 공장 이름 대신 커클랜드가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "KERRY INC"다.
        code: "P103-102020500-2193",
        name: "커클랜드 시그니춰 밀크초콜릿 아몬드",
        within: 20,
        fields: { BRAND_DISPLAY: "커클랜드" },
      },
    ],
  },
  {
    query: "노브랜드",
    title: "노브랜드 → 마트 자체 상표는 만든 회사 대신 노브랜드가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "㈜시아스쿡"이다.
        code: "P123-201020300-5235",
        name: "노브랜드 제육덮밥",
        within: 20,
        fields: { BRAND_DISPLAY: "노브랜드" },
      },
    ],
  },
  {
    query: "득템",
    title: "득템 → 이름에 상표가 없는 CU 득템 상품에 HEYROO가 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "삼양식품(주)원주공장"이다. 득템이 이름 끝에 붙어 있다.
        code: "P108-003000400-0422",
        name: "라면득템",
        within: 20,
        fields: { BRAND_DISPLAY: "HEYROO" },
      },
      {
        // 제조사 칸은 "만전식품(주)"다.
        code: "P120-401040000-0264",
        name: "김득템",
        within: 20,
        fields: { BRAND_DISPLAY: "HEYROO" },
      },
    ],
  },
  {
    query: "PBICK",
    title: "PBICK → CU의 새 자체 상표 PBICK이 보임",
    status: "pass",
    issue: "#141 (2-2)",
    expect: [
      {
        // 제조사 칸은 "(주)동해식품"이다.
        code: "P117-502050200-0350",
        name: "PBICK 간장닭강정",
        within: 20,
        fields: { BRAND_DISPLAY: "PBICK" },
      },
    ],
  },

  // 상표의 한글·영문 표기(BRAND_VARIANT_GROUPS). 어느 표기로 쳐도 다른 표기로
  // 적힌 상품이 나온다. 결과와 순서가 같은지는 food-search-eval.test.js가 본다.
  {
    query: "유어스",
    title: "유어스 → 'youus'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P109-102010200-2461",
        name: "youus 아망추",
        within: 10,
      },
    ],
  },
  {
    query: "youus",
    title: "youus → '유어스'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P108-003000400-0211",
        name: "유어스육칼",
        within: 10,
      },
    ],
  },
  {
    query: "헤이루",
    title: "헤이루 → 'HEYROO'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P119-204020400-0013",
        name: "HEYROO딸기우유",
        within: 20,
      },
    ],
  },
  {
    query: "heyroo",
    title: "heyroo → '헤이루'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P102-104010400-0311",
        name: "헤이루 연유팥빙수",
        within: 20,
      },
    ],
  },
  {
    query: "헤이루 우유",
    title: "헤이루 우유 → 다른 말과 함께 쳐도 'HEYROO' 상품이 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P119-204020400-0013",
        name: "HEYROO딸기우유",
        within: 3,
      },
      {
        code: "P119-204020400-0015",
        name: "HEYROO커피우유",
        within: 3,
      },
    ],
  },
  {
    query: "피빅",
    title: "피빅 → 'PBICK' 상품이 나오고, 글자만 겹치는 이름은 안 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P119-101010100-0164",
        name: "PBICK 우유",
        within: 3,
      },
      {
        absent: [
          { code: "D220-748000000-1467", name: "커피_빅바나 디카페인 바닐라 라떼 아이스(ICED)" },
          { code: "D220-748000000-1468", name: "커피_빅바나 디카페인 크리미 라떼 아이스(ICED)" },
          { code: "D220-748000000-1469", name: "커피_빅바나 바닐라 라떼 아이스(ICED)" },
          { code: "D220-748000000-1470", name: "커피_빅바나 크리미 라떼 아이스(ICED)" },
          { code: "D220-748000000-1471", name: "커피_빅바나 클래식밀크커피 아이스(ICED)" },
          { code: "D220-748080000-0001", name: "커피_빅포즈 아메리카노" },
          { code: "D220-748110000-0034", name: "커피_빅바나 디카페인 카페 라떼 아이스(ICED)" },
          { code: "D220-748110000-0035", name: "커피_빅바나 카페 라떼 아이스(ICED)" },
          { code: "P101-205000200-2860", name: "유피 빅 와플 샌드위치 모양 젤리" },
          { code: "P101-416000400-0413", name: "크리스피빅도그" },
        ],
      },
    ],
  },
  {
    query: "PBICK",
    title: "PBICK → '피빅'으로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P123-226020200-1714",
        name: "피빅 쿠스쿠스샐러드",
        within: 20,
      },
    ],
  },
  // "피빅"만 치면 PBICK 상품으로 20개가 차서 엉뚱한 행이 밀려난다. 그 행의
  // 다른 말을 함께 쳐서 정말 걸리지 않는지 본다.
  {
    query: "피빅 도그",
    title: "피빅 도그 → '크리스피빅도그'가 걸리지 않음",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      { absent: [{ code: "P101-416000400-0413", name: "크리스피빅도그" }] },
    ],
  },
  {
    query: "PBICK 도그",
    title: "PBICK 도그 → '크리스피빅도그'가 걸리지 않음",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      { absent: [{ code: "P101-416000400-0413", name: "크리스피빅도그" }] },
    ],
  },
  {
    query: "PBICK(피빅)참치김밥",
    title: "PBICK(피빅)참치김밥 → 두 표기가 함께 적힌 이름을 그대로 쳐도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P123-203020200-3779",
        name: "PBICK(피빅)참치김밥",
        within: 1,
      },
    ],
  },
  {
    query: "델라페",
    title: "델라페 → 'delaffe'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P109-801080100-5800",
        name: "delaffe 아샷추",
        within: 10,
      },
    ],
  },
  {
    query: "delaffe",
    title: "delaffe → '델라페'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P109-201020000-0082",
        name: "델라페 헤이즐넛향",
        within: 10,
      },
    ],
  },
  {
    query: "세븐셀렉트",
    title: "세븐셀렉트 → '7-SELECT'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P102-101010100-0903",
        name: "7-SELECT 밀크초코",
        within: 10,
      },
    ],
  },
  {
    query: "7-SELECT",
    title: "7-SELECT → '세븐셀렉트'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P119-204020400-0875",
        name: "세븐셀렉트 말차라떼",
        within: 20,
      },
    ],
  },
  {
    query: "세븐 셀렉트 커피",
    title: "세븐 셀렉트 커피 → 상표를 띄어 써도 '7-SELECT' 상품이 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P119-204020400-0572",
        name: "7-SELECT 커피우유",
        within: 3,
      },
    ],
  },
  {
    query: "리얼프라이스",
    title: "리얼프라이스 → 'REAL price'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-423000400-0118",
        name: "REAL price 모닝롤",
        within: 10,
      },
    ],
  },
  {
    query: "real price",
    title: "real price → '리얼프라이스'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P113-203020300-0056",
        name: "리얼프라이스 케찹",
        within: 10,
      },
    ],
  },
  {
    query: "노브랜드",
    title: "노브랜드 → 'No Brand'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P123-208020400-0138",
        name: "No Brand 부대찌개",
        within: 10,
      },
    ],
  },
  {
    query: "no brand",
    title: "no brand → '노브랜드'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-205000200-1709",
        name: "노브랜드 제로젤리",
        within: 10,
      },
    ],
  },
  {
    query: "온리프라이스",
    title: "온리프라이스 → 'OnlyPrice'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-101000100-0014",
        name: "OnlyPrice메이플팝콘",
        within: 10,
      },
    ],
  },
  {
    query: "onlyprice",
    title: "onlyprice → '온리프라이스'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-106000100-1349",
        name: "온리프라이스바나나콘",
        within: 10,
      },
    ],
  },
  {
    query: "초이스엘",
    title: "초이스엘 → 'CHOICE L'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P108-001000300-0002",
        name: "CHOICE L 소면",
        within: 10,
      },
    ],
  },
  {
    query: "choice l",
    title: "choice l → '초이스엘'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-203000200-0881",
        name: "초이스엘흑사탕",
        within: 10,
      },
    ],
  },
  {
    query: "요리하다 쫄면",
    title: "요리하다 쫄면 → 'Yorihada'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P108-012000200-0002",
        name: "Yorihada 나드리쫄면",
        within: 10,
      },
    ],
  },
  {
    query: "yorihada",
    title: "yorihada → '요리하다'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P108-008000200-0093",
        name: "요리하다 물냉면",
        within: 10,
      },
    ],
  },
  {
    query: "홈플러스",
    title: "홈플러스 → 'Homeplus'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P103-201010400-0001",
        name: "Homeplus핫초코",
        within: 10,
      },
    ],
  },
  {
    query: "homeplus",
    title: "homeplus → '홈플러스'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-103000400-2741",
        name: "홈플러스카스타드",
        within: 10,
      },
    ],
  },
  {
    query: "심플러스",
    title: "심플러스 → 'simplus'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-106000100-0055",
        name: "simplus콘칩",
        within: 10,
      },
    ],
  },
  {
    query: "simplus 머핀",
    title: "simplus 머핀 → '심플러스'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P123-222020300-0100",
        name: "심플러스 잉글리시머핀",
        within: 3,
      },
    ],
  },
  {
    query: "kirkland",
    title: "kirkland → '커클랜드'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P120-113060000-0120",
        name: "커클랜드 시그니춰 참치",
        within: 10,
      },
    ],
  },
  {
    query: "크리스피빅도그",
    title: "크리스피빅도그 → '피빅'을 상표로 읽지 않고 그 상품을 찾음",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "P101-416000400-0413",
        name: "크리스피빅도그",
        within: 1,
      },
    ],
  },
  {
    query: "커피 빅바나",
    title: "커피 빅바나 → '피빅'을 상표로 읽지 않고 그 메뉴를 찾음",
    status: "pass",
    issue: "#145 (2-2)",
    expect: [
      {
        code: "D220-748110000-0035",
        name: "커피_빅바나 카페 라떼 아이스(ICED)",
        within: 3,
      },
    ],
  },

  {
    query: "스타벅스 카페 라떼",
    title: "스타벅스 카페 라떼 → 'STARBUCKS'로 적힌 상품이 나오고 스타벅스로 보임",
    status: "pass",
    issue: "#148 (2-2)",
    expect: [
      {
        code: "P109-201020000-0049",
        name: "STARBUCKS 카페 라떼",
        within: 5,
        fields: { BRAND_DISPLAY: "스타벅스" },
      },
    ],
  },
  {
    query: "starbucks 쿠키",
    title: "starbucks 쿠키 → '스타벅스'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#148 (2-2)",
    expect: [
      {
        code: "P101-103000100-1124",
        name: "스타벅스 너티 쿠키",
        within: 10,
        fields: { BRAND_DISPLAY: "스타벅스" },
      },
    ],
  },
  {
    query: "얼티브 바나나맛",
    title: "얼티브 바나나맛 → 'Altive'로 적힌 상품이 나오고 씨제이제일제당으로 보임",
    status: "pass",
    issue: "#148 (2-2)",
    expect: [
      {
        code: "P109-801080100-3573",
        name: "Altive Protein 바나나맛",
        within: 3,
        fields: { BRAND_DISPLAY: "씨제이제일제당" },
      },
    ],
  },
  {
    query: "altive 모나카",
    title: "altive 모나카 → '얼티브'로 적힌 상품도 나옴",
    status: "pass",
    issue: "#148 (2-2)",
    expect: [
      {
        code: "P102-301030000-0510",
        name: "얼티브 모나카 밤맛 저당",
        within: 10,
        fields: { BRAND_DISPLAY: "씨제이제일제당" },
      },
    ],
  },
  {
    query: "altive tab",
    title: "altive tab → 글자만 겹치는 '솔티브 정 Saltive Tab'은 안 나옴",
    status: "pass",
    issue: "#148 (2-2)",
    expect: [
      {
        absent: [
          { code: "P109-802080200-3898", name: "솔티브 정 Saltive Tab" },
        ],
      },
    ],
  },

  // ───────── 나. 지금 실패하는 것: 아직 못 고친 문제 ─────────

  // 2-2. 브랜드가 비어 보이는 행. 제조사 칸이 "해태제과식품(주) 청주공장"이고
  // 이름에 상표가 없어 키워드로는 채울 수 없다(브랜드 회사의 자체 공장 행).
  {
    query: "신당동",
    title: "신당동 → 辛당동 우리할매떡볶이에 브랜드(해태제과식품)가 보임",
    status: "fail",
    issue: "2-2",
    expect: [
      {
        ...SINDANGDONG,
        within: 20,
        fields: { BRAND_DISPLAY: { notEmpty: true } },
      },
    ],
  },

  // 1-5. 부위·품종 이름으로 찾기
  {
    query: "애호박",
    title: "애호박 → 생 애호박이 1위, 1개 300g",
    status: "pass",
    issue: "#107 (1-5)",
    expect: [
      {
        code: "R106-198050001-0000",
        name: "호박, 애호박, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "애호박", Z10500: "300g", UNIT_NAME: "개" },
      },
    ],
  },

  // 1-7. 생것이 기본이 아닌 식품(말린것과 볶은것 중 대표는 정해지지 않았다)
  {
    query: "아몬드",
    title: "아몬드 → 원재료 아몬드(말린것·볶은것)가 3위 안",
    status: "fail",
    issue: "1-7",
    expect: [
      {
        anyOf: [
          { code: "R105-020000002-0000", name: "아몬드, 말린것" },
          { code: "R105-020000058-0000", name: "아몬드, 볶은것" },
        ],
        within: 3,
      },
    ],
  },

  // 원재료 1개 무게(raw-food-unit-weights.js)
  {
    query: "양파",
    title: "양파 → 양파 생것이 1위, 1개 200g",
    status: "pass",
    issue: "#107 (3)",
    expect: [
      {
        ...ONION_RAW,
        within: 1,
        fields: { Z10500: "200g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "한라봉",
    title: "한라봉 → 생 한라봉이 1위, 1개 200g",
    status: "pass",
    issue: "#107 (3)",
    expect: [
      {
        ...HALLABONG,
        within: 1,
        fields: { FOOD_NM_KR: "한라봉", Z10500: "200g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "가지",
    title: "가지 → 생 가지가 1위, 1개 120g",
    status: "pass",
    issue: "1개 무게",
    expect: [
      {
        code: "R106-003000001-0000",
        name: "가지, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "가지", Z10500: "120g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "망고",
    title: "망고 → 생 망고가 1위, 1개 200g",
    status: "pass",
    issue: "1개 무게",
    expect: [
      {
        code: "R108-028000001-0000",
        name: "망고, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "망고", Z10500: "200g", UNIT_NAME: "개" },
      },
    ],
  },
  {
    query: "두부",
    title: "두부 → 원재료 두부가 1위, 1모 300g",
    status: "pass",
    issue: "1개 무게",
    expect: [
      {
        code: "R121-043020300-0000",
        name: "두부",
        within: 1,
        fields: { FOOD_NM_KR: "두부", Z10500: "300g", UNIT_NAME: "모" },
      },
    ],
  },
  {
    query: "단호박",
    title: "단호박 → 생 단호박이 1위, 1조각 130g",
    status: "pass",
    issue: "1개 무게",
    expect: [
      {
        code: "R106-198040001-0000",
        name: "호박, 단호박, 생것",
        within: 1,
        fields: { FOOD_NM_KR: "단호박", Z10500: "130g", UNIT_NAME: "조각" },
      },
    ],
  },

  // 음식의 용량 단위(food-units.js). 고체와 국, 소스는 g, 음료와 빙수는 mL
  {
    query: "계란빵",
    title: "계란빵 → mL로 등록된 음식 행이 g으로 보임",
    status: "pass",
    issue: "음식 단위",
    expect: [
      // D402와 D702는 영양값이 달라 둘 다 나온다(2-1). 어느 쪽이 먼저든 받는다.
      {
        anyOf: [
          { code: "D402-077000000-0001", name: "계란빵" },
          { code: "D702-077000000-0001", name: "계란빵" },
        ],
        within: 2,
        fields: { SERVING_SIZE: "100g", Z10500: "150.000g" },
      },
    ],
  },
  {
    query: "코다리찜",
    title: "코다리찜 → mL로 등록된 음식 행이 g으로 보임",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D407-345000000-0001",
        name: "코다리찜",
        within: 3,
        fields: { SERVING_SIZE: "100g", Z10500: "200.000g" },
      },
    ],
  },
  {
    query: "된장찌개",
    title: "된장찌개 → g 행과 mL 행이 모두 g으로 보임",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D106-275000000-0001",
        name: "된장찌개",
        within: 3,
        fields: { SERVING_SIZE: "100g", Z10500: "200.000g" },
      },
      {
        code: "D606-275000000-0001",
        name: "된장찌개",
        within: 3,
        fields: { SERVING_SIZE: "100g", Z10500: "167.780g" },
      },
    ],
  },
  {
    query: "카레소스",
    title: "카레소스 → mL로 등록된 소스가 g으로 보임",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D418-707000000-0001",
        name: "카레소스",
        within: 5,
        fields: { SERVING_SIZE: "100g", Z10500: "290.000g" },
      },
    ],
  },
  {
    query: "딸기 쿠키앤크림 크레이프",
    title: "카페 음료 묶음(D2)에 섞인 케이크가 g으로 보임",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D202-110000000-0556",
        name: "케이크_딸기 쿠키앤크림 크레이프",
        within: 5,
        fields: { SERVING_SIZE: "100g", Z10500: "163.000g" },
      },
    ],
  },
  {
    query: "아메리카노",
    title: "아메리카노 → 음식 행도 가공식품 행도 mL 그대로",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "P109-201020000-0215",
        name: "아메리카노",
        within: 3,
        fields: { SERVING_SIZE: "100mL", Z10500: "500.000mL" },
      },
      {
        code: "D320-748080000-0002",
        name: "커피_아메리카노",
        within: 15,
        fields: { SERVING_SIZE: "100mL", Z10500: "355.000mL" },
      },
    ],
  },
  {
    query: "팥빙수",
    title: "팥빙수 → mL로 등록된 빙수는 mL 그대로",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D419-716000000-0001",
        name: "팥빙수",
        within: 5,
        fields: { SERVING_SIZE: "100mL", Z10500: "300.000mL" },
      },
    ],
  },
  {
    query: "수박화채",
    title: "수박화채 → mL 그대로(음료로 분류된 떠먹는 음식)",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D420-758000000-0001",
        name: "수박화채",
        within: 3,
        fields: { SERVING_SIZE: "100mL", Z10500: "200.000mL" },
      },
    ],
  },
  // 단위를 합치기 전에 바꾸면 드림엘푸드 상품이 음식 행(D714)에 합쳐져 사라진다.
  {
    query: "오이지무침",
    title: "오이지무침 → 단위를 바꿔도 가공식품과 합쳐지지 않음",
    status: "pass",
    issue: "음식 단위",
    expect: [
      {
        code: "D714-646000000-0001",
        name: "오이지무침",
        within: 10,
        fields: { SERVING_SIZE: "100g", Z10500: "100.000g" },
      },
      {
        code: "P114-201020100-0047",
        name: "오이지무침",
        within: 20,
        fields: { SERVING_SIZE: "100g", Z10500: "100.000g" },
      },
    ],
  },

  // 2-1. 이름과 용량이 같아도 영양값이 다르면 합치지 않는다. 리뉴얼로 두 종류가
  // 함께 팔릴 때가 있다(2026-12-25 사용자 결정).
  {
    query: "계란빵",
    title: "계란빵 → 영양값이 다른 같은 이름 행(D402·D702)은 둘 다 나옴",
    status: "pass",
    issue: "2-1",
    expect: [
      { code: "D402-077000000-0001", name: "계란빵", within: 2 },
      { code: "D702-077000000-0001", name: "계란빵", within: 2 },
    ],
  },
  {
    query: "신라면",
    title: "신라면 → 영양값이 다른 신라면건면은 두 줄 다 나옴",
    status: "pass",
    issue: "2-1",
    expect: [
      { code: "P108-003000300-0159", name: "신라면건면", within: 10 },
      { code: "P108-003000300-0160", name: "신라면건면", within: 10 },
    ],
  },

  // 4절. 회사 이름이 상품 이름에 없고 제조사 칸에만 있어도 찾는다.
  {
    query: "하림 한입쏙",
    title: "하림 한입쏙 → 이름에 '하림'이 없는 하림 상품이 나옴",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [
      { code: "P117-501050100-0661", name: "IFF한입쏙 닭안심 불고기", within: 20 },
      { codePattern: /^P117-501050100-837[23]$/, note: "한입쏙 닭가슴살 청양고추", within: 20 },
    ],
  },
  // 6절. 덜어 먹는 대용량 봉지는 봉지 무게가 아니라 1회분으로 보인다.
  {
    query: "하림 한입쏙",
    title: "하림 한입쏙 → 봉지 무게(350g~1kg)와 상관없이 1회분 100g",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P117-501050100-X001",
        name: "한입쏙 닭안심 블랙페퍼",
        within: 20,
        fields: {
          Z10500: "100g",
          UNIT_NAME: "회분",
          PACK_WEIGHT: "800g",
          AMT_NUM1: "105.000",
        },
      },
      {
        codePattern: /^P117-501050100-837[23]$/,
        note: "한입쏙 닭가슴살 청양고추(350g 봉지)",
        within: 20,
        fields: { Z10500: "100g", UNIT_NAME: "회분", PACK_WEIGHT: "350g" },
      },
      {
        code: "P117-100010100-1150",
        name: "한입쏙 큐브허브훈제정육",
        within: 20,
        fields: { Z10500: "100g", UNIT_NAME: "회분" },
      },
    ],
  },
  {
    query: "수지스 닭가슴살 큐브",
    title: "수지스 닭가슴살 큐브 → 600g 봉지는 1회분, 100g 한 팩은 그대로",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P117-501050100-8654",
        name: "수지스 닭가슴살 큐브",
        within: 5,
        fields: { Z10500: "100g", UNIT_NAME: "회분", PACK_WEIGHT: "600g" },
      },
      {
        code: "P117-100010100-2203",
        name: "수지스 닭가슴살 큐브",
        within: 5,
        fields: { Z10500: "100.000g" },
      },
    ],
  },
  {
    query: "동물복지 IFF 큐브닭가슴살 바비큐",
    title: "동물복지 IFF 큐브닭가슴살 바비큐 → '닭가슴살바'(핫바)로 잘못 빼지 않음",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P117-501050100-0730",
        name: "동물복지 IFF 큐브닭가슴살 바비큐",
        within: 3,
        fields: { Z10500: "100g", UNIT_NAME: "회분" },
      },
    ],
  },
  {
    query: "동물복지 IFF 큐브닭가슴살 트러플맛",
    title: "트러플맛 큐브닭가슴살 → 22kcal로 적힌 정읍공장 행을 고쳐 본사 행에 합침",
    status: "pass",
    issue: "규칙 문서 1절(틀린 영양값 고치기)",
    expect: [
      {
        code: "P117-501050100-2907",
        name: "동물복지 IFF 큐브닭가슴살 트러플맛",
        within: 1,
        fields: { AMT_NUM1: "110.000" },
      },
      {
        absent: [
          { code: "P117-501050100-2908", name: "동물복지 IFF 큐브닭가슴살 트러플맛" },
        ],
      },
    ],
  },
  {
    query: "오리지널 큐브 닭가슴살",
    title: "오리지널 큐브 닭가슴살 → 17kcal로 적힌 값을 170kcal로 고침",
    status: "pass",
    issue: "규칙 문서 1절(틀린 영양값 고치기)",
    expect: [
      {
        code: "P117-700050200-0057",
        name: "오리지널 큐브 닭가슴살",
        within: 3,
        fields: { AMT_NUM1: "170.00", AMT_NUM3: "16.10", Z10500: "100g", PACK_WEIGHT: "1000g" },
      },
    ],
  },
  {
    query: "맛있닭 닭가슴살 미니함박 대파맛",
    title: "맛있닭 미니함박 대파맛 → 16kcal로 적힌 1kg 봉지의 값을 160kcal로 고침",
    status: "pass",
    issue: "규칙 문서 1절(틀린 영양값 고치기)",
    expect: [
      {
        code: "P117-800050200-0959",
        name: "맛있닭 닭가슴살 미니함박 대파맛",
        within: 1,
        fields: { AMT_NUM1: "160.00", AMT_NUM3: "20.70" },
      },
    ],
  },
  {
    query: "삼원가든 진한갈비탕",
    title: "삼원가든 진한갈비탕 → 한 봉지(800g)의 610kcal를 100g당 76kcal로 고침",
    status: "pass",
    issue: "규칙 문서 1절(틀린 영양값 고치기)",
    expect: [
      {
        code: "P117-700060000-0080",
        name: "오프라이스 삼원가든 진한갈비탕",
        within: 1,
        fields: { AMT_NUM1: "76.25", AMT_NUM3: "3.88" },
      },
    ],
  },
  {
    query: "파르팜 락락 돈까스",
    title: "파르팜 락락 돈까스 → 식품코드가 바뀌기 전의 행도 고쳐 한 줄로 보임",
    status: "pass",
    issue: "규칙 문서 1절(틀린 영양값 고치기)",
    expect: [
      {
        code: "P117-501050200-1123",
        name: "파르팜 오븐용 더 바삭한 108 락락 돈까스",
        within: 1,
        fields: { AMT_NUM1: "302.40" },
      },
      {
        absent: [
          { code: "P117-502050200-1621", name: "파르팜 오븐용 더 바삭한 108 락락 돈까스" },
        ],
      },
    ],
  },
  {
    query: "더건강한 닭가슴살 스테이크",
    title: "더건강한 닭가슴살 스테이크 → 800g 봉지는 1회분",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        codePattern: /^P117-(100010300-0583|501050200-0117)$/,
        note: "The더건강한 닭가슴살 스테이크 800g",
        within: 10,
        fields: { Z10500: "100g", UNIT_NAME: "회분" },
      },
    ],
  },
  {
    query: "수지스 간장 닭갈비",
    title: "수지스 간장 닭갈비 → 600g 봉지는 1회분",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P117-501050100-8172",
        name: "수지스 간장 닭갈비",
        within: 3,
        fields: { Z10500: "100g", UNIT_NAME: "회분", PACK_WEIGHT: "600g" },
      },
    ],
  },
  {
    query: "닭갈비 떡볶이",
    title: "닭갈비 떡볶이 → 떡볶이는 포장 무게 그대로",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P117-501050100-8423",
        name: "간장닭갈비 떡볶이",
        within: 20,
        fields: { Z10500: "950.000g" },
      },
    ],
  },
  {
    query: "닭가슴살 소시지",
    title: "닭가슴살 소시지 → 소시지는 봉지 무게 그대로",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P117-201020100-1837",
        name: "닭가슴살 소시지",
        within: 20,
        fields: { Z10500: "950.000g" },
      },
    ],
  },
  {
    query: "한입쏙츄러스",
    title: "한입쏙츄러스 → 이름에 '한입쏙'이 든 다른 회사의 대용량 상품은 포장 무게 그대로",
    status: "pass",
    issue: "규칙 문서 6절(대용량 봉지의 1회분)",
    expect: [
      {
        code: "P101-405000400-4523",
        name: "한입쏙츄러스",
        within: 5,
        fields: { Z10500: "1000.000g" },
      },
    ],
  },
  {
    query: "코카콜라 제로",
    title: "코카콜라 제로 → 제조사로 맞은 환타는 이름으로 맞은 코카콜라 아래",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [
      { anyOf: COKE_ZERO, within: 1 },
      { code: "P109-401040100-0480", name: "코카-콜라 제로 MARSHMELLO", within: 11 },
      { code: "P109-401040100-2437", name: "환타 포도 제로", within: 20 },
    ],
  },
  {
    query: "건강 식품",
    title: "건강 식품 → 회사 이름에 흔한 '식품'은 제조사에서 찾지 않음",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [
      { absent: [{ code: "P101-405000400-0083", name: "건강한호밀빵" }] },
    ],
  },

  {
    query: "홈플러스 고구마파이",
    title: "홈플러스 고구마파이 → 제조사의 상표도 표준 표기로 맞춰 찾음",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [{ code: "P101-412000400-0421", name: "쁘띠고구마파이", within: 20 }],
  },
  {
    query: "삶은 대두",
    title: "삶은 대두 → 음식 이름이기도 한 '대두'는 제조사(대두식품)에서 찾지 않음",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [{ absent: [{ code: "P114-300030000-0814", name: "저당 삶은통팥" }] }],
  },

  // 1절. 직접 넣은 상품, 원본에서 사라져 남긴 상품, 이름이 바뀐 매장.
  {
    query: "하림 한입쏙 닭안심 블랙페퍼",
    title: "하림 한입쏙 닭안심 블랙페퍼 → 직접 넣은 상품이 1위(extra_foods.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      {
        code: "P117-501050100-X001",
        name: "한입쏙 닭안심 블랙페퍼",
        within: 1,
        fields: { AMT_NUM1: "105.000", AMT_NUM3: "19.00", BRAND_DISPLAY: "하림" },
      },
    ],
  },
  {
    query: "한입쏙 닭가슴살 스파이시",
    title: "한입쏙 닭가슴살 스파이시 → 식약처 원본에서 사라진 상품도 남아 있음",
    status: "pass",
    issue: "규칙 문서 1절(사라진 상품)",
    expect: [
      { codePattern: /^P117-501050100-230[45]$/, note: "한입쏙 닭가슴살 스파이시", within: 1 },
    ],
  },
  {
    query: "메가커피 라떼",
    title: "메가커피 라떼 → 제조사가 '메가MGC커피'로 바뀐 메뉴가 나옴",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [
      {
        codePattern: /^D220-/,
        note: "메가MGC커피 음료",
        within: 1,
        fields: { MAKER_NM: "메가MGC커피" },
      },
    ],
  },
  {
    query: "메가커피",
    title: "메가커피 → 이름에 그 말이 든 할메가커피가 1위, 다른 매장 메뉴가 그 아래",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [
      { codePattern: /^D220-748000000-1662$/, note: "할메가커피", within: 1 },
      // 이름에 "메가커피"가 없는 메뉴다. 바뀌기 전 이름으로도 매장을 알아봐야 나온다.
      {
        code: "D220-748110000-0070",
        name: "커피_카페라떼 아이스(ICED)",
        within: 5,
      },
    ],
  },
  {
    query: "메가커피 크로플",
    title: "메가커피 크로플 → 식약처 원본에서 사라진 매장 메뉴도 남아 있음",
    status: "pass",
    issue: "규칙 문서 1절(사라진 상품)",
    expect: [
      {
        codePattern: /^D202-/,
        note: "메가MGC커피 크로플",
        within: 1,
        fields: { MAKER_NM: "메가MGC커피" },
      },
    ],
  },

  // 4절. 매장 이름만 치면 그 매장의 메뉴가 먼저 나온다.
  {
    query: "지정환피자",
    title: "지정환피자 → 이름에 매장 이름이 없는 메뉴가 나옴",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      { codePattern: /^D/, note: "지정환피자 메뉴", within: 1, fields: { MAKER_NM: "지정환피자" } },
    ],
  },
  {
    query: "파리바게뜨",
    title: "파리바게뜨 → 매장 메뉴가 먼저, 이름에 파리바게뜨가 든 상품은 그 아래",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      { codePattern: /^D/, note: "파리바게뜨 메뉴", within: 1, fields: { MAKER_NM: "파리바게뜨" } },
    ],
  },
  {
    query: "kfc",
    title: "kfc → 납품용 소스와 파우더가 아니라 매장 메뉴가 먼저, 매장 소스는 맨 뒤",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      {
        codePattern: /^D(?!218-)/,
        note: "KFC 메뉴(소스 말고)",
        within: 1,
        fields: { MAKER_NM: "KFC" },
      },
      { code: "D212-549000000-X001", name: "오리지널치킨", within: 20 },
      {
        absent: [
          { code: "P113-206020400-1444", name: "KFC그레이비" },
          { code: "D218-705000000-X007", name: "파이어칠리" },
        ],
      },
    ],
  },
  // 대표 메뉴가 먼저 온다(functions/store-menu-order.js).
  {
    query: "이디야",
    title: "이디야 → 여러 매장에서 파는 커피가 먼저, 크기와 온도만 다른 메뉴는 뒤로",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      {
        codePattern: /^D/,
        note: "카페 라떼 아이스(ICED)",
        within: 1,
        fields: { MAKER_NM: "이디야", FOOD_NM_KR: "카페 라떼 아이스(ICED)" },
      },
      {
        code: "D220-748000000-0271",
        name: "커피_아메리카노 아이스(ICED) (EX)",
        within: 5,
      },
    ],
  },
  {
    query: "버거킹",
    title: "버거킹 → 파생 메뉴가 많은 와퍼가 치즈버거보다 먼저",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      {
        codePattern: /^D/,
        note: "와퍼 버거",
        within: 1,
        fields: { MAKER_NM: "버거킹", FOOD_NM_KR: "와퍼 버거" },
      },
    ],
  },
  {
    query: "맘스터치",
    title: "맘스터치 → 파생 메뉴가 많은 싸이버거가 먼저",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      {
        codePattern: /^D/,
        note: "싸이버거",
        within: 1,
        fields: { MAKER_NM: "맘스터치", FOOD_NM_KR: "싸이버거" },
      },
    ],
  },
  {
    query: "비비큐",
    title: "비비큐 → 황금올리브 치킨이 먼저",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      {
        codePattern: /^D/,
        note: "황금올리브 치킨",
        within: 1,
        fields: { MAKER_NM: "비비큐", FOOD_NM_KR: "황금올리브 치킨" },
      },
    ],
  },
  {
    query: "맥도날드",
    title: "맥도날드 → 빅맥이 앞쪽에 나옴",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      {
        code: "D202-091000000-0056",
        name: "버거_빅맥",
        within: 10,
      },
    ],
  },
  {
    query: "또래오래",
    title: "또래오래 → 메뉴가 20개보다 적은 매장은 그 아래에 이름으로 찾은 상품이 나옴",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      { codePattern: /^D/, note: "또래오래 메뉴", within: 1, fields: { MAKER_NM: "또래오래" } },
      { codePattern: /^P/, note: "이름에 또래오래가 든 상품", within: 14 },
    ],
  },
  {
    query: "프레드피자",
    title: "프레드피자 → 같은 회사의 포장 상품(도우)은 매장 메뉴 아래에 나옴",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [
      { codePattern: /^D/, note: "프레드피자 메뉴", within: 1, fields: { MAKER_NM: "프레드피자" } },
      { absent: [{ code: "P101-424000400-0747", name: "흑미도우" }] },
    ],
  },
  {
    query: "프레시지",
    title: "프레시지 → 매장이 아니라 밀키트 회사라 포장 상품이 먼저 나옴",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [{ codePattern: /^P/, note: "이름에 프레시지가 든 상품", within: 1 }],
  },
  {
    query: "달콤",
    title: "달콤 → 카페 이름이기도 하지만 흔한 말이라 매장 메뉴를 앞세우지 않음",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [{ codePattern: /^P/, note: "이름에 달콤이 든 상품", within: 1 }],
  },

  {
    query: "대하",
    title: "대하 → 새우를 찾는 말이라 제조사 (주)대하의 빵으로 채우지 않음",
    status: "pass",
    issue: "규칙 문서 4절(매장 이름만 친 검색어)",
    expect: [{ absent: [{ code: "P101-104000100-0339", name: "까눌레칩" }] }],
  },
  {
    query: "농업회사법인 한우물",
    title: "농업회사법인 한우물 → 회사 이름을 다 치면 그 회사 상품이 나옴",
    status: "pass",
    issue: "규칙 문서 4절(제조사에만 있는 말)",
    expect: [
      { codePattern: /^P/, note: "한우물 상품", within: 1, fields: { MAKER_NM: { notEmpty: true } } },
    ],
  },

  // 6절. 매장 버거 메뉴는 이름 앞의 분류("버거_", "햄버거_")를 떼고 보여 준다.
  {
    query: "맥도날드 버거",
    title: "맥도날드 버거 → 분류로 찾고, 이름은 '빅맥'으로 보임",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0056",
        name: "버거_빅맥 버거",
        within: 3,
        fields: { FOOD_NM_KR: "빅맥" },
      },
    ],
  },
  {
    query: "노브랜드버거 통마늘 베이컨",
    title: "노브랜드버거 통마늘 베이컨 → 분류를 떼면 버거인지 모르는 메뉴는 뒤에 버거를 붙임",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-123000000-0039",
        name: "햄버거_통마늘 베이컨",
        within: 1,
        fields: { FOOD_NM_KR: "통마늘 베이컨 버거" },
      },
    ],
  },
  {
    query: "kfc 징거타워버거",
    title: "kfc 징거타워버거 → 원래 이름으로 찾고, 영양정보표의 '징거타워'로 보임",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0284",
        name: "버거_징거타워버거",
        within: 1,
        fields: { FOOD_NM_KR: "징거타워" },
      },
    ],
  },
  {
    query: "kfc 트위스터",
    title: "kfc 트위스터 → 영양정보표의 이름대로 분류 없이 보임",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-083000000-0019",
        name: "또띠아_트위스터",
        within: 1,
        fields: { FOOD_NM_KR: "트위스터" },
      },
    ],
  },
  {
    query: "kfc 버거",
    title: "kfc 버거 → 영양정보표로 넣은 메뉴에는 '버거'를 붙이지 않음",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-X002",
        name: "버거_둠징거",
        within: 20,
        fields: { FOOD_NM_KR: "둠징거" },
      },
      {
        code: "D202-091000000-X006",
        name: "버거_켄터키마요",
        within: 20,
        fields: { FOOD_NM_KR: "켄터키마요" },
      },
    ],
  },

  // 1절. 식약처 DB에 없는 매장 메뉴를 공식 영양정보표로 넣었다(extra_store_menus.js).
  {
    query: "kfc 오리지널치킨",
    title: "kfc 오리지널치킨 → 직접 넣은 KFC 메뉴가 1위(extra_store_menus.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      {
        code: "D212-549000000-X001",
        name: "오리지널치킨",
        within: 1,
        fields: { BRAND_DISPLAY: "KFC", AMT_NUM1: "271.00" },
      },
    ],
  },
  {
    query: "켄치밥",
    title: "켄치밥 → KFC 켄치밥 두 가지가 나옴(extra_store_menus.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      { code: "D201-010150000-X001", name: "갓양념켄치밥", within: 2 },
      {
        code: "D201-010150000-X002",
        name: "투움바 켄치밥",
        within: 2,
        fields: { FOOD_NM_KR: "툼켄치밥" },
      },
    ],
  },

  {
    query: "맘스터치 더블불고기버거",
    title: "맘스터치 더블불고기버거 → DB에 '디럭스불고기 버거'로 적힌 메뉴를 표의 이름으로 찾음",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0170",
        name: "버거_디럭스불고기 버거",
        within: 2,
        fields: { FOOD_NM_KR: "더블불고기버거" },
      },
    ],
  },
  {
    query: "맥도날드 맥크리스피 치킨 디럭스",
    title: "맥크리스피 치킨 디럭스 → DB 이름에 '치킨'이 없어도 표의 이름으로 찾음",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0178",
        name: "버거_맥크리스피디럭스 버거",
        within: 1,
        fields: { FOOD_NM_KR: "맥크리스피 치킨 디럭스" },
      },
    ],
  },
  {
    query: "맘스터치 싸이버거",
    title: "맘스터치 싸이버거 → 두 번 등록된 메뉴는 탄수화물이 있는 행 하나만 보임",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0075",
        name: "버거_싸이 버거",
        within: 1,
        fields: { FOOD_NM_KR: "싸이버거" },
      },
      {
        code: "D202-091000000-0052",
        name: "버거_불싸이 버거",
        within: 2,
        fields: { FOOD_NM_KR: "불싸이버거" },
      },
    ],
  },
  {
    query: "맥너겟",
    title: "맥너겟 → 직접 넣은 맥도날드 메뉴가 나옴(extra_store_menus.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      {
        code: "D212-549000000-X014",
        name: "닭튀김_맥너겟 4조각",
        within: 1,
        fields: { FOOD_NM_KR: "맥너겟 4조각", BRAND_DISPLAY: "맥도날드" },
      },
    ],
  },
  {
    query: "맘스터치 피자",
    title: "맘스터치 피자 → 분류로 직접 넣은 피자를 찾음(extra_store_menus.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      {
        code: "D202-120000000-X013",
        name: "피자_싸이피자 M",
        within: 3,
        fields: { FOOD_NM_KR: "싸이피자 M", Z10500: "690.000g" },
      },
    ],
  },
  {
    query: "서브웨이 에그마요",
    title: "서브웨이 에그마요 → 공식 표기 '써브웨이'와 달라도 찾고, 이름 뒤에 샌드위치를 붙여 보임",
    status: "pass",
    issue: "규칙 문서 4절(상표 표기)",
    expect: [
      {
        code: "D202-096000000-X003",
        name: "써브웨이_에그마요 샌드위치",
        within: 1,
        fields: { FOOD_NM_KR: "에그마요 샌드위치", BRAND_DISPLAY: "써브웨이" },
      },
    ],
  },
  {
    query: "써브웨이 샐러드",
    title: "써브웨이 샐러드 → 직접 넣은 메뉴를 종류로 찾음(extra_store_menus.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      {
        code: "D214-640000000-X005",
        name: "써브웨이_그린 샐러드",
        within: 1,
        fields: { FOOD_NM_KR: "그린 샐러드" },
      },
    ],
  },
  {
    query: "맥도날드 슈비버거",
    title: "맥도날드 슈비버거 → 무게와 열량은 영양정보표(269g, 573kcal), 탄수화물은 식약처의 값",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0065",
        name: "버거_슈비 버거",
        within: 1,
        fields: {
          FOOD_NM_KR: "슈비버거",
          Z10500: "269.000g",
          AMT_NUM1: "213.01",
          AMT_NUM6: "23.79",
        },
      },
    ],
  },
  {
    query: "롯데리아 새우버거",
    title: "롯데리아 새우버거 → 옛 이름으로 쳐도 표의 '리아 새우 버거'가 한 줄로 나옴",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0061",
        name: "버거_새우 버거",
        within: 1,
        fields: { FOOD_NM_KR: "리아 새우 버거", Z10500: "179.000g" },
      },
    ],
  },
  {
    query: "노브랜드버거 크런치 치킨",
    title: "노브랜드버거 크런치 치킨 → DB에 '코울슬로 치킨'으로 적힌 메뉴를 표의 이름으로 찾음",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D202-091000000-0297",
        name: "버거_코울슬로 치킨",
        within: 1,
        fields: { FOOD_NM_KR: "크런치 치킨 버거" },
      },
    ],
  },
  {
    query: "프랭크버거 맥앤치즈",
    title: "프랭크버거 맥앤치즈 → 직접 넣은 프랭크버거 메뉴가 나옴(extra_store_menus.js)",
    status: "pass",
    issue: "규칙 문서 1절(직접 넣은 상품)",
    expect: [
      {
        code: "D202-091000000-X037",
        name: "버거_맥앤치즈비프버거",
        within: 1,
        fields: { FOOD_NM_KR: "맥앤치즈비프버거", Z10500: "324.000g" },
      },
    ],
  },
  {
    query: "스타벅스 더블 샷",
    title: "스타벅스 더블 샷 → 이름 앞에 분류(커피)가 겹쳐 붙지 않음",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D220-748000000-0563",
        name: "커피_커피 스타벅스 더블 샷",
        within: 20,
        fields: { FOOD_NM_KR: "커피 스타벅스 더블 샷" },
      },
    ],
  },
  {
    query: "스타벅스 단호박",
    title: "스타벅스 단호박 → 이름 앞에 분류(스프)가 겹쳐 붙지 않음",
    status: "pass",
    issue: "규칙 문서 6절(매장 메뉴 이름)",
    expect: [
      {
        code: "D204-185000000-0001",
        name: "스프_단호박 크림 수프",
        within: 20,
        fields: { FOOD_NM_KR: "단호박 크림 수프" },
      },
    ],
  },
  {
    query: "배스킨라빈스 월넛",
    title: "배스킨라빈스 월넛 → 두 번 등록된 메뉴는 탄수화물이 있는 행 하나만 보임",
    status: "pass",
    issue: "규칙 문서 5절(같은 식품 합치기)",
    expect: [
      {
        code: "D219-711000000-0261",
        name: "아이스크림_월넛 아이스크림",
        within: 20,
        fields: { FOOD_NM_KR: "월넛 아이스크림" },
      },
      { absent: [{ code: "D219-711000000-0400", name: "아이스크림_월넛" }] },
    ],
  },
  {
    query: "베스킨라빈스",
    title: "베스킨라빈스 → '배'를 '베'로 쳐도 매장 메뉴가 나옴",
    status: "pass",
    issue: "규칙 문서 4절(상표 표기)",
    expect: [
      {
        codePattern: /^D219-711/,
        note: "배스킨라빈스 아이스크림",
        within: 1,
        fields: { MAKER_NM: "배스킨라빈스" },
      },
    ],
  },

  // ───────── 결정 대기: 정답이 정해지면 expect를 적고 status를 바꾼다 ─────────
  // 지금은 없다.
];

module.exports = { FOOD_SEARCH_CASES };
