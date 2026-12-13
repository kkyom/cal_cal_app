#!/usr/bin/env node
/**
 * 식약처 식품영양성분DB 전체를 API로 내려받아 searchFood가 번들로 쓰는
 * 데이터 파일(functions/data/foods.json.gz)을 만든다. 의존성 없음(Node 18+).
 *
 * 사용법 (저장소 루트에서):
 *   FOOD_API_KEY=... node tool/food_dataset/dump.js
 *
 * 옵션:
 *   --concurrency=N   동시 요청 수 (기본 4)
 *   --max-pages=N     앞 N페이지만 받아 보는 시험 실행. 결과는 캐시 폴더의
 *                     partial-foods.json.gz에만 쓰고 배포용 파일은 건드리지 않는다.
 *   --build-only      내려받기 없이 캐시에 있는 페이지로 출력 파일만 다시 만든다.
 *
 * 동작:
 *   - 100건씩 페이지 단위로 받아 원본 전체 필드를 .cache/pages/에 저장한다.
 *     중간에 끊겨도 다시 실행하면 받은 페이지는 건너뛴다(이어받기).
 *   - 전부 받으면 앱·서버가 실제로 읽는 필드만 골라 열 단위 형식으로 묶는다
 *     (형식 설명은 functions/food-dataset.js 상단).
 *     원본 전체 필드를 캐시에 남겨 두므로, 나중에 필드를 추가할 때는
 *     OUTPUT_FIELDS만 고치고 --build-only로 다시 만들면 된다.
 *   - 전체 약 3,500회 호출. 운영 중인 검색과 같은 키의 일일 한도(10,000건)를
 *     나눠 쓴다는 점에 유의.
 */
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const BASE_URL =
  process.env.FOOD_API_BASE_URL ||
  "https://apis.data.go.kr/1471000/FoodNtrCpntDbInfo02/getFoodNtrCpntDbInq02";
const ROWS_PER_PAGE = 100;
const TIMEOUT_MS = 30000;
const MAX_ATTEMPTS = 5;
const FORMAT_VERSION = 2;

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

const REPO_ROOT = path.resolve(__dirname, "..", "..");
const CACHE_DIR = path.join(__dirname, ".cache");
const PAGES_DIR = path.join(CACHE_DIR, "pages");
const META_PATH = path.join(CACHE_DIR, "meta.json");
const OUTPUT_PATH = path.join(REPO_ROOT, "functions", "data", "foods.json.gz");
const PARTIAL_OUTPUT_PATH = path.join(CACHE_DIR, "partial-foods.json.gz");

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
async function fetchPageWithRetry(serviceKey, pageNo) {
  let lastErr;
  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
    try {
      const page = await requestPage(serviceKey, pageNo);
      if (page.unauthorized) {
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
    const page = await requestPage(candidate, 1).catch((err) => {
      if (err instanceof FatalApiError) throw err;
      return null; // 일시 오류는 아래에서 재시도 경로로 다시 받는다
    });
    if (page && page.unauthorized) continue;
    serviceKey = candidate;
    first = page ?? (await fetchPageWithRetry(candidate, 1));
    break;
  }
  if (!first) {
    throw new FatalApiError("인증 실패: 등록되지 않았거나 만료된 서비스키입니다.");
  }
  const totalCount = first.totalCount;
  if (!totalCount || first.rows.length === 0) {
    throw new FatalApiError("1페이지에서 totalCount 또는 행을 읽지 못했습니다.");
  }

  // 받는 사이에 원본 DB가 갱신되면 페이지 경계가 밀려 누락·중복이 생긴다.
  const prev = readMeta();
  if (prev && prev.totalCount !== totalCount) {
    throw new FatalApiError(
      `전체 건수가 이전 실행(${prev.totalCount})과 다릅니다(${totalCount}). ` +
        `원본 DB가 갱신된 것으로 보이니 ${path.relative(REPO_ROOT, CACHE_DIR)} 폴더를 지우고 처음부터 다시 받으세요.`
    );
  }
  writeFileAtomic(
    META_PATH,
    JSON.stringify({ totalCount, rowsPerPage: ROWS_PER_PAGE, source: BASE_URL })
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

function build({ totalCount, totalPages, lastPage }) {
  const partial = lastPage < totalPages;
  const columns = OUTPUT_FIELDS.map(() => []);
  const filled = OUTPUT_FIELDS.map(() => 0);
  const seenCodes = new Set();
  let duplicates = 0;
  let missingCode = 0;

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
      OUTPUT_FIELDS.forEach((field, i) => {
        const v = row[field];
        const has = v != null && String(v).trim() !== "";
        // 값은 원본 그대로 둔다(숫자 변환 없음). 앱 파서가 지금과 같은 입력을 받게 하기 위함.
        columns[i].push(has ? v : null);
        if (has) filled[i]++;
      });
    }
  }

  const rowCount = columns[0].length;

  // 한 줄에 JSON 값 하나씩 쓴다. 적재할 때 열 하나씩만 파싱하고 버릴 수
  // 있어 메모리 최대치가 낮아진다. 값 종류가 적은 열(영양 수치·기준량·
  // 제조사)은 "사전 + 번호 배열"로 바꿔, 같은 문자열을 수십만 번 메모리에
  // 올리지 않게 한다.
  const lines = [];
  const encodings = columns.map((col) => {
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
    if (dict.length > col.length / 2) {
      lines.push(JSON.stringify(col));
      return "plain";
    }
    lines.push(JSON.stringify(dict), JSON.stringify(idx));
    return "dict";
  });
  const header = {
    formatVersion: FORMAT_VERSION,
    generatedAt: new Date().toISOString(),
    source: BASE_URL,
    totalCount,
    rowCount,
    fields: OUTPUT_FIELDS,
    encodings,
  };
  const json = [JSON.stringify(header), ...lines].join("\n") + "\n";
  const gz = zlib.gzipSync(json, { level: 9 });
  const outPath = partial ? PARTIAL_OUTPUT_PATH : OUTPUT_PATH;
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  writeFileAtomic(outPath, gz);

  const mb = (n) => (n / 1024 / 1024).toFixed(1);
  console.log(`\n=== 데이터 파일 생성 ${partial ? "(시험 실행: 일부 페이지만)" : "완료"} ===`);
  console.log(`파일      : ${path.relative(REPO_ROOT, outPath)}`);
  console.log(`행 수     : ${rowCount.toLocaleString()}건 (API totalCount ${totalCount.toLocaleString()}건)`);
  console.log(`크기      : gzip ${mb(gz.length)} MB / 압축 전 ${mb(Buffer.byteLength(json))} MB`);
  console.log(`중복 제거 : ${duplicates.toLocaleString()}건 (같은 FOOD_CD)`);
  if (missingCode) console.log(`FOOD_CD 없음 : ${missingCode.toLocaleString()}건`);
  console.log("필드 채움률:");
  OUTPUT_FIELDS.forEach((field, i) => {
    const pct = rowCount ? ((filled[i] / rowCount) * 100).toFixed(1) : "0.0";
    console.log(`  ${field.padEnd(22)} ${pct.padStart(5)}%`);
  });
  if (!partial && rowCount + duplicates !== totalCount) {
    console.log(
      `\n주의: 받은 행(${(rowCount + duplicates).toLocaleString()})이 totalCount와 다릅니다. 캐시를 지우고 다시 받는 것을 권합니다.`
    );
  }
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
