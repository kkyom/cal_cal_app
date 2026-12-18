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
      // D402와 D702 중 무엇을 남길지는 결정 대기(2-1)라 어느 쪽이든 받는다.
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(부위 이름)",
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
    issue: "1-5 고침(표기)",
    expect: [
      { code: "D312-550000000-0002", name: "돈가스", within: 1 },
      { code: "P117-700080000-0143", name: "돈까스", within: 10 },
    ],
  },
  {
    query: "돈가스",
    title: "돈가스 → 돈까스와 같은 결과(음식 '돈가스' 1위, 상품 '돈까스' 10위 안)",
    status: "pass",
    issue: "1-5 고침(표기)",
    expect: [
      { code: "D312-550000000-0002", name: "돈가스", within: 1 },
      { code: "P117-700080000-0143", name: "돈까스", within: 10 },
    ],
  },
  {
    query: "치즈돈까스",
    title: "치즈돈까스 → 낱말 안의 표기도 바꿔 '치즈돈가스'를 찾음",
    status: "pass",
    issue: "1-5 고침(표기)",
    expect: [
      { code: "P117-100050200-F039-002", name: "치즈돈가스", within: 3 },
    ],
  },
  {
    query: "계란말이",
    title: "계란말이 → 음식 '달걀말이'가 3위 안",
    status: "pass",
    issue: "1-5 고침(표기)",
    expect: [{ code: "D109-416000000-0001", name: "달걀말이", within: 3 }],
  },
  {
    query: "짜장면",
    title: "짜장면 → 음식 '자장면'과 '짜장면'이 함께 5위 안",
    status: "pass",
    issue: "1-5 고침(표기)",
    expect: [
      { code: "D103-168000000-0001", name: "자장면", within: 5 },
      { code: "D403-197000000-0001", name: "짜장면", within: 5 },
    ],
  },
  {
    query: "김치찌게",
    title: "김치찌게 → 맞춤법이 틀려도 음식 '김치찌개'가 1위",
    status: "pass",
    issue: "1-5 고침(표기)",
    expect: [{ code: "D306-266000000-0001", name: "김치찌개", within: 1 }],
  },
  {
    query: "카페라테",
    title: "카페라테 → 음식 '카페라떼'가 1위",
    status: "pass",
    issue: "1-5 고침(표기)",
    expect: [{ code: "D420-762000000-0001", name: "카페라떼", within: 1 }],
  },

  // ───────── 나. 지금 실패하는 것: 아직 못 고친 문제 ─────────

  // 2-2. 브랜드가 비어 보이는 행
  {
    query: "오양",
    title: "오양 → 오양 찐만두에 브랜드가 보임",
    status: "fail",
    issue: "2-2",
    expect: [
      {
        code: "P123-302030100-2105",
        name: "오양 찐만두",
        within: 20,
        fields: { BRAND_DISPLAY: { notEmpty: true } },
      },
    ],
  },
  {
    query: "더단백드링크 바나나",
    title: "더단백드링크 바나나 → 브랜드가 보임",
    status: "fail",
    issue: "2-2",
    expect: [
      {
        // 값이 같은 두 행이 한 줄로 합쳐진다. 브랜드가 보이게 되면 대표 행이
        // 바뀔 수 있어 어느 쪽이든 받는다.
        anyOf: [
          { code: "P119-204020400-0527", name: "더단백드링크 바나나" },
          { code: "P119-204020400-0978", name: "더단백드링크 바나나" },
        ],
        within: 1,
        fields: { BRAND_DISPLAY: { notEmpty: true } },
      },
    ],
  },
  {
    query: "신당동",
    title: "신당동 → 辛당동 우리할매떡볶이에 브랜드(해태)가 보임",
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

  // 1-4. 붙여 쓴 검색어의 어순
  {
    query: "제로콜라",
    title: "제로콜라 → 코카·콜라 제로가 결과에 있음",
    status: "fail",
    issue: "1-4",
    expect: [{ anyOf: COKE_ZERO, within: 20 }],
  },
  {
    query: "제로사이다",
    title: "제로사이다 → 칠성사이다제로가 결과에 있음",
    status: "fail",
    issue: "1-4",
    expect: [
      {
        anyOf: [
          { code: "P109-401040100-1039", name: "칠성사이다제로" },
          { code: "P109-401040100-1040", name: "칠성사이다제로" },
          { code: "P109-401040100-2367", name: "칠성사이다제로" },
          { code: "P109-401040100-2815", name: "칠성사이다제로" },
        ],
        within: 20,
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

  // 3. 1개 무게 표 넓히기(무게 값은 정해지지 않아 "개" 표시만 본다)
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

  // ───────── 결정 대기: 정답이 정해지면 expect를 적고 status를 바꾼다 ─────────

  {
    query: "계란빵",
    title: "계란빵 → 값이 조금 다른 같은 이름 행(D402·D702)",
    status: "pending",
    issue: "2-1",
    decide: "이름·용량이 같고 영양값만 다른 행을 하나만 보일지, 어느 값을 쓸지",
    candidates: [
      { code: "D402-077000000-0001", name: "계란빵" },
      { code: "D702-077000000-0001", name: "계란빵" },
    ],
  },
  {
    query: "신라면",
    title: "신라면 → 값이 다른 신라면건면 두 줄",
    status: "pending",
    issue: "2-1",
    decide: "이름·브랜드·용량이 같고 영양값만 다른 행을 하나만 보일지, 어느 값을 쓸지",
    candidates: [
      { code: "P108-003000300-0159", name: "신라면건면" },
      { code: "P108-003000300-0160", name: "신라면건면" },
    ],
  },
];

module.exports = { FOOD_SEARCH_CASES };
