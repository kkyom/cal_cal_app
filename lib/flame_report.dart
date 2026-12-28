import 'dart:math' as math;

import 'firestore_service.dart' show GoalAchievement, goalAchievementFor;
import 'flame_status.dart';
import 'food_item.dart';
import 'models.dart';
import 'month_intake_average.dart';
import 'month_record_summary.dart';

/// 한 달에 기록한 날이 이보다 적으면 불꽃이가 아직 읽을 게 모자라다고 본다. 달
/// 요약 카드의 말풍선(지켜보는 중)과 불꽃이 리포트의 '찾은 것'이 같은 값을 쓴다.
/// `record_summary_card.dart`가 같은 이름으로 내보낸다.
const int recordSummaryReadDays = 7;

/// 코칭 규칙의 조건 숫자(초안). 바꿀 때는 여기만 고친다.
abstract final class FlameReportThresholds {
  /// 단백질이 모자람: 평균이 목표의 이 비율 아래.
  static const double proteinLowRatio = 0.8;

  /// 모자란 날이 많음: 모자란 날이 기록한 날의 이 비율을 넘음.
  static const double underManyShare = 0.5;

  /// 주말에 넘음: 기록한 토·일 가운데 넘은 날이 이 비율을 넘음.
  static const double weekendOverShare = 0.5;

  /// 주말에 넘음: 기록한 토·일이 이만큼은 있어야 본다.
  static const int weekendOverMinDays = 2;

  /// 지방·탄수화물이 많음: 평균이 목표의 이 비율 위.
  static const double fatHighRatio = 1.2;
  static const double carbHighRatio = 1.2;

  /// 한 음식에 많이 기댐: 한 음식이 그 달 음식 기록 횟수의 이 비율 이상.
  static const double oneFoodShare = 0.3;

  /// 한 음식에 많이 기댐: 그 달 음식 기록이 이 횟수는 넘어야 본다(기록이 몇 개
  /// 안 될 때 한두 번 먹은 음식이 걸리지 않게). 이 값과 [oneFoodShare]로 한
  /// 음식이 적어도 5번은 나와야 걸린다.
  static const int oneFoodMinRecords = 15;

  /// 목표 근처인 날이 많음: 목표 근처가 기록한 날의 이 비율 이상.
  static const double nearMostShare = 0.7;

  /// 길게 이어 기록함: 그 달 안에서 이어 기록한 가장 긴 날 수가 이 이상.
  static const int longStreakDays = 7;

  /// 단백질을 채움: 평균이 목표의 이 비율 이상.
  static const double proteinGoodRatio = 0.9;

  /// 주말에도 고름: 주말 평균 kcal 이 평일 평균에서 이 비율 안쪽.
  static const double weekendSteadyRatio = 0.1;

  /// 주말에도 고름: 평일·주말 양쪽 다 기록한 날이 이만큼은 있어야 본다.
  static const int weekendSteadyMinDays = 2;

  /// 기록한 날이 늘었음: 지난달보다 이 일수 이상.
  static const int moreDaysMin = 3;

  /// 목표 근처인 날이 늘었음: 지난달보다 이 일수 이상.
  static const int moreNearMin = 2;

  /// 단백질이 나아졌음: 하루 평균이 지난달보다 이 g 이상.
  static const double proteinUpGrams = 10;

  /// 탄단지 결론: 셋 다 목표에서 이 비율 안쪽이면 '가까웠어요'라고 말한다.
  static const double macroNearRatio = 0.1;

  /// 자주 먹는 음식 카드에 보이는 수.
  static const int topFoodCount = 5;

  /// 단백질이 모자랄 때 권할 음식을 찾는 범위(자주 먹은 음식 위에서 이만큼).
  static const int proteinSuggestPool = 5;

  /// 한 번으로 다 채우지 못해도 '한 번에 N g 채울 수 있어요', '한 번이 N g이에요'로
  /// 말할 만한 단백질 g. 이보다 적은 음식뿐이면 음식을 말하지 않는다.
  static const int proteinSuggestMinGrams = 10;

  /// 단백질이 하루 이만큼 이상 모자라고 한 번으로 채울 음식이 없으면 세 끼에 나눠
  /// 챙길 양을 말한다.
  static const int proteinSplitMinGrams = 30;
}

/// 무료 미리보기에서 가린 찾은 것의 주제. 무엇에서 찾았는지만 말하고 많고 적음과
/// 잘잘못은 흘리지 않는다(Figma 55절 마). [label] 뒤에 [tail]을 붙여 한 줄로 읽는다.
enum FlameReportTopic {
  protein('단백질'),
  carb('탄수화물'),
  fat('지방'),
  dailyIntake('하루 먹은 양'),
  weekend('주말 식사'),
  frequentFood('자주 먹는 음식'),
  nearGoal('목표 근처인 날'),
  streak('이어서 기록한 날'),
  lastMonth('지난달', '과 비교해 찾은 것');

