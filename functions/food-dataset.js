/**
 * 식약처 식품영양성분DB 전체를 함수 메모리에 올려 이름으로 찾는다.
 * 검색 경로에서 외부 API(data.go.kr) 호출을 없애기 위한 모듈.
 *
 * 데이터 파일(data/foods.bin.gz)은 tool/food_dataset/dump.js가 만든다.
 * gzip을 풀면 머리말 한 줄과 그 뒤에 이어 붙인 구역들이 나온다.
 *   머리말(JSON 한 줄, 줄바꿈으로 끝남):
 *     { formatVersion, rowCount, fields, encodings, sizes, normNameBytes, ... }
 *   구역: fields 순서대로 열 하나씩, 맨 끝에 비교용 이름.
 *     encodings[i] === "text" → sizes[i] = [바이트 수]
 *       행 순서대로 값을 VALUE_SEPARATOR로 이은 UTF-8 글 한 덩어리
 *     encodings[i] === "dict" → sizes[i] = [사전 바이트 수, 번호 바이트 수]
 *       값 사전(JSON 배열) + 행별 사전 번호(1·2·4바이트 부호 없는 정수,
 *       리틀 엔디언. 폭은 번호 바이트 수 ÷ rowCount)
 *     비교용 이름 → normNameBytes
 *       stripForMatch를 거친 이름을 VALUE_SEPARATOR로 이은 글 한 덩어리.
 *       매장 메뉴에는 영양정보표의 이름이 덧붙기도 한다(store-menu-names.js matchNameOf)
 *
 * 이렇게 두는 이유는 인스턴스가 새로 뜰 때의 적재 시간이다. 512MB 함수의
 * CPU로는 34만 건을 JSON으로 파싱하고 이름을 하나씩 정규화하는 데 3초 넘게
 * 걸렸다. 글은 통째로 문자열 하나로, 번호는 바이트 그대로 옮기면 행마다 할
 * 일이 없어진다. 비교용 이름도 파일을 만들 때 미리 계산해 둔다.
 * 값 종류가 적은 열(영양 수치·기준량·제조사)을 사전으로 두는 이유는
 * 메모리다: 같은 문자열을 34만 번 올리는 대신 번호만 올린다.
 */
const fs = require("fs");
const os = require("os");
const path = require("path");
const zlib = require("zlib");
const { HANJA_READINGS } = require("./hanja-readings");

const DATA_PATH = path.join(__dirname, "data", "foods.bin.gz");
const FORMAT_VERSION = 3;
// 글 구역에서 값과 값 사이에 넣는 문자(NUL). 원본 이름에 줄바꿈·탭이 든
// 행이 있어 그런 문자는 쓸 수 없다. dump.js가 값에 NUL이 없음을 확인한다.
const VALUE_SEPARATOR = String.fromCharCode(0);
const NAME_FIELD = "FOOD_NM_KR";
const CODE_FIELD = "FOOD_CD";
const MAKER_FIELD = "MAKER_NM";

// 괄호 안에 한자만 덧붙인 것: "신(辛)라면", "미녀[美女]의", "약과(手作藥菓)".
// 읽기는 바로 앞에 한글로 이미 있다.
const HANJA_ANNOTATION = /[(（[]\s*\p{Script=Han}+\s*[)）\]]/gu;
// 한자 뒤에 한글 읽기를 괄호로 단 것: "오징어 愛(애)", "조청산자小(소)".
const HANJA_BEFORE_READING =
  /\p{Script=Han}+\s*(?=[(（]\s*\p{Script=Hangul}+\s*[)）])/gu;
const HAN_CHAR = /\p{Script=Han}/gu;
const HAS_HAN = /\p{Script=Han}/u;

/**
 * 괄호 안에 한자만 덧붙인 부분을 지운다. "신(辛)라면" → "신라면".
 * 화면에 보여 줄 이름(food-search.js cleanDisplayText)에도 쓴다.
 */
function stripHanjaAnnotations(s) {
  return String(s ?? "")
    .normalize("NFC")
    .replace(HANJA_ANNOTATION, "");
}

