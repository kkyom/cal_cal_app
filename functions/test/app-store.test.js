// app-store.js 단위 테스트. Node 내장 node:test로 돈다(npm test).
const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const {
  APIError,
  APIException,
  Environment,
  VerificationException,
  VerificationStatus,
} = require("@apple/app-store-server-library");

const {
  APP_STORE_BUNDLE_ID,
  APP_STORE_ENVIRONMENTS,
  createAppStoreServerAPIClient,
  createSignedDataVerifier,
  describeAppStoreError,
  inFirstEnvironment,
  isOtherEnvironmentNotification,
  isTransactionNotFound,
} = require("../app-store");

// 테스트용 앱 Apple ID. 실제 값과 상관없다.
const TEST_APP_APPLE_ID = 1234567890;

const notFound = () => new APIException(404, APIError.TRANSACTION_ID_NOT_FOUND);

describe("APP_STORE_ENVIRONMENTS", () => {
  it("운영에서 먼저 찾고 다음에 Sandbox에서 찾는다", () => {
    assert.deepEqual(APP_STORE_ENVIRONMENTS, [
      Environment.PRODUCTION,
      Environment.SANDBOX,
    ]);
  });
});

describe("inFirstEnvironment", () => {
  it("운영에서 찾으면 Sandbox는 묻지 않는다", async () => {
    const asked = [];
    const result = await inFirstEnvironment(
      APP_STORE_ENVIRONMENTS,
      async (env) => {
        asked.push(env);
        return `거래@${env}`;
      },
      isTransactionNotFound
    );
    assert.deepEqual(result, {
      environment: Environment.PRODUCTION,
      value: `거래@${Environment.PRODUCTION}`,
    });
    assert.deepEqual(asked, [Environment.PRODUCTION]);
  });

  it("운영에 없는 거래는 Sandbox에서 찾는다(심사자·TestFlight 결제)", async () => {
    const result = await inFirstEnvironment(
      APP_STORE_ENVIRONMENTS,
      async (env) => {
        if (env === Environment.PRODUCTION) throw notFound();
        return "sandbox 거래";
      },
      isTransactionNotFound
    );
    assert.equal(result.environment, Environment.SANDBOX);
    assert.equal(result.value, "sandbox 거래");
  });

  it("없음이 아닌 실패는 Sandbox로 넘어가지 않고 바로 던진다", async () => {
    const asked = [];
    const authError = new APIException(401, null);
    await assert.rejects(
      inFirstEnvironment(
        APP_STORE_ENVIRONMENTS,
        async (env) => {
          asked.push(env);
          throw authError;
        },
        isTransactionNotFound
      ),
      (error) => error === authError
    );
    assert.deepEqual(asked, [Environment.PRODUCTION]);
  });

  it("두 환경 모두 없으면 마지막 실패를 던진다", async () => {
    const errors = [notFound(), notFound()];
    let i = 0;
    await assert.rejects(
      inFirstEnvironment(
        APP_STORE_ENVIRONMENTS,
        async () => {
          throw errors[i++];
        },
        isTransactionNotFound
      ),
      (error) => error === errors[1]
    );
  });

  it("환경 목록이 비어 있으면 오류를 던진다", async () => {
    await assert.rejects(
      inFirstEnvironment([], async () => "x", () => true),
      /환경이 없습니다/
    );
  });
});

describe("isTransactionNotFound", () => {
  it("거래 번호 없음(4040010)만 다음 환경으로 넘긴다", () => {
    assert.equal(isTransactionNotFound(notFound()), true);
    assert.equal(
      isTransactionNotFound(new APIException(400, APIError.INVALID_TRANSACTION_ID)),
      false
    );
    assert.equal(isTransactionNotFound(new APIException(401, null)), false);
    assert.equal(isTransactionNotFound(new Error("network")), false);
    assert.equal(isTransactionNotFound(undefined), false);
  });
});

describe("isOtherEnvironmentNotification", () => {
  it("환경·앱 ID 불일치만 다음 환경으로 넘긴다", () => {
    const of = (status) => new VerificationException(status);
    assert.equal(
      isOtherEnvironmentNotification(of(VerificationStatus.INVALID_ENVIRONMENT)),
      true
    );
    assert.equal(
      isOtherEnvironmentNotification(
        of(VerificationStatus.INVALID_APP_IDENTIFIER)
      ),
      true
    );
    assert.equal(
      isOtherEnvironmentNotification(of(VerificationStatus.VERIFICATION_FAILURE)),
      false
    );
    assert.equal(
      isOtherEnvironmentNotification(of(VerificationStatus.INVALID_CERTIFICATE)),
      false
    );
    assert.equal(isOtherEnvironmentNotification(new Error("x")), false);
  });
});