  const FlameReportTopic(this.label, [this.tail = '에서 찾은 것']);

  final String label;
  final String tail;
}

/// 코칭 규칙. 위가 우선이고, 앞 6개는 짚는 규칙, 뒤 7개는 칭찬하는 규칙이다.
/// [bubble]은 사용자 확정 문구라 고치지 않는다(숫자 없음). 본문·보조 줄은
/// `flame_report_copy.dart`가 숫자를 넣어 만든다.
enum FlameReportRule {
  proteinLow('단백질 장작이 모자라', FlameReportTopic.protein),
  underMany('조금만 더 먹여줘', FlameReportTopic.dailyIntake),
  weekendOver('주말엔 불이 좀 컸지?', FlameReportTopic.weekend),
  fatHigh('기름을 좀 많이 부었네', FlameReportTopic.fat),
  carbHigh('탄수화물이 좀 넘쳤어', FlameReportTopic.carb),
  oneFood('다양하게 먹어볼까?', FlameReportTopic.frequentFood),
  nearMost('이번 달 불 조절 잘했어', FlameReportTopic.nearGoal, praise: true),
  longStreak('불씨를 오래 살렸어!', FlameReportTopic.streak, praise: true),
  proteinGood('단백질 장작 든든했어', FlameReportTopic.protein, praise: true),
  weekendSteady('주말에도 꾸준하구나?', FlameReportTopic.weekend, praise: true),
  moreDays('지난달보다 자주 봤네!', FlameReportTopic.lastMonth, praise: true),
  moreNear('지난달보다 잘 탔어!', FlameReportTopic.nearGoal, praise: true),
  proteinUp('전보다 단백질 장작이 늘었어', FlameReportTopic.protein, praise: true);

  const FlameReportRule(this.bubble, this.topic, {this.praise = false});

  /// 불꽃이 말풍선(반말).
  final String bubble;

  /// 무료 미리보기에서 이 규칙을 가릴 때 보이는 주제.
  final FlameReportTopic topic;

  /// 칭찬하는 규칙인지(아니면 짚는 규칙).
  final bool praise;
}

/// 리포트가 읽는 기록한 날 하루.
class ReportDay {
  const ReportDay({
    required this.intake,
    required this.goalKcal,
    this.foods = const [],
  });

  /// 그날 끼니들로 만든다. [goalKcal]은 저장 당시 목표 스냅샷(없으면 null).
  factory ReportDay.ofMeals(
    Iterable<MealEntry> meals, {
    required double? goalKcal,
  }) => ReportDay(
    intake: DayIntake.ofMeals(meals),
    goalKcal: goalKcal,
    foods: [for (final m in meals) ...m.foods],
  );

  /// 먹은 양. kcal 은 달성 판정과 같은 기준이다.
  final DayIntake intake;

  /// 저장 당시 목표 kcal 스냅샷. null 이면 그날은 목표 근처·넘음·모자람으로
  /// 가를 수 없다(달력이 '기록만'으로 그리는 날).
  final double? goalKcal;

  /// 그날 기록한 음식(끼니 순서대로).
  final List<FoodRecord> foods;
}

/// 지금 목표의 탄단지 g. 날짜별 스냅샷이 없어 리포트는 지난달에도 이것을 쓴다.
class ReportGoals {
  const ReportGoals({
    required this.carb,
    required this.protein,
    required this.fat,
  });

  final double carb;
  final double protein;
  final double fat;
}

/// 목표 근처의 폭: 목표에서 이 kcal 안쪽이면 목표 근처다(달력의 근접 경계,
/// [goalAchievementFor]의 ±300 과 같다). 하루 평균 그래프의 띠가 쓴다.
const double reportNearKcal = 300;

/// 기록한 날의 kcal 이 목표에서 어디쯤인지.
enum DayBand {
  /// 목표에서 300kcal 안쪽(달력의 달성 + 근접).
  near,

  /// 목표보다 300kcal 넘게 많음.
  over,

  /// 목표보다 300kcal 넘게 적음.
  under,
}

/// 달력과 같은 판정([goalAchievementFor])으로 그날을 가른다. 목표 스냅샷이 없으면
/// null(가를 수 없음)이다.
DayBand? dayBandFor({required double intakeKcal, required double? goalKcal}) {
  switch (goalAchievementFor(intakeKcal: intakeKcal, goalKcal: goalKcal)) {
    case GoalAchievement.good:
    case GoalAchievement.warn:
      return DayBand.near;
    case GoalAchievement.bad:
      return intakeKcal > goalKcal! ? DayBand.over : DayBand.under;
    case GoalAchievement.none:
      return null;
  }
}

