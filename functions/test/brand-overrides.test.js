// 브랜드 이름 정하기(brand-overrides.js)의 단위 테스트. 표에 실제로 있는
// 줄(닥터유, 오양, 요플레, 롯데칠성음료 등)로 규칙을 확인한다.
// 표와 데이터의 대조(쓰이지 않는 줄, 순서)는 tool/food_dataset/check.js가 한다.
const { describe, it } = require("node:test");
const assert = require("node:assert/strict");

const {
  BRAND_KEYWORDS,
  exceptHits,
  matchBrandKeyword,
  plainMakerBrand,
  resolveBrand,
  brandDisplayNameOf,
  stripCorporateSuffix,
} = require("../brand-overrides");

/** 가공식품(P) 행의 브랜드. */
const brandOf = (foodName, makerNm, foodCode = "P101-000000000-0000") =>
  brandDisplayNameOf({ foodName, makerNm, foodCode });

describe("브랜드: 제조사 이름", () => {
  it("법인 표기만 떼고 보여 준다", () => {
    assert.equal(stripCorporateSuffix("(주)오뚜기"), "오뚜기");
    assert.equal(brandOf("진라면", "주식회사 오뚜기"), "오뚜기");
    assert.equal(brandOf("신라면", "㈜농심"), "농심");
  });

  it("공장·위탁 생산 업체처럼 보이는 이름은 숨긴다", () => {
    assert.equal(brandOf("어느 과자", "(주)오리온 제3익산공장"), "");
    assert.equal(brandOf("어느 음료", "㈜삼양패키징"), "");
    assert.equal(brandOf("어느 음료", "주식회사 서울에프엔비"), "");
  });

  it("제조사가 비었거나 값이 없다는 표시면 빈칸", () => {
    assert.equal(brandOf("어느 과자", ""), "");
    assert.equal(brandOf("어느 과자", "-"), "");
    assert.equal(brandOf("어느 과자", undefined), "");
  });

  it("예외 표에 있는 회사 이름은 공장 표시에 걸려도 보여 준다", () => {
    assert.equal(brandOf("칠성사이다", "롯데칠성음료(주)"), "롯데칠성음료");
    assert.equal(brandOf("코카콜라", "코카-콜라음료(주)"), "코카콜라음료");
    assert.equal(brandOf("양반김", "(주)동원에프앤비"), "동원F&B");
    // 표의 키는 공백만 떼고 찾는다.
    assert.equal(brandOf("칠성사이다", " 롯데칠성음료 (주) "), "롯데칠성음료");
  });

  it("예외 표로 살린 이름은 source가 maker-rescued다(대표 행 고르기에서 뺀다)", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "칠성사이다",
        makerNm: "롯데칠성음료(주)",
        foodCode: "P109-401040100-0445",
      }),
      { brand: "롯데칠성음료", source: "maker-rescued" }
    );
    // 예외 표 없이도 보이는 이름은 maker다.
    assert.equal(
      resolveBrand({ foodName: "진라면", makerNm: "(주)오뚜기" }).source,
      "maker"
    );
  });

  it("예외 표로 살린 회사의 상품은 재료 이름이 채우는 키워드에 걸려도 그 회사다", () => {
    // "상하치즈"는 매일유업을 채우는 키워드다. 제조사에서 브랜드가 나오면
    // 키워드까지 가지 않는다.
    assert.deepEqual(
      resolveBrand({
        foodName: "상하치즈 담은 닭주물럭",
        makerNm: "(주)케이지에프앤비",
        foodCode: "P117-501050100-3077",
      }),
      { brand: "케이지에프앤비", source: "maker-rescued" }
    );
  });

  it("예외 표에 있는 회사라도 공장 행은 숨긴다", () => {
    assert.equal(brandOf("어느 음료", "롯데칠성음료㈜군산공장"), "");
    assert.equal(brandOf("어느 김", "(주)동원에프앤비 진천2공장"), "");
  });

  it("객체가 물려받은 속성 이름인 제조사는 예외 표에 걸리지 않는다", () => {
    assert.equal(brandOf("어느 과자", "constructor"), "constructor");
    assert.equal(brandOf("어느 과자", "toString"), "toString");
  });
});

