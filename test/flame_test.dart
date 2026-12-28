import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PictureRecorder, Tristate;

import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_dashboard.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/number_text.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/foundation.dart' show listEquals;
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
  FlameCardReveal? reveal,
}) => FlameDashboardCard(
  reveal: reveal,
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

    // 앱을 켠 뒤 그날을 처음 볼 때의 시작 후보. 그 뒤로는 다른 탭에서 홈 탭으로
    // 돌아올 때마다 넘어간다(test/flame_bubble_rotation_test.dart).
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
        '넘친 기록도 록이다',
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

    test('문구는 모든 상태에서 모두 반말이다', () {
      const firsts = {
        FlameState.beforeRecord: '기록해서 불 좀 붙여줘...',
        FlameState.started: '오, 불 붙었다!',
        FlameState.growing: '나 쑥쑥 크는 중이야',
        FlameState.reached: '오늘 딱 좋아, 완성!',
        FlameState.missedYesterday: '보고 싶었어, 다시 왔네?',
      };
      firsts.forEach((state, first) {
        expect(flameBubbleCopies[state]!.first, first);
      });
      // 문장 끝마다 본다("불이 붙었어요! 천천히 채워가자"처럼 섞인 것도 잡는다).
      final polite = RegExp(r'(요|니다)(?=[.,!?…~]|$)');
      for (final copies in flameBubbleCopies.values) {
        for (final c in copies) {
          expect(polite.hasMatch(c), isFalse, reason: c);
        }
      }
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
      // 큰 Z 의 윗줄 한가운데(시안 좌표 118, 21). 몸통 가운데(60)를 폭
      // 가운데(68)에 두므로 x 는 8 만큼 밀리고, 4배로 그려 칸 안쪽을 읽는다.
      const scale = 4;
      const x = (118 + 8) * scale, y = 21 * scale;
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

  group('불꽃이 전환(기록 직후 연출)', () {
    FlameMascotLook look(FlameState s, FlameOverPose pose) =>
        FlameMascotLook.of(s, overPose: pose);

    FlameMascotMorph morph(
      FlameState a,
      FlameState b,
      FlameOverPose pose, {
      FlameMascotMotion motion = FlameMascotMotion.grow,
    }) => FlameMascotMorph(
      from: look(a, pose),
      to: look(b, pose),
      // 상태가 그대로면 대시보드처럼 꿀꺽으로 둔다.
      motion: a == b ? FlameMascotMotion.gulp : motion,
    );

    Future<Uint8List> pixels(CustomPainter painter, Size size) async {
      final recorder = PictureRecorder();
      painter.paint(Canvas(recorder), size);
      final image = await recorder.endRecording().toImage(
        size.width.ceil(),
        size.height.ceil(),
      );
      final data = await image.toByteData();
      return data!.buffer.asUint8List();
    }

    test('모든 상태 쌍 × 넘음 세 모양 × 세 움직임을 진행 0~1 내내 예외 없이 그린다', () {
      for (final pose in FlameOverPose.values) {
        for (final motion in FlameMascotMotion.values) {
          for (final a in FlameState.values) {
            for (final b in FlameState.values) {
              final m = FlameMascotMorph(
                from: look(a, pose),
                to: look(b, pose),
                motion: motion,
              );
              for (var i = 0; i <= 40; i++) {
                final t = i / 40;
                for (final size in const [Size(136, 120), Size(18, 16)]) {
                  FlameMascotLookPainter(
                    m.lookAt(t),
                  ).paint(Canvas(PictureRecorder()), size);
                  FlameSparksPainter(
                    m.sparksAt(t),
                  ).paint(Canvas(PictureRecorder()), size);
                }
              }
            }
          }
        }
      }
    });

    test('성냥은 쥔 손과 함께 나타난다: 새 얼굴이 뜨기 전에는 없다', () {
      final m = morph(
        FlameState.beforeRecord,
        FlameState.started,
        FlameOverPose.tilted,
      );
      double matchAt(Duration d) =>
          m.lookAt(d.inMicroseconds / m.duration.inMicroseconds).match;
      expect(matchAt(AppMotion.mascotFaceFade * 0.45), 0);
      expect(matchAt(AppMotion.mascotFaceFade), inExclusiveRange(0, 1));
      expect(m.lookAt(1).match, 1);
    });

    testWidgets('상태 쌍 × 세 모양 × 진행 0·¼·½·¾·1 × 여러 크기: 위젯으로도 예외 없이, 비율 그대로', (
      tester,
    ) async {
      for (final pose in FlameOverPose.values) {
        for (final h in const [16.0, 59.4, 120.0]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: Wrap(
                  children: [
                    for (final a in FlameState.values)
                      for (final b in FlameState.values)
                        for (final p in const [0.0, 0.25, 0.5, 0.75, 1.0])
                          FlameMascotMorphView(
                            morph: morph(a, b, pose),
                            progress: p,
                            height: h,
                          ),
                  ],
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          final size = tester.getSize(find.byType(FlameMascotMorphView).first);
          expect(size.height, closeTo(h, 0.01));
          expect(size.width / size.height, closeTo(136 / 120, 0.001));
        }
      }
    });

    testWidgets('진행 0 은 이전 정지 그림, 다 닿으면 새 정지 그림 그대로', (tester) async {
      for (final pose in FlameOverPose.values) {
        for (final a in FlameState.values) {
          for (final b in FlameState.values) {
            for (final (p, expected) in [(0.0, a), (1.0, b)]) {
              await tester.pumpWidget(
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Center(
                    child: FlameMascotMorphView(
                      morph: morph(a, b, pose),
                      progress: p,
                      height: 59.4,
                    ),
                  ),
                ),
              );
              final paint = tester.widget<CustomPaint>(
                find.descendant(
                  of: find.byType(FlameMascotMorphView),
                  matching: find.byType(CustomPaint),
                ),
              );
              final painter = paint.painter! as FlameMascotPainter;
              expect(painter.state, expected, reason: '$a → $b, $p');
              if (expected == FlameState.over) {
                expect(painter.overPose, pose);
              }
              expect(paint.foregroundPainter, isNull);
            }
          }
        }
      }
    });

    test('정지 장면을 보간 그림으로 그려도 정지 그림과 같은 픽셀', () async {
      for (final pose in FlameOverPose.values) {
        for (final s in FlameState.values) {
          for (final size in const [Size(136, 120), Size(272, 240)]) {
            final still = await pixels(
              FlameMascotPainter(s, overPose: pose),
              size,
            );
            final looked = await pixels(
              FlameMascotLookPainter(look(s, pose)),
              size,
            );
            expect(looked, still, reason: '$s / $pose / $size');
          }
        }
      }
    });

    test('시작 직후와 끝 직전은 정지 그림과 거의 같다(튀지 않는다)', () async {
      const size = Size(136, 120);
      for (final pose in FlameOverPose.values) {
        for (final a in FlameState.values) {
          for (final b in FlameState.values) {
            final m = morph(a, b, pose);
            final settle =
                m.settledAt.inMicroseconds / m.duration.inMicroseconds;
            for (final (t, s) in [(0.002, a), (settle - 0.002, b)]) {
              final moving = await pixels(
                FlameMascotLookPainter(m.lookAt(t)),
                size,
              );
              final still = await pixels(
                FlameMascotPainter(s, overPose: pose),
                size,
              );
              var differ = 0;
              for (var i = 0; i < still.length; i += 4) {
                var d = 0;
                for (var c = 0; c < 4; c++) {
                  d = math.max(d, (moving[i + c] - still[i + c]).abs());
                }
                if (d > 64) differ++;
              }
              // 136×120 중 1% 미만만 눈에 띄게 다르다.
              expect(
                differ,
                lessThan(136 * 120 ~/ 100),
                reason: '$a → $b / $pose / t=$t',
              );
            }
          }
        }
      }
    });

    group('불티', () {
      // 깃발 꽂힘 850, 불티 550, 전체 1400.
      double progressFor(double sparks) => (850 + 550 * sparks) / 1400;

      test('달성이 되는 전체 연출만 불티가 있다', () {
        for (final pose in FlameOverPose.values) {
          for (final a in FlameState.values) {
            for (final b in FlameState.values) {
              for (final motion in FlameMascotMotion.values) {
                final m = FlameMascotMorph(
                  from: look(a, pose),
                  to: look(b, pose),
                  motion: motion,
                );
                final expected =
                    motion == FlameMascotMotion.grow &&
                    a != FlameState.reached &&
                    b == FlameState.reached;
                expect(m.sparks, expected, reason: '$a → $b / $motion');
                if (!expected) {
                  for (var i = 0; i <= 20; i++) {
                    expect(m.sparksAt(i / 20), 0);
                  }
                }
              }
            }
          }
        }
      });

      test('불티가 끝나는 때까지가 전환 길이다', () {
        final m = morph(
          FlameState.growing,
          FlameState.reached,
          FlameOverPose.tilted,
        );
        expect(m.settledAt, const Duration(milliseconds: 850));
        expect(m.duration, const Duration(milliseconds: 1400));
        expect(m.sparksAt(progressFor(0)), closeTo(0, 1e-9));
        expect(m.sparksAt(progressFor(0.5)), closeTo(0.5, 1e-9));
        expect(m.sparksAt(1), 1);
      });

      testWidgets('불티 0.1·0.5·0.9 를 예외 없이 그리고, 끝나면 불티 없는 정지 그림', (
        tester,
      ) async {
        for (final from in [
          FlameState.beforeRecord,
          FlameState.missedYesterday,
          FlameState.started,
          FlameState.growing,
          FlameState.over,
        ]) {
          final m = morph(from, FlameState.reached, FlameOverPose.tilted);
          for (final s in const [0.1, 0.5, 0.9]) {
            for (final h in const [16.0, 59.4, 120.0]) {
              await tester.pumpWidget(
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Center(
                    child: FlameMascotMorphView(
                      morph: m,
                      progress: progressFor(s),
                      height: h,
                    ),
                  ),
                ),
              );
              expect(tester.takeException(), isNull);
              final paint = tester.widget<CustomPaint>(
                find.descendant(
                  of: find.byType(FlameMascotMorphView),
                  matching: find.byType(CustomPaint),
                ),
              );
              // 불꽃이는 이미 달성 정지 그림이고, 불티만 위에 얹힌다.
              expect(
                (paint.painter! as FlameMascotPainter).state,
                FlameState.reached,
              );
              final sparks = paint.foregroundPainter! as FlameSparksPainter;
              expect(sparks.progress, closeTo(s, 1e-9));
              expect(
                tester.getSize(find.byType(FlameMascotMorphView)).height,
                closeTo(h, 0.01),
              );
            }
          }
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: FlameMascotMorphView(
                  morph: m,
                  progress: 1,
                  height: 59.4,
                ),
              ),
            ),
          );
          final paint = tester.widget<CustomPaint>(
            find.descendant(
              of: find.byType(FlameMascotMorphView),
              matching: find.byType(CustomPaint),
            ),
          );
          expect(paint.foregroundPainter, isNull);
          expect(
            (paint.painter! as FlameMascotPainter).state,
            FlameState.reached,
          );
        }
      });

      test('불티는 상자 위로 넘쳐 그리고, 시작·끝에는 아무것도 그리지 않는다', () async {
        // 상자(136×120) 위에 120 여백을 두고 그려, 상자 밖에 칠해진 곳을 센다.
        Future<(int above, int total)> painted(double p) async {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder)..translate(0, 120);
          FlameSparksPainter(p).paint(canvas, const Size(136, 120));
          final image = await recorder.endRecording().toImage(136, 240);
          final data = (await image.toByteData())!.buffer.asUint8List();
          var above = 0;
          var total = 0;
          for (var i = 3; i < data.length; i += 4) {
            if (data[i] == 0) continue;
            total++;
            if ((i ~/ 4) ~/ 136 < 120) above++;
          }
          return (above, total);
        }

        expect(await painted(0), (0, 0));
        expect(await painted(1), (0, 0));
        for (final p in const [0.1, 0.5, 0.9]) {
          final (above, total) = await painted(p);
          expect(total, greaterThan(0), reason: '$p');
          if (p >= 0.5) expect(above, greaterThan(0), reason: '$p');
        }
      });
    });

    testWidgets('주간 칸 표시 전환 5×5 × 진행값(넘침 포함)을 예외 없이, 크기 그대로', (tester) async {
      for (final pop in const [true, false]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: Wrap(
                children: [
                  for (final from in FlameMarkKind.values)
                    for (final to in FlameMarkKind.values)
                      for (final p in const [0.0, 0.3, 0.5, 0.8, 1.0])
                        FlameMarkRing(
                          kind: to,
                          isToday: true,
                          from: from,
                          progress: p,
                          pop: pop,
                        ),
                  for (final from in FlameMarkKind.values)
                    for (final to in FlameMarkKind.values)
                      // 넘쳤다 돌아오는 곡선의 1 넘는 값.
                      FlameMark(kind: to, from: from, progress: 1.1),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        for (final e in find.byType(FlameMarkRing).evaluate()) {
          expect(
            tester.getSize(find.byWidget(e.widget)),
            const Size.square(AppSizes.flameMarkRing),
          );
        }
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

    test('먹은 칼로리 숫자를 카드 가운데에 두고, 목표가 넘칠 때만 당긴다', () {
      // 카드 안쪽 폭 314 = 왼쪽 것 84 + 칸 230. 가운데는 157.
      double inset(double number, double line) => kcalNumberCenterInset(
        numberWidth: number,
        lineWidth: line,
        available: 230,
        leading: 84,
      );
      expect(84 + inset(94, 178) + 94 / 2, closeTo(157, 0.01));
      // 가운데에 두면 목표가 오른쪽 끝을 넘는 경우: 줄 끝이 칸 끝에 닿는다.
      expect(inset(94, 212), closeTo(18, 0.01));
      // 숫자가 길어 가운데에 두면 불꽃이 상자와 겹치는 경우.
      expect(inset(160, 220), 0);
      // 칸보다 긴 글자도 음수가 되지 않는다.
      expect(inset(160, 240), 0);
    });

    final roboto = _robotoBold();
    testWidgets(
      '360폭(숫자 칸 188): 쉼표가 든 4자리는 한 줄, 5자리부터는 목표만 아래 줄 — 먹은 칼로리 글자는 그대로',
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
            tester.getRect(find.text(kcalNumber(intake))),
            tester.getRect(find.text('/ ${kcalNumber(goal)} kcal')),
          );
        }

        // 하루 먹은 양·목표는 4자리까지가 보통이다("9,240 / 9,999 kcal").
        final (i5, g5) = await layout(9240, 9999);
        expect(g5.top, lessThan(i5.bottom), reason: '4자리는 한 줄');
        expect(g5.left, greaterThan(i5.right));

        final (i6, g6) = await layout(10240, 12000);
        expect(
          g6.top,
          greaterThanOrEqualTo(i6.bottom - 0.5),
          reason: '5자리는 두 줄',
        );
        expect(g6.center.dx, closeTo(i6.center.dx, 0.5));
        // 먹은 칼로리 글자 크기는 줄이지 않는다.
        expect(i6.height, closeTo(i5.height, 0.5));
      },
      // Flutter SDK 의 Roboto 글꼴을 찾지 못하면 건너뛴다.
      skip: roboto == null,
    );

    group('먹은 칼로리 숫자 가운데', () {
      // 카드 가운데에서 숫자 가운데까지의 거리, 숫자, "/ 목표 kcal", 카드 안쪽.
      Future<({double offset, Rect number, Rect goal, Rect inner})> layout(
        WidgetTester tester,
        double intake, {
        double width = 402,
        double textScale = 1,
        double? from,
        double t = 0,
      }) async {
        tester.view.physicalSize = Size(width * 3, 2622);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final loader = FontLoader('RobotoTest')
          ..addFont(
            Future.value(ByteData.sublistView(roboto!.readAsBytesSync())),
          );
        await loader.load();
        await tester.pumpWidget(
          _app(
            _screen(
              _card(
                intake: intake,
                goal: 2100,
                reveal: from == null
                    ? null
                    : FlameCardReveal(
                        fromIntakeKcal: from,
                        kcalProgress: t,
                        fromMacroGrams: const [0, 0, 0],
                        macroProgress: const [1, 1, 1],
                      ),
              ),
            ),
            textScale: textScale,
            fontFamily: 'RobotoTest',
          ),
        );
        expect(tester.takeException(), isNull);
        final number = tester.getRect(
          find
              .descendant(
                of: find.byType(KcalLine),
                matching: find.byType(Text),
              )
              .first,
        );
        final card = tester.getRect(find.byType(FlameDashboardCard));
        return (
          offset: number.center.dx - card.center.dx,
          number: number,
          goal: tester.getRect(find.text('/ 2,100 kcal')),
          inner: card.deflate(AppSpacing.xl),
        );
      }

      testWidgets('402폭: 자릿수가 달라도 카드 가운데에 있다', (tester) async {
        for (final intake in const [0.0, 85.0, 850.0, 1840.0, 12840.0]) {
          final r = await layout(tester, intake);
          expect(r.offset, closeTo(0, 0.5), reason: '$intake');
          expect(r.goal.left, greaterThan(r.number.right), reason: '한 줄');
        }
      }, skip: roboto == null);

      testWidgets('목표가 오른쪽 끝을 넘으면 카드 안쪽 끝까지만 당긴다', (tester) async {
        final r = await layout(tester, 10240, textScale: 1.25);
        expect(r.goal.left, greaterThan(r.number.right), reason: '한 줄');
        expect(r.offset, lessThan(-1));
        expect(r.goal.right, closeTo(r.inner.right, 0.5));
      }, skip: roboto == null);

      testWidgets('두 줄이면 숫자는 카드 가운데, 목표는 그 아래 가운데', (tester) async {
        final r = await layout(tester, 1840, width: 375, textScale: 1.25);
        expect(r.goal.top, greaterThanOrEqualTo(r.number.bottom - 0.5));
        expect(r.offset, closeTo(0, 0.5));
        expect(r.goal.center.dx, closeTo(r.number.center.dx, 0.5));
      }, skip: roboto == null);

      testWidgets('세는 중에도, 한 줄과 두 줄이 바뀌어도 가운데에 있다', (tester) async {
        // 402폭은 줄곧 한 줄, 375폭·1.25배는 850만 한 줄이고 1,840은 두 줄이다.
        for (final (width, scale) in const [(402.0, 1.0), (375.0, 1.25)]) {
          for (final (from, to) in const [(850.0, 1840.0), (1840.0, 850.0)]) {
            final reason = '$width폭 $scale배 $from→$to';
            for (final still in [from, to]) {
              final r = await layout(
                tester,
                still,
                width: width,
                textScale: scale,
              );
              expect(r.offset, closeTo(0, 0.5), reason: '$reason 멈춤');
            }
            for (final t in const [0.0, 0.1, 0.3, 0.6, 0.99, 1.0]) {
              final r = await layout(
                tester,
                to,
                width: width,
                textScale: scale,
                from: from,
                t: t,
              );
              expect(r.offset, closeTo(0, 0.5), reason: '$reason $t');
            }
          }
        }
        // 줄이 바뀌지 않으면 목표도 멈춘 화면의 자리에서 출발한다.
        final still = await layout(tester, 850);
        final start = await layout(tester, 1840, from: 850);
        expect(start.goal.left, closeTo(still.goal.left, 0.5));
      }, skip: roboto == null);
    });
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

    testWidgets('오늘은 링, 보고 있는 날은 요일 알약으로 따로 보인다', (tester) async {
      _useNarrowView(tester);
      Future<void> pump(DateTime selected) => tester.pumpWidget(
        _app(
          _screen(
            WeekFlameStrip(
              days: sundayWeekOf(DateTime(2026, 12, 11)),
              today: DateTime(2026, 12, 11),
              selected: selected,
              markFor: (_) => FlameMarkKind.empty,
              streak: 0,
              onDayTap: (_) {},
            ),
          ),
        ),
      );
      // 남색 알약 안에 든 요일.
      final pill = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).color == AppColors.brandPrimary,
      );
      Finder picked(String day) =>
          find.descendant(of: pill, matching: find.text(day));
      List<bool> rings() => [
        for (final e in find.byType(FlameMarkRing).evaluate())
          (e.widget as FlameMarkRing).isToday,
      ];

      // 오늘(금)에서 수요일로 옮겨 가면 링은 금, 알약은 수에 따로 있다.
      await pump(DateTime(2026, 12, 9));
      expect(rings(), [false, false, false, false, false, true, false]);
      expect(pill, findsOneWidget);
      expect(picked('수'), findsOneWidget);
      final height = tester.getSize(find.byType(WeekFlameStrip)).height;

      // 오늘을 보면 같은 칸에 알약과 링이 있고, 줄 높이는 그대로다.
      await pump(DateTime(2026, 12, 11));
      expect(rings(), [false, false, false, false, false, true, false]);
      expect(pill, findsOneWidget);
      expect(picked('금'), findsOneWidget);
      expect(tester.getSize(find.byType(WeekFlameStrip)).height, height);
    });

    for (final scale in const [1.0, 1.25]) {
      testWidgets('글자 $scale배: 고른 날 요일만 남색 알약이고, 표시는 옆 칸과 나란하다', (tester) async {
        _useNarrowView(tester);
        for (final selected in [9, 11]) {
          await tester.pumpWidget(
            _app(
              _screen(
                WeekFlameStrip(
                  days: sundayWeekOf(DateTime(2026, 12, 11)),
                  today: DateTime(2026, 12, 11),
                  selected: DateTime(2026, 12, selected),
                  markFor: (_) => FlameMarkKind.empty,
                  streak: 0,
                  onDayTap: (_) {},
                ),
              ),
              textScale: scale,
            ),
          );
          for (final (i, day) in '일월화수목금토'.split('').indexed) {
            final picked = i + 6 == selected;
            final pill = tester.widget<Container>(
              find
                  .ancestor(of: find.text(day), matching: find.byType(Container))
                  .first,
            );
            expect(
              (pill.decoration! as BoxDecoration).color,
              picked ? AppColors.brandPrimary : Colors.transparent,
              reason: day,
            );
            expect(
              tester.widget<Text>(find.text(day)).style!.color,
              picked
                  ? AppColors.textOnDark
                  // 11일(금)은 오늘이다.
                  : day == '금'
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
              reason: day,
            );
          }
          final tops = {
            for (final e in find.byType(FlameMarkRing).evaluate())
              tester.getTopLeft(find.byWidget(e.widget)).dy,
          };
          expect(tops, hasLength(1));
        }
      });
    }

    testWidgets('요일 칸을 누르고 있어도 물결·눌림 면이 없고, 떼면 그 날로 간다', (tester) async {
      _useNarrowView(tester);
      DateTime? tapped;
      await tester.pumpWidget(
        _app(
          _screen(
            WeekFlameStrip(
              days: sundayWeekOf(DateTime(2026, 12, 11)),
              today: DateTime(2026, 12, 11),
              selected: DateTime(2026, 12, 11),
              markFor: (_) => FlameMarkKind.empty,
              streak: 0,
              onDayTap: (d) => tapped = d,
            ),
          ),
        ),
      );
      Future<List<int>> pixels() async {
        final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
        final bytes = await tester.runAsync(() async {
          final image = await layer.toImage(
            Offset.zero & tester.view.physicalSize,
          );
          return image.toByteData();
        });
        return bytes!.buffer.asUint8List();
      }

      final before = await pixels();
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('수')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 100));
      expect(listEquals(await pixels(), before), isTrue);
      await gesture.up();
      await tester.pump();
      expect(tapped, DateTime(2026, 12, 9));
    });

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
        expect(find.text('2,765 kcal'), findsOneWidget);
        expect(find.byType(AppInlineTextField), findsNWidgets(3));
        expect(find.text('657 kcal'), findsOneWidget); // 지방 73g * 9
        // 흰 면 위 탄수화물 색은 그래픽에만: 글자색으로 쓰인 곳이 없다.
        for (final t in tester.widgetList<Text>(find.byType(Text))) {
          expect(t.style?.color, isNot(AppColors.macroCarbOnLight));
        }

        await tester.enterText(find.byType(TextField).at(2), '100');
        await tester.pump();
        expect(find.text('3,008 kcal'), findsOneWidget); // 329*4 + 198*4 + 100*9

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