/// 한 달 동안 먹은 음식 하나(이름 앞뒤 공백을 다듬어 같은 이름끼리 센다).
class FrequentFood {
  const FrequentFood({
    required this.name,
    required this.count,
    required this.protein,
  });

  final String name;

  /// 기록한 횟수.
  final int count;

  /// 한 번 먹을 때([proteinPerServing])의 단백질 g 평균.
  final double protein;
}

/// 기록 한 건을 '한 번 먹는 양'으로 본 단백질 g. 1개 용량과 기록한 양 가운데 적은
/// 쪽이다.
///
/// 한 끼에 같은 음식을 여러 번 담으면 기록 한 건으로 합쳐지므로(food_merge.dart)
/// 기록한 양을 그대로 쓰면 세 병이 '한 번'이 된다. 거꾸로 1개 용량만 쓰면 큰 통에
/// 든 단백질 파우더는 한 통이 '한 번'이 된다. 음식 정보가 없는 기록(직접 기록)과
/// 1개 용량이 아닌 기준량만 있는 음식([FoodItem.isBasisAmount], 원재료나 마이
/// 식단에서 기준량을 고친 것)은 기록한 양을 쓴다.
///
/// 저장된 1개 용량이 진짜 1개가 아닐 때가 있다. 용량이 빈 가공식품과 옛 원재료
/// 기록은 100g, 양을 고친 사진 분석·직접 기록은 고치기 전 양이라 실제보다 적게
/// 센다. 여러 개를 담은 기록을 별로 저장한 마이 식단 항목은 담은 양 전체가 1개다.
double proteinPerServing(FoodRecord food) {
  final source = food.sourceFoodItemJson;
  if (source == null || source.isEmpty) return food.protein;
  final item = FoodItem.fromJson(source);
  if (item.isBasisAmount || item.servingAmount <= 0) return food.protein;
  return math.min(food.protein, item.proteinFor(item.servingAmount));
}

/// 기록한 날의 탄·단·지 하루 평균 g.
typedef MacroAverage = ({double carb, double protein, double fat});

/// 탄·단·지가 열량에서 차지하는 몫(퍼센트, 정수). 셋을 더하면 100이다.
typedef MacroPercents = ({int carb, int protein, int fat});

/// [macros]의 열량 비율(탄 4 · 단 4 · 지 9 kcal/g). 내림한 뒤 남는 몫을 나머지가
/// 큰 순서로 1씩 나눠 줘 합이 늘 100이다. 셋 다 0이면 null.
MacroPercents? macroKcalPercents(MacroAverage macros) {
  final kcals = [macros.carb * 4, macros.protein * 4, macros.fat * 9];
  final total = kcals[0] + kcals[1] + kcals[2];
  if (total <= 0) return null;
  final exact = [for (final k in kcals) k * 100 / total];
  final floors = [for (final e in exact) e.floor()];
  var left = 100 - (floors[0] + floors[1] + floors[2]);
  // 나머지가 큰 것부터(같으면 탄·단·지 순).
  final order = [0, 1, 2]
    ..sort((a, b) {
      final byRest = (exact[b] - floors[b]).compareTo(exact[a] - floors[a]);
      return byRest != 0 ? byRest : a.compareTo(b);
    });
  for (final i in order) {
    if (left <= 0) break;
    floors[i]++;
    left--;
  }
  return (carb: floors[0], protein: floors[1], fat: floors[2]);
}

/// 기록한 날 하루의 먹은 양(하루 평균 카드의 날마다 막대 하나).
class ReportDayKcal {
  const ReportDayKcal({
    required this.date,
    required this.kcal,
    required this.band,
  });

  final DateTime date;

  /// 그날 먹은 kcal(달성 판정과 같은 기준).
  final double kcal;

  /// 그날 목표 스냅샷으로 가른 묶음. 스냅샷이 없으면 null.
  final DayBand? band;
}

/// 한 달의 기록을 읽어 낸 값들. 규칙과 화면이 함께 쓴다.
class FlameReportMonth {
  FlameReportMonth._({
    required this.summary,
    required this.average,
    required this.near,
    required this.over,
    required this.under,
    required this.unjudged,
    required this.achieved,
    required this.dayKcals,
    required this.goalKcal,
    required this.goalKcalVaried,
    required this.macros,
    required this.weekendDays,
    required this.weekendOver,
    required this.weekdayKcal,
    required this.weekendKcal,
    required this.weekdayKcalDays,
    required this.weekendKcalDays,
    required this.longestStreak,
    required this.foods,
    required this.foodRecords,
  });

