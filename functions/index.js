const functions = require("firebase-functions/v1");
const axios = require("axios");
const admin = require("firebase-admin");
const crypto = require("crypto");
const {
  describeAppStoreError,
  findVerifiedTransaction,
  verifyNotification,
} = require("./app-store");
const {
  appleRefreshTokenRef,
  readAppleRefreshToken,
  saveAppleRefreshToken,
} = require("./apple-refresh-token");
const {
  createKakaoUser,
  deleteAuthEmail,
  fetchKakaoUser,
  removeUntrustedEmail,
} = require("./kakao-user");
const {
  MEAL_REMINDER_SCHEDULE,
  assignTokenOwners,
  mealReminderMessage,
  mealReminderSlotAt,
  mealSlotHasRecord,
  uidsSharingTokens,
} = require("./meal-reminder");
const {
  NICKNAME_MAX_LEN,
  claimNickname,
  isUsableNicknameId,
  nicknameReservationsOf,
  normalizeNickname,
} = require("./nickname");
const {
  decideScanQuota,
  isSubscriptionActive,
  shouldApplyTransaction,
  subscriptionFromTransaction,
} = require("./subscription-status");
const { loadDataset } = require("./food-dataset");
const { MAX_QUERY_LENGTH, searchFoodForClient } = require("./food-search");
const {
  POPULAR_FOODS_SCHEDULE,
  createPopularFoodsCache,
  findPopularFoods,
  withRecordBadges,
} = require("./popular-foods");

if (!admin.apps.length) {
  admin.initializeApp();
}

// 로그인 전에도 부를 수 있는 함수의 인스턴스 상한. 정하지 않으면 3,000개까지 늘어,
// 누가 반복해서 부르면 요금이 크게 나온다. 1세대 함수는 인스턴스 하나가 요청을
// 하나씩 처리하므로 이 값이 곧 동시에 처리하는 요청 수다. 넘친 요청은 자리가 날
// 때까지 기다리다 실패하니(429), 사용자가 늘어 429가 보이면 올린다.
const SEARCH_FOOD_MAX_INSTANCES = 20;
const KAKAO_SIGN_IN_MAX_INSTANCES = 10;
// 이 두 함수는 App Check도 강제한다. 우리 앱이 아닌 곳에서 온 요청은 함수 본문에
// 들어오기 전에 401로 거절돼, 상한의 자리를 오래 차지하지 못한다. 디버그 빌드는
// 디버그 토큰을 콘솔에 등록해야 쓸 수 있다(docs/DEVELOPMENT.md의 App Check).

// --- 음식 검색 ---
// 검색 로직(고정 → 순위 → 같은 식품 합치기)은 food-search.js에 있다.
// 여기에는 함수 등록과 요청 처리만 둔다.

/** 클라이언트의 기존 파서가 읽을 수 있는 형태로 감싼다. */
function wrapItemsAsClientBody(items) {
  return {
    response: {
      header: { resultCode: "00", resultMsg: "OK" },
      body: { items },
    },
  };
}

// "많이 기록한 음식" 뱃지를 붙일 식품코드 목록. updatePopularFoods가 하루 한 번
// 새로 쓰고, searchFood는 메모리에 두고 읽는다(규칙은 popular-foods.js).
const popularFoodsRef = () =>
  admin.firestore().collection("foodStats").doc("popular");
const popularFoods = createPopularFoodsCache({
  load: async () => (await popularFoodsRef().get()).data()?.codes ?? [],
  onError: (error) =>
    console.error("[search] 뱃지 목록 읽기 실패:", error?.message ?? error),
});
// 목록이 아직 없을 때 기다리는 상한. 미리 깨우기에서 대개 끝나 있어, 검색은
// 깨우기 없이 바로 들어온 때만 기다린다.
const BADGE_WAIT_WARMUP_MS = 1000;
const BADGE_WAIT_SEARCH_MS = 300;

exports.searchFood = functions
  .region("asia-northeast3")
  // 식품 데이터 전체(약 35만 건)를 메모리에 올리므로 기본 256MB로는 부족하다.
  .runWith({
    memory: "512MB",
    maxInstances: SEARCH_FOOD_MAX_INSTANCES,
    enforceAppCheck: true,
  })
  .https.onCall(async (data) => {
  // 미리 깨우기: 앱이 켜질 때와 검색 화면에 들어올 때 앱이 보낸다. 검색은
  // 하지 않고 데이터만 메모리에 올려, 뒤이은 첫 검색이 적재를 기다리지
  // 않게 한다. 이미 올라와 있으면 바로 끝난다.
  if (data?.warmup === true) {
    const warmupStart = Date.now();
    try {
      loadDataset();
    } catch (error) {
      console.error("[search] 식품 데이터 적재 실패(미리 깨우기):", error);
      throw new functions.https.HttpsError(
        "unavailable",
        "식품 정보를 불러오지 못했습니다."
      );
    }
    const datasetMs = Date.now() - warmupStart;
    await popularFoods.get(BADGE_WAIT_WARMUP_MS);
    console.log("[timing] searchFood 미리 깨우기", {
      datasetMs,
      totalMs: Date.now() - warmupStart,
    });
    return { warmed: true };
  }

  const query = (
    data?.query ??
    data?.searchQuery ??
    data?.data?.query ??
    data?.data?.searchQuery ??
    ""
  )
    .toString()
    .trim()
    .slice(0, MAX_QUERY_LENGTH);
  if (!query) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "검색어를 입력해주세요."
    );
  }

  const handlerStart = Date.now();
  try {
    const items = withRecordBadges(
      searchFoodForClient(query),
      await popularFoods.get(BADGE_WAIT_SEARCH_MS)
    );
    console.log("[timing] searchFood 전체 처리 시간", {
      query,
      totalMs: Date.now() - handlerStart,
      itemCount: items.length,
    });
    return wrapItemsAsClientBody(items);
  } catch (error) {
    // 데이터 파일이 없거나 깨진 경우뿐이다(배포 누락 등). 클라이언트는
    // "결과 없음"이 아니라 "불러오지 못했어요 / 다시 시도"를 띄운다.
    // 원인(서버 파일 경로 등)은 로그에만 남기고 응답에는 싣지 않는다.
    console.error("[search] 식품 데이터 검색 실패:", error);
    throw new functions.https.HttpsError(
      "unavailable",
      "식품 정보를 불러오지 못했습니다."
    );
  }
});

/**
 * 매일 새벽 최근 30일의 식사 기록을 음식별로 세어, 검색 결과에 "많이 기록한
 * 음식" 뱃지를 붙일 식품코드 목록을 foodStats/popular에 쓴다. 무엇을 세고 몇 개를
 * 고르는지는 popular-foods.js가 정한다.
 *
 * 더하고 빼는 대신 매번 새로 세므로 기록을 고치거나 지워도 어긋나지 않는다.
 * 저장하는 것은 식품코드뿐이고, 누가 기록했는지는 남기지 않는다.
 */
