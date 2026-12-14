import 'models.dart';
import 'month_record_summary.dart';

/// 하루에 먹은 양: kcal 과 탄·단·지 g.
class DayIntake {
  const DayIntake({
    required this.kcal,
    required this.carb,
    required this.protein,
    required this.fat,
  });

  /// 그날 끼니들의 음식을 모두 더한다. kcal 은 달성 판정과 같은 기준(음식별
  /// [FoodRecord.kcal] 합, `kcalOverride`가 있으면 그 값)이고, 탄수화물은 대시보드와
  /// 같은 기준인 [FoodRecord.carb] 합이다(식이섬유를 빼지 않는다).
  factory DayIntake.ofMeals(Iterable<MealEntry> meals) {
    var kcal = 0.0, carb = 0.0, protein = 0.0, fat = 0.0;
    for (final meal in meals) {
      for (final f in meal.foods) {
        kcal += f.kcal;
        carb += f.carb;
        protein += f.protein;
        fat += f.fat;
      }
    }
    return DayIntake(kcal: kcal, carb: carb, protein: protein, fat: fat);
  }

  final double kcal;
  final double carb;
  final double protein;
  final double fat;
}

/// 한 달 동안 기록한 날의 하루 평균 섭취.
///
/// 기록 탭 달 요약 카드가 kcal 을 쓰고, 탄·단·지 g 평균은 다음에 붙을 리포트
/// 화면을 위해 함께 둔다. [MonthRecordSummary]에는 kcal 을 싣지 않는다: 그 객체는
/// 공유 이미지로 넘어가서, 거기 실으면 남에게 보이는 그림에 새기 쉽다.
class MonthIntakeAverage {
  const MonthIntakeAverage({
    required this.days,
    required this.kcal,
    required this.carb,
    required this.protein,
    required this.fat,
  });

  /// [summary]의 기록한 날([MonthRecordSummary.marks], 오늘 뒤의 날은 이미 빠져
  /// 있다)만 분모로 삼아 평균을 낸다. 기록 없는 날은 0 kcal 로 세지 않는다.
  /// 표시는 있는데 [intakeFor]가 null 을 주는 날은 둘이 어긋난 것이라 빼고 센다.
  /// 셀 날이 하루도 없으면 null 이다.
  static MonthIntakeAverage? of(
    MonthRecordSummary summary, {
    required DayIntake? Function(DateTime day) intakeFor,
  }) {
    final month = summary.month;
    var days = 0;
    var kcal = 0.0, carb = 0.0, protein = 0.0, fat = 0.0;
    for (final d in summary.marks.keys) {
      final intake = intakeFor(DateTime(month.year, month.month, d));
      if (intake == null) continue;
      days++;
      kcal += intake.kcal;
      carb += intake.carb;
      protein += intake.protein;
      fat += intake.fat;
    }
    if (days == 0) return null;
    return MonthIntakeAverage(
      days: days,
      kcal: kcal / days,
      carb: carb / days,
      protein: protein / days,
      fat: fat / days,
    );
  }

  /// 평균을 낸 날 수(분모).
  final int days;

  /// 하루 평균 kcal / 탄수화물·단백질·지방 g.
  final double kcal;
  final double carb;
  final double protein;
  final double fat;
}