  /// [month]가 든 달을 [dayFor]로 읽는다. [today] 뒤의 날은 세지 않는다(달력·요약
  /// 카드와 같다).
  factory FlameReportMonth.of(
    DateTime month, {
    required DateTime today,
    required ReportDay? Function(DateTime day) dayFor,
  }) {
    final first = DateTime(month.year, month.month);
    final days = <int, ReportDay>{};
    // 요약 카드와 같은 기록한 날: 달력의 불꽃 표시 판정을 그대로 거친다.
    final summary = MonthRecordSummary.of(
      first,
      markKindFor: (day) {
        final record = dayFor(day);
        if (record != null) days[day.day] = record;
        return flameMarkKindFor(
          achievement: record == null
              ? GoalAchievement.none
              : goalAchievementFor(
                  intakeKcal: record.intake.kcal,
                  goalKcal: record.goalKcal,
                ),
          hasRecord: record != null,
          day: day,
          today: today,
        );
      },
      today: today,
    );
    final recorded = summary.marks.keys.toList()..sort();
    final average = MonthIntakeAverage.of(
      summary,
      intakeFor: (day) => days[day.day]?.intake,
    );

    var near = 0, over = 0, under = 0, unjudged = 0;
    var achieved = 0;
    final dayKcals = <ReportDayKcal>[];
    var goalSum = 0.0, goalDays = 0;
    double? firstGoal;
    var goalVaried = false;
    var macroDays = 0;
    var carb = 0.0, protein = 0.0, fat = 0.0;
    var weekendDays = 0, weekendOver = 0;
    var weekdayKcal = 0.0, weekendKcal = 0.0;
    var weekdayKcalDays = 0, weekendKcalDays = 0;
    var longest = 0, run = 0;
    int? previousDay;
    final counts = <String, int>{};
    final proteinSums = <String, double>{};
    final lastSeen = <String, int>{};
    var order = 0;

    for (final d in recorded) {
      final record = days[d]!;
      final date = DateTime(first.year, first.month, d);
      final intake = record.intake;
      final band = dayBandFor(
        intakeKcal: intake.kcal,
        goalKcal: record.goalKcal,
      );
      dayKcals.add(ReportDayKcal(date: date, kcal: intake.kcal, band: band));
      if (goalAchievementFor(
            intakeKcal: intake.kcal,
            goalKcal: record.goalKcal,
          ) ==
          GoalAchievement.good) {
        achieved++;
      }
      switch (band) {
        case DayBand.near:
          near++;
        case DayBand.over:
          over++;
        case DayBand.under:
          under++;
        case null:
          unjudged++;
      }
      final goal = record.goalKcal;
      if (goal != null) {
        goalSum += goal;
        goalDays++;
        if (firstGoal == null) {
          firstGoal = goal;
        } else if (goal != firstGoal) {
          goalVaried = true;
        }
      }
      if (intake.carb + intake.protein + intake.fat > 0) {
        macroDays++;
        carb += intake.carb;
        protein += intake.protein;
        fat += intake.fat;
      }
      final weekend =
          date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
      if (weekend) {
        weekendDays++;
        if (band == DayBand.over) weekendOver++;
        weekendKcal += intake.kcal;
        weekendKcalDays++;
      } else {
        weekdayKcal += intake.kcal;
        weekdayKcalDays++;
      }
      run = previousDay != null && previousDay == d - 1 ? run + 1 : 1;
      if (run > longest) longest = run;
      previousDay = d;
      for (final food in record.foods) {
        final name = food.name.trim();
        if (name.isEmpty) continue;
        counts[name] = (counts[name] ?? 0) + 1;
        proteinSums[name] = (proteinSums[name] ?? 0) + proteinPerServing(food);
        lastSeen[name] = order++;
      }
    }

    final names = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) return byCount;
        // 같은 횟수면 최근에 먹은 것 먼저.
        return lastSeen[b]!.compareTo(lastSeen[a]!);
      });

    return FlameReportMonth._(
      summary: summary,
      average: average,
      near: near,
      over: over,
      under: under,
      unjudged: unjudged,
      achieved: achieved,
      dayKcals: dayKcals,
      goalKcal: goalDays == 0 ? null : goalSum / goalDays,
      goalKcalVaried: goalVaried,
      macros: macroDays == 0
          ? null
          : (
              carb: carb / macroDays,
              protein: protein / macroDays,
              fat: fat / macroDays,
            ),
      weekendDays: weekendDays,
      weekendOver: weekendOver,
      weekdayKcal: weekdayKcalDays == 0 ? null : weekdayKcal / weekdayKcalDays,
      weekendKcal: weekendKcalDays == 0 ? null : weekendKcal / weekendKcalDays,
      weekdayKcalDays: weekdayKcalDays,
      weekendKcalDays: weekendKcalDays,
      longestStreak: longest,
      foods: [
        for (final n in names)
          FrequentFood(
            name: n,
            count: counts[n]!,
            protein: proteinSums[n]! / counts[n]!,
          ),
      ],
      foodRecords: order,
    );
  }

  /// 달력·요약 카드와 같은 기록한 날 요약. 공유 이미지로 넘기는 객체라 리포트
  /// 값은 싣지 않는다.
  final MonthRecordSummary summary;

  /// 기록한 날의 하루 평균(요약 카드와 같은 계산). 기록한 날이 없으면 null.
  final MonthIntakeAverage? average;

  /// 목표 근처 / 넘은 날 / 모자란 날 / 목표 스냅샷이 없어 가를 수 없는 날.
  /// 넷을 더하면 [recordedDays]다.
  final int near;
  final int over;
  final int under;
  final int unjudged;

  /// 목표 근처([near]) 가운데 달력이 '달성'으로 그리는 날(목표에서 100kcal 안쪽,
  /// [GoalAchievement.good]).
  final int achieved;

  /// 기록한 날마다 먹은 양, 날짜 순.
  final List<ReportDayKcal> dayKcals;

  /// 그 달 기록한 날의 목표 스냅샷 평균. 스냅샷이 하나도 없으면 null.
  final double? goalKcal;

  /// 그 달 안에서 목표가 바뀌었는지(스냅샷이 둘 이상 다른 값).
  final bool goalKcalVaried;

  /// 탄단지가 있는 기록한 날(셋의 합이 0보다 큰 날)의 하루 평균 g. 그런 날이
  /// 없으면 null. 열량만 있는 음식만 기록한 날은 분모에서 빠진다.
  final MacroAverage? macros;

  /// 기록한 토·일 수와 그 가운데 넘은 날 수.
  final int weekendDays;
  final int weekendOver;

  /// 평일·주말 기록한 날의 하루 평균 kcal 과 그 날 수.
  final double? weekdayKcal;
  final double? weekendKcal;
  final int weekdayKcalDays;
  final int weekendKcalDays;

  /// 그 달 안에서 하루도 빠지지 않고 이어 기록한 가장 긴 날 수.
  final int longestStreak;

  /// 이번 달 먹은 음식, 많이 먹은 순(같으면 최근에 먹은 것 먼저).
  final List<FrequentFood> foods;

  /// 이름이 있는 음식 기록의 총 횟수.
  final int foodRecords;

  DateTime get month => summary.month;
  int get recordedDays => summary.recordedDays;

  /// 목표 근처·넘음·모자람으로 가른 날 수.
  int get judgedDays => near + over + under;

  /// 가장 많이 먹은 날과 가장 적게 먹은 날. 같은 값이면 앞선 날이다. 기록한 날이
  /// 없으면 null 이고, 하루뿐이면 둘이 같은 날이다.
  ReportDayKcal? get highestDay => _extreme((a, b) => a.kcal > b.kcal);
  ReportDayKcal? get lowestDay => _extreme((a, b) => a.kcal < b.kcal);

  ReportDayKcal? _extreme(
    bool Function(ReportDayKcal a, ReportDayKcal b) beats,
  ) {
    ReportDayKcal? best;
    for (final day in dayKcals) {
      if (best == null || beats(day, best)) best = day;
    }
    return best;
  }
}

