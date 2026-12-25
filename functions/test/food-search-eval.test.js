// 음식 검색 평가 세트. 표는 food-search-cases.js, 판정은 food-search-judge.js.
// 실제 데이터 파일(data/foods.bin.gz)로 검색을 돌린다. Node 내장 node:test로
// 돈다(npm test).
const { describe, it, before } = require("node:test");
const assert = require("node:assert/strict");

const dataset = require("../food-dataset");
const {
  MAX_RESULT_ITEMS,
  brandWordPattern,
  splitLeadingModifier,
  searchFoodForClient,
} = require("../food-search");
const { BRAND_VARIANT_GROUPS } = require("../query-variants");
const { FOOD_SEARCH_CASES } = require("./food-search-cases");
const {
  rowsOfCase,
  judgeCase,
  describeTop,
  caseShapeProblems,
} = require("./food-search-judge");

const casesOf = (status) =>
  FOOD_SEARCH_CASES.filter((testCase) => testCase.status === status);
const testName = (testCase) => `[${testCase.issue}] ${testCase.title}`;

before(() => {
  // 적재 시간 로그는 테스트 출력에서 뺀다.
  const log = console.log;
  console.log = () => {};
  try {
    dataset.loadDataset();
  } finally {
    console.log = log;
  }
});

describe("음식 검색 평가 세트: 판정 코드", () => {
  const items = [
    { FOOD_CD: "A-1", FOOD_NM_KR: "가", BRAND_DISPLAY: "" },
    { FOOD_CD: "B-2", FOOD_NM_KR: "나", BRAND_DISPLAY: "브랜드" },
    { FOOD_CD: "C-3", FOOD_NM_KR: "다" },
  ];
  const problems = (...expect) => judgeCase(items, { expect });
  const row = (code) => ({ code, name: "이름" });

  it("순위 범위 안이면 통과, 밖이거나 없으면 실패", () => {
    assert.deepEqual(problems({ ...row("B-2"), within: 2 }), []);
    assert.equal(problems({ ...row("B-2"), within: 1 }).length, 1);
    assert.equal(problems({ ...row("Z-9"), within: 20 }).length, 1);
  });

  it("anyOf는 하나만 범위 안이면 통과", () => {
    assert.deepEqual(
      problems({ anyOf: [row("Z-9"), row("C-3")], within: 3 }),
      []
    );
    assert.equal(
      problems({ anyOf: [row("Z-9"), row("C-3")], within: 2 }).length,
      1
    );
  });

  it("codePattern은 식품코드 정규식으로 찾는다", () => {
    assert.deepEqual(problems({ codePattern: "^B-", within: 2 }), []);
    assert.equal(problems({ codePattern: "^B-", within: 1 }).length, 1);
  });

  it("absent는 결과에 있으면 실패", () => {
    assert.deepEqual(problems({ absent: [row("Z-9")] }), []);
    assert.equal(problems({ absent: [row("Z-9"), row("A-1")] }).length, 1);
  });

  it("fields는 값이 같아야 하고, notEmpty는 비어 있지 않아야 한다", () => {
    const brand = (want) => ({ BRAND_DISPLAY: want });
    assert.deepEqual(
      problems({ ...row("B-2"), within: 3, fields: brand("브랜드") }),
      []
    );
    assert.equal(
      problems({ ...row("B-2"), within: 3, fields: brand("다른") }).length,
      1
    );
    const notEmpty = brand({ notEmpty: true });
    assert.deepEqual(
      problems({ ...row("B-2"), within: 3, fields: notEmpty }),
      []
    );
    // 빈 문자열과 필드 없음 둘 다 비어 있는 것으로 본다.
    assert.equal(
      problems({ ...row("A-1"), within: 3, fields: notEmpty }).length,
      1
    );
    assert.equal(
      problems({ ...row("C-3"), within: 3, fields: notEmpty }).length,
      1
    );
  });

  it("기대가 여럿이면 어긋난 것만 모은다", () => {
    assert.equal(
      problems(
        { ...row("A-1"), within: 1 },
        { ...row("B-2"), within: 1 },
        { absent: [row("C-3")] }
      ).length,
      2
    );
  });
});

