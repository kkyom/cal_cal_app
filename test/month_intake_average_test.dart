import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:flutter_test/flutter_test.dart';

/// 달 요약 카드의 하루 평균 섭취 계산.

DayIntake _kcal(double kcal) =>
    DayIntake(kcal: kcal, carb: kcal / 10, protein: kcal / 20, fat: kcal / 40);

void main() {
  group('MonthIntakeAverage', () {
    test('기록한 날만 분모로 삼는다', () {
      final summary = MonthRecordSummary.of(
        DateTime(2026, 11),
        markKindFor: (d) => switch (d.day) {
          1 => FlameMarkKind.big,
          2 => FlameMarkKind.small,
          3 => FlameMarkKind.ember,
          _ => FlameMarkKind.empty,
        },
        today: DateTime(2026, 12, 15),
      );
      final average = MonthIntakeAverage.of(
        summary,
        // 기록 없는 날에 값을 줘도 세지 않는다(표시가 기준이다).
        intakeFor: (d) => d.day <= 3 ? _kcal(d.day * 1000.0) : _kcal(0),
      )!;
      expect(average.days, 3);
      expect(average.kcal, 2000);
      expect(average.carb, 200);
      expect(average.protein, 100);
      expect(average.fat, 50);
    });

    test('오늘 뒤의 날은 미리 적어 둔 기록이 있어도 세지 않는다', () {
      final summary = MonthRecordSummary.of(
        DateTime(2026, 12),
        markKindFor: (_) => FlameMarkKind.big,
        today: DateTime(2026, 12, 14, 23, 59),
      );
      final average = MonthIntakeAverage.of(
        summary,
        intakeFor: (d) => _kcal(d.day <= 14 ? 1500 : 9000),
      )!;
      expect(average.days, 14);
      expect(average.kcal, 1500);
    });

    test('기록한 날이 없는 달은 null 이다', () {
      final empty = MonthRecordSummary.of(
        DateTime(2026, 10),
        markKindFor: (_) => FlameMarkKind.empty,
        today: DateTime(2026, 12, 15),
      );
      expect(
        MonthIntakeAverage.of(empty, intakeFor: (_) => _kcal(1000)),
        isNull,
      );

      // 앞날의 달도 통째로 빈다.
      final future = MonthRecordSummary.of(
        DateTime(2027, 1),
        markKindFor: (_) => FlameMarkKind.big,
        today: DateTime(2026, 12, 15),
      );
      expect(
        MonthIntakeAverage.of(future, intakeFor: (_) => _kcal(1000)),
        isNull,
      );

      // 표시는 있는데 섭취를 읽지 못한 날만 있으면 셀 날이 없다.
      final recorded = MonthRecordSummary.of(
        DateTime(2026, 11),
        markKindFor: (_) => FlameMarkKind.ember,
        today: DateTime(2026, 12, 15),
      );
      expect(MonthIntakeAverage.of(recorded, intakeFor: (_) => null), isNull);
    });

    test('표시는 있는데 섭취가 없는 날은 분모에서 뺀다', () {
      final summary = MonthRecordSummary.of(
        DateTime(2026, 11),
        markKindFor: (d) =>
            d.day <= 2 ? FlameMarkKind.big : FlameMarkKind.empty,
        today: DateTime(2026, 12, 15),
      );
      final average = MonthIntakeAverage.of(
        summary,
        intakeFor: (d) => d.day == 1 ? _kcal(1800) : null,
      )!;
      expect(average.days, 1);
      expect(average.kcal, 1800);
    });
  });

  group('DayIntake.ofMeals', () {
    test('kcalOverride 가 있는 음식은 그 값을, 탄수화물은 식이섬유를 빼지 않고 더한다', () {
      final intake = DayIntake.ofMeals([
        MealEntry(
          name: '아침',
          isFixed: true,
          foods: const [
            // 열량만 있는 음식: 탄단지로 계산하지 않고 kcalOverride 를 쓴다.
            FoodRecord(
              name: '편의점 도시락',
              carb: 10,
              protein: 0,
              fat: 0,
              kcalOverride: 500,
            ),
          ],
        ),
        MealEntry(
          name: '점심',
          isFixed: true,
          foods: const [
            // (30 - 10) × 4 + 10 × 4 + 5 × 9 = 165 kcal.
            FoodRecord(name: '현미밥', carb: 30, protein: 10, fat: 5, fiber: 10),
          ],
        ),
        MealEntry(name: '저녁', isFixed: true),
      ]);
      expect(intake.kcal, 665);
      expect(intake.carb, 40);
      expect(intake.protein, 10);
      expect(intake.fat, 5);

      // 그날 평균에도 그대로 쓰인다.
      final summary = MonthRecordSummary.of(
        DateTime(2026, 11),
        markKindFor: (d) =>
            d.day <= 2 ? FlameMarkKind.big : FlameMarkKind.empty,
        today: DateTime(2026, 12, 15),
      );
      final average = MonthIntakeAverage.of(
        summary,
        intakeFor: (d) => d.day == 1 ? intake : _kcal(1335),
      )!;
      expect(average.kcal, 1000);
    });
  });
}
