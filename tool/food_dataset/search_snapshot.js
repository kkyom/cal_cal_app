#!/usr/bin/env node
/**
 * 음식 검색 전후 비교 도구.
 *
 * 검색 로직(functions/food-search.js)이나 데이터를 고치기 전후에 검색어별
 * 상위 20개를 파일로 남기고, 두 파일을 비교해 달라진 검색어만 보여 준다.
 * 평가 세트(functions/test/food-search-eval.test.js)는 정해 둔 기대만 본다.
 * 이 도구는 기대를 적지 않은 검색어까지 결과가 어떻게 움직였는지 본다.
 *
 * 쓰는 법(저장소 루트에서):
 *   node tool/food_dataset/search_snapshot.js save <결과.json>
 *   node tool/food_dataset/search_snapshot.js diff <전.json> <후.json>
 *
 * save 선택 인자:
 *   --queries <파일>  검색어 목록(한 줄에 하나, #은 주석).
 *                     기본값은 이 폴더의 search_queries.txt
 *   --module <파일>   검색 모듈. 기본값은 functions/food-search.js.
 *                     다른 체크아웃(예: main 워크트리)의 food-search.js를 주면
 *                     브랜치를 바꾸지 않고 그쪽 코드와 데이터로 뽑는다
 *
 * 검색어는 목록 파일과 평가 세트 표(functions/test/food-search-cases.js)의
 * 검색어를 합쳐서 쓴다.
 *
 * diff는 두 파일에 모두 있는 검색어 중 결과가 달라진 것이 있으면 종료 코드 1,
 * 없으면 0으로 끝난다. 한쪽에만 있는 검색어는 알려 주기만 한다.
 * 달라진 검색어는 넷으로 나눠 보여 준다.
 *   목록이 달라짐      순위, 식품코드, 이름이 달라졌다
 *   브랜드만 달라짐    목록은 같고 브랜드(BRAND_DISPLAY)만 달라졌다. 행마다 전후 값을 보여 준다
 *   단위만 달라짐      목록과 브랜드, 숫자는 같고 용량의 단위(g, mL)만 달라졌다. 행마다 전후 값을 보여 준다
 *   다른 값도 달라짐   목록은 같고 무게, 영양값 같은 값이 달라졌다(브랜드와 단위가 함께 달라진 것도 여기)
 *
 * 흐름: 검색을 고치기 시작하기 전에 before를 저장하고, 고친 뒤 after를 저장한다.
 *   node tool/food_dataset/search_snapshot.js save /tmp/before.json
 *   (검색 로직이나 데이터 수정)
 *   node tool/food_dataset/search_snapshot.js save /tmp/after.json
 *   node tool/food_dataset/search_snapshot.js diff /tmp/before.json /tmp/after.json
 * 이미 고친 뒤라면 before는 --module로 main 체크아웃에서 뽑는다.
 */
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");

const REPO_ROOT = path.resolve(__dirname, "..", "..");
// 용량이 단위와 함께 적힌 필드.
const { AMOUNT_FIELDS } = require(path.join(REPO_ROOT, "functions", "food-units.js"));
const DEFAULT_QUERIES = path.join(__dirname, "search_queries.txt");
const DEFAULT_MODULE = path.join(REPO_ROOT, "functions", "food-search.js");
const CASES_PATH = path.join(
  REPO_ROOT,
  "functions",
  "test",
  "food-search-cases.js"
);
// 2: 행마다 브랜드를 담고, 브랜드를 뺀 지문을 따로 둔다.
// 3: 행마다 용량을 담고, 용량의 단위를 뺀 지문을 따로 둔다.
const SNAPSHOT_VERSION = 3;

function fail(message) {
  console.error(`✖ ${message}`);
  process.exit(2);
}

function usage() {
  console.error(
    "쓰는 법:\n" +
      "  node tool/food_dataset/search_snapshot.js save <결과.json> " +
      "[--queries <파일>] [--module <파일>]\n" +
      "  node tool/food_dataset/search_snapshot.js diff <전.json> <후.json>"
  );
  process.exit(2);
}

/** 인자를 자리 인자와 --이름 값으로 나눈다. */
function parseArgs(args, optionNames) {
  const positional = [];
  const options = {};
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (!arg.startsWith("--")) {
      positional.push(arg);
      continue;
    }
    const name = arg.slice(2);
    if (!optionNames.includes(name)) fail(`모르는 인자입니다: ${arg}`);
    if (i + 1 >= args.length) fail(`${arg} 뒤에 값이 없습니다`);
    options[name] = args[++i];
  }
  return { positional, options };
}