/// 지난달과 비교 카드가 보이는 모양.
enum FlameReportCompareKind {
  /// 지난달 기록이 하루도 없다. 칸 대신 '이번 달이 첫 기준' 안내를 둔다.
  firstMonth,

  /// 기록한 날·하루 평균·목표 근처 세 칸을 늘 견준다.
  full,
}

/// 지난달 값과 이번 달 값 한 쌍.
typedef ReportPair = ({int previous, int current});

/// 지난달과 비교 카드의 값. 지난달은 이번 달이 진행 중이어도 한 달 전체를 센다.
///
/// 차이는 화면이 말로 적는다. 퍼센트와 분모는 내지 않고, 하루 평균은 많고 적음만
/// 말하고 좋고 나쁨을 가르지 않는다.
class FlameReportComparison {
  const FlameReportComparison._({
    required this.previousMonth,
    required this.days,
    required this.averageKcal,
    required this.near,
  });

  /// [current]와 [previous](지난달 전체).
  factory FlameReportComparison.of(
    FlameReportMonth current,
    FlameReportMonth previous,
  ) {
    // 평균은 기록한 날이 없는 달만 null 이다. 그런 달은 0으로 둔다(지난달이
    // 0일이면 카드는 칸 대신 첫 기준 안내라 이 값을 보이지 않는다).
    return FlameReportComparison._(
      previousMonth: previous.month,
      days: (previous: previous.recordedDays, current: current.recordedDays),
      averageKcal: (
        previous: previous.average?.kcal.round() ?? 0,
        current: current.average?.kcal.round() ?? 0,
      ),
      near: (previous: previous.near, current: current.near),
    );
  }

