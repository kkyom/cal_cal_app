import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_screen.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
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

/// 11월에 [days]일(1일부터 이어서) 기록한 리포트. 단백질이 모자라고 닭가슴살
/// 샐러드를 자주 먹는다.
FlameReport _report({
  int days = 20,
  ReportGoals? goals = _goals,
  double? goal = 2000,
}) {
  final records = <DateTime, ReportDay>{
    for (var d = 1; d <= days; d++)
      DateTime(2026, 11, d): _day(
        d.isEven ? 1840 : (d % 3 == 0 ? 2600 : 1500),
        goal: goal,
        foods: [
          _food('닭가슴살 샐러드', protein: 35),
          _food(d.isEven ? '현미밥' : '김치찌개'),
          if (d % 5 == 0) _food('아주 긴 이름의 편의점 도시락 불고기 정식 곱빼기'),
        ],
      ),
  };
  return FlameReport.of(
    DateTime(2026, 11),
    today: _today,
    dayFor: (d) => records[DateTime(d.year, d.month, d.day)],
    goals: goals,
  );
}

/// 360폭, 다섯 카드가 한 번에 그려지게 높이를 넉넉히.
void _useTallNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 9000);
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
    .map((t) => (t.data ?? t.textSpan!.toPlainText()).replaceAll('⁠', ''));

Finder _text(String s) => find.text(keepAll(s));

void main() {
  final reports = {
    '넉넉한 달': _report(),
    '7일 미만 달': _report(days: 5),
    '목표 없는 계정': _report(goals: null, goal: null),
  };

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('360폭·글자 $scale배: 넘치지 않고 퍼센트·분모를 쓰지 않는다', (tester) async {
      _useTallNarrowView(tester);
      for (final MapEntry(key: name, value: report) in reports.entries) {
        await tester.pumpWidget(_app(FlameReportScreen(report: report), scale));
        expect(tester.takeException(), isNull, reason: name);
        expect(find.text('11월 리포트'), findsOneWidget, reason: name);
        for (final title in [
          '불꽃이 한마디',
          '기록한 날',
          '하루 평균',
          '탄단지 비율',
          '자주 먹는 음식',
        ]) {
          expect(find.text(title), findsOneWidget, reason: '$name $title');
        }
        for (final text in _texts(tester)) {
          expect(text.contains('%'), isFalse, reason: '$name: $text');
          expect(text.contains('/'), isFalse, reason: '$name: $text');
        }
      }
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
    expect(_text('닭가슴살 샐러드 한 번이면 채워져요'), findsOneWidget);
    expect(report.findings.length, lessThanOrEqualTo(3));

    // 기록한 날: 숫자 + 세 묶음(근처·넘음·모자람). 합이 기록한 날과 같다.
    final m = report.current;
    expect(m.near + m.over + m.under, 20);
    expect(find.bySemanticsLabel('기록한 날 20일'), findsOneWidget);
    expect(find.bySemanticsLabel('목표 근처 ${m.near}일'), findsOneWidget);
    expect(find.bySemanticsLabel('넘은 날 ${m.over}일'), findsOneWidget);
    expect(find.bySemanticsLabel('모자란 날 ${m.under}일'), findsOneWidget);
    expect(_text('목표 없던 날'), findsNothing);
    expect(_text('목표에서 300kcal 안쪽이면 목표 근처예요'), findsOneWidget);

    // 하루 평균: 요약 카드와 같은 계산, 목표 줄 둘.
    final average = m.average!.kcal.round();
    expect(find.bySemanticsLabel('하루 평균 $average 킬로칼로리'), findsOneWidget);
    expect(_text('내 목표'), findsOneWidget);
    expect(_text('2,000kcal'), findsOneWidget);
    expect(_text('목표와 차이'), findsOneWidget);
    expect(_text('${2000 - average}kcal 적어요'), findsOneWidget);
    expect(_text('기록한 날만 평균에 넣어요'), findsOneWidget);

    // 탄단지: 내 평균·목표 두 줄과 내 평균 g 범례.
    expect(find.text('내 평균'), findsOneWidget);
    expect(find.text('목표'), findsOneWidget);
    expect(find.text('탄 230g'), findsOneWidget);
    expect(find.text('단 70g'), findsOneWidget);
    expect(find.text('지 61g'), findsOneWidget);
    expect(_text('탄단지가 있는 기록 기준'), findsOneWidget);

    // 자주 먹는 음식: 순위·이름·횟수.
    expect(_text('닭가슴살 샐러드'), findsOneWidget);
    expect(find.text('20번'), findsOneWidget);
    expect(find.bySemanticsLabel('1위 닭가슴살 샐러드 20번'), findsOneWidget);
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
    expect(_text('목표와 차이'), findsNothing);
    expect(find.text('목표'), findsNothing);
    expect(find.text('내 평균'), findsOneWidget);
    expect(find.bySemanticsLabel('목표 없던 날 20일'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^목표 근처')), findsNothing);
    expect(_text('목표를 정한 뒤 기록한 날부터 나눠 볼 수 있어요'), findsOneWidget);
    semantics.dispose();
  });
}
