// kakao-user.js 단위 테스트. Node 내장 node:test로 돈다(npm test).
const assert = require("node:assert/strict");
const { describe, it } = require("node:test");

const {
  KAKAO_APP_ID,
  createKakaoUser,
  deleteAuthEmail,
  fetchKakaoUser,
  removeUntrustedEmail,
  trustedKakaoEmail,
} = require("../kakao-user");

const account = (over = {}) => ({
  email: "a@example.com",
  is_email_valid: true,
  is_email_verified: true,
  profile: { nickname: "철수" },
  ...over,
});

const authError = (code) => Object.assign(new Error(code), { code });

/** createUser에 넘어온 값을 모으는 가짜 Auth. [takenEmails]는 이미 있는 이메일. */
function fakeAuth(takenEmails = []) {
  const created = [];
  return {
    created,
    createUser: async (user) => {
      if (takenEmails.includes(user.email)) {
        throw authError("auth/email-already-exists");
      }
      created.push(user);
    },
  };
}

describe("fetchKakaoUser", () => {
  const ok = (data) => ({ status: 200, data });

  /** 두 카카오 API의 응답을 정해 두는 가짜 axios. */
  const fakeHttp = ({ tokenInfo, user }) => ({
    get: async (url, options) => {
      assert.equal(options.headers.Authorization, "Bearer token");
      return url.endsWith("/v1/user/access_token_info") ? tokenInfo : user;
    },
  });

  it("우리 앱의 토큰이면 사용자 정보를 돌려준다", async () => {
    const http = fakeHttp({
      tokenInfo: ok({ id: 1, app_id: KAKAO_APP_ID }),
      user: ok({ id: 1 }),
    });
    assert.deepEqual(await fetchKakaoUser(http, "token"), { id: 1 });
  });

  it("다른 앱의 토큰이거나 발급한 앱을 알 수 없으면 거절한다", async () => {
    for (const data of [{ id: 1, app_id: KAKAO_APP_ID + 1 }, { id: 1 }, null]) {
      const http = fakeHttp({ tokenInfo: ok(data), user: ok({ id: 1 }) });
      await assert.rejects(fetchKakaoUser(http, "token"), /다른 카카오 앱/);
    }
  });

  it("어느 한쪽 조회라도 실패하면 거절한다", async () => {
    const info = ok({ id: 1, app_id: KAKAO_APP_ID });
    const denied = { status: 401, data: { code: -401 } };
    for (const responses of [
      { tokenInfo: denied, user: ok({ id: 1 }) },
      { tokenInfo: info, user: denied },
    ]) {
      await assert.rejects(fetchKakaoUser(fakeHttp(responses), "token"), /401/);
    }
  });
});

describe("trustedKakaoEmail", () => {
  it("유효하고 인증된 이메일만 돌려준다", () => {
    assert.equal(trustedKakaoEmail(account()), "a@example.com");
    assert.equal(trustedKakaoEmail(account({ is_email_verified: false })), undefined);
    assert.equal(trustedKakaoEmail(account({ is_email_valid: false })), undefined);
  });

  it("인증 여부가 없거나 이메일·계정 정보가 없으면 undefined", () => {
    assert.equal(trustedKakaoEmail({ email: "a@example.com" }), undefined);
    assert.equal(trustedKakaoEmail(account({ email: undefined })), undefined);
    assert.equal(trustedKakaoEmail(undefined), undefined);
  });
});

