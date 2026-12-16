// App Store 서명 검증기와 Server API 클라이언트를 만들고, 거래가 운영과
// Sandbox 가운데 어느 쪽 것인지 가린다.
//
// 운영 앱에서도 결제가 Sandbox로 오는 경우가 있다. 심사자의 결제와 TestFlight
// 결제가 그렇다. 그래서 환경을 하나로 고정하지 않고 운영에서 먼저 찾고, 없으면
// Sandbox에서 다시 찾는다(애플이 권하는 순서).
const fs = require("fs");
const path = require("path");
const {
  APIError,
  APIException,
  AppStoreServerAPIClient,
  Environment,
  SignedDataVerifier,
  VerificationException,
  VerificationStatus,
} = require("@apple/app-store-server-library");

// 이 앱의 번들 ID. App Store Connect에 등록한 값과 반드시 일치해야 하며,
// SignedDataVerifier가 이 값과 다른 앱의 트랜잭션을 자동으로 거부한다.
const APP_STORE_BUNDLE_ID = "com.kyom.calCalApp";

// App Store Connect > 앱 정보 > 일반 정보의 Apple ID(숫자). 운영 서명을
// 검증할 때 꼭 필요하다(라이브러리가 이 값 없이는 운영 검증기를 만들지 않는다).
// 공개된 값이라 비밀이 아니고, 앱을 다른 계정으로 옮겨도 바뀌지 않는다.
// TODO(출시 전): 값을 넣는다. 비어 있으면 결제 확인과 서버 알림이 모두 실패한다.
const APP_STORE_APP_APPLE_ID = null;

// 찾는 순서. 운영에서 먼저 찾고, 없으면 Sandbox에서 찾는다.
const APP_STORE_ENVIRONMENTS = Object.freeze([
  Environment.PRODUCTION,
  Environment.SANDBOX,
]);

/**
 * 애플 루트 인증서(DER, .cer)를 functions/certs/에서 읽어온다.
 * https://www.apple.com/certificateauthority/ 에서 다운로드해 넣어야 한다
 * (AppleRootCA-G3.cer 등). 아직 준비되지 않았다면 여기서 명확한 에러로 막는다.
 */
function loadAppleRootCertificates(certsDir = path.join(__dirname, "certs")) {
  if (!fs.existsSync(certsDir)) {
    throw new Error(
      "functions/certs/ 가 없습니다. https://www.apple.com/certificateauthority/ 에서 " +
        "애플 루트 인증서(.cer)를 받아 그 폴더에 넣어주세요."
    );
  }
  const files = fs
    .readdirSync(certsDir)
    .filter((f) => f.toLowerCase().endsWith(".cer"));
  if (files.length === 0) {
    throw new Error("functions/certs/에 .cer 파일이 없습니다.");
  }
  return files.map((f) => fs.readFileSync(path.join(certsDir, f)));
}

/**
 * [environment] 환경의 서명 검증기를 만든다. 운영이면 앱 Apple ID가 있어야 한다.
 * 라이브러리는 null을 '값 있음'으로 보고 통과시킨 뒤 모든 운영 알림을 거부하므로,
 * 비어 있으면 여기서 먼저 분명한 오류로 막는다.
 */
function createSignedDataVerifier(
  environment,
  {
    appAppleId = APP_STORE_APP_APPLE_ID,
    rootCertificates = loadAppleRootCertificates(),
  } = {}
) {
  const isProduction = environment === Environment.PRODUCTION;
  if (isProduction && appAppleId == null) {
    throw new Error(
      "APP_STORE_APP_APPLE_ID가 비어 있어 운영 결제를 검증할 수 없습니다. " +
        "functions/app-store.js에 App Store Connect의 앱 Apple ID를 넣어주세요."
    );
  }
  return new SignedDataVerifier(
    rootCertificates,
    true, // enableOnlineChecks: 인증서 폐기 여부까지 온라인으로 확인
    environment,
    APP_STORE_BUNDLE_ID,
    isProduction ? appAppleId : undefined
  );
}

// 검증기는 확인한 공개 키를 안에 기억해 두므로 환경마다 하나를 다시 쓴다.
const verifierCache = new Map();

