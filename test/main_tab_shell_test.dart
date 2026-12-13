import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/home_widget_service.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 하단 메뉴바와 셸. 실제 탭 화면은 Firebase 가 필요해, 셸에 가짜 탭을 주입해 본다.

/// 360×780, 하단 안전 영역 34.
void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    );

Finder _barItem(String label) => find.descendant(
      of: find.byType(AppTabBar),
      matching: find.text(label),
    );

Finder _inTab(Finder f) => find.descendant(
      of: find.byType(IndexedStack),
      matching: f,
    );

// --- 가짜 탭 ---

class _Calls {
  int recordSheet = 0;
  int photo = 0;
}

class _FakeHome extends StatefulWidget {
  const _FakeHome({required this.scope, required this.calls});

  final MainShellScope scope;
  final _Calls calls;

  @override
  State<_FakeHome> createState() => _FakeHomeState();
}

class _FakeHomeState extends State<_FakeHome> implements HomeTabActions {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.scope.home.attach(this);
  }

  @override
  void dispose() {
    widget.scope.home.detach(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Future<void> openRecordSheet() async => widget.calls.recordSheet++;

  @override
  Future<void> openPhotoRecord() async => widget.calls.photo++;

  @override
  Future<void> recordFood(FoodRecord record, {required String method}) async {}

  @override
  void scrollToTop() => _scroll.jumpTo(0);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        controller: _scroll,
        children: [
          ValueListenableBuilder<DateTime>(
            valueListenable: widget.scope.selectedDate,
            builder: (_, d, _) => Text('홈 날짜 ${d.month}/${d.day}'),
          ),
          TextButton(
            onPressed: () => showAppToast(context, '홈 토스트'),
            child: const Text('홈 토스트 띄우기'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (pageContext) => Scaffold(
                  appBar: AppBar(title: const Text('위에 연 화면')),
                  body: TextButton(
                    onPressed: () => showAppToast(pageContext, '위 화면 토스트'),
                    child: const Text('위 화면 토스트 띄우기'),
                  ),
                ),
              ),
            ),
            child: const Text('화면 열기'),
          ),
          for (var i = 0; i < 40; i++)
            SizedBox(height: 60, child: Text('홈 줄 $i')),
        ],
      ),
    );
  }
}

class _FakeCalendar extends StatefulWidget {
  const _FakeCalendar({required this.scope});

  final MainShellScope scope;

  @override
  State<_FakeCalendar> createState() => _FakeCalendarState();
}

class _FakeCalendarState extends State<_FakeCalendar> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text('캘린더 누름 $_taps'),
          TextButton(
            onPressed: () => setState(() => _taps++),
            child: const Text('캘린더 더하기'),
          ),
          TextButton(
            onPressed: () => widget.scope.showDayOnHome(DateTime(2026, 3, 5)),
            child: const Text('3월 5일 고르기'),
          ),
        ],
      ),
    );
  }
}

MainTabBuilder _fakeTabs(_Calls calls) => (context, tab, scope) {
      switch (tab) {
        case MainTab.home:
          return _FakeHome(scope: scope, calls: calls);
        case MainTab.calendar:
          return _FakeCalendar(scope: scope);
        case MainTab.myDiet:
          return const Scaffold(body: Center(child: Text('가짜 마이 식단')));
        case MainTab.settings:
          // 실제 설정처럼 controller 없이 만든 세로 목록. 셸이 내려 준
          // PrimaryScrollController 를 쓴다.
          return Scaffold(
            body: ListView(
              children: [
                const Text('가짜 설정'),
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 60, child: Text('설정 줄 $i')),
              ],
            ),
          );
      }
    };

Widget _shell(
  _Calls calls, {
  Stream<HomeWidgetAction>? actions,
  Future<HomeWidgetAction?> Function()? initial,
}) =>
    MainTabShell(
      tabBuilder: _fakeTabs(calls),
      widgetActions: actions ?? const Stream.empty(),
      takeInitialWidgetAction: initial ?? () async => null,
    );

MainTab _currentTab(WidgetTester tester) =>
    tester.state<MainTabShellState>(find.byType(MainTabShell)).currentTab;

String _todayLabel() {
  final n = DateTime.now();
  return '홈 날짜 ${n.month}/${n.day}';
}

