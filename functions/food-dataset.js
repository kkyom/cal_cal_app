/**
 * 식약처 식품영양성분DB 전체를 함수 메모리에 올려 이름으로 찾는다.
 * 검색 경로에서 외부 API(data.go.kr) 호출을 없애기 위한 모듈.
 *
 * 데이터 파일(data/foods.json.gz)은 tool/food_dataset/dump.js가 만든다.
 * gzip을 풀면 한 줄에 JSON 값이 하나씩 들어 있다.
 *   1번째 줄: { formatVersion, rowCount, fields: [...], encodings: [...] }
 *   이후: fields 순서대로 열 하나씩.
 *     encodings[i] === "plain" → 한 줄: 행 순서대로 값 배열
 *     encodings[i] === "dict"  → 두 줄: 값 사전 배열, 행별 사전 번호 배열
 * 값 종류가 적은 열(영양 수치·기준량·제조사)을 사전으로 두는 이유는
 * 메모리다: 같은 문자열을 34만 번 올리는 대신 번호(4바이트)만 올린다.
 */
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const DATA_PATH = path.join(__dirname, "data", "foods.json.gz");
const SUPPORTED_FORMAT_VERSION = 2;
const NAME_FIELD = "FOOD_NM_KR";

/**
 * 특수문자·공백 제거 후 비교용 문자열.
 * 예: "하림 오!늘단백" → "하림오늘단백"
 */
function stripForMatch(s) {
  return String(s ?? "")
    .normalize("NFC")
    .toLowerCase()
    .replace(/[^\p{Script=Hangul}\p{Script=Latin}0-9]/gu, "");
}

let dataset = null;

/**
 * 첫 호출 때 한 번만 적재한다. 모듈 최상단에서 읽지 않는 이유: index.js의
 * 모든 함수(로그인·푸시 등)가 같은 파일을 공유하므로, 여기서 바로 읽으면
 * 검색과 무관한 함수의 콜드 스타트와 메모리까지 늘어난다.
 */
function loadDataset(overridePath) {
  if (dataset && (!overridePath || dataset.dataPath === overridePath)) {
    return dataset;
  }
  const dataPath = overridePath || DATA_PATH;

  const started = Date.now();
  const buf = zlib.gunzipSync(fs.readFileSync(dataPath));
  // 전체를 한 번에 파싱하지 않고 줄(=열) 단위로 파싱한다. 한꺼번에 하면
  // 원문 문자열과 파싱 결과가 동시에 메모리에 올라 최대치가 두 배가 된다.
  let pos = 0;
  const nextLine = () => {
    const end = buf.indexOf(10, pos);
    if (end < 0) throw new Error("식품 데이터 파일이 중간에 끊겼습니다.");
    const value = JSON.parse(buf.toString("utf8", pos, end));
    pos = end + 1;
    return value;
  };

  const header = nextLine();
  if (header.formatVersion !== SUPPORTED_FORMAT_VERSION) {
    throw new Error(
      `지원하지 않는 식품 데이터 형식: formatVersion=${header.formatVersion}`
    );
  }
  const { fields, encodings, rowCount } = header;
  const nameIndex = fields.indexOf(NAME_FIELD);
  if (nameIndex < 0 || encodings[nameIndex] !== "plain") {
    throw new Error("식품 데이터 파일에 이름 열이 없거나 형식이 다릅니다.");
  }

  const columns = fields.map((field, f) => {
    const column =
      encodings[f] === "dict"
        ? { dict: nextLine(), idx: Uint32Array.from(nextLine()) }
        : { values: nextLine() };
    if ((column.idx ?? column.values).length !== rowCount) {
      throw new Error(`식품 데이터 파일의 ${field} 열 길이가 행 수와 다릅니다.`);
    }
    return column;
  });

  // 검색마다 34만 건을 정규화하지 않도록 비교용 이름을 미리 만들어 둔다.
  const names = columns[nameIndex].values;
  const normNames = new Array(rowCount);
  for (let i = 0; i < rowCount; i++) {
    normNames[i] = stripForMatch(names[i]);
  }

  dataset = {
    dataPath,
    fields,
    columns,
    rowCount,
    normNames,
    generatedAt: header.generatedAt ?? null,
  };
  console.log("[timing] 식품 데이터 적재", {
    rowCount,
    generatedAt: dataset.generatedAt,
    elapsedMs: Date.now() - started,
    heapUsedMb: Math.round(process.memoryUsage().heapUsed / 1024 / 1024),
  });
  return dataset;
}

/** 열 단위 데이터에서 i번째 행을 API 응답과 같은 모양의 객체로 되살린다. */
function rowAt(ds, i) {
  const row = {};
  for (let f = 0; f < ds.fields.length; f++) {
    const column = ds.columns[f];
    const v = column.dict ? column.dict[column.idx[i]] : column.values[i];
    if (v != null) row[ds.fields[f]] = v;
  }
  return row;
}

/**
 * 이름에 query가 들어 있는 식품을 DB 등록순으로 모두 돌려준다.
 * 특수문자·공백·대소문자는 무시하고 비교한다("달걀_삶은것" ↔ "달걀 삶은것").
 *
 * 기존 API(FOOD_NM_KR 부분 문자열 검색, 앞 100건만 반환)를 대체하되 건수
 * 제한이 없다: 결과가 많은 검색어도 전체 일치 항목을 놓고 랭킹할 수 있다.
 */
function findFoodsByName(query) {
  const needle = stripForMatch(query);
  if (!needle) return [];
  const ds = loadDataset();
  const { normNames } = ds;
  const out = [];
  for (let i = 0; i < normNames.length; i++) {
    if (normNames[i].includes(needle)) out.push(rowAt(ds, i));
  }
  return out;
}

/** 테스트용: 다른 데이터 파일로 바꿔 끼우거나 적재 상태를 비운다. */
function _resetForTest(dataPath) {
  dataset = null;
  if (dataPath) loadDataset(dataPath);
}

module.exports = {
  stripForMatch,
  loadDataset,
  findFoodsByName,
  _resetForTest,
};
