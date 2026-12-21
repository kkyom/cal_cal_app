// 브랜드 이름 정하기(brand-overrides.js)의 단위 테스트. 표에 실제로 있는
// 줄(닥터유, 오양, 요플레, 롯데칠성음료 등)로 규칙을 확인한다.
// 표와 데이터의 대조(쓰이지 않는 줄, 순서)는 tool/food_dataset/check.js가 한다.
const { describe, it } = require("node:test");
const assert = require("node:assert/strict");

const {
  BRAND_KEYWORDS,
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

  it("덮어쓰는 줄은 닥터유와 더단백뿐이다", () => {
    // 덮어쓰는 줄을 더하면 지금 보이는 브랜드가 바뀐다. 바뀌는 행을 모두
    // 뽑아 확인을 받은 뒤에 이 목록을 고친다.
    assert.deepEqual(
      BRAND_KEYWORDS.filter((row) => row.override).map((row) => row.keyword),
      ["닥터유", "더단백"]
    );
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
  it("제조사와 식품코드를 보지 않고 이름에 걸리는 줄을 돌려준다", () => {
    assert.deepEqual(matchBrandKeyword("오양 찐만두"), {
      keyword: "오양",
      brand: "사조오양",
    });
    assert.deepEqual(matchBrandKeyword("닥터유 에너지바"), {
      keyword: "닥터유",
      brand: "오리온",
      override: true,
    });
    assert.equal(matchBrandKeyword("남양주 쫄 떡볶이"), null);
    assert.equal(matchBrandKeyword(""), null);
    assert.equal(matchBrandKeyword(undefined), null);
  });

  it("표의 줄마다 자기 키워드를 이름으로 넣으면 그 줄이 걸린다(가려지는 줄 없음)", () => {
    for (const row of BRAND_KEYWORDS) {
      assert.equal(matchBrandKeyword(row.keyword)?.keyword, row.keyword);
    }
  });
});