  /// 지난달 1일.
  final DateTime previousMonth;

  /// 기록한 날 수.
  final ReportPair days;

  /// 기록한 날의 하루 평균 kcal(반올림). 기록한 날이 없는 달은 0.
  final ReportPair averageKcal;

  /// 목표 근처인 날 수. 목표 스냅샷이 없어 가를 수 없는 날은 세지 않는다.
  final ReportPair near;

  FlameReportCompareKind get kind => days.previous == 0
      ? FlameReportCompareKind.firstMonth
      : FlameReportCompareKind.full;
}

/// 구독 전용 불꽃이 리포트: 한 달 기록에서 고른 불꽃이 한마디와 찾은 것, 지난달과
/// 비교, 기록한 날 묶음, 하루 평균, 탄단지 비율, 자주 먹는 음식.
///
/// 규칙 기반이다(AI 호출 없음). 기록은 주입받은 [ReportDay] 함수로만 읽어
/// Firestore 를 직접 부르지 않는다(캐시 도우미는 `flame_report_open.dart`).
/// 이 값은 공유 이미지([MonthRecordSummary])로 넘기지 않는다.
class FlameReport {
  FlameReport._({
    required this.current,
    required this.previous,
    required this.goals,
    required this.today,
    required this.matched,
    required this.bubbleRule,
    required this.findings,
    required this.proteinSuggestion,
    required this.comparison,
  });

  /// [month]의 리포트. 지난달 말풍선 규칙을 이번 달 말풍선에서 건너뛰려고
  /// 지난달(그리고 지난달 규칙이 견주는 그 전달)까지 같은 방법으로 읽는다.
  factory FlameReport.of(
    DateTime month, {
    required DateTime today,
    required ReportDay? Function(DateTime day) dayFor,
    required ReportGoals? goals,
  }) {
    FlameReportMonth read(int back) => FlameReportMonth.of(
      DateTime(month.year, month.month - back),
      today: today,
      dayFor: dayFor,
    );
    final current = read(0);
    final previous = read(1);
    final beforePrevious = read(2);

    // 지난달 말풍선: 건너뛰기 없이 한 번만 고른다(그 전달로 더 거슬러 가지 않는다).
    final previousRules = _matchRules(previous, beforePrevious, goals);
    final previousBubble = previous.recordedDays < recordSummaryReadDays
        ? null
        : pickFlameReportBubble(previousRules, skip: null);

    final matched = _matchRules(current, previous, goals);
    final bubble = pickFlameReportBubble(matched, skip: previousBubble);
    final findings = pickFlameReportFindings(matched, bubble);
    return FlameReport._(
      current: current,
      previous: previous,
      goals: goals,
      today: today,
      matched: matched,
      bubbleRule: bubble,
      findings: findings,
      proteinSuggestion: _proteinSuggestion(
        current,
        goals,
        // 덜 먹어보라고 한 음식을 바로 옆 줄에서 다시 권하지 않는다.
        skipTop: findings.contains(FlameReportRule.oneFood),
      ),
      comparison: FlameReportComparison.of(current, previous),
    );
  }

  /// 이번 달과 지난달(한 달 전체). 지난달과 견주는 규칙과 그 문구, 지난달과
  /// 비교 카드가 모두 이 값을 쓴다.
  final FlameReportMonth current;
  final FlameReportMonth previous;

  /// 지금 목표의 탄단지. 목표가 없는 계정이면 null.
  final ReportGoals? goals;

  final DateTime today;

  /// 걸린 규칙 전부(위가 우선).
  final List<FlameReportRule> matched;

  /// 말풍선 규칙. 아무것도 안 걸렸으면 null. 기록이 적은 달([isLowData])이면
  /// 화면은 이 값을 쓰지 않는다.
  final FlameReportRule? bubbleRule;

  /// 찾은 것(최대 3). [bubbleRule]이 있으면 첫 줄이다.
  final List<FlameReportRule> findings;

  /// 무료 미리보기가 가리는 찾은 것: 첫 줄을 뺀 나머지 [findings]. 규칙 없이 채우는
  /// 줄(`flameReportFacts`)은 구독하고 열었을 때 기대에 못 미치므로 세지 않는다.
  List<FlameReportRule> get hiddenFindings =>
      isLowData ? const [] : findings.skip(1).toList();

  /// 단백질이 모자랄 때 권하는 음식. 없으면 null. 한 번으로 다 채워지는지는
  /// [proteinShortfall]과 견줘 본다.
  final FrequentFood? proteinSuggestion;

  /// 지난달과 비교 카드의 값.
  final FlameReportComparison comparison;

