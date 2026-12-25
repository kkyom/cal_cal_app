#!/usr/bin/env node
/**
 * 식약처 식품영양성분DB 전체를 API로 내려받아 searchFood가 번들로 쓰는
 * 데이터 파일(functions/data/foods.bin.gz)을 만든다. 의존성 없음(Node 18+).
 *
 * 사용법 (저장소 루트에서):
 *   FOOD_API_KEY=... node tool/food_dataset/dump.js
 *
 * 옵션:
 *   --concurrency=N   동시 요청 수 (기본 4)
 *   --max-pages=N     앞 N페이지만 받아 보는 시험 실행. 결과는 캐시 폴더의
 *                     partial-foods.bin.gz에만 쓰고 배포용 파일은 건드리지 않는다.
 *   --build-only      내려받기 없이 캐시에 있는 페이지로 출력 파일만 다시 만든다.
 *
 * 동작:
 *   - 100건씩 페이지 단위로 받아 원본 전체 필드를 .cache/pages/에 저장한다.
 *     중간에 끊겨도 다시 실행하면 받은 페이지는 건너뛴다(이어받기).
 *   - 전부 받으면 앱·서버가 실제로 읽는 필드만 골라 열 단위 형식으로 묶는다
 *     (형식 설명은 functions/food-dataset.js 상단).
 *     원본 전체 필드를 캐시에 남겨 두므로, 나중에 필드를 추가할 때는
 *     OUTPUT_FIELDS만 고치고 --build-only로 다시 만들면 된다. 단, 남긴 상품과 직접 넣은
 *     상품에는 새 필드가 비므로 따로 채워야 한다.
 *   - 원본에서 사라진 상품은 retained_foods.json에 적어 옛 값으로 남기고
 *     (retainedFoods), 원본에 없는 상품은 extra_foods.js에서 덧붙인다.
 *   - 원본의 영양값이 틀린 상품은 source_fixes.js를 보고 고치거나 뺀다.
 *   - 전체 약 3,500회 호출. 뒤쪽 페이지일수록 API가 느려져 30분쯤 걸린다
 *     (2026-12-25, --concurrency=6). 운영 중인 검색과 같은 키의 일일 한도(10,000건)를
 *     나눠 쓴다는 점에 유의.
 */
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

// 형식 번호·구분 문자·이름 정규화는 읽는 쪽(서버)과 반드시 같아야 하므로
// 로더에서 가져다 쓴다. 로더는 Node 내장 모듈만 쓴다.
const {
  DATA_PATH: OUTPUT_PATH,
  FORMAT_VERSION,
  VALUE_SEPARATOR,
  stripForMatch,
  loadDataset,
  foodAt,
} = require("../../functions/food-dataset.js");
const { RENAMED_MAKERS } = require("../../functions/query-variants.js");
const {
  matchNameOf,
  withChartValues,
} = require("../../functions/store-menu-names.js");
const { EXTRA_FOODS, EXTRA_CODE_PATTERN } = require("./extra_foods.js");
const { recodedFixOf, sourceFixOf, withSourceFix } = require("./source_fixes.js");

const BASE_URL =
  process.env.FOOD_API_BASE_URL ||
  "https://apis.data.go.kr/1471000/FoodNtrCpntDbInfo03/getFoodNtrCpntDbInq03";
const ROWS_PER_PAGE = 100;
const TIMEOUT_MS = 30000;
const MAX_ATTEMPTS = 5;

// FoodItem.fromApiRow(앱)와 랭킹·중복 제거(서버)가 실제로 읽는 필드.
const OUTPUT_FIELDS = [
  "FOOD_CD",
  "FOOD_NM_KR",
  "MAKER_NM",
  "SERVING_SIZE",
  "Z10500",
  "NUTRI_AMOUNT_SERVING",
  "AMT_NUM1", // kcal
  "AMT_NUM3", // 단백질
  "AMT_NUM4", // 지방
  "AMT_NUM6", // 탄수화물
  "AMT_NUM8", // 식이섬유
];

// 사전으로 바꾸지 않고 항상 글 한 덩어리로 쓰는 열. 로더가 이 두 열을
// 글 열로 읽으므로, 고유값 비율이 어떻게 변하든 형식이 바뀌면 안 된다.
const TEXT_FIELDS = new Set(["FOOD_CD", "FOOD_NM_KR"]);