exports.updatePopularFoods = functions
  .region("asia-northeast3")
  .runWith({ timeoutSeconds: 540, memory: "512MB" })
  .pubsub.schedule(POPULAR_FOODS_SCHEDULE)
  .timeZone("Asia/Seoul")
  // 새로 세는 일이라 두 번 돌아도 결과가 같다.
  .retryConfig({ retryCount: 1 })
  .onRun(async () => {
    const { codes, days, foods } = await findPopularFoods(
      admin.firestore(),
      new Date()
    );
    await popularFoodsRef().set({
      codes,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    console.log("많이 기록한 음식 집계", {
      days,
      foods,
      popular: codes.length,
    });
    return null;
  });

/**
 * 카카오 로그인 커스텀 토큰 발급.
 *
 * Firebase Auth는 카카오를 기본 제공업체로 지원하지 않으므로, 클라이언트에서
 * 카카오 SDK로 로그인해 얻은 액세스 토큰을 이 함수로 전달하면:
 *   1) 카카오 API로 액세스 토큰이 유효하고 우리 앱에서 발급됐는지 확인하고
 *   2) 카카오 회원번호 기반의 고정 uid(`kakao:{id}`)로 Firebase 사용자를 조회/생성한 뒤
 *   3) 해당 uid의 Firebase 커스텀 토큰을 발급해 반환한다.
 * 클라이언트는 반환된 커스텀 토큰으로 `signInWithCustomToken`을 호출해 로그인한다.
 */
exports.kakaoSignIn = functions
  .region("asia-northeast3")
  .runWith({
    maxInstances: KAKAO_SIGN_IN_MAX_INSTANCES,
    enforceAppCheck: true,
  })
  .https.onCall(async (data) => {
    const accessToken = (
      data?.accessToken ??
      data?.data?.accessToken ??
      ""
    )
      .toString()
      .trim();

    if (!accessToken) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "카카오 액세스 토큰이 필요합니다."
      );
    }

    let kakaoUser;
    try {
      kakaoUser = await fetchKakaoUser(axios, accessToken);
    } catch (error) {
      console.error("카카오 토큰 검증 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "unauthenticated",
        "카카오 액세스 토큰 검증에 실패했습니다."
      );
    }

    const kakaoId = kakaoUser?.id;
    if (!kakaoId) {
      throw new functions.https.HttpsError(
        "internal",
        "카카오 사용자 ID를 확인할 수 없습니다."
      );
    }

    const uid = `kakao:${kakaoId}`;
    const kakaoAccount = kakaoUser.kakao_account;
    const auth = admin.auth();
    let user;
    try {
      user = await auth.getUser(uid).catch((error) => {
        if (error.code === "auth/user-not-found") return null;
        throw error;
      });
      if (!user) await createKakaoUser(auth, { uid, kakaoAccount });
    } catch (error) {
      console.error("카카오 Firebase 사용자 조회/생성 실패:", error);
      throw new functions.https.HttpsError(
        "internal",
        "사용자 생성 중 문제가 발생했습니다."
      );
    }

    if (user) {
      try {
        const removed = await removeUntrustedEmail(user, {
          kakaoAccount,
          removeEmail: async () => {
            const { access_token: accessToken } =
              await admin.app().options.credential.getAccessToken();
            await deleteAuthEmail(axios, {
              projectId: process.env.GCLOUD_PROJECT,
              accessToken,
              uid,
              emulatorHost: process.env.FIREBASE_AUTH_EMULATOR_HOST,
            });
          },
        });
        if (removed) console.log("인증 안 된 카카오 이메일 삭제", { uid });
      } catch (error) {
        // 로그인은 막지 않는다. 다음 로그인 때 다시 시도한다.
        console.error(
          "카카오 이메일 정리 실패:",
          error?.response?.data?.error?.message ?? error?.message ?? error
        );
      }
    }

    const customToken = await auth.createCustomToken(uid);
    return { customToken };
  });

/**
 * 닉네임 수정.
 * `nicknames/{normalized}` 컬렉션을 고유 인덱스로 써서 트랜잭션으로
 * 원자적 중복확인 + 반영을 하고, 기존 닉네임의 인덱스는 해제한다(nickname.js).
 * 클라이언트는 타이핑 중엔 `nicknames/{normalized}` 문서를 직접 읽어
 * (firestore.rules에서 읽기 허용) 가벼운 실시간 중복 힌트를 보여주고,
 * 실제 저장은 항상 이 함수를 거쳐 경합 상황에서도 중복을 막는다.
 */
exports.updateNickname = functions
  .region("asia-northeast3")
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const uid = context.auth.uid;
    const nickname = String(data?.nickname ?? "").trim();
    if (!nickname || nickname.length > NICKNAME_MAX_LEN) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        `닉네임을 1~${NICKNAME_MAX_LEN}자로 입력해 주세요.`
      );
    }
    if (!isUsableNicknameId(normalizeNickname(nickname))) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "닉네임에 쓸 수 없는 글자가 있어요."
      );
    }

    try {
      const claimed = await claimNickname(admin.firestore(), {
        uid,
        nickname,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      if (!claimed) {
        throw new functions.https.HttpsError(
          "already-exists",
          "이미 사용 중인 닉네임이에요."
        );
      }

      await admin.auth().updateUser(uid, { displayName: nickname });
      console.log("닉네임 수정 완료", { uid });
      return { ok: true };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("닉네임 수정 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "닉네임 수정 중 문제가 발생했습니다."
      );
    }
  });

// --- Apple 로그인 토큰 관리 (탈퇴 시 revoke 용) -----------------
// Apple Sign in with Apple 가이드라인상, 앱이 계정 삭제를 지원하면
// 삭제 시점에 Apple 쪽 토큰도 revoke해야 한다. authorizationCode는
// 1회용·5분 제한이라 탈퇴 시점엔 이미 쓸 수 없으므로, 로그인 직후
// refresh_token으로 교환해 서버만 보는 appleRefreshTokens/{uid}에 저장해뒀다가
// 탈퇴 시 사용한다(apple-refresh-token.js).

const APPLE_BUNDLE_ID = "com.kyom.calCalApp";
const APPLE_TEAM_ID = "3LDWS3M88X";

function base64url(input) {
  return Buffer.from(input).toString("base64url");
}

