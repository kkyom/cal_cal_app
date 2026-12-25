import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/pro_access.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

import 'fake_analytics.dart';

/// 첫 홈의 불꽃이 안내. 실제 홈은 Firebase 가 필요해, 안내가 짚을 자리(주간 줄·
/// 목표 버튼)에 키만 단 가짜 홈을 셸에 넣어 본다.

const _step1 = '반가워, 난 불꽃이야!\n기록한 날마다 불씨가 켜져';
const _step2 = '목표를 정하면\n불꽃을 키울 수 있어';
const _step3 = '여기서 먹은 음식을 기록해\n이름이나 사진 한 장이면 돼';

/// 360×780, 하단 안전 영역 34.
void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

class _Calls {
  int goalSetup = 0;
  int seen = 0;
  bool? lastScrollAnimated;
  MainShellScope? scope;
}

class _FakeHome extends StatefulWidget {
  const _FakeHome({
    required this.scope,
    required this.calls,
    required this.hasGoalButton,
  });

  final MainShellScope scope;
  final _Calls calls;
  final bool hasGoalButton;

  @override
  State<_FakeHome> createState() => _FakeHomeState();
}

class _FakeHomeState extends State<_FakeHome> implements HomeTabActions {
  @override
  void initState() {
    super.initState();
    widget.scope.home.attach(this);
  }

  @override
  void dispose() {
    widget.scope.home.detach(this);
    super.dispose();
  }

  @override
  Future<void> openGoalEdit() async {}

  @override
  Future<void> openSearchRecord() async {}

  @override
  Future<void> openPhotoRecord({
    ImageSource? source,
    Future<NutritionScanQuotaStatus>? quota,
  }) async {}

  @override
  Future<void> openLabelRecord({
    Future<NutritionScanQuotaStatus>? quota,
  }) async {}

  @override
  Future<void> openAlbumRecord({
    Future<NutritionScanQuotaStatus>? quota,
  }) async {}

  @override
  Future<void> recordFood(FoodRecord record, {required String method}) async {}

  @override
  Future<void> openGoalSetup() async => widget.calls.goalSetup++;

  @override
  void scrollToTop({bool animate = true}) =>
      widget.calls.lastScrollAnimated = animate;

  @override
  Widget build(BuildContext context) {
    final targets = widget.scope.guideTargets;
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 106, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: targets.weekStrip,
              height: 84,
              child: const Text('주간 줄'),
            ),
            const SizedBox(height: 243),
            if (widget.hasGoalButton)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SizedBox(
                  key: targets.goalButton,
                  height: 52,
                  child: const Text('목표 버튼'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<_Calls> _pumpShell(
  WidgetTester tester, {
  bool show = true,
  bool hasGoalButton = true,
  bool reduceMotion = false,
  Future<void> Function(BuildContext context)? reopenPaywall,
}) async {
  _useNarrowView(tester);
  final calls = _Calls();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: MainTabShell(
        widgetActions: const Stream.empty(),
        takeInitialWidgetAction: () async => null,
        fetchScanQuota: () async => throw StateError('조회 안 함'),
        shouldShowHomeGuide: () => show,
        markHomeGuideSeen: () => calls.seen++,
        reopenPaywall: reopenPaywall,
        tabBuilder: (context, tab, scope) {
          calls.scope = scope;
          return switch (tab) {
            MainTab.home => _FakeHome(
              scope: scope,
              calls: calls,
              hasGoalButton: hasGoalButton,
            ),
            _ => Scaffold(body: Center(child: Text('탭 ${tab.name}'))),
          };
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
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

const _light = 'HapticFeedbackType.lightImpact';

Finder _bubble(String text) => find.text(keepAll(text));

/// 덮개의 빈 자리(위쪽 가장자리)를 눌러 넘긴다.
Future<void> _tapScrim(WidgetTester tester) async {
  await tester.tapAt(const Offset(4, 4));
  await tester.pumpAndSettle();
}

/// 덮개에서 뚫린 자리. 덮개 그림은 구멍 하나를 뺀 길이라, 그 자리는 칠해지지
/// 않는다.
Rect _holeOf(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(HomeGuideOverlay),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is ScrimHolePainter,
      ),
    ),
  );
  return (paint.painter! as ScrimHolePainter).hole.outerRect;
}

/// 구독 화면 대신 올리는 가짜 화면. '닫기'를 누르면 닫힌다.
Future<void> _fakePaywall(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('가짜 구독 화면 닫기'),
        ),
      ),
    ),
  ),
);