/**
 * 비교하기 전에 같은 읽기가 두 번 들어가지 않게 한자를 덜어 낸다.
 * 덧붙인 한자와, 뒤에 한글 읽기가 달린 한자를 지운다. 남은 한자는
 * stripForMatch가 한글 읽기로 바꾼다("辛당동" → "신당동").
 */
function removeRedundantHanja(s) {
  return stripHanjaAnnotations(s).replace(HANJA_BEFORE_READING, "");
}

/**
 * 특수문자·공백 제거 후 비교용 문자열. 한자는 한글 읽기로 바꾼다.
 * 예: "하림 오!늘단백" → "하림오늘단백", "辛당동 떡볶이" → "신당동떡볶이",
 *     "신(辛)라면" → "신라면"
 *
 * 데이터 파일의 비교용 이름도 이 함수로 만든다(dump.js). 규칙이나 한자
 * 읽기 표(hanja-readings.js)를 바꾸면 데이터 파일을 다시 만들어야 하고,
 * 안 만들면 check.js가 잡는다.
 */
function stripForMatch(s) {
  let text = String(s ?? "").normalize("NFC");
  // 한자가 든 이름은 0.2%뿐이라, 없으면 한자 처리를 건너뛴다(적재 때
  // 제조사 이름 수만 개를 이 함수로 정리한다).
  if (HAS_HAN.test(text)) {
    text = removeRedundantHanja(text).replace(
      HAN_CHAR,
      (han) => HANJA_READINGS[han] ?? ""
    );
  }
  return text
    .toLowerCase()
    .replace(/[^\p{Script=Hangul}\p{Script=Latin}0-9]/gu, "");
}

let dataset = null;
let loadError = null;

/**
 * 글 구역을 문자열 하나와 행별 시작 위치로 바꾼다. 행마다 문자열을 따로
 * 만들지 않고, 필요할 때 textAt으로 잘라 쓴다.
 */
function readTextColumn(bytes, rowCount, label) {
  const text = bytes.toString("utf8");
  const starts = new Uint32Array(rowCount + 1);
  let pos = 0;
  for (let i = 0; i < rowCount; i++) {
    if (pos > text.length) {
      throw new Error(`식품 데이터 파일의 ${label} 열 길이가 행 수와 다릅니다.`);
    }
    starts[i] = pos;
    const end = text.indexOf(VALUE_SEPARATOR, pos);
    pos = (end < 0 ? text.length : end) + 1;
  }
  if (pos !== text.length + 1) {
    throw new Error(`식품 데이터 파일의 ${label} 열 길이가 행 수와 다릅니다.`);
  }
  starts[rowCount] = pos;
  return { text, starts };
}

const textAt = (column, i) =>
  column.text.slice(column.starts[i], column.starts[i + 1] - 1);

/** 번호 구역을 형식 있는 배열로 옮기고, 번호가 사전 범위 안인지 확인한다. */
function readIndexColumn(bytes, rowCount, dictLength, label) {
  const width = bytes.length / rowCount;
  if (width !== 1 && width !== 2 && width !== 4) {
    throw new Error(`식품 데이터 파일의 ${label} 열 길이가 행 수와 다릅니다.`);
  }
  if (width > 1 && os.endianness() !== "LE") {
    throw new Error("식품 데이터 파일은 리틀 엔디언 환경에서만 읽을 수 있습니다.");
  }
  // 압축을 푼 버퍼(약 30MB)가 적재 뒤에 해제되도록 복사해 둔다.
  const copy = bytes.buffer.slice(
    bytes.byteOffset,
    bytes.byteOffset + bytes.length
  );
  const idx =
    width === 1
      ? new Uint8Array(copy)
      : width === 2
        ? new Uint16Array(copy)
        : new Uint32Array(copy);
  for (let i = 0; i < rowCount; i++) {
    if (idx[i] >= dictLength) {
      throw new Error(`식품 데이터 파일의 ${label} 열에 잘못된 사전 번호가 있습니다.`);
    }
  }
  return idx;
}

