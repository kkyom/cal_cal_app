// Apple 갱신 토큰 보관(`appleRefreshTokens/{uid}`). index.js의
// registerAppleRefreshToken·deleteAccount와 test/가 함께 쓴다.
//
// 탈퇴할 때 Apple 연결을 끊는 데만 쓰는 값이라 서버(Admin SDK)만 읽고 쓴다
// (firestore.rules).

const APPLE_REFRESH_TOKENS_COLLECTION = "appleRefreshTokens";

function appleRefreshTokenRef(db, uid) {
  return db.collection(APPLE_REFRESH_TOKENS_COLLECTION).doc(uid);
}

/**
 * 토큰을 저장한다. 전에 저장한 것이 있으면 바꾼다.
 *
 * 사용자 문서는 건드리지 않는다. 앱은 이 문서가 있는지로 새 사용자를 가려 처음 값을
 * 쓰므로(FirestoreService.init), 서버가 먼저 만들면 그 값이 빠진다.
 */
async function saveAppleRefreshToken(db, { uid, refreshToken }) {
  await appleRefreshTokenRef(db, uid).set({ refreshToken });
}

/** 저장된 토큰. 없으면 undefined. */
async function readAppleRefreshToken(db, uid) {
  const snap = await appleRefreshTokenRef(db, uid).get();
  return snap.data()?.refreshToken;
}

module.exports = {
  appleRefreshTokenRef,
  saveAppleRefreshToken,
  readAppleRefreshToken,
};