void main() {
  group('구독 화면에서 로그인해 계정이 바뀐 뒤의 첫 홈', () {
    tearDown(() {
      PaywallReopen.take();
      debugPaywallAvailableOverride = null;
      debugProOverride.value = false;
    });

    testWidgets('구독 화면을 먼저 다시 열고, 닫은 뒤에 안내를 시작한다', (tester) async {
      PaywallReopen.begin()(true);
      final calls = await _pumpShell(tester, reopenPaywall: _fakePaywall);

      expect(find.text('가짜 구독 화면 닫기'), findsOneWidget);
      expect(find.byType(HomeGuideOverlay), findsNothing);
      expect(calls.seen, 0);

      await tester.tap(find.text('가짜 구독 화면 닫기'));
      await tester.pumpAndSettle();
      expect(find.text('가짜 구독 화면 닫기'), findsNothing);
      expect(find.byType(HomeGuideOverlay), findsOneWidget);
      expect(calls.seen, 1);
    });

    testWidgets('안내를 이미 본 계정이면 구독 화면만 다시 연다', (tester) async {
      PaywallReopen.begin()(true);
      await _pumpShell(tester, show: false, reopenPaywall: _fakePaywall);
      expect(find.text('가짜 구독 화면 닫기'), findsOneWidget);

      await tester.tap(find.text('가짜 구독 화면 닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeGuideOverlay), findsNothing);
    });

    testWidgets('홈이 로그인보다 먼저 떠도, 로그인이 끝날 때까지 기다렸다가 연다', (tester) async {
      final done = PaywallReopen.begin();
      await _pumpShell(tester, reopenPaywall: _fakePaywall);
      expect(find.text('가짜 구독 화면 닫기'), findsNothing);
      expect(find.byType(HomeGuideOverlay), findsNothing);

      done(true);
      await tester.pumpAndSettle();
      expect(find.text('가짜 구독 화면 닫기'), findsOneWidget);
      expect(find.byType(HomeGuideOverlay), findsNothing);
    });

    testWidgets('기다리던 로그인이 계정을 바꾸지 못하고 끝나면 구독 화면 없이 안내만 띄운다', (tester) async {
      final done = PaywallReopen.begin();
      final calls = await _pumpShell(tester, reopenPaywall: _fakePaywall);
      // 셸이 이미 꺼내 갔다.
      expect(PaywallReopen.take(), isNull);

      done(false);
      await tester.pumpAndSettle();
      expect(find.text('가짜 구독 화면 닫기'), findsNothing);
      expect(find.byType(HomeGuideOverlay), findsOneWidget);
      expect(calls.seen, 1);
    });

    testWidgets('기다리는 사이 홈이 사라지면 구독 화면을 열지 않는다', (tester) async {
      final done = PaywallReopen.begin();
      var opened = 0;
      await _pumpShell(tester, reopenPaywall: (_) async => opened++);
      await tester.pumpWidget(const SizedBox.shrink());

      done(true);
      await tester.pumpAndSettle();
      expect(opened, 0);
    });

    testWidgets('다시 연 구독 화면은 login_return 으로 센다', (tester) async {
      debugPaywallAvailableOverride = true;
      final analytics = FakeAnalytics.install();
      PaywallReopen.begin()(true);
      await _pumpShell(tester, show: false);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(analytics.named('paywall_opened'), [
        {'from': 'login_return'},
      ]);
    });

    testWidgets('넘어간 계정이 이미 구독 중이면 다시 열지 않고 안내로 간다', (tester) async {
      debugPaywallAvailableOverride = true;
      debugProOverride.value = true;
      PaywallReopen.begin()(true);
      await _pumpShell(tester);
      expect(find.byType(PaywallScreen), findsNothing);
      expect(find.byType(HomeGuideOverlay), findsOneWidget);
    });

    testWidgets('구독을 열 수 없는 기기면 다시 열지 않는다', (tester) async {
      debugPaywallAvailableOverride = false;
      PaywallReopen.begin()(true);
      await _pumpShell(tester);
      expect(find.byType(PaywallScreen), findsNothing);
      expect(find.byType(HomeGuideOverlay), findsOneWidget);
    });

    testWidgets('부탁은 한 번만 쓴다: 다음에 뜬 홈은 다시 열지 않는다', (tester) async {
      PaywallReopen.begin()(true);
      await _pumpShell(tester, show: false, reopenPaywall: _fakePaywall);
      await tester.tap(find.text('가짜 구독 화면 닫기'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpShell(tester, show: false, reopenPaywall: _fakePaywall);
      expect(find.text('가짜 구독 화면 닫기'), findsNothing);
    });
  });

  testWidgets('목표도 기록도 없는 첫 홈: 주간 줄 → 목표 버튼 → 기록 버튼 순으로 짚는다', (tester) async {
    final calls = await _pumpShell(tester);

    // ① 주간 줄: 사방 8 큰 구멍.
    expect(_bubble(_step1), findsOneWidget);
    expect(calls.seen, 1, reason: '안내가 뜨는 순간 본 것으로 남긴다');
    expect(_holeOf(tester), const Rect.fromLTWH(12, 98, 336, 100));
    for (final label in ['건너뛰기', '다음', '닫기']) {
      expect(find.text(label), findsNothing, reason: '말풍선에 버튼이 없다');
    }

    // ② 목표 버튼: 사방 6 큰 구멍.
    await _tapScrim(tester);
    expect(_bubble(_step1), findsNothing);
    expect(_bubble(_step2), findsOneWidget);
    expect(_holeOf(tester), const Rect.fromLTWH(38, 427, 284, 64));

    // ③ 기록 버튼: 버튼(56)보다 사방 8 큰 원.
    await _tapScrim(tester);
    expect(_bubble(_step3), findsOneWidget);
    final button = tester.getRect(
      find.descendant(
        of: find.byType(AppTabBar),
        matching: find.byTooltip('기록 추가'),
      ),
    );
    expect(_holeOf(tester), button.inflate(8));

    // 마지막 단계는 누르면 끝난다.
    await _tapScrim(tester);
    expect(find.byType(HomeGuideOverlay), findsNothing);
    expect(calls.seen, 1);
  });

  testWidgets('띄울 계정이 아니면 뜨지 않는다', (tester) async {
    final calls = await _pumpShell(tester, show: false);
    expect(find.byType(HomeGuideOverlay), findsNothing);
    expect(calls.seen, 0);
  });

  testWidgets('화면 아무 데나 눌러도 다음으로 가고, 마지막에서는 끝난다', (tester) async {
    await _pumpShell(tester);
    await tester.tapAt(const Offset(180, 600));
    await tester.pumpAndSettle();
    expect(_bubble(_step2), findsOneWidget);
    // 말풍선을 눌러도 같다.
    await tester.tap(_bubble(_step2));
    await tester.pumpAndSettle();
    expect(_bubble(_step3), findsOneWidget);
    await tester.tapAt(const Offset(180, 300));
    await tester.pumpAndSettle();
    expect(find.byType(HomeGuideOverlay), findsNothing);
  });

  testWidgets('누를 때마다 약한 햅틱: 끝까지 보면 세 번', (tester) async {
    await _pumpShell(tester);
    final haptics = _recordHaptics(tester);
    expect(haptics, isEmpty, reason: '뜰 때는 울리지 않는다');

    await _tapScrim(tester);
    expect(haptics, [_light]);
    // 뚫린 곳을 눌러도 같다.
    await tester.tapAt(_holeOf(tester).center);
    await tester.pumpAndSettle();
    expect(haptics, [_light, _light]);
    await tester.tap(_bubble(_step3));
    await tester.pumpAndSettle();
    expect(find.byType(HomeGuideOverlay), findsNothing);
    expect(haptics, [_light, _light, _light]);
  });

  testWidgets('안내가 떠 있는 동안 밑의 메뉴바는 눌리지 않는다', (tester) async {
    await _pumpShell(tester);
    // 설정 칸 자리. 덮개가 받아 다음 단계로만 간다.
    await tester.tapAt(const Offset(300, 720));
    await tester.pumpAndSettle();
    expect(find.text('탭 settings'), findsNothing);
    expect(_bubble(_step2), findsOneWidget);
  });

  testWidgets('② 뚫린 목표 버튼을 눌러도 목표 계산은 열리지 않고 다음으로만 간다', (tester) async {
    final calls = await _pumpShell(tester);
    await _tapScrim(tester);
    await tester.tapAt(_holeOf(tester).center);
    await tester.pumpAndSettle();
    expect(calls.goalSetup, 0);
    expect(_bubble(_step3), findsOneWidget);
  });

  testWidgets('③ 뚫린 기록 버튼을 눌러도 기록 메뉴는 펼쳐지지 않고 안내만 끝난다', (tester) async {
    await _pumpShell(tester);
    await _tapScrim(tester);
    await _tapScrim(tester);
    await tester.tapAt(_holeOf(tester).center);
    await tester.pumpAndSettle();
    expect(find.byType(HomeGuideOverlay), findsNothing);
    expect(
      find.descendant(
        of: find.byType(RecordMenu),
        matching: find.byType(MenuPill),
      ),
      findsNothing,
    );
  });

  testWidgets('목표 버튼이 화면에 없으면 그 단계를 건너뛴다', (tester) async {
    await _pumpShell(tester, hasGoalButton: false);
    expect(_bubble(_step1), findsOneWidget);
    await _tapScrim(tester);
    expect(_bubble(_step2), findsNothing);
    expect(_bubble(_step3), findsOneWidget);
  });

  testWidgets('말풍선과 불꽃이는 화면 안에 있고 구멍을 가리지 않는다', (tester) async {
    await _pumpShell(tester);
    const screen = Rect.fromLTWH(0, 0, 360, 780);
    for (final text in [_step1, _step2, _step3]) {
      expect(_bubble(text), findsOneWidget);
      final hole = _holeOf(tester);
      final overlay = find.byType(HomeGuideOverlay);
      final mascot = tester.getRect(
        find.descendant(of: overlay, matching: find.byType(FlameMascot)),
      );
      final bubble = tester.getRect(_bubble(text));
      for (final rect in [mascot, bubble]) {
        expect(screen.contains(rect.topLeft), isTrue, reason: '$text $rect');
        expect(
          screen.contains(rect.bottomRight),
          isTrue,
          reason: '$text $rect',
        );
        expect(rect.overlaps(hole), isFalse, reason: '$text $rect / $hole');
      }
      await _tapScrim(tester);
    }
  });

  testWidgets('설정의 다시 보기: 홈 탭 맨 위로 가서 처음부터 보여 준다', (tester) async {
    final calls = await _pumpShell(tester, show: false);
    await tester.tap(
      find.descendant(of: find.byType(AppTabBar), matching: find.text('설정')),
    );
    await tester.pumpAndSettle();
    expect(find.text('탭 settings'), findsOneWidget);

    calls.scope!.replayHomeGuide();
    await tester.pumpAndSettle();
    expect(find.text('탭 settings'), findsNothing);
    expect(calls.lastScrollAnimated, isFalse);
    expect(_bubble(_step1), findsOneWidget);

    // 설정 탭에서 숨었던 기록 버튼이 다시 나타나 셋째 단계가 그 자리를 짚는다.
    await _tapScrim(tester);
    await _tapScrim(tester);
    expect(_bubble(_step3), findsOneWidget);
    final button = tester.getRect(
      find.descendant(
        of: find.byType(AppTabBar),
        matching: find.byTooltip('기록 추가'),
      ),
    );
    expect(_holeOf(tester), button.inflate(8));
  });

  testWidgets('동작 줄이기에서도 단계가 넘어간다', (tester) async {
    await _pumpShell(tester, reduceMotion: true);
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    await tester.pump();
    expect(_bubble(_step2), findsOneWidget);
    expect(_holeOf(tester), const Rect.fromLTWH(38, 427, 284, 64));
  });

  group('안내를 띄울지', () {
    tearDown(() {
      AuthService.clearSheetSignIn();
      FirestoreService.debugReset();
    });

    test('안내를 본 적 없는 계정이면 목표·기록이 있어도 띄운다', () {
      FirestoreService.debugReset(userDoc: {'onboardingCompleted': true});
      expect(shouldShowHomeGuide(), isTrue);
    });

    test('이미 본 계정은 앱을 그냥 켜면 띄우지 않는다', () {
      FirestoreService.debugReset(userDoc: {'homeGuideSeen': true});
      expect(shouldShowHomeGuide(), isFalse);
    });

    test('이미 본 계정도 로그인 시트로 방금 로그인했으면 한 번 띄운다', () {
      FirestoreService.debugReset(userDoc: {'homeGuideSeen': true});
      AuthService.markSheetSignIn();
      expect(shouldShowHomeGuide(), isTrue);
      expect(shouldShowHomeGuide(), isFalse, reason: '로그인 표시는 한 번만 쓴다');
    });

    test('로그인이 실패·취소되면 표시를 지운다', () {
      FirestoreService.debugReset(userDoc: {'homeGuideSeen': true});
      AuthService.markSheetSignIn();
      AuthService.clearSheetSignIn();
      expect(shouldShowHomeGuide(), isFalse);
    });

    test('안내를 처음 보는 계정이어도 로그인 표시는 꺼내 지운다', () {
      AuthService.markSheetSignIn();
      expect(shouldShowHomeGuide(), isTrue);
      expect(AuthService.takeSheetSignIn(), isFalse);
    });
  });
}