describe("음식 검색 평가 세트: 표 점검", () => {
  it("표의 모양이 맞다", () => {
    assert.deepEqual(FOOD_SEARCH_CASES.flatMap(caseShapeProblems), []);
  });

  // 빈 anyOf는 늘 실패해 "나" 줄이 고쳐져도 알리지 못하고, 빈 absent는 늘
  // 통과해 아무것도 지키지 않는다.
  it("늘 실패하거나 늘 통과하는 기대는 표 점검에서 막는다", () => {
    const base = { query: "검색어", title: "제목", status: "fail" };
    const shape = (expectation) =>
      caseShapeProblems({ ...base, expect: [expectation] }).length;
    const row = { code: "A-1", name: "이름" };
    assert.equal(shape({ anyOf: [row], within: 3 }), 0);
    assert.equal(shape({ absent: [row] }), 0);
    assert.equal(shape({ anyOf: [], within: 3 }), 1);
    assert.equal(shape({ absent: [] }), 1);
    assert.equal(shape({ absent: [row], within: 3 }), 1);
    assert.equal(shape({ ...row }), 1);
  });

  it("같은 검색어·제목이 두 번 없다", () => {
    const keys = FOOD_SEARCH_CASES.map((c) => `${c.query} / ${c.title}`);
    const repeated = keys.filter((key, i) => keys.indexOf(key) !== i);
    assert.deepEqual(repeated, []);
  });

  // 오타나 데이터 갱신으로 식품코드가 바뀌면, "없어야 한다"는 기대는 늘
  // 통과하고 "나"는 늘 실패해서 아무도 모른 채 뜻을 잃는다.
  it("표의 식품코드와 이름이 데이터 파일과 같다", () => {
    const wanted = new Map();
    for (const row of FOOD_SEARCH_CASES.flatMap(rowsOfCase)) {
      wanted.set(row.code, row.name);
    }
    const { rowCount } = dataset.loadDataset();
    const found = new Map();
    for (let i = 0; i < rowCount; i++) {
      const code = dataset.foodCodeAt(i);
      if (wanted.has(code)) found.set(code, dataset.foodNameAt(i));
    }
    const problems = [];
    for (const [code, name] of wanted) {
      if (!found.has(code)) {
        problems.push(`${code}(${name})가 데이터에 없습니다`);
      } else if (found.get(code) !== name) {
        problems.push(
          `${code}는 표에 "${name}", 데이터에는 "${found.get(code)}"입니다`
        );
      }
    }
    assert.deepEqual(problems, []);
  });

  it("codePattern에 맞는 행이 데이터에 있다", () => {
    const patterns = FOOD_SEARCH_CASES.flatMap((c) => c.expect ?? [])
      .filter((expectation) => expectation.codePattern)
      .map((expectation) => expectation.codePattern);
    const unseen = new Map(patterns.map((p) => [p, new RegExp(p)]));
    const { rowCount } = dataset.loadDataset();
    for (let i = 0; i < rowCount && unseen.size > 0; i++) {
      const code = dataset.foodCodeAt(i);
      for (const [source, pattern] of unseen) {
        if (pattern.test(code)) unseen.delete(source);
      }
    }
    assert.deepEqual([...unseen.keys()], []);
  });

  it("within이 결과 수 상한을 넘지 않는다", () => {
    const tooDeep = FOOD_SEARCH_CASES.flatMap((c) => c.expect ?? [])
      .filter((expectation) => expectation.within > MAX_RESULT_ITEMS)
      .map((expectation) => expectation.within);
    assert.deepEqual(tooDeep, []);
  });
});

// 표의 기대는 다른 표기로 적힌 상품이 나오는지만 본다. 여기서는 목록 전체가
// 같은지 본다. 상표만 친 검색어와, 다른 말을 함께 친 검색어를 모두 본다.
describe("상표의 한글·영문 표기: 어느 표기로 쳐도 같은 결과", () => {
  const codesOf = (query) =>
    searchFoodForClient(query).map((item) => item.FOOD_CD);
  for (const group of BRAND_VARIANT_GROUPS) {
    it(group.join(" / "), () => {
      for (const rest of ["", " 치즈", " 초코우유"]) {
        const expected = codesOf(group[0] + rest);
        for (const word of group) {
          const spellings = [
            word,
            word.replace(/[^\p{L}\p{N}]/gu, ""),
            word.toUpperCase(),
            // iOS와 macOS가 한글을 자모로 풀어 보내는 경우
            word.normalize("NFD"),
          ];
          for (const spelling of spellings) {
            assert.deepEqual(codesOf(spelling + rest), expected, spelling + rest);
          }
        }
      }
    });
  }

  const hits = (word, text) => text.search(brandWordPattern(word)) >= 0;

  it("상표는 낱말 첫머리에서만 걸리고 낱말을 넘지 않는다", () => {
    assert.ok(hits("피빅", "피빅 쿠스쿠스샐러드"));
    assert.ok(hits("피빅", "PBICK(피빅)참치김밥"));
    assert.ok(!hits("피빅", "크리스피빅도그"));
    assert.ok(!hits("피빅", "커피_빅바나 카페 라떼"));
    assert.ok(!hits("피빅", "피 빅사이즈"));
    assert.ok(!hits("7-SELECT", "17 select"));
  });

  it("띄어 적은 자리는 붙여 써도 띄어 써도 걸린다", () => {
    for (const text of ["7-SELECT 커피", "7 select", "7select커피"]) {
      assert.ok(hits("7-SELECT", text), text);
    }
    for (const text of ["CHOICE L 소면", "CHOICEL아몬드시리얼"]) {
      assert.ok(hits("choice l", text), text);
    }
  });

  it("띄어 쓴 영문은 뒤에 영문이 이어지면 걸리지 않는다", () => {
    assert.ok(!hits("choice l", "choice latte"));
    assert.ok(!hits("you us", "you used"));
    // 붙여 쓴 것은 이어져도 걸린다.
    assert.ok(hits("real price", "REALPriceE우유식빵"));
  });
});