describe("브랜드: 채우는 키워드", () => {
  it("제조사로 브랜드를 못 정한 가공식품 행을 채운다", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "오양 찐만두",
        makerNm: "(주)사조오양 임실공장",
        foodCode: "P123-302030100-2105",
      }),
      { brand: "사조오양", source: "fill-keyword", keyword: "오양" }
    );
    // 제조사 칸이 빈 행도 채운다.
    assert.equal(brandOf("오뚜기알뜰당면", ""), "오뚜기");
  });

  it("제조사에서 브랜드가 나오면 키워드가 걸려도 바꾸지 않는다", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "The미식 백미밥",
        makerNm: "㈜에이치에스푸드",
        foodCode: "P123-201020300-0157",
      }),
      { brand: "에이치에스푸드", source: "maker" }
    );
  });

  it("원재료·음식 행과 식품코드가 없는 행은 채우지 않는다", () => {
    const name = "도토리, 가루, 종가시도토리";
    assert.equal(brandOf(name, "", "R105-002020006-0000"), "");
    assert.equal(brandOf("종가 김치찌개", "", "D101-000000000-0001"), "");
    assert.equal(
      brandDisplayNameOf({ foodName: "종가 봄동겉절이", makerNm: "" }),
      ""
    );
    assert.equal(brandOf("종가 봄동겉절이", "(주)이킴 삼승공장"), "대상");
  });

  it("걸리는 줄이 없으면 빈칸이고 source는 none", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "남양주 쫄 떡볶이",
        makerNm: "다올에프앤비(주)",
        foodCode: "P123-217020300-0412",
      }),
      { brand: "", source: "none" }
    );
  });
});

describe("브랜드: 키워드는 낱말 첫머리에서 시작해야 걸린다", () => {
  const factory = "어느식품 제2공장";

  it("낱말 첫머리면 걸린다(뒤에 다른 글자가 붙어도 된다)", () => {
    assert.equal(brandOf("오양 찐만두", factory), "사조오양");
    assert.equal(brandOf("오양맛살E", factory), "사조오양");
    assert.equal(brandOf("빙그레 아카페라 사이즈업 돌체라떼", factory), "빙그레");
  });

  it("낱말 가운데서 시작하는 일치는 걸리지 않는다", () => {
    assert.equal(brandOf("짜먹는 카카오양갱", factory), "");
    assert.equal(brandOf("디마떼오 양송이 피자", factory), "");
    assert.equal(brandOf("짜요짜요플레인", factory), "");
    assert.equal(brandOf("코요 플레인 코코넛 요거트", factory), "");
  });

  it("낱말 첫머리에서 시작해도 다음 낱말로 넘어가는 일치는 걸리지 않는다", () => {
    // 데이터에 "오!양파 뻥이요"가 있다.
    assert.equal(brandOf("오!양파 뻥이요", factory), "");
    assert.equal(brandOf("고구마 오 양파칩", factory), "");
    assert.equal(brandOf("첫 맛집 떡볶이", factory), "");
    assert.equal(brandOf("하 림", factory), "");
  });

  it("공백 말고 괄호·쉼표 같은 특수문자도 낱말을 나눈다", () => {
    assert.equal(brandOf("모둠(오양)어묵", factory), "사조오양");
    assert.equal(brandOf("어묵,오양", factory), "사조오양");
    assert.equal(brandOf("서울우유)트리플치즈베이글", factory), "서울우유");
  });

  it("대소문자는 가리지 않는다", () => {
    assert.equal(brandOf("the미식 장인라면", factory), "하림");
    assert.equal(brandOf("THE미식 장인라면", factory), "하림");
  });

  it("표에 띄어 적은 자리는 이름에서 붙여 써도 띄어 써도 걸린다", () => {
    // 표의 줄: "The 미식", "맛있는 두유GT", "아몬드 브리즈", "존쿡 델리미트"
    assert.equal(brandOf("The미식 장인라면", factory), "하림");
    assert.equal(brandOf("THE 미식 밀키트 어묵", factory), "하림");
    assert.equal(brandOf("맛있는두유GT 달콤한맛", "우일음료"), "남양유업");
    assert.equal(brandOf("맛있는 두유GT 검은콩깨", "우일음료"), "남양유업");
    assert.equal(brandOf("아몬드 브리즈 언스위트", factory), "매일유업");
    assert.equal(brandOf("존쿡 델리미트 쇼유 차슈", factory), "에쓰푸드");
    // 띄어 적지 않은 자리에서 갈리면 걸리지 않는다.
    assert.equal(brandOf("맛있 는두유GT", "우일음료"), "");
    assert.equal(brandOf("아 몬드브리즈", factory), "");
  });
});