function readQueryList(file) {
  let text;
  try {
    text = fs.readFileSync(file, "utf8");
  } catch (err) {
    fail(`검색어 목록을 읽지 못했습니다: ${file} (${err.message})`);
  }
  return text
    .split(/\r?\n/)
    .map((line) => line.replace(/#.*$/, "").trim())
    .filter(Boolean);
}

/** 목록 파일 + 평가 세트 표의 검색어. 먼저 나온 순서대로, 한 번씩만. */
function collectQueries(queryFile) {
  const queries = readQueryList(queryFile);
  if (fs.existsSync(CASES_PATH)) {
    for (const testCase of require(CASES_PATH).FOOD_SEARCH_CASES) {
      queries.push(testCase.query);
    }
  }
  return [...new Set(queries)];
}

/** 앱에 내려가는 행 전체의 지문. 코드·이름은 같고 값만 달라진 것을 잡는다. */
function fingerprint(items) {
  return crypto
    .createHash("sha256")
    .update(JSON.stringify(items))
    .digest("hex")
    .slice(0, 16);
}

/** 브랜드를 뺀 지문. 브랜드만 달라진 것과 다른 값도 달라진 것을 가른다. */
function fingerprintWithoutBrand(items) {
  return fingerprint(items.map(({ BRAND_DISPLAY, ...rest }) => rest));
}

/** 용량의 단위를 뺀 지문. 숫자가 하나라도 다르면 달라진다. */
function fingerprintWithoutUnit(items) {
  return fingerprint(
    items.map((item) => {
      const stripped = { ...item };
      for (const field of AMOUNT_FIELDS) {
        if (typeof stripped[field] !== "string") continue;
        stripped[field] = stripped[field].replace(/(\d)\s*(?:g|ml|㎖)\s*$/i, "$1");
      }
      return stripped;
    })
  );
}

function save(args) {
  const { positional, options } = parseArgs(args, ["queries", "module"]);
  if (positional.length !== 1) usage();
  const outPath = path.resolve(positional[0]);
  const modulePath = path.resolve(options.module ?? DEFAULT_MODULE);
  const queries = collectQueries(
    path.resolve(options.queries ?? DEFAULT_QUERIES)
  );
  if (queries.length === 0) fail("검색어가 없습니다");

  let search;
  try {
    search = require(modulePath).searchFoodForClient;
  } catch (err) {
    fail(`검색 모듈을 불러오지 못했습니다: ${modulePath} (${err.message})`);
  }
  if (typeof search !== "function") {
    fail(`${modulePath}에 searchFoodForClient가 없습니다`);
  }

  // 데이터 적재 로그는 출력에서 뺀다.
  const log = console.log;
  console.log = () => {};
  const results = {};
  try {
    for (const query of queries) {
      const items = search(query);
      results[query] = {
        fingerprint: fingerprint(items),
        fingerprintWithoutBrand: fingerprintWithoutBrand(items),
        fingerprintWithoutUnit: fingerprintWithoutUnit(items),
        items: items.map((item) => ({
          code: String(item.FOOD_CD ?? ""),
          name: String(item.FOOD_NM_KR ?? ""),
          brand: String(item.BRAND_DISPLAY ?? ""),
          // 기준량 / 1개 용량: "100mL / 150.000mL"
          amount: AMOUNT_FIELDS.map((field) => item[field])
            .filter((value) => value != null)
            .join(" / "),
        })),
      };
    }
  } finally {
    console.log = log;
  }

  // 같은 코드·데이터면 파일이 글자 하나까지 같도록 시각 같은 것은 넣지 않는다.
  const snapshot = { version: SNAPSHOT_VERSION, results };
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, `${JSON.stringify(snapshot, null, 1)}\n`);
  console.log(`✔ 검색어 ${queries.length}개의 결과를 ${outPath}에 저장했습니다`);
}

function readSnapshot(file) {
  let snapshot;
  try {
    snapshot = JSON.parse(fs.readFileSync(file, "utf8"));
  } catch (err) {
    fail(`결과 파일을 읽지 못했습니다: ${file} (${err.message})`);
  }
  if (snapshot?.version !== SNAPSHOT_VERSION || !snapshot.results) {
    fail(
      `${file}은 이 도구가 만든 결과 파일이 아니거나 버전이 다릅니다. ` +
        "지금 도구로 다시 저장하세요"
    );
  }
  return snapshot.results;
}

const rankLabel = (rank) => String(rank).padStart(2);

/** 검색어 하나의 전후 차이를 줄 목록으로. */
function describeChange(before, after) {
  const beforeRank = new Map(before.items.map((item, i) => [item.code, i + 1]));
  const afterCodes = new Set(after.items.map((item) => item.code));
  const beforeName = new Map(before.items.map((item) => [item.code, item.name]));
  const lines = [];
  let moved = 0;
  let entered = 0;
  let renamed = 0;

  after.items.forEach((item, i) => {
    const rank = i + 1;
    const was = beforeRank.get(item.code);
    const notes = [];
    if (was === undefined) {
      entered++;
      notes.push("새로 들어옴");
    } else {
      if (was !== rank) {
        moved++;
        notes.push(`${was}위에서`);
      }
      if (beforeName.get(item.code) !== item.name) {
        renamed++;
        notes.push(`이름 "${beforeName.get(item.code)}"에서`);
      }
    }
    const mark = was === undefined ? "+" : notes.length > 0 ? "~" : " ";
    const note = notes.length > 0 ? `   ← ${notes.join(", ")}` : "";
    lines.push(`  ${mark} ${rankLabel(rank)}  ${item.code}  ${item.name}${note}`);
  });
  const left = before.items
    .map((item, i) => ({ item, rank: i + 1 }))
    .filter(({ item }) => !afterCodes.has(item.code));
  for (const { item, rank } of left) {
    lines.push(`  - ${rankLabel(rank)}  ${item.code}  ${item.name}   ← 빠짐`);
  }

  const summary = [
    `${before.items.length}개 → ${after.items.length}개`,
    entered > 0 ? `새로 ${entered}` : null,
    left.length > 0 ? `빠짐 ${left.length}` : null,
    moved > 0 ? `순위 바뀜 ${moved}` : null,
    renamed > 0 ? `이름 바뀜 ${renamed}` : null,
  ].filter(Boolean);
  return { summary: summary.join(", "), lines };
}

/** 목록(순위·코드·이름)이 같은 검색어에서 field(brand, amount)가 달라진 행들. */
function describeFieldChange(before, after, field, label) {
  const lines = [];
  after.items.forEach((item, i) => {
    const was = before.items[i][field];
    if (was === item[field]) return;
    lines.push(
      `  ~ ${rankLabel(i + 1)}  ${item.code}  ${item.name}   ` +
        `← ${label} "${was}" → "${item[field]}"`
    );
  });
  return lines;
}

function sameItems(a, b) {
  return (
    a.items.length === b.items.length &&
    a.items.every(
      (item, i) => item.code === b.items[i].code && item.name === b.items[i].name
    )
  );
}

function diff(args) {
  const { positional } = parseArgs(args, []);
  if (positional.length !== 2) usage();
  const before = readSnapshot(path.resolve(positional[0]));
  const after = readSnapshot(path.resolve(positional[1]));

  const onlyBefore = Object.keys(before).filter((q) => !(q in after));
  const onlyAfter = Object.keys(after).filter((q) => !(q in before));
  const shared = Object.keys(after).filter((q) => q in before);

  const changed = [];
  const brandOnly = [];
  const unitOnly = [];
  const valueOnly = [];
  for (const query of shared) {
    if (!sameItems(before[query], after[query])) changed.push(query);
    else if (before[query].fingerprint !== after[query].fingerprint) {
      const sameWithout = (key) => before[query][key] === after[query][key];
      if (sameWithout("fingerprintWithoutBrand")) brandOnly.push(query);
      else if (sameWithout("fingerprintWithoutUnit")) unitOnly.push(query);
      else valueOnly.push(query);
    }
  }

  for (const query of changed) {
    const { summary, lines } = describeChange(before[query], after[query]);
    console.log(`\n== ${query}  (${summary})`);
    console.log(lines.join("\n"));
  }
  let brandRows = 0;
  for (const query of brandOnly) {
    const lines = describeFieldChange(before[query], after[query], "brand", "브랜드");
    brandRows += lines.length;
    console.log(`\n== ${query}  (브랜드만 바뀜 ${lines.length})`);
    console.log(lines.join("\n"));
  }
  let unitRows = 0;
  for (const query of unitOnly) {
    const lines = describeFieldChange(before[query], after[query], "amount", "용량");
    unitRows += lines.length;
    console.log(`\n== ${query}  (단위만 바뀜 ${lines.length})`);
    console.log(lines.join("\n"));
  }
  if (valueOnly.length > 0) {
    console.log(
      "\n식품코드·이름·순위는 같고 다른 값(무게, 영양값 등)이 달라진 " +
        `검색어 ${valueOnly.length}개:\n  ${valueOnly.join(", ")}`
    );
  }
  if (onlyBefore.length > 0) {
    console.log(`\n앞 파일에만 있는 검색어: ${onlyBefore.join(", ")}`);
  }
  if (onlyAfter.length > 0) {
    console.log(`\n뒤 파일에만 있는 검색어: ${onlyAfter.join(", ")}`);
  }

  const differing = changed.length + brandOnly.length + unitOnly.length + valueOnly.length;
  console.log(
    `\n비교한 검색어 ${shared.length}개: 같음 ${shared.length - differing}개, ` +
      `목록이 달라짐 ${changed.length}개, ` +
      `브랜드만 달라짐 ${brandOnly.length}개(${brandRows}행), ` +
      `단위만 달라짐 ${unitOnly.length}개(${unitRows}행), ` +
      `다른 값도 달라짐 ${valueOnly.length}개`
  );
  // process.exit을 부르면 파이프로 넘긴 출력(| less 등)이 다 나가기 전에 잘린다.
  process.exitCode = differing > 0 ? 1 : 0;
}

const [command, ...rest] = process.argv.slice(2);
if (command === "save") save(rest);
else if (command === "diff") diff(rest);
else usage();