  DateTime get month => current.month;

  /// 기록한 날이 [recordSummaryReadDays]보다 적어 찾은 것을 보이지 않는 달.
  bool get isLowData => current.recordedDays < recordSummaryReadDays;

  /// 자주 먹는 음식 카드의 줄.
  List<FrequentFood> get topFoods =>
      current.foods.take(FlameReportThresholds.topFoodCount).toList();

  /// [today]가 든 달(아직 끝나지 않은 달)인지.
  bool get isOngoing => month.year == today.year && month.month == today.month;

  /// 이 달에 아직 기록할 수 있는 날 수(기록하지 않은 오늘부터 끝 날까지). 끝난
  /// 달은 0.
  int get daysLeft {
    if (!isOngoing) return 0;
    final last = DateTime(month.year, month.month + 1, 0).day;
    final recordedToday = current.dayKcals.any((d) => d.date.day == today.day);
    return last - today.day + (recordedToday ? 0 : 1);
  }

  /// 단백질이 목표보다 하루 모자란 g(반올림). 목표나 탄단지 기록이 없으면 null.
  int? get proteinShortfall => _proteinShortfall(current, goals);

  /// 목표에서 (비율로) 가장 많이 벗어난 탄단지 하나와 그 차이 g(반올림한 평균 −
  /// 반올림한 목표). 셋 다 [FlameReportThresholds.macroNearRatio] 안쪽이면 macro 가
  /// null 이다. 목표나 탄단지 기록이 없으면 통째로 null.
  ({ReportMacro? macro, int grams})? get macroGap {
    final m = current.macros;
    final g = goals;
    if (m == null || g == null) return null;
    if (g.carb <= 0 || g.protein <= 0 || g.fat <= 0) return null;
    final gaps = [
      (macro: ReportMacro.protein, value: m.protein, goal: g.protein),
      (macro: ReportMacro.carb, value: m.carb, goal: g.carb),
      (macro: ReportMacro.fat, value: m.fat, goal: g.fat),
    ];
    double ratio(({double goal, ReportMacro macro, double value}) x) =>
        (x.value - x.goal).abs() / x.goal;
    // 비율이 같으면 앞(단백질)이 이긴다.
    final far = gaps.reduce((a, b) => _above(ratio(b), ratio(a)) ? b : a);
    // 카드에 보이는 두 수(반올림한 평균·목표)를 뺀 값과 같아야 한다.
    final grams = far.value.round() - far.goal.round();
    if (grams == 0 || _atLeast(_T.macroNearRatio, ratio(far))) {
      return (macro: null, grams: 0);
    }
    return (macro: far.macro, grams: grams);
  }
}

/// 탄단지 하나.
enum ReportMacro { carb, protein, fat }

typedef _T = FlameReportThresholds;

const double _eps = 1e-9;

bool _atLeast(double a, double b) => a >= b - _eps;
bool _above(double a, double b) => a > b + _eps;
bool _below(double a, double b) => a < b - _eps;

int? _proteinShortfall(FlameReportMonth m, ReportGoals? goals) {
  final macros = m.macros;
  if (goals == null || macros == null) return null;
  // 카드에 보이는 두 수(반올림한 목표·평균)를 뺀 값과 같아야 한다.
  return goals.protein.round() - macros.protein.round();
}