/** Secret Manager에 보관한 Sign in with Apple 키(.p8)로 client_secret JWT 생성. */
function createAppleClientSecret() {
  const keyId = process.env.APPLE_SIGNIN_KEY_ID;
  const privateKey = process.env.APPLE_SIGNIN_PRIVATE_KEY;
  if (!keyId || !privateKey) {
    throw new Error(
      "APPLE_SIGNIN_KEY_ID / APPLE_SIGNIN_PRIVATE_KEY가 설정되지 않았습니다. " +
        "Secret Manager에 값을 넣었는지 확인하세요."
    );
  }
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "ES256", kid: keyId };
  const payload = {
    iss: APPLE_TEAM_ID,
    iat: now,
    // 매 요청마다 새로 만들어 바로 쓰므로 길게 잡을 필요 없다.
    exp: now + 300,
    aud: "https://appleid.apple.com",
    sub: APPLE_BUNDLE_ID,
  };
  const signingInput =
    `${base64url(JSON.stringify(header))}.` +
    base64url(JSON.stringify(payload));
  const signature = crypto.sign("sha256", Buffer.from(signingInput), {
    // Secret Manager에 .p8 내용을 한 줄로 넣었을 경우를 대비해 \n을 복원.
    key: privateKey.replace(/\\n/g, "\n"),
    dsaEncoding: "ieee-p1363",
  });
  return `${signingInput}.${base64url(signature)}`;
}

/**
 * 애플 로그인 직후 클라이언트가 호출. authorizationCode를 Apple 토큰
 * 엔드포인트와 교환해 refresh_token을 받아 appleRefreshTokens/{uid}에 저장한다.
 * 실패해도 로그인 자체를 막을 필요는 없으므로 클라이언트에서 best-effort로
 * 처리한다.
 */
exports.registerAppleRefreshToken = functions
  .region("asia-northeast3")
  .runWith({ secrets: ["APPLE_SIGNIN_KEY_ID", "APPLE_SIGNIN_PRIVATE_KEY"] })
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const authorizationCode = data?.authorizationCode;
    if (!authorizationCode || typeof authorizationCode !== "string") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "authorizationCode가 필요합니다."
      );
    }

    try {
      const response = await axios.post(
        "https://appleid.apple.com/auth/token",
        new URLSearchParams({
          grant_type: "authorization_code",
          code: authorizationCode,
          client_id: APPLE_BUNDLE_ID,
          client_secret: createAppleClientSecret(),
        }).toString(),
        { headers: { "Content-Type": "application/x-www-form-urlencoded" } }
      );
      const refreshToken = response.data?.refresh_token;
      if (!refreshToken) {
        throw new Error("Apple 응답에 refresh_token이 없습니다.");
      }
      await saveAppleRefreshToken(admin.firestore(), {
        uid: context.auth.uid,
        refreshToken,
      });
      console.log("Apple refresh token 저장 완료", { uid: context.auth.uid });
      return { ok: true };
    } catch (error) {
      console.error(
        "Apple refresh token 등록 실패:",
        error?.response?.data ?? error?.message ?? error
      );
      throw new functions.https.HttpsError(
        "internal",
        "Apple 로그인 토큰 등록에 실패했습니다."
      );
    }
  });

/**
 * 회원 탈퇴.
 * 1) 호출자의 Firestore `users/{uid}` 및 `meals` 하위 문서,
 *    그리고 uid를 참조하는 문서(nicknames, appAccountTokens,
 *    nutritionScanQuota, appleRefreshTokens)를 삭제하고
 * 2) Firebase Auth 사용자를 Admin SDK로 삭제한다.
 * subscriptions/{uid}는 전자상거래법상 결제 기록 보존 의무 때문에 남겨둔다.
 * Apple 로그인 사용자는 저장해둔 refresh_token으로 Apple 쪽 토큰도 revoke한다
 * (Sign in with Apple 가이드라인 요구사항). revoke 실패는 탈퇴 자체를 막지 않는다.
 * 클라이언트는 로그인된 상태에서 호출한 뒤, 로컬 소셜 세션을 정리하면 된다.
 */
exports.deleteAccount = functions
  .region("asia-northeast3")
  .runWith({ secrets: ["APPLE_SIGNIN_KEY_ID", "APPLE_SIGNIN_PRIVATE_KEY"] })
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }

    const uid = context.auth.uid;
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);

    try {
      const [mealsSnap, dataSnap, nicknamesSnap, userSnap] = await Promise.all([
        userRef.collection("meals").get(),
        userRef.collection("data").get(),
        nicknameReservationsOf(db, uid).get(),
        userRef.get(),
      ]);
      const userData = userSnap.data();
      // 아래에서 문서를 지우기 전에, 그리고 사용자 문서를 읽은 뒤에 읽어야 한다.
      const appleRefreshToken = await readAppleRefreshToken(db, {
        uid,
        userSnap,
      });

      let batch = db.batch();
      let ops = 0;

      const commitIfNeeded = async (force = false) => {
        if (ops === 0) return;
        if (!force && ops < 400) return;
        await batch.commit();
        batch = db.batch();
        ops = 0;
      };

      for (const doc of [
        ...mealsSnap.docs,
        ...dataSnap.docs,
        ...nicknamesSnap.docs,
      ]) {
        batch.delete(doc.ref);
        ops += 1;
        await commitIfNeeded();
      }

      const appAccountToken = userData?.appAccountToken;
      if (appAccountToken) {
        batch.delete(db.collection("appAccountTokens").doc(appAccountToken));
        ops += 1;
        await commitIfNeeded();
      }

      batch.delete(db.collection(NUTRITION_SCAN_QUOTA_COLLECTION).doc(uid));
      ops += 1;
      await commitIfNeeded();

      // 토큰과 사용자 문서는 한 배치로 함께 지운다. 하나만 지워진 채 멈추면 다시
      // 탈퇴할 때 Apple 연결을 끊지 못한다.
      batch.delete(appleRefreshTokenRef(db, uid));
      batch.delete(userRef);
      ops += 2;
      await commitIfNeeded(true);

      if (appleRefreshToken) {
        try {
          await axios.post(
            "https://appleid.apple.com/auth/revoke",
            new URLSearchParams({
              client_id: APPLE_BUNDLE_ID,
              client_secret: createAppleClientSecret(),
              token: appleRefreshToken,
              token_type_hint: "refresh_token",
            }).toString(),
            { headers: { "Content-Type": "application/x-www-form-urlencoded" } }
          );
          console.log("Apple 토큰 revoke 완료", { uid });
        } catch (error) {
          // revoke 실패는 탈퇴 자체를 막지 않는다 (이미 만료/철회된 토큰일 수 있음).
          console.error(
            "Apple 토큰 revoke 실패(탈퇴는 계속 진행):",
            error?.response?.data ?? error?.message ?? error
          );
        }
      }

      await admin.auth().deleteUser(uid);
      console.log("회원 탈퇴 완료", { uid });
      return { ok: true };
    } catch (error) {
      console.error("회원 탈퇴 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "회원 탈퇴 처리 중 문제가 발생했습니다."
      );
    }
  });

// --- 영양성분표 인식 (Gemini 3.1 Flash-Lite) -----------------
// gemini-2.5-flash-lite는 작은 kcal 숫자를 자주 놓쳤고,
// gemini-2.5-flash는 이 프로젝트에 더 이상 제공되지 않아(404) 쓸 수 없다.
// 3.1세대 lite로 올려 비용 부담은 적게 유지하면서 인식률 개선을 노린다.

