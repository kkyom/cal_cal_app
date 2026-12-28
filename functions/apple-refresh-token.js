// Apple 갱신 토큰 보관(`appleRefreshTokens/{uid}`). index.js의
// registerAppleRefreshToken·deleteAccount와 test/가 함께 쓴다.
//
// 탈퇴할 때 Apple 연결을 끊는 데만 쓰는 값이라 서버(Admin SDK)만 읽고 쓴다
// (firestore.rules). 예전에는 `users/{uid}.appleRefreshToken`에 두었다. 남은 값을 다
// 옮길 때까지 읽기는 두 곳을 모두 본다.
const { FieldValue } = require("firebase-admin/firestore");

const APPLE_REFRESH_TOKENS_COLLECTION = "appleRefreshTokens";
const LEGACY_TOKEN_FIELD = "appleRefreshToken";

function appleRefreshTokenRef(db, uid) {
  return db.collection(APPLE_REFRESH_TOKENS_COLLECTION).doc(uid);
}

/** 쓸 수 있는 토큰(빈 값이 아닌 문자열)만 돌려주고, 아니면 undefined. */
function usableToken(value) {
  return typeof value === "string" && value !== "" ? value : undefined;
}

const storedToken = (tokenSnap) => usableToken(tokenSnap.data()?.refreshToken);

const hasLegacyField = (userSnap) =>
  userSnap.data()?.[LEGACY_TOKEN_FIELD] !== undefined;

/**
 * 토큰을 저장하고 사용자 문서의 옛 필드를 지운다.
 *
 * 사용자 문서가 없으면 만들지 않는다. 앱은 이 문서가 있는지로 새 사용자를 가려
 * 처음 값을 쓰므로(FirestoreService.init), 서버가 먼저 만들면 그 값이 빠진다.
 */
async function saveAppleRefreshToken(db, { uid, refreshToken }) {
  const userRef = db.collection("users").doc(uid);
  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    tx.set(appleRefreshTokenRef(db, uid), { refreshToken });
    if (hasLegacyField(userSnap)) {
      tx.update(userRef, { [LEGACY_TOKEN_FIELD]: FieldValue.delete() });
    }
  });
}

/**
 * 저장된 토큰. 새 위치를 먼저 쓰고, 없으면 옛 필드를 쓴다. 둘 다 없으면 undefined.
 *
 * [userSnap]은 이 함수를 부르기 전에 읽어 둔 사용자 문서다. 두 곳을 함께 읽으면 그
 * 사이에 토큰이 옮겨졌을 때 둘 다 없는 것으로 보일 수 있다. 옮길 때는 새 위치에 쓴
 * 뒤에야 옛 필드를 지우므로, 옛 필드를 먼저 읽으면 놓치지 않는다.
 */
async function readAppleRefreshToken(db, { uid, userSnap }) {
  const tokenSnap = await appleRefreshTokenRef(db, uid).get();
  return (
    storedToken(tokenSnap) ?? usableToken(userSnap.data()?.[LEGACY_TOKEN_FIELD])
  );
}

/**
 * 옛 필드의 토큰을 새 위치로 옮긴다. 여러 번 불러도 결과가 같다. 한 일을 돌려준다.
 *
 * - `none`: 옛 필드가 없다.
 * - `moved`: 새 위치에 옮기고 옛 필드를 지웠다.
 * - `kept`: 새 위치에 이미 있어(그사이 다시 로그인) 그대로 두고 옛 필드만 지웠다.
 * - `invalid`: 옛 필드가 쓸 수 있는 토큰이 아니라 아무것도 바꾸지 않았다.
 *
 * 옛 필드는 새 위치에 저장된 것을 다시 읽어 확인한 뒤에만 지운다.
 */
async function moveLegacyAppleRefreshToken(db, uid) {
  const userRef = db.collection("users").doc(uid);
  const tokenRef = appleRefreshTokenRef(db, uid);
  const readBoth = (tx) => Promise.all([tx.get(userRef), tx.get(tokenRef)]);

  const outcome = await db.runTransaction(async (tx) => {
    const [userSnap, tokenSnap] = await readBoth(tx);
    if (!hasLegacyField(userSnap)) return "none";
    if (storedToken(tokenSnap)) return "kept";
    const refreshToken = usableToken(userSnap.data()[LEGACY_TOKEN_FIELD]);
    if (!refreshToken) return "invalid";
    tx.set(tokenRef, { refreshToken });
    return "moved";
  });
  if (outcome === "none" || outcome === "invalid") return outcome;

  await db.runTransaction(async (tx) => {
    const [userSnap, tokenSnap] = await readBoth(tx);
    // 그사이 다시 로그인했거나 탈퇴했으면 지울 것이 없다.
    if (!hasLegacyField(userSnap)) return;
    if (!storedToken(tokenSnap)) {
      throw new Error("새 위치에 토큰이 없어 옛 필드를 지우지 않았습니다.");
    }
    tx.update(userRef, { [LEGACY_TOKEN_FIELD]: FieldValue.delete() });
  });
  return outcome;
}

module.exports = {
  APPLE_REFRESH_TOKENS_COLLECTION,
  LEGACY_TOKEN_FIELD,
  appleRefreshTokenRef,
  saveAppleRefreshToken,
  readAppleRefreshToken,
  moveLegacyAppleRefreshToken,
};
