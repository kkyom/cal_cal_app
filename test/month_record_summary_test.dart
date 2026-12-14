import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:flutter_test/flutter_test.dart';

/// 한 달 기록 요약과 공유 이미지 문구.

/// 1일부터 [days]일까지 기록한 달(전부 "기록만").
MonthRecordSummary _recorded(int days, {int month = 8}) =>
    MonthRecordSummary.of(
      DateTime(2026, month),
      markKindFor: (d) =>
          d.day <= days ? FlameMarkKind.ember : FlameMarkKind.empty,
      today: DateTime(2026, 12, 14),
    );

void main() {
  group('MonthRecordSummary', () {
    test('종류별 일수를 세고, 기록 없는 날은 담지 않는다', () {
      final summary = MonthRecordSummary.of(
        DateTime(2026, 8, 20),
        markKindFor: (d) => switch (d.day) {
          <= 3 => FlameMarkKind.big,
          <= 5 => FlameMarkKind.small,
          6 => FlameMarkKind.ember,
          7 => FlameMarkKind.blank,
          _ => FlameMarkKind.empty,
        },
        today: DateTime(2026, 12, 14),
      );
      // 어느 날을 넘겨도 그 달 1일로 맞춘다.
      expect(summary.month, DateTime(2026, 8));
      expect(summary.achievedDays, 3);
      expect(summary.nearDays, 2);
      expect(summary.recordedOnlyDays, 1);
      expect(summary.recordedDays, 6);
      expect(summary.isEmpty, isFalse);
      expect(summary.marks.keys, [1, 2, 3, 4, 5, 6]);
      expect(summary.marks[7], isNull);
      expect(
        () => summary.marks[9] = FlameMarkKind.big,
        throwsUnsupportedError,
      );
    });

    test('오늘 뒤의 날은 기록이 있어도 세지 않는다', () {
      final summary = MonthRecordSummary.of(
        DateTime(2026, 12),
        markKindFor: (_) => FlameMarkKind.big,
        today: DateTime(2026, 12, 14, 23, 59),
      );
      expect(summary.recordedDays, 14);
      expect(summary.marks.keys.last, 14);

      // 앞날의 달은 통째로 빈다.
      final next = MonthRecordSummary.of(
        DateTime(2027, 1),
        markKindFor: (_) => FlameMarkKind.big,
        today: DateTime(2026, 12, 14),
      );
      expect(next.isEmpty, isTrue);
    });

    test('주는 일요일부터 시작하고 달에 따라 4~6주다', () {
      // 2026-08-01 은 토요일: 첫 주에 하루, 6주.
      final august = _recorded(0).weeks;
      expect(august, hasLength(6));
      expect(august.first, [null, null, null, null, null, null, 1]);
      expect(august.last, [30, 31, null, null, null, null, null]);

      // 2026-02-01 은 일요일이고 28일: 빈칸 없는 4주.
      final february = _recorded(0, month: 2).weeks;
      expect(february, hasLength(4));
      expect(february.first, [1, 2, 3, 4, 5, 6, 7]);
      expect(february.last, [22, 23, 24, 25, 26, 27, 28]);

      // 2026-12-01 은 화요일: 5주.
      final december = _recorded(0, month: 12).weeks;
      expect(december, hasLength(5));
      expect(december.first, [null, null, 1, 2, 3, 4, 5]);
      for (final week in [...august, ...february, ...december]) {
        expect(week, hasLength(7));
      }
    });
  });

  group('공유 이미지 문구', () {
    test('기록한 날이 7일 미만이면 다짐, 7일부터는 그 달 이름을 넣는다', () {
      expect(recordShareBubbleCopy(_recorded(1)), '이제 진짜 불 붙인다');
      expect(recordShareBubbleCopy(_recorded(6)), '이제 진짜 불 붙인다');
      expect(recordShareBubbleCopy(_recorded(7)), '8월도 잘 탔다!');
      expect(recordShareBubbleCopy(_recorded(31, month: 10)), '10월도 잘 탔다!');
    });

    test('말풍선에는 숫자로 된 일수를 넣지 않는다', () {
      for (final days in [1, 6, 7, 20, 31]) {
        final copy = recordShareBubbleCopy(_recorded(days));
        expect(copy.contains('$days일'), isFalse, reason: copy);
      }
    });

    test('읽기 도구 설명은 기록한 날만 말하고, 하루도 없는 종류는 뺀다', () {
      final label = recordShareImageLabel(_recorded(3));
      expect(label, '2026년 8월 기록 이미지, 기록한 날 3일, 기록만 3일');
      expect(label.contains('기록 없'), isFalse);
    });
  });
}
