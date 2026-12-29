import 'dart:async';

import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_copy.dart';
import 'package:cal_cal_app/flame_report_screen.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/number_text.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// 불꽃이 리포트 화면(구독 전용).

final _today = DateTime(2026, 12, 15);
const _goals = ReportGoals(carb: 250, protein: 100, fat: 60);

FoodRecord _food(String name, {double protein = 10}) =>
    FoodRecord(name: name, carb: 30, protein: protein, fat: 8);

ReportDay _day(
  double kcal, {
  double? goal = 2000,
  double protein = 70,
  List<FoodRecord> foods = const [],
}) => ReportDay(
  intake: DayIntake(kcal: kcal, carb: 230, protein: protein, fat: 61),
  goalKcal: goal,
  foods: foods,
);

/// [month](기본 11월)에 [days]일(1일부터 이어서) 기록한 리포트. 단백질이
/// 모자라고 닭가슴살 샐러드를 자주 먹는다. 그 전달에는 [previousDays]일(1일부터)
/// 기록한다([previousGoal]이 null 이면 목표 스냅샷 없이).
FlameReport _report({
  int days = 20,
  ReportGoals? goals = _goals,
  double? goal = 2000,
  DateTime? month,
  DateTime? today,
  int previousDays = 0,
  double? previousGoal = 2000,
  double protein = 70,
}) {
  final m = month ?? DateTime(2026, 11);
  final records = <DateTime, ReportDay>{
    for (var d = 1; d <= previousDays; d++)
      DateTime(m.year, m.month - 1, d): _day(2100, goal: previousGoal),
    for (var d = 1; d <= days; d++)
      DateTime(m.year, m.month, d): _day(
        d.isEven ? 1840 : (d % 3 == 0 ? 2600 : 1500),
        goal: goal,
        protein: protein,
        foods: [
          _food('닭가슴살 샐러드', protein: 35),
          _food(d.isEven ? '현미밥' : '김치찌개'),
          if (d % 5 == 0) _food('아주 긴 이름의 편의점 도시락 불고기 정식 곱빼기'),
        ],
      ),
  };
  return FlameReport.of(
    m,
    today: today ?? _today,
    dayFor: (d) => records[DateTime(d.year, d.month, d.day)],
    goals: goals,
  );
}

/// [width]폭, 카드가 한 번에 그려지게 높이를 넉넉히.
void _useTallView(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width * 3, 18000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// 360폭, 다섯 카드가 한 번에 그려지게 높이를 넉넉히.
void _useTallNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 18000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, double textScale) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

/// 화면에 놓인 글자.
Iterable<String> _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => keepAllPlain(t.data ?? t.textSpan!.toPlainText()));

Finder _text(String s) => find.text(keepAll(s));

/// 결론의 형광펜(화면 파일 안에만 있는 위젯이라 이름으로 찾는다).
bool _isMarker(Widget w) => w.runtimeType.toString() == '_Marker';

/// 음식을 [names] 순서대로 1등부터 5등까지로 만든 11월 리포트.
FlameReport _foodsReport(List<String> names) => FlameReport.of(
  DateTime(2026, 11),
  today: _today,
  dayFor: (d) => d.year == 2026 && d.month == 11 && d.day <= 10
      ? _day(
          1840,
          foods: [
            for (final (i, name) in names.indexed)
              if (d.day <= 10 - i) _food(name),
          ],
        )
      : null,
  goals: _goals,
);