const GEMINI_MODEL = "gemini-3.1-flash-lite";
const GEMINI_URL = `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent`;
const MAX_IMAGE_BYTES = 4 * 1024 * 1024; // callable 페이로드·비용 상한

// 생각(thinking) 수준을 직접 고정한다. 3.1 Flash-Lite는 기본값이 minimal이라
// 지금은 결과가 같지만, 모델마다 기본값이 달라(예: 3.5 Flash는 MEDIUM) 모델만
// 바꾸면 비용과 대기 시간이 몇 배로 늘 수 있다. 2026-12-16 성분표 실측:
// minimal 생각 토큰 0·약 2.5초, high 생각 토큰 610·약 17초, 인식 결과는 같았다.
const GEMINI_THINKING_CONFIG = { thinkingLevel: "minimal" };

const NUTRITION_LABEL_PROMPT = `You read a Korean packaged-food nutrition facts label (영양성분표) from a photo.
Return ONLY JSON with this exact schema:
{
  "name": string|null,
  "kcal": number|null,
  "carb": number|null,
  "protein": number|null,
  "fat": number|null,
  "fiber": number|null,
  "isPerHundred": boolean,
  "isPerPiece": boolean,
  "basisLabel": string|null,
  "basisAmount": number|null,
  "basisUnit": "g"|"ml"|"개"|"봉"|"봉지"|"포"|"팩"|null,
  "totalContentAmount": number|null,
  "totalContentUnit": "g"|"ml"|null
}

Rules:
- carb/protein/fat/fiber are grams as printed on the label. carb is total carbohydrate BEFORE subtracting fiber.
- fat means 지방 only. Do NOT use 포화지방 or 트랜스지방 as fat.
- Ignore % daily values (1일 영양성분 기준치).
- Priority for nutrient basis:
  1) If the label shows "100g당", "100그램당", or "100ml당" (e.g. "100그램당 열량(kcal) 250"), set isPerHundred=true, isPerPiece=false, basisAmount=100, basisUnit accordingly. Nutrient numbers are per 100 unit. kcal MUST be that header energy.
  2) Else if individually wrapped / per-piece text appears such as "1개당", "1봉당", "1봉지당", "1포당", "1팩당" (e.g. "1봉당 80kcal", "1개당 20g 100kcal"), set isPerPiece=true, isPerHundred=false. In this case carb/protein/fat/fiber/kcal are for ONE piece (same basis as that header). Set basisLabel to the matched text like "1개당"/"1봉당". If piece weight is given (e.g. 20g), basisAmount=that weight and basisUnit=g/ml; otherwise basisAmount=1 and basisUnit=개/봉/포/etc. kcal MUST be the per-piece energy.
  3) Else nutrient numbers are for 총 내용량: isPerHundred=false, isPerPiece=false, basisAmount=totalContentAmount, basisUnit=totalContentUnit, kcal for that amount.
- totalContentAmount is 총 내용량 when present (package total), even for per-piece labels.
- Prefer 1회 제공량 only when none of the above apply.
- name is product name if visible; otherwise null.
- kcal is required whenever any energy number is visible near 열량/칼로리/에너지 on the label — always extract it, even if the layout is unusual (line-wrapped, parenthesized unit like "열량(kcal)", or written as "약 250kcal"). Only use null for kcal if no energy number appears anywhere on the label.
- Use null for unreadable fields. Numbers must be non-negative plain numbers (no unit suffix).`;

// 위 프롬프트의 JSON 형식을 Gemini 구조화 출력(responseSchema)으로도
// 강제한다. 필드 이름이 바뀌거나 형식이 어긋나 해석에 실패하는 일을 줄인다.
// 필드를 바꿀 때는 프롬프트와 lib/nutrition_label_ocr.dart의 fromAiMap도
// 함께 맞춰야 한다.
const nullableNumber = { type: "NUMBER", nullable: true };
const NUTRITION_LABEL_RESPONSE_SCHEMA = {
  type: "OBJECT",
  properties: {
    name: { type: "STRING", nullable: true },
    kcal: nullableNumber,
    carb: nullableNumber,
    protein: nullableNumber,
    fat: nullableNumber,
    fiber: nullableNumber,
    isPerHundred: { type: "BOOLEAN" },
    isPerPiece: { type: "BOOLEAN" },
    basisLabel: { type: "STRING", nullable: true },
    basisAmount: nullableNumber,
    basisUnit: {
      type: "STRING",
      format: "enum",
      enum: ["g", "ml", "개", "봉", "봉지", "포", "팩"],
      nullable: true,
    },
    totalContentAmount: nullableNumber,
    totalContentUnit: {
      type: "STRING",
      format: "enum",
      enum: ["g", "ml"],
      nullable: true,
    },
  },
  required: [
    "name",
    "kcal",
    "carb",
    "protein",
    "fat",
    "fiber",
    "isPerHundred",
    "isPerPiece",
    "basisLabel",
    "basisAmount",
    "basisUnit",
    "totalContentAmount",
    "totalContentUnit",
  ],
};

// --- 무료 사용량 제한 ---
// scanDate/scanCount는 `nutritionScanQuota/{uid}`에 Admin SDK로만 쓴다.
// (firestore.rules에서 클라이언트 쓰기를 막아, 클라이언트가 직접 횟수를
// 조작할 수 없게 한다.) 구독 중인지는 이 문서가 아니라 `subscriptions/{uid}`
// (isPro, expiresAt)를 직접 읽어 정한다(subscription-status.js). 예전 문서에
// 남은 tier 필드는 더 이상 보지 않는다.
const NUTRITION_SCAN_QUOTA_COLLECTION = "nutritionScanQuota";
// lib/nutrition_scan_quota.dart의 kFreeDailyScanLimit과 같아야 한다. 이 값을 바꿔
// 배포하면 이미 나가 있는 앱(옛 한도를 화면에 보여 주는)에도 바로 적용되므로,
// 배포는 새 한도를 담은 앱 출시에 맞춘다.
const FREE_DAILY_SCAN_LIMIT = 3;

/** Asia/Seoul 기준 오늘 날짜(YYYY-MM-DD). 하루 한도 리셋 기준. */
function todayInSeoul() {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Seoul" }).format(
    new Date()
  );
}

/**
 * 하루 무료 한도를 확인하고, 통과하면 원자적으로 1 증가시킨다. 구독 중
 * (subscriptions/{uid}의 isPro가 켜져 있고 만료일이 지나지 않음)이면 세지
 * 않는다. 한도 초과 시 resource-exhausted를 던진다.
 *
 * 차감했으면 그 날짜(scanDate)를, 구독 중이라 차감하지 않았으면 null을
 * 돌려준다. [refundNutritionScanQuota]가 같은 날짜일 때만 되돌리는 데 쓴다.
 */
