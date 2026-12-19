import 'dart:async';

import 'package:cal_cal_app/calorie_dashboard.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_dashboard.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/notification_permission.dart';
import 'package:cal_cal_app/number_text.dart';
import 'package:cal_cal_app/record_reveal.dart';
import 'package:cal_cal_app/reminder_permission_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 기록 직후 연출: 언제 움직이는지, 시간표, 햅틱·낭독, 끝 그림, 넘침.

final _today = DateTime(2026, 12, 13);

const _labels = ['탄수화물', '단백질', '지방'];
const _colors = [
  AppColors.macroCarbOnDark,
  AppColors.macroProteinOnDark,
  AppColors.macroFatOnDark,
];

/// 목표 2000 기준: 800 미만 시작, 1900 미만 자라는 중, 2100 이하 달성, 그 위 넘음.
RecordRevealValues _v({
  double intake = 0,
  int goal = 2000,
  DateTime? day,
  String header = '오늘 먹은 칼로리',
  List<double>? grams,
  List<double> goalGrams = const [250, 100, 60],
  bool yesterdayHasRecord = true,
}) {
  final hasRecord = intake > 0;
  final state = flameStateFor(
    hasRecord: hasRecord,
    intakeKcal: intake,
    goalKcal: goal.toDouble(),
    yesterdayHasRecord: yesterdayHasRecord,
  );
  final g = grams ?? [intake * 0.5 / 4, intake * 0.2 / 4, intake * 0.3 / 9];
  return RecordRevealValues(
    day: day ?? _today,
    headerLabel: header,
    intakeKcal: intake,
    goalKcal: goal,
    macros: [
      for (var i = 0; i < 3; i++)
        MacroProgress(
          label: _labels[i],
          grams: g[i],
          goalGrams: goalGrams[i],
          color: _colors[i],
        ),
    ],
    state: state,
    bubbleText: flameBubbleCopyFor(state, 0),
    weekMark: switch (state) {
      FlameState.reached => FlameMarkKind.big,
      FlameState.beforeRecord ||
      FlameState.missedYesterday => FlameMarkKind.blank,
      _ => FlameMarkKind.ember,
    },
    hasRecord: hasRecord,
  );
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// 대시보드처럼 주간 줄과 카드를 연출 하나로 감싼다. [visible]이 false 면
/// 다른 탭에 있는 것처럼 [TickerMode]를 끈다.
Widget _app(
  RecordRevealController controller,
  RecordRevealValues values, {
  bool visible = true,
  double textScale = 1,
  bool disableAnimations = false,
  bool supportsAnnounce = true,
}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: disableAnimations,
      supportsAnnounce: supportsAnnounce,
    ),
    child: child!,
  ),
  home: TickerMode(
    enabled: visible,
    child: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
          vertical: AppSpacing.lg,
        ),
        child: RecordRevealHost(
          controller: controller,
          values: values,
          overPose: FlameOverPose.tilted,
          builder: (context, frame) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WeekFlameStrip(
                days: sundayWeekOf(values.day),
                today: _today,
                selected: values.day,
                markFor: (d) => _sameDay(d, values.day)
                    ? values.weekMark
                    : FlameMarkKind.blank,
                streak: 0,
                onDayTap: (_) {},
                markTransition: frame.weekMark,
              ),
              const SizedBox(height: AppSpacing.sm),
              FlameDashboardCard(
                headerLabel: values.headerLabel,
                state: values.state,
                bubbleText: values.bubbleText,
                intakeKcal: values.intakeKcal,
                goalKcal: values.goalKcal,
                macros: values.macros,
                overPose: FlameOverPose.tilted,
                onEditGoal: () {},
                reveal: frame.card,
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

Finder _intakeFinder({bool skipOffstage = true}) => find.descendant(
  of: find.byType(KcalLine, skipOffstage: skipOffstage),
  matching: find.byType(Text, skipOffstage: skipOffstage),
  skipOffstage: skipOffstage,
);

/// 큰 숫자 칸의 글자(먹은 칼로리).
Text _intakeText(WidgetTester tester, {bool skipOffstage = true}) =>
    tester.widget<Text>(_intakeFinder(skipOffstage: skipOffstage).first);

double _intake(WidgetTester tester, {bool skipOffstage = true}) =>
    double.parse(
      _intakeText(tester, skipOffstage: skipOffstage).data!.replaceAll(',', ''),
    );

FlameCardReveal? _cardReveal(WidgetTester tester) =>
    tester.widget<FlameDashboardCard>(find.byType(FlameDashboardCard)).reveal;

FlameMarkTransition? _weekTransition(WidgetTester tester) =>
    tester.widget<WeekFlameStrip>(find.byType(WeekFlameStrip)).markTransition;

Iterable<FlameSparksPainter> _sparks(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.foregroundPainter)
    .whereType<FlameSparksPainter>();

/// 연출이 다 끝나 정지 그림과 같은지: 카드·주간 줄에 연출 값이 없고, 불꽃이는
/// 정지 그림이고, 남은 프레임·티커가 없다.
void _expectStill(WidgetTester tester, RecordRevealValues v) {
  expect(_cardReveal(tester), isNull);
  expect(_weekTransition(tester), isNull);
  expect(find.byType(FlameMascotMorphView), findsNothing);
  final mascot = tester.widget<FlameMascot>(find.byType(FlameMascot));
  expect(mascot.state, v.state);
  expect(_intakeText(tester).data, kcalNumber(v.intakeKcal));
  expect(find.text(v.bubbleText), findsOneWidget);
  expect(tester.binding.transientCallbackCount, 0);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

/// 햅틱 호출(`HapticFeedback.vibrate`의 종류)을 모은다.
List<String> _recordHaptics(WidgetTester tester) {
  final log = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      log.add(call.arguments as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return log;
}

/// 읽기 도구 알림(announce) 문구를 모은다.
List<String> _recordAnnouncements(WidgetTester tester) {
  final log = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockDecodedMessageHandler<dynamic>(
    SystemChannels.accessibility,
    (message) async {
      final map = message as Map<Object?, Object?>;
      if (map['type'] == 'announce') {
        log.add((map['data']! as Map<Object?, Object?>)['message']! as String);
      }
      return null;
    },
  );
  addTearDown(
    () => messenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      null,
    ),
  );
  return log;
}

const _ms = Duration(milliseconds: 1);

/// [from]을 그린 뒤 기록해 [to]로 바꾼다. 홈이 보이면 이 프레임에 연출이
/// 시작된다(시점 0).
Future<RecordRevealController> _record(
  WidgetTester tester,
  RecordRevealValues from,
  RecordRevealValues to, {
  bool visible = true,
  double textScale = 1,
  bool disableAnimations = false,
}) async {
  final controller = RecordRevealController();
  await tester.pumpWidget(
    _app(
      controller,
      from,
      visible: visible,
      textScale: textScale,
      disableAnimations: disableAnimations,
    ),
  );
  controller.arm();
  await tester.pumpWidget(
    _app(
      controller,
      to,
      visible: visible,
      textScale: textScale,
      disableAnimations: disableAnimations,
    ),
  );
  return controller;
}

void main() {
  setUp(() => FlameOverPose.debugSession = FlameOverPose.tilted);
  tearDown(() => FlameOverPose.debugSession = null);

  group('시간표', () {
    testWidgets('지연 300 동안은 이전 값, 그 뒤 세는 중간 값, 끝나면 정지 그림과 같다', (tester) async {
      _recordHaptics(tester);
      final from = _v(intake: 900);
      final to = _v(intake: 1200);
      await _record(tester, from, to);

      await tester.pump(const Duration(milliseconds: 250));
      expect(_intake(tester), 900);
      // 읽기 도구는 처음부터 끝 값을 읽는다.
      expect(_intakeText(tester).semanticsLabel, '1,200');

      await tester.pump(const Duration(milliseconds: 400)); // 650: 세는 중
      final mid = _intake(tester);
      expect(mid, greaterThan(900));
      expect(mid, lessThan(1200));
      expect(_intakeText(tester).semanticsLabel, '1,200');

      // 탄·단·지는 60 간격으로 시작해, 지방(420 시작)은 탄수화물보다 덜 왔다.
      final reveal = _cardReveal(tester)!;
      expect(reveal.macroProgress[0], greaterThan(reveal.macroProgress[2]));

      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      _expectStill(tester, to);
    });

    testWidgets('큰 숫자는 멈춰 있을 때도 고정폭 숫자다', (tester) async {
      await tester.pumpWidget(_app(RecordRevealController(), _v(intake: 1111)));
      final features = _intakeText(tester).style!.fontFeatures!;
      expect(features, contains(const FontFeature.tabularFigures()));
    });

    testWidgets('달성이 되면: 몸이 큰 뒤 깃발, 꽂히는 1400 에 주간 칸 팝, 1950 에 끝', (
      tester,
    ) async {
      _recordHaptics(tester);
      final to = _v(intake: 1950);
      await _record(tester, _v(intake: 1200), to);

      await tester.pump(const Duration(milliseconds: 1100)); // 몸 바뀌는 중
      expect(find.byType(FlameMascotMorphView), findsOneWidget);
      expect(_weekTransition(tester)!.progress, 0);
      expect(_weekTransition(tester)!.pop, isTrue);

      await tester.pump(const Duration(milliseconds: 450)); // 1550
      expect(_weekTransition(tester)!.progress, greaterThan(0));
      // 말풍선은 1150 에 바뀌기 시작해 1400 에 다 바뀌었다.
      expect(find.text(to.bubbleText), findsOneWidget);
      expect(
        find.text(flameBubbleCopyFor(FlameState.growing, 0)),
        findsNothing,
      );

      await tester.pump(const Duration(milliseconds: 399)); // 1949
      expect(_cardReveal(tester), isNotNull);
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pump();
      _expectStill(tester, to);
    });

    testWidgets('줄면 조용한 연출: 지연 없이 400 에 한꺼번에, 주간 칸 팝 없음', (tester) async {
      final haptics = _recordHaptics(tester);
      final announcements = _recordAnnouncements(tester);
      // 자라는 중 → 시작, 주간 칸은 그대로(ember).
      final to = _v(intake: 700);
      await _record(tester, _v(intake: 1200), to);

      await tester.pump(const Duration(milliseconds: 200));
      final mid = _intake(tester);
      expect(mid, lessThan(1200));
      expect(mid, greaterThan(700));
      // 말풍선은 바로 새 문구(팝 없음).
      expect(find.text(to.bubbleText), findsOneWidget);
      expect(find.byType(FlameMascotMorphView), findsOneWidget);
      expect(_sparks(tester), isEmpty);

      await tester.pump(const Duration(milliseconds: 201));
      await tester.pump();
      _expectStill(tester, to);
      expect(haptics, isEmpty);
      expect(announcements, isEmpty);
    });

    testWidgets('조용한 연출의 주간 칸은 팝 없이 바뀐다', (tester) async {
      _recordHaptics(tester);
      // 달성(big) → 자라는 중(ember)
      await _record(tester, _v(intake: 1950), _v(intake: 1500));
      await tester.pump(const Duration(milliseconds: 100));
      final week = _weekTransition(tester)!;
      expect(week.from, FlameMarkKind.big);
      expect(week.pop, isFalse);
      expect(week.progress, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(_weekTransition(tester), isNull);
    });

    testWidgets('기록이 0건에서 생기면 전체 연출(첫 기록)', (tester) async {
      final haptics = _recordHaptics(tester);
      final to = _v(intake: 500);
      await _record(tester, _v(), to);
      await tester.pump(const Duration(milliseconds: 200));
      expect(_intake(tester), 0);
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump();
      _expectStill(tester, to);
      // 기록 전 → 시작: 상태가 올라감.
      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });
  });

  group('연출하지 않는 경우', () {
    testWidgets('처음 그림은 기록 직후여도 바로 최종 값', (tester) async {
      final controller = RecordRevealController()..arm();
      final v = _v(intake: 1200);
      await tester.pumpWidget(_app(controller, v));
      expect(_cardReveal(tester), isNull);
      expect(controller.isRevealing, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      // 앱의 첫 프레임이 잡는 다음 프레임 하나를 보낸다.
      await tester.pump();
      _expectStill(tester, v);
      // 처음 그림이 기록 표시를 써 버려, 다음의 기록 아닌 변화도 움직이지 않는다.
      final next = _v(intake: 1300);
      await tester.pumpWidget(_app(controller, next));
      _expectStill(tester, next);
    });

    testWidgets('날짜를 바꾸면(기록 직후여도) 바로 그날 값', (tester) async {
      final controller = RecordRevealController();
      await tester.pumpWidget(_app(controller, _v(intake: 900)));
      controller.arm();
      final other = _v(
        intake: 1500,
        day: _today.subtract(const Duration(days: 1)),
        header: '이날 먹은 칼로리',
      );
      await tester.pumpWidget(_app(controller, other));
      _expectStill(tester, other);
    });

    testWidgets('기록 표시 없이 바뀐 값(다른 기기 동기화)은 바로 최종 값', (tester) async {
      final controller = RecordRevealController();
      await tester.pumpWidget(_app(controller, _v(intake: 900)));
      final synced = _v(intake: 1950);
      await tester.pumpWidget(_app(controller, synced));
      _expectStill(tester, synced);
    });

    testWidgets('목표를 고치면(기록 직후여도) 바로 최종 값', (tester) async {
      final controller = RecordRevealController();
      await tester.pumpWidget(_app(controller, _v(intake: 900)));
      controller.arm();
      final edited = _v(intake: 1200, goal: 2500);
      await tester.pumpWidget(_app(controller, edited));
      _expectStill(tester, edited);
    });

    testWidgets('목표 g 만 바뀌어도 목표 수정으로 본다', (tester) async {
      final controller = RecordRevealController();
      await tester.pumpWidget(_app(controller, _v(intake: 900)));
      controller.arm();
      final edited = _v(intake: 1200, goalGrams: const [260, 100, 60]);
      await tester.pumpWidget(_app(controller, edited));
      _expectStill(tester, edited);
    });

    testWidgets('같은 값으로 다시 그리기만 하면 연출이 없다', (tester) async {
      final controller = RecordRevealController();
      await tester.pumpWidget(_app(controller, _v(intake: 900)));
      controller.arm();
      final same = _v(intake: 900);
      await tester.pumpWidget(_app(controller, same));
      _expectStill(tester, same);
    });
  });

  group('도중의 변화', () {
    testWidgets('같은 값의 다시 그리기(동기화 에코)는 진행 중인 연출을 끊지 않는다', (tester) async {
      _recordHaptics(tester);
      final controller = await _record(
        tester,
        _v(intake: 900),
        _v(intake: 1200),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final before = _intake(tester);
      await tester.pumpWidget(_app(controller, _v(intake: 1200)));
      expect(_intake(tester), before);
      expect(controller.isRevealing, isTrue);
      await tester.pump(const Duration(milliseconds: 150)); // 650
      expect(_intake(tester), greaterThan(before));
      expect(_intake(tester), lessThan(1200));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      _expectStill(tester, _v(intake: 1200));
    });

    testWidgets('연출 도중 또 기록하면 지금 보이는 값에서 이어 간다', (tester) async {
      _recordHaptics(tester);
      final controller = await _record(
        tester,
        _v(intake: 900),
        _v(intake: 1200),
      );
      await tester.pump(const Duration(milliseconds: 650));
      final shown = _intake(tester);
      expect(shown, greaterThan(900));

      controller.arm();
      final to = _v(intake: 1500);
      await tester.pumpWidget(_app(controller, to));
      // 처음으로 돌아가지 않고 보이던 값에서 다시 지연을 거친다.
      expect(_intake(tester), shown);
      await tester.pump(const Duration(milliseconds: 250));
      expect(_intake(tester), shown);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_intake(tester), greaterThan(shown));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      _expectStill(tester, to);
    });

    testWidgets('연출 도중 홈을 떠나면 끝 값으로 두고, 돌아와도 다시 재생하지 않는다', (tester) async {
      final haptics = _recordHaptics(tester);
      final announcements = _recordAnnouncements(tester);
      final to = _v(intake: 1950);
      final controller = await _record(tester, _v(intake: 1200), to);
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.isRevealing, isTrue);

      await tester.pumpWidget(_app(controller, to, visible: false));
      expect(controller.isRevealing, isFalse);
      expect(_cardReveal(tester), isNull);
      expect(_intakeText(tester).data, '1,950');

      await tester.pumpWidget(_app(controller, to));
      _expectStill(tester, to);
      await tester.pump(const Duration(seconds: 3));
      _expectStill(tester, to);
      // 깃발이 꽂히기 전에 떠났으니 햅틱·알림도 없다.
      expect(haptics, isEmpty);
      expect(announcements, isEmpty);
    });

    testWidgets('홈이 안 보일 때 기록하면 이전 값을 붙들었다가 보이는 순간 시작한다', (tester) async {
      _recordHaptics(tester);
      final to = _v(intake: 1200);
      final controller = await _record(
        tester,
        _v(intake: 900),
        to,
        visible: false,
      );
      expect(controller.isRevealing, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(_intake(tester), 900);

      // 홈으로 돌아온 순간이 시점 0.
      await tester.pumpWidget(_app(controller, to));
      expect(controller.isRevealing, isTrue);
      await tester.pump(const Duration(milliseconds: 250));
      expect(_intake(tester), 900);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_intake(tester), greaterThan(900));
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      _expectStill(tester, to);
    });

    testWidgets('기다리는 동안 다른 기기에서 같은 날 값이 또 바뀌면 그 값까지 한 번에', (tester) async {
      _recordHaptics(tester);
      final controller = await _record(
        tester,
        _v(intake: 900),
        _v(intake: 1200),
        visible: false,
      );
      final synced = _v(intake: 1400);
      await tester.pumpWidget(_app(controller, synced, visible: false));
      expect(_intake(tester), 900);
      await tester.pumpWidget(_app(controller, synced));
      await tester.pump(const Duration(milliseconds: 650));
      expect(_intake(tester), greaterThan(900));
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      _expectStill(tester, synced);
    });
  });

  group('동작 줄이기', () {
    testWidgets('한 프레임에 최종 값, 프레임이 더 없고 햅틱 한 번과 알림은 그대로', (tester) async {
      final haptics = _recordHaptics(tester);
      final announcements = _recordAnnouncements(tester);
      final to = _v(intake: 1950);
      final controller = await _record(
        tester,
        _v(intake: 1200),
        to,
        disableAnimations: true,
      );
      _expectStill(tester, to);
      expect(controller.isRevealing, isFalse);
      expect(_sparks(tester), isEmpty);
      expect(haptics, ['HapticFeedbackType.successNotification']);
      expect(announcements, [
        '오늘 먹은 칼로리 1950, 목표 2000 킬로칼로리. ${to.bubbleText}',
      ]);
    });
  });

  group('햅틱', () {
    Future<List<String>> hapticsFor(
      WidgetTester tester,
      RecordRevealValues from,
      RecordRevealValues to,
    ) async {
      final haptics = _recordHaptics(tester);
      await _record(tester, from, to);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      return haptics;
    }

    testWidgets('달성이 되면 깃발이 꽂히는 1400 에 success 한 번', (tester) async {
      final haptics = _recordHaptics(tester);
      await _record(tester, _v(intake: 1200), _v(intake: 1950));
      await tester.pump(const Duration(milliseconds: 1390));
      expect(haptics, isEmpty);
      await tester.pump(const Duration(milliseconds: 20));
      expect(haptics, ['HapticFeedbackType.successNotification']);
      await tester.pump(const Duration(seconds: 2));
      expect(haptics, hasLength(1));
    });

    testWidgets('상태가 그대로면 숫자가 멈추는 1000 에 selection 한 번', (tester) async {
      final haptics = _recordHaptics(tester);
      await _record(tester, _v(intake: 900), _v(intake: 1200));
      await tester.pump(const Duration(milliseconds: 990));
      expect(haptics, isEmpty);
      await tester.pump(const Duration(milliseconds: 20));
      expect(haptics, ['HapticFeedbackType.selectionClick']);
      await tester.pump(const Duration(seconds: 2));
      expect(haptics, hasLength(1));
    });

    testWidgets('상태가 올라가면(달성 제외) 몸이 다 큰 1150 에 light 한 번', (tester) async {
      final haptics = _recordHaptics(tester);
      await _record(tester, _v(intake: 400), _v(intake: 1000));
      await tester.pump(const Duration(milliseconds: 1140));
      expect(haptics, isEmpty);
      await tester.pump(const Duration(milliseconds: 20));
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      await tester.pump(const Duration(seconds: 2));
      expect(haptics, hasLength(1));
    });

    testWidgets('넘음이 되면 없다', (tester) async {
      expect(
        await hapticsFor(tester, _v(intake: 1950), _v(intake: 2300)),
        isEmpty,
      );
    });

    testWidgets('넘음에서 더 먹으면 상태 변화 없는 기록이라 selection 한 번', (tester) async {
      expect(await hapticsFor(tester, _v(intake: 2300), _v(intake: 2600)), [
        'HapticFeedbackType.selectionClick',
      ]);
    });

    testWidgets('줄면 없다', (tester) async {
      expect(
        await hapticsFor(tester, _v(intake: 1950), _v(intake: 1200)),
        isEmpty,
      );
    });
  });

  group('읽기 도구 알림', () {
    testWidgets('전체 연출이 끝날 때 한 번, 그때의 말풍선 문구로', (tester) async {
      _recordHaptics(tester);
      final announcements = _recordAnnouncements(tester);
      final to = _v(intake: 1950);
      await _record(tester, _v(intake: 1200), to);
      await tester.pump(const Duration(milliseconds: 1900));
      expect(announcements, isEmpty);
      await tester.pump(const Duration(milliseconds: 100));
      expect(announcements, [
        '오늘 먹은 칼로리 1950, 목표 2000 킬로칼로리. ${to.bubbleText}',
      ]);
      await tester.pump(const Duration(seconds: 2));
      expect(announcements, hasLength(1));
    });

    testWidgets('지난날은 "이날 먹은 칼로리"로 알린다', (tester) async {
      _recordHaptics(tester);
      final announcements = _recordAnnouncements(tester);
      final day = _today.subtract(const Duration(days: 2));
      final to = _v(intake: 1200, day: day, header: '이날 먹은 칼로리');
      await _record(tester, _v(intake: 900, day: day, header: '이날 먹은 칼로리'), to);
      await tester.pump(const Duration(seconds: 3));
      expect(announcements, [
        '이날 먹은 칼로리 1200, 목표 2000 킬로칼로리. ${to.bubbleText}',
      ]);
    });

    testWidgets('알림을 지원하지 않는 기기에서는 보내지 않는다', (tester) async {
      _recordHaptics(tester);
      final announcements = _recordAnnouncements(tester);
      final controller = RecordRevealController();
      await tester.pumpWidget(
        _app(controller, _v(intake: 900), supportsAnnounce: false),
      );
      controller.arm();
      await tester.pumpWidget(
        _app(controller, _v(intake: 1200), supportsAnnounce: false),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(announcements, isEmpty);
    });
  });

  group('불티', () {
    testWidgets('달성이 되는 전체 연출: 꽂힌 뒤 550 동안만 튀고, 끝나면 불티 없는 정지 그림', (
      tester,
    ) async {
      _recordHaptics(tester);
      final to = _v(intake: 1950);
      await _record(tester, _v(intake: 1200), to);
      await tester.pump(const Duration(milliseconds: 1390));
      expect(_sparks(tester), isEmpty);
      // 불티 진행 0.1 / 0.5 / 0.9 = 1455 / 1675 / 1895.
      var at = 1390;
      for (final (time, p) in const [(1455, 0.1), (1675, 0.5), (1895, 0.9)]) {
        await tester.pump(_ms * (time - at));
        at = time;
        expect(tester.takeException(), isNull);
        final sparks = _sparks(tester).toList();
        expect(sparks, hasLength(1));
        expect(sparks.single.progress, closeTo(p, 0.01));
        // 불꽃이는 이미 달성 정지 그림이다.
        final view = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(FlameMascotMorphView),
            matching: find.byType(CustomPaint),
          ),
        );
        expect(view.painter, isA<FlameMascotPainter>());
        expect((view.painter! as FlameMascotPainter).state, FlameState.reached);
      }
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(_sparks(tester), isEmpty);
      _expectStill(tester, to);
    });

    testWidgets('불티는 상자 크기를 바꾸지 않는다(레이아웃을 밀지 않음)', (tester) async {
      _recordHaptics(tester);
      final controller = RecordRevealController();
      await tester.pumpWidget(_app(controller, _v(intake: 1950)));
      final still = tester.getRect(find.byType(FlameDashboardCard));
      final stillKcal = tester.getRect(find.byType(KcalLine));

      await tester.pumpWidget(_app(controller, _v(intake: 1200)));
      controller.arm();
      await tester.pumpWidget(_app(controller, _v(intake: 1950)));
      await tester.pump(const Duration(milliseconds: 1675));
      expect(_sparks(tester), isNotEmpty);
      expect(tester.getRect(find.byType(FlameDashboardCard)), still);
      expect(tester.getRect(find.byType(KcalLine)), stillKcal);
      // 카드 안에서 불꽃이 둘레를 자르는 위젯이 없다.
      final clips = <Widget>[];
      tester.element(find.byType(FlameMascotMorphView)).visitAncestorElements((
        e,
      ) {
        final w = e.widget;
        if (w is ClipRect || w is ClipRRect || w is ClipPath) clips.add(w);
        return w is! FlameDashboardCard;
      });
      expect(clips, isEmpty);
      await tester.pump(const Duration(seconds: 1));
    });

    Future<void> expectNoSparks(
      WidgetTester tester,
      RecordRevealValues from,
      RecordRevealValues to,
    ) async {
      _recordHaptics(tester);
      await _record(tester, from, to);
      for (var t = 0; t < 2400; t += 50) {
        expect(_sparks(tester), isEmpty, reason: '$t');
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('달성이 아닌 전체 연출에는 없다', (tester) async {
      await expectNoSparks(tester, _v(intake: 400), _v(intake: 1000));
    });

    testWidgets('달성에서 달성으로(꿀꺽)는 없다', (tester) async {
      await expectNoSparks(tester, _v(intake: 1950), _v(intake: 2000));
    });

    testWidgets('줄어서 달성이 되는 조용한 연출에는 없다', (tester) async {
      await expectNoSparks(tester, _v(intake: 2300), _v(intake: 2000));
    });

    testWidgets('달성에서 벗어나는 전환에는 없다', (tester) async {
      await expectNoSparks(tester, _v(intake: 1950), _v(intake: 2300));
    });
  });

  group('기다리기(리마인더 창)', () {
    testWidgets('연출이 돌면 끝날 때까지 기다린다', (tester) async {
      _recordHaptics(tester);
      final controller = await _record(
        tester,
        _v(intake: 900),
        _v(intake: 1200),
      );
      var settled = false;
      unawaited(controller.whenSettled().then((_) => settled = true));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(settled, isFalse);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(settled, isTrue);
    });

    testWidgets('홈이 안 보이면 다음 프레임 뒤 바로 끝난다', (tester) async {
      final controller = await _record(
        tester,
        _v(intake: 900),
        _v(intake: 1200),
        visible: false,
      );
      var settled = false;
      unawaited(controller.whenSettled().then((_) => settled = true));
      await tester.pump();
      expect(settled, isTrue);
    });

    testWidgets('카드가 사라지면 기다림도 풀린다', (tester) async {
      _recordHaptics(tester);
      final controller = await _record(
        tester,
        _v(intake: 900),
        _v(intake: 1200),
      );
      var settled = false;
      unawaited(controller.whenSettled().then((_) => settled = true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(settled, isTrue);
    });
  });

  group('넘침', () {
    for (final width in const [320.0, 360.0]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        for (final (name, from, to) in [
          ('보통', _v(intake: 1200), _v(intake: 1950)),
          (
            '큰 값',
            _v(
              intake: 12345,
              goal: 20000,
              grams: const [123456, 99999, 12345],
              goalGrams: const [100000, 100000, 20000],
            ),
            _v(
              intake: 19990,
              goal: 20000,
              grams: const [223456, 999999, 23456],
              goalGrams: const [100000, 100000, 20000],
            ),
          ),
          ('첫 기록', _v(), _v(intake: 9999)),
          ('줄어듦', _v(intake: 19950, goal: 20000), _v(intake: 950, goal: 20000)),
        ]) {
          testWidgets(
            '${width.toInt()}폭 × 글자 $scale배 × $name: 연출 내내(불티 포함) 넘침 없음',
            (tester) async {
              tester.view.physicalSize = Size(width * 3, 2340);
              tester.view.devicePixelRatio = 3;
              addTearDown(tester.view.reset);
              _recordHaptics(tester);
              await _record(tester, from, to, textScale: scale);
              expect(tester.takeException(), isNull);
              var at = 0;
              for (final t in const [
                100,
                300,
                450,
                650,
                900,
                1100,
                1200,
                1300,
                1400,
                1455,
                1550,
                1675,
                1800,
                1895,
                2000,
              ]) {
                await tester.pump(_ms * (t - at));
                at = t;
                expect(tester.takeException(), isNull, reason: '$t ms');
              }
              await tester.pump();
              _expectStill(tester, to);
            },
          );
        }
      }
    }
  });

  group('실제 대시보드', () {
    setUp(
      // 불꽃이 안내를 이미 본 기존 사용자. 안 봤으면 첫 홈에 안내가 덮인다.
      () => FirestoreService.debugReset(
        userDoc: {
          'onboardingCompleted': true,
          'reminderPromptSeen': true,
          'homeGuideSeen': true,
        },
      ),
    );
    tearDown(FirestoreService.debugReset);

    Widget shell() => MaterialApp(
      theme: AppTheme.light(),
      home: MainTabShell(
        tabBuilder: (context, tab, scope) => tab == MainTab.settings
            ? const Scaffold(body: Center(child: Text('가짜 설정')))
            : buildMainTab(context, tab, scope),
        widgetActions: const Stream.empty(),
        takeInitialWidgetAction: () async => null,
      ),
    );

    Finder barItem(String label) =>
        find.descendant(of: find.byType(AppTabBar), matching: find.text(label));

    HomeTabActions dashboard(WidgetTester tester) =>
        tester.state(find.byType(CalorieDashboardPage, skipOffstage: false))
            as HomeTabActions;

    const food = FoodRecord(name: '김밥', carb: 60, protein: 10, fat: 8);

    Future<void> pickLunch(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('점심'),
        ),
      );
      await tester.pump();
    }

    void useNarrowView(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
    }

    testWidgets('마이 식단 탭에서 기록하면 홈 탭으로 돌아온 순간 숫자가 오른다', (tester) async {
      useNarrowView(tester);
      final haptics = _recordHaptics(tester);
      await tester.pumpWidget(shell());
      await tester.pump();
      expect(find.byType(FlameDashboardCard), findsOneWidget);
      expect(_intake(tester), 0);

      await tester.tap(barItem('마이 식단'));
      await tester.pump();
      unawaited(dashboard(tester).recordFood(food, method: 'test'));
      await pickLunch(tester);
      // 홈이 안 보이는 동안은 이전 값을 붙든다(토스트가 사라질 때까지).
      await tester.pump(const Duration(seconds: 3));
      expect(_intake(tester, skipOffstage: false), 0);
      expect(haptics, isEmpty);

      await tester.tap(barItem('홈'));
      await tester.pump();
      expect(_intake(tester), 0);
      await tester.pump(const Duration(milliseconds: 650));
      final mid = _intake(tester);
      expect(mid, greaterThan(0));
      expect(mid, lessThan(food.kcal));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(_intake(tester), food.kcal);
      expect(_cardReveal(tester), isNull);
      expect(_weekTransition(tester), isNull);
      // 어제 기록 없음 → 시작: 상태가 올라감.
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      expect(tester.takeException(), isNull);
    });

    /// 리마인더 안내가 기기 권한 상태를 읽을 수 있게 한다(아직 안 물어본 기기).
    void allowReminderPrompt() {
      SharedPreferences.setMockInitialValues({});
      NotificationPermission.debugState = NotificationPermissionState.notAsked;
      addTearDown(() => NotificationPermission.debugState = null);
    }

    testWidgets('홈에서 기록하면 리마인더 창은 연출이 끝난 뒤에 뜬다', (tester) async {
      FirestoreService.debugReset(
        userDoc: {'onboardingCompleted': true, 'homeGuideSeen': true},
      );
      allowReminderPrompt();
      useNarrowView(tester);
      _recordHaptics(tester);
      await tester.pumpWidget(shell());
      await tester.pump();

      unawaited(dashboard(tester).recordFood(food, method: 'test'));
      await pickLunch(tester);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.byType(ReminderPromptDialog), findsNothing);
      expect(_intake(tester), greaterThan(0));
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump();
      expect(find.byType(ReminderPromptDialog), findsOneWidget);
      expect(_intake(tester), food.kcal);

      // 창이 다 떠야 읽기 이름이 잡힌다(뜨는 중에는 투명해서 빠진다). 버튼 글자는
      // keepAll 로 줄바꿈 표시가 들어가 읽기 이름으로 찾는다.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.bySemanticsLabel('나중에'));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('홈이 안 보일 때 기록하면 리마인더 창은 바로 뜬다', (tester) async {
      FirestoreService.debugReset(
        userDoc: {'onboardingCompleted': true, 'homeGuideSeen': true},
      );
      allowReminderPrompt();
      useNarrowView(tester);
      _recordHaptics(tester);
      await tester.pumpWidget(shell());
      await tester.pump();
      await tester.tap(barItem('마이 식단'));
      await tester.pump();

      unawaited(dashboard(tester).recordFood(food, method: 'test'));
      await pickLunch(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ReminderPromptDialog), findsOneWidget);

      // 창이 다 떠야 읽기 이름이 잡힌다(뜨는 중에는 투명해서 빠진다). 버튼 글자는
      // keepAll 로 줄바꿈 표시가 들어가 읽기 이름으로 찾는다.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.bySemanticsLabel('나중에'));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  });
}