// 천 단위 쉼표를 떼어 낼 수치 열. 원본은 1000 이상을 "1,056.000g"처럼
// 쓰는데, 앱 파서는 쉼표를 소수점으로 읽어 1.056g으로 만든다(식품중량이
// 1kg 넘는 약 6만 건의 열량이 천 분의 일로 표시되던 원인). 이미 설치된
// 앱도 고쳐지도록 데이터에서 쉼표를 뗀다.
const THOUSANDS_FIELDS = new Set([
  "Z10500",
  "AMT_NUM1",
  "AMT_NUM3",
  "AMT_NUM4",
  "AMT_NUM6",
  "AMT_NUM8",
]);
const THOUSANDS_PATTERN = /^\d{1,3}(?:,\d{3})+(?=$|[^\d,])/;

// 식약처가 시험용으로 넣어 둔 행의 제조사명. 검색 결과에 나오면 안 된다.
const TEST_MAKER_NAME = "테스트";

// 이어받기를 허용하는 기간. 이보다 오래된 캐시에 새 페이지를 이어 붙이면
// 그사이 바뀐 원본과 섞인다(건수가 같아도 내용이 바뀔 수 있다).
const CACHE_MAX_AGE_MS = 24 * 60 * 60 * 1000;

const REPO_ROOT = path.resolve(__dirname, "..", "..");
const CACHE_DIR = path.join(__dirname, ".cache");
const PAGES_DIR = path.join(CACHE_DIR, "pages");
const META_PATH = path.join(CACHE_DIR, "meta.json");
const RENAMED_PATH = path.join(CACHE_DIR, "renamed.tsv");
const RETAINED_PATH = path.join(__dirname, "retained_foods.json");
const PARTIAL_OUTPUT_PATH = path.join(CACHE_DIR, "partial-foods.bin.gz");

/** 일일 한도 초과처럼 재시도해도 소용없는 오류. 받은 페이지는 캐시에 남는다. */
class FatalApiError extends Error {}

function parseArgs(argv) {
  const opts = { concurrency: 4, maxPages: null, buildOnly: false };
  for (const arg of argv) {
    if (arg === "--build-only") {
      opts.buildOnly = true;
      continue;
    }
    const m = /^--(concurrency|max-pages)=(\d+)$/.exec(arg);
    if (!m || Number(m[2]) < 1) {
      throw new Error(`알 수 없는 옵션: ${arg}`);
    }
    if (m[1] === "concurrency") opts.concurrency = Number(m[2]);
    else opts.maxPages = Number(m[2]);
  }
  return opts;
}

function normalizeRows(items) {
  if (items == null) return [];
  if (Array.isArray(items)) {
    return items.filter((e) => e && typeof e === "object" && !Array.isArray(e));
  }
  if (typeof items === "object") {
    return "item" in items ? normalizeRows(items.item) : [items];
  }
  return [];
}