describe("브랜드: 덮어쓰는 키워드(override)", () => {
  it("닥터유는 제조사 이름이 보여도 오리온", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "닥터유 프로 단백질 파우더 곡물",
        makerNm: "(주)바이오셀",
        foodCode: "P110-500050000-0381",
      }),
      { brand: "오리온", source: "override-keyword", keyword: "닥터유" }
    );
    assert.equal(brandOf("닥터유드링크단백질초코맛", "㈜삼양패키징"), "오리온");
  });

  it("닥터유는 이름 어디에 있어도, 식품코드가 없어도 걸린다(예전 동작 그대로)", () => {
    // 채우는 줄과 달리 낱말 첫머리를 보지 않는다.
    assert.equal(brandOf("오리온닥터유 에너지바", "(주)바이오셀"), "오리온");
    assert.equal(brandOf("고단백닥터유바", "어느식품 제2공장"), "오리온");
    assert.equal(brandOf("닥터 유 에너지바", "(주)바이오셀"), "오리온");
    assert.equal(
      brandDisplayNameOf({ foodName: "닥터유 에너지바", makerNm: "" }),
      "오리온"
    );
  });

  it("더단백은 위탁 회사 이름이 보여도 빙그레", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "더단백드링크 초코",
        makerNm: "(주)자연과사람들",
        foodCode: "P119-204020400-0894",
      }),
      { brand: "빙그레", source: "override-keyword", keyword: "더단백" }
    );
    assert.equal(brandOf("더단백 크런치바 초코", "(주)삼아인터내셔날"), "빙그레");
    assert.equal(brandOf("더단백 워터 프로틴 청사과", "㈜삼양패키징"), "빙그레");
  });

  it("where: leading 줄은 이름이 그 상표로 시작할 때만 걸린다", () => {
    // 다른 회사가 이름 중간에 쓰는 "더단백"은 그대로 둔다.
    assert.equal(brandOf("tft 더단백 파우더 초코", "(주)희망그린식품"), "희망그린식품");
    assert.equal(brandOf("끌레도르 더단백바 카라멜", "(주)동양아이스"), "동양아이스");
    assert.equal(brandOf("혜성더단백한마카로니", "주식회사 혜성제과"), "혜성제과");
    // 맨 앞이어도 낱말을 넘어 걸리지는 않는다.
    assert.equal(brandOf("더 단백질 미숫가루", "삼진"), "삼진");
    assert.equal(brandOf("더:단백 팝칩 군옥수수맛", "(주)제이앤이 아산공장"), "");
  });

  it("식품 종류를 가리지 않고 덮어쓰는 줄은 정해 둔 것뿐이다", () => {
    // 덮어쓰는 줄을 더하면 지금 보이는 브랜드가 바뀐다. 바뀌는 행을 모두
    // 뽑아 확인을 받은 뒤에 이 목록을 고친다. 나머지 덮어쓰는 줄은 음료
    // 안으로 가둔다(scope: "drinks").
    assert.deepEqual(
      BRAND_KEYWORDS.filter((row) => row.override && !row.scope).map(
        (row) => row.keyword
      ),
      [
        "닥터유",
        "더단백",
        "youus",
        "유어스",
        "heyroo",
        "헤이루",
        "delaffe",
        "델라페",
        "7-SELECT",
        "세븐셀렉트",
        "PBICK",
        "피빅",
        "노브랜드",
        "no brand",
        "피코크",
        "온리프라이스",
        "only price",
        "커클랜드",
        "kirkland",
        "랩노쉬",
        "닥터랩노쉬",
        "스타벅스",
        "starbucks",
        "얼티브",
        "altive",
        "셀렉스",
        "하이뮨",
        "득템",
      ]
    );
  });
});

