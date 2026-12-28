// 구독 상태 판단. index.js의 함수들과 test/가 함께 쓴다.
//
// Firestore·App Store 라이브러리에 기대지 않는 순수 함수만 둔다. 시각은
// 밀리초 숫자로 주고받고, 문서의 Timestamp는 toMillis()로 읽는다.
//
// 앱(lib/pro_access.dart의 isSubscriptionActive)도 같은 기준을 쓴다. 한쪽을
// 바꾸면 다른 쪽도 맞춘다.

/** Firestore Timestamp·Date·밀리초 숫자를 밀리초로. 없거나 모르는 꼴이면 null. */
function toMillis(value) {
  if (value == null) return null;
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (value instanceof Date) return value.getTime();
  if (typeof value.toMillis === "function") return value.toMillis();
  return null;
}

/**
 * `subscriptions/{uid}` 문서가 지금 구독 중인지.
 *
 * isPro가 true이고 만료일(expiresAt)이 지금보다 뒤여야 한다. 만료일이 없으면
 * 구독이 아니다. 만료·갱신 알림이 늦거나 오지 않아도, 만료일이 지나면 여기서
 * 구독이 끝난다.
 */
function isSubscriptionActive(data, nowMillis) {
  if (!data || data.isPro !== true) return false;
  const expiresMillis = toMillis(data.expiresAt);
  return expiresMillis != null && expiresMillis > nowMillis;
}

/**
 * 사진 인식 1회를 쓸 수 있는지 정한다.
 *
 * - 구독 중이면 횟수를 세지 않는다: `{ kind: "unlimited" }`
 * - 오늘 쓴 횟수가 한도에 닿았으면: `{ kind: "exhausted" }`
 * - 아니면 1회 쓴다: `{ kind: "consume", nextCount }`
 *
 * 날짜(scanDate)가 오늘이 아니면 새 하루로 보고 0회부터 센다.
 */
function decideScanQuota({ quotaData, subscriptionData, today, nowMillis, limit }) {
  if (isSubscriptionActive(subscriptionData, nowMillis)) {
    return { kind: "unlimited" };
  }
  const usedToday =
    quotaData && quotaData.scanDate === today ? quotaData.scanCount || 0 : 0;
  if (usedToday >= limit) return { kind: "exhausted" };
  return { kind: "consume", nextCount: usedToday + 1 };
}

/**
 * 검증된 거래(JWSTransactionDecodedPayload)에서 구독 문서에 쓸 값을 뽑는다.
 *
 * 환불·취소(revocationDate)됐거나 만료일이 지났으면 isPro는 false다.
 * 결제 재시도 유예 기간(billing retry)은 실제로 결제되지 않은 상태라 구독으로
 * 치지 않는다. 필요해지면 이 조건만 바꾸면 된다.
 */
function subscriptionFromTransaction(payload, nowMillis) {
  const expiresMillis =
    typeof payload.expiresDate === "number" ? payload.expiresDate : null;
  const purchaseMillis =
    typeof payload.purchaseDate === "number" ? payload.purchaseDate : null;
  const isRevoked = Boolean(payload.revocationDate);
  return {
    isPro: !isRevoked && expiresMillis != null && expiresMillis > nowMillis,
    expiresMillis,
    purchaseMillis,
    productId: payload.productId ?? null,
    originalTransactionId: payload.originalTransactionId ?? null,
    environment: payload.environment ?? null,
  };
}

/**
 * 이미 저장된 구독 문서 위에 이 거래를 써도 되는지.
 *
 * 서버 알림은 순서가 바뀌어 올 수 있고, 앱은 끝내지 못한 옛 거래를 다시
 * 확인하러 보낼 수 있다. 그런 옛 거래가 나중에 도착해 새 상태를 덮으면 살아
 * 있는 구독이 꺼진다. 그래서 거래의 구매 시각(purchaseDate, 갱신마다 새로
 * 찍힌다)이 저장된 것(purchasedAt)과 같거나 뒤인 거래만 쓴다.
 *
 * 만료일이 아니라 구매 시각으로 견주는 까닭: 더 짧은 상품으로 바로 바꾸는
 * 업그레이드는 새 거래의 만료일이 옛 거래보다 앞이어도 새 상태가 맞다.
 *
 * - 저장된 구매 시각이 없으면 쓴다(첫 구매, 손으로 만든 문서).
 * - 같은 거래의 환불·만료 알림은 구매 시각이 같으니 쓴다(구독이 꺼진다).
 * - 지난 기간의 환불은 구매 시각이 앞이라 쓰지 않는다.
 * - 더 높은 등급 상품으로 바뀌며 끝난 옛 거래(isUpgraded)는 언제 와도 쓰지 않는다.
 * - 구매 시각이 없는 거래는 견줄 수 없어 저장된 값이 있으면 쓰지 않는다.
 *
 * Apple은 갱신을 기간이 끝나기 몇 시간 전에 미리 처리하고, 그 거래의 구매 시각을
 * 다음 기간의 시작(미래)으로 찍는다. 그 사이 다른 상품으로 바로 바꾸면 새 거래의
 * 구매 시각이 저장된 갱신보다 앞이라, 구매 시각만 보면 결제한 새 상품을 버리게
 * 된다. 그래서 둘 중 하나가 미리 처리된 갱신이고 상품이 다르면 더 오래 쓰는
 * 쪽(만료일이 뒤)을 맞는 상태로 본다.
 *
 * @param {object|null|undefined} storedData 저장된 구독 문서
 * @param {object} payload 검증된 거래(JWSTransactionDecodedPayload)
 * @param {number} nowMillis 서명 시각이 없을 때 쓰는 지금 시각
 */
function shouldApplyTransaction(storedData, payload, nowMillis) {
  if (payload.isUpgraded === true) return false;
  const storedMillis = toMillis(storedData?.purchasedAt);
  if (storedMillis == null) return true;
  const purchaseMillis = toMillis(payload.purchaseDate);
  if (purchaseMillis == null) return false;

  // 늦게 다시 온 알림도 그 거래가 서명된 때를 기준으로 미래인지 가린다.
  const signedMillis = toMillis(payload.signedDate) ?? nowMillis;
  const hasEarlyRenewal =
    storedMillis > signedMillis || purchaseMillis > signedMillis;
  const storedExpires = toMillis(storedData.expiresAt);
  const expiresMillis = toMillis(payload.expiresDate);
  if (
    hasEarlyRenewal &&
    storedData.productId !== payload.productId &&
    storedExpires != null &&
    expiresMillis != null
  ) {
    return expiresMillis >= storedExpires;
  }
  return purchaseMillis >= storedMillis;
}

module.exports = {
  toMillis,
  isSubscriptionActive,
  decideScanQuota,
  subscriptionFromTransaction,
  shouldApplyTransaction,
};
