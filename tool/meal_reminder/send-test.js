#!/usr/bin/env node
/**
 * 식사 기록 리마인더 시험 발송: 계정 하나의 기기에만 보낸다.
 *
 *   node tool/meal_reminder/send-test.js --email <이메일>            # 확인만
 *   node tool/meal_reminder/send-test.js --email <이메일> --apply    # 실제로 보낸다
 *   (--email 대신 --uid <uid>, 저녁 문구는 --slot dinner)
 *
 * 문구와 메시지는 운영 함수(sendDailyReminderPush)와 같은 functions/
 * meal-reminder.js 로 만든다. 이미 기록했거나 리마인더를 꺼 둔 계정에도 보내되,
 * 운영이라면 받았을지를 함께 알려 준다. 서버 값은 읽기만 하고 바꾸지 않는다.
 *
 * 인증은 공지 올리기와 같다(tool/notices/firebase-login.js).
 */
const path = require("path");
const { parseArgs } = require("util");

const {
  LUNCH,
  DINNER,
  mealReminderMessage,
  mealSlotHasRecord,
} = require("../../functions/meal-reminder.js");
const { resolveCredential } = require("../notices/firebase-login.js");

const PROJECT_ID = "cal-cal-app";
const MODULES = path.resolve(__dirname, "..", "..", "functions", "node_modules");

function stop(message) {
  console.error(message);
  process.exit(1);
}

function readOptions() {
  let values;
  try {
    ({ values } = parseArgs({
      options: {
        email: { type: "string" },
        uid: { type: "string" },
        slot: { type: "string", default: "lunch" },
        apply: { type: "boolean", default: false },
      },
    }));
  } catch (e) {
    stop(e.message);
  }
  // 받는 계정은 늘 하나다. 둘 다 없거나 둘 다 있으면 보내지 않는다.
  if (Boolean(values.email) === Boolean(values.uid)) {
    stop("받을 계정을 --email 이나 --uid 중 하나로 적어주세요.");
  }
  const slot = { lunch: LUNCH, dinner: DINNER }[values.slot];
  if (!slot) stop("--slot 은 lunch 나 dinner 예요.");
  return { ...values, slot };
}

function loadClients() {
  try {
    return {
      firestore: require(path.join(MODULES, "@google-cloud", "firestore")),
      googleAuth: require(path.join(MODULES, "google-auth-library")),
    };
  } catch (_) {
    return stop("패키지가 없어요. 먼저 실행하세요: (cd functions && npm ci)");
  }
}

async function main() {
  const { email, uid: givenUid, slot, apply } = readOptions();
  const { firestore, googleAuth } = loadClients();
  let credential;
  try {
    credential = resolveCredential();
  } catch (e) {
    stop(e.message);
  }
  console.log(`인증: ${credential.label}`);

  const auth = new googleAuth.GoogleAuth({
    projectId: PROJECT_ID,
    credentials: credential.credentials,
    scopes: "https://www.googleapis.com/auth/cloud-platform",
  });
  const client = await auth.getClient();
  const post = (url, data) =>
    client.request({
      url,
      method: "POST",
      data,
      headers: { "x-goog-user-project": PROJECT_ID },
    });

  let uid = givenUid;
  if (email) {
    const { data } = await post(
      `https://identitytoolkit.googleapis.com/v1/projects/${PROJECT_ID}/accounts:lookup`,
      { email: [email] },
    );
    const users = data.users ?? [];
    if (users.length !== 1) stop(`이 이메일의 계정이 ${users.length}개예요. --uid 로 적어주세요.`);
    uid = users[0].localId;
  }

  const db = new firestore.Firestore({
    projectId: PROJECT_ID,
    credentials: credential.credentials,
  });
  const now = new Date();
  // 앱과 서버가 쓰는 날짜 키와 같은 서울 기준 "YYYY-MM-DD".
  const dateKey = new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Seoul" }).format(now);
  const userRef = db.collection("users").doc(uid);
  const [user, meals] = await Promise.all([
    userRef.get(),
    userRef.collection("meals").doc(dateKey).get(),
  ]);
  if (!user.exists) stop("이 계정의 사용자 문서가 없어요.");

  const enabled = user.data().dailyReminderEnabled === true;
  const recorded = meals.exists && mealSlotHasRecord(meals.data(), slot);
  const tokens = Array.isArray(user.data().fcmTokens) ? user.data().fcmTokens : [];
  console.log(`계정: ${uid}`);
  console.log(`리마인더: ${enabled ? "켜짐" : "꺼짐"}, 오늘 ${slot.mealName}: ${recorded ? "기록함" : "비어있음"}`);
  console.log(`운영이라면: ${enabled && !recorded && tokens.length > 0 ? "받는다" : "받지 않는다"}`);
  if (tokens.length === 0) {
    stop("등록된 기기가 없어요. 앱의 알림 설정에서 리마인더를 켠 뒤 다시 실행하세요.");
  }

  let failed = 0;
  for (const token of tokens) {
    const message = mealReminderMessage({ token, slot, dateKey, now });
    if (token === tokens[0]) {
      console.log(`문구: ${message.notification.title} / ${message.notification.body}\n`);
    }
    // 토큰은 끝 6자만 보인다. 전체가 있으면 그 기기에 보낼 수 있다.
    const device = `기기 …${token.slice(-6)}`;
    try {
      await post(`https://fcm.googleapis.com/v1/projects/${PROJECT_ID}/messages:send`, {
        validate_only: !apply,
        // firebase-admin 은 ttl 을 밀리초로 받지만 REST 는 "초s" 글자로 받는다.
        message: { ...message, android: { ttl: `${message.android.ttl / 1000}s` } },
      });
      console.log(`${device}: ${apply ? "보냈어요" : "토큰과 메시지가 맞아요"}`);
    } catch (e) {
      failed += 1;
      const error = e.response?.data?.error;
      const code = error?.details?.find((d) => d.errorCode)?.errorCode ?? error?.status ?? "";
      console.error(`${device}: 실패 ${code} ${error?.message ?? e.message}`);
      if (code === "THIRD_PARTY_AUTH_ERROR") {
        console.error("  Firebase 콘솔 > 프로젝트 설정 > 클라우드 메시징의 APNs 인증 키를 확인하세요.");
      }
    }
  }
  if (!apply) console.log("\n확인만 했어요. APNs 인증 키는 실제로 보낼 때만 확인돼요. 실제로 보내려면 --apply 를 붙여 다시 실행하세요.");
  if (failed > 0) process.exitCode = 1;
}

main().catch((e) => {
  // 요청 오류 객체에는 인증 토큰이 들어 있어 통째로 찍지 않는다.
  stop(`실패: ${e.response?.data?.error?.message ?? e.message}`);
});