void main() {
  tearDown(AppToaster.dismissCurrent);

  group('AppTabBar', () {
    const items = [
      AppTabBarItem(icon: Icons.home_outlined, label: '홈'),
      AppTabBarItem(icon: Icons.calendar_month_outlined, label: '캘린더'),
      AppTabBarItem(icon: Icons.add, label: '기록', isAction: true),
      AppTabBarItem(icon: Icons.star_border, label: '마이 식단'),
      AppTabBarItem(icon: Icons.settings_outlined, label: '설정'),
    ];

    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배: 넘치지 않고 칸마다 탭 영역 48 이상',
          (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(
          _app(
            Scaffold(
              bottomNavigationBar: AppTabBar(
                items: items,
                selectedIndex: 0,
                onTap: (_) {},
              ),
            ),
            textScale: scale,
          ),
        );
        expect(tester.takeException(), isNull);

        final bar = tester.getRect(find.byType(AppTabBar));
        expect(
          bar.height,
          moreOrLessEquals(
            AppTabBar.heightFor(TextScaler.linear(scale)) + 34,
          ),
        );
        expect(bar.bottom, 780);

        for (final item in items) {
          final tap = tester.getRect(
            find.ancestor(of: _barItem(item.label), matching: find.byType(InkWell)),
          );
          expect(tap.width, greaterThanOrEqualTo(AppSizes.minTouch));
          expect(tap.height, greaterThanOrEqualTo(AppSizes.minTouch));
          // 레이블이 칸 안에 들어간다(넘치면 줄여 맞춘다).
          final label = tester.getRect(_barItem(item.label));
          expect(label.left, greaterThanOrEqualTo(tap.left));
          expect(label.right, lessThanOrEqualTo(tap.right));
        }
      });
    }

    testWidgets('선택 칸은 selected, 가운데 동작 칸은 선택되지 않는다', (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(
        _app(
          Scaffold(
            bottomNavigationBar: AppTabBar(
              items: items,
              selectedIndex: 1,
              onTap: tapped.add,
            ),
          ),
        ),
      );
      flagsOf(String label) => tester
          .getSemantics(find.ancestor(
            of: _barItem(label),
            matching: find.byType(InkWell),
          ))
          .getSemanticsData()
          .flagsCollection;

      // isSelected 는 선택 여부를 알리는 칸에서 Tristate(true/false)다.
      expect(flagsOf('캘린더').isSelected, Tristate.isTrue);
      expect(flagsOf('홈').isSelected, Tristate.isFalse);
      expect(flagsOf('기록').isSelected, isNot(Tristate.isTrue));
      expect(flagsOf('기록').isButton, isTrue);

      await tester.tap(_barItem('마이 식단'));
      await tester.tap(_barItem('기록'));
      expect(tapped, [3, 2]);
    });
  });

  group('MainTabShell', () {
    testWidgets('탭을 오가도 각 탭의 상태(스크롤·입력)가 남는다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));

      // 처음엔 홈만 만든다.
      expect(find.text('캘린더 누름 0', skipOffstage: false), findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      final homeOffset =
          tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;
      expect(homeOffset, greaterThan(0));

      await tester.tap(_barItem('캘린더'));
      await tester.pump();
      expect(_currentTab(tester), MainTab.calendar);
      await tester.tap(find.text('캘린더 더하기'));
      await tester.tap(find.text('캘린더 더하기'));
      await tester.pump();
      expect(find.text('캘린더 누름 2'), findsOneWidget);

      await tester.tap(_barItem('홈'));
      await tester.pump();
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .pixels,
        homeOffset,
      );

      await tester.tap(_barItem('캘린더'));
      await tester.pump();
      expect(find.text('캘린더 누름 2'), findsOneWidget);
    });

    testWidgets('캘린더에서 날짜를 고르면 그 날짜로 홈 탭에 간다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      expect(find.text(_todayLabel()), findsOneWidget);

      await tester.tap(_barItem('캘린더'));
      await tester.pump();
      await tester.tap(find.text('3월 5일 고르기'));
      await tester.pump();
      expect(_currentTab(tester), MainTab.home);
      expect(find.text('홈 날짜 3/5'), findsOneWidget);
    });

    testWidgets('홈에서 홈 칸을 다시 누르면 오늘로 가고 맨 위로 올라간다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      await tester.tap(_barItem('캘린더'));
      await tester.pump();
      await tester.tap(find.text('3월 5일 고르기'));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();

      await tester.tap(_barItem('홈'));
      await tester.pump();
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .pixels,
        0,
      );
      expect(find.text(_todayLabel()), findsOneWidget);
    });

    testWidgets('홈 밖 탭도 그 칸을 다시 누르면 맨 위로 올라간다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      await tester.tap(_barItem('설정'));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      double pixels() => tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .pixels;
      expect(pixels(), greaterThan(0));

      await tester.tap(_barItem('설정'));
      await tester.pumpAndSettle();
      expect(pixels(), 0);
      expect(_currentTab(tester), MainTab.settings);
    });

    testWidgets('가운데 기록 칸은 탭을 바꾸지 않고 홈에 기록 시트를 시킨다',
        (tester) async {
      _useNarrowView(tester);
      final calls = _Calls();
      await tester.pumpWidget(_app(_shell(calls)));
      await tester.tap(_barItem('캘린더'));
      await tester.pump();

      await tester.tap(_barItem('기록'));
      await tester.pump();
      expect(calls.recordSheet, 1);
      expect(_currentTab(tester), MainTab.calendar);
    });

    testWidgets('뒤로 가기: 홈이 아닌 탭은 홈으로, 홈에서는 앱을 나간다', (tester) async {
      _useNarrowView(tester);
      final platformCalls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          platformCalls.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(_app(_shell(_Calls())));

      await tester.tap(_barItem('설정'));
      await tester.pump();
      expect(_currentTab(tester), MainTab.settings);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(_currentTab(tester), MainTab.home);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(platformCalls, contains('SystemNavigator.pop'));
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('글자 $scale배: 탭 안의 토스트는 메뉴바 위 12에 뜬다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls()), textScale: scale));
        await tester.tap(_inTab(find.text('홈 토스트 띄우기')));
        await tester.pump();

        final bar = tester.getRect(find.byType(AppTabBar));
        final toast = tester.getRect(find.byType(AppToastBar));
        expect(toast.bottom, moreOrLessEquals(bar.top - AppSpacing.sm));
      });
    }

    testWidgets('탭 위로 연 화면은 메뉴바를 덮고, 그 화면의 토스트는 메뉴바 몫을 더하지 않는다',
        (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      await tester.tap(_inTab(find.text('화면 열기')));
      await tester.pumpAndSettle();

      expect(find.text('위에 연 화면'), findsOneWidget);
      expect(find.byType(AppTabBar), findsNothing);

      await tester.tap(find.text('위 화면 토스트 띄우기'));
      await tester.pump();
      expect(
        tester.getRect(find.byType(AppToastBar)).bottom,
        780 - 34 - AppSpacing.sm,
      );
    });

    testWidgets('홈 화면 위젯: 다른 탭에 있어도 홈 탭의 오늘로 옮긴 뒤 사진 기록을 연다',
        (tester) async {
      _useNarrowView(tester);
      final calls = _Calls();
      final actions = StreamController<HomeWidgetAction>();
      addTearDown(actions.close);
      await tester.pumpWidget(_app(_shell(calls, actions: actions.stream)));
      await tester.tap(_barItem('캘린더'));
      await tester.pump();
      await tester.tap(find.text('3월 5일 고르기'));
      await tester.pump();
      await tester.tap(_barItem('설정'));
      await tester.pump();

      actions.add(HomeWidgetAction.openPhoto);
      await tester.pump();
      expect(_currentTab(tester), MainTab.home);
      expect(find.text(_todayLabel()), findsOneWidget);
      expect(calls.photo, 1);
    });

    testWidgets('홈 화면 위젯: 다른 화면이 위에 떠 있으면 무시한다', (tester) async {
      _useNarrowView(tester);
      final calls = _Calls();
      final actions = StreamController<HomeWidgetAction>();
      addTearDown(actions.close);
      await tester.pumpWidget(_app(_shell(calls, actions: actions.stream)));
      await tester.tap(_barItem('캘린더'));
      await tester.pump();
      await tester.tap(find.text('3월 5일 고르기'));
      await tester.pump();
      await tester.tap(_inTab(find.text('화면 열기')));
      await tester.pumpAndSettle();

      actions.add(HomeWidgetAction.openPhoto);
      await tester.pump();
      expect(calls.photo, 0);
      expect(find.text('홈 날짜 3/5', skipOffstage: false), findsOneWidget);
    });

    testWidgets('위젯이 앱을 처음 띄운 동작도 처리한다', (tester) async {
      _useNarrowView(tester);
      final calls = _Calls();
      await tester.pumpWidget(
        _app(_shell(calls, initial: () async => HomeWidgetAction.openPhoto)),
      );
      await tester.pump();
      await tester.pump();
      expect(calls.photo, 1);
    });
  });

  group('실제 홈 탭(대시보드)', () {
    // 설정 탭만 Firebase 로그인 정보가 필요해 가짜로 둔다.
    Widget realShell() => MainTabShell(
          tabBuilder: (context, tab, scope) => tab == MainTab.settings
              ? const Scaffold(body: Center(child: Text('가짜 설정')))
              : buildMainTab(context, tab, scope),
          widgetActions: const Stream.empty(),
          takeInitialWidgetAction: () async => null,
        );

    testWidgets('머리줄은 날짜 이동만, 떠 있는 버튼 없음, 탭 영역 48', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell(), textScale: 1.3));
      await tester.pump();
      expect(tester.takeException(), isNull);

      expect(find.byTooltip('설정'), findsNothing);
      expect(find.byTooltip('알림 설정'), findsNothing);
      expect(_inTab(find.text('캘린더')), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('오늘'), findsOneWidget);

      // 보이는 원(40)이 아니라 탭 영역(버튼 전체)을 잰다.
      final prev = tester.getRect(
        find.ancestor(
          of: find.byTooltip('이전 날'),
          matching: find.byType(IconButton),
        ),
      );
      expect(prev.height, greaterThanOrEqualTo(AppSizes.minTouch));
      expect(prev.width, greaterThanOrEqualTo(AppSizes.minTouch));

      // 이전 날로 가면 캘린더 탭도 같은 날을 본다.
      await tester.tap(find.byTooltip('이전 날'));
      await tester.pump();
      expect(find.text('오늘'), findsNothing);
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await tester.tap(_barItem('캘린더'));
      await tester.pumpAndSettle();
      expect(
        find.text('${yesterday.year}년 ${yesterday.month}월'),
        findsOneWidget,
      );
    });

    testWidgets('기록 칸 → 검색해서 기록 → 식사 고르기 → 검색 화면이 메뉴바를 덮는다',
        (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell()));
      await tester.pump();
      await tester.tap(_barItem('캘린더'));
      await tester.pump();

      await tester.tap(_barItem('기록'));
      await tester.pumpAndSettle();
      expect(find.text('어떻게 기록할까요?'), findsOneWidget);
      // Firebase 가 없어 남은 횟수 조회가 실패하면 그 줄은 숨긴다.
      expect(find.textContaining('무료 인식'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('검색해서 기록'));
      await tester.pumpAndSettle();
      expect(find.text('아침'), findsWidgets);
      await tester.tap(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('점심')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppTabBar), findsNothing);
      expect(find.text('점심'), findsOneWidget);
      expect(find.text('기록 완료'), findsOneWidget);
    });

    testWidgets('기록 칸 → 사진으로 기록 → 기존 촬영 방법 시트', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell()));
      await tester.pump();
      await tester.tap(_barItem('기록'));
      await tester.pumpAndSettle();
      // 목표가 없는 첫 화면의 "첫 기록" 카드에도 같은 문구가 있어 시트 안에서 찾는다.
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('사진으로 기록'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('사진으로 기록하기'), findsOneWidget);
      expect(find.text('사진 촬영'), findsOneWidget);
    });
  });

  test('SelectedDateNotifier 는 날짜만 담고 같은 날이면 알리지 않는다', () {
    final n = SelectedDateNotifier(DateTime(2026, 12, 11, 15, 30));
    addTearDown(n.dispose);
    var notified = 0;
    n.addListener(() => notified++);
    expect(n.value, DateTime(2026, 12, 11));
    n.value = DateTime(2026, 12, 11, 23, 59);
    expect(notified, 0);
    n.value = DateTime(2026, 12, 12, 1);
    expect(notified, 1);
    expect(n.value, DateTime(2026, 12, 12));
  });
}