async function consumeNutritionScanQuota(uid) {
  const db = admin.firestore();
  const quotaRef = db.collection(NUTRITION_SCAN_QUOTA_COLLECTION).doc(uid);
  const subscriptionRef = db.collection("subscriptions").doc(uid);
  const today = todayInSeoul();

  return db.runTransaction(async (tx) => {
    const [quotaSnap, subscriptionSnap] = await tx.getAll(
      quotaRef,
      subscriptionRef
    );
    const decision = decideScanQuota({
      quotaData: quotaSnap.exists ? quotaSnap.data() : null,
      subscriptionData: subscriptionSnap.exists ? subscriptionSnap.data() : null,
      today,
      nowMillis: Date.now(),
      limit: FREE_DAILY_SCAN_LIMIT,
    });
    if (decision.kind === "unlimited") return null;
    if (decision.kind === "exhausted") {
      throw new functions.https.HttpsError(
        "resource-exhausted",
        `무료 이용은 하루 ${FREE_DAILY_SCAN_LIMIT}회까지예요. 내일 다시 시도해 주세요.`
      );
    }

    tx.set(
      quotaRef,
      { scanDate: today, scanCount: decision.nextCount },
      { merge: true }
    );
    return today;
  });
}

/**
 * Gemini가 오류로 응답했거나 네트워크·시간 초과로 결과를 못 받았을 때
 * [consumeNutritionScanQuota]로 차감한 1회를 되돌린다. 이런 실패는
 * Gemini 비용이 (거의) 나가지 않았는데 사용자 횟수만 줄어드는 경우다.
 *
 * 차감한 날짜([scanDate])와 지금 문서의 날짜가 같을 때만 되돌린다 —
 * 자정을 넘겨 새 날의 횟수를 깎는 일을 막는다. 실패해도 원래 오류를
 * 가리지 않도록 예외는 로그만 남긴다.
 */
async function refundNutritionScanQuota(uid, scanDate) {
  if (!scanDate) return;
  const db = admin.firestore();
  const quotaRef = db.collection(NUTRITION_SCAN_QUOTA_COLLECTION).doc(uid);
  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(quotaRef);
      const data = snap.exists ? snap.data() : {};
      if (data.scanDate !== scanDate) return;
      const count = data.scanCount || 0;
      if (count <= 0) return;
      tx.update(quotaRef, { scanCount: count - 1 });
    });
  } catch (error) {
    console.error("스캔 횟수 환불 실패:", error?.message ?? error);
  }
}

function extractGeminiJsonText(data) {
  const parts = data?.candidates?.[0]?.content?.parts;
  if (!Array.isArray(parts)) return null;
  const text = parts
    .map((p) => (typeof p?.text === "string" ? p.text : ""))
    .join("")
    .trim();
  return text || null;
}

function parseGeminiJson(text) {
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch (_) {
    const start = text.indexOf("{");
    const end = text.lastIndexOf("}");
    if (start < 0 || end <= start) return null;
    try {
      return JSON.parse(text.slice(start, end + 1));
    } catch (_) {
      return null;
    }
  }
}

/**
 * callable 요청에서 이미지(base64)와 MIME 타입을 꺼내 검증한다.
 * 영양성분표 인식과 음식 사진 분석이 같은 규칙을 쓴다.
 */
function readImagePayload(data) {
  const imageBase64 = (
    data?.imageBase64 ??
    data?.data?.imageBase64 ??
    ""
  )
    .toString()
    .replace(/^data:image\/[a-zA-Z0-9.+-]+;base64,/, "")
    .replace(/\s+/g, "");
  if (!imageBase64) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "이미지 데이터가 없습니다."
    );
  }

  const approxBytes = Math.floor((imageBase64.length * 3) / 4);
  if (approxBytes > MAX_IMAGE_BYTES) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "이미지가 너무 큽니다. 다시 촬영해 주세요."
    );
  }

  let mimeType = (
    data?.mimeType ??
    data?.data?.mimeType ??
    "image/jpeg"
  )
    .toString()
    .trim()
    .toLowerCase();
  if (!["image/jpeg", "image/jpg", "image/png", "image/webp"].includes(mimeType)) {
    mimeType = "image/jpeg";
  }
  if (mimeType === "image/jpg") mimeType = "image/jpeg";

  return { imageBase64, mimeType };
}

/**
 * 영양성분표 사진을 Gemini([GEMINI_MODEL])로 구조화 추출한다.
 *
 * data: { imageBase64: string, mimeType?: string }
 * 로그인 사용자만 호출 가능하고, 정식 앱(App Check 통과)에서만 호출 가능
 * (비용 남용 방지). App Check 미통과 요청은 여기 도달하기 전에 거부된다.
 * free 등급은 하루 [FREE_DAILY_SCAN_LIMIT]회로 제한(consumeNutritionScanQuota).
 */