function signedDataVerifierFor(environment) {
  let verifier = verifierCache.get(environment);
  if (!verifier) {
    verifier = createSignedDataVerifier(environment);
    verifierCache.set(environment, verifier);
  }
  return verifier;
}

/** Secret Manager에 보관한 In-App Purchase 키(Issuer ID/Key ID/.p8)로 클라이언트 생성. */
function createAppStoreServerAPIClient(environment, env = process.env) {
  const issuerId = env.APP_STORE_ISSUER_ID;
  const keyId = env.APP_STORE_KEY_ID;
  const signingKey = env.APP_STORE_PRIVATE_KEY;
  if (!issuerId || !keyId || !signingKey) {
    throw new Error(
      "APP_STORE_ISSUER_ID / APP_STORE_KEY_ID / APP_STORE_PRIVATE_KEY가 " +
        "설정되지 않았습니다. Secret Manager에 값을 넣었는지 확인하세요."
    );
  }
  return new AppStoreServerAPIClient(
    // Secret Manager에 .p8 내용을 한 줄로 넣었을 경우를 대비해 \n을 복원.
    signingKey.replace(/\\n/g, "\n"),
    keyId,
    issuerId,
    APP_STORE_BUNDLE_ID,
    environment
  );
}

/**
 * [environments]를 차례로 [attempt]해 처음 성공한 환경과 결과를 돌려준다.
 * 실패가 [shouldTryNext]에 맞으면 다음 환경으로 넘어가고, 그 밖의 실패는 바로
 * 던진다. 모든 환경에서 넘어가는 실패가 나면 마지막 실패를 던진다.
 */
async function inFirstEnvironment(environments, attempt, shouldTryNext) {
  let lastError = new Error("확인할 App Store 환경이 없습니다.");
  for (const environment of environments) {
    try {
      return { environment, value: await attempt(environment) };
    } catch (error) {
      if (!shouldTryNext(error)) throw error;
      lastError = error;
    }
  }
  throw lastError;
}

/** 그 환경에 없는 거래 번호다. Sandbox 거래를 운영에서 찾으면 이 답이 온다. */
function isTransactionNotFound(error) {
  return (
    error instanceof APIException &&
    error.apiError === APIError.TRANSACTION_ID_NOT_FOUND
  );
}

/**
 * 서명은 맞지만 다른 환경의 알림이다. 운영 검증기는 환경보다 앱 Apple ID를
 * 먼저 보는데, Sandbox 알림에는 그 값이 없어 INVALID_APP_IDENTIFIER가 먼저
 * 난다. 그래서 둘 다 다음 환경으로 넘긴다. 마지막 Sandbox 검증기가 번들 ID와
 * 환경을 다시 보므로 다른 앱의 알림은 거기서 걸러진다.
 */
function isOtherEnvironmentNotification(error) {
  return (
    error instanceof VerificationException &&
    (error.status === VerificationStatus.INVALID_ENVIRONMENT ||
      error.status === VerificationStatus.INVALID_APP_IDENTIFIER)
  );
}

/**
 * 로그용 설명. 라이브러리의 두 예외는 message가 비어 있어 그대로 찍으면
 * 아무것도 남지 않는다.
 */
function describeAppStoreError(error) {
  if (error instanceof VerificationException) {
    const status = VerificationStatus[error.status] ?? error.status;
    return `서명 검증 실패(${status})`;
  }
  if (error instanceof APIException) {
    const code = APIError[error.apiError] ?? error.apiError;
    return `App Store Server API 오류(HTTP ${error.httpStatusCode}, ${code})`;
  }
  return error?.message || String(error);
}

module.exports = {
  APP_STORE_BUNDLE_ID,
  APP_STORE_APP_APPLE_ID,
  APP_STORE_ENVIRONMENTS,
  loadAppleRootCertificates,
  createSignedDataVerifier,
  signedDataVerifierFor,
  createAppStoreServerAPIClient,
  inFirstEnvironment,
  isTransactionNotFound,
  isOtherEnvironmentNotification,
  describeAppStoreError,
};
