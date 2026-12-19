import 'package:cal_cal_app/goal_date.dart';
import 'package:flutter_test/flutter_test.dart';

/// 목표 점검과 목표 수정이 함께 쓰는 목표일 표기(2026-12-19).
void main() {
  final today = DateTime(2026, 12, 21, 23, 30);

  test('앞으로 남은 날은 "(N일 뒤)"를 붙인다', () {
    expect(
      formatGoalDateWithDays(DateTime(2027, 3, 1), today: today),
      '2027.03.01 (70일 뒤)',
    );
    expect(
      formatGoalDateWithDays(DateTime(2026, 12, 22, 0, 10), today: today),
      '2026.12.22 (1일 뒤)',
    );
  });

  test('오늘은 "(오늘)", 지난 날은 "(N일 지남)"이다', () {
    expect(
      formatGoalDateWithDays(DateTime(2026, 12, 21), today: today),
      '2026.12.21 (오늘)',
    );
    expect(
      formatGoalDateWithDays(DateTime(2026, 12, 18), today: today),
      '2026.12.18 (3일 지남)',
    );
  });
}
