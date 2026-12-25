// 닉네임 예약(`nicknames/{정규화한 닉네임}`). index.js의 updateNickname·deleteAccount와
// test/가 함께 쓴다.
//
// 예약 문서는 서버(Admin SDK)만 쓴다. 반면 `users/{uid}.nickname`은 앱이 직접 쓸 수
// 있고, 소셜 로그인 이름이 예약 없이 들어가기도 한다. 그래서 놓아줄 예약은 사용자
// 문서의 닉네임이 아니라 예약 문서에 적힌 uid로 찾는다. 사용자 문서를 믿으면 남의
// 예약을 지우거나, 내 예약을 놓지 않고 계속 쌓을 수 있다.

const NICKNAME_MAX_LEN = 20;
const NICKNAMES_COLLECTION = "nicknames";

/**
 * 닉네임 중복확인/저장용 정규화: 트림 + 소문자 + 공백 제거.
 * 앱의 FirestoreService._normalizeNickname과 똑같이 맞춘다.
 */
function normalizeNickname(nickname) {
  return String(nickname ?? "")
    .trim()
    .toLowerCase()
    .replace(/\s+/g, "");
}

/** Firestore 문서 ID로 쓸 수 있는지. `/`가 든 값, `.`, `..`, `__이름__`은 못 쓴다. */
function isUsableNicknameId(normalized) {
  return (
    normalized !== "" &&
    !normalized.includes("/") &&
    normalized !== "." &&
    normalized !== ".." &&
    !/^__.*__$/.test(normalized)
  );
}

/** 이 사용자가 가진 예약 문서를 모두 찾는 쿼리. */
function nicknameReservationsOf(db, uid) {
  return db.collection(NICKNAMES_COLLECTION).where("uid", "==", uid);
}

/**
 * [nickname]을 이 사용자 앞으로 예약하고 사용자 문서에 쓴다. 전에 가진 예약은 모두
 * 놓아준다. 다른 사용자가 이미 가진 닉네임이면 아무것도 쓰지 않고 false를 돌려준다.
 *
 * [nickname]은 [isUsableNicknameId]를 통과한 값이어야 한다.
 */
async function claimNickname(db, { uid, nickname, updatedAt }) {
  const nicknameRef = db
    .collection(NICKNAMES_COLLECTION)
    .doc(normalizeNickname(nickname));
  const userRef = db.collection("users").doc(uid);

  return db.runTransaction(async (tx) => {
    // 트랜잭션에서는 읽기를 모두 끝낸 뒤에 써야 한다.
    const [nicknameSnap, ownedSnap] = await Promise.all([
      tx.get(nicknameRef),
      tx.get(nicknameReservationsOf(db, uid)),
    ]);
    if (nicknameSnap.exists && nicknameSnap.data().uid !== uid) return false;

    for (const doc of ownedSnap.docs) {
      if (doc.id !== nicknameRef.id) tx.delete(doc.ref);
    }
    tx.set(nicknameRef, { uid, nickname, updatedAt });
    tx.set(userRef, { nickname }, { merge: true });
    return true;
  });
}

module.exports = {
  NICKNAME_MAX_LEN,
  normalizeNickname,
  isUsableNicknameId,
  nicknameReservationsOf,
  claimNickname,
};