describe("브랜드: 사용자가 정한 브랜드(basis: user)", () => {
  const drink = "P109-201020000-2591";
  const snack = "P101-106000100-0001";

  it("편의점 자체 상표는 만든 회사 이름이 보여도 그 상표로 보인다", () => {
    assert.equal(brandOf("유어스 틈새라면 왕컵", "(주)팔도", "P108-003000400-0869"), "유어스");
    assert.equal(brandOf("YOUUS왕새우칩", "미찌푸드 주식회사", snack), "유어스");
    assert.equal(brandOf("HEYROO커피우유", "매일유업(주)", "P119-204020400-0015"), "HEYROO");
    assert.equal(brandOf("헤이루 떡볶이 매운맛", "(주)에스디푸드", "P123-217020300-0500"), "HEYROO");
    assert.equal(brandOf("delaffe 아샷추", "농업회사법인(주)동서웰빙", drink), "delaffe");
    assert.equal(brandOf("델라페 헤이즐넛향", "(주)쟈뎅", drink), "delaffe");
    assert.equal(brandOf("7-SELECT 밀크초코", "(주)빙그레", "P119-204020400-0001"), "7-SELECT");
    assert.equal(brandOf("세븐셀렉트 한입김치만두", "(주)사조오양 임실공장", "P123-302030100-0001"), "7-SELECT");
    // 이름 맨 앞이 아니어도 낱말 첫머리면 걸린다.
    assert.equal(brandOf("N 유어스 먹태쌀칩 청양마요맛", "상일제과주식회사", snack), "유어스");
  });

  it("CU의 새 자체 상표 PBICK도 그 상표로 보인다", () => {
    assert.equal(brandOf("PBICK 우유", "남양유업 주식회사 천안신공장", "P119-101010100-0164"), "PBICK");
    assert.equal(brandOf("PBICK(피빅)참치김밥", "(주)비지에프푸드제주", "P123-203020200-3779"), "PBICK");
    assert.equal(brandOf("피빅 쿠스쿠스샐러드", "(주)엠디에스코리아 3공장", "P123-226020200-1714"), "PBICK");
    // 낱말 첫머리가 아니면 걸리지 않는다.
    assert.equal(brandOf("유피 빅 와플 샌드위치 모양 젤리", "PT YUPI INDO JELLY GUM", snack), "PT YUPI INDO JELLY GUM");
    assert.equal(brandOf("크리스피빅도그", "리코푸드서비스(주)", snack), "리코푸드서비스");
  });

  it("CU 득템은 이름 어디에 있어도 HEYROO, 이름에 PBICK이 있으면 PBICK", () => {
    assert.equal(brandOf("라면득템", "삼양식품(주)원주공장", "P108-003000400-0422"), "HEYROO");
    assert.equal(brandOf("김득템", "만전식품(주)", "P120-401040000-0264"), "HEYROO");
    assert.equal(brandOf("득템!피자고구마", "(주)조흥", "P101-415000400-0770"), "HEYROO");
    assert.equal(
      brandOf("감자칩 득템 오리지널", "KILANG MAKANAN MAMEE SDN.BHD", "P101-104000100-1210"),
      "HEYROO"
    );
    assert.equal(brandOf("HEYROO두부득템", "에스앤푸드주식회사", "P106-001000100-0342"), "HEYROO");
    assert.equal(brandOf("PBICK 불닭먹태구이 득템", "선홍수산식품", "P120-301030100-0348"), "PBICK");
    // 득템 줄은 덮어쓰는 줄의 맨 아래다. 이름에 다른 상표가 있으면 그 상표가
    // 먼저다(데이터에는 없는 이름).
    assert.equal(brandOf("노브랜드 핫바득템", "(주)팜덕", "P117-201020100-0001"), "노브랜드");
  });

  it("이름 어디에 있어도 걸리는 줄은 닥터유와 득템뿐이다", () => {
    assert.deepEqual(
      BRAND_KEYWORDS.filter((row) => row.where === "anywhere").map((row) => row.keyword),
      ["닥터유", "득템"]
    );
  });

  it("마트 자체 상표는 만든 회사 이름이 보여도 그 상표로 보인다", () => {
    assert.equal(brandOf("노브랜드 스테비아 믹스커피", "남양유업주식회사", drink), "노브랜드");
    assert.equal(brandOf("No Brand 부대찌개", "(주)신세계푸드 음성공장", "P123-208020400-0138"), "노브랜드");
    assert.equal(brandOf("피코크 두부면", "㈜해청정", "P116-703070300-0851"), "피코크");
    assert.equal(brandOf("피코크호떡", "", "P101-417000400-0050"), "피코크");
    assert.equal(brandOf("온리프라이스바나나콘", "(주)에스디씨", snack), "온리프라이스");
    assert.equal(brandOf("OnlyPrice찰진소면", "대양제면", "P108-001000300-0004"), "온리프라이스");
    assert.equal(brandOf("ONLY price 참기름", "(주)참고을 지평선공장", "P107-105010500-0007"), "온리프라이스");
  });

  it("커클랜드는 제조사 칸이 해외 공장이어도 커클랜드로 보인다", () => {
    assert.equal(
      brandOf("커클랜드 시그니춰 베이컨   (#770070)", "SWIFT PORK COMPANY", "P117-300030000-0142"),
      "커클랜드"
    );
    assert.equal(brandOf("커클랜드시그니춰포도주스", "", "P109-302030200-1896"), "커클랜드");
    assert.equal(brandOf("Kirkland Signature 믹스넛", "COSTCO WHOLESALE", "P116-302030200-0001"), "커클랜드");
  });

  it("이름에 다른 상표가 같이 있어도 편의점 상표가 먼저다", () => {
    assert.equal(brandOf("youus 자연은 토마토", "웅진식품(주)", drink), "유어스");
    assert.equal(brandOf("youus 초록매실", "우일음료", drink), "유어스");
  });

  it("랩노쉬와 스타벅스는 회사가 아니라 상표 이름으로 보인다", () => {
    assert.equal(brandOf("랩노쉬 프로틴 드링크 바나나", "(주)삼양패키징 광혜원공장", drink), "랩노쉬");
    assert.equal(brandOf("랩노쉬 저당 웨하스 초코딸기", "(주)삼아인터내셔날", snack), "랩노쉬");
    assert.equal(brandOf("닥터랩노쉬 비타민 구미", "코스맥스엔비티(주)", snack), "랩노쉬");
    assert.equal(brandOf("스타벅스더블샷아메리카노", "동서식품(주)", drink), "스타벅스");
    assert.equal(brandOf("스타벅스콜드브루커피", "서울우유협동조합", drink), "스타벅스");
    // 식품 종류와 수입 여부를 가리지 않는다.
    assert.equal(brandOf("스타벅스 카페라테 (7kg)", "NESTLE UK LTD", drink), "스타벅스");
    assert.equal(brandOf("스타벅스 너티 쿠키", "(주)금촌베이커리", snack), "스타벅스");
    // 이름이 영문으로 적힌 행도 같다.
    assert.equal(brandOf("STARBUCKS 카페 라떼", "서울우유협동조합", drink), "스타벅스");
    assert.equal(brandOf("Starbucks Select 카페 라떼", "(주)삼양패키징 광혜원공장", drink), "스타벅스");
  });

  it("얼티브는 씨제이제일제당, 하늘보리는 웅진식품", () => {
    assert.equal(brandOf("식물성 얼티브 바나나", "(주)자연과사람들", drink), "씨제이제일제당");
    assert.equal(brandOf("얼티브 모나카 밤맛 저당", "(주)서주", "P102-301030000-0510"), "씨제이제일제당");
    assert.equal(brandOf("Altive Protein 바나나맛", "(주)자연과사람들", drink), "씨제이제일제당");
    // 낱말 중간에 든 글자는 상표가 아니다.
    assert.equal(brandOf("솔티브 정 Saltive Tab", "주식회사 뉴밀", drink), "뉴밀");
    assert.equal(brandOf("WOONGJIN 하늘보리", "(주)상일", drink), "웅진식품");
    assert.equal(brandOf("하늘보리", "(주)삼양패키징 광혜원공장", drink), "웅진식품");
  });

  it("셀렉스와 하이뮨은 음료가 아닌 행도 상표 회사로 덮는다", () => {
    assert.equal(brandOf("셀렉스 프로핏 레몬", "노비스바이오(주)", "P109-802080200-1530"), "매일유업");
    assert.equal(brandOf("셀렉스 프로틴 너츠바", "(주)힘내고", snack), "매일유업");
    assert.equal(brandOf("하이뮨 포뮬러", "서강유업(주)", "P124-200020000-0687"), "일동후디스");
    assert.equal(brandOf("하이뮨 액티브 프로틴 바 너티초코", "(주)삼아인터내셔날", snack), "일동후디스");
    // 같은 글자로 시작하는 수입 주류는 except로 뺀다.
    assert.equal(
      brandOf("셀렉스티알 씬", "B&BBREWANDSPIRITS,SL", "P109-602060200-0033"),
      "B&BBREWANDSPIRITS,SL"
    );
  });

  it("썬키스트 음료는 지금 상표 회사인 광동제약으로 덮는다", () => {
    assert.equal(brandOf("썬키스트 피스타치오 오리지널", "주식회사 서울에프엔비", drink), "광동제약");
    assert.equal(brandOf("썬키스트 오렌지 소다", "오케이에프음료(주)", drink), "광동제약");
    assert.equal(brandOf("썬키스트 매실", "건강한사람들 주식회사 2사업장", drink), "광동제약");
    // 상표 사용권이 넘어가기 전에 해태에이치티비가 만든 행도 광동제약이다.
    assert.equal(brandOf("썬키스트레몬에이드", "해태에이치티비주식회사", drink), "광동제약");
    // 음료가 아닌 썬키스트는 덮지 않고 제조사 칸대로 둔다.
    assert.equal(brandOf("썬키스트 애사비 젤리", "광동헬스바이오", "P101-207000200-1243"), "광동헬스바이오");
    assert.equal(brandOf("썬키스트", "해태제과식품(주) 광주공장", "P101-203000200-0608"), "");
  });

  it("basis는 user만 쓰고, 덮어쓰는 줄에만 적는다", () => {
    for (const row of BRAND_KEYWORDS) {
      if (row.basis === undefined) continue;
      assert.equal(row.basis, "user", row.keyword);
      assert.equal(row.override, true, row.keyword);
    }
  });

  // basis: 'user' 줄은 check.js가 데이터 근거를 묻지 않는다. 사용자가 정하지
  // 않은 줄에 이 표시가 붙으면 여기서 걸리게 목록을 고정한다.
  it("basis: user 줄은 사용자가 정한 것뿐이다", () => {
    assert.deepEqual(
      BRAND_KEYWORDS.filter((row) => row.basis === "user").map((row) => row.keyword),
      [
        "youus",
        "유어스",
        "heyroo",
        "헤이루",
        "delaffe",
        "델라페",
        "7-SELECT",
        "세븐셀렉트",
        "PBICK",
        "피빅",
        "노브랜드",
        "no brand",
        "피코크",
        "온리프라이스",
        "only price",
        "커클랜드",
        "kirkland",
        "랩노쉬",
        "닥터랩노쉬",
        "스타벅스",
        "starbucks",
        "얼티브",
        "altive",
        "하늘보리",
        "썬키스트",
        "득템",
      ],
    );
  });
});

