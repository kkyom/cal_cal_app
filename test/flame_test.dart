import 'dart:io';
import 'dart:ui' show PictureRecorder, Tristate;

import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_dashboard.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 4단계: 불꽃이·대시보드 카드·주간 줄·목표 수정.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1, String? fontFamily}) =>
    MaterialApp(
      theme: fontFamily == null
          ? AppTheme.light()
          : AppTheme.light().copyWith(
              textTheme: AppTheme.light().textTheme.apply(
                fontFamily: fontFamily,
              ),
            ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: DefaultTextStyle.merge(
          style: TextStyle(fontFamily: fontFamily),
          child: child!,
        ),
      ),
      home: home,
    );

/// 360폭 화면의 홈처럼 좌우 20 여백 안에 둔다(카드 폭 320).
Widget _screen(Widget child) => Scaffold(
  body: SingleChildScrollView(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.screenHorizontal,
      vertical: AppSpacing.lg,
    ),
    child: child,
  ),
);

const _defaultMacros = [
  MacroProgress(
    label: '탄수화물',
    grams: 150,
    goalGrams: 329,
    color: AppColors.macroCarbOnDark,
  ),
  MacroProgress(
    label: '단백질',
    grams: 210,
    goalGrams: 198,
    color: AppColors.macroProteinOnDark,
  ),
  MacroProgress(
    label: '지방',
    grams: 0,
    goalGrams: 73,
    color: AppColors.macroFatOnDark,
  ),
];

/// 6자리 g 값. 값 묶음이 가장 길어지는 경우.
const _bigMacros = [
  MacroProgress(
    label: '탄수화물',
    grams: 123456,
    goalGrams: 100000,
    color: AppColors.macroCarbOnDark,
  ),
  MacroProgress(
    label: '단백질',
    grams: 999999,
    goalGrams: 100000,
    color: AppColors.macroProteinOnDark,
  ),
  MacroProgress(
    label: '지방',
    grams: 12345,
    goalGrams: 20000,
    color: AppColors.macroFatOnDark,
  ),
];

FlameDashboardCard _card({
  FlameState state = FlameState.growing,
  String? bubble,
  double intake = 1302,
  int goal = 2765,
  FlameOverPose? overPose,
  List<MacroProgress> macros = _defaultMacros,
}) => FlameDashboardCard(
  headerLabel: '오늘 먹은 칼로리',
  overPose: overPose,
  state: state,
  bubbleText: bubble ?? flameBubbleCopyFor(state, 0),
  intakeKcal: intake,
  goalKcal: goal,
  macros: macros,
  onEditGoal: () {},
);

/// Flutter SDK 에 든 Roboto. 테스트 기본 글꼴은 모든 글자가 1em 정사각형이라
/// 실제 글꼴 폭에 기대는 "5자리 한 줄" 같은 검사는 실제 글꼴로 해야 한다.
File? _robotoBold() {
  final roots = <String>[?Platform.environment['FLUTTER_ROOT']];
  // flutter_tester 는 <flutter>/bin/cache/artifacts/engine/... 아래에 있다.
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    if (dir.path.endsWith('${Platform.pathSeparator}bin')) {
      roots.add(dir.parent.path);
      break;
    }
    dir = dir.parent;
  }
  for (final root in roots) {
    final f = File('$root/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf');
    if (f.existsSync()) return f;
  }
  return null;
}

List<FlameMascotPainter> _mascotPainters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(FlameMascot),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((w) => w.painter as FlameMascotPainter)
    .toList();