describe("검색어 맨 앞의 꾸미는 말 떼기", () => {
  const split = (query) => {
    const found = splitLeadingModifier(query);
    return found && [found.modifier, found.rest.trim()];
  };

  it("붙여 쓰든 띄어 쓰든 맨 앞의 말을 뗀다", () => {
    assert.deepEqual(split("제로콜라"), ["제로", "콜라"]);
    assert.deepEqual(split(" 제로 콜라"), ["제로", "콜라"]);
    assert.deepEqual(split("무설탕 딸기 사탕"), ["무설탕", "딸기 사탕"]);
    // iOS와 macOS가 한글을 자모로 풀어 보내는 경우
    assert.deepEqual(split("저당두유".normalize("NFD")), ["저당", "두유"]);
  });

  it("합쳐서 한 낱말인 말은 떼지 않는다", () => {
    for (const query of ["제로슈가", "제로 슈거", "제로칼로리", "제로슈가콜라"]) {
      assert.equal(split(query), null, query);
    }
  });

  it("바로 뒤 낱말이 한 글자이거나 나머지가 같은 말뿐이면 떼지 않는다", () => {
    for (const query of ["저당밥", "저당 밥", "저당빵 초코", "제로제로", "제로"]) {
      assert.equal(split(query), null, query);
    }
    assert.deepEqual(split("제로 - 콜라"), ["제로", "- 콜라"]);
  });

  it("맨 앞에 있지 않거나 표에 없는 말은 떼지 않는다", () => {
    for (const query of ["콜라제로", "고단백저당", "라이트콜라", "콜라", ""]) {
      assert.equal(split(query), null, query);
    }
  });
});

describe("음식 검색 평가 세트 가: 지켜야 하는 동작", () => {
  for (const testCase of casesOf("pass")) {
    it(testName(testCase), () => {
      const items = searchFoodForClient(testCase.query);
      const problems = judgeCase(items, testCase);
      assert.equal(
        problems.length,
        0,
        `"${testCase.query}" 검색 결과가 기대와 다릅니다.\n` +
          problems.map((p) => `  - ${p}`).join("\n") +
          `\n지금 결과:\n${describeTop(items)}`
      );
    });
  }
});

// 실패하는 동안은 통과로 치고, 기대가 모두 맞게 되면 실패시켜 표를 고치게
// 한다. node:test의 todo는 통과해도 알려 주지 않아 쓰지 않는다.
describe("음식 검색 평가 세트 나: 아직 못 고친 것(실패 예상)", () => {
  for (const testCase of casesOf("fail")) {
    it(testName(testCase), (t) => {
      const items = searchFoodForClient(testCase.query);
      const problems = judgeCase(items, testCase);
      assert.notEqual(
        problems.length,
        0,
        `"${testCase.query}"가 이제 기대대로 나옵니다(${testCase.title}).\n` +
          "functions/test/food-search-cases.js에서 이 줄의 status를 " +
          '"pass"로 바꾸고, docs/food-search-known-issues.md의 ' +
          `${testCase.issue}절 항목을 「고친 것」으로 옮기세요.`
      );
      t.diagnostic(`예상한 실패: ${problems.join(" / ")}`);
    });
  }
});

describe("음식 검색 평가 세트: 결정 대기", () => {
  for (const testCase of casesOf("pending")) {
    it(testName(testCase), { skip: `결정 대기: ${testCase.decide}` }, () => {});
  }
});
