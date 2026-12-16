import 'package:cal_cal_app/pro_access.dart';
import 'package:flutter_test/flutter_test.dart';

/// 구독 여부 진입점과 디버그 빌드 전용 덮어쓰기.

void main() {
  test('디버그 덮어쓰기가 켜지면 구독한 것으로 본다(테스트는 디버그 빌드다)', () {
    addTearDown(() => debugProOverride.value = false);
    // 구독 문서가 비어 있으면 구독하지 않은 것이다.
    expect(isProUser(), isFalse);

    var notified = 0;
    void listener() => notified++;
    debugProOverride.addListener(listener);
    addTearDown(() => debugProOverride.removeListener(listener));

    debugProOverride.value = true;
    expect(isProUser(), isTrue);
    expect(notified, 1, reason: '기록 탭 빌더가 듣고 다시 그린다');

    debugProOverride.value = false;
    expect(isProUser(), isFalse);
  });

  group('isSubscriptionActive: 서버(subscription-status.js)와 같은 기준', () {
    final now = DateTime.utc(2026, 12, 16, 6);

    test('isPro가 켜져 있고 만료일이 지금보다 뒤면 구독 중', () {
      expect(
        isSubscriptionActive(
          isPro: true,
          expiresAt: now.add(const Duration(hours: 1)),
          now: now,
        ),
        isTrue,
      );
    });

    test('만료일이 지났으면 isPro가 켜져 있어도 구독이 아니다', () {
      expect(
        isSubscriptionActive(
          isPro: true,
          expiresAt: now.subtract(const Duration(seconds: 1)),
          now: now,
        ),
        isFalse,
      );
      expect(
        isSubscriptionActive(isPro: true, expiresAt: now, now: now),
        isFalse,
      );
    });

    test('만료일이 없으면 구독이 아니다(손으로 isPro만 켠 문서 포함)', () {
      expect(
        isSubscriptionActive(isPro: true, expiresAt: null, now: now),
        isFalse,
      );
    });

    test('isPro가 꺼져 있으면 만료일이 남아도 구독이 아니다', () {
      expect(
        isSubscriptionActive(
          isPro: false,
          expiresAt: now.add(const Duration(days: 30)),
          now: now,
        ),
        isFalse,
      );
    });
  });

  test('hasActiveSubscription은 디버그 스위치를 보지 않는다', () {
    addTearDown(() => debugProOverride.value = false);
    debugProOverride.value = true;
    expect(isProUser(), isTrue);
    expect(hasActiveSubscription(), isFalse, reason: '구독 문서가 비어 있다');
  });
}