describe("createKakaoUser", () => {
  const uid = "kakao:1";

  it("인증된 이메일과 이름을 넣어 만든다", async () => {
    const auth = fakeAuth();
    await createKakaoUser(auth, { uid, kakaoAccount: account() });
    assert.deepEqual(auth.created, [
      { uid, displayName: "철수", email: "a@example.com" },
    ]);
  });

  it("인증하지 않은 이메일은 넣지 않는다", async () => {
    const auth = fakeAuth();
    await createKakaoUser(auth, {
      uid,
      kakaoAccount: account({ is_email_verified: false }),
    });
    assert.equal(auth.created.length, 1);
    assert.equal(auth.created[0].email, undefined);
  });

  it("같은 이메일의 계정이 이미 있으면 이메일 없이 만든다", async () => {
    const auth = fakeAuth(["a@example.com"]);
    await createKakaoUser(auth, { uid, kakaoAccount: account() });
    assert.deepEqual(auth.created, [{ uid, displayName: "철수" }]);
  });

  it("동의 항목이 없어 계정 정보가 비어도 만든다", async () => {
    const auth = fakeAuth();
    await createKakaoUser(auth, { uid, kakaoAccount: undefined });
    assert.equal(auth.created.length, 1);
    assert.equal(auth.created[0].uid, uid);
  });

  it("다른 오류는 그대로 던진다", async () => {
    let calls = 0;
    const auth = {
      createUser: async () => {
        calls += 1;
        throw authError("auth/internal-error");
      },
    };
    await assert.rejects(createKakaoUser(auth, { uid, kakaoAccount: account() }), {
      code: "auth/internal-error",
    });
    assert.equal(calls, 1);
  });
});

describe("removeUntrustedEmail", () => {
  const run = async (user, kakaoAccount) => {
    const removed = [];
    const result = await removeUntrustedEmail(
      { uid: "kakao:1", email: "a@example.com", providerData: [], ...user },
      { kakaoAccount, removeEmail: async (uid) => removed.push(uid) }
    );
    assert.equal(result, removed.length === 1);
    return result;
  };

  it("카카오에서 인증된 이메일과 같으면 그대로 둔다(대소문자 무시)", async () => {
    assert.equal(await run({}, account()), false);
    assert.equal(await run({}, account({ email: "A@Example.com" })), false);
  });

  it("인증하지 않았거나 유효하지 않은 이메일이면 지운다", async () => {
    assert.equal(await run({}, account({ is_email_verified: false })), true);
    assert.equal(await run({}, account({ is_email_valid: false })), true);
  });

  it("카카오 이메일이 바뀌었거나 더는 알 수 없으면 지운다", async () => {
    assert.equal(await run({}, account({ email: "b@example.com" })), true);
    assert.equal(await run({}, undefined), true);
  });

  it("이메일이 없는 계정과 다른 로그인 수단이 이어진 계정은 건드리지 않는다", async () => {
    const unverified = account({ is_email_verified: false });
    assert.equal(await run({ email: undefined }, unverified), false);
    const google = [{ providerId: "google.com" }];
    assert.equal(await run({ providerData: google }, unverified), false);
  });
});

describe("deleteAuthEmail", () => {
  it("그 계정의 이메일만 지우라고 요청한다", async () => {
    const calls = [];
    const http = { post: async (...args) => calls.push(args) };
    await deleteAuthEmail(http, {
      projectId: "demo",
      accessToken: "token",
      uid: "kakao:1",
    });
    const [[url, body, options]] = calls;
    assert.equal(
      url,
      "https://identitytoolkit.googleapis.com/v1/projects/demo/accounts:update"
    );
    assert.deepEqual(body, { localId: "kakao:1", deleteAttribute: ["EMAIL"] });
    assert.equal(options.headers.Authorization, "Bearer token");
  });

  it("에뮬레이터를 쓸 때는 운영으로 보내지 않는다", async () => {
    const calls = [];
    const http = { post: async (...args) => calls.push(args) };
    await deleteAuthEmail(http, {
      projectId: "demo",
      accessToken: "token",
      uid: "kakao:1",
      emulatorHost: "127.0.0.1:9099",
    });
    const [[url, , options]] = calls;
    assert.equal(
      url,
      "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/projects/demo/accounts:update"
    );
    assert.equal(options.headers.Authorization, "Bearer owner");
  });
});