function keyVariants(raw) {
  const trimmed = raw.trim();
  const variants = [];
  try {
    variants.push(decodeURIComponent(trimmed));
  } catch (_) {
    // 디코딩 불가면 원문만 시도
  }
  if (!variants.includes(trimmed)) variants.push(trimmed);
  return variants;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** 한 페이지를 1회 요청. 키 문제는 { unauthorized: true }로 돌려준다. */
async function requestPage(serviceKey, pageNo) {
  const url = new URL(BASE_URL);
  url.search = new URLSearchParams({
    serviceKey,
    pageNo: String(pageNo),
    numOfRows: String(ROWS_PER_PAGE),
    type: "json",
  }).toString();
  const res = await fetch(url, { signal: AbortSignal.timeout(TIMEOUT_MS) });
  const text = await res.text();
  if (res.status === 401) return { unauthorized: true };

  let body;
  try {
    body = JSON.parse(text);
  } catch (_) {
    throw new Error(`JSON이 아닌 응답 (HTTP ${res.status}): ${text.slice(0, 120)}`);
  }

  // 게이트웨이 단계 오류(키 미등록·한도 초과 등)는 HTTP 403 + 별도 형태로 온다.
  const gateway = body?.OpenAPI_ServiceResponse?.cmmMsgHeader;
  if (gateway) {
    const reason = String(gateway.returnReasonCode ?? "");
    if (reason === "30" || reason === "31") return { unauthorized: true };
    throw new FatalApiError(
      `공공데이터 게이트웨이 오류 ${reason}: ${
        gateway.returnAuthMsg ?? gateway.errMsg ?? ""
      }`
    );
  }
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${text.slice(0, 120)}`);

  const header = body?.response?.header ?? body?.header;
  const code = header?.resultCode != null ? String(header.resultCode) : "";
  if (code && code !== "00" && code !== "03") {
    throw new Error(`OpenAPI 오류 ${code}: ${header?.resultMsg ?? ""}`);
  }
  const respBody = body?.response?.body ?? body?.body ?? {};
  return {
    totalCount: Number(respBody.totalCount ?? 0),
    rows: [...normalizeRows(respBody.items), ...normalizeRows(respBody.item)],
  };
}

/** 일시적 오류(타임아웃·5xx·깨진 응답)는 간격을 늘려 가며 재시도한다. */
async function fetchPageWithRetry(serviceKey, pageNo, { unauthorizedOk = false } = {}) {
  let lastErr;
  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
    try {
      const page = await requestPage(serviceKey, pageNo);
      if (page.unauthorized) {
        if (unauthorizedOk) return null;
        throw new FatalApiError("내려받는 도중 서비스키가 거부됐습니다.");
      }
      return page;
    } catch (err) {
      if (err instanceof FatalApiError) throw err;
      lastErr = err;
      if (attempt < MAX_ATTEMPTS) await sleep(1000 * 2 ** (attempt - 1));
    }
  }
  throw new Error(
    `페이지 ${pageNo}: ${MAX_ATTEMPTS}회 시도 모두 실패 — ${lastErr?.message ?? lastErr}`
  );
}

const pagePath = (pageNo) =>
  path.join(PAGES_DIR, `page-${String(pageNo).padStart(5, "0")}.json.gz`);

/** 쓰다 끊긴 파일이 "받은 페이지"로 오인되지 않도록 임시 파일 → rename. */
function writeFileAtomic(filePath, data) {
  const tmp = `${filePath}.tmp-${process.pid}`;
  fs.writeFileSync(tmp, data);
  fs.renameSync(tmp, filePath);
}

function savePage(pageNo, rows) {
  writeFileAtomic(pagePath(pageNo), zlib.gzipSync(JSON.stringify(rows)));
}

function loadPage(pageNo) {
  return JSON.parse(zlib.gunzipSync(fs.readFileSync(pagePath(pageNo))));
}

function readMeta() {
  try {
    return JSON.parse(fs.readFileSync(META_PATH, "utf8"));
  } catch (_) {
    return null;
  }
}

async function download(opts) {
  const rawKey = process.env.FOOD_API_KEY;
  if (!rawKey || !rawKey.trim()) {
    throw new FatalApiError("FOOD_API_KEY 환경변수가 없습니다.");
  }
  fs.mkdirSync(PAGES_DIR, { recursive: true });

  // 1페이지는 항상 새로 받는다: 키 변형 결정 + 최신 totalCount 확인.
  let serviceKey = null;
  let first = null;
  for (const candidate of keyVariants(rawKey)) {
    // 일시 오류는 재시도하고, 키가 거부됐을 때만 다음 변형으로 넘어간다.
    const page = await fetchPageWithRetry(candidate, 1, { unauthorizedOk: true });
    if (!page) continue;
    serviceKey = candidate;
    first = page;
    break;
  }
  if (!first) {
    throw new FatalApiError("인증 실패: 등록되지 않았거나 만료된 서비스키입니다.");
  }
  const totalCount = first.totalCount;
  if (!totalCount || first.rows.length !== Math.min(ROWS_PER_PAGE, totalCount)) {
    throw new FatalApiError(
      `1페이지 응답이 이상합니다(totalCount=${totalCount}, 행 ${first.rows.length}건).`
    );
  }

  // 받는 사이에 원본 DB가 갱신되면 페이지 경계가 밀려 누락·중복이 생긴다.
  const prev = readMeta();
  if (prev && prev.totalCount !== totalCount) {
    throw new FatalApiError(
      `전체 건수가 이전 실행(${prev.totalCount})과 다릅니다(${totalCount}). ` +
        `원본 DB가 갱신된 것으로 보이니 ${path.relative(REPO_ROOT, CACHE_DIR)} 폴더를 지우고 처음부터 다시 받으세요.`
    );
  }
  const cacheDirLabel = path.relative(REPO_ROOT, CACHE_DIR);
  const startedAtMs = prev ? Date.parse(prev.startedAt ?? "") : Date.now();
  if (!(Date.now() - startedAtMs < CACHE_MAX_AGE_MS)) {
    throw new FatalApiError(
      `캐시가 하루 넘게 지났거나 받은 시각을 알 수 없습니다. 그사이 원본이 ` +
        `바뀌었을 수 있으니 ${cacheDirLabel} 폴더를 지우고 처음부터 다시 받으세요.`
    );
  }
  writeFileAtomic(
    META_PATH,
    JSON.stringify({
      totalCount,
      rowsPerPage: ROWS_PER_PAGE,
      source: BASE_URL,
      startedAt: new Date(startedAtMs).toISOString(),
    })
  );
  savePage(1, first.rows);

  const totalPages = Math.ceil(totalCount / ROWS_PER_PAGE);
  const lastPage = opts.maxPages ? Math.min(opts.maxPages, totalPages) : totalPages;
  const pending = [];
  for (let p = 2; p <= lastPage; p++) {
    if (!fs.existsSync(pagePath(p))) pending.push(p);
  }
  console.log(
    `전체 ${totalCount.toLocaleString()}건 / ${totalPages.toLocaleString()}페이지. ` +
      `이번에 받을 페이지: ${pending.length.toLocaleString()}개 (동시 ${opts.concurrency})`
  );

  const started = Date.now();
  let done = 0;
  let cursor = 0;
  let fatal = null;
  const worker = async () => {
    while (!fatal && cursor < pending.length) {
      const pageNo = pending[cursor++];
      try {
        const page = await fetchPageWithRetry(serviceKey, pageNo);
        // 마지막 페이지가 아닌데 100건 미만이면 잘린 응답이므로 저장하지 않는다.
        const expected =
          pageNo === totalPages
            ? totalCount - ROWS_PER_PAGE * (totalPages - 1)
            : ROWS_PER_PAGE;
        if (page.rows.length !== expected) {
          throw new Error(
            `페이지 ${pageNo}: ${expected}건이어야 하는데 ${page.rows.length}건`
          );
        }
        savePage(pageNo, page.rows);
        done++;
        if (done % 50 === 0 || done === pending.length) {
          const elapsed = (Date.now() - started) / 1000;
          const remaining = ((pending.length - done) * elapsed) / done;
          console.log(
            `  ${done}/${pending.length} 페이지 (경과 ${Math.round(elapsed)}초, 남은 시간 약 ${Math.round(remaining / 60)}분)`
          );
        }
      } catch (err) {
        fatal = err;
      }
    }
  };
  await Promise.all(Array.from({ length: opts.concurrency }, worker));
  if (fatal) throw fatal;
  return { totalCount, totalPages, lastPage };
}

/** 값들을 구분 문자로 이어 글 구역 하나로 만든다. 빈 값은 빈 문자열. */
function textSection(values, label) {
  const parts = new Array(values.length);
  for (let i = 0; i < values.length; i++) {
    const v = values[i] == null ? "" : values[i];
    // 글 구역은 값을 문자열로만 담는다. 숫자 등을 조용히 문자열로 바꾸면
    // 앱이 받는 값의 형이 예전과 달라지므로, 그런 값이 오면 멈춘다.
    if (typeof v !== "string") {
      throw new Error(`${label} 값이 문자열이 아닙니다(${i}번째 행: ${typeof v}).`);
    }
    if (v.includes(VALUE_SEPARATOR)) {
      throw new Error(`${label} 값에 구분 문자(NUL)가 들어 있습니다(${i}번째 행).`);
    }
    parts[i] = v;
  }
  return Buffer.from(parts.join(VALUE_SEPARATOR), "utf8");
}

/** 사전 번호를 담을 수 있는 가장 좁은 폭(1·2·4바이트, 리틀 엔디언)으로 쓴다. */
function indexSection(idx, dictLength) {
  const width = dictLength <= 0x100 ? 1 : dictLength <= 0x10000 ? 2 : 4;
  const buf = Buffer.alloc(idx.length * width);
  for (let i = 0; i < idx.length; i++) {
    if (width === 1) buf[i] = idx[i];
    else if (width === 2) buf.writeUInt16LE(idx[i], i * 2);
    else buf.writeUInt32LE(idx[i], i * 4);
  }
  return buf;
}

const menuKey = (row) =>
  `${stripForMatch(String(row.FOOD_NM_KR ?? ""))}|${stripForMatch(String(row.MAKER_NM ?? ""))}`;

/**
 * 분류를 뺀 메뉴 이름과 매장. 직접 넣은 매장 메뉴가 원본에 등록됐는지 볼 때 쓴다.
 * 원본은 "닭튀김_오리지널치킨"처럼 분류를 붙여 적어서 이름 그대로는 맞지 않는다.
 * 같은 버거도 "버거_빅맥 버거"와 "버거_리아 새우"처럼 뒤에 종류를 붙이기도 빼기도
 * 하고, 직접 넣은 이름에도 붙인 것이 있어 끝의 종류는 떼고 견준다.
 */
const menuNameKey = (row) =>
  menuKey({
    ...row,
    FOOD_NM_KR: String(row.FOOD_NM_KR ?? "")
      .replace(/^[^_]*_/, "")
      .replace(/(?<=.)\s*(?:버거|샌드위치|샐러드|소스)$/, ""),
  });

/** 이름이 바뀐 매장의 메뉴는 제조사를 지금 이름으로 고친다. */
function withCurrentMaker(row) {
  const renamed = RENAMED_MAKERS.find(([, former]) => row.MAKER_NM === former);
  return renamed ? { ...row, MAKER_NM: renamed[0] } : row;
}

/** 지금 데이터 파일의 행들. 형식 번호를 올린 직후처럼 읽지 못하면 null. */
function currentRows() {
  if (!fs.existsSync(OUTPUT_PATH)) return null;
  try {
    const { rowCount } = loadDataset();
    return Array.from({ length: rowCount }, (_, i) => foodAt(i));
  } catch (err) {
    console.warn(`⚠ 지금 데이터 파일을 읽지 못했습니다: ${err?.message ?? err}`);
    return null;
  }
}

/**
 * 원본에서 사라져 옛 값으로 남기는 상품. 원본에서 빠져도 계속 팔리는 상품이 있고,
 * 리뉴얼이면 옛것과 새것이 함께 팔릴 때가 있다(2026-12-25 사용자 결정).
 * - RETAINED_PATH에 적힌 행에, 지금 데이터 파일에는 있는데 새 원본(codes)에 없는
 *   행을 더한다. 원본에 돌아온 행은 뺀다.
 * - 매장 메뉴(D)는 같은 매장의 같은 메뉴가 새 코드로 다시 등록됐으면 남기지 않는다.
 * - 직접 넣은 상품은 extra_foods.js가 맡는다.
 * 따로 파일로 두는 이유: 이 행들은 원본에 없어서, 데이터 파일의 형식을 바꿀 때
 * 잃으면 되살릴 곳이 없다.
 */
function retainedFoods(codes, menuKeys, current) {
  const kept = fs.existsSync(RETAINED_PATH)
    ? JSON.parse(fs.readFileSync(RETAINED_PATH, "utf8"))
    : [];
  if (!current) {
    console.warn(
      "⚠ 새로 사라진 상품은 찾지 못하고, 전에 남긴 것만 넣습니다. " +
        "원본을 새로 받았다면 먼저 데이터 파일을 읽을 수 있게 하세요."
    );
  }
  const byCode = new Map();
  for (const row of [...kept, ...(current ?? [])].map(withCurrentMaker)) {
    const code = row.FOOD_CD ?? "";
    if (!code || codes.has(code) || byCode.has(code)) continue;
    if (EXTRA_CODE_PATTERN.test(code)) continue;
    if (code.startsWith("D") && menuKeys.has(menuKey(row))) continue;
    byCode.set(code, row);
  }
  const rows = [...byCode.values()].sort((a, b) =>
    a.FOOD_CD < b.FOOD_CD ? -1 : 1
  );
  // 한 줄에 한 상품씩 적어, 갱신 때 무엇이 늘고 줄었는지 git에서 보이게 한다.
  const lines = rows.map((row) => `  ${JSON.stringify(row)}`).join(",\n");
  writeFileAtomic(RETAINED_PATH, rows.length ? `[\n${lines}\n]\n` : "[]\n");
  return rows;
}

/**
 * 같은 식품코드인데 이름이 바뀐 행. 대부분 표기만 다듬은 것이지만, 다른 상품에
 * 코드를 다시 쓴 것도 있다. 그러면 옛 상품은 사라지고 마이 식단의 별이 새 상품에
 * 켜진다. 저절로 가를 수 없어 파일로 적어 두고 사람이 본다.
 */
function writeRenamedFoods(nameByCode, current) {
  const lines = (current ?? [])
    .filter(
      ({ FOOD_CD: code, FOOD_NM_KR: name }) =>
        nameByCode.has(code) &&
        stripForMatch(nameByCode.get(code)) !== stripForMatch(name ?? "")
    )
    .map((row) => `${row.FOOD_CD}\t${row.FOOD_NM_KR}\t${nameByCode.get(row.FOOD_CD)}`);
  if (lines.length > 0) writeFileAtomic(RENAMED_PATH, lines.join("\n") + "\n");
  return lines.length;
}

function build({ totalCount, totalPages, lastPage }) {
  const partial = lastPage < totalPages;
  const columns = OUTPUT_FIELDS.map(() => []);
  const filled = OUTPUT_FIELDS.map(() => 0);
  const seenCodes = new Set();
  let duplicates = 0;
  let missingCode = 0;
  let excludedTest = 0;
  let excludedBroken = 0;
  let sourceFixed = 0;
  const staleFixes = [];
  const recodedFixes = [];
  let commaFixed = 0;
  const extraByReportNo = new Map(
    EXTRA_FOODS.filter(({ reportNo }) => reportNo).map(({ reportNo, row }) => [
      reportNo,
      row,
    ])
  );
  const extraByMenu = new Map(
    EXTRA_FOODS.filter(({ row }) => row.FOOD_CD.startsWith("D")).map(
      ({ row }) => [menuNameKey(row), row]
    )
  );
  const registeredExtras = [];
  const menuKeys = new Set();
  const nameByCode = new Map();

  const addRow = (sourceRow) => {
    // 매장의 영양정보표와 값이 다른 메뉴는 표의 값으로 바꿔 넣는다.
    const row = withChartValues(sourceRow);
    OUTPUT_FIELDS.forEach((field, i) => {
      let v = row[field];
      const has = v != null && String(v).trim() !== "";
      // 값은 원본 문자열 그대로 둔다(숫자로 바꾸지 않음). 앱 파서가 API를
      // 직접 받던 때와 같은 입력을 받게 하기 위함. 예외는 천 단위 쉼표뿐.
      if (has && THOUSANDS_FIELDS.has(field) && typeof v === "string") {
        const fixed = v.replace(THOUSANDS_PATTERN, (m) => m.replace(/,/g, ""));
        if (fixed !== v) commaFixed++;
        v = fixed;
      }
      columns[i].push(has ? v : null);
      if (has) filled[i]++;
    });
  };

  /** 원본의 틀린 영양값을 고쳐 넣는다. 되살릴 수 없는 상품은 넣지 않는다. */
  const addFixedRow = (row) => {
    const fix = sourceFixOf(row);
    if (fix === null || fix === "stale") {
      addRow(row);
    } else if (fix.exclude) {
      excludedBroken++;
    } else {
      addRow(withSourceFix(row, fix));
      sourceFixed++;
    }
  };

  for (let p = 1; p <= lastPage; p++) {
    if (!fs.existsSync(pagePath(p))) {
      throw new Error(
        `페이지 ${p}가 캐시에 없습니다. 옵션 없이 다시 실행해 마저 받으세요.`
      );
    }
    for (const row of loadPage(p)) {
      const code = row.FOOD_CD != null ? String(row.FOOD_CD).trim() : "";
      if (!code) {
        missingCode++;
      } else if (seenCodes.has(code)) {
        duplicates++;
        continue;
      } else {
        seenCodes.add(code);
      }
      if (String(row.MAKER_NM ?? "").trim() === TEST_MAKER_NAME) {
        excludedTest++;
        continue;
      }
      const extra =
        extraByReportNo.get(String(row.ITEM_REPORT_NO ?? "").trim()) ??
        (code.startsWith("D") ? extraByMenu.get(menuNameKey(row)) : undefined);
      if (extra) registeredExtras.push([extra, row]);
      if (code.startsWith("D")) menuKeys.add(menuKey(row));
      nameByCode.set(code, String(row.FOOD_NM_KR ?? ""));
      if (sourceFixOf(row) === "stale") staleFixes.push(row);
      const oldCode = recodedFixOf(row);
      if (oldCode !== null) recodedFixes.push([oldCode, row]);
      addFixedRow(row);
    }
  }

  const sourceRowCount = columns[0].length;

  // 받는 도중 원본에 행이 끼어들거나 빠지면 페이지 경계가 밀려, 같은 행이
  // 두 번 오고 다른 행이 빠진다. 건수 합은 그대로라 중복으로만 드러난다.
  // 이런 파일로 배포용 데이터를 덮어쓰지 않는다.
  const fetched = sourceRowCount + duplicates + excludedTest + excludedBroken;
  if (!partial && (duplicates > 0 || fetched !== totalCount)) {
    throw new Error(
      `받은 데이터가 온전하지 않습니다(받은 행 ${fetched.toLocaleString()}건, ` +
        `totalCount ${totalCount.toLocaleString()}건, 중복 ${duplicates.toLocaleString()}건). ` +
        `배포용 파일은 그대로 뒀습니다. ${path.relative(REPO_ROOT, CACHE_DIR)} 폴더를 지우고 처음부터 다시 받으세요.`
    );
  }

  if (sourceRowCount === 0) throw new Error("쓸 행이 없습니다.");

  // 원본 뒤에 붙인다. 검색 점수가 같으면 앞 행이 먼저라, 원본의 상품이 위에 온다.
  const current = partial ? null : currentRows();
  const retained = partial ? [] : retainedFoods(seenCodes, menuKeys, current);
  const renamedCount = writeRenamedFoods(nameByCode, current);
  const extras = partial ? [] : EXTRA_FOODS.map(({ row }) => row);
  // 남긴 상품에는 고치기 전의 값과 이미 고친 값이 다 있을 수 있다. 고친 값은 표의 틀린
  // 값과 달라 다시 곱하지 않는다.
  for (const row of retained) addFixedRow(row);
  for (const row of extras) addRow(row);
  const rowCount = columns[0].length;

  // 머리말 한 줄 뒤에 열별 구역을 이어 붙인다(형식 설명은 로더 상단).
  // 값 종류가 적은 열(영양 수치·기준량·제조사)은 "사전 + 번호"로 바꿔,
  // 같은 문자열을 수십만 번 메모리에 올리지 않게 한다. 나머지는 글 한
  // 덩어리로 써서, 적재할 때 행마다 문자열을 만들지 않게 한다.
  const sections = [];
  const sizes = [];
  const encodings = columns.map((col, f) => {
    const dict = [];
    const indexOf = new Map();
    const idx = new Array(col.length);
    for (let i = 0; i < col.length; i++) {
      let n = indexOf.get(col[i]);
      if (n === undefined) {
        n = dict.length;
        dict.push(col[i]);
        indexOf.set(col[i], n);
      }
      idx[i] = n;
    }
    if (TEXT_FIELDS.has(OUTPUT_FIELDS[f]) || dict.length > col.length / 2) {
      const text = textSection(col, OUTPUT_FIELDS[f]);
      sections.push(text);
      sizes.push([text.length]);
      return "text";
    }
    const dictJson = Buffer.from(JSON.stringify(dict), "utf8");
    const idxBytes = indexSection(idx, dict.length);
    sections.push(dictJson, idxBytes);
    sizes.push([dictJson.length, idxBytes.length]);
    return "dict";
  });
  // 검색은 정규화한 이름끼리 비교한다. 34만 건을 인스턴스가 뜰 때마다
  // 정규화하지 않도록 여기서 한 번 계산해 파일에 넣는다.
  const normNames = textSection(
    columns[OUTPUT_FIELDS.indexOf("FOOD_NM_KR")].map((name, i) =>
      matchNameOf(columns[OUTPUT_FIELDS.indexOf("FOOD_CD")][i], name)
    ),
    "비교용 이름"
  );
  sections.push(normNames);
  const header = {
    formatVersion: FORMAT_VERSION,
    generatedAt: new Date().toISOString(),
    source: BASE_URL,
    totalCount,
    rowCount,
    excludedTestRows: excludedTest,
    excludedBrokenRows: excludedBroken,
    retainedRows: retained.length,
    extraRows: extras.length,
    fields: OUTPUT_FIELDS,
    encodings,
    sizes,
    normNameBytes: normNames.length,
  };
  const raw = Buffer.concat([
    Buffer.from(JSON.stringify(header) + "\n", "utf8"),
    ...sections,
  ]);
  const gz = zlib.gzipSync(raw, { level: 9 });
  const outPath = partial ? PARTIAL_OUTPUT_PATH : OUTPUT_PATH;
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  writeFileAtomic(outPath, gz);

  const mb = (n) => (n / 1024 / 1024).toFixed(1);
  console.log(`\n=== 데이터 파일 생성 ${partial ? "(시험 실행: 일부 페이지만)" : "완료"} ===`);
  console.log(`파일      : ${path.relative(REPO_ROOT, outPath)}`);
  console.log(`행 수     : ${rowCount.toLocaleString()}건 (API totalCount ${totalCount.toLocaleString()}건)`);
  console.log(`크기      : gzip ${mb(gz.length)} MB / 압축 전 ${mb(raw.length)} MB`);
  console.log(`중복 제거 : ${duplicates.toLocaleString()}건 (같은 FOOD_CD)`);
  console.log(`시험 행 제외 : ${excludedTest.toLocaleString()}건 (제조사 "${TEST_MAKER_NAME}")`);
  console.log(
    `틀린 영양값 : ${sourceFixed.toLocaleString()}건 고침, ` +
      `${excludedBroken.toLocaleString()}건 뺌 (source_fixes.js)`
  );
  console.log(`원본에서 사라져 남긴 상품 : ${retained.length.toLocaleString()}건 (retained_foods.json)`);
  console.log(`직접 넣은 상품 : ${extras.length.toLocaleString()}건 (extra_foods.js)`);
  if (renamedCount > 0) {
    console.log(
      `⚠ 같은 코드인데 이름이 바뀐 상품 : ${renamedCount.toLocaleString()}건. 다른 상품이 ` +
        `된 것이 있는지 보세요(${path.relative(REPO_ROOT, RENAMED_PATH)}).`
    );
  }
  for (const row of staleFixes) {
    console.log(
      `⚠ source_fixes.js의 ${row.FOOD_CD}는 원본의 이름이나 값이 달라져 고치지 않았습니다` +
        `("${row.FOOD_NM_KR}" ${row.AMT_NUM1}kcal). 값이 바로잡혔으면 줄을 지우고, ` +
        `이름만 바뀌었으면 name을 고치세요.`
    );
  }
  for (const [oldCode, row] of recodedFixes) {
    console.log(
      `⚠ ${row.FOOD_CD} "${row.FOOD_NM_KR}"의 이름과 틀린 값이 ${oldCode}와 같은데 ` +
        `source_fixes.js에 없습니다. 식품코드가 바뀐 상품이면 새 코드로도 줄을 더하세요.`
    );
  }
  for (const [extra, row] of registeredExtras) {
    console.log(
      `⚠ 직접 넣은 "${extra.FOOD_NM_KR}"가 원본에 등록됐습니다` +
        `(${row.FOOD_CD} "${row.FOOD_NM_KR}"). extra_foods.js에서 지울지 정하세요.`
    );
  }
  console.log(`천 단위 쉼표 제거 : ${commaFixed.toLocaleString()}개 값`);
  if (missingCode) console.log(`FOOD_CD 없음 : ${missingCode.toLocaleString()}건`);
  console.log("필드 채움률:");
  OUTPUT_FIELDS.forEach((field, i) => {
    const pct = rowCount ? ((filled[i] / rowCount) * 100).toFixed(1) : "0.0";
    console.log(`  ${field.padEnd(22)} ${pct.padStart(5)}%`);
  });
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  let scope;
  if (opts.buildOnly) {
    const meta = readMeta();
    if (!meta) throw new Error("캐시가 없습니다. 먼저 옵션 없이 실행해 내려받으세요.");
    const totalPages = Math.ceil(meta.totalCount / ROWS_PER_PAGE);
    scope = {
      totalCount: meta.totalCount,
      totalPages,
      lastPage: opts.maxPages ? Math.min(opts.maxPages, totalPages) : totalPages,
    };
  } else {
    scope = await download(opts);
  }
  build(scope);
}

main().catch((err) => {
  console.error(`\n실패: ${err?.message ?? err}`);
  const cachedPages = fs.existsSync(PAGES_DIR) ? fs.readdirSync(PAGES_DIR).length : 0;
  if (cachedPages > 0) {
    console.error(
      `받은 ${cachedPages.toLocaleString()}개 페이지는 캐시에 남아 있으니, 같은 명령으로 다시 실행하면 이어받습니다.`
    );
  }
  process.exit(1);
});
