// subscription-status.js 단위 테스트. Node 내장 node:test로 돈다(npm test).
const { describe, it } = require("node:test");
const assert = require("node:assert/strict");

const {
  toMillis,
  isSubscriptionActive,
  decideScanQuota,
  subscriptionFromTransaction,
  shouldApplyTransaction,
} = require("../subscription-status");

const NOW = Date.UTC(2026, 11, 16, 6, 0, 0);
const HOUR = 60 * 60 * 1000;

/** Firestore Timestamp처럼 toMillis()만 가진 가짜. */
const timestamp = (millis) => ({ toMillis: () => millis });

describe("toMillis", () => {
  it("Timestamp·Date·숫자를 밀리초로 읽는다", () => {
    assert.equal(toMillis(timestamp(NOW)), NOW);
    assert.equal(toMillis(new Date(NOW)), NOW);
    assert.equal(toMillis(NOW), NOW);
  });

  it("없거나 모르는 꼴이면 null", () => {
    assert.equal(toMillis(undefined), null);
    assert.equal(toMillis(null), null);
    assert.equal(toMillis("2026-12-16"), null);
    assert.equal(toMillis(Number.NaN), null);
  });
});

describe("isSubscriptionActive", () => {
  it("isPro가 켜져 있고 만료일이 지금보다 뒤면 구독 중", () => {
    assert.equal(
      isSubscriptionActive({ isPro: true, expiresAt: timestamp(NOW + HOUR) }, NOW),
      true
    );
  });

  it("만료일이 지났으면 isPro가 켜져 있어도 구독이 아니다(알림이 안 온 경우)", () => {
    assert.equal(
      isSubscriptionActive({ isPro: true, expiresAt: timestamp(NOW - 1) }, NOW),
      false
    );
    assert.equal(
      isSubscriptionActive({ isPro: true, expiresAt: timestamp(NOW) }, NOW),
      false
    );
  });

  it("만료일이 없으면 구독이 아니다(손으로 isPro만 켠 문서 포함)", () => {
    assert.equal(isSubscriptionActive({ isPro: true }, NOW), false);
    assert.equal(isSubscriptionActive({ isPro: true, expiresAt: null }, NOW), false);
  });

  it("isPro가 꺼져 있거나 문서가 없으면 구독이 아니다", () => {
    assert.equal(
      isSubscriptionActive({ isPro: false, expiresAt: timestamp(NOW + HOUR) }, NOW),
      false
    );
    assert.equal(isSubscriptionActive(null, NOW), false);
    assert.equal(isSubscriptionActive(undefined, NOW), false);
  });

  it("isPro는 true 값일 때만 인정한다", () => {
    assert.equal(
      isSubscriptionActive({ isPro: "true", expiresAt: timestamp(NOW + HOUR) }, NOW),
      false
    );
  });
});

describe("decideScanQuota", () => {
  const base = { today: "2026-12-16", nowMillis: NOW, limit: 5 };
  const active = { isPro: true, expiresAt: timestamp(NOW + HOUR) };
  const expired = { isPro: true, expiresAt: timestamp(NOW - HOUR) };

  it("구독 중이면 한도를 넘었어도 세지 않는다", () => {
    assert.deepEqual(
      decideScanQuota({
        ...base,
        quotaData: { scanDate: "2026-12-16", scanCount: 5 },
        subscriptionData: active,
      }),
      { kind: "unlimited" }
    );
  });

  it("예전 문서의 tier 필드는 보지 않는다", () => {
    assert.deepEqual(
      decideScanQuota({
        ...base,
        quotaData: { tier: "subscribed", scanDate: "2026-12-16", scanCount: 5 },
        subscriptionData: null,
      }),
      { kind: "exhausted" }
    );
  });

  it("구독이 만료됐으면 무료 한도로 돌아간다", () => {
    assert.deepEqual(
      decideScanQuota({
        ...base,
        quotaData: { scanDate: "2026-12-16", scanCount: 5 },
        subscriptionData: expired,
      }),
      { kind: "exhausted" }
    );
  });

  it("오늘 쓴 횟수가 한도 아래면 1회 쓴다", () => {
    assert.deepEqual(
      decideScanQuota({
        ...base,
        quotaData: { scanDate: "2026-12-16", scanCount: 4 },
        subscriptionData: null,
      }),
      { kind: "consume", nextCount: 5 }
    );
  });

  it("날짜가 오늘이 아니면 0회부터 센다", () => {
    assert.deepEqual(
      decideScanQuota({
        ...base,
        quotaData: { scanDate: "2026-12-15", scanCount: 5 },
        subscriptionData: null,
      }),
      { kind: "consume", nextCount: 1 }
    );
  });

  it("횟수 문서가 없으면 첫 1회", () => {
    assert.deepEqual(
      decideScanQuota({ ...base, quotaData: null, subscriptionData: null }),
      { kind: "consume", nextCount: 1 }
    );
  });
});