/// 걸린 규칙을 위에서부터. [previous]는 지난달(기록이 없으면 견주는 칭찬이 걸리지
/// 않는다).
List<FlameReportRule> _matchRules(
  FlameReportMonth m,
  FlameReportMonth previous,
  ReportGoals? goals,
) {
  final days = m.recordedDays.toDouble();
  if (days == 0) return const [];
  // kcal 판정 규칙은 목표 스냅샷으로 가를 수 있는 날이 있을 때만.
  final judged = m.judgedDays > 0;
  final macros = m.macros;
  // 탄단지 규칙은 탄단지 목표(와 탄단지가 있는 기록)가 있을 때만.
  final g = macros == null ? null : goals;
  final hasPrevious = previous.recordedDays > 0;
  final top = m.foods.isEmpty ? null : m.foods.first;
  final weekday = m.weekdayKcal;
  final weekend = m.weekendKcal;

  bool matches(FlameReportRule rule) {
    switch (rule) {
      case FlameReportRule.proteinLow:
        return g != null &&
            g.protein > 0 &&
            _below(macros!.protein, g.protein * _T.proteinLowRatio);
      case FlameReportRule.underMany:
        return judged && _above(m.under.toDouble(), days * _T.underManyShare);
      case FlameReportRule.weekendOver:
        return judged &&
            m.weekendDays >= _T.weekendOverMinDays &&
            _above(
              m.weekendOver.toDouble(),
              m.weekendDays * _T.weekendOverShare,
            );
      case FlameReportRule.fatHigh:
        return g != null &&
            g.fat > 0 &&
            _above(macros!.fat, g.fat * _T.fatHighRatio);
      case FlameReportRule.carbHigh:
        return g != null &&
            g.carb > 0 &&
            _above(macros!.carb, g.carb * _T.carbHighRatio);
      case FlameReportRule.oneFood:
        return top != null &&
            m.foodRecords >= _T.oneFoodMinRecords &&
            _atLeast(top.count.toDouble(), m.foodRecords * _T.oneFoodShare);
      case FlameReportRule.nearMost:
        return judged && _atLeast(m.near.toDouble(), days * _T.nearMostShare);
      case FlameReportRule.longStreak:
        return m.longestStreak >= _T.longStreakDays;
      case FlameReportRule.proteinGood:
        return g != null &&
            g.protein > 0 &&
            _atLeast(macros!.protein, g.protein * _T.proteinGoodRatio);
      case FlameReportRule.weekendSteady:
        return judged &&
            weekday != null &&
            weekend != null &&
            weekday > 0 &&
            m.weekdayKcalDays >= _T.weekendSteadyMinDays &&
            m.weekendKcalDays >= _T.weekendSteadyMinDays &&
            _atLeast(
              weekday * _T.weekendSteadyRatio,
              (weekend - weekday).abs(),
            );
      case FlameReportRule.moreDays:
        return hasPrevious &&
            m.recordedDays - previous.recordedDays >= _T.moreDaysMin;
      case FlameReportRule.moreNear:
        return hasPrevious &&
            judged &&
            m.near - previous.near >= _T.moreNearMin;
      case FlameReportRule.proteinUp:
        final before = previous.macros;
        return hasPrevious &&
            g != null &&
            before != null &&
            _atLeast(macros!.protein - before.protein, _T.proteinUpGrams);
    }
  }

  return [
    for (final rule in FlameReportRule.values)
      if (matches(rule)) rule,
  ];
}

/// 말풍선 규칙: 걸린 짚는 규칙 맨 위, 없으면 걸린 칭찬 맨 위. [skip](지난달
/// 말풍선)은 건너뛰되, 건너뛰면 고를 것이 없으면 그대로 쓴다.
FlameReportRule? pickFlameReportBubble(
  List<FlameReportRule> matched, {
  required FlameReportRule? skip,
}) {
  final inspects = matched.where((r) => !r.praise).toList();
  final pool = inspects.isNotEmpty
      ? inspects
      : matched.where((r) => r.praise).toList();
  if (pool.isEmpty) return null;
  return pool.firstWhere((r) => r != skip, orElse: () => pool.first);
}

/// 찾은 것: 짚기 위에서 2개 + 칭찬 위에서 1개. 칭찬이 없으면 짚기 3개까지, 짚기가
/// 모자라면 칭찬으로 채운다(합 최대 3). [bubble]은 첫 줄로 온다(목록에 없으면
/// 마지막 자리를 내준다).
List<FlameReportRule> pickFlameReportFindings(
  List<FlameReportRule> matched,
  FlameReportRule? bubble,
) {
  const most = 3;
  final inspects = matched.where((r) => !r.praise).toList();
  final praises = matched.where((r) => r.praise).toList();
  final inspectCount = inspects.length.clamp(0, praises.isEmpty ? most : 2);
  final picked = [
    ...inspects.take(inspectCount),
    ...praises.take(most - inspectCount),
  ];
  if (bubble == null) return picked;
  if (!picked.contains(bubble)) {
    if (picked.length >= most) picked.removeLast();
  } else {
    picked.remove(bubble);
  }
  return [bubble, ...picked];
}

/// 이번 달 자주 먹은 음식 가운데 한 번 먹을 때 단백질이 가장 많은 것. 모자란 만큼을
/// 한 번에 채우지도 못하고 [FlameReportThresholds.proteinSuggestMinGrams]에도 못
/// 미치면 null(억지로 고르지 않는다). [skipTop]이면 가장 자주 먹은 음식은 뺀다.
FrequentFood? _proteinSuggestion(
  FlameReportMonth m,
  ReportGoals? goals, {
  required bool skipTop,
}) {
  final shortfall = _proteinShortfall(m, goals);
  if (shortfall == null || shortfall <= 0) return null;
  FrequentFood? best;
  final pool = m.foods
      .take(FlameReportThresholds.proteinSuggestPool)
      .skip(skipTop ? 1 : 0);
  for (final food in pool) {
    if (best == null || food.protein > best.protein) best = food;
  }
  if (best == null) return null;
  final grams = best.protein.round();
  return grams >= shortfall || grams >= _T.proteinSuggestMinGrams ? best : null;
}