describe("브랜드: 음료만 덮어쓰는 줄(scope: drinks)", () => {
  const drink = "P109-201020000-2591";
  const dairy = "P119-204020400-0925";

  it("음료 행은 위탁 회사 이름이 보여도 상표 회사로 덮는다", () => {
    assert.deepEqual(
      resolveBrand({
        foodName: "조지아 오리지널",
        makerNm: "(주)자연과사람들",
        foodCode: drink,
      }),
      { brand: "코카콜라음료", source: "override-keyword", keyword: "조지아" }
    );
    assert.equal(brandOf("미닛메이드 오렌지", "튤립인터내셔널(주)", drink), "코카콜라음료");
    assert.equal(brandOf("칸타타스위트아메리카노", "(주)금강비앤에프", drink), "롯데칠성음료");
    assert.equal(brandOf("비타500", "주식회사 대웅생명과학", drink), "광동제약");
    // 표에 띄어 적은 "킨 사이다"는 붙여 쓴 이름에도 걸린다.
    assert.equal(brandOf("킨사이다", "해태에이치티비주식회사", drink), "코카콜라음료");
  });

  it("공장 이름이라 비던 음료 행도 채운다(유가공품 코드 포함)", () => {
    assert.equal(brandOf("조지아 오리지널", "동원시스템즈㈜ 횡성공장", drink), "코카콜라음료");
    assert.equal(brandOf("초코에몽 (TP)", "남양유업(주) 경주공장", dairy), "남양유업");
  });

  it("음료가 아닌 행은 덮지 않는다(협업 상품은 만든 회사가 맞다)", () => {
    assert.equal(
      brandOf("조지아 레드파프리카 스파이스", "GFCKULALLC", "P113-000000000-0001"),
      "GFCKULALLC"
    );
    assert.equal(brandOf("비타500 젤리", "(주)어느제과", "P101-000000000-0001"), "어느제과");
    // 식품코드가 없으면 범위 안인지 알 수 없으므로 덮지 않는다.
    assert.equal(
      brandDisplayNameOf({ foodName: "조지아 오리지널", makerNm: "(주)자연과사람들" }),
      "자연과사람들"
    );
  });

  it("같은 상표의 채우는 줄이 있으면 음료 밖에서는 빈칸만 채운다", () => {
    const iceCream = "P102-103010300-0001";
    assert.equal(brandOf("상하목장 콩물두유 서리태", "주식회사 연두", "P109-500050200-0668"), "매일유업");
    // 아이스크림 행: 보이는 이름은 그대로, 빈칸만 채운다.
    assert.equal(brandOf("상하목장 아이스크림 밀크", "(주)어느빙과", iceCream), "어느빙과");
    assert.deepEqual(
      resolveBrand({
        foodName: "상하목장 아이스크림 밀크",
        makerNm: "어느식품 제2공장",
        foodCode: iceCream,
      }),
      { brand: "매일유업", source: "fill-keyword", keyword: "상하목장" }
    );
  });

  it("제조사 칸이 해외 회사인 수입 상품은 덮지 않는다", () => {
    assert.equal(
      brandOf("조지아 고호비 카페오레", "HOKKAIDOCOCACOLABOTTLINGCO.,LTD", drink),
      "HOKKAIDOCOCACOLABOTTLING"
    );
    assert.equal(
      brandOf("델몬트 파인애플-오렌지 쥬스", "DEL MONTE PHILIPPINES INC", drink),
      "DEL MONTE PHILIPPINES"
    );
    // 제조사 칸이 비었으면 수입인지 알 수 없다. 채운다.
    assert.equal(brandOf("델몬트푸룬주스", "", drink), "롯데칠성음료");
    // 표 점검용 함수도 같은 조건을 본다.
    assert.equal(
      matchBrandKeyword("환타오렌지향", drink, "COCA-COLAICHIMLIGIUZBEKISTONLTD"),
      null
    );
  });

  it("제조사 칸에 회사가 여럿 적힌 행도 상표 회사 하나로 덮는다", () => {
    assert.equal(
      brandOf("과일촌 아침에 포도블루베리", "퓨어플러스(주)/해태에이치티비주식회사", drink),
      "해태에이치티비"
    );
  });

  it("except에 적은 말이 걸리면 그 줄을 쓰지 않는다", () => {
    // 조지아산 주스. 제조사 칸이 비어 있어 수입 조건으로는 못 거른다.
    assert.equal(brandOf("조지아스내추럴석류주스", "", drink), "");
    assert.equal(brandOf("조지아 블렌드", "(주)에이엠씨", drink), "에이엠씨");
    assert.equal(brandOf("조지아블렌드", "(주)에이엠씨", drink), "에이엠씨");
    // 빼려는 상품만 뺀다. 붙여 쓴 "조지아스위트…"는 "조지아스 내추럴"에
    // 걸리지 않는다.
    assert.equal(brandOf("조지아 스위트 블랙", "해태에이치티비주식회사", drink), "코카콜라음료");
    assert.equal(
      brandOf("조지아스위트아메리카노", "해태에이치티비주식회사", drink),
      "코카콜라음료"
    );
    assert.deepEqual(exceptHits("조지아스내추럴석류주스", drink, ""), [
      { keyword: "조지아", word: "조지아스 내추럴" },
    ]);
    assert.deepEqual(exceptHits("조지아스위트아메리카노", drink, ""), []);
    // 줄의 범위 밖이면 except가 한 일이 아니다.
    assert.deepEqual(exceptHits("조지아스내추럴석류주스", "P101-000000000-0001", ""), []);
  });

});

