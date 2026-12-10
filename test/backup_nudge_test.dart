import 'package:cal_cal_app/firestore_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shouldShowBackupNudge', () {
    final now = DateTime(2026, 12, 11, 9);

    bool nudge({
      bool isGuest = true,
      int recordedDays = 3,
      int dismissCount = 0,
      DateTime? lastDismissedAt,
    }) => shouldShowBackupNudge(
      isGuest: isGuest,
      recordedDays: recordedDays,
      dismissCount: dismissCount,
      lastDismissedAt: lastDismissedAt,
      now: now,
    );

    test('기록이 3일 이상 쌓인 게스트에게 보여준다', () {
      expect(nudge(), isTrue);
      expect(nudge(recordedDays: 10), isTrue);
    });

    test('로그인한 사용자에게는 보여주지 않는다', () {
      expect(nudge(isGuest: false, recordedDays: 30), isFalse);
    });

    test('기록이 3일 미만이면 아직 보여주지 않는다', () {
      expect(nudge(recordedDays: 0), isFalse);
      expect(nudge(recordedDays: 2), isFalse);
    });

    test('닫은 뒤 7일 동안은 숨기고, 7일이 지나면 다시 보여준다', () {
      expect(
        nudge(
          dismissCount: 1,
          lastDismissedAt: now.subtract(const Duration(days: 6, hours: 23)),
        ),
        isFalse,
      );
      expect(
        nudge(
          dismissCount: 1,
          lastDismissedAt: now.subtract(const Duration(days: 7)),
        ),
        isTrue,
      );
    });

    test('세 번 닫으면 더는 보여주지 않는다', () {
      expect(
        nudge(
          dismissCount: 3,
          lastDismissedAt: now.subtract(const Duration(days: 365)),
        ),
        isFalse,
      );
    });
  });
}
