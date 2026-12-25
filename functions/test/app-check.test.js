// App Check 강제 확인. Node 내장 node:test로 돈다(npm test).
//
// 설정(enforceAppCheck)이 빠져도 앱은 그대로 동작해 아무도 알아채지 못한다. 그래서
// 배포되는 함수를 그대로 불러, 토큰 없는 요청이 본문에 닿기 전에 거절되는지 본다.
const assert = require("node:assert/strict");
const http = require("node:http");
const { after, before, describe, it } = require("node:test");

const functions = require("../index.js");

/** 배포 환경처럼 요청 본문을 읽어 두고 응답에 status·send를 붙여 함수를 부른다. */
function serve(req, res) {
  const chunks = [];
  req.on("data", (chunk) => chunks.push(chunk));
  req.on("end", () => {
    req.rawBody = Buffer.concat(chunks);
    req.body = JSON.parse(req.rawBody.toString());
    req.header = (name) => req.headers[name.toLowerCase()];
    res.status = (code) => {
      res.statusCode = code;
      return res;
    };
    res.send = (body) => res.end(JSON.stringify(body));
    functions[req.url.slice(1)](req, res);
  });
}

describe("App Check 강제", () => {
  const server = http.createServer(serve);
  before(() => new Promise((done) => server.listen(0, "127.0.0.1", done)));
  after(() => server.close());

  const call = async (name, data) => {
    const response = await fetch(
      `http://127.0.0.1:${server.address().port}/${name}`,
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ data }),
      }
    );
    return { status: response.status, body: await response.json() };
  };

  // 강제가 빠지면 앞의 둘은 본문까지 가서 invalid-argument(400)를 돌려준다.
  for (const [name, data] of [
    ["searchFood", { query: "" }],
    ["kakaoSignIn", { accessToken: "" }],
    ["analyzeFoodPhoto", {}],
    ["parseNutritionLabel", {}],
  ]) {
    it(`${name}: 앱에서 오지 않은 요청을 거절한다`, async () => {
      const { status, body } = await call(name, data);
      assert.equal(status, 401);
      // 본문의 로그인 확인("로그인이 필요합니다.")이 아니라 App Check의 거절이다.
      assert.deepEqual(body, {
        error: { message: "Unauthenticated", status: "UNAUTHENTICATED" },
      });
    });
  }
});