void main() {
  group('상태 판정 (G = 2000)', () {
    FlameState at(double intake, {bool hasRecord = true}) => flameStateFor(
      hasRecord: hasRecord,
      intakeKcal: intake,
      goalKcal: 2000,
      yesterdayHasRecord: true,
    );

    test('기록이 없으면 어제 기록 여부로 나뉜다', () {
      expect(at(0, hasRecord: false), FlameState.beforeRecord);
      expect(
        flameStateFor(
          hasRecord: false,
          intakeKcal: 0,
          goalKcal: 2000,
          yesterdayHasRecord: false,
        ),
        FlameState.missedYesterday,
      );
    });

    test('40% 경계: 800 미만은 시작, 800부터 자라는 중', () {
      expect(at(0), FlameState.started); // 0kcal 음식만 있어도 기록은 기록.
      expect(at(799.9), FlameState.started);
      expect(at(800), FlameState.growing);
      expect(at(1899.9), FlameState.growing);
    });

    test('±100 은 달성, 101 넘으면 넘음 — achievementForDate good 과 같은 기준', () {
      expect(at(1900), FlameState.reached);
      expect(at(2000), FlameState.reached);
      expect(at(2100), FlameState.reached);
      expect(at(2100.1), FlameState.over);
      expect(at(2101), FlameState.over);
    });

    test('달성 판정과 어긋나지 않는다: |I−G| ≤ 100 ⇔ 달성', () {
      for (var diff = -400.0; diff <= 400; diff += 0.5) {
        final s = at(2000 + diff);
        expect(
          s == FlameState.reached,
          diff.abs() <= 100,
          reason: 'diff $diff → $s',
        );
      }
    });

    test('목표가 아주 작아도(G=150) 경계가 꼬이지 않는다', () {
      FlameState small(double i) => flameStateFor(
        hasRecord: true,
        intakeKcal: i,
        goalKcal: 150,
        yesterdayHasRecord: true,
      );
      expect(small(40), FlameState.started);
      expect(small(50), FlameState.reached); // 60(40%) 보다 달성(50)이 먼저.
      expect(small(250), FlameState.reached);
      expect(small(251), FlameState.over);
    });
  });

  group('말풍선 문구', () {
    test('넘음은 11개, 나머지 상태는 4개, 숫자 없음', () {
      for (final state in FlameState.values) {
        final copies = flameBubbleCopies[state]!;
        expect(copies, hasLength(state == FlameState.over ? 11 : 4));
        for (final c in copies) {
          expect(RegExp(r'\d').hasMatch(c), isFalse, reason: c);
        }
      }
    });

    // 앱을 켠 뒤 그날을 처음 볼 때의 시작 후보. 그 뒤로는 홈으로 돌아올 때마다
    // 넘어간다(test/flame_bubble_rotation_test.dart).
    test('처음 보는 날의 시작 후보: 상태가 바뀐 날은 후보 1, 이어진 날 수만큼 다음 후보', () {
      final c = flameBubbleCopies[FlameState.growing]!;
      expect(flameBubbleCopyFor(FlameState.growing, 0), c[0]);
      expect(flameBubbleCopyFor(FlameState.growing, 1), c[1]);
      expect(flameBubbleCopyFor(FlameState.growing, 2), c[2]);
      expect(flameBubbleCopyFor(FlameState.growing, 3), c[3]);
      expect(flameBubbleCopyFor(FlameState.growing, 4), c[0]);
    });

    test('넘음 문구 11개는 한 묶음으로 같은 방식으로 돌아간다', () {
      const over = [
        '헐',
        '진짜 더 먹을 거야?',
        '여기까지 먹었다고?',
        '넘친 기Rock도 Rock이다',
        '배부른 불꽃도 불꽃이다',
        '어? 벌써 다 찼는데?',
        '깜짝이야, 벌써 넘었어?',
        '오늘 무슨 날이야?',
        '이 정도면 축제인데?',
        '오늘 좀 달렸구나?',
        '엥, 불꽃이 넘쳤어',
      ];
      expect(flameBubbleCopies[FlameState.over], over);
      for (var i = 0; i < 11; i++) {
        expect(flameBubbleCopyFor(FlameState.over, i), over[i]);
      }
      // 시작 후보: 상태가 바뀐 날은 "헐", 열하루 이어졌으면 다시 처음부터.
      expect(flameBubbleCopyFor(FlameState.over, 11), '헐');
    });

    test('넘음 외 상태는 후보 1이 반말, 뒤 후보는 존댓말이다', () {
      const firsts = {
        FlameState.beforeRecord: '기록해서 불 좀 붙여줘...',
        FlameState.started: '오, 불 붙었다!',
        FlameState.growing: '나 쑥쑥 크는 중이야',
        FlameState.reached: '오늘 딱 좋아, 완성!',
        FlameState.missedYesterday: '보고 싶었어, 다시 왔네?',
      };
      firsts.forEach((state, first) {
        final copies = flameBubbleCopies[state]!;
        expect(copies.first, first);
        for (final c in copies.skip(1)) {
          expect(c.endsWith('요'), isTrue, reason: c);
        }
      });
    });

    test('이어진 날 수는 전날부터 같은 상태만 센다', () {
      expect(flamePriorRunLength(FlameState.growing, const []), 0);
      expect(
        flamePriorRunLength(FlameState.growing, const [
          FlameState.started,
          FlameState.growing,
        ]),
        0,
      );
      expect(
        flamePriorRunLength(FlameState.growing, const [
          FlameState.growing,
          FlameState.growing,
          FlameState.reached,
          FlameState.growing,
        ]),
        2,
      );
    });
  });

  group('연속 기록', () {
    final today = DateTime(2026, 12, 11, 15);
    bool Function(DateTime) recorded(List<int> days) =>
        (d) => d.year == 2026 && d.month == 12 && days.contains(d.day);

    test('오늘 기록이 있으면 오늘부터 센다', () {
      expect(
        recordStreak(today: today, hasRecord: recorded([7, 8, 9, 10, 11])),
        5,
      );
    });

    test('오늘 기록이 아직 없으면 어제부터 센다(오늘이 끝나기 전엔 안 끊긴다)', () {
      expect(recordStreak(today: today, hasRecord: recorded([9, 10])), 2);
    });

    test('빈 날에서 끊긴다', () {
      expect(
        recordStreak(today: today, hasRecord: recorded([7, 9, 10, 11])),
        3,
      );
      expect(recordStreak(today: today, hasRecord: recorded([9])), 0);
    });

    test('달이 바뀌어도 이어서 센다', () {
      bool has(DateTime d) =>
          (d.month == 11 && d.day >= 29) || (d.month == 12 && d.day <= 2);
      expect(recordStreak(today: DateTime(2026, 12, 2), hasRecord: has), 4);
    });
  });

  group('주간 줄 데이터', () {
    test('일요일부터 토요일까지', () {
      final week = sundayWeekOf(DateTime(2026, 12, 11));
      expect(week.first, DateTime(2026, 12, 6));
      expect(week.last, DateTime(2026, 12, 12));
      expect(week.first.weekday, DateTime.sunday);
      expect(sundayWeekOf(DateTime(2026, 12, 6)).first, DateTime(2026, 12, 6));
    });

    test('달성→큰 불꽃, 근접→작은 불꽃, 벗어남·스냅샷 없음→불씨, 빈 날→점, 앞날→빈 원', () {
      final today = DateTime(2026, 12, 11);
      FlameMarkKind k(GoalAchievement a, bool rec, DateTime d) =>
          flameMarkKindFor(
            achievement: a,
            hasRecord: rec,
            day: d,
            today: today,
          );
      final past = DateTime(2026, 12, 9);
      expect(k(GoalAchievement.good, true, past), FlameMarkKind.big);
      expect(k(GoalAchievement.warn, true, past), FlameMarkKind.small);
      expect(k(GoalAchievement.bad, true, past), FlameMarkKind.ember);
      expect(k(GoalAchievement.none, true, past), FlameMarkKind.ember);
      expect(k(GoalAchievement.none, false, past), FlameMarkKind.empty);
      expect(k(GoalAchievement.none, false, today), FlameMarkKind.blank);
      expect(
        k(GoalAchievement.none, false, DateTime(2026, 12, 12)),
        FlameMarkKind.blank,
      );
    });
  });

  group('불꽃이 그림', () {
    test('몸통 path 는 시안 좌표 그대로(14.21~105.79 × 8~116)', () {
      final b = parseSvgPath(
        'M60 116C34.08 116 14.21 99.15 14.21 76.26C14.21 60.7 21.55 50.34 32.35 41.7'
        'C33.22 51.2 37.54 56.82 44.45 58.98C43.58 40.83 51.79 23.55 70.37 8'
        'C69.5 23.55 79.87 33.06 91.97 44.29C101.04 52.93 105.79 63.3 105.79 76.26'
        'C105.79 99.15 85.92 116 60 116Z',
      ).getBounds();
      expect(b.left, closeTo(14.21, 0.01));
      expect(b.right, closeTo(105.79, 0.01));
      expect(b.top, closeTo(8, 0.5));
      expect(b.bottom, closeTo(116, 0.01));
    });

    testWidgets('6상태 × 여러 크기를 예외 없이 그리고 비율(136:120)을 지킨다', (tester) async {
      for (final h in const [16.0, 59.4, 120.0, 300.0]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: Wrap(
                children: [
                  for (final s in FlameState.values)
                    FlameMascot(state: s, height: h),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        for (final e in find.byType(FlameMascot).evaluate()) {
          final size = tester.getSize(find.byWidget(e.widget));
          expect(size.height, closeTo(h, 0.01));
          expect(size.width / size.height, closeTo(136 / 120, 0.001));
        }
      }
    });

    testWidgets('목표 넘음 세 모양 × 여러 크기를 예외 없이 그린다', (tester) async {
      for (final h in const [16.0, 59.4, 120.0, 300.0]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: Wrap(
                children: [
                  for (final pose in FlameOverPose.values)
                    FlameMascot(
                      state: FlameState.over,
                      height: h,
                      overPose: pose,
                    ),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final painters = _mascotPainters(tester);
        expect(painters.map((p) => p.overPose), FlameOverPose.values);
        for (final e in find.byType(FlameMascot).evaluate()) {
          final size = tester.getSize(find.byWidget(e.widget));
          expect(size.width / size.height, closeTo(136 / 120, 0.001));
        }
      }
    });

    test('세 모양은 서로 다르게 그려진다', () async {
      Future<List<int>> pixels(FlameOverPose pose) async {
        final recorder = PictureRecorder();
        FlameMascotPainter(
          FlameState.over,
          overPose: pose,
        ).paint(Canvas(recorder), const Size(136, 120));
        final image = await recorder.endRecording().toImage(136, 120);
        final data = await image.toByteData();
        return data!.buffer.asUint8List();
      }

      final a = await pixels(FlameOverPose.squashed);
      final b = await pixels(FlameOverPose.tilted);
      final c = await pixels(FlameOverPose.puffed);
      expect(a, isNot(b));
      expect(b, isNot(c));
      expect(a, isNot(c));
    });

    test('기록 전 Zzz 는 기본이 흰색, 밝은 바탕용은 잉크색', () async {
      // 가운데 Z 의 윗줄 한가운데(시안 좌표 96.3, 44). 몸통 가운데(60)를 폭
      // 가운데(68)에 두므로 x 는 8 만큼 밀리고, 4배로 그려 칸 안쪽을 읽는다.
      const scale = 4;
      const x = (96 + 8) * scale + 1, y = 44 * scale;
      Future<Color> zzzColor({required bool onLightSurface}) async {
        final recorder = PictureRecorder();
        FlameMascotPainter(
          FlameState.beforeRecord,
          onLightSurface: onLightSurface,
        ).paint(Canvas(recorder), const Size(136.0 * scale, 120.0 * scale));
        final image = await recorder.endRecording().toImage(
          136 * scale,
          120 * scale,
        );
        final data = (await image.toByteData())!;
        final i = (y * image.width + x) * 4;
        return Color.fromARGB(
          data.getUint8(i + 3),
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        );
      }

      expect(await zzzColor(onLightSurface: false), AppColors.flameProp);
      expect(await zzzColor(onLightSurface: true), AppColors.flameInk);
      // 값이 바뀌면 다시 그린다.
      expect(
        FlameMascotPainter(
          FlameState.beforeRecord,
          onLightSurface: true,
        ).shouldRepaint(FlameMascotPainter(FlameState.beforeRecord)),
        isTrue,
      );
    });

    test('앱이 켜져 있는 동안 넘음 모양은 한 번만 정해진다', () {
      FlameOverPose.debugSession = null;
      addTearDown(() => FlameOverPose.debugSession = null);
      final first = FlameOverPose.session;
      for (var i = 0; i < 20; i++) {
        expect(FlameOverPose.session, first);
      }
      // 테스트에서는 모양을 정할 수 있다.
      FlameOverPose.debugSession = FlameOverPose.puffed;
      expect(FlameOverPose.session, FlameOverPose.puffed);
    });

    test('넘음 모양은 세 가지 모두 나올 수 있다', () {
      final seen = <FlameOverPose>{};
      for (var i = 0; i < 200 && seen.length < 3; i++) {
        FlameOverPose.debugSession = null;
        seen.add(FlameOverPose.session);
      }
      FlameOverPose.debugSession = null;
      expect(seen, FlameOverPose.values.toSet());
    });

    testWidgets('Flame Mark 5종 × 여러 크기', (tester) async {
      for (final size in const [14.0, 20.0, 28.0, 56.0]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final k in FlameMarkKind.values)
                  FlameMark(kind: k, size: size),
              ],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(FlameMark).first), Size.square(size));
      }
    });
  });

  group('대시보드 카드', () {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('360폭 × 글자 $scale배: 6상태 모두 넘침 없고 말풍선은 한 줄', (tester) async {
        _useNarrowView(tester);
        for (final state in FlameState.values) {
          for (final copy in flameBubbleCopies[state]!) {
            await tester.pumpWidget(
              _app(
                _screen(_card(state: state, bubble: copy)),
                textScale: scale,
              ),
            );
            expect(tester.takeException(), isNull, reason: '$state / $copy');
            final bubble = tester.renderObject<RenderParagraph>(
              find.text(copy),
            );
            // 한 줄: 줄 높이 하나만큼만 차지한다(넘치면 말줄임).
            expect(bubble.size.height, lessThan(AppFontSize.small * scale * 2));
          }
        }
        // 목표 수정 버튼 탭 영역 48.
        expect(
          tester.getSize(find.widgetWithText(TextButton, '목표 수정')).height,
          greaterThanOrEqualTo(AppSizes.minTouch),
        );
      });
    }

    testWidgets('아주 긴 말풍선 문구도 한 줄로 말줄임한다', (tester) async {
      _useNarrowView(tester);
      const long = '아주아주 긴 문구가 들어와도 말풍선은 한 줄을 넘지 않고 끝을 줄여요';
      await tester.pumpWidget(
        _app(_screen(_card(bubble: long)), textScale: 1.3),
      );
      expect(tester.takeException(), isNull);
      final p = tester.renderObject<RenderParagraph>(find.text(long));
      expect(p.didExceedMaxLines, isTrue);
      expect(p.size.height, lessThan(AppFontSize.small * 1.3 * 2));
    });

    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets('320폭 화면 × 글자 $scale배: 넘음 문구 모두 넘침 없이 한 줄', (tester) async {
        tester.view.physicalSize = const Size(960, 2340);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        for (final copy in flameBubbleCopies[FlameState.over]!) {
          await tester.pumpWidget(
            _app(
              _screen(_card(state: FlameState.over, bubble: copy)),
              textScale: scale,
            ),
          );
          expect(tester.takeException(), isNull, reason: copy);
          final bubble = tester.getRect(find.byType(FlameBubble));
          final card = tester.getRect(find.byType(FlameDashboardCard));
          expect(bubble.right, lessThanOrEqualTo(card.right), reason: copy);
          final p = tester.renderObject<RenderParagraph>(find.text(copy));
          expect(p.size.height, lessThan(AppFontSize.small * scale * 2));
        }
      });
    }

    for (final scale in const [1.0, 1.3, 2.0]) {
      for (final (name, macros) in const [
        ('보통 g', _defaultMacros),
        ('6자리 g', _bigMacros),
      ]) {
        testWidgets('320폭 화면 × 글자 $scale배 × $name: 카드 전체가 넘치지 않고 숫자가 잘리지 않는다', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(960, 2340);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            _app(_screen(_card(macros: macros)), textScale: scale),
          );
          expect(tester.takeException(), isNull);
          final card = tester.getRect(find.byType(FlameDashboardCard));
          final content = card.deflate(AppSpacing.xl);
          for (final m in macros) {
            final grams =
                '${m.grams.toStringAsFixed(0)} / '
                '${m.goalGrams.toStringAsFixed(0)}g';
            final percent = '${m.percent.toStringAsFixed(0)}%';
            for (final t in [m.label, grams, percent]) {
              final r = tester.getRect(find.text(t));
              expect(
                r.left,
                greaterThanOrEqualTo(content.left - 0.01),
                reason: t,
              );
              expect(
                r.right,
                lessThanOrEqualTo(content.right + 0.01),
                reason: t,
              );
              final p = tester.renderObject<RenderParagraph>(find.text(t));
              expect(p.didExceedMaxLines, isFalse, reason: t);
            }
            // 값 묶음은 줄이 접혀도 막대 오른쪽 끝에 붙는다.
            expect(
              tester.getRect(find.text(percent)).right,
              closeTo(content.right, 0.01),
            );
          }
        });
      }
    }

    testWidgets('폭이 넉넉하면 탄단지 라벨과 값은 지금처럼 한 줄', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_screen(_card())));
      final card = tester.getRect(find.byType(FlameDashboardCard));
      final label = tester.getRect(find.text('탄수화물'));
      final grams = tester.getRect(find.text('150 / 329g'));
      final percent = tester.getRect(find.text('46%'));
      expect(label.left, closeTo(card.left + AppSpacing.xl, 0.01));
      expect(grams.center.dy, closeTo(label.center.dy, 0.5));
      expect(percent.left - grams.right, closeTo(AppSpacing.xs, 0.01));
      expect(percent.right, closeTo(card.right - AppSpacing.xl, 0.01));
    });

    testWidgets('폭이 모자라면 탄단지 값이 다음 줄 오른쪽으로 내려간다', (tester) async {
      tester.view.physicalSize = const Size(960, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(_screen(_card(macros: _bigMacros)), textScale: 2.0),
      );
      final label = tester.getRect(find.text('탄수화물'));
      final grams = tester.getRect(find.text('123456 / 100000g'));
      expect(grams.top, greaterThanOrEqualTo(label.bottom - 0.01));
      final card = tester.getRect(find.byType(FlameDashboardCard));
      expect(
        tester.getRect(find.text('123%')).right,
        closeTo(card.right - AppSpacing.xl, 0.01),
      );
    });

    testWidgets('짧은 문구("헐")는 말풍선 가운데에 놓인다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(_screen(_card(state: FlameState.over, bubble: '헐'))),
      );
      final bubble = tester.getRect(find.byType(FlameBubble));
      // 최소 폭 때문에 글자보다 말풍선이 넓다.
      expect(bubble.width, closeTo(AppSizes.bubbleMinWidth, 0.01));
      final p = tester.renderObject<RenderParagraph>(find.text('헐'));
      final glyph = p
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 1),
          )
          .single
          .toRect()
          .shift(p.localToGlobal(Offset.zero));
      expect(glyph.center.dx, closeTo(bubble.center.dx, 0.5));
    });

    testWidgets('긴 문구는 말풍선 폭이 글자에 맞춰져 왼쪽 여백이 그대로다', (tester) async {
      _useNarrowView(tester);
      const copy = '깜짝이야, 벌써 넘었어?';
      await tester.pumpWidget(
        _app(_screen(_card(state: FlameState.over, bubble: copy))),
      );
      final bubble = tester.getRect(find.byType(FlameBubble));
      final text = tester.getRect(find.text(copy));
      expect(bubble.width, greaterThan(AppSizes.bubbleMinWidth));
      expect(text.left - bubble.left, closeTo(14, 0.01));
      expect(bubble.right - text.right, closeTo(14, 0.01));
    });

    testWidgets('넘음 모양은 다시 그리거나 카드를 빼고 넣어도 그대로다', (tester) async {
      _useNarrowView(tester);
      FlameOverPose.debugSession = null;
      addTearDown(() => FlameOverPose.debugSession = null);
      final card = _app(_screen(_card(state: FlameState.over)));
      await tester.pumpWidget(card);
      final pose = _mascotPainters(tester).single.overPose;
      expect(pose, FlameOverPose.session);
      for (var i = 0; i < 5; i++) {
        // 탭을 오가는 것처럼 카드를 화면에서 뺐다가 다시 넣는다.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _app(_screen(_card(state: FlameState.over, bubble: '헐'))),
        );
        expect(_mascotPainters(tester).single.overPose, pose);
      }
    });

    testWidgets('카드에 모양을 정해 주면 그 모양으로 그린다', (tester) async {
      _useNarrowView(tester);
      for (final pose in FlameOverPose.values) {
        await tester.pumpWidget(
          _app(_screen(_card(state: FlameState.over, overPose: pose))),
        );
        expect(tester.takeException(), isNull);
        expect(_mascotPainters(tester).single.overPose, pose);
      }
    });

    testWidgets('말풍선 꼬리는 불꽃이 상자 가운데를 가리킨다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_screen(_card())));
      final mascot = tester.getCenter(find.byType(FlameMascot));
      final bubbleLeft = tester.getTopLeft(find.byType(FlameBubble)).dx;
      final bubble = tester.widget<FlameBubble>(find.byType(FlameBubble));
      expect(bubbleLeft + bubble.tailCenterX, closeTo(mascot.dx, 0.01));
    });

    test('kcal 줄 맞춤: 칸 안에 들어가면 한 줄', () {
      expect(
        kcalFitsOneLine(intakeWidth: 95, goalWidth: 81, gap: 6, available: 188),
        isTrue,
      );
      expect(
        kcalFitsOneLine(
          intakeWidth: 114,
          goalWidth: 93,
          gap: 6,
          available: 188,
        ),
        isFalse,
      );
    });

    final roboto = _robotoBold();
    testWidgets(
      '360폭(숫자 칸 188): 5자리는 한 줄, 6자리는 목표만 아래 줄 — 먹은 칼로리 글자는 그대로',
      (tester) async {
        _useNarrowView(tester);
        final loader = FontLoader('RobotoTest')
          ..addFont(
            Future.value(ByteData.sublistView(roboto!.readAsBytesSync())),
          );
        await loader.load();

        Future<(Rect, Rect)> layout(double intake, int goal) async {
          await tester.pumpWidget(
            _app(
              _screen(_card(intake: intake, goal: goal)),
              fontFamily: 'RobotoTest',
            ),
          );
          expect(tester.takeException(), isNull);
          return (
            tester.getRect(find.text(intake.toStringAsFixed(0))),
            tester.getRect(find.text('/ $goal kcal')),
          );
        }

        final (i5, g5) = await layout(10240, 12000);
        expect(g5.top, lessThan(i5.bottom), reason: '5자리는 한 줄');
        expect(g5.left, greaterThan(i5.right));

        final (i6, g6) = await layout(100240, 120000);
        expect(
          g6.top,
          greaterThanOrEqualTo(i6.bottom - 0.5),
          reason: '6자리는 두 줄',
        );
        expect(g6.left, closeTo(i6.left, 0.5));
        // 먹은 칼로리 글자 크기는 줄이지 않는다.
        expect(i6.height, closeTo(i5.height, 0.5));
      },
      // Flutter SDK 의 Roboto 글꼴을 찾지 못하면 건너뛴다.
      skip: roboto == null,
    );
  });

  group('주간 줄', () {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('360폭 × 글자 $scale배: 7칸이 들어가고 칸마다 탭 영역 44×48 이상', (
        tester,
      ) async {
        _useNarrowView(tester);
        DateTime? tapped;
        final days = sundayWeekOf(DateTime(2026, 12, 11));
        await tester.pumpWidget(
          _app(
            _screen(
              WeekFlameStrip(
                days: days,
                today: DateTime(2026, 12, 11),
                selected: DateTime(2026, 12, 9),
                markFor: (d) => d.day < 11
                    ? FlameMarkKind.values[d.day % 4]
                    : FlameMarkKind.blank,
                streak: 5,
                onDayTap: (d) => tapped = d,
              ),
            ),
            textScale: scale,
          ),
        );
        expect(tester.takeException(), isNull);
        final cells = find.byType(InkWell);
        expect(cells, findsNWidgets(7));
        for (final e in cells.evaluate()) {
          final r = tester.getRect(find.byWidget(e.widget));
          expect(r.width, greaterThanOrEqualTo(AppSizes.minTouchCompact));
          expect(r.height, greaterThanOrEqualTo(AppSizes.minTouch));
          expect(
            r.right,
            lessThanOrEqualTo(360 - AppSpacing.screenHorizontal + 0.01),
          );
        }
        expect(find.text('연속 5일'), findsOneWidget);
        expect(find.text('이번 주'), findsOneWidget);
        await tester.tap(find.text('토'));
        expect(tapped, DateTime(2026, 12, 12));
        // 보고 있는 날(수)은 선택 상태로 읽힌다.
        final wed = tester.getSemantics(
          find.bySemanticsLabel(RegExp('12월 9일')),
        );
        expect(wed.flagsCollection.isSelected, Tristate.isTrue);
      });
    }

    testWidgets('연속 0일이면 오른쪽을 비우고, 다른 주는 날짜 범위를 보여준다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          _screen(
            WeekFlameStrip(
              days: sundayWeekOf(DateTime(2026, 11, 20)),
              today: DateTime(2026, 12, 11),
              selected: DateTime(2026, 11, 20),
              markFor: (_) => FlameMarkKind.empty,
              streak: 0,
              onDayTap: (_) {},
            ),
          ),
        ),
      );
      expect(find.textContaining('연속'), findsNothing);
      expect(find.text('11.15 – 11.21'), findsOneWidget);
    });
  });

  group('목표 수정', () {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('360폭 × 글자 $scale배: 넘침 없고 g을 바꾸면 총 칼로리가 바뀐다', (tester) async {
        _useNarrowView(tester);
        GoalEditResult? saved;
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async => saved = await Navigator.push(
                      context,
                      MaterialPageRoute<GoalEditResult>(
                        builder: (_) => const GoalEditScreen(
                          initial: GoalData(carb: 329, protein: 198, fat: 73),
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
            textScale: scale,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('2765'), findsOneWidget);
        expect(find.byType(AppTextField), findsNWidgets(3));
        expect(find.text('1g당 9kcal'), findsOneWidget);
        // 흰 면 위 탄수화물 색은 그래픽에만: 글자색으로 쓰인 곳이 없다.
        for (final t in tester.widgetList<Text>(find.byType(Text))) {
          expect(t.style?.color, isNot(AppColors.macroCarbOnLight));
        }

        await tester.enterText(find.byType(TextField).at(2), '100');
        await tester.pump();
        expect(find.text('3008'), findsOneWidget); // 329*4 + 198*4 + 100*9

        await tester.ensureVisible(find.text('저장'));
        await tester.tap(find.text('저장'));
        await tester.pumpAndSettle();
        expect(saved?.goals.fat, 100);
        expect(saved?.macrosEdited, isTrue);
        expect(saved?.goalDateChanged, isFalse);
      });
    }
  });
}
