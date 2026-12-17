/**
 * 음식 검색 평가 세트의 판정 코드. 표는 food-search-cases.js에 있다.
 * 검색을 돌리지 않는다. 받은 결과 목록에 기대가 맞는지만 본다.
 */

const STATUSES = ["pass", "fail", "pending"];

/** 기대가 가리키는 행들(이름 대조용). codePattern은 행을 특정하지 않아 없다. */
function rowsOfExpectation(expectation) {
  if (expectation.code) return [expectation];
  return expectation.anyOf ?? expectation.absent ?? [];
}

/** 표의 한 줄이 가리키는 모든 행. */
function rowsOfCase(testCase) {
  return [
    ...(testCase.expect ?? []).flatMap(rowsOfExpectation),
    ...(testCase.candidates ?? []),
  ];
}

function describeRow(row) {
  return `${row.name}(${row.code})`;
}

function fieldProblems(item, rank, fields) {
  const problems = [];
  for (const [key, want] of Object.entries(fields ?? {})) {
    const actual = item[key];
    const shown = actual === undefined ? "없음" : JSON.stringify(actual);
    if (want && typeof want === "object" && want.notEmpty) {
      if (String(actual ?? "").trim() === "") {
        problems.push(`${rank}위 ${item.FOOD_CD}의 ${key}가 비어 있음`);
      }
    } else if (actual !== want) {
      problems.push(
        `${rank}위 ${item.FOOD_CD}의 ${key}가 ${shown}, 기대는 ${JSON.stringify(want)}`
      );
    }
  }
  return problems;
}

/** 기대 하나가 어긋난 점들. 맞으면 빈 배열. */
function expectationProblems(items, expectation) {
  if (expectation.absent) {
    return expectation.absent
      .map((row) => ({
        row,
        rank: items.findIndex((it) => it.FOOD_CD === row.code) + 1,
      }))
      .filter(({ rank }) => rank > 0)
      .map(({ row, rank }) => `${describeRow(row)}가 ${rank}위에 있음(없어야 함)`);
  }

  let matches;
  let wanted;
  if (expectation.codePattern) {
    const pattern = new RegExp(expectation.codePattern);
    matches = (item) => pattern.test(String(item.FOOD_CD ?? ""));
    wanted = `${expectation.note ?? "행"}(${expectation.codePattern})`;
  } else {
    const rows = rowsOfExpectation(expectation);
    const codes = new Set(rows.map((row) => row.code));
    matches = (item) => codes.has(item.FOOD_CD);
    wanted = rows.map(describeRow).join(" 또는 ");
  }

  const index = items.findIndex(matches);
  if (index < 0) {
    return [`${wanted}가 결과 ${items.length}개 안에 없음(기대: ${expectation.within}위 안)`];
  }
  const rank = index + 1;
  if (rank > expectation.within) {
    return [`${wanted}가 ${rank}위(기대: ${expectation.within}위 안)`];
  }
  return fieldProblems(items[index], rank, expectation.fields);
}

/** 표의 한 줄이 어긋난 점들. 모두 맞으면 빈 배열. */
function judgeCase(items, testCase) {
  return testCase.expect.flatMap((expectation) =>
    expectationProblems(items, expectation)
  );
}

/** 실패 메시지에 붙일 결과 앞부분. */
function describeTop(items, count = 8) {
  if (items.length === 0) return "  (결과 없음)";
  return items
    .slice(0, count)
    .map(
      (item, i) =>
        `  ${String(i + 1).padStart(2)}  ${item.FOOD_CD}  ${item.FOOD_NM_KR}` +
        (item.BRAND_DISPLAY ? `  [${item.BRAND_DISPLAY}]` : "")
    )
    .join("\n");
}

/** 표를 잘못 적은 곳(판정 전에 걸러야 하는 것). */
function caseShapeProblems(testCase) {
  const problems = [];
  const label = `"${testCase.query}" / ${testCase.title}`;
  if (typeof testCase.query !== "string" || !testCase.query.trim()) {
    problems.push(`${label}: query가 비었습니다`);
  }
  if (typeof testCase.title !== "string" || !testCase.title.trim()) {
    problems.push(`${label}: title이 비었습니다`);
  }
  if (!STATUSES.includes(testCase.status)) {
    problems.push(`${label}: status는 ${STATUSES.join("·")} 중 하나여야 합니다`);
  }
  if (testCase.status === "pending") {
    if (!testCase.decide) problems.push(`${label}: 결정 대기에는 decide를 적습니다`);
    if (testCase.expect) {
      problems.push(`${label}: 결정 대기에는 expect를 적지 않습니다`);
    }
    return problems;
  }
  if (!Array.isArray(testCase.expect) || testCase.expect.length === 0) {
    problems.push(`${label}: expect가 비었습니다`);
    return problems;
  }
  for (const expectation of testCase.expect) {
    const kinds = ["code", "anyOf", "codePattern", "absent"].filter(
      (kind) => expectation[kind] !== undefined
    );
    if (kinds.length !== 1) {
      problems.push(
        `${label}: 기대 하나에는 code·anyOf·codePattern·absent 중 하나만 적습니다`
      );
      continue;
    }
    for (const list of ["anyOf", "absent"]) {
      const rows = expectation[list];
      if (rows !== undefined && (!Array.isArray(rows) || rows.length === 0)) {
        problems.push(`${label}: ${list}가 비었습니다`);
      }
    }
    if (kinds[0] === "absent") {
      // absent에 붙인 within·fields는 판정에 쓰이지 않는다.
      if (expectation.within !== undefined || expectation.fields !== undefined) {
        problems.push(`${label}: absent에는 within·fields를 적지 않습니다`);
      }
      continue;
    }
    const { within } = expectation;
    if (!Number.isInteger(within) || within < 1) {
      problems.push(`${label}: within은 1 이상의 정수여야 합니다`);
    }
  }
  return problems;
}

module.exports = {
  rowsOfCase,
  judgeCase,
  describeTop,
  caseShapeProblems,
};