exports.parseNutritionLabel = functions
  .region("asia-northeast3")
  .runWith({ timeoutSeconds: 60, memory: "512MB", enforceAppCheck: true })
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }

    const { imageBase64, mimeType } = readImagePayload(data);

    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) {
      throw new functions.https.HttpsError(
        "failed-precondition",
        "GEMINI_API_KEY가 Functions 환경변수에 없습니다."
      );
    }

    const chargedScanDate = await consumeNutritionScanQuota(context.auth.uid);

    const started = Date.now();
    try {
      const response = await axios.post(
        GEMINI_URL,
        {
          contents: [
            {
              role: "user",
              parts: [
                { text: NUTRITION_LABEL_PROMPT },
                {
                  // REST JSON은 camelCase / snake_case 모두 허용되는 경우가 많아
                  // Google AI 문서·클라이언트와 맞춘 camelCase를 쓴다.
                  inlineData: {
                    mimeType: mimeType,
                    data: imageBase64,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0,
            responseMimeType: "application/json",
            responseSchema: NUTRITION_LABEL_RESPONSE_SCHEMA,
            thinkingConfig: GEMINI_THINKING_CONFIG,
          },
        },
        {
          timeout: 45000,
          // 키를 URL(?key=)에 붙이면 프록시·오류 로그에 남기 쉬워서
          // Google 권장대로 헤더로 보낸다.
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": apiKey,
          },
          validateStatus: () => true,
        }
      );

      if (response.status >= 400) {
        const apiMsg =
          response.data?.error?.message ||
          response.data?.message ||
          `HTTP ${response.status}`;
        console.error("Gemini 영양성분표 인식 실패:", {
          status: response.status,
          apiMsg,
        });
        // Gemini 오류 응답은 과금되지 않으므로 사용자 횟수도 돌려준다.
        await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
        throw new functions.https.HttpsError(
          "internal",
          `영양성분표 인식에 실패했습니다: ${apiMsg}`
        );
      }

      const jsonText = extractGeminiJsonText(response.data);
      const parsed = parseGeminiJson(jsonText);
      if (!parsed || typeof parsed !== "object") {
        console.error("Gemini 응답 JSON 파싱 실패:", {
          preview: jsonText?.slice(0, 300),
        });
        throw new functions.https.HttpsError(
          "internal",
          "영양성분표 인식 결과를 해석하지 못했습니다."
        );
      }

      const usage = response.data?.usageMetadata;
      console.log("[timing] parseNutritionLabel", {
        uid: context.auth.uid,
        ms: Date.now() - started,
        promptTokens: usage?.promptTokenCount,
        outputTokens: usage?.candidatesTokenCount,
        thoughtsTokens: usage?.thoughtsTokenCount ?? 0,
        totalTokens: usage?.totalTokenCount,
      });

      return { ok: true, reading: parsed };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("parseNutritionLabel 예외:", error?.message ?? error);
      // 네트워크 끊김·시간 초과 등으로 결과를 받지 못했다. 응답을 받고
      // 해석만 실패한 경우(HttpsError로 위에서 다시 던짐)는 과금됐으므로
      // 되돌리지 않는다.
      await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
      throw new functions.https.HttpsError(
        "internal",
        `영양성분표 인식 중 문제가 발생했습니다: ${
          error?.message ?? "unknown"
        }`
      );
    }
  });

// --- 음식 사진 AI 분석 -------------------------------------------------
// 영양성분표가 아니라 접시·음식 사진에서 음식 종류와 먹은 양을 추정한다.
// 무료 일일 한도는 영양성분표 인식과 같은 nutritionScanQuota를 함께 쓴다.

const FOOD_PHOTO_PROMPT = `You estimate the nutrition of a meal from a photo, for a Korean calorie-tracking app.
Identify each distinct food or dish that is visible and estimate the amount that appears to be served.
Return ONLY JSON with this exact schema:
{
  "isFood": boolean,
  "foods": [
    {
      "name": string,
      "portion": string,
      "grams": number,
      "kcal": number,
      "carb": number,
      "protein": number,
      "fat": number
    }
  ]
}

Rules:
- name: common Korean food name (e.g. "김치찌개", "공기밥", "계란말이", "아메리카노"). Do not include brand names unless clearly printed.
- portion: short Korean portion description as seen (e.g. "1인분", "1공기", "2조각", "1잔").
- grams: estimated edible weight (ml for drinks) of the visible portion. Must be > 0.
- kcal/carb/protein/fat: totals for that estimated portion. carb/protein/fat are grams.
- Treat side dishes (반찬) as separate foods only when they are clearly distinct; merge tiny garnishes into the main dish.
- List at most 8 foods, largest calorie contributors first.
- If the photo does not contain food or drink, set isFood=false and foods=[].
- Numbers must be non-negative plain numbers (no unit suffix).`;

const FOOD_PHOTO_RESPONSE_SCHEMA = {
  type: "OBJECT",
  properties: {
    isFood: { type: "BOOLEAN" },
    foods: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          name: { type: "STRING" },
          portion: { type: "STRING" },
          grams: { type: "NUMBER" },
          kcal: { type: "NUMBER" },
          carb: { type: "NUMBER" },
          protein: { type: "NUMBER" },
          fat: { type: "NUMBER" },
        },
        required: ["name", "portion", "grams", "kcal", "carb", "protein", "fat"],
      },
    },
  },
  required: ["isFood", "foods"],
};

/**
 * 음식 사진을 Gemini([GEMINI_MODEL])로 분석해 음식별 추정 양·영양소를 돌려준다.
 *
 * data: { imageBase64: string, mimeType?: string }
 * 로그인 + App Check 통과 요청만 받고, free 등급은 영양성분표 인식과 합쳐
 * 하루 [FREE_DAILY_SCAN_LIMIT]회로 제한한다.
 * 반환: { ok: true, analysis: { isFood, foods: [...] } }
 */
exports.analyzeFoodPhoto = functions
  .region("asia-northeast3")
  .runWith({ timeoutSeconds: 60, memory: "512MB", enforceAppCheck: true })
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }

    const { imageBase64, mimeType } = readImagePayload(data);

    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) {
      throw new functions.https.HttpsError(
        "failed-precondition",
        "GEMINI_API_KEY가 Functions 환경변수에 없습니다."
      );
    }

    const chargedScanDate = await consumeNutritionScanQuota(context.auth.uid);

    const started = Date.now();
    try {
      const response = await axios.post(
        GEMINI_URL,
        {
          contents: [
            {
              role: "user",
              parts: [
                { text: FOOD_PHOTO_PROMPT },
                { inlineData: { mimeType: mimeType, data: imageBase64 } },
              ],
            },
          ],
          generationConfig: {
            temperature: 0,
            responseMimeType: "application/json",
            responseSchema: FOOD_PHOTO_RESPONSE_SCHEMA,
            thinkingConfig: GEMINI_THINKING_CONFIG,
          },
        },
        {
          timeout: 45000,
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": apiKey,
          },
          validateStatus: () => true,
        }
      );

      if (response.status >= 400) {
        const apiMsg =
          response.data?.error?.message ||
          response.data?.message ||
          `HTTP ${response.status}`;
        console.error("Gemini 음식 사진 분석 실패:", {
          status: response.status,
          apiMsg,
        });
        await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
        throw new functions.https.HttpsError(
          "internal",
          `음식 사진 분석에 실패했습니다: ${apiMsg}`
        );
      }

      const jsonText = extractGeminiJsonText(response.data);
      const parsed = parseGeminiJson(jsonText);
      if (!parsed || typeof parsed !== "object") {
        console.error("Gemini 음식 사진 응답 JSON 파싱 실패:", {
          preview: jsonText?.slice(0, 300),
        });
        throw new functions.https.HttpsError(
          "internal",
          "음식 사진 분석 결과를 해석하지 못했습니다."
        );
      }

      const usage = response.data?.usageMetadata;
      console.log("[timing] analyzeFoodPhoto", {
        uid: context.auth.uid,
        ms: Date.now() - started,
        foods: Array.isArray(parsed.foods) ? parsed.foods.length : 0,
        promptTokens: usage?.promptTokenCount,
        outputTokens: usage?.candidatesTokenCount,
        thoughtsTokens: usage?.thoughtsTokenCount ?? 0,
        totalTokens: usage?.totalTokenCount,
      });

      return { ok: true, analysis: parsed };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("analyzeFoodPhoto 예외:", error?.message ?? error);
      await refundNutritionScanQuota(context.auth.uid, chargedScanDate);
      throw new functions.https.HttpsError(
        "internal",
        `음식 사진 분석 중 문제가 발생했습니다: ${
          error?.message ?? "unknown"
        }`
      );
    }
  });

// --- 식사 기록 리마인더 (매일 12:30·18:30, 서버가 기록 여부를 직접 확인) ---