/**
 * 제조사는 사전 항목마다 한 번만 정규화해 두고 번호로 찾는다.
 * { normMakers: 사전 순서의 비교용 제조사(사전 열이 아니면 null), at: 행 번호로 찾기 }
 *
 * readDataset 안에서 만들지 않는 이유: 그 안의 함수들은 변수 묶음을 함께
 * 붙잡는다. 적재가 끝난 뒤에도 남는 이 함수가 거기서 만들어지면, 압축을
 * 푼 버퍼(약 30MB)까지 인스턴스가 사는 내내 해제되지 않는다.
 */
function makeNormMakers(column) {
  if (!column) return { normMakers: null, at: () => "" };
  if (column.dict) {
    const normMakers = column.dict.map(stripForMatch);
    const idx = column.idx;
    return { normMakers, at: (i) => normMakers[idx[i]] };
  }
  return { normMakers: null, at: (i) => stripForMatch(textAt(column, i)) };
}

function readDataset(dataPath) {
  const started = Date.now();
  const compressed = fs.readFileSync(dataPath);
  const readMs = Date.now() - started;
  const buf = zlib.gunzipSync(compressed);
  const gunzipMs = Date.now() - started - readMs;

  const headerEnd = buf.indexOf(10);
  if (headerEnd < 0) throw new Error("식품 데이터 파일에 머리말이 없습니다.");
  const header = JSON.parse(buf.toString("utf8", 0, headerEnd));
  if (header.formatVersion !== FORMAT_VERSION) {
    throw new Error(
      `지원하지 않는 식품 데이터 형식: formatVersion=${header.formatVersion}`
    );
  }
  const { fields, encodings, sizes, rowCount } = header;
  if (!Number.isInteger(rowCount) || rowCount <= 0) {
    throw new Error("식품 데이터 파일의 행 수가 올바르지 않습니다.");
  }

  let pos = headerEnd + 1;
  const take = (bytes) => {
    if (!Number.isInteger(bytes) || bytes < 0 || pos + bytes > buf.length) {
      throw new Error("식품 데이터 파일이 중간에 끊겼습니다.");
    }
    const section = buf.subarray(pos, pos + bytes);
    pos += bytes;
    return section;
  };

  const columns = fields.map((field, f) => {
    if (encodings[f] !== "dict") {
      return readTextColumn(take(sizes[f][0]), rowCount, field);
    }
    const dict = JSON.parse(take(sizes[f][0]).toString("utf8"));
    if (!Array.isArray(dict)) {
      throw new Error(`식품 데이터 파일의 ${field} 열 사전이 배열이 아닙니다.`);
    }
    const idx = readIndexColumn(take(sizes[f][1]), rowCount, dict.length, field);
    return { dict, idx };
  });
  const normNames = readTextColumn(
    take(header.normNameBytes),
    rowCount,
    "비교용 이름"
  );
  if (pos !== buf.length) {
    throw new Error("식품 데이터 파일 끝에 알 수 없는 내용이 있습니다.");
  }

  const textColumn = (field) => {
    const column = columns[fields.indexOf(field)];
    if (!column || typeof column.text !== "string") {
      throw new Error(`식품 데이터 파일에 ${field} 열이 없거나 형식이 다릅니다.`);
    }
    return column;
  };
  const names = textColumn(NAME_FIELD);
  const codes = textColumn(CODE_FIELD);

  const { normMakers, at: normMakerAt } = makeNormMakers(
    columns[fields.indexOf(MAKER_FIELD)]
  );

  const loaded = {
    dataPath,
    fields,
    columns,
    rowCount,
    names,
    codes,
    normNames,
    normMakers,
    normMakerAt,
    generatedAt: header.generatedAt ?? null,
  };
  console.log("[timing] 식품 데이터 적재", {
    rowCount,
    generatedAt: loaded.generatedAt,
    elapsedMs: Date.now() - started,
    readMs,
    gunzipMs,
    // 큰 문자열과 번호 배열은 V8 힙 밖에 잡히므로 heapUsed로는 안 보인다.
    rssMb: Math.round(process.memoryUsage().rss / 1024 / 1024),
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
    const v = column.dict ? column.dict[column.idx[i]] : textAt(column, i);
    // 빈 값은 사전 열에서는 null, 글 열에서는 빈 문자열로 들어 있다.
    if (v != null && v !== "") row[ds.fields[f]] = v;
  }
  return row;
}

/**
 * 비교용 이름에 needle이 들어 있는 행 번호를 오름차순으로 onRow에 넘긴다.
 *
 * 행마다 includes를 부르지 않고, 전체를 이은 문자열 하나에서 indexOf로
 * 건너뛰며 찾는다. needle은 stripForMatch를 거쳐 구분 문자가 없으므로
 * 두 행에 걸쳐 일치하는 일은 없다.
 */
function scanNormNames(ds, needle, onRow) {
  const { text, starts } = ds.normNames;
  const rowCount = ds.rowCount;
  let from = 0;
  let row = 0;
  for (;;) {
    const at = text.indexOf(needle, from);
    if (at < 0) return;
    // at이 속한 행: starts[r] <= at인 가장 큰 r. 직전에 찾은 행 뒤에 있다.
    let lo = row;
    let hi = rowCount;
    while (lo + 1 < hi) {
      const mid = (lo + hi) >>> 1;
      if (starts[mid] <= at) lo = mid;
      else hi = mid;
    }
    onRow(lo);
    row = lo + 1;
    if (row >= rowCount) return;
    from = starts[row];
  }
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
  const ds = loadDataset();
  if (wanted.length === 1) {
    scanNormNames(ds, wanted[0], (i) => visit(i, textAt(ds.normNames, i)));
    return;
  }
  // 검색어가 여럿이면 각각 걸린 행을 모아, 등록순으로 한 번씩만 부른다.
  const rows = [];
  for (const needle of wanted) {
    scanNormNames(ds, needle, (i) => rows.push(i));
  }
  const sorted = Uint32Array.from(rows).sort();
  for (let k = 0; k < sorted.length; k++) {
    if (k > 0 && sorted[k] === sorted[k - 1]) continue;
    visit(sorted[k], textAt(ds.normNames, sorted[k]));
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

/**
 * matches(비교용 제조사, 원래 제조사)가 참인 제조사의 식품마다 visit(행 번호)을
 * DB 등록순으로 부른다. 제조사는 사전 열이라, 이름이 같은 제조사는 한 번만 견준다.
 */
function forEachFoodByMaker(matches, visit) {
  const ds = loadDataset();
  if (!ds.normMakers) return;
  const column = ds.columns[ds.fields.indexOf(MAKER_FIELD)];
  const wanted = ds.normMakers.map(
    (makerNorm, k) => makerNorm !== "" && matches(makerNorm, column.dict[k])
  );
  if (!wanted.includes(true)) return;
  for (let i = 0; i < ds.rowCount; i++) {
    if (wanted[column.idx[i]]) visit(i);
  }
}

const foodNameAt = (i) => textAt(loadDataset().names, i);
const foodCodeAt = (i) => textAt(loadDataset().codes, i);
const normNameAt = (i) => textAt(loadDataset().normNames, i);
const normMakerAt = (i) => loadDataset().normMakerAt(i);

/** 테스트용: 다른 데이터 파일을 적재한다(없으면 적재 상태만 비운다). */
function _resetForTest(dataPath) {
  dataset = null;
  loadError = null;
  if (dataPath) dataset = readDataset(dataPath);
}

module.exports = {
  DATA_PATH,
  FORMAT_VERSION,
  VALUE_SEPARATOR,
  stripForMatch,
  stripHanjaAnnotations,
  removeRedundantHanja,
  loadDataset,
  forEachFoodNameMatch,
  forEachFoodByMaker,
  findFoodsByName,
  foodAt,
  foodNameAt,
  foodCodeAt,
  normNameAt,
  normMakerAt,
  _resetForTest,
};
