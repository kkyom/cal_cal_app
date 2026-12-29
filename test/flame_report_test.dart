import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_copy.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/number_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// 불꽃이 리포트 계산(규칙 기반 코칭, 묶음, 자주 먹는 음식).

const _goals = ReportGoals(carb: 250, protein: 100, fat: 60);
final _today = DateTime(2026, 12, 15);

/// 기록한 날 하루. 기본은 목표 2000 에 딱 맞고 탄단지는 목표 근처(단백질 85%)다.
ReportDay _day(
  double kcal, {
  double? goal = 2000,
  double carb = 250,
  double protein = 85,
  double fat = 60,
  List<FoodRecord>? foods,
}) => ReportDay(
  intake: DayIntake(kcal: kcal, carb: carb, protein: protein, fat: fat),
  goalKcal: goal,
  foods: foods ?? const [],
);

FoodRecord _food(String name, {double protein = 10}) =>
    FoodRecord(name: name, carb: 10, protein: protein, fat: 5);

/// 1개가 [serving]인 검색 음식.
FoodItem _item(
  String name, {
  required double serving,
  required double proteinPer100,
  bool isBasisAmount = false,
}) => FoodItem.fromJson({
  'name': name,
  'servingAmount': serving,
  'servingUnit': 'g',
  'isBasisAmount': isBasisAmount,
  'protein': proteinPer100 * serving / 100,
  'proteinPerUnit': proteinPer100 / 100,
});

final _drink = _item('단백질 드링크', serving: 250, proteinPer100: 10.8);

DateTime _d(int month, int day) => DateTime(2026, month, day);

/// 2026년 11월(1일이 일요일) 평일 격일 10일: 근처 5, 넘음 3, 모자람 2. 이어 기록한
/// 날·주말 기록이 없고 음식은 날마다 다르다.
const _novDays = [2, 4, 6, 10, 12, 16, 18, 20, 24, 26];

/// 10월(1일이 목요일) 평일 격일 10일, 같은 구성.
const _octDays = [1, 5, 7, 9, 13, 15, 19, 21, 23, 27];

double _baseKcal(int i) => i < 5 ? 2000 : (i < 8 ? 2500 : 1500);

Map<DateTime, ReportDay> _base() => {
  for (var i = 0; i < _novDays.length; i++)
    _d(11, _novDays[i]): _day(_baseKcal(i), foods: [_food('11월 음식 $i')]),
  for (var i = 0; i < _octDays.length; i++)
    _d(10, _octDays[i]): _day(_baseKcal(i), foods: [_food('10월 음식 $i')]),
};

FlameReport _report(
  Map<DateTime, ReportDay> days, {
  ReportGoals? goals = _goals,
  DateTime? today,
  DateTime? month,
}) => FlameReport.of(
  month ?? DateTime(2026, 11),
  today: today ?? _today,
  dayFor: (d) => days[DateTime(d.year, d.month, d.day)],
  goals: goals,
);

/// 11월 기록한 날 [i]번째를 바꾼다.
void _setNov(
  Map<DateTime, ReportDay> days,
  int i,
  ReportDay Function(ReportDay old) change,
) {
  final key = _d(11, _novDays[i]);
  days[key] = change(days[key]!);
}

ReportDay _with(
  ReportDay old, {
  double? kcal,
  double? carb,
  double? protein,
  double? fat,
  List<FoodRecord>? foods,
}) => ReportDay(
  intake: DayIntake(
    kcal: kcal ?? old.intake.kcal,
    carb: carb ?? old.intake.carb,
    protein: protein ?? old.intake.protein,
    fat: fat ?? old.intake.fat,
  ),
  goalKcal: old.goalKcal,
  foods: foods ?? old.foods,
);

/// 11월 모든 날의 탄단지를 바꾼다.
Map<DateTime, ReportDay> _novMacros({
  double? carb,
  double? protein,
  double? fat,
}) {
  final days = _base();
  for (var i = 0; i < _novDays.length; i++) {
    _setNov(days, i, (o) => _with(o, carb: carb, protein: protein, fat: fat));
  }
  return days;
}

/// 11월 [i]번째 날의 kcal 을 [kcal]로(목표 2000).
Map<DateTime, ReportDay> _novKcal(Map<int, double> byIndex) {
  final days = _base();
  for (final MapEntry(key: i, value: kcal) in byIndex.entries) {
    _setNov(days, i, (o) => _with(o, kcal: kcal));
  }
  return days;
}