describe("브랜드: 대표 행 고르기용 이름(plainMakerBrand)", () => {
  it("브랜드 표를 쓰지 않고 제조사 이름만 본다", () => {
    assert.equal(plainMakerBrand("(주)자연과사람들"), "자연과사람들");
    // 예외 표로 살린 회사 이름도, 공장 이름도 치지 않는다.
    assert.equal(plainMakerBrand("롯데칠성음료(주)"), "");
    assert.equal(plainMakerBrand("(주)빙그레김해공장"), "");
    assert.equal(plainMakerBrand(""), "");
    assert.equal(plainMakerBrand(undefined), "");
  });
});

describe("브랜드: matchBrandKeyword(표 점검용)", () => {
  it("이름에 걸리는 줄을 돌려준다(제조사로 브랜드를 정하지 않는다)", () => {
    assert.deepEqual(matchBrandKeyword("오양 찐만두"), {
      keyword: "오양",
      brand: "사조오양",
    });
    assert.deepEqual(matchBrandKeyword("닥터유 에너지바"), {
      keyword: "닥터유",
      brand: "오리온",
      override: true,
    });
    // 범위(scope)가 있는 줄은 식품코드가 그 범위일 때만 걸린다.
    assert.deepEqual(matchBrandKeyword("환타 오렌지", "P109-401040100-1175"), {
      keyword: "환타",
      brand: "코카콜라음료",
      override: true,
    });
    assert.equal(matchBrandKeyword("환타 오렌지"), null);
    assert.equal(matchBrandKeyword("환타 젤리", "P101-000000000-0001"), null);
    assert.equal(matchBrandKeyword("남양주 쫄 떡볶이"), null);
    assert.equal(matchBrandKeyword(""), null);
    assert.equal(matchBrandKeyword(undefined), null);
  });

  it("표의 줄마다 자기 키워드를 이름으로 넣으면 그 줄이 걸린다(가려지는 줄 없음)", () => {
    for (const row of BRAND_KEYWORDS) {
      // 줄의 범위에 드는 식품코드로 본다. 같은 상표의 덮어쓰는 줄과 채우는
      // 줄은 범위가 달라 서로 가리지 않는다("셀렉스").
      const code =
        row.scope === "drinks" ? "P109-000000000-0000" : "P101-000000000-0000";
      const hit = matchBrandKeyword(row.keyword, code);
      assert.equal(hit?.keyword, row.keyword);
      assert.equal(Boolean(hit?.override), Boolean(row.override), row.keyword);
    }
  });
});