const FCM_SEND_CHUNK_SIZE = 500; // admin.messaging().sendEach 1회 상한

/** 서버 시각과 무관하게 Asia/Seoul 기준 "YYYY-MM-DD" 키를 만든다.
 * lib/firestore_service.dart의 dateStorageKey()와 형식을 맞춰야 한다. */
function seoulDateKey(date) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Seoul",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(date);
  const map = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  return `${map.year}-${map.month}-${map.day}`;
}

const AUTH_GET_USERS_LIMIT = 100; // admin.auth().getUsers 1회 상한

/**
 * 계정마다 앱을 마지막으로 쓴 시각(ms). 앱을 쓰는 계정만 로그인 토큰을 새로
 * 받으므로, 로그아웃한 계정은 이 시각이 멈춘다. 읽지 못한 계정은 빠진다.
 */
async function lastUsedMsByUid(uids) {
  const result = new Map();
  for (let i = 0; i < uids.length; i += AUTH_GET_USERS_LIMIT) {
    const chunk = uids.slice(i, i + AUTH_GET_USERS_LIMIT);
    try {
      const { users } = await admin
        .auth()
        .getUsers(chunk.map((uid) => ({ uid })));
      for (const { uid, metadata } of users) {
        const times = [metadata.lastRefreshTime, metadata.lastSignInTime]
          .map((t) => Date.parse(t ?? ""))
          .filter(Number.isFinite);
        if (times.length > 0) result.set(uid, Math.max(...times));
      }
    } catch (e) {
      // 못 읽어도 토큰마다 한 계정으로만 보내므로 여러 번 가지는 않는다.
      console.error("마지막 사용 시각 읽기 실패:", e?.message ?? e);
    }
  }
  return result;
}

/**
 * 매일 낮 12시 30분과 저녁 6시 30분(Asia/Seoul), "식사 기록 리마인더"를 켜둔
 * 사용자 중 그 끼니(점심·저녁) 칸이 빈 사람에게만 FCM 푸시를 보낸다.
 * 언제·누구에게·무엇을 보낼지는 meal-reminder.js 가 정한다.
 * 로컬 알림이 아니라 서버가 직접 판단하므로, 앱을 그날 한 번도 열지 않았거나
 * 다른 기기로 기록했어도 정확하게 동작한다.
 * 기기(토큰) 하나에는 마지막으로 쓴 계정 기준으로 한 번만 보낸다.
 */
exports.sendDailyReminderPush = functions
  .region("asia-northeast3")
  .pubsub.schedule(MEAL_REMINDER_SCHEDULE)
  .timeZone("Asia/Seoul")
  .onRun(async () => {
    const db = admin.firestore();
    const now = new Date();
    const todayKey = seoulDateKey(now);
    const slot = mealReminderSlotAt(now);
    const logLabel = `식사 기록 리마인더(${slot.mealName})`;

    const usersSnap = await db
      .collection("users")
      .where("dailyReminderEnabled", "==", true)
      .get();

    if (usersSnap.empty) {
      console.log(`${logLabel}: 대상 사용자 없음`);
      return null;
    }

    const accounts = usersSnap.docs.map((userDoc) => {
      const tokens = userDoc.data().fcmTokens;
      return { uid: userDoc.id, tokens: Array.isArray(tokens) ? tokens : [] };
    });
    const tokensByUid = assignTokenOwners(
      accounts,
      await lastUsedMsByUid(uidsSharingTokens(accounts))
    );

    const messages = [];

    await Promise.all(
      usersSnap.docs.map(async (userDoc) => {
        const tokens = tokensByUid.get(userDoc.id);
        if (tokens === undefined) return;

        const mealDoc = await userDoc.ref
          .collection("meals")
          .doc(todayKey)
          .get();
        if (mealDoc.exists && mealSlotHasRecord(mealDoc.data(), slot)) return;

        for (const token of tokens) {
          messages.push(
            mealReminderMessage({ token, slot, dateKey: todayKey, now })
          );
        }
      })
    );

    if (messages.length === 0) {
      console.log(`${logLabel}: 보낼 알림 없음(모두 기록했거나 토큰이 없음)`);
      return null;
    }

    const staleTokens = [];
    for (let i = 0; i < messages.length; i += FCM_SEND_CHUNK_SIZE) {
      const chunk = messages.slice(i, i + FCM_SEND_CHUNK_SIZE);
      const response = await admin.messaging().sendEach(chunk);
      response.responses.forEach((res, idx) => {
        if (res.success) return;
        const code = res.error?.code;
        if (
          code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token"
        ) {
          staleTokens.push(chunk[idx].token);
        } else {
          console.error("FCM 발송 실패:", res.error?.message ?? res.error);
        }
      });
    }

    if (staleTokens.length > 0) {
      await Promise.all(
        usersSnap.docs.map((userDoc) => {
          const tokens = userDoc.data().fcmTokens || [];
          const toRemove = tokens.filter((t) => staleTokens.includes(t));
          if (toRemove.length === 0) return null;
          return userDoc.ref.update({
            fcmTokens: admin.firestore.FieldValue.arrayRemove(...toRemove),
          });
        })
      );
    }

    console.log(
      `${logLabel} 발송 완료: ${messages.length}건, 만료 토큰 정리: ${staleTokens.length}건`
    );
    return null;
  });

/**
 * 구독(Pro) 결제-uid 매핑용 appAccountToken(UUID) 발급.
 * StoreKit2 구매 요청에 이 토큰을 실어 보내면, App Store Server
 * Notifications 웹훅이 어떤 uid의 구독인지 역추적할 수 있다(appAccountTokens
 * 인덱스). 이미 발급된 토큰이 있으면 그대로 재사용(멱등)한다.
 */
exports.getOrCreateAppAccountToken = functions
  .region("asia-northeast3")
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const uid = context.auth.uid;
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);

    try {
      const token = await db.runTransaction(async (tx) => {
        const userSnap = await tx.get(userRef);
        const existing = userSnap.exists
          ? userSnap.data().appAccountToken
          : null;
        if (existing) return existing;

        const newToken = crypto.randomUUID();
        tx.set(
          userRef,
          { appAccountToken: newToken },
          { merge: true }
        );
        tx.set(db.collection("appAccountTokens").doc(newToken), {
          uid,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return newToken;
      });

      return { appAccountToken: token };
    } catch (error) {
      console.error("appAccountToken 발급 실패:", error?.message ?? error);
      throw new functions.https.HttpsError(
        "internal",
        "구독 준비 중 문제가 발생했습니다."
      );
    }
  });

// --- 구독(Pro) 검증: App Store Server API / Notifications V2 ---
//
// 검증기·클라이언트 생성과 운영/Sandbox 가리기는 app-store.js에 있다.

