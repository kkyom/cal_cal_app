import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';

HabitReminder _habit(
  int id, {
  bool enabled = true,
  List<int> weekdays = const [1],
}) => HabitReminder(
  id: id,
  name: '알림 $id',
  hour: 9,
  minute: 0,
  weekdays: weekdays,
  enabled: enabled,
);

void main() {
  group('설정 알림 카드 요약', () {
    test('리마인더만 켜져 있으면 리마인더만', () {
      expect(
        notificationSummary(
          dailyReminderEnabled: true,
          habitReminders: const [],
        ),
        '저녁 8시 리마인더',
      );
    });

    test('켜진 내 알림만 세고, 꺼졌거나 요일이 없는 것은 뺀다', () {
      expect(
        notificationSummary(
          dailyReminderEnabled: false,
          habitReminders: [
            _habit(1),
            _habit(2, weekdays: const [1, 3, 5]),
            _habit(3, enabled: false),
            _habit(4, weekdays: const []),
          ],
        ),
        '내 알림 2개',
      );
    });

    test('둘 다면 가운뎃점으로 잇는다', () {
      expect(
        notificationSummary(
          dailyReminderEnabled: true,
          habitReminders: [_habit(1), _habit(2)],
        ),
        '저녁 8시 리마인더 · 내 알림 2개',
      );
    });

    test('둘 다 없으면 모두 꺼져 있다고 알린다', () {
      expect(
        notificationSummary(
          dailyReminderEnabled: false,
          habitReminders: [_habit(1, enabled: false)],
        ),
        '알림이 모두 꺼져 있어요',
      );
    });
  });
}