void main() {
  group('하루 묶음', () {
    test('목표에서 ±300 정확히는 목표 근처, 넘으면 넘음·모자람', () {
      expect(dayBandFor(intakeKcal: 2300, goalKcal: 2000), DayBand.near);
      expect(dayBandFor(intakeKcal: 1700, goalKcal: 2000), DayBand.near);
      expect(dayBandFor(intakeKcal: 2000, goalKcal: 2000), DayBand.near);
      expect(dayBandFor(intakeKcal: 2300.5, goalKcal: 2000), DayBand.over);
      expect(dayBandFor(intakeKcal: 1699.5, goalKcal: 2000), DayBand.under);
    });

    test('목표 스냅샷이 없는 날은 가르지 않는다(달력의 "기록만"과 같다)', () {
      expect(dayBandFor(intakeKcal: 2000, goalKcal: null), isNull);
      expect(
        goalAchievementFor(intakeKcal: 2000, goalKcal: null),
        GoalAchievement.none,
      );
    });

    test('달력 판정과 같은 기준: 달성(±100)과 근접(±300)이 목표 근처다', () {
      for (final (intake, expected) in [
        (2100.0, GoalAchievement.good),
        (2100.5, GoalAchievement.warn),
        (2300.0, GoalAchievement.warn),
        (2300.5, GoalAchievement.bad),
      ]) {
        expect(
          goalAchievementFor(intakeKcal: intake, goalKcal: 2000),
          expected,
        );
      }
    });

    test('넷(근처·넘음·모자람·목표 없던 날)을 더하면 기록한 날이다', () {
      final days = _base();
      // 목표 스냅샷이 없는 날 둘.
      days[_d(11, 3)] = _day(2000, goal: null);
      days[_d(11, 5)] = _day(9000, goal: null);
      final m = _report(days).current;
      expect(m.recordedDays, 12);
      expect((m.near, m.over, m.under, m.unjudged), (5, 3, 2, 2));
      expect(m.near + m.over + m.under + m.unjudged, m.recordedDays);
      expect(m.judgedDays, 10);
    });

    test('오늘 뒤의 날은 미리 적어 둔 기록이 있어도 세지 않는다', () {
      final days = _base();
      final m = _report(days, today: _d(11, 12)).current;
      expect(m.recordedDays, 5);
    });
  });

  group('평균', () {
    test('하루 평균 kcal 은 요약 카드와 같은 계산이다', () {
      final m = _report(_base()).current;
      // (2000×5 + 2500×3 + 1500×2) / 10.
      expect(m.average!.kcal, 2050);
      expect(m.average!.days, 10);
    });

    test('목표는 그 달 스냅샷 평균이고, 바뀌었으면 표시한다', () {
      final days = _base();
      expect(_report(days).current.goalKcal, 2000);
      expect(_report(days).current.goalKcalVaried, isFalse);
      days[_d(11, 2)] = _day(2000, goal: 1800);
      final m = _report(days).current;
      expect(m.goalKcal, closeTo(1980, 1e-9));
      expect(m.goalKcalVaried, isTrue);

      // 스냅샷이 하나도 없으면 목표 줄을 뺀다.
      final none = {
        for (final d in _novDays) _d(11, d): _day(2000, goal: null),
      };
      expect(_report(none).current.goalKcal, isNull);
    });

    test('탄단지 평균은 탄단지가 있는 날만 나눈다', () {
      final days = _base();
      days[_d(11, 3)] = _day(800, carb: 0, protein: 0, fat: 0);
      final m = _report(days).current;
      expect(m.recordedDays, 11);
      expect(m.macros!.protein, closeTo(85, 1e-9));
    });
  });

  group('자주 먹는 음식', () {
    test('많이 먹은 순, 같으면 최근 것 먼저, 이름 앞뒤 공백은 같은 이름', () {
      final days = {
        _d(11, 2): _day(2000, foods: [_food('김밥'), _food('라면')]),
        _d(11, 3): _day(2000, foods: [_food(' 김밥 '), _food('사과')]),
        _d(11, 4): _day(2000, foods: [_food('라면'), _food('바나나')]),
        _d(11, 5): _day(2000, foods: [_food('  '), _food('두부')]),
      };
      final foods = _report(days).current.foods;
      expect(
        [for (final f in foods) (f.name, f.count)],
        [('라면', 2), ('김밥', 2), ('두부', 1), ('바나나', 1), ('사과', 1)],
      );
      expect(_report(days).current.foodRecords, 7);
    });

    test('상위 5개만 보인다', () {
      final days = {
        _d(11, 2): _day(
          2000,
          foods: [for (var i = 0; i < 8; i++) _food('음식$i')],
        ),
      };
      expect(_report(days).topFoods.length, 5);
    });
  });

  group('짚는 규칙', () {
    test('기준 달은 아무 규칙도 안 걸린다', () {
      final r = _report(_base());
      expect(r.matched, isEmpty);
      expect(r.bubbleRule, isNull);
      expect(r.findings, isEmpty);
    });

    test('1. 단백질이 모자람: 목표의 80% 아래', () {
      expect(
        _report(_novMacros(protein: 79)).matched,
        contains(FlameReportRule.proteinLow),
      );
      expect(
        _report(_novMacros(protein: 80)).matched,
        isNot(contains(FlameReportRule.proteinLow)),
      );
      // 목표가 없는 계정은 탄단지 규칙이 걸리지 않는다.
      expect(
        _report(_novMacros(protein: 10), goals: null).matched,
        isNot(contains(FlameReportRule.proteinLow)),
      );
    });

    test('1. 단백질: 한 번에 다 채우는 음식을 고르고, 권할 음식이 없으면 보조 줄을 뺀다', () {
      final days = _novMacros(protein: 70);
      for (final i in [0, 1, 2]) {
        _setNov(
          days,
          i,
          (o) => _with(
            o,
            foods: [_food('닭가슴살 샐러드', protein: 35), _food('바나나', protein: 1)],
          ),
        );
      }
      final r = _report(days);
      expect(r.proteinShortfall, 30);
      expect(r.proteinSuggestion?.name, '닭가슴살 샐러드');
      final line = flameReportLine(r, FlameReportRule.proteinLow);
      expect(line.text, '단백질이 목표보다 하루 30g 모자라요');
      expect(line.sub, '닭가슴살 샐러드 한 번이면 채워져요');

      // 단백질이 적은 음식뿐이면 고르지 않는다.
      final weak = _novMacros(protein: 71);
      for (var i = 0; i < _novDays.length; i++) {
        _setNov(weak, i, (o) => _with(o, foods: [_food('바나나', protein: 9)]));
      }
      final none = _report(weak);
      expect(none.proteinSuggestion, isNull);
      expect(flameReportLine(none, FlameReportRule.proteinLow).sub, isNull);
    });

    test('1. 단백질: 다른 음식도 섞어보라고 짚은 음식은 권하지 않는다', () {
      FlameReport build({required double otherProtein}) {
        final days = _novMacros(protein: 70);
        for (var i = 0; i < _novDays.length; i++) {
          _setNov(
            days,
            i,
            (o) => _with(
              o,
              foods: [
                _food('닭가슴살 샐러드', protein: 35),
                if (i < 5) _food('두부', protein: otherProtein),
              ],
            ),
          );
        }
        return _report(days);
      }

      final r = build(otherProtein: 32);
      expect(r.findings, contains(FlameReportRule.oneFood));
      expect(r.current.foods.first.name, '닭가슴살 샐러드');
      expect(
        flameReportLine(r, FlameReportRule.proteinLow).sub,
        '두부 한 번이면 채워져요',
      );
      // 남은 음식의 단백질이 적으면 음식을 말하지 않는다.
      expect(
        flameReportLine(
          build(otherProtein: 5),
          FlameReportRule.proteinLow,
        ).sub,
        '세 끼에 10g씩 더 챙겨보세요',
      );
    });

    test('1. 단백질: 한 번으로 모자라고 30g 아래면 한 번에 채우는 g을 말한다', () {
      String? sub(double protein, double foodProtein) {
        final days = _novMacros(protein: protein);
        for (var i = 0; i < _novDays.length; i++) {
          _setNov(
            days,
            i,
            (o) => _with(o, foods: [_food('두부', protein: foodProtein)]),
          );
        }
        return flameReportLine(_report(days), FlameReportRule.proteinLow).sub;
      }

      // 29g 모자람 / 30g 모자람.
      expect(sub(71, 18), '두부 한 번에 18g 채울 수 있어요');
      // 음식을 말하는 가장 적은 양(10g).
      expect(sub(71, 10), '두부 한 번에 10g 채울 수 있어요');
      expect(sub(70, 18), '세 끼에 10g씩 더 챙겨보세요\n두부 한 번이 18g이에요');
      expect(sub(70, 30), '두부 한 번이면 채워져요');
      // 권할 음식이 없어도 나눠 챙길 양은 말한다. 한 끼 몫은 올림이다(31 → 11).
      expect(sub(69, 9), '세 끼에 11g씩 더 챙겨보세요');
    });

    test('1. 단백질: 많이 모자라면 세 끼에 나눈 양과 음식 한 번 분량을 말한다', () {
      // 27g 드링크 세 병을 한 끼에 담으면 기록 한 건(81g)으로 합쳐진다.
      final days = _novMacros(protein: 21);
      for (final i in [0, 1, 2]) {
        _setNov(days, i, (o) => _with(o, foods: [_drink.toRecord(250 * 3)]));
      }
      final r = _report(days);
      expect(r.proteinShortfall, 79);
      final line = flameReportLine(r, FlameReportRule.proteinLow);
      expect(line.sub, '세 끼에 27g씩 더 챙겨보세요\n단백질 드링크 한 번이 27g이에요');
      expect(line.subLabel, '세 끼에 27g씩 더 챙겨보세요, 단백질 드링크 한 번이 27g이에요');
    });

    test('한 번 먹는 단백질: 1개 용량과 기록한 양 가운데 적은 쪽', () {
      // 1개를 넘게 담으면 1개, 덜 담으면 담은 만큼.
      expect(proteinPerServing(_drink.toRecord(750)), closeTo(27, 1e-9));
      expect(proteinPerServing(_drink.toRecord(125)), closeTo(13.5, 1e-9));
      // 큰 통에 든 파우더는 한 통(550g)이 아니라 담은 40g.
      final powder = _item('파우더', serving: 550, proteinPer100: 57);
      expect(proteinPerServing(powder.toRecord(40)), closeTo(22.8, 1e-9));
      // 100g 기준만 있는 음식과 직접 입력은 1개 용량을 몰라 기록한 양이다.
      final basis = _item(
        '닭가슴살',
        serving: 100,
        proteinPer100: 23,
        isBasisAmount: true,
      );
      expect(proteinPerServing(basis.toRecord(200)), closeTo(46, 1e-9));
      expect(proteinPerServing(_food('직접 입력', protein: 40)), 40);
    });

    test('2. 모자란 날이 많음: 기록한 날의 절반을 넘음', () {
      // 근처 5 → 3, 모자람 2 → 4 … 6 이 되어야 걸린다.
      final six = _novKcal({0: 1500, 1: 1500, 2: 1500, 3: 1500});
      expect(_report(six).current.under, 6);
      expect(_report(six).matched, contains(FlameReportRule.underMany));
      final five = _novKcal({0: 1500, 1: 1500, 2: 1500});
      expect(_report(five).current.under, 5);
      expect(_report(five).matched, isNot(contains(FlameReportRule.underMany)));
    });

    test('3. 주말에 넘음: 기록한 토·일의 절반을 넘게 넘음(2일 이상일 때)', () {
      final days = _base()
        ..[_d(11, 7)] = _day(2600)
        ..[_d(11, 8)] = _day(2600)
        ..[_d(11, 14)] = _day(2000);
      final r = _report(days);
      expect(r.current.weekendDays, 3);
      expect(r.current.weekendOver, 2);
      expect(r.matched, contains(FlameReportRule.weekendOver));
      expect(
        flameReportLine(r, FlameReportRule.weekendOver).sub,
        '주말 3일 가운데 2일을 넘었어요',
      );

      final half = _base()
        ..[_d(11, 7)] = _day(2600)
        ..[_d(11, 8)] = _day(2000);
      expect(
        _report(half).matched,
        isNot(contains(FlameReportRule.weekendOver)),
      );

      final one = _base()..[_d(11, 7)] = _day(2600);
      expect(
        _report(one).matched,
        isNot(contains(FlameReportRule.weekendOver)),
      );
    });

    test('4. 지방이 많음: 목표의 120% 위', () {
      expect(
        _report(_novMacros(fat: 73)).matched,
        contains(FlameReportRule.fatHigh),
      );
      expect(
        _report(_novMacros(fat: 72)).matched,
        isNot(contains(FlameReportRule.fatHigh)),
      );
      expect(
        flameReportLine(
          _report(_novMacros(fat: 74)),
          FlameReportRule.fatHigh,
        ).text,
        '지방이 목표보다 하루 14g 많아요',
      );
    });

    test('5. 탄수화물이 많음: 목표의 120% 위', () {
      expect(
        _report(_novMacros(carb: 301)).matched,
        contains(FlameReportRule.carbHigh),
      );
      expect(
        _report(_novMacros(carb: 300)).matched,
        isNot(contains(FlameReportRule.carbHigh)),
      );
    });

    test('6. 한 음식에 많이 기댐: 30% 이상, 음식 기록 15번 이상일 때만', () {
      Map<DateTime, ReportDay> withFoods(int total, int top) {
        final days = _base();
        final foods = [
          for (var i = 0; i < total; i++)
            _food(i < top ? '닭가슴살 샐러드' : '다른 음식 $i'),
        ];
        for (var i = 0; i < _novDays.length; i++) {
          _setNov(days, i, (o) => _with(o, foods: const []));
        }
        _setNov(days, 0, (o) => _with(o, foods: foods));
        return days;
      }

      final r = _report(withFoods(15, 5));
      expect(r.matched, contains(FlameReportRule.oneFood));
      expect(
        flameReportLine(r, FlameReportRule.oneFood).text,
        '닭가슴살 샐러드를 5번\u00A0먹었어요',
      );
      // 기록이 적으면 걸리지 않는다.
      expect(
        _report(withFoods(14, 5)).matched,
        isNot(contains(FlameReportRule.oneFood)),
      );
      // 30% 아래.
      expect(
        _report(withFoods(20, 5)).matched,
        isNot(contains(FlameReportRule.oneFood)),
      );
    });

    test('kcal 규칙은 목표로 가를 수 있는 날이 없으면 걸리지 않는다', () {
      final days = {for (final d in _novDays) _d(11, d): _day(800, goal: null)};
      final r = _report(days);
      expect(r.current.judgedDays, 0);
      expect(r.matched, isNot(contains(FlameReportRule.underMany)));
      expect(r.matched, isNot(contains(FlameReportRule.nearMost)));
    });
  });

  group('칭찬하는 규칙', () {
    test('1. 목표 근처가 많음: 기록한 날의 70% 이상', () {
      final seven = _novKcal({5: 2000, 6: 2000});
      expect(_report(seven).current.near, 7);
      expect(_report(seven).matched, contains(FlameReportRule.nearMost));
      final six = _novKcal({5: 2000});
      expect(_report(six).matched, isNot(contains(FlameReportRule.nearMost)));
    });

    test('2. 길게 이어 기록함: 그 달 안에서 7일 이상', () {
      Map<DateTime, ReportDay> run(int n) => {
        ..._base(),
        for (var d = 1; d <= n; d++) _d(11, d): _day(2000),
      };
      // 1~7일을 채우면 2·4·6일과 이어져 7일이다.
      final r = _report(run(7));
      expect(r.current.longestStreak, 7);
      expect(r.matched, contains(FlameReportRule.longStreak));
      expect(
        flameReportLine(r, FlameReportRule.longStreak),
        isA<FlameReportLine>()
            .having((l) => l.text, 'text', '7일을 이어서 기록했어요')
            .having((l) => l.sub, 'sub', '11월 가장 긴 기록이에요'),
      );
      expect(_report(run(6)).current.longestStreak, 6);
      expect(
        _report(run(6)).matched,
        isNot(contains(FlameReportRule.longStreak)),
      );
      // 아직 끝나지 않은 달이면 '이번 달'.
      expect(
        flameReportLine(
          _report(run(7), today: _d(11, 30)),
          FlameReportRule.longStreak,
        ).sub,
        '이번 달 가장 긴 기록이에요',
      );
    });

    test('3. 단백질을 채움: 목표의 90% 이상', () {
      expect(
        _report(_novMacros(protein: 90)).matched,
        contains(FlameReportRule.proteinGood),
      );
      expect(
        _report(_novMacros(protein: 89)).matched,
        isNot(contains(FlameReportRule.proteinGood)),
      );
      expect(
        flameReportLine(
          _report(_novMacros(protein: 96)),
          FlameReportRule.proteinGood,
        ).sub,
        '하루 평균 96g이에요',
      );
    });

    test('4. 주말에도 고름: 평일과 주말 평균 차이가 10% 안쪽, 양쪽 2일 이상', () {
      // 평일 평균 2050.
      Map<DateTime, ReportDay> weekend(double a, double b) => {
        ..._base(),
        _d(11, 7): _day(a),
        _d(11, 8): _day(b),
      };
      final r = _report(weekend(2100, 2200));
      expect(r.matched, contains(FlameReportRule.weekendSteady));
      expect(
        flameReportLine(r, FlameReportRule.weekendSteady).sub,
        '주말 평균이 평일보다 100 kcal 많아요',
      );
      expect(
        flameReportLine(
          _report(weekend(2000, 2000)),
          FlameReportRule.weekendSteady,
        ).sub,
        '주말 평균이 평일보다 50 kcal 적어요',
      );
      expect(
        flameReportLine(
          _report(weekend(2050, 2050)),
          FlameReportRule.weekendSteady,
        ).sub,
        '주말 평균이 평일과 같아요',
      );
      // 2050 × 1.1 = 2255 를 넘으면 걸리지 않는다.
      expect(
        _report(weekend(2300, 2300)).matched,
        isNot(contains(FlameReportRule.weekendSteady)),
      );
      // 주말 기록이 하루뿐이면 보지 않는다.
      expect(
        _report({..._base(), _d(11, 7): _day(2050)}).matched,
        isNot(contains(FlameReportRule.weekendSteady)),
      );
    });

    test('5. 기록한 날이 늘었음: 지난달보다 3일 이상', () {
      Map<DateTime, ReportDay> octDays(int n) {
        final days = _base();
        for (final d in _octDays.skip(n)) {
          days.remove(_d(10, d));
        }
        return days;
      }

      final r = _report(octDays(7));
      expect(r.matched, contains(FlameReportRule.moreDays));
      final line = flameReportLine(r, FlameReportRule.moreDays);
      expect(line.text, '기록한 날이 지난달보다 3일 늘었어요');
      expect(line.sub, '10월에는 7일, 11월에는 10일 기록했어요');
      expect(line.subLabel, '10월에는 7일, 11월에는 10일 기록했어요');
      expect(
        _report(octDays(8)).matched,
        isNot(contains(FlameReportRule.moreDays)),
      );
      // 지난달 기록이 없으면 견주지 않는다.
      expect(
        _report(octDays(0)).matched,
        isNot(contains(FlameReportRule.moreDays)),
      );
    });

    test('6. 목표 근처인 날이 늘었음: 지난달보다 2일 이상', () {
      Map<DateTime, ReportDay> octNear(int near) {
        final days = _base();
        for (var i = 0; i < _octDays.length; i++) {
          days[_d(10, _octDays[i])] = _day(i < near ? 2000 : 2600);
        }
        return days;
      }

      final r = _report(octNear(3));
      expect(r.matched, contains(FlameReportRule.moreNear));
      expect(
        flameReportLine(r, FlameReportRule.moreNear).sub,
        '10월에는 3일, 11월에는 5일이에요',
      );
      expect(
        _report(octNear(4)).matched,
        isNot(contains(FlameReportRule.moreNear)),
      );
      // 지난달 기록이 없으면 견주지 않는다.
      final noOct = _base()..removeWhere((k, _) => k.month == 10);
      expect(_report(noOct).matched, isNot(contains(FlameReportRule.moreNear)));
    });

    test('7. 단백질이 나아졌음: 지난달보다 하루 10g 이상', () {
      Map<DateTime, ReportDay> octProtein(double p) {
        final days = _base();
        for (final d in _octDays) {
          days[_d(10, d)] = _with(days[_d(10, d)]!, protein: p);
        }
        return days;
      }

      final r = _report(octProtein(75));
      expect(r.matched, contains(FlameReportRule.proteinUp));
      final line = flameReportLine(r, FlameReportRule.proteinUp);
      expect(line.text, '단백질이 지난달보다 하루 10g 늘었어요');
      expect(line.sub, '10월 75g → 11월 85g');
      expect(line.subLabel, '10월 75g에서 11월 85g');
      expect(
        _report(octProtein(76)).matched,
        isNot(contains(FlameReportRule.proteinUp)),
      );
      expect(
        _report(octProtein(75), goals: null).matched,
        isNot(contains(FlameReportRule.proteinUp)),
      );
      final noOct = _base()..removeWhere((k, _) => k.month == 10);
      expect(
        _report(noOct).matched,
        isNot(contains(FlameReportRule.proteinUp)),
      );
    });
  });

  group('고르는 법', () {
    const a = FlameReportRule.proteinLow;
    const b = FlameReportRule.underMany;
    const c = FlameReportRule.weekendOver;
    const d = FlameReportRule.fatHigh;
    const p = FlameReportRule.nearMost;
    const q = FlameReportRule.longStreak;
    const r = FlameReportRule.proteinGood;
    const s = FlameReportRule.weekendSteady;

    test('짚기 위에서 2개 + 칭찬 위에서 1개', () {
      final matched = [a, b, c, p, q];
      expect(pickFlameReportBubble(matched, skip: null), a);
      expect(pickFlameReportFindings(matched, a), [a, b, p]);
    });

    test('칭찬이 없으면 짚기 3개까지', () {
      final matched = [a, b, c, d];
      expect(pickFlameReportFindings(matched, a), [a, b, c]);
    });

    test('짚기가 모자라면 칭찬으로 채운다', () {
      expect(pickFlameReportFindings([a, p, q, r], a), [a, p, q]);
      expect(pickFlameReportBubble([p, q, r, s], skip: null), p);
      expect(pickFlameReportFindings([p, q, r, s], p), [p, q, r]);
    });

    test('아무것도 안 걸리면 말풍선도 찾은 것도 없다', () {
      expect(pickFlameReportBubble(const [], skip: null), isNull);
      expect(pickFlameReportFindings(const [], null), isEmpty);
    });

    test('지난달 말풍선은 건너뛰고, 그 규칙은 찾은 것 첫 줄 뒤에 남는다', () {
      final matched = [a, b, p];
      final bubble = pickFlameReportBubble(matched, skip: a);
      expect(bubble, b);
      expect(pickFlameReportFindings(matched, bubble), [b, a, p]);
    });

    test('건너뛰면 고를 짚기가 없으면 그대로 쓴다', () {
      expect(pickFlameReportBubble([a, p], skip: a), a);
    });

    test('짚을 게 없을 때 칭찬도 지난달 말풍선을 건너뛴다', () {
      expect(pickFlameReportBubble([p, q], skip: p), q);
      expect(pickFlameReportFindings([p, q], q), [q, p]);
    });

    test('지난달 기록으로 같은 계산을 돌려 지난달 말풍선을 건너뛴다(지난달은 건너뛰기 없이)', () {
      // 9·10·11월 모두 모자란 날이 많고 지방이 많다.
      Map<DateTime, ReportDay> heavy() {
        final days = <DateTime, ReportDay>{};
        for (final month in [9, 10, 11]) {
          for (var i = 0; i < 10; i++) {
            final day = 2 + i * 2;
            days[_d(month, day)] = _day(i < 6 ? 1500 : 2000, fat: 80);
          }
        }
        return days;
      }

      final nov = _report(heavy());
      expect(nov.matched.take(2), [
        FlameReportRule.underMany,
        FlameReportRule.fatHigh,
      ]);
      // 10월 말풍선은 (9월을 보고 건너뛰지 않은) 모자란 날이라 11월은 지방이다.
      expect(nov.bubbleRule, FlameReportRule.fatHigh);
      expect(nov.findings.first, FlameReportRule.fatHigh);
      expect(nov.findings, contains(FlameReportRule.underMany));
      expect(flameReportCardBubble(nov), '기름을 좀 많이 부었네');
      expect(flameReportBubble(nov), '기름을 좀 많이 부었네');
    });

    test('지난달 기록이 7일 미만이면 지난달 말풍선이 없어 건너뛰지 않는다', () {
      final days = <DateTime, ReportDay>{};
      for (var i = 0; i < 10; i++) {
        days[_d(11, 2 + i * 2)] = _day(i < 6 ? 1500 : 2000, fat: 80);
        if (i < 5) days[_d(10, 2 + i * 2)] = _day(1500, fat: 80);
      }
      final nov = _report(days);
      expect(nov.bubbleRule, FlameReportRule.underMany);
    });
  });

  group('기록이 적은 달', () {
    test('7일 미만이면 찾은 것 대신 안내 한 줄, 말풍선은 "조금만 더 모아줘"', () {
      final days = _novMacros(protein: 10)
        ..removeWhere((k, _) => k.month == 11 && k.day > 12);
      final r = _report(days);
      expect(r.current.recordedDays, 5);
      expect(r.isLowData, isTrue);
      expect(flameReportBubble(r), '조금만 더 모아줘');
      // 카드는 기존 임시 문구를 쓴다.
      expect(flameReportCardBubble(r), isNull);
      final lines = flameReportLines(r);
      expect(lines.length, 1);
      expect(lines.single.text, '7일 이상 기록하면 불꽃이가 찾은 것을 알려줘요');
      expect(lines.single.sub, '지금은 5일이에요');
    });

    test('7일이면 찾은 것을 보인다', () {
      final days = _novMacros(protein: 10)
        ..removeWhere((k, _) => k.month == 11 && k.day > 18);
      final r = _report(days);
      expect(r.current.recordedDays, 7);
      expect(r.isLowData, isFalse);
      expect(flameReportBubble(r), '단백질 장작이 모자라');
    });

    test('규칙이 하나도 안 걸려도 기록에서 읽은 것을 보인다', () {
      final r = _report(_base());
      expect(r.findings, isEmpty);
      expect(flameReportBubble(r), '11월 기록, 내가 읽어봤어');
      expect(flameReportCardBubble(r), isNull);
      final lines = flameReportLines(r);
      expect(lines, isNotEmpty);
      expect(lines.length, lessThanOrEqualTo(flameReportMaxLines));
      expect(lines.first.text, endsWith('가장 자주 먹었어요'));
      expect(lines.any((l) => l.text.contains('짚을 것이 없')), isFalse);
    });

    test('걸린 규칙이 세 줄에 모자라면 읽은 것으로 채우고 겹치는 말은 뺀다', () {
      final r = _report(_novMacros(protein: 10));
      final lines = flameReportLines(r);
      expect(lines.length, lessThanOrEqualTo(flameReportMaxLines));
      expect(lines.length, greaterThan(r.findings.length.clamp(0, 2)));
      if (r.findings.contains(FlameReportRule.longStreak)) {
        expect(lines.where((l) => l.text.startsWith('가장 길게')), isEmpty);
      }
    });
  });

  group('무료 미리보기에서 가리는 것', () {
    test('가린 찾은 것은 첫 줄을 뺀 규칙이고, 채우는 사실 문장은 세지 않는다', () {
      // 규칙은 하나뿐이고 나머지 줄은 사실 문장으로 채워진다.
      final one = _report(_novMacros(protein: 71));
      expect(one.findings, [FlameReportRule.proteinLow]);
      expect(flameReportLines(one).length, greaterThan(1));
      expect(one.hiddenFindings, isEmpty);
      expect(flameReportHiddenTopics(one), isEmpty);

      final two = _report(_novMacros(protein: 71, fat: 90));
      expect(two.findings, [
        FlameReportRule.proteinLow,
        FlameReportRule.fatHigh,
      ]);
      expect(two.hiddenFindings, [FlameReportRule.fatHigh]);
      expect(flameReportHiddenTopics(two), [FlameReportTopic.fat]);

      // 규칙이 하나도 안 걸린 달은 가린 것도 없다.
      expect(_report(_base()).hiddenFindings, isEmpty);
    });

    test('기록이 7일보다 적은 달은 가린 것이 없다', () {
      final days = _novMacros(protein: 71, fat: 90)
        ..removeWhere((k, _) => k.month == 11 && k.day > 10);
      final r = _report(days);
      expect(r.isLowData, isTrue);
      expect(r.findings, isNotEmpty);
      expect(r.hiddenFindings, isEmpty);
    });

    test('주제가 겹치면 한 줄로 합친다', () {
      // 주말에 넘은 날이 많은데 평균은 평일과 비슷한 달: 주말 규칙 둘이 함께 걸린다.
      final days = <DateTime, ReportDay>{
        for (final d in _novDays)
          _d(11, d): _day(2450, protein: 71, foods: [_food('음식 $d')]),
        for (final d in [7, 14, 21])
          _d(11, d): _day(2500, protein: 71, foods: [_food('음식 $d')]),
      };
      final r = _report(days);
      expect(r.hiddenFindings, [
        FlameReportRule.weekendOver,
        FlameReportRule.weekendSteady,
      ]);
      expect(flameReportHiddenTopics(r), [FlameReportTopic.weekend]);
    });

    test('주제 이름은 확정 문구이고 결과나 잘잘못을 흘리지 않는다', () {
      expect(
        {for (final t in FlameReportTopic.values) '${t.label}${t.tail}'},
        {
          '단백질에서 찾은 것',
          '탄수화물에서 찾은 것',
          '지방에서 찾은 것',
          '하루 먹은 양에서 찾은 것',
          '주말 식사에서 찾은 것',
          '자주 먹는 음식에서 찾은 것',
          '목표 근처인 날에서 찾은 것',
          '이어서 기록한 날에서 찾은 것',
          '지난달과 비교해 찾은 것',
        },
      );
      expect(
        {for (final r in FlameReportRule.values) r.topic},
        FlameReportTopic.values.toSet(),
      );
      expect(flameReportMoreFound(2), '2개 더 찾았어요');
    });

    test('잠긴 카드 설명은 끝난 달이면 달 이름으로 말한다', () {
      final dec = DateTime(2026, 12);
      expect(flameReportCompareNote(dec, ongoing: true), '지난달과 이번 달을 나란히 봐요');
      expect(flameReportCompareNote(dec, ongoing: false), '11월과 12월을 나란히 봐요');
      expect(
        flameReportCompareNote(DateTime(2027), ongoing: false),
        '12월과 1월을 나란히 봐요',
      );
      expect(flameReportFoodsNote(dec, ongoing: true), startsWith('이번 달 '));
      expect(flameReportFoodsNote(dec, ongoing: false), startsWith('12월 '));
    });
  });

  group('문구', () {
    test('하루 평균 결론: 목표와의 차이', () {
      String headline(int diff, {bool varied = false}) =>
          flameReportAverageHeadline(diff, varied: varied).textLabel;
      expect(headline(-160), '목표보다 160 킬로칼로리 적어요');
      expect(headline(1240), '목표보다 1,240 킬로칼로리 많아요');
      expect(headline(0), '목표와 같아요');
      // 달 안에 목표를 바꿨으면 그 달 목표의 평균과 견준 값이다.
      expect(headline(-160, varied: true), '목표 평균보다 160 킬로칼로리 적어요');
      expect(headline(0, varied: true), '목표 평균과 같아요');
      expect(
        flameReportAverageHeadline(-160, varied: false).text,
        '목표보다 160\u00A0kcal\u00A0적어요',
      );
    });

    test('지난달과 비교 결론: 끝난 달은 많고 적음, 진행 중이면 남은 날로 말한다', () {
      String? headline({
        required int previous,
        required int current,
        DateTime? today,
      }) => flameReportCompareHeadline(
        _report({
          for (var d = 1; d <= previous; d++) _d(10, d): _day(2000),
          for (var d = 1; d <= current; d++) _d(11, d): _day(2000),
        }, today: today),
      )?.textLabel;
      expect(headline(previous: 0, current: 10), isNull);
      expect(headline(previous: 8, current: 10), '지난달보다 2일 더 기록했어요');
      expect(headline(previous: 10, current: 8), '지난달보다 2일 적게 기록했어요');
      expect(headline(previous: 9, current: 9), '지난달과 똑같이 9일 기록했어요');
      // 11월 20일까지 기록: 남은 날은 21~30일 열흘.
      final today = _d(11, 20);
      expect(
        headline(previous: 30, current: 20, today: today),
        '10일 더 기록하면 지난달과 같아요',
      );
      expect(
        headline(previous: 31, current: 20, today: today),
        '지난달보다 11일 적게 기록했어요',
      );
      // 오늘을 아직 기록하지 않았으면 오늘도 남은 날이다.
      expect(
        headline(previous: 30, current: 19, today: today),
        '11일 더 기록하면 지난달과 같아요',
      );
      expect(
        headline(previous: 8, current: 20, today: today),
        '지난달보다 12일 더 기록했어요',
      );
    });

    test('탄단지 결론: 목표에서 비율로 가장 많이 벗어난 것 하나', () {
      String? headline({
        double carb = 250,
        double protein = 100,
        double fat = 60,
        ReportGoals? goals = _goals,
      }) => flameReportMacroHeadline(
        _report({
          for (var d = 1; d <= 8; d++)
            _d(11, d): _day(2000, carb: carb, protein: protein, fat: fat),
        }, goals: goals),
      )?.textLabel;
      expect(headline(protein: 70), '단백질이 하루 30g 모자라요');
      expect(headline(protein: 160), '단백질이 하루 60g 많아요');
      expect(headline(carb: 150), '탄수화물이 하루 100g 적어요');
      expect(headline(fat: 90), '지방이 하루 30g 많아요');
      // g 이 아니라 비율로 고른다: 탄수화물 -30g(12%)보다 지방 +12g(20%).
      expect(headline(carb: 220, fat: 72), '지방이 하루 12g 많아요');
      // 딱 10%까지는 가까운 것이다.
      expect(headline(carb: 275, protein: 90, fat: 66), '셋 다 목표에 가까웠어요');
      expect(headline(protein: 89), '단백질이 하루 11g 모자라요');
      expect(headline(protein: 70, goals: null), isNull);
      // 카드에 '71g'·'목표 100g'으로 보이므로 차이도 그 두 수로 뺀다.
      expect(headline(protein: 70.5), '단백질이 하루 29g 모자라요');
    });

    test('단백질이 목표를 크게 넘은 달: 한마디와 탄단지 카드의 말이 어긋나지 않는다', () {
      String good(double protein) => flameReportLine(
        _report(_novMacros(protein: protein)),
        FlameReportRule.proteinGood,
      ).text;
      expect(good(95), '단백질을 목표만큼 먹었어요');
      expect(good(110), '단백질을 목표만큼 먹었어요');
      expect(good(160), '단백질을 목표보다 많이 먹었어요');
    });

    test('핵심이 되는 말은 그 줄 본문 안에 있다', () {
      final r = _report(
        _novMacros(protein: 70, fat: 80, carb: 320)
          ..[_d(11, 7)] = _day(2600)
          ..[_d(11, 8)] = _day(2600),
      );
      final lines = [
        for (final rule in FlameReportRule.values) flameReportLine(r, rule),
        ...flameReportFacts(r),
        ?flameReportCompareHeadline(r),
        ?flameReportMacroHeadline(r),
        for (final diff in [-160, 0, 160])
          for (final varied in [false, true])
            flameReportAverageHeadline(diff, varied: varied),
      ];
      for (final line in lines) {
        expect(line.accent, isNotNull, reason: line.text);
        expect(line.text, contains(line.accent!), reason: line.text);
      }
      // 기록이 적은 달의 안내 줄은 결론이 아니라 짚을 말이 없다.
      final low = _report({_d(11, 1): _day(2000)});
      expect(flameReportLines(low).single.accent, isNull);
    });

    test('천 단위 쉼표', () {
      expect(withThousands(0), '0');
      expect(withThousands(999), '999');
      expect(withThousands(1840), '1,840');
      expect(withThousands(1234567), '1,234,567');
      expect(withThousands(-2000), '-2,000');
    });

    test('말풍선 문구는 확정 문구 그대로다', () {
      expect(
        [for (final r in FlameReportRule.values) r.bubble],
        [
          '단백질 장작이 모자라',
          '조금만 더 먹여줘',
          '주말엔 불이 좀 컸지?',
          '기름을 좀 많이 부었네',
          '탄수화물이 좀 넘쳤어',
          '다양하게 먹어볼까?',
          '이번 달 불 조절 잘했어',
          '불씨를 오래 살렸어!',
          '단백질 장작 든든했어',
          '주말에도 꾸준하구나?',
          '지난달보다 자주 봤네!',
          '지난달보다 잘 탔어!',
          '전보다 단백질 장작이 늘었어',
        ],
      );
      expect(FlameReportRule.values.where((r) => !r.praise).length, 6);
    });

    test('본문·보조 줄에는 퍼센트와 분모(/)가 없다', () {
      final days = _novMacros(protein: 70, fat: 80, carb: 320)
        ..[_d(11, 7)] = _day(2600)
        ..[_d(11, 8)] = _day(2600);
      final r = _report(days);
      for (final rule in FlameReportRule.values) {
        final line = flameReportLine(r, rule);
        for (final text in [line.text, ?line.sub]) {
          expect(text.contains('%'), isFalse, reason: text);
          expect(text.contains('/'), isFalse, reason: text);
        }
      }
    });
  });

  group('그래프 값', () {
    test('달성은 목표 근처 가운데 100kcal 안쪽인 날만 센다', () {
      final days = _base();
      // 근처 5일 가운데 하나를 근접(±300 안, ±100 밖)으로, 하나를 ±100 경계로.
      _setNov(days, 0, (o) => _with(o, kcal: 2200));
      _setNov(days, 1, (o) => _with(o, kcal: 1900));
      final m = _report(days).current;
      expect(m.near, 5);
      expect(m.achieved, 4);
    });

    test('목표가 없던 날은 달성으로 세지 않는다', () {
      final days = _base();
      final key = _d(11, _novDays[0]);
      days[key] = _day(2000, goal: null);
      final m = _report(days).current;
      expect(m.unjudged, 1);
      expect(m.achieved, 4);
    });

    test('날마다 먹은 양은 기록한 날만, 날짜 순으로, 그날 묶음과 함께', () {
      final m = _report(_base()).current;
      expect([for (final d in m.dayKcals) d.date.day], _novDays);
      expect(
        [for (final d in m.dayKcals) d.kcal],
        [for (var i = 0; i < _novDays.length; i++) _baseKcal(i)],
      );
      expect(m.dayKcals.first.band, DayBand.near);
      expect(m.dayKcals[5].band, DayBand.over);
      expect(m.dayKcals.last.band, DayBand.under);
      expect(m.dayKcals.where((d) => d.band == DayBand.near).length, m.near);
    });

    test('가장 많이·적게 먹은 날: 같은 값이면 앞선 날', () {
      final days = _base();
      _setNov(days, 6, (o) => _with(o, kcal: 2900));
      _setNov(days, 7, (o) => _with(o, kcal: 2900));
      final m = _report(days).current;
      expect(m.highestDay!.date, _d(11, _novDays[6]));
      expect(m.highestDay!.kcal, 2900);
      // 모자란 날 둘(1500)이 같은 값이라 앞선 날이다.
      expect(m.lowestDay!.date, _d(11, _novDays[8]));
    });

    test('기록이 없는 달은 가장 많이·적게 먹은 날이 없다', () {
      final m = _report(const {}).current;
      expect(m.dayKcals, isEmpty);
      expect(m.highestDay, isNull);
      expect(m.lowestDay, isNull);
    });

    test('탄단지 퍼센트는 열량 비율이고 셋을 더하면 100이다', () {
      // 920 · 280 · 549 kcal → 52.6 · 16.0 · 31.4. 내림 합 99, 남은 1은 나머지가
      // 가장 큰 탄수화물로 간다.
      expect(macroKcalPercents((carb: 230, protein: 70, fat: 61)), (
        carb: 53,
        protein: 16,
        fat: 31,
      ));
      // 셋이 똑같이 나뉘면(33.3씩) 남은 1은 탄수화물로.
      expect(macroKcalPercents((carb: 90, protein: 90, fat: 40)), (
        carb: 34,
        protein: 33,
        fat: 33,
      ));
      expect(macroKcalPercents((carb: 100, protein: 0, fat: 0)), (
        carb: 100,
        protein: 0,
        fat: 0,
      ));
      expect(macroKcalPercents((carb: 0, protein: 0, fat: 0)), isNull);
      for (var c = 1; c < 400; c += 37) {
        for (var f = 1; f < 150; f += 13) {
          final p = macroKcalPercents((
            carb: c.toDouble(),
            protein: 80,
            fat: f.toDouble(),
          ))!;
          expect(p.carb + p.protein + p.fat, 100, reason: '$c · $f');
        }
      }
    });

    test('날짜·꼬리표 문구', () {
      expect(flameReportDate(DateTime(2026, 12, 5)), '12월 5일 (토)');
      expect(
        flameReportDayTag(
          ReportDayKcal(
            date: DateTime(2026, 12, 9),
            kcal: 1960.4,
            band: DayBand.near,
          ),
        ),
        (date: '9일 (수)', value: '1,960 kcal'),
      );
    });
  });

  group('지난달과 비교', () {
    /// [month]의 1일부터 [days]일 동안 날마다 기록한 기록표(목표 [goal]).
    Map<DateTime, ReportDay> daily(
      DateTime month,
      int days, {
      double kcal = 2000,
      double? goal = 2000,
    }) => {
      for (var d = 1; d <= days; d++)
        DateTime(month.year, month.month, d): _day(kcal, goal: goal),
    };

    FlameReportComparison compare(
      Map<DateTime, ReportDay> days, {
      required DateTime month,
      required DateTime today,
    }) => _report(days, month: month, today: today).comparison;

    test('지난 달의 리포트는 그 전달을 다 센다', () {
      final c = compare(
        {
          ...daily(DateTime(2026, 10), 31),
          ...daily(DateTime(2026, 11), 20),
        },
        month: DateTime(2026, 11),
        today: _today,
      );
      expect(c.days, (previous: 31, current: 20));
      expect(c.kind, FlameReportCompareKind.full);
    });

    test('진행 중인 달도 지난달은 한 달 전체를 센다', () {
      final c = compare(
        {
          ...daily(DateTime(2026, 11), 30, kcal: 2100),
          ...daily(DateTime(2026, 12), 15),
        },
        month: DateTime(2026, 12),
        today: _today,
      );
      expect(c.days, (previous: 30, current: 15));
      expect(c.averageKcal, (previous: 2100, current: 2000));
      expect(c.near, (previous: 30, current: 15));
    });

    test('1월이 진행 중이면 전년 12월 전체와 견준다', () {
      final c = compare(
        {
          ...daily(DateTime(2026, 12), 31),
          ...daily(DateTime(2027, 1), 15),
        },
        month: DateTime(2027, 1),
        today: DateTime(2027, 1, 15),
      );
      expect(c.previousMonth, DateTime(2026, 12));
      expect(c.days, (previous: 31, current: 15));
    });

    test('지난달 기록이 오늘 날짜 뒤에만 있어도 견준다', () {
      // 11월은 20~24일(5일)만 기록. 12월 15일에 열어도 11월 5일과 견주고,
      // 한마디의 지난달 견주기 규칙도 같은 값(11월 전체)을 쓴다.
      final r = _report(
        {
          for (var d = 20; d <= 24; d++) DateTime(2026, 11, d): _day(2000),
          for (var d = 1; d <= 15; d += 2) DateTime(2026, 12, d): _day(2000),
        },
        month: DateTime(2026, 12),
        today: _today,
      );
      expect(r.comparison.kind, FlameReportCompareKind.full);
      expect(r.comparison.days, (previous: 5, current: 8));
      expect(r.previous.recordedDays, 5);
      expect(r.matched, contains(FlameReportRule.moreDays));
    });

    test('1일에도 지난달 전체와 세 칸을 견준다', () {
      final c = compare(
        {
          ...daily(DateTime(2026, 11), 30),
          DateTime(2026, 12, 1): _day(1800),
        },
        month: DateTime(2026, 12),
        today: DateTime(2026, 12, 1),
      );
      expect(c.kind, FlameReportCompareKind.full);
      expect(c.days, (previous: 30, current: 1));
      expect(c.averageKcal, (previous: 2000, current: 1800));
    });

    test('지난달 0일: 첫 기준 안내', () {
      final c = compare(
        daily(DateTime(2026, 11), 10),
        month: DateTime(2026, 11),
        today: _today,
      );
      expect(c.days.previous, 0);
      expect(c.kind, FlameReportCompareKind.firstMonth);
    });

    test('지난달 1일만 기록해도 세 칸을 다 견준다', () {
      final c = compare(
        {
          DateTime(2026, 10, 3): _day(2040),
          ...daily(DateTime(2026, 11), 9),
        },
        month: DateTime(2026, 11),
        today: _today,
      );
      expect(c.kind, FlameReportCompareKind.full);
      expect(c.days, (previous: 1, current: 9));
      expect(c.averageKcal, (previous: 2040, current: 2000));
      expect(c.near, (previous: 1, current: 9));
    });

    test('지난달 7일: 기록한 날·하루 평균·목표 근처를 견준다', () {
      final c = compare(
        {
          ...daily(DateTime(2026, 10), 7, kcal: 2040),
          for (var d = 1; d <= 9; d++)
            DateTime(2026, 11, d): _day(d <= 5 ? 2000 : 1800),
        },
        month: DateTime(2026, 11),
        today: _today,
      );
      expect(c.kind, FlameReportCompareKind.full);
      expect(c.days, (previous: 7, current: 9));
      // 11월 평균: (2000×5 + 1800×4) / 9 = 1911.1.
      expect(c.averageKcal, (previous: 2040, current: 1911));
      expect(c.near, (previous: 7, current: 9));
    });

    test('목표를 정한 기록이 없어도 목표 근처 칸은 0일로 둔다', () {
      final noGoal = compare(
        {
          ...daily(DateTime(2026, 10), 8, goal: null),
          ...daily(DateTime(2026, 11), 8),
        },
        month: DateTime(2026, 11),
        today: _today,
      );
      expect(noGoal.kind, FlameReportCompareKind.full);
      expect(noGoal.near, (previous: 0, current: 8));
      expect(noGoal.averageKcal, (previous: 2000, current: 2000));
    });

    test('차이는 말로: 퍼센트·분모 없이 더·적게', () {
      expect(flameReportCompareDays(2), '2일 더');
      expect(flameReportCompareDays(-1), '1일 적게');
      expect(flameReportCompareDays(0), '같아요');
      expect(flameReportCompareKcal(-120), '120 kcal 적게');
      expect(flameReportCompareKcal(1240), '1,240 kcal 더');
      expect(flameReportCompareKcal(0), '같아요');
      expect(flameReportCompareKcalSpoken(-1240), '1240 킬로칼로리 적게');
      expect(flameReportFirstMonthTitle, '이번 달이 첫 기준이에요');
      expect(flameReportFirstMonthBody, '다음 달 리포트부터\n이번 달과 나란히 비교해드려요');
    });
  });

  test('문구에서 값을 가운데점(·)으로 가르지 않는다', () {
    // 주말에 넘고 평일·주말 평균이 다른 달.
    final days = _novMacros(protein: 70, fat: 80, carb: 320)
      ..[_d(11, 7)] = _day(2600)
      ..[_d(11, 8)] = _day(2600)
      ..[_d(11, 14)] = _day(2600);
    final r = _report(days);
    final lines = [
      for (final rule in FlameReportRule.values) flameReportLine(r, rule),
      ...flameReportFacts(r),
    ];
    for (final line in lines) {
      for (final text in [line.text, ?line.sub]) {
        expect(text.contains('·'), isFalse, reason: text);
      }
    }
    final week = flameReportFacts(
      _report({
        for (final d in [2, 3, 4]) _d(11, d): _day(2000),
        // 주말에 넘지도(±300 안쪽), 평일과 고르지도(10% 넘게 차이) 않게.
        for (final d in [7, 8]) _d(11, d): _day(2250),
      }),
    ).where((l) => l.text.startsWith('주말에 평일보다'));
    expect(week.single.sub, '평일은 2,000 kcal, 주말은 2,250 kcal이에요');
  });
}