describe("subscriptionFromTransaction", () => {
  const payload = {
    productId: "com.kyom.calCalApp.pro_6months",
    originalTransactionId: "2000000000000001",
    environment: "Sandbox",
    purchaseDate: NOW - HOUR,
    expiresDate: NOW + HOUR,
  };

  it("만료일이 남은 거래는 구독 중", () => {
    assert.deepEqual(subscriptionFromTransaction(payload, NOW), {
      isPro: true,
      expiresMillis: NOW + HOUR,
      purchaseMillis: NOW - HOUR,
      productId: "com.kyom.calCalApp.pro_6months",
      originalTransactionId: "2000000000000001",
      environment: "Sandbox",
    });
  });

  it("환불·취소된 거래는 만료일이 남아도 구독이 아니다", () => {
    const result = subscriptionFromTransaction(
      { ...payload, revocationDate: NOW - HOUR },
      NOW
    );
    assert.equal(result.isPro, false);
    assert.equal(result.expiresMillis, NOW + HOUR);
  });

  it("만료일이 지났거나 없으면 구독이 아니다", () => {
    assert.equal(
      subscriptionFromTransaction({ ...payload, expiresDate: NOW - 1 }, NOW).isPro,
      false
    );
    const noExpiry = subscriptionFromTransaction(
      { ...payload, expiresDate: undefined },
      NOW
    );
    assert.equal(noExpiry.isPro, false);
    assert.equal(noExpiry.expiresMillis, null);
  });

  it("빠진 값은 null로 둔다", () => {
    const result = subscriptionFromTransaction({ expiresDate: NOW + HOUR }, NOW);
    assert.equal(result.purchaseMillis, null);
    assert.equal(result.productId, null);
    assert.equal(result.originalTransactionId, null);
    assert.equal(result.environment, null);
  });
});