describe("createSignedDataVerifier", () => {
  it("앱 Apple ID가 있으면 운영 검증기를 만든다(없으면 라이브러리가 막던 문제)", () => {
    assert.doesNotThrow(() =>
      createSignedDataVerifier(Environment.PRODUCTION, {
        appAppleId: TEST_APP_APPLE_ID,
      })
    );
  });

  it("앱 Apple ID가 비어 있으면 운영 검증기를 만들지 않고 이유를 알린다", () => {
    assert.throws(
      () =>
        createSignedDataVerifier(Environment.PRODUCTION, { appAppleId: null }),
      /APP_STORE_APP_APPLE_ID/
    );
  });

  it("Sandbox 검증기는 앱 Apple ID 없이도 만든다", () => {
    assert.doesNotThrow(() =>
      createSignedDataVerifier(Environment.SANDBOX, { appAppleId: null })
    );
  });

  it("certs 폴더의 애플 루트 인증서를 읽는다", () => {
    const verifier = createSignedDataVerifier(Environment.SANDBOX);
    assert.ok(verifier.rootCertificates.length >= 1);
  });
});

// 애플이 서명한 진짜 알림은 만들 수 없어, 서명 확인 뒤에 라이브러리가 하는
// 앱·환경 검사(verifyNotification)를 직접 불러 넘김 판단과 맞는지 본다.
describe("알림 환경 가리기(라이브러리 검사와 맞물림)", () => {
  const verifiers = {
    [Environment.PRODUCTION]: createSignedDataVerifier(Environment.PRODUCTION, {
      appAppleId: TEST_APP_APPLE_ID,
    }),
    [Environment.SANDBOX]: createSignedDataVerifier(Environment.SANDBOX),
  };
  const check = (bundleId, appAppleId, environment) =>
    inFirstEnvironment(
      APP_STORE_ENVIRONMENTS,
      async (env) => {
        verifiers[env].verifyNotification(bundleId, appAppleId, environment);
        return "ok";
      },
      isOtherEnvironmentNotification
    );

  it("운영 알림은 운영 검증기가 받는다", async () => {
    const result = await check(
      APP_STORE_BUNDLE_ID,
      TEST_APP_APPLE_ID,
      Environment.PRODUCTION
    );
    assert.equal(result.environment, Environment.PRODUCTION);
  });

  it("앱 Apple ID가 없는 Sandbox 알림은 Sandbox 검증기가 받는다", async () => {
    const result = await check(
      APP_STORE_BUNDLE_ID,
      undefined,
      Environment.SANDBOX
    );
    assert.equal(result.environment, Environment.SANDBOX);
  });

  it("다른 앱의 알림은 두 환경 모두에서 거절한다", async () => {
    await assert.rejects(
      check("com.example.other", undefined, Environment.SANDBOX),
      (error) =>
        error instanceof VerificationException &&
        error.status === VerificationStatus.INVALID_APP_IDENTIFIER
    );
  });

  it("앱 Apple ID가 다른 운영 알림은 Sandbox로도 통과하지 않는다", async () => {
    await assert.rejects(
      check(APP_STORE_BUNDLE_ID, 999, Environment.PRODUCTION),
      (error) =>
        error instanceof VerificationException &&
        error.status === VerificationStatus.INVALID_ENVIRONMENT
    );
  });
});

describe("createAppStoreServerAPIClient", () => {
  it("시크릿이 하나라도 없으면 이유를 알린다", () => {
    assert.throws(
      () =>
        createAppStoreServerAPIClient(Environment.SANDBOX, {
          APP_STORE_ISSUER_ID: "issuer",
          APP_STORE_KEY_ID: "key",
        }),
      /Secret Manager/
    );
  });
});

describe("describeAppStoreError", () => {
  it("message가 빈 라이브러리 예외도 상태를 적는다", () => {
    assert.equal(
      describeAppStoreError(
        new VerificationException(VerificationStatus.INVALID_ENVIRONMENT)
      ),
      "서명 검증 실패(INVALID_ENVIRONMENT)"
    );
    assert.equal(
      describeAppStoreError(notFound()),
      "App Store Server API 오류(HTTP 404, TRANSACTION_ID_NOT_FOUND)"
    );
    assert.equal(describeAppStoreError(new Error("끊김")), "끊김");
    assert.equal(describeAppStoreError("문자열"), "문자열");
  });
});
