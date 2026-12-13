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
const CODE_FIELD = "FOOD_CD";
const MAKER_FIELD = "MAKER_NM";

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
let loadError = null;

function readDataset(dataPath) {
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

  const columns = fields.map((field, f) => {
    if (encodings[f] !== "dict") {
      const values = nextLine();
      if (values.length !== rowCount) {
        throw new Error(`식품 데이터 파일의 ${field} 열 길이가 행 수와 다릅니다.`);
      }
      return { values };
    }
    const dict = nextLine();
    const rawIdx = nextLine();
    if (rawIdx.length !== rowCount) {
      throw new Error(`식품 데이터 파일의 ${field} 열 길이가 행 수와 다릅니다.`);
    }
    // Uint32Array는 범위 밖 값(-1, 0.5 등)을 오류 없이 다른 수로 바꿔
    // 담으므로, 옮겨 담기 전에 직접 검사한다.
    const idx = new Uint32Array(rowCount);
    for (let i = 0; i < rowCount; i++) {
      const n = rawIdx[i];
      if (!Number.isInteger(n) || n < 0 || n >= dict.length) {
        throw new Error(`식품 데이터 파일의 ${field} 열에 잘못된 사전 번호가 있습니다.`);
      }
      idx[i] = n;
    }
    return { dict, idx };
  });

  const plainColumn = (field) => {
    const column = columns[fields.indexOf(field)];
    if (!column || !column.values) {
      throw new Error(`식품 데이터 파일에 ${field} 열이 없거나 형식이 다릅니다.`);
    }
    return column.values;
  };
  const names = plainColumn(NAME_FIELD);
  const codes = plainColumn(CODE_FIELD);

  // 검색마다 34만 건을 정규화하지 않도록 비교용 이름을 미리 만들어 둔다.
  const normNames = new Array(rowCount);
  for (let i = 0; i < rowCount; i++) {
    normNames[i] = stripForMatch(names[i]);
  }

  // 제조사는 사전 항목마다 한 번만 정규화해 두고 번호로 찾는다.
  const makerColumn = columns[fields.indexOf(MAKER_FIELD)];
  let normMakerAt = () => "";
  if (makerColumn?.dict) {
    const normMakers = makerColumn.dict.map(stripForMatch);
    normMakerAt = (i) => normMakers[makerColumn.idx[i]];
  } else if (makerColumn) {
    normMakerAt = (i) => stripForMatch(makerColumn.values[i]);
  }

  const loaded = {
    dataPath,
    fields,
    columns,
    rowCount,
    names,
    codes,
    normNames,
    normMakerAt,
    generatedAt: header.generatedAt ?? null,
  };
  console.log("[timing] 식품 데이터 적재", {
    rowCount,
    generatedAt: loaded.generatedAt,
    elapsedMs: Date.now() - started,
    heapUsedMb: Math.round(process.memoryUsage().heapUsed / 1024 / 1024),
  });
  return loaded;
}

/**
 * 첫 호출 때 한 번만 적재한다. 모듈 최상단에서 읽지 않는 이유: index.js의
 * 모든 함수(로그인·푸시 등)가 같은 파일을 공유하므로, 여기서 바로 읽으면
 * 검색과 무관한 함수의 콜드 스타트와 메모리까지 늘어난다.
 *
 * 적재 실패도 기억해 둔다. 배포된 파일은 인스턴스가 사는 동안 바뀌지
 * 않으므로, 실패한 파일을 요청마다 다시 읽고 풀어 봐야 CPU만 쓴다.
 */
function loadDataset() {
  if (dataset) return dataset;
  if (loadError) throw loadError;
  try {
    dataset = readDataset(DATA_PATH);
  } catch (err) {
    loadError = err;
    throw err;
  }
  return dataset;
}

/** 열 단위 데이터에서 i번째 행을 API 응답과 같은 모양의 객체로 되살린다. */
function foodAt(i) {
  const ds = loadDataset();
  const row = {};
  for (let f = 0; f < ds.fields.length; f++) {
    const column = ds.columns[f];
    const v = column.dict ? column.dict[column.idx[i]] : column.values[i];
    if (v != null) row[ds.fields[f]] = v;
  }
  return row;
}

/**
 * 이름에 needles 중 하나라도 들어 있는 식품마다 visit(행 번호, 비교용 이름)을
 * DB 등록순으로 부른다. 특수문자·공백·대소문자는 무시하고 비교한다
 * ("달걀_삶은것" ↔ "달걀, 삶은것").
 *
 * 행 객체를 만들지 않고 번호만 넘기는 이유: "밥"처럼 흔한 검색어는 1만 건
 * 넘게 걸리는데, 실제로 응답에 쓰는 것은 상위 20건뿐이다. 순위를 번호로
 * 먼저 매기고 필요한 행만 foodAt으로 만든다.
 */
function forEachFoodNameMatch(needles, visit) {
  const wanted = [...new Set(needles.map(stripForMatch).filter(Boolean))];
  if (wanted.length === 0) return;
  const { normNames } = loadDataset();
  if (wanted.length === 1) {
    const only = wanted[0];
    for (let i = 0; i < normNames.length; i++) {
      if (normNames[i].includes(only)) visit(i, normNames[i]);
    }
    return;
  }
  for (let i = 0; i < normNames.length; i++) {
    const name = normNames[i];
    for (let w = 0; w < wanted.length; w++) {
      if (name.includes(wanted[w])) {
        visit(i, name);
        break;
      }
    }
  }
}

/**
 * 이름에 query가 들어 있는 식품의 행 객체를 DB 등록순으로 모두 돌려준다.
 * 결과가 적은 조회(원재료 표제어 찾기)에만 쓴다.
 */
function findFoodsByName(query) {
  const out = [];
  forEachFoodNameMatch([query], (i) => out.push(foodAt(i)));
  return out;
}

const foodNameAt = (i) => loadDataset().names[i];
const foodCodeAt = (i) => loadDataset().codes[i];
const normMakerAt = (i) => loadDataset().normMakerAt(i);

/** 테스트용: 다른 데이터 파일을 적재한다(없으면 적재 상태만 비운다). */
function _resetForTest(dataPath) {
  dataset = null;
  loadError = null;
  if (dataPath) dataset = readDataset(dataPath);
}

module.exports = {
  stripForMatch,
  loadDataset,
  forEachFoodNameMatch,
  findFoodsByName,
  foodAt,
  foodNameAt,
  foodCodeAt,
  normMakerAt,
  _resetForTest,
};
