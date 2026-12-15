import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_copy.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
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

    test('1. 단백질: 모자란 만큼 한 번에 채우는 자주 먹은 음식을 고르고, 없으면 보조 줄을 뺀다', () {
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

      // 모자란 만큼을 채우는 음식이 없으면 고르지 않는다.
      final weak = _novMacros(protein: 50);
      final none = _report(weak);
      expect(none.proteinSuggestion, isNull);
      expect(flameReportLine(none, FlameReportRule.proteinLow).sub, isNull);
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
        '토·일 3일 가운데 2일을 넘었어요',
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
        '닭가슴살 샐러드를 5번 먹었어요',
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
        '주말 평균이 평일보다 100kcal 많아요',
      );
      expect(
        flameReportLine(
          _report(weekend(2000, 2000)),
          FlameReportRule.weekendSteady,
        ).sub,
        '주말 평균이 평일보다 50kcal 적어요',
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
      expect(line.sub, '10월 7일 → 11월 10일');
      expect(line.subLabel, '10월 7일에서 11월 10일');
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
        '10월 3일 → 11월 5일',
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

  group('문구', () {
    test('목표와 차이', () {
      expect(flameReportKcalDiff(-160), '160kcal 적어요');
      expect(flameReportKcalDiff(1240), '1,240kcal 많아요');
      expect(flameReportKcalDiff(0), '목표와 같아요');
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
}