void main() {
  final reports = {
    '넉넉한 달': _report(),
    '7일 미만 달': _report(days: 5),
    '목표 없는 계정': _report(goals: null, goal: null),
  };

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('360폭·글자 $scale배: 넘치지 않고 퍼센트는 탄단지에만, 분모는 쓰지 않는다', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      for (final MapEntry(key: name, value: report) in reports.entries) {
        await tester.pumpWidget(_app(FlameReportScreen(report: report), scale));
        expect(tester.takeException(), isNull, reason: name);
        expect(find.text('11월 리포트'), findsOneWidget, reason: name);
        for (final title in [
          '불꽃이 한마디',
          '지난달과 비교',
          '기록한 날',
          '하루 평균',
          '탄단지 비율',
          '자주 먹는 음식',
        ]) {
          expect(find.text(title), findsOneWidget, reason: '$name $title');
        }
        final percents = <String>[];
        for (final text in _texts(tester)) {
          // 퍼센트는 탄단지 범례의 "53%" 꼴 셋뿐이다.
          if (text.contains('%')) {
            expect(RegExp(r'^\d+%$').hasMatch(text), isTrue, reason: text);
            percents.add(text);
          }
          expect(text.contains('/'), isFalse, reason: '$name: $text');
        }
        expect(percents, ['53%', '16%', '31%'], reason: name);
      }
    });
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('단백질이 많이 모자란 달: 보조 줄 두 줄이 넘치지 않는다(글자 $scale배)', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      final report = _report(protein: 21);
      await tester.pumpWidget(_app(FlameReportScreen(report: report), scale));
      expect(tester.takeException(), isNull);
      expect(_text('단백질이 목표보다 하루 79g 모자라요'), findsOneWidget);
      expect(
        _text('세 끼에 27g씩 더 챙겨보세요\n현미밥 한 번이 10g이에요'),
        findsOneWidget,
      );
    });
  }

  testWidgets('넉넉한 달: 말풍선·찾은 것·묶음·평균·탄단지·자주 먹는 음식', (tester) async {
    _useTallNarrowView(tester);
    final semantics = tester.ensureSemantics();
    final report = reports['넉넉한 달']!;
    await tester.pumpWidget(_app(FlameReportScreen(report: report), 1));

    // 말풍선 = 찾은 것 첫 줄의 규칙.
    expect(report.bubbleRule, FlameReportRule.proteinLow);
    expect(find.bySemanticsLabel('단백질 장작이 모자라'), findsOneWidget);
    expect(_text('단백질이 목표보다 하루 30g 모자라요'), findsOneWidget);
    // 샐러드는 '다른 음식도 섞어보세요'로 짚었으니 단백질 줄에서 권하지 않는다.
    expect(report.findings, contains(FlameReportRule.oneFood));
    expect(_text('다른 음식도 섞어보세요'), findsOneWidget);
    expect(_text('세 끼에 10g씩 더 챙겨보세요\n현미밥 한 번이 10g이에요'), findsOneWidget);
    expect(report.findings.length, lessThanOrEqualTo(3));

    // 기록한 날: 숫자 + 세 묶음(근처·넘음·모자람). 합이 기록한 날과 같다. 목표
    // 근처 칸은 그 가운데 달성(±100)한 날을 따로 적는다.
    final m = report.current;
    expect(m.near + m.over + m.under, 20);
    expect(m.near, 10);
    expect(m.achieved, 0);
    expect(find.bySemanticsLabel('기록한 날 20일'), findsOneWidget);
    expect(
      find.bySemanticsLabel('목표 근처 ${m.near}일, 그 가운데 달성 ${m.achieved}일'),
      findsOneWidget,
    );
    expect(_text('달성 ${m.achieved}일'), findsOneWidget);
    expect(find.bySemanticsLabel('넘은 날 ${m.over}일'), findsOneWidget);
    expect(find.bySemanticsLabel('모자란 날 ${m.under}일'), findsOneWidget);
    expect(_text('목표 없던 날'), findsNothing);
    expect(_text('목표에서 300 kcal 안쪽이면 목표 근처,'), findsOneWidget);
    expect(_text('100 kcal 안쪽이면 달성이에요'), findsOneWidget);

    // 하루 평균: 요약 카드와 같은 계산, 목표 줄 둘.
    final average = m.average!.kcal.round();
    expect(find.bySemanticsLabel('하루 평균 $average 킬로칼로리'), findsOneWidget);
    expect(_text('내 목표'), findsOneWidget);
    expect(_text('2,000 kcal'), findsOneWidget);
    // 목표와의 차이는 큰 숫자 바로 아래 결론 줄 하나로만 말한다.
    expect(
      _text('목표보다 ${2000 - average}\u00A0kcal\u00A0적어요'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('목표보다 ${2000 - average} 킬로칼로리 적어요'),
      findsOneWidget,
    );
    expect(_text('목표와 차이'), findsNothing);
    expect(_text('기록한 날만 평균에 넣어요'), findsOneWidget);

    // 날마다 막대: 최고·최저 값은 막대 위 글자, 목표 값은 오른쪽 두 줄. 아래
    // 타일 둘이 그 두 날을 짚는다(11월 1일은 일요일).
    expect(find.text('2,600'), findsOneWidget);
    expect(find.text('1,500'), findsOneWidget);
    expect(find.text('목표'), findsOneWidget);
    expect(find.text('2,000'), findsOneWidget);
    expect(
      find.bySemanticsLabel('가장 많이 먹은 날 11월 3일 (화) 2600 킬로칼로리'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('가장 적게 먹은 날 11월 1일 (일) 1500 킬로칼로리'),
      findsOneWidget,
    );

    // 탄단지: 원 그래프 가운데 "내 평균", 범례는 이름 + 퍼센트, 아래 g 과 목표.
    expect(find.text('내 평균'), findsOneWidget);
    expect(
      find.bySemanticsLabel('탄수화물 53퍼센트, 평균 230그램, 목표 250그램'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('단백질 16퍼센트, 평균 70그램, 목표 100그램'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('지방 31퍼센트, 평균 61그램, 목표 60그램'), findsOneWidget);
    expect(_text('230g'), findsOneWidget);
    expect(_text('목표 250g'), findsOneWidget);
    expect(_text('탄단지가 있는 기록 기준이에요'), findsOneWidget);
    expect(_text('비율은 열량으로 따져요'), findsOneWidget);

    // 자주 먹는 음식: 순위·이름·횟수.
    expect(_text('닭가슴살 샐러드'), findsOneWidget);
    expect(find.text('20번'), findsOneWidget);
    expect(find.bySemanticsLabel('1위 닭가슴살 샐러드 20번'), findsOneWidget);
    // 시상대는 왼쪽부터 2등 · 1등 · 3등이고, 4·5등은 아래 줄이다.
    final first = tester.getCenter(_text('닭가슴살 샐러드'));
    final second = tester.getCenter(_text('현미밥'));
    final third = tester.getCenter(_text('김치찌개'));
    expect(second.dx, lessThan(first.dx));
    expect(first.dx, lessThan(third.dx));
    expect(find.bySemanticsLabel(RegExp('^4위 아주 긴 이름의')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('막대를 누르면 그날 값이 뜨고, 다시 누르거나 밖을 누르면 닫힌다', (tester) async {
    _useTallNarrowView(tester);
    await tester.pumpWidget(
      _app(FlameReportScreen(report: reports['넉넉한 달']!), 1),
    );
    final chart = tester.getRect(
      find.byKey(const ValueKey('flame-report-day-chart')),
    );
    // 맨 왼쪽 막대(11월 1일, 일요일, 1,500kcal).
    final firstBar = Offset(chart.left + 2, chart.bottom - 30);
    const tag = '1일 (일) 1,500 kcal';
    expect(find.text(tag), findsNothing);

    await tester.tapAt(firstBar);
    await tester.pump();
    expect(find.text(tag), findsOneWidget);
    // 누른 동안 최고·최저 값은 숨는다. 그래프 크기는 그대로다.
    expect(find.text('2,600'), findsNothing);
    expect(
      tester.getRect(find.byKey(const ValueKey('flame-report-day-chart'))),
      chart,
    );

    await tester.tapAt(firstBar);
    await tester.pump();
    expect(find.text(tag), findsNothing);
    expect(find.text('2,600'), findsOneWidget);

    await tester.tapAt(firstBar);
    await tester.pump();
    expect(find.text(tag), findsOneWidget);
    await tester.tap(find.text('자주 먹는 음식'));
    await tester.pump();
    expect(find.text(tag), findsNothing);

    // 다른 막대를 누르면 그날로 옮겨 간다(맨 오른쪽 = 20일, 금요일, 1,840kcal).
    await tester.tapAt(firstBar);
    await tester.pump();
    // 목표 값 글자 왼쪽이 막대가 서는 면의 오른쪽 끝이다.
    final goalLabel = tester.getRect(find.text('2,000'));
    await tester.tapAt(Offset(goalLabel.left - 14, chart.bottom - 30));
    await tester.pump();
    expect(find.text(tag), findsNothing);
    expect(find.text('20일 (금) 1,840 kcal'), findsOneWidget);
  });

  /// 11월 1일부터 [kcals]를 차례로 기록한 달.
  FlameReport chartReport(List<double> kcals, {double? goal = 2000}) {
    final records = <DateTime, ReportDay>{
      for (var i = 0; i < kcals.length; i++)
        DateTime(2026, 11, i + 1): _day(kcals[i], goal: goal),
    };
    return FlameReport.of(
      DateTime(2026, 11),
      today: _today,
      dayFor: (d) => records[DateTime(d.year, d.month, d.day)],
      goals: _goals,
    );
  }

  for (final width in [320.0, 393.0]) {
    testWidgets('$width폭: 최고·최저 날이 가까워도 값 글자와 선이 다른 값 글자를 지나지 않는다', (
      tester,
    ) async {
      _useTallView(tester, width);
      const n = 30;
      for (final hi in [0, 1, 2, 3, 14, 26, 27, 28, 29]) {
        for (final by in [-3, -2, -1, 1, 2, 3]) {
          final lo = hi + by;
          if (lo < 0 || lo >= n) continue;
          final reason = '최고 $hi 최저 $lo';
          final report = chartReport([
            for (var i = 0; i < n; i++)
              i == hi
                  ? 2790
                  : i == lo
                  ? 1480
                  : 2050,
          ]);
          await tester.pumpWidget(_app(FlameReportScreen(report: report), 1));
          expect(tester.takeException(), isNull, reason: reason);
          final chart = tester.getRect(
            find.byKey(const ValueKey('flame-report-day-chart')),
          );
          final plotRight =
              tester.getRect(find.text('2,000')).left - AppSpacing.xs;
          double center(int i) =>
              chart.left + (plotRight - chart.left) / n * (i + 0.5);
          // 타일 값은 단위까지 한 글자 묶음이라 걸리지 않는다.
          final high = tester.getRect(find.text('2,790'));
          final low = tester.getRect(find.text('1,480'));
          expect(high.overlaps(low), isFalse, reason: reason);
          for (final (text, other, day) in [(high, low, hi), (low, high, lo)]) {
            // 글자에서 제 막대로 내려오는 길.
            final path = Rect.fromLTRB(
              center(day) - 1,
              text.bottom,
              center(day) + 1,
              chart.bottom,
            );
            expect(path.overlaps(other), isFalse, reason: reason);
            expect(text.right, lessThanOrEqualTo(plotRight + 0.01));
            expect(
              text.left,
              greaterThanOrEqualTo(chart.left - AppSpacing.xs - 0.01),
            );
            expect(text.top, greaterThanOrEqualTo(chart.top - 0.01));
          }
        }
      }
    });
  }

  testWidgets("탄단지 '목표까지' 막대: 바탕은 칸 폭 그대로, 채움은 내 평균 ÷ 목표", (tester) async {
    _useTallNarrowView(tester);
    await tester.pumpWidget(
      _app(FlameReportScreen(report: reports['넉넉한 달']!), 1),
    );
    final tracks = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == AppColors.reportMacroTrack,
    );
    expect(tracks, findsNWidgets(3));
    // 카드 안 폭(360 - 화면 좌우 - 카드 안쪽)을 틈 둘을 빼고 셋으로 나눈 폭.
    const column =
        (360 -
            AppSpacing.screenHorizontal * 2 -
            AppSpacing.md * 2 -
            AppSpacing.sm * 2) /
        3;
    // 탄 230/250, 단 70/100, 지 61/60(넘으면 꽉 채움).
    for (final (i, share) in [230 / 250, 70 / 100, 1.0].indexed) {
      final track = tracks.at(i);
      final fill = find.descendant(
        of: track,
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getSize(track).width, closeTo(column, 0.01));
      expect(tester.getSize(fill).width, closeTo(column * share, 0.01));
      expect(tester.getTopLeft(fill).dx, tester.getTopLeft(track).dx);
    }
  });

  final chartCases = <String, FlameReport>{
    '하루': chartReport([1800]),
    '이틀': chartReport([1800, 2300]),
    '30일': chartReport([for (var d = 0; d < 30; d++) 1500.0 + d * 37 % 900]),
    '모두 같은 값': chartReport([for (var d = 0; d < 9; d++) 2000]),
    '모두 0': chartReport([0, 0, 0], goal: null),
    '목표가 훨씬 큼': chartReport([1200, 1300, 900], goal: 9000),
    '목표가 훨씬 작음': chartReport([2400, 2600, 2500], goal: 100),
    '이웃이 거의 같음': chartReport([2000, 2001, 1999, 2000]),
  };

  for (final scale in [1.0, 1.25]) {
    testWidgets('날마다 막대 $scale배: 어떤 기록에서도 넘치지 않고, 눌러도 높이가 그대로다', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      final chartFinder = find.byKey(const ValueKey('flame-report-day-chart'));
      for (final MapEntry(key: name, value: report) in chartCases.entries) {
        await tester.pumpWidget(_app(FlameReportScreen(report: report), scale));
        expect(tester.takeException(), isNull, reason: name);
        final chart = tester.getRect(chartFinder);
        for (final at in [0.01, 0.4, 0.8]) {
          await tester.tapAt(
            Offset(chart.left + chart.width * at, chart.bottom - 30),
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$name $at');
          expect(tester.getRect(chartFinder), chart, reason: '$name $at');
        }
        await tester.tap(find.text('자주 먹는 음식'));
        await tester.pump();
      }
    });
  }

  testWidgets('하루뿐이거나 모두 같은 값이면 두 날 타일을 빼고, 목표가 없으면 목표 글자도 없다', (tester) async {
    _useTallNarrowView(tester);
    for (final name in ['하루', '모두 같은 값', '모두 0']) {
      await tester.pumpWidget(
        _app(FlameReportScreen(report: chartCases[name]!), 1),
      );
      expect(_text('가장 많이 먹은 날'), findsNothing, reason: name);
      expect(_text('가장 적게 먹은 날'), findsNothing, reason: name);
    }
    expect(find.text('목표'), findsNothing);
    await tester.pumpWidget(
      _app(FlameReportScreen(report: chartCases['이틀']!), 1),
    );
    expect(_text('가장 많이 먹은 날'), findsOneWidget);
    expect(_text('가장 적게 먹은 날'), findsOneWidget);
  });

  testWidgets('달성한 날이 있으면 목표 근처 칸 아래에 적는다', (tester) async {
    _useTallNarrowView(tester);
    final semantics = tester.ensureSemantics();
    // 근처 3일(2000·2050·2250) 가운데 100kcal 안쪽은 둘.
    await tester.pumpWidget(
      _app(
        FlameReportScreen(report: chartReport([2000, 2050, 2250, 2600, 1500])),
        1,
      ),
    );
    expect(find.bySemanticsLabel('목표 근처 3일, 그 가운데 달성 2일'), findsOneWidget);
    expect(_text('달성 2일'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('누른 채 옆으로 끌면 손가락 아래 날로 옮겨 가고, 꼬리표는 목표 글자를 덮지 않는다', (
    tester,
  ) async {
    _useTallNarrowView(tester);
    await tester.pumpWidget(
      _app(FlameReportScreen(report: chartCases['30일']!), 1),
    );
    final chart = tester.getRect(
      find.byKey(const ValueKey('flame-report-day-chart')),
    );
    final plotRight = tester.getRect(find.text('2,000')).left;
    final gesture = await tester.startGesture(
      Offset(chart.left + 2, chart.bottom - 30),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    // 꼬리표는 "N일 (요일) N,NNN kcal" 꼴의 글자 하나다(값만 굵게).
    final tagPattern = RegExp(r'^\d+일 \(.\) [\d,]+ kcal$');
    String tagText() => tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .firstWhere(tagPattern.hasMatch);
    final early = tagText();
    expect(early, isNot(startsWith('30일')));
    // 그래프 오른쪽 끝까지 끈다.
    await gesture.moveTo(Offset(plotRight - 10, chart.bottom - 30));
    await tester.pump();
    final late = tagText();
    expect(late, startsWith('30일'));
    expect(late, isNot(early));
    // 꼬리표는 막대가 서는 면 안에 둔다. 테스트 글꼴은 글자마다 1em 네모라
    // 꼬리표가 면보다 넓은데, 그때는 왼쪽 끝에 붙인다(오른쪽으로 밀지 않는다).
    final tag = tester.getRect(find.text(late));
    expect(
      tag.right <= plotRight || tag.left - chart.left < 12,
      isTrue,
      reason: '$tag',
    );
    await gesture.up();
    await tester.pump();
    // 손을 떼도 고른 날은 그대로다.
    expect(find.text(late), findsOneWidget);
  });

  testWidgets('읽기 도구: 그래프는 조절 요소 하나로, 날을 하나씩 옮기며 값을 읽는다', (tester) async {
    _useTallNarrowView(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(FlameReportScreen(report: chartCases['이틀']!), 1),
    );
    final chart = find.bySemanticsLabel('날마다 먹은 양 그래프, 기록한 날 2일');
    expect(chart, findsOneWidget);
    SemanticsNode node() => tester.getSemantics(chart);
    void act(SemanticsAction action) => tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: action,
        nodeId: node().id,
        viewId: tester.view.viewId,
      ),
    );
    expect(node().value, '고른 날 없음');
    act(SemanticsAction.increase);
    await tester.pump();
    expect(node().value, '1일 1800 킬로칼로리');
    act(SemanticsAction.increase);
    await tester.pump();
    expect(node().value, '2일 2300 킬로칼로리');
    // 끝에서는 더 가지 않는다.
    act(SemanticsAction.increase);
    await tester.pump();
    expect(node().value, '2일 2300 킬로칼로리');
    act(SemanticsAction.decrease);
    await tester.pump();
    expect(node().value, '1일 1800 킬로칼로리');
    semantics.dispose();
  });

  testWidgets('7일 미만 달: "조금만 더 모아줘"와 안내 한 줄, 나머지 카드는 그대로', (tester) async {
    _useTallNarrowView(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(FlameReportScreen(report: reports['7일 미만 달']!), 1),
    );
    expect(find.bySemanticsLabel('조금만 더 모아줘'), findsOneWidget);
    expect(_text('7일 이상 기록하면 불꽃이가 찾은 것을 알려줘요'), findsOneWidget);
    expect(_text('지금은 5일이에요'), findsOneWidget);
    // 단백질이 모자라도 찾은 것으로 보이지 않는다.
    expect(_text('단백질이 목표보다 하루 30g 모자라요'), findsNothing);
    expect(find.bySemanticsLabel('기록한 날 5일'), findsOneWidget);
    expect(_text('내 목표'), findsOneWidget);
    expect(find.text('내 평균'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('목표 없는 계정: 목표 줄·목표 막대 없이, 기록한 날은 "목표 없던 날"로', (tester) async {
    _useTallNarrowView(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(FlameReportScreen(report: reports['목표 없는 계정']!), 1),
    );
    expect(_text('내 목표'), findsNothing);
    expect(find.textContaining('목표보다'), findsNothing);
    expect(find.byWidgetPredicate(_isMarker), findsNothing);
    expect(find.text('목표'), findsNothing);
    expect(find.text('내 평균'), findsOneWidget);
    expect(find.bySemanticsLabel('목표 없던 날 20일'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^목표 근처')), findsNothing);
    expect(_text('목표를 정한 뒤 기록한 날부터 나눠볼 수 있어요'), findsOneWidget);
    semantics.dispose();
  });

  group('결론 포인트', () {
    const longNames = [
      '아주 긴 이름의 편의점 도시락 불고기 정식 곱빼기',
      '프로틴오트밀크랜베리아몬드에너지바',
      '저당 그릭요거트 무가당 플레인 대용량 450g 한 통',
      '제육볶음과 계란말이가 들어간 엄마손 백반 도시락 특대',
      '닭가슴살스테이크청양고추맛오리지널훈제',
    ];
    for (final width in [320.0, 360.0, 393.0]) {
      for (final scale in [1.0, 1.25, 2.0]) {
        testWidgets('$width폭·글자 $scale배: 긴 음식 이름을 자르지 않는다', (tester) async {
          _useTallView(tester, width);
          await tester.pumpWidget(
            _app(FlameReportScreen(report: _foodsReport(longNames)), scale),
          );
          expect(tester.takeException(), isNull);
          for (final name in longNames) {
            final finder = _text(name);
            expect(finder, findsOneWidget, reason: name);
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: finder, matching: find.byType(RichText)),
            );
            expect(paragraph.didExceedMaxLines, isFalse, reason: name);
            expect(paragraph.maxLines, isNull, reason: name);
            expect(
              paragraph.text.style!.fontSize,
              greaterThanOrEqualTo(AppFontSize.small),
              reason: name,
            );
          }
          // 이름 줄 수가 달라도 1~3등의 횟수는 같은 높이에, 이름과 겹치지 않게.
          final counts = [
            for (final n in [10, 9, 8]) tester.getRect(find.text('$n번')),
          ];
          for (final (i, rect) in counts.indexed) {
            expect(rect.top, moreOrLessEquals(counts.first.top));
            expect(
              rect.top,
              greaterThanOrEqualTo(
                tester.getRect(_text(longNames[i])).bottom,
              ),
            );
          }
        });
      }
    }

    testWidgets('낱말이 칸보다 넓으면 끊지 않고 글자를 줄인다', (tester) async {
      // 테스트 글꼴은 글자 폭 = 글자 크기다. 360폭의 칸은 88: 다섯 글자가 18이면
      // 90이라 끊기고 16이면 80이라 한 줄이다.
      _useTallNarrowView(tester);
      await tester.pumpWidget(
        _app(
          FlameReportScreen(report: _foodsReport(['아메리카노', '김치볶음밥', '우유'])),
          1,
        ),
      );
      final name = _text('아메리카노');
      expect(tester.widget<Text>(name).style!.fontSize, AppFontSize.body);
      expect(
        tester.getSize(name).height,
        moreOrLessEquals(tester.getSize(_text('우유')).height),
      );
    });

    testWidgets('짧은 이름은 1등만 한 단계 크다', (tester) async {
      _useTallNarrowView(tester);
      await tester.pumpWidget(
        _app(FlameReportScreen(report: _foodsReport(['김밥', '우유', '사과'])), 1),
      );
      double size(String s) =>
          tester.widget<Text>(find.text(keepAll(s))).style!.fontSize!;
      expect(size('김밥'), AppFontSize.title);
      expect(size('우유'), AppFontSize.body);
      expect(size('사과'), AppFontSize.body);
    });

    for (final width in [320.0, 393.0]) {
      for (final scale in [1.0, 1.25, 2.0]) {
        testWidgets('$width폭·글자 $scale배: 형광펜은 핵심 말을 덮고 카드 안에 있다', (
          tester,
        ) async {
          _useTallView(tester, width);
          await tester.pumpWidget(
            _app(FlameReportScreen(report: _report(previousDays: 8)), scale),
          );
          expect(tester.takeException(), isNull);
          final markers = find.byWidgetPredicate(_isMarker);
          // 지난달과 비교·하루 평균·탄단지. 카드마다 하나뿐이다.
          expect(markers, findsNWidgets(3));
          for (final element in markers.evaluate()) {
            final dynamic render = element.renderObject;
            final marks = render.marks as List<Rect>;
            final size = (render as RenderBox).size;
            expect(marks, isNotEmpty);
            for (final mark in marks) {
              expect(mark.width, greaterThan(AppSizes.reportMarkerBleed * 2));
              expect(mark.top, greaterThanOrEqualTo(-0.5));
              expect(mark.bottom, lessThanOrEqualTo(size.height + 0.5));
              expect(mark.left, greaterThanOrEqualTo(-3.5));
              final right = render.localToGlobal(mark.topRight).dx;
              expect(right, lessThan(width - AppSpacing.screenHorizontal));
            }
          }
        });
      }
    }

    testWidgets('한마디 첫 줄만 크고, 핵심 말만 주황이다', (tester) async {
      _useTallNarrowView(tester);
      await tester.pumpWidget(
        _app(FlameReportScreen(report: reports['넉넉한 달']!), 1),
      );
      final text = tester.widget<Text>(_text('단백질이 목표보다 하루 30g 모자라요'));
      expect(text.style!.fontSize, AppFontSize.display);
      final orange = <String>[];
      text.textSpan!.visitChildren((span) {
        if (span is TextSpan &&
            span.style?.color == AppColors.reportCoachAccent) {
          orange.add(keepAllPlain(span.text!));
        }
        return true;
      });
      expect(orange, ['단백질']);
      // 기록이 적은 달의 안내는 결론이 아니라 크게 하지 않는다.
      await tester.pumpWidget(
        _app(FlameReportScreen(report: reports['7일 미만 달']!), 1),
      );
      final guide = tester.widget<Text>(
        _text('7일 이상 기록하면 불꽃이가 찾은 것을 알려줘요'),
      );
      expect(guide.style!.fontSize, AppFontSize.body);
    });

    /// [name]을 열흘 먹은 달의 한마디 첫 줄에서 [word]가 놓인 줄의 윗선.
    Future<double Function(String word)> foodHeadline(
      WidgetTester tester,
      String name,
    ) async {
      final report = FlameReport.of(
        DateTime(2026, 11),
        today: _today,
        dayFor: (d) => d.year == 2026 && d.month == 11 && d.day <= 10
            ? _day(1840, foods: [_food(name), if (d.day <= 9) _food('현미밥')])
            : null,
        goals: null,
      );
      expect(report.findings.first, FlameReportRule.oneFood);
      await tester.pumpWidget(_app(FlameReportScreen(report: report), 1));
      final line = _text(flameReportLines(report).first.text);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: line, matching: find.byType(RichText)),
      );
      final shown = paragraph.text.toPlainText();
      return (word) {
        final at = shown.indexOf(keepAll(word));
        expect(at, isNonNegative, reason: word);
        return paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: at, extentOffset: at + 1),
            )
            .first
            .top;
      };
    }

    testWidgets("이름이 길어도 '10번 먹었어요'는 한 줄에 붙어 내려간다", (tester) async {
      for (final width in [320.0, 360.0, 393.0, 430.0]) {
        _useTallView(tester, width);
        for (final name in ['닭가슴살', '닭가슴살 샐러드', '돼지고기 김치찌개']) {
          final top = await foodHeadline(tester, name);
          expect(top('먹었어요'), top('10번'), reason: '$width $name');
        }
      }
    });

    testWidgets('이름이 짧으면 한 줄이다', (tester) async {
      _useTallView(tester, 393);
      final top = await foodHeadline(tester, '밥');
      expect(top('먹었어요'), top('밥을'));
    });
  });

  group('여백', () {
    for (final preview in [false, true]) {
      testWidgets('카드 사이 16, 카드 위 안쪽 20·왼쪽 안쪽 16(미리보기 $preview)', (
        tester,
      ) async {
        _useTallNarrowView(tester);
        await tester.pumpWidget(
          _app(
            FlameReportScreen(
              report: reports['넉넉한 달']!,
              onUnlock: preview ? (_, _) async => false : null,
            ),
            1,
          ),
        );
        final cards = find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_ReportCard',
        );
        final rects = [
          for (var i = 0; i < cards.evaluate().length; i++)
            tester.getRect(cards.at(i)),
        ];
        expect(rects, hasLength(6));
        for (var i = 1; i < rects.length; i++) {
          expect(rects[i].top - rects[i - 1].bottom, closeTo(16, 0.01));
        }
        for (final (i, rect) in rects.indexed) {
          final title = tester.getTopLeft(
            find.descendant(of: cards.at(i), matching: find.byType(Text)).first,
          );
          expect(title - rect.topLeft, const Offset(16, 20), reason: '$i');
        }
      });
    }

    testWidgets('묶음 안은 8 이하, 묶음 사이는 20', (tester) async {
      _useTallNarrowView(tester);
      final report = _report(previousDays: 10);
      await tester.pumpWidget(_app(FlameReportScreen(report: report), 1));
      double gap(Finder above, Finder below) =>
          tester.getRect(below).top - tester.getRect(above).bottom;

      // 비교 카드: 제목 → 결론 → 칸.
      final compare = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_CompareCard',
        ),
        matching: find.byType(Text),
      );
      expect(gap(compare.at(0), compare.at(1)), closeTo(8, 0.01));
      expect(gap(compare.at(1), compare.at(2)), closeTo(20, 0.01));

      // 한마디 카드: 본문 → 보조 줄, 찾은 것끼리.
      final lines = flameReportLines(report);
      expect(lines.length, greaterThan(2));
      expect(gap(_text(lines[0].text), _text(lines[0].sub!)), closeTo(8, 0.01));
      expect(gap(_text(lines[0].sub!), _text(lines[1].text)), closeTo(20, 0.01));
      expect(gap(_text(lines[1].text), _text(lines[1].sub!)), closeTo(4, 0.01));
      expect(gap(_text(lines[1].sub!), _text(lines[2].text)), closeTo(20, 0.01));
    });
  });

  group('제목 굵기와 시상대', () {
    /// 리포트의 여러 상태를 그려, 실제로 그리는 굵기가 [below]보다 얇은 글자를
    /// 모은다. 굵기를 지정하지 않으면 빠뜨려도 코드에 드러나지 않는다.
    Future<Set<String>> thinner(WidgetTester tester, FontWeight below) async {
      final found = <String>{};
      void walk(InlineSpan span, TextStyle inherited) {
        if (span is! TextSpan) return;
        final style = inherited.merge(span.style);
        final text = keepAllPlain(span.text ?? '').trim();
        final icon = style.fontFamily?.contains('Lucide') ?? false;
        if (text.isNotEmpty &&
            !icon &&
            (style.fontWeight ?? FontWeight.normal).value < below.value) {
          found.add(text);
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          walk(child, style);
        }
      }

      void collect() {
        for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
          walk(text.text, const TextStyle());
        }
      }

      final empty = DateTime(2026, 11, 3);
      for (final report in [
        ...reports.values,
        _report(previousDays: 10),
        // 열량만 있고 탄단지도 이름도 없는 달.
        FlameReport.of(
          DateTime(2026, 11),
          today: _today,
          dayFor: (d) => d == empty
              ? const ReportDay(
                  intake: DayIntake(
                    kcal: 1800,
                    carb: 0,
                    protein: 0,
                    fat: 0,
                  ),
                  goalKcal: 2000,
                )
              : null,
          goals: _goals,
        ),
      ]) {
        for (final preview in [false, true]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            _app(
              FlameReportScreen(
                report: report,
                onUnlock: preview ? (_, _) async => false : null,
              ),
              1,
            ),
          );
          collect();
          final chart = find.byKey(const ValueKey('flame-report-day-chart'));
          if (chart.evaluate().isEmpty) continue;
          // 막대를 누르면 뜨는 꼬리표.
          await tester.tapAt(tester.getBottomLeft(chart) + const Offset(2, -30));
          await tester.pump();
          collect();
        }
      }
      return found;
    }

    testWidgets('600 부터 쓰고, 600 은 기준을 알리는 안내 줄과 꼬리표 날짜에만 쓴다', (tester) async {
      _useTallNarrowView(tester);
      expect(await thinner(tester, AppFontWeight.semibold), isEmpty);
      final month = DateTime(2026, 11);
      final thin = await thinner(tester, AppFontWeight.bold);
      expect(
        thin.difference({
          '목표에서 300 kcal 안쪽이면 목표 근처,',
          '100 kcal 안쪽이면 달성이에요',
          '목표를 정한 뒤 기록한 날부터 나눠볼 수 있어요',
          '기록한 날만 평균에 넣어요',
          '탄단지가 있는 기록 기준이에요',
          '비율은 열량으로 따져요',
          flameReportFirstMonthBody,
          flameReportCompareNote(month, ongoing: false),
          flameReportAverageNote,
          flameReportMacroNote,
          flameReportFoodsNote(month, ongoing: false),
          // 막대 꼬리표: 날짜와 값의 색이 같아 굵기로 가른다.
          '1일 (일)',
          '3일 (화)',
        }),
        isEmpty,
      );
      expect(thin, containsAll(['기록한 날만 평균에 넣어요', '1일 (일)']));
      // 훑은 화면에 아래 상태가 들어 있었는지.
      final all = await thinner(tester, FontWeight.w900);
      expect(
        all,
        containsAll([
          '1일 (일)',
          '10월',
          '탄단지가 있는 기록이 없어요',
          '이름이 있는 음식 기록이 없어요',
        ]),
      );
    });

    testWidgets("기기의 '굵은 텍스트'를 켜면 모든 글자가 굵어진다", (tester) async {
      _useTallNarrowView(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(boldText: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      expect(await thinner(tester, AppFontWeight.bold), isEmpty);
    });

    testWidgets('카드 제목은 16 회색, 결론은 24 진한 색이다(모두 bold)', (tester) async {
      _useTallNarrowView(tester);
      await tester.pumpWidget(
        _app(FlameReportScreen(report: reports['넉넉한 달']!), 1),
      );
      for (final title in [
        '불꽃이 한마디',
        '지난달과 비교',
        '기록한 날',
        '하루 평균',
        '탄단지 비율',
        '자주 먹는 음식',
      ]) {
        final style = tester.widget<Text>(find.text(title)).style!;
        expect(style.fontWeight, AppFontWeight.bold, reason: title);
        expect(style.fontSize, AppFontSize.body, reason: title);
        expect(
          style.color,
          title == '불꽃이 한마디'
              ? AppColors.textOnDarkMuted
              : AppColors.textSecondary,
          reason: title,
        );
      }
      for (final line in [
        '단백질이 목표보다 하루 30g 모자라요',
        '단백질이 하루 30g\u00A0모자라요',
      ]) {
        final style = tester.widget<Text>(_text(line)).style!;
        expect(style.fontWeight, AppFontWeight.bold, reason: line);
        expect(style.fontSize, AppFontSize.display, reason: line);
      }
    });

    for (final preview in [false, true]) {
      final name = preview ? '무료 미리보기' : '전부 보기';
      testWidgets('$name: 1등만 자라는 중 그림, 2·3등은 예전 기본. 월계수는 1등만', (
        tester,
      ) async {
        _useTallNarrowView(tester);
        await tester.pumpWidget(
          _app(
            FlameReportScreen(
              report: reports['넉넉한 달']!,
              onUnlock: preview ? (_, _) async => false : null,
            ),
            1,
          ),
        );
        FlameMascot flame(double height) => tester
            .widgetList<FlameMascot>(find.byType(FlameMascot))
            .singleWhere((f) => f.height == height);
        expect(flame(AppSizes.reportPodiumMascotHeight).costume, isNull);
        expect(
          flame(AppSizes.reportPodiumMascotSecond).costume,
          FlameCostume.plain,
        );
        expect(
          flame(AppSizes.reportPodiumMascotThird).costume,
          FlameCostume.plain,
        );
        // 숫자 1과 가운데가 같고, 숫자 색을 따른다.
        final laurel = find.byType(ReportLaurel);
        expect(laurel, findsOneWidget);
        final one = find.descendant(
          of: find.ancestor(of: laurel, matching: find.byType(Stack)).first,
          matching: find.text('1'),
        );
        expect(tester.getCenter(laurel), tester.getCenter(one));
        expect(
          tester.widget<ReportLaurel>(laurel).color,
          tester.widget<Text>(one).style!.color,
        );
      });
    }
  });

  group('라 안', () {
    final cases = <String, FlameReport>{
      '기록 1일': _report(days: 1),
      // 10월은 31일, 9월에 8일 기록.
      '기록 31일': _report(
        days: 31,
        month: DateTime(2026, 10),
        previousDays: 8,
      ),
      '지난달 0일': _report(),
      '지난달 1일': _report(previousDays: 1),
      // 진행 중인 12월(15일까지), 11월은 30일 내내 기록.
      '진행 중': _report(
        days: 15,
        month: DateTime(2026, 12),
        previousDays: 30,
      ),
      '목표 없음': _report(
        goals: null,
        goal: null,
        previousDays: 10,
        previousGoal: null,
      ),
    };

    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 1.25]) {
        testWidgets('$width폭·글자 $scale배: 어떤 경우에도 넘치지 않는다', (tester) async {
          _useTallView(tester, width);
          for (final MapEntry(key: name, value: report) in cases.entries) {
            await tester.pumpWidget(
              _app(FlameReportScreen(report: report), scale),
            );
            expect(tester.takeException(), isNull, reason: name);
            expect(find.text('지난달과 비교'), findsOneWidget, reason: name);
            expect(find.byType(FlameTally), findsOneWidget, reason: name);
          }
        });
      }
    }

    testWidgets('불꽃이 한마디는 밤색 카드, 오른쪽 위와 시상대 1등 둘레에 불티', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      await tester.pumpWidget(_app(FlameReportScreen(report: _report()), 1));
      expect(find.byType(ReportSparks), findsNWidgets(2));
      final surfaces = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('불꽃이 한마디'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((b) => (b.decoration as BoxDecoration).color);
      expect(surfaces, contains(AppColors.reportCoachSurface));
      // 한마디 카드는 짚는 불꽃이(높이 96, 밤색 바탕용) 하나다.
      final pointer = find.byType(FlamePointer);
      expect(pointer, findsOneWidget);
      final widget = tester.widget<FlamePointer>(pointer);
      expect(widget.height, AppSizes.reportMascotHeight);
      expect(widget.onLightSurface, isFalse);
      // 가로대 왼쪽 끝이 카드 제목의 왼쪽 선에 맞는다.
      expect(
        tester.getRect(pointer).left +
            FlamePointer.leftInset(AppSizes.reportMascotHeight),
        moreOrLessEquals(tester.getRect(find.text('불꽃이 한마디')).left),
      );
      // 말풍선은 몸통 오른쪽 끝에서 xs만큼 떨어져 있다.
      final bubble = tester.getRect(find.byType(LightBubble));
      expect(
        bubble.left,
        moreOrLessEquals(
          tester.getRect(pointer).right -
              FlamePointer.rightInset(AppSizes.reportMascotHeight) +
              AppSpacing.xs,
        ),
      );
      // 말풍선 세로 가운데(꼬리)가 안경 높이다.
      expect(
        bubble.center.dy,
        moreOrLessEquals(
          tester.getRect(pointer).top +
              FlamePointer.eyeY(AppSizes.reportMascotHeight),
        ),
      );
    });

    for (final scale in [1.0, 1.25, 2.0]) {
      testWidgets('320폭·글자 $scale배: 말풍선이 여러 줄이어도 꼬리는 안경 높이', (
        tester,
      ) async {
        _useTallView(tester, 320);
        for (final MapEntry(key: name, value: report) in cases.entries) {
          await tester.pumpWidget(
            _app(FlameReportScreen(report: report), scale),
          );
          expect(tester.takeException(), isNull, reason: name);
          final pointer = tester.getRect(find.byType(FlamePointer));
          final bubble = tester.getRect(find.byType(LightBubble));
          expect(
            bubble.center.dy,
            moreOrLessEquals(
              pointer.top + FlamePointer.eyeY(AppSizes.reportMascotHeight),
            ),
            reason: name,
          );
          // 말풍선은 제목 아래에서 시작하고 불꽃이와 겹치지 않는다.
          final title = tester.getRect(find.text('불꽃이 한마디'));
          expect(bubble.top, greaterThan(title.bottom), reason: name);
          expect(
            bubble.left,
            greaterThanOrEqualTo(
              pointer.right -
                  FlamePointer.rightInset(AppSizes.reportMascotHeight),
            ),
            reason: name,
          );
        }
      });
    }

    testWidgets('지난달 0일: 첫 기준 안내와 불꽃이, 막대는 없다', (tester) async {
      _useTallNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(FlameReportScreen(report: _report()), 1));
      expect(_text('이번 달이 첫 기준이에요'), findsOneWidget);
      expect(find.text(keepAll('다음 달 리포트부터\n이번 달과 나란히 비교해드려요')), findsOneWidget);
      expect(find.text('10월'), findsNothing);
      expect(
        tester
            .widgetList<FlameMascot>(find.byType(FlameMascot))
            .map((f) => f.height),
        contains(AppSizes.reportCompareMascotHeight),
      );
      semantics.dispose();
    });

    testWidgets('지난달 1일: 세 칸을 다 둔다', (tester) async {
      _useTallNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(FlameReportScreen(report: _report(previousDays: 1)), 1),
      );
      expect(
        find.bySemanticsLabel('기록한 날, 10월에 1일, 11월에 20일, 19일 더'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^하루 평균, 10월')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^목표 근처, 10월')), findsOneWidget);
      expect(find.text('11월'), findsNWidgets(3));
      semantics.dispose();
    });

    testWidgets('진행 중인 달: 지난달 전체와 세 칸을 견주고, 자른 안내는 없다', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      final semantics = tester.ensureSemantics();
      final report = cases['진행 중']!;
      await tester.pumpWidget(_app(FlameReportScreen(report: report), 1));
      expect(
        find.bySemanticsLabel('기록한 날, 11월에 30일, 12월에 15일, 15일 적게'),
        findsOneWidget,
      );
      final c = report.comparison;
      final kcal = c.averageKcal;
      expect(
        find.bySemanticsLabel(
          '하루 평균, 11월에 ${kcal.previous} 킬로칼로리, '
          '12월에 ${kcal.current} 킬로칼로리, '
          '${flameReportCompareKcalSpoken(kcal.current - kcal.previous)}',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^목표 근처, 11월')), findsOneWidget);
      expect(find.textContaining('까지만 비교했어요'), findsNothing);
      // 값은 막대 위, 달은 막대 아래. 이번 달은 굵게.
      expect(find.text('12월'), findsNWidgets(3));
      semantics.dispose();
    });

    testWidgets('목표 없음: 목표 근처 칸도 0일로 둔다', (tester) async {
      _useTallNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(FlameReportScreen(report: cases['목표 없음']!), 1),
      );
      expect(find.bySemanticsLabel(RegExp('^하루 평균, 10월')), findsOneWidget);
      expect(
        find.bySemanticsLabel('목표 근처, 10월에 0일, 11월에 0일, 같아요'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('기록한 날 그림표: 날마다 하나, 360폭이면 한 줄에 11, 31일은 세 줄', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      final semantics = tester.ensureSemantics();
      final report = cases['기록 31일']!;
      await tester.pumpWidget(_app(FlameReportScreen(report: report), 1));
      final tally = find.byType(FlameTally);
      final width = tester.getSize(tally).width;
      expect(FlameTally.perRow(width), 11);
      final item = FlameTally.itemSize;
      expect(item.height, closeTo(27.125, 0.01));
      expect(
        tester.getSize(tally).height,
        closeTo(item.height * 3 + AppSizes.reportTallyGapY * 2, 0.01),
      );
      // 묶음 순서(근처 → 넘음 → 모자람)와 개수.
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(of: tally, matching: find.byType(CustomPaint)),
                  )
                  .painter!
              as FlameTallyPainter;
      final m = report.current;
      expect([for (final g in painter.groups) g.count], [
        m.near,
        m.over,
        m.under,
      ]);
      expect([for (final g in painter.groups) g.body], [
        AppColors.brandPrimary,
        AppColors.statusOver,
        AppColors.reportUnderDay,
      ]);
      expect([for (final g in painter.groups) g.eye], [
        AppColors.textOnDark,
        AppColors.textOnDark,
        AppColors.textStrong,
      ]);
      // 그림은 읽기 도구에서 빠지고, 아래 칸이 묶음별 일수를 읽는다.
      expect(find.bySemanticsLabel(RegExp('^넘은 날 ')), findsOneWidget);
      // 글자를 키워도 그림표는 그대로다.
      await tester.pumpWidget(_app(FlameReportScreen(report: report), 1.25));
      expect(
        tester.getSize(find.byType(FlameTally)).height,
        closeTo(item.height * 3 + AppSizes.reportTallyGapY * 2, 0.01),
      );
      semantics.dispose();
    });

    testWidgets('1월 리포트: 달 이름은 12월과 1월', (tester) async {
      _useTallNarrowView(tester);
      await tester.pumpWidget(
        _app(
          FlameReportScreen(
            report: _report(
              days: 10,
              month: DateTime(2027, 1),
              today: DateTime(2027, 1, 10),
              previousDays: 31,
            ),
          ),
          1,
        ),
      );
      expect(find.text('12월'), findsNWidgets(3));
      expect(find.text('1월'), findsNWidgets(3));
    });

    testWidgets('320폭·글자 1.25배: 비슷한 값이라도 막대 위 두 글자가 겹치지 않는다', (
      tester,
    ) async {
      _useTallView(tester, 320);
      // 지난달 2,100 과 이번 달 2,0xx 처럼 막대 높이가 거의 같다.
      await tester.pumpWidget(
        _app(FlameReportScreen(report: _report(previousDays: 10)), 1.25),
      );
      expect(tester.takeException(), isNull);
      final report = _report(previousDays: 10);
      final kcal = report.comparison.averageKcal;
      final before = tester.getRect(find.text(withThousands(kcal.previous)));
      final now = tester.getRect(find.text(withThousands(kcal.current)));
      expect(before.overlaps(now), isFalse, reason: '$before $now');
      for (final r in [before, now]) {
        // 칸 밖으로 나가지 않는다(칸 폭은 카드 안 폭의 약 1/3).
        expect(r.width, lessThan(320 / 3));
      }
    });

    testWidgets('기록 1일: 그림표 한 마리, 두 날 타일 없음', (tester) async {
      _useTallNarrowView(tester);
      await tester.pumpWidget(
        _app(FlameReportScreen(report: cases['기록 1일']!), 1),
      );
      expect(
        tester.getSize(find.byType(FlameTally)).height,
        closeTo(FlameTally.itemSize.height, 0.01),
      );
      expect(_text('가장 많이 먹은 날'), findsNothing);
    });
  });

  group('무료 미리보기', () {
    Widget preview(
      FlameReport report, {
      FlameReportUnlock? onUnlock,
      double scale = 1,
    }) => _app(
      FlameReportScreen(
        report: report,
        onUnlock: onUnlock ?? (_, _) async => false,
      ),
      scale,
    );

    /// 읽기 도구가 차례로 읽는 글자 전부.
    List<String> spoken(WidgetTester tester) => [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        ...[node.label, node.value, node.hint].where((l) => l.isNotEmpty),
    ];

    for (final (width, scale) in [
      (360.0, 1.0),
      (360.0, 1.3),
      (320.0, 1.25),
      (320.0, 2.0),
      (800.0, 1.0),
    ]) {
      testWidgets('$width폭·글자 $scale배: 넘치지 않고 버튼은 화면 아래에 붙는다', (tester) async {
        _useTallView(tester, width);
        await tester.pumpWidget(preview(_report(), scale: scale));
        expect(tester.takeException(), isNull);
        final button = find.widgetWithText(
          FilledButton,
          flameReportUnlockLabel,
        );
        final screen = tester.getRect(find.byType(FlameReportScreen));
        expect(
          tester.getRect(button).bottom,
          moreOrLessEquals(screen.bottom - AppSpacing.sm),
        );
        // 아래 바는 버튼만큼만 높다(화면을 덮지 않는다).
        expect(tester.getRect(button).height, lessThan(120));
        expect(find.text(flameReportFoodsTitle), findsOneWidget);
      });
    }

    testWidgets('찾은 것 첫 줄과 기록한 날은 보이고, 나머지 값은 그리지도 읽히지도 않는다', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      final semantics = tester.ensureSemantics();
      final report = _report(previousDays: 10);
      expect(report.hiddenFindings, isNotEmpty);
      await tester.pumpWidget(preview(report));

      final first = flameReportLines(report).first;
      expect(_text(flameReportBubble(report)), findsOneWidget);
      expect(_text(first.text), findsOneWidget);
      expect(_text(first.sub!), findsOneWidget);
      expect(find.byType(FlameTally), findsOneWidget);
      expect(
        _text(flameReportMoreFound(report.hiddenFindings.length)),
        findsOneWidget,
      );
      for (final topic in flameReportHiddenTopics(report)) {
        expect(
          _texts(tester).where((t) => t == '${topic.label}${topic.tail}'),
          hasLength(1),
        );
      }

      final secrets = <String>[
        for (final line in flameReportLines(report).skip(1)) ...[
          line.text,
          ?line.sub,
        ],
        withThousands(report.current.average!.kcal.round()),
        '${report.current.average!.kcal.round()}',
        withThousands(report.comparison.averageKcal.previous),
        '현미밥',
        '김치찌개',
        '가장 많이 먹은 날',
        '%',
        '퍼센트',
      ];
      // 흐린 글자는 줄마다 하나, 실제 문장과 상관없는 글자이고 읽히지 않는다.
      final blurred = [
        for (final e
            in find
                .descendant(
                  of: find.byType(ImageFiltered),
                  matching: find.byType(Text),
                )
                .evaluate())
          (e.widget as Text).data!,
      ];
      expect(blurred, hasLength(flameReportHiddenTopics(report).length));
      expect(blurred.first, startsWith('가나다'));
      for (final text in spoken(tester)) {
        expect(text, isNot(contains(blurred.first)));
      }
      expect(spoken(tester), contains('${first.textLabel}\n${first.sub}'));
      for (final text in [..._texts(tester), ...spoken(tester)]) {
        for (final secret in secrets) {
          expect(text, isNot(contains(secret)));
        }
      }
      // 미리보기에서는 공유할 수 없다.
      expect(find.text('공유하기'), findsNothing);
      expect(
        find.bySemanticsLabel(
          '$flameReportAverageTitle, 구독 전용. $flameReportAverageNote',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('찾은 것이 하나뿐인 달은 주제 줄과 더 찾은 수를 뺀다', (tester) async {
      _useTallNarrowView(tester);
      // 이어지지 않은 평일 7일: 단백질이 모자란 것 말고는 걸리는 규칙이 없다.
      const days = [2, 4, 6, 10, 12, 16, 18];
      final report = FlameReport.of(
        DateTime(2026, 11),
        today: _today,
        dayFor: (d) => d.year == 2026 && d.month == 11 && days.contains(d.day)
            ? _day(d.day < 11 ? 2000 : 2500)
            : null,
        goals: _goals,
      );
      expect(report.findings, [FlameReportRule.proteinLow]);
      expect(report.hiddenFindings, isEmpty);
      await tester.pumpWidget(preview(report));
      expect(_text(flameReportLines(report).first.text), findsOneWidget);
      expect(
        _texts(tester).where(
          (t) => t.contains('더 찾았어요') || t.contains('찾은 것'),
        ),
        isEmpty,
      );
    });

    testWidgets('버튼과 잠긴 카드 넷이 저마다 누른 자리를 알리고, 구독하지 않으면 그대로다', (
      tester,
    ) async {
      _useTallNarrowView(tester);
      final from = <FlameReportUnlockFrom>[];
      await tester.pumpWidget(
        preview(
          _report(),
          onUnlock: (_, f) async {
            from.add(f);
            return false;
          },
        ),
      );
      for (final target in [
        flameReportUnlockLabel,
        flameReportCompareTitle,
        flameReportAverageTitle,
        flameReportMacroTitle,
        flameReportFoodsTitle,
      ]) {
        // '하루 평균'은 비교 카드의 칸 이름으로도 있어 카드 제목(뒤쪽)을 누른다.
        await tester.tap(find.text(target).last);
        await tester.pumpAndSettle();
      }
      expect(from, FlameReportUnlockFrom.values);
      expect(find.text(flameReportUnlockLabel), findsOneWidget);
    });

    testWidgets('구독하면 그 자리에서 전부 열리고 맨 위로 올라간다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final report = _report();
      await tester.pumpWidget(preview(report, onUnlock: (_, _) async => true));
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.tap(find.text(flameReportUnlockLabel));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(flameReportUnlockLabel), findsNothing);
      for (final line in flameReportLines(report)) {
        expect(_text(line.text), findsOneWidget);
      }
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, 0);
      await tester.scrollUntilVisible(
        find.text('공유하기'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('공유하기'), findsOneWidget);
    });

    testWidgets('구독 화면이 열려 있는 동안 또 눌러도 한 번만 연다', (tester) async {
      _useTallNarrowView(tester);
      var opened = 0;
      final gate = Completer<bool>();
      await tester.pumpWidget(
        preview(
          _report(),
          onUnlock: (_, _) {
            opened++;
            return gate.future;
          },
        ),
      );
      await tester.tap(find.text(flameReportUnlockLabel));
      await tester.tap(find.text(flameReportUnlockLabel));
      expect(opened, 1);
      gate.complete(false);
      await tester.pumpAndSettle();
      await tester.tap(find.text(flameReportUnlockLabel));
      expect(opened, 2);
    });
  });
}