describe("shouldApplyTransaction", () => {
  const DAY = 24 * HOUR;
  const SIX = "com.kyom.calCalApp.pro_6months";
  const MONTHLY = "com.kyom.calCalApp.pro_monthly";

  // 저장된 문서: NOW에 구매한 6개월 거래로 쓴 것.
  const stored = {
    isPro: true,
    productId: SIX,
    purchasedAt: timestamp(NOW),
    expiresAt: timestamp(NOW + 180 * DAY),
  };
  /** 구매 시각에 서명된 거래. */
  const tx = (purchaseDate, extra = {}) => ({
    productId: SIX,
    purchaseDate,
    expiresDate: purchaseDate + 180 * DAY,
    signedDate: purchaseDate,
    ...extra,
  });

  it("저장된 구독이 없으면 쓴다", () => {
    assert.equal(shouldApplyTransaction(null, tx(NOW), NOW), true);
  });

  it("구매 시각이 없는 문서(손으로 만든 문서)는 만료일이 멀어도 덮어쓴다", () => {
    const manual = { isPro: true, expiresAt: timestamp(NOW + 3650 * DAY) };
    assert.equal(shouldApplyTransaction(manual, tx(NOW), NOW), true);
  });

  it("더 늦게 구매된 거래(갱신·업그레이드)는 만료일이 앞이어도 쓴다", () => {
    const later = tx(NOW + HOUR, { expiresDate: NOW + 30 * DAY });
    assert.equal(shouldApplyTransaction(stored, later, NOW + HOUR), true);
    assert.equal(
      shouldApplyTransaction(stored, { ...later, productId: MONTHLY }, NOW + HOUR),
      true
    );
  });

  it("같은 거래의 환불·만료 알림은 쓴다(구독이 꺼진다)", () => {
    const refund = tx(NOW, { revocationDate: NOW + HOUR, signedDate: NOW + HOUR });
    assert.equal(shouldApplyTransaction(stored, refund, NOW + HOUR), true);
  });

  it("먼저 구매된 옛 거래(늦게 온 알림, 지난 기간 환불)는 쓰지 않는다", () => {
    assert.equal(shouldApplyTransaction(stored, tx(NOW - HOUR), NOW), false);
  });

  it("구매 시각이 없는 거래는 저장된 구매 시각이 있으면 쓰지 않는다", () => {
    assert.equal(shouldApplyTransaction(stored, tx(undefined), NOW), false);
  });

  it("다른 상품으로 바로 바뀌며 끝난 옛 거래는 언제 와도 쓰지 않는다", () => {
    const old = tx(NOW + 8 * HOUR, { productId: MONTHLY, isUpgraded: true });
    assert.equal(shouldApplyTransaction(stored, old, NOW), false);
    assert.equal(shouldApplyTransaction(null, old, NOW), false);
  });

  describe("갱신이 미리 처리돼 구매 시각이 미래일 때", () => {
    // 1개월 갱신이 8시간 일찍 처리됐다.
    const renewsAt = NOW + 8 * HOUR;
    const monthlyRenewal = {
      productId: MONTHLY,
      purchaseDate: renewsAt,
      expiresDate: renewsAt + 30 * DAY,
      signedDate: NOW - HOUR,
    };
    const renewedDoc = {
      isPro: true,
      productId: MONTHLY,
      purchasedAt: timestamp(renewsAt),
      expiresAt: timestamp(renewsAt + 30 * DAY),
    };

    it("그 뒤 6개월로 바로 바꾼 거래를 버리지 않는다", () => {
      assert.equal(shouldApplyTransaction(renewedDoc, tx(NOW), NOW), true);
    });

    it("바꾼 거래의 알림이 갱신일 뒤에 다시 와도 쓴다", () => {
      assert.equal(
        shouldApplyTransaction(renewedDoc, tx(NOW), renewsAt + DAY),
        true
      );
    });

    it("바꾼 뒤 늦게 온 갱신 알림은 새 상품을 덮지 않는다", () => {
      assert.equal(
        shouldApplyTransaction(stored, monthlyRenewal, renewsAt + DAY),
        false
      );
    });

    it("지난 기간의 다른 상품 거래로 되돌리지 않는다", () => {
      const old = tx(NOW - 180 * DAY, { signedDate: NOW });
      assert.equal(shouldApplyTransaction(renewedDoc, old, NOW), false);
    });

    it("예약해 둔 1개월로 바뀌는 갱신은 미리 와도 쓴다", () => {
      const sixEnding = {
        ...stored,
        purchasedAt: timestamp(renewsAt - 180 * DAY),
        expiresAt: timestamp(renewsAt),
      };
      assert.equal(shouldApplyTransaction(sixEnding, monthlyRenewal, NOW), true);
    });

    it("같은 상품의 갱신은 미리 와도 쓴다", () => {
      const current = {
        ...renewedDoc,
        purchasedAt: timestamp(renewsAt - 30 * DAY),
        expiresAt: timestamp(renewsAt),
      };
      assert.equal(shouldApplyTransaction(current, monthlyRenewal, NOW), true);
    });
  });
});