/**
 * 검증된 트랜잭션(JWSTransactionDecodedPayload)으로 subscriptions/{uid}를 갱신한다.
 * appAccountToken -> uid 역방향 인덱스(appAccountTokens)로 소유자를 찾는다.
 * 토큰이 없거나 매핑을 못 찾으면 아무도 갱신하지 않고 로그만 남긴다 —
 * 여기서 uid를 함부로 추측해 잘못된 유저에게 Pro를 부여하면 안 되기 때문이다.
 *
 * 저장된 거래보다 먼저 구매된 옛 거래는 쓰지 않는다(shouldApplyTransaction).
 * 순서가 바뀐 알림이나 다시 확인하러 온 옛 거래가 살아 있는 구독을 끄지 않게
 * 하려는 것이다. 읽고 쓰기를 한 트랜잭션에서 해 verifyPurchase와 알림이 겹쳐도
 * 맞는다.
 */
async function upsertSubscriptionFromTransaction(payload) {
  const token = payload.appAccountToken;
  if (!token) {
    console.warn("트랜잭션에 appAccountToken이 없어 uid를 찾을 수 없음", {
      transactionId: payload.transactionId,
    });
    return null;
  }

  const db = admin.firestore();
  const mappingSnap = await db
    .collection("appAccountTokens")
    .doc(token)
    .get();
  if (!mappingSnap.exists) {
    console.warn("appAccountToken에 대응하는 uid 매핑을 찾지 못함", { token });
    return null;
  }
  const uid = mappingSnap.data().uid;

  const next = subscriptionFromTransaction(payload, Date.now());
  const subscriptionRef = db.collection("subscriptions").doc(uid);
  const applied = await db.runTransaction(async (tx) => {
    const storedSnap = await tx.get(subscriptionRef);
    const stored = storedSnap.exists ? storedSnap.data() : null;
    if (!shouldApplyTransaction(stored, next.purchaseMillis)) return false;
    tx.set(
      subscriptionRef,
      {
        isPro: next.isPro,
        productId: next.productId,
        originalTransactionId: next.originalTransactionId,
        expiresAt:
          next.expiresMillis == null
            ? null
            : admin.firestore.Timestamp.fromMillis(next.expiresMillis),
        // 이 문서를 마지막으로 쓴 거래의 구매 시각. 늦게 온 옛 거래를 거르는 기준.
        purchasedAt:
          next.purchaseMillis == null
            ? null
            : admin.firestore.Timestamp.fromMillis(next.purchaseMillis),
        store: "appstore",
        environment: next.environment,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    return true;
  });

  if (applied) {
    console.log("구독 상태 갱신", {
      uid,
      isPro: next.isPro,
      productId: next.productId,
    });
  } else {
    console.log("저장된 거래보다 먼저 구매된 거래라 건너뜀", {
      uid,
      transactionId: payload.transactionId,
      productId: next.productId,
    });
  }
  return uid;
}

/**
 * 클라이언트가 StoreKit2 결제 직후 호출. transactionId로 App Store Server
 * API에서 서명된 트랜잭션을 받아 검증하고, appAccountToken이 호출자 본인
 * 것인지 확인한 뒤에만 subscriptions/{uid}를 갱신한다(다른 사람 transactionId를
 * 넣어 자기 계정을 Pro로 만드는 걸 막는 핵심 검사).
 */
exports.verifyPurchase = functions
  .region("asia-northeast3")
  .runWith({
    secrets: [
      "APP_STORE_ISSUER_ID",
      "APP_STORE_KEY_ID",
      "APP_STORE_PRIVATE_KEY",
    ],
  })
  .https.onCall(async (data, context) => {
    if (!context.auth?.uid) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "로그인이 필요합니다."
      );
    }
    const uid = context.auth.uid;
    const transactionId = String(data?.transactionId ?? "").trim();
    if (!transactionId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "transactionId가 필요합니다."
      );
    }

    try {
      // 운영에서 먼저 찾고 없으면 Sandbox에서 찾는다. 심사자·TestFlight 결제는
      // 운영 앱에서도 Sandbox 거래다. 검증도 거래를 찾은 그 환경으로 한다.
      const payload = await findVerifiedTransaction(transactionId);

      if (!payload.appAccountToken) {
        throw new functions.https.HttpsError(
          "failed-precondition",
          "이 트랜잭션에는 소유자를 확인할 appAccountToken이 없습니다."
        );
      }
      const mappingSnap = await admin
        .firestore()
        .collection("appAccountTokens")
        .doc(payload.appAccountToken)
        .get();
      if (!mappingSnap.exists || mappingSnap.data().uid !== uid) {
        throw new functions.https.HttpsError(
          "permission-denied",
          "이 트랜잭션은 현재 로그인된 사용자의 구매가 아닙니다."
        );
      }

      await upsertSubscriptionFromTransaction(payload);
      const subSnap = await admin
        .firestore()
        .collection("subscriptions")
        .doc(uid)
        .get();
      // 앱은 이 값으로 구독이 켜졌는지 안다. 횟수 제한·앱 화면과 같은 기준
      // (isPro와 만료일)으로 답한다.
      return {
        ok: true,
        isPro: isSubscriptionActive(subSnap.data(), Date.now()),
      };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("구매 검증 실패:", describeAppStoreError(error));
      throw new functions.https.HttpsError(
        "internal",
        "구매 검증 중 문제가 발생했습니다."
      );
    }
  });

/**
 * App Store Server Notifications V2 웹훅. 구독 갱신/해지/환불/유예 등
 * 상태가 바뀔 때마다 애플이 호출한다. App Store Connect > App Information
 * > App Store Server Notifications에 이 함수의 URL을 등록해야 한다.
 */
exports.appStoreServerNotifications = functions
  .region("asia-northeast3")
  .https.onRequest(async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).send("Method Not Allowed");
      return;
    }
    const signedPayload = req.body?.signedPayload;
    if (!signedPayload || typeof signedPayload !== "string") {
      res.status(400).send("signedPayload가 없습니다.");
      return;
    }

    try {
      // 운영 검증기로 먼저 보고, 다른 환경의 알림이면 Sandbox 검증기로 다시
      // 본다. 같은 URL로 두 환경의 알림을 모두 받는다.
      const { notification, transaction } = await verifyNotification(
        signedPayload
      );

      if (transaction) {
        await upsertSubscriptionFromTransaction(transaction);
      } else {
        console.log("트랜잭션 정보 없는 알림 수신", {
          type: notification.notificationType,
          subtype: notification.subtype,
        });
      }

      res.status(200).send("OK");
    } catch (error) {
      // 검증 실패(위조 등)든 우리 쪽 일시 장애든 5xx로 응답해 애플이 재시도하게
      // 둔다 — 200을 잘못 돌려주면 애플이 재전송을 멈춰 상태가 영영 안 바뀐다.
      console.error("App Store 알림 처리 실패:", describeAppStoreError(error));
      res.status(500).send("Internal Error");
    }
  });
