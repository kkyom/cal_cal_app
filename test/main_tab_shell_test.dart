import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind, Tristate;

import 'package:cal_cal_app/calorie_dashboard.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_dashboard.dart';
import 'package:cal_cal_app/food_photo_analysis_screen.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/home_widget_service.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/meal_picker_sheet.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/scan_source_widgets.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'drawn_text.dart';

/// 하단 메뉴바와 셸. 실제 탭 화면은 Firebase 가 필요해, 셸에 가짜 탭을 주입해 본다.

/// 360×780, 하단 안전 영역 34.
void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1, bool reduceMotion = false}) =>
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: home,
    );

Finder _barItem(String label) => find.descendant(
      of: find.byType(AppTabBar),
      matching: find.text(label),
    );

/// 메뉴바 위 기록 버튼(+). 메뉴가 펼쳐지면 같은 버튼이 × 가 된다.
/// 메뉴바 위 기록 버튼. 홈 식사 목록 끝 '간식 추가' 칸에도 + 가 있어 바 안에서 찾는다.
Finder _recordButton() => find.ancestor(
      of: find.descendant(
        of: find.byType(AppTabBar),
        matching: find.byIcon(LucideIcons.plus),
      ),
      matching: find.byType(InkWell),
    );

/// 기록 버튼의 + 가 시계 방향으로 돈 각도(도).
double _recordButtonDegrees(WidgetTester tester) {
  final m = tester
      .widget<Transform>(find.descendant(
        of: _recordButton(),
        matching: find.byType(Transform),
      ))
      .transform;
  return math.atan2(m.entry(1, 0), m.entry(0, 0)) * 180 / math.pi;
}

/// 기록 버튼 위에 덧그려진 면(포커스·올림·눌림) 가운데 눈에 보이는 색.
List<Color> _recordButtonOverlays(WidgetTester tester) {
  final colors = <Color>[];
  expect(
    find.ancestor(of: _recordButton(), matching: find.byType(Material)).first,
    paints
      ..everything((method, arguments) {
        for (final paint in arguments.whereType<Paint>()) {
          if (method == #drawRect && paint.color.a > 0) colors.add(paint.color);
        }
        return true;
      }),
  );
  return colors;
}

/// 기록 버튼의 면 색.
Color _recordButtonFace(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(find
      .ancestor(of: _recordButton(), matching: find.byType(DecoratedBox))
      .first);
  return (box.decoration as BoxDecoration).color!;
}

/// 펼쳐진 기록 버튼 메뉴의 선택지(글자).
Finder _menuItem(String label) => find.descendant(
      of: find.byType(RecordMenu),
      matching: find.text(label),
    );

/// 선택지의 누르는 면(흰 알약).
Finder _menuPill(String label) => find.ancestor(
      of: _menuItem(label),
      matching: find.byType(InkWell),
    );

Finder _inTab(Finder f) => find.descendant(
      of: find.byType(IndexedStack),
      matching: f,
    );

// --- 가짜 탭 ---

class _Calls {
  int search = 0;
  int photo = 0;

  /// 영양성분표 촬영을 시킬 때마다 넘어온 미리 조회한 횟수.
  final labelQuotas = <Future<NutritionScanQuotaStatus>?>[];

  /// 앨범에서 선택을 시킬 때마다 넘어온 미리 조회한 횟수.
  final albumQuotas = <Future<NutritionScanQuotaStatus>?>[];

  /// 사진 기록을 시킬 때마다 넘어온 출처(위젯에서 오면 null)와 미리 조회한 횟수.
  final photoSources = <ImageSource?>[];
  final photoQuotas = <Future<NutritionScanQuotaStatus>?>[];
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
  Future<void> openGoalEdit() async {}

  @override
  Future<void> openSearchRecord() async => widget.calls.search++;

  @override
  Future<void> openPhotoRecord({
    ImageSource? source,
    Future<NutritionScanQuotaStatus>? quota,
  }) async {
    widget.calls.photo++;
    widget.calls.photoSources.add(source);
    widget.calls.photoQuotas.add(quota);
  }

  @override
  Future<void> openLabelRecord({
    Future<NutritionScanQuotaStatus>? quota,
  }) async =>
      widget.calls.labelQuotas.add(quota);

  @override
  Future<void> openAlbumRecord({
    Future<NutritionScanQuotaStatus>? quota,
  }) async =>
      widget.calls.albumQuotas.add(quota);

  @override
  Future<void> recordFood(FoodRecord record, {required String method}) async {}

  @override
  Future<void> openGoalSetup() async {}

  @override
  void scrollToTop({bool animate = true}) => _scroll.jumpTo(0);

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
                Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showAppToast(context, '설정 토스트'),
                    child: const Text('설정 토스트 띄우기'),
                  ),
                ),
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 60, child: Text('설정 줄 $i')),
              ],
            ),
          );
      }
    };

const _quota = NutritionScanQuotaStatus(isSubscribed: false, remaining: 2);

Widget _shell(
  _Calls calls, {
  Stream<HomeWidgetAction>? actions,
  Future<HomeWidgetAction?> Function()? initial,
  Future<NutritionScanQuotaStatus> Function()? fetchScanQuota,
}) =>
    MainTabShell(
      tabBuilder: _fakeTabs(calls),
      widgetActions: actions ?? const Stream.empty(),
      takeInitialWidgetAction: initial ?? () async => null,
      fetchScanQuota: fetchScanQuota ?? () async => _quota,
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
      AppTabBarItem(icon: LucideIcons.house, label: '홈'),
      AppTabBarItem(icon: LucideIcons.calendar, label: '기록'),
      AppTabBarItem(icon: LucideIcons.star, label: '마이 식단'),
      AppTabBarItem(icon: LucideIcons.settings, label: '설정'),
    ];

    Widget bar({
      int selectedIndex = 0,
      ValueChanged<int>? onTap,
      VoidCallback? onRecord,
      Widget? body,
      bool showRecordButton = true,
    }) =>
        Scaffold(
          extendBody: true,
          body: body,
          bottomNavigationBar: AppTabBar(
            items: items,
            selectedIndex: selectedIndex,
            onTap: onTap ?? (_) {},
            onRecord: onRecord ?? () {},
            recordLabel: '기록 추가',
            showRecordButton: showRecordButton,
          ),
        );

    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배: 넘치지 않고 칸마다 탭 영역 48 이상',
          (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(bar(), textScale: scale));
        expect(tester.takeException(), isNull);

        final whole = tester.getRect(find.byType(AppTabBar));
        expect(
          whole.height,
          moreOrLessEquals(
            AppTabBar.heightFor(TextScaler.linear(scale), safeBottom: 34) + 34,
          ),
        );
        expect(whole.bottom, 780);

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

    testWidgets('바는 좌우 16·안전 영역 안으로 12 내려앉고, 기록 버튼은 바 위 12 오른쪽 끝',
        (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(bar()));

      final first = tester.getRect(
        find.ancestor(of: _barItem('홈'), matching: find.byType(InkWell)),
      );
      final last = tester.getRect(
        find.ancestor(of: _barItem('설정'), matching: find.byType(InkWell)),
      );
      // 칸은 바 안쪽 여백 4만큼 들어가 있다.
      final barLeft = first.left - AppSpacing.xxs;
      final barRight = last.right + AppSpacing.xxs;
      final barTop = first.top - AppSpacing.xxs;
      final barBottom = first.bottom + AppSpacing.xxs;
      expect(barLeft, AppSpacing.md);
      expect(barRight, 360 - AppSpacing.md);
      // 홈 막대 영역(34) 안으로 12 내려앉아 화면 끝에서 22 위에 뜬다.
      expect(barBottom, 780 - 34 + AppSpacing.sm);
      expect(barBottom - barTop, 64);

      final button = tester.getRect(
        find.ancestor(of: find.byIcon(LucideIcons.plus), matching: find.byType(InkWell)),
      );
      expect(button.size, const Size(AppSizes.recordButton, AppSizes.recordButton));
      expect(button.right, barRight);
      expect(button.bottom, barTop - AppSpacing.sm);
      expect(button.top, tester.getRect(find.byType(AppTabBar)).top);
    });

    testWidgets('아래 안전 영역이 없으면 바는 화면 끝에서 8 위에 뜬다', (tester) async {
      _useNarrowView(tester);
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewPadding = FakeViewPadding.zero;
      await tester.pumpWidget(_app(bar()));

      final first = tester.getRect(
        find.ancestor(of: _barItem('홈'), matching: find.byType(InkWell)),
      );
      expect(first.bottom + AppSpacing.xxs, 780 - AppSpacing.xs);
      expect(
        tester.getRect(find.byType(AppTabBar)).height,
        moreOrLessEquals(
          AppTabBar.heightFor(TextScaler.noScaling, safeBottom: 0),
        ),
      );
    });

    testWidgets('선택 칸은 selected, 기록 버튼은 칸이 아니라 이름 있는 버튼이다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      var recorded = 0;
      await tester.pumpWidget(
        _app(bar(
          selectedIndex: 1,
          onTap: tapped.add,
          onRecord: () => recorded++,
        )),
      );
      flagsOf(String label) => tester
          .getSemantics(find.ancestor(
            of: _barItem(label),
            matching: find.byType(InkWell),
          ))
          .getSemanticsData()
          .flagsCollection;

      // isSelected 는 선택 여부를 알리는 칸에서 Tristate(true/false)다.
      expect(flagsOf('기록').isSelected, Tristate.isTrue);
      expect(flagsOf('홈').isSelected, Tristate.isFalse);
      expect(flagsOf('홈').isButton, isTrue);

      final record = tester
          .getSemantics(find.ancestor(
            of: find.byIcon(LucideIcons.plus),
            matching: find.byType(InkWell),
          ))
          .getSemanticsData();
      expect(record.label, '기록 추가');
      expect(record.flagsCollection.isButton, isTrue);

      await tester.tap(_barItem('마이 식단'));
      expect(tapped, [2]);
      expect(recorded, 0);
      await tester.tap(_recordButton());
      expect(tapped, [2]);
      expect(recorded, 1);
    });

    testWidgets('본문은 바 밑까지 이어지고, 아래 안전 영역으로 메뉴바 높이를 받는다',
        (tester) async {
      _useNarrowView(tester);
      double? bottomPadding;
      await tester.pumpWidget(
        _app(bar(
          body: Builder(
            builder: (context) {
              bottomPadding = MediaQuery.paddingOf(context).bottom;
              return const SizedBox.expand(key: Key('body'));
            },
          ),
        )),
      );
      expect(tester.getRect(find.byKey(const Key('body'))).bottom, 780);
      expect(
        bottomPadding,
        moreOrLessEquals(
          AppTabBar.heightFor(TextScaler.noScaling, safeBottom: 34) + 34,
        ),
      );
    });

    testWidgets('바와 버튼 밖의 빈 자리를 누르면 밑의 내용이 받는다', (tester) async {
      _useNarrowView(tester);
      var bodyTaps = 0;
      var recorded = 0;
      await tester.pumpWidget(
        _app(bar(
          onRecord: () => recorded++,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => bodyTaps++,
            child: const SizedBox.expand(),
          ),
        )),
      );
      final button = tester.getRect(
        find.ancestor(of: find.byIcon(LucideIcons.plus), matching: find.byType(InkWell)),
      );
      // 기록 버튼 왼쪽 빈 자리, 버튼과 바 사이.
      await tester.tapAt(Offset(40, button.center.dy));
      await tester.tapAt(Offset(180, button.bottom + AppSpacing.sm / 2));
      expect(bodyTaps, 2);
      expect(recorded, 0);

      await tester.tapAt(button.center);
      expect(bodyTaps, 2);
      expect(recorded, 1);
    });

    for (final scale in [1.0, 1.3]) {
      for (final safeBottom in [0.0, 34.0]) {
        test('글자 $scale배·안전 영역 $safeBottom: 버튼을 숨기면 높이에서 버튼 몫(56 + 12)을 뺀다',
            () {
          final scaler = TextScaler.linear(scale);
          final shown = AppTabBar.heightFor(scaler, safeBottom: safeBottom);
          final hidden = AppTabBar.heightFor(
            scaler,
            safeBottom: safeBottom,
            showRecordButton: false,
          );
          expect(
            AppTabBar.recordButtonSpace,
            AppSizes.recordButton + AppSpacing.sm,
          );
          expect(hidden, moreOrLessEquals(shown - AppTabBar.recordButtonSpace));
        });
      }
    }

    testWidgets('기록 버튼을 숨기면 줄며 사라지고, 바의 높이·자리는 그대로다',
        (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      var bodyTaps = 0;
      var recorded = 0;
      Widget build(bool show) => _app(bar(
            onRecord: () => recorded++,
            showRecordButton: show,
            body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => bodyTaps++,
              child: const SizedBox.expand(),
            ),
          ));
      await tester.pumpWidget(build(true));
      final whole = tester.getRect(find.byType(AppTabBar));
      final button = tester.getRect(_recordButton());
      final barTop = tester
              .getRect(find.ancestor(
                of: _barItem('홈'),
                matching: find.byType(InkWell),
              ))
              .top -
          AppSpacing.xxs;

      await tester.pumpWidget(build(false));
      await tester.pump(AppMotion.recordMenu ~/ 2);
      // 사라지는 도중: 아직 그려지지만 누름·읽기 도구에서는 이미 빠졌다.
      expect(find.byTooltip('기록 추가'), findsOneWidget);
      final fading = tester.widget<FadeTransition>(
        find.ancestor(
          of: find.byTooltip('기록 추가'),
          matching: find.byType(FadeTransition),
        ).first,
      );
      expect(fading.opacity.value, inExclusiveRange(0, 1));
      expect(find.semantics.byLabel('기록 추가'), findsNothing);
      await tester.tapAt(button.center);
      expect(recorded, 0);

      await tester.pumpAndSettle();
      expect(find.byTooltip('기록 추가'), findsNothing);
      expect(find.byIcon(LucideIcons.plus), findsNothing);
      // 바는 같은 자리, 같은 높이. 버튼이 있던 자리는 밑의 내용이 받는다.
      expect(tester.getRect(find.byType(AppTabBar)), whole);
      expect(
        tester
                .getRect(find.ancestor(
                  of: _barItem('홈'),
                  matching: find.byType(InkWell),
                ))
                .top -
            AppSpacing.xxs,
        barTop,
      );
      // 보이는 높이(바 위쪽부터, 안전 영역 제외)는 heightFor(숨김)과 같다.
      expect(
        780 - barTop - 34,
        moreOrLessEquals(AppTabBar.heightFor(
          TextScaler.noScaling,
          safeBottom: 34,
          showRecordButton: false,
        )),
      );
      final bodyTapsBefore = bodyTaps;
      await tester.tapAt(button.center);
      expect(bodyTaps, bodyTapsBefore + 1);
      expect(recorded, 0);

      // 다시 보이면 같은 자리에 커지며 나타나고 누를 수 있다.
      await tester.pumpWidget(build(true));
      await tester.pumpAndSettle();
      expect(tester.getRect(_recordButton()), button);
      expect(find.semantics.byLabel('기록 추가'), findsOneWidget);
      await tester.tapAt(button.center);
      expect(recorded, 1);
      semantics.dispose();
    });

    testWidgets('동작 줄이기: 기록 버튼이 한 프레임 만에 숨고 나타난다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(bar(), reduceMotion: true));
      await tester.pumpWidget(
        _app(bar(showRecordButton: false), reduceMotion: true),
      );
      await tester.pump();
      expect(find.byTooltip('기록 추가'), findsNothing);

      await tester.pumpWidget(_app(bar(), reduceMotion: true));
      await tester.pump();
      final fading = tester.widget<FadeTransition>(
        find.ancestor(
          of: find.byTooltip('기록 추가'),
          matching: find.byType(FadeTransition),
        ).first,
      );
      expect(fading.opacity.value, 1);
    });

    // --- 선택 알약 움직임 ---

    /// 누르거나 끌어 놓으면 그 칸으로 바뀌는 바. 부른 칸을 [tapped] 에 모은다.
    Widget liveBar(List<int> tapped, {int initial = 0}) {
      var selected = initial;
      return StatefulBuilder(
        builder: (context, setState) => bar(
          selectedIndex: selected,
          onTap: (i) {
            tapped.add(i);
            setState(() => selected = i);
          },
        ),
      );
    }

    Rect pillOf(WidgetTester tester) =>
        tester.getRect(find.byKey(AppTabBar.indicatorKey));
    Rect cellOf(WidgetTester tester, String label) => tester.getRect(
          find.ancestor(of: _barItem(label), matching: find.byType(InkWell)),
        );
    Color labelColorOf(WidgetTester tester, String label) =>
        tester.widget<Text>(_barItem(label)).style!.color!;
    Rect iconOf(WidgetTester tester, IconData icon) => tester.getRect(
          find.descendant(
            of: find.byType(AppTabBar),
            matching: find.byIcon(icon),
          ),
        );

    testWidgets('칸을 누르면 선택 알약이 늘어나며 미끄러져 가서 그 칸에 맞춰 멈춘다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(liveBar(tapped)));
      final home = cellOf(tester, '홈');
      final settings = cellOf(tester, '설정');
      expect(pillOf(tester), home);
      expect(labelColorOf(tester, '홈'), AppColors.brandPrimary);

      await tester.tap(_barItem('설정'));
      await tester.pump(); // 탭이 바뀌고 스프링이 출발한다.
      await tester.pump(const Duration(milliseconds: 100));
      // 세 칸 옮기는 중: 두 칸 사이에 있고, 빨라서 가로로 늘어나 있다.
      final moving = pillOf(tester);
      expect(
        moving.center.dx,
        inExclusiveRange(home.center.dx, settings.center.dx),
      );
      expect(moving.width, greaterThan(home.width * 1.2));
      // 지나가는 칸(마이 식단)의 색은 알약이 걸친 만큼만 남색으로 옮겨 가 있다.
      final passing = labelColorOf(tester, '마이 식단');
      expect(passing, isNot(AppColors.textSecondary));
      expect(passing, isNot(AppColors.brandPrimary));

      await tester.pumpAndSettle();
      expect(pillOf(tester), rectMoreOrLessEquals(settings));
      expect(labelColorOf(tester, '설정'), AppColors.brandPrimary);
      expect(labelColorOf(tester, '마이 식단'), AppColors.textSecondary);
      expect(labelColorOf(tester, '홈'), AppColors.textSecondary);
      expect(tapped, [3]);
    });

    testWidgets('손가락이 닿는 순간 알약이 그 칸으로 출발하고, 탭은 뗄 때 바뀐다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(liveBar(tapped)));
      final home = cellOf(tester, '홈');

      final gesture = await tester.startGesture(cellOf(tester, '설정').center);
      await tester.pump(); // 닿은 다음 프레임부터 움직인다.
      await tester.pump(const Duration(milliseconds: 100));
      // 아직 떼지 않았는데 알약이 설정 쪽으로 가 있다. 탭은 그대로다.
      expect(pillOf(tester).center.dx, greaterThan(home.center.dx + home.width));
      expect(tapped, isEmpty);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, [3]);
      expect(pillOf(tester), rectMoreOrLessEquals(cellOf(tester, '설정')));
    });

    testWidgets('누르는 중에 시스템이 누름을 가져가면 알약이 지금 칸으로 돌아온다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(liveBar(tapped)));
      final home = cellOf(tester, '홈');

      final gesture = await tester.startGesture(cellOf(tester, '마이 식단').center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(pillOf(tester).center.dx, greaterThan(home.center.dx));
      // 홈 제스처·알림 센터처럼 OS 가 터치를 가져가면 탭도 끌기도 아니다.
      // (위로 밀어 떼는 것은 끌기로 남아 손가락 밑 칸을 고른다.)
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(tapped, isEmpty);
      expect(pillOf(tester), rectMoreOrLessEquals(home));
    });

    testWidgets('누르는 동안 바 전체가 살짝 커진 채 있다가 떼면 돌아오고, 누른 칸에는 물결이 없다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(liveBar(tapped)));
      final record = cellOf(tester, '기록');

      final gesture = await tester.startGesture(record.center);
      await tester.pump(); // 손가락이 닿은 다음 프레임에 커지기 시작한다.
      await tester.pump(AppMotion.tabPressIn);
      final pressed = cellOf(tester, '기록');
      expect(
        pressed.width,
        moreOrLessEquals(record.width * AppMotion.tabPressScale),
      );
      // 길게 누르기 전까지 더 기다려도 커진 채 그대로다.
      await tester.pump(const Duration(milliseconds: 300));
      expect(cellOf(tester, '기록'), rectMoreOrLessEquals(pressed));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(cellOf(tester, '기록'), rectMoreOrLessEquals(record));
      expect(tapped, [1]);

      // 칸의 누름 면: 물결도, 눌림·포커스 색도 그리지 않는다.
      final ink = tester.widget<InkWell>(
        find.ancestor(of: _barItem('기록'), matching: find.byType(InkWell)),
      );
      expect(ink.splashFactory, NoSplash.splashFactory);
      expect(
        ink.overlayColor!.resolve({WidgetState.pressed}),
        Colors.transparent,
      );
    });

    testWidgets('빨리 톡 눌러도 바가 끝까지 커졌다가 돌아온다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(liveBar(<int>[])));
      final home = cellOf(tester, '홈');

      await tester.tap(_barItem('홈'));
      await tester.pump();
      await tester.pump(AppMotion.tabPressIn);
      expect(
        cellOf(tester, '홈').width,
        moreOrLessEquals(home.width * AppMotion.tabPressScale),
      );
      await tester.pumpAndSettle();
      expect(cellOf(tester, '홈'), rectMoreOrLessEquals(home));
    });

    testWidgets('동작 줄이기: 선택 알약이 한 프레임 만에 새 칸에 있다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(liveBar(<int>[]), reduceMotion: true));
      await tester.tap(_barItem('마이 식단'));
      await tester.pump();
      expect(pillOf(tester), rectMoreOrLessEquals(cellOf(tester, '마이 식단')));
      expect(labelColorOf(tester, '마이 식단'), AppColors.brandPrimary);
    });

    testWidgets('옆으로 끌면 알약이 부풀어 손가락을 따라오고, 놓은 칸으로 간다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(liveBar(tapped)));
      final home = cellOf(tester, '홈');
      final diet = cellOf(tester, '마이 식단');

      final gesture = await tester.startGesture(home.center);
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.moveTo(diet.center);
      await tester.pumpAndSettle();
      // 들고 있는 동안: 손가락 밑 칸에서 바 테두리 1px 안쪽까지 부풀고, 그 칸의
      // 아이콘이 커진다. 바 전체도 손을 뗄 때까지 커져 있다. 놓기 전에는 탭이
      // 바뀌지 않는다.
      final held = pillOf(tester);
      expect(
        held.center.dx,
        moreOrLessEquals(cellOf(tester, '마이 식단').center.dx),
      );
      expect(
        held.height,
        moreOrLessEquals(
          (diet.height + 2 * (AppSpacing.xxs - 1)) * AppMotion.tabPressScale,
        ),
      );
      expect(
        iconOf(tester, LucideIcons.star).width,
        moreOrLessEquals(
          AppSizes.iconNav * AppMotion.tabMagnify * AppMotion.tabPressScale,
        ),
      );
      expect(tapped, isEmpty);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, [2]);
      expect(pillOf(tester), rectMoreOrLessEquals(diet));
      expect(
        iconOf(tester, LucideIcons.star).width,
        moreOrLessEquals(AppSizes.iconNav),
      );
    });

    testWidgets('길게 누른 채 옮겨 놓아도 그 칸으로 가고, 지금 칸에서 놓으면 부르지 않는다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(liveBar(tapped, initial: 1)));
      final record = cellOf(tester, '기록');

      // 지금 칸에서 끌었다가 지금 칸에 놓으면 아무 일도 없다(맨 위로도 가지 않는다).
      var gesture = await tester.startGesture(record.center);
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await gesture.moveTo(record.center);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, isEmpty);
      expect(pillOf(tester), rectMoreOrLessEquals(record));

      // 길게 누르면 그 자리에서 부풀고, 옮겨 놓은 칸으로 간다.
      gesture = await tester.startGesture(record.center);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(pillOf(tester).height, greaterThan(record.height));
      await gesture.moveTo(cellOf(tester, '설정').center);
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, [3]);
      expect(pillOf(tester), rectMoreOrLessEquals(cellOf(tester, '설정')));
    });

    testWidgets('끌어 놓은 칸으로 탭이 바뀌지 않으면 알약은 지금 칸으로 돌아온다',
        (tester) async {
      _useNarrowView(tester);
      final tapped = <int>[];
      await tester.pumpWidget(_app(bar(onTap: tapped.add)));
      final home = cellOf(tester, '홈');

      final gesture = await tester.startGesture(home.center);
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.moveTo(cellOf(tester, '마이 식단').center);
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, [2]);
      expect(pillOf(tester), rectMoreOrLessEquals(home));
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

      await tester.tap(_barItem('기록'));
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

      await tester.tap(_barItem('기록'));
      await tester.pump();
      expect(find.text('캘린더 누름 2'), findsOneWidget);
    });

    testWidgets('캘린더에서 날짜를 고르면 그 날짜로 홈 탭에 간다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      expect(find.text(_todayLabel()), findsOneWidget);

      await tester.tap(_barItem('기록'));
      await tester.pump();
      await tester.tap(find.text('3월 5일 고르기'));
      await tester.pump();
      expect(_currentTab(tester), MainTab.home);
      expect(find.text('홈 날짜 3/5'), findsOneWidget);
    });

    testWidgets('홈에서 홈 칸을 다시 누르면 오늘로 가고 맨 위로 올라간다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      await tester.tap(_barItem('기록'));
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

    group('기록 버튼 메뉴', () {
      Future<void> open(WidgetTester tester) async {
        await tester.tap(_recordButton());
        await tester.pumpAndSettle();
      }

      for (final scale in [1.0, 1.3]) {
        testWidgets('글자 $scale배: + 를 누르면 선택지 넷이 버튼 위로 펼쳐진다',
            (tester) async {
          _useNarrowView(tester);
          await tester.pumpWidget(_app(_shell(_Calls()), textScale: scale));
          expect(find.byType(InkWell).evaluate().isNotEmpty, isTrue);
          expect(_menuItem('음식 촬영'), findsNothing);
          expect(find.byTooltip('기록 추가'), findsOneWidget);

          await open(tester);
          expect(tester.takeException(), isNull);

          final button = tester.getRect(_recordButton());
          final search = tester.getRect(_menuPill('검색'));
          final album = tester.getRect(_menuPill('앨범에서 선택'));
          final label = tester.getRect(_menuPill('영양성분표 촬영'));
          final camera = tester.getRect(_menuPill('음식 촬영'));
          // 위에서부터 검색 · 앨범 · 성분표 · 음식. 음식 촬영이 버튼 바로 위 12,
          // 오른쪽 끝을 맞춘다.
          expect(search.bottom, lessThan(album.top));
          expect(album.bottom, lessThan(label.top));
          expect(label.bottom, lessThan(camera.top));
          expect(camera.bottom, moreOrLessEquals(button.top - AppSpacing.sm));
          expect(search.top, greaterThanOrEqualTo(0));
          for (final pill in [search, album, label, camera]) {
            expect(pill.right, button.right);
            expect(pill.left, greaterThanOrEqualTo(AppSpacing.md));
            expect(pill.height, greaterThanOrEqualTo(AppSizes.minTouch));
          }

          // 남은 사진 인식 횟수는 선택지 위 한 줄. 오늘이면 날짜 안내는 없다.
          final quota = tester.getRect(_menuItem(scanQuotaLabel(_quota)));
          expect(quota.bottom, lessThan(search.top));
          expect(find.textContaining('에 기록돼요'), findsNothing);

          // 같은 버튼이 닫는 버튼이 된다.
          expect(find.byTooltip('기록 추가'), findsNothing);
          expect(find.byTooltip('닫기'), findsOneWidget);
        });
      }

      for (final (name, status) in [
        ('남은 횟수', _quota),
        (
          '무제한',
          const NutritionScanQuotaStatus(
            isSubscribed: true,
            remaining: kFreeDailyScanLimit,
          ),
        ),
      ]) {
        testWidgets('사진 인식 횟수 안내($name)는 선택지 이름과 같은 진한 글자다', (tester) async {
          _useNarrowView(tester);
          await tester.pumpWidget(
            _app(_shell(_Calls(), fetchScanQuota: () async => status)),
          );
          await open(tester);
          final notice =
              tester.widget<Text>(_menuItem(scanQuotaLabel(status)));
          expect(notice.style!.color, AppColors.textStrong);
          expect(
            notice.style!.color,
            tester.widget<Text>(_menuItem('검색')).style!.color,
          );
        });
      }

      testWidgets('검색: 메뉴를 접고 홈에 시킨다. 탭은 그대로다', (tester) async {
        _useNarrowView(tester);
        final calls = _Calls();
        await tester.pumpWidget(_app(_shell(calls)));
        await tester.tap(_barItem('기록'));
        await tester.pump();

        await open(tester);
        await tester.tap(_menuItem('검색'));
        await tester.pumpAndSettle();
        expect(calls.search, 1);
        expect(calls.photo, 0);
        expect(_currentTab(tester), MainTab.calendar);
        expect(_menuItem('검색'), findsNothing);
        expect(find.byTooltip('기록 추가'), findsOneWidget);
      });

      testWidgets('음식 촬영·앨범에서 선택: 각자의 동작에 미리 조회한 횟수를 넘긴다',
          (tester) async {
        _useNarrowView(tester);
        final calls = _Calls();
        await tester.pumpWidget(_app(_shell(calls)));

        await open(tester);
        await tester.tap(_menuItem('음식 촬영'));
        await tester.pumpAndSettle();
        await open(tester);
        await tester.tap(_menuItem('앨범에서 선택'));
        await tester.pumpAndSettle();

        // 음식 촬영은 카메라로 바로, 앨범은 종류를 묻는 쪽(openAlbumRecord)으로.
        expect(calls.photoSources, [ImageSource.camera]);
        expect(await calls.photoQuotas.single, _quota);
        expect(await calls.albumQuotas.single, _quota);
        expect(calls.labelQuotas, isEmpty);
        expect(calls.search, 0);
      });

      testWidgets('영양성분표 촬영: 미리 조회한 횟수를 넘겨 홈에 시킨다', (tester) async {
        _useNarrowView(tester);
        final calls = _Calls();
        await tester.pumpWidget(_app(_shell(calls)));

        await open(tester);
        await tester.tap(_menuItem('영양성분표 촬영'));
        await tester.pumpAndSettle();

        expect(calls.labelQuotas, hasLength(1));
        expect(await calls.labelQuotas.single, _quota);
        expect(calls.photo, 0);
        expect(_menuItem('영양성분표 촬영'), findsNothing);
      });

      testWidgets('선택지마다 아이콘 색이 다르다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await open(tester);

        final pills = tester
            .widgetList<MenuPill>(
              find.descendant(
                of: find.byType(RecordMenu),
                matching: find.byType(MenuPill),
              ),
            )
            .toList();
        expect(pills.map((p) => p.label), [
          '검색',
          '앨범에서 선택',
          '영양성분표 촬영',
          '음식 촬영',
        ]);
        expect(pills.map((p) => p.iconColor).toSet(), hasLength(4));
        expect(pills.map((p) => p.iconFace).toSet(), hasLength(4));
      });

      testWidgets('덮개나 × 를 누르면 접히고, 펼친 동안 밑의 내용은 눌리지 않는다',
          (tester) async {
        _useNarrowView(tester);
        final calls = _Calls();
        await tester.pumpWidget(_app(_shell(calls)));

        await open(tester);
        // 덮개 밑의 버튼 자리를 눌러도 그 버튼은 눌리지 않고 메뉴만 접힌다.
        await tester.tapAt(
          tester.getCenter(find.text('홈 토스트 띄우기', skipOffstage: false)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppToastBar), findsNothing);
        expect(_menuItem('음식 촬영'), findsNothing);

        await open(tester);
        expect(_menuItem('음식 촬영'), findsOneWidget);
        await tester.tap(_recordButton());
        await tester.pumpAndSettle();
        expect(_menuItem('음식 촬영'), findsNothing);
        expect(calls.photo, 0);
        expect(calls.search, 0);

        // 접힌 뒤에는 밑의 내용이 다시 눌린다.
        await tester.tap(find.text('홈 토스트 띄우기'));
        await tester.pump();
        expect(find.byType(AppToastBar), findsOneWidget);
      });

      testWidgets('펼친 채 다른 칸을 누르면 접고 그 칸으로 간다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await open(tester);

        await tester.tap(_barItem('설정'));
        await tester.pumpAndSettle();
        expect(_currentTab(tester), MainTab.settings);
        expect(_menuItem('음식 촬영'), findsNothing);
        // 설정 탭에는 기록 버튼이 없다(접을 버튼도 없다).
        expect(find.byTooltip('기록 추가'), findsNothing);
        expect(find.byTooltip('닫기'), findsNothing);
      });

      testWidgets('뒤로 가기는 메뉴부터 접는다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await tester.tap(_barItem('마이 식단'));
        await tester.pump();
        await open(tester);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_menuItem('음식 촬영'), findsNothing);
        expect(_currentTab(tester), MainTab.myDiet);

        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(_currentTab(tester), MainTab.home);
      });

      testWidgets('오늘이 아닌 날을 보고 있으면 기록될 날짜를 알려 준다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await tester.tap(_barItem('기록'));
        await tester.pump();
        await tester.tap(find.text('3월 5일 고르기'));
        await tester.pump();

        await open(tester);
        final notice = recordDateNotice(DateTime(2026, 3, 5))!;
        expect(
          tester.getRect(_menuItem(notice)).bottom,
          lessThan(tester.getRect(_menuPill('검색')).top),
        );
      });

      testWidgets('작은 폰·가장 큰 글자에 안내 줄이 둘이어도 넘치지 않고 화면 안에 든다',
          (tester) async {
        // iPhone SE(375×667, 위 안전 영역 20), iOS 접근성 가장 큰 글자(약 3.1배).
        tester.view.physicalSize = const Size(750, 1334);
        tester.view.devicePixelRatio = 2;
        tester.view.padding = const FakeViewPadding(top: 20 * 2);
        tester.view.viewPadding = const FakeViewPadding(top: 20 * 2);
        addTearDown(tester.view.reset);
        final calls = _Calls();
        await tester.pumpWidget(_app(_shell(calls), textScale: 3.1));
        await tester.tap(_barItem('기록'));
        await tester.pump();
        await tester.tap(find.text('3월 5일 고르기'));
        await tester.pump();

        await open(tester);
        expect(tester.takeException(), isNull);
        // 안내 줄 둘(기록될 날짜 · 남은 횟수)과 선택지 넷이 모두 보인다.
        final notice = recordDateNotice(DateTime(2026, 3, 5))!;
        expect(tester.getRect(_menuItem(notice)).top, greaterThanOrEqualTo(20));
        expect(find.textContaining('무료 인식'), findsOneWidget);
        expect(
          tester.getRect(_menuPill('음식 촬영')).bottom,
          lessThanOrEqualTo(tester.getRect(_recordButton()).top),
        );
        // 줄어도 누름 영역은 최소 크기 이상이고, 줄어든 자리를 누르면 눌린다.
        for (final label in ['검색', '앨범에서 선택', '영양성분표 촬영', '음식 촬영']) {
          expect(
            tester.getRect(_menuPill(label)).height,
            greaterThanOrEqualTo(AppSizes.minTouch),
            reason: label,
          );
        }
        await tester.tap(_menuItem('영양성분표 촬영'));
        await tester.pumpAndSettle();
        expect(calls.labelQuotas, hasLength(1));
      });

      testWidgets('남은 횟수 조회가 실패하면 그 줄만 숨긴다', (tester) async {
        _useNarrowView(tester);
        final calls = _Calls();
        await tester.pumpWidget(
          _app(
            _shell(
              calls,
              fetchScanQuota: () => Future.error(Exception('오프라인')),
            ),
          ),
        );
        await open(tester);
        expect(tester.takeException(), isNull);
        expect(_menuItem('음식 촬영'), findsOneWidget);
        expect(find.textContaining('무료 인식'), findsNothing);

        // 사진 기록은 그대로 시킬 수 있다(홈이 기본값으로 이어 간다).
        await tester.tap(_menuItem('음식 촬영'));
        await tester.pumpAndSettle();
        expect(calls.photoSources, [ImageSource.camera]);
      });

      testWidgets('기록 버튼: 135도 돌아 × 가 되며 흰 면으로, 닫으면 거꾸로', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        expect(_recordButtonDegrees(tester), 0);
        expect(_recordButtonFace(tester), AppColors.recordButton);

        await tester.tap(_recordButton());
        await tester.pump();
        var last = 0.0;
        for (var i = 0; i < 6; i++) {
          await tester.pump(AppMotion.recordButtonTurn ~/ 6);
          final degrees = _recordButtonDegrees(tester);
          // 한 방향으로만 돌고 넘치지 않는다.
          expect(degrees, inInclusiveRange(last, 135.001));
          // 색은 회전과 같은 만큼 옮겨 간다.
          expect(
            _recordButtonFace(tester),
            isSameColorAs(
              Color.lerp(
                AppColors.recordButton,
                AppColors.recordButtonOpen,
                degrees / 135,
              )!,
            ),
          );
          last = degrees;
        }
        await tester.pumpAndSettle();
        expect(_recordButtonDegrees(tester), moreOrLessEquals(135));
        expect(_recordButtonFace(tester), AppColors.recordButtonOpen);

        await tester.tap(_recordButton());
        await tester.pump();
        await tester.pump(AppMotion.recordButtonTurn ~/ 3);
        expect(_recordButtonDegrees(tester), inExclusiveRange(0, 135));
        await tester.pumpAndSettle();
        expect(_recordButtonDegrees(tester), 0);
        expect(_recordButtonFace(tester), AppColors.recordButton);
      });

      testWidgets('기록 버튼: 도는 도중에 다시 누르면 그 자리에서 거꾸로 돌아온다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await tester.tap(_recordButton());
        await tester.pump();
        await tester.pump(AppMotion.recordButtonTurn ~/ 3);
        final turned = _recordButtonDegrees(tester);
        expect(turned, inExclusiveRange(0, 135));

        await tester.tap(_recordButton());
        await tester.pump();
        expect(_recordButtonDegrees(tester), moreOrLessEquals(turned));
        await tester.pump(AppMotion.recordButtonTurn ~/ 3);
        expect(_recordButtonDegrees(tester), inExclusiveRange(0, turned));
        await tester.pumpAndSettle();
        expect(_recordButtonDegrees(tester), 0);
        expect(_recordButtonFace(tester), AppColors.recordButton);
      });

      testWidgets('기록 버튼: 키보드 포커스가 오면 테마의 포커스 색을 그린다', (tester) async {
        _useNarrowView(tester);
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic);
        await tester.pumpWidget(_app(_shell(_Calls())));
        final icon = tester.element(find.descendant(
          of: _recordButton(),
          matching: find.byIcon(LucideIcons.plus),
        ));
        final focusColor = Theme.of(icon).focusColor;
        expect(_recordButtonOverlays(tester), isEmpty);

        Focus.of(icon).requestFocus();
        await tester.pumpAndSettle();
        expect(_recordButtonOverlays(tester), [isSameColorAs(focusColor)]);

        // 포커스가 있을 때 포인터를 올리거나 눌러도 다른 면은 더해지지 않는다.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(_recordButton()));
        await tester.pump(const Duration(milliseconds: 200));
        expect(_recordButtonOverlays(tester), [isSameColorAs(focusColor)]);
        await mouse.down(tester.getCenter(_recordButton()));
        await tester.pump(const Duration(milliseconds: 200));
        expect(_recordButtonOverlays(tester), [isSameColorAs(focusColor)]);
        await mouse.up();
        await tester.pumpAndSettle();
      });

      testWidgets('기록 버튼: 누르는 동안 물결·눌림 면을 그리지 않는다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        final gesture =
            await tester.startGesture(tester.getCenter(_recordButton()));
        await tester.pump(const Duration(milliseconds: 200));
        final ink = tester.widget<InkWell>(_recordButton());
        expect(ink.splashFactory, NoSplash.splashFactory);
        expect(_recordButtonOverlays(tester), isEmpty);
        // 손을 떼기 전에는 색도 그대로다.
        expect(_recordButtonFace(tester), AppColors.recordButton);
        await gesture.up();
        await tester.pumpAndSettle();
      });

      testWidgets('동작 줄이기: 움직임 없이 바로 펼치고 접는다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls()), reduceMotion: true));

        await tester.tap(_recordButton());
        await tester.pump();
        final button = tester.getRect(_recordButton());
        expect(
          tester.getRect(_menuPill('음식 촬영')).bottom,
          moreOrLessEquals(button.top - AppSpacing.sm),
        );
        // + 도 돌지 않고 바로 흰 면의 × 가 된다.
        expect(_recordButtonDegrees(tester), moreOrLessEquals(135));
        expect(_recordButtonFace(tester), AppColors.recordButtonOpen);

        // 한 프레임 만에 접힌다.
        await tester.tap(_recordButton());
        await tester.pump();
        expect(_menuItem('음식 촬영'), findsNothing);
      });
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
      testWidgets('글자 $scale배: 탭 안의 토스트는 바 바로 위 12에 뜨고 기록 버튼과 겹친다',
          (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls()), textScale: scale));
        await tester.tap(_inTab(find.text('홈 토스트 띄우기')));
        await tester.pump();

        final barTop = tester
                .getRect(find.ancestor(
                  of: _barItem('홈'),
                  matching: find.byType(InkWell),
                ))
                .top -
            AppSpacing.xxs;
        final button = tester.getRect(_recordButton());
        final toast = tester.getRect(find.byType(AppToastBar));
        expect(toast.bottom, moreOrLessEquals(barTop - AppSpacing.sm));
        // 기록 버튼도 바 위 12에 있어 토스트와 같은 줄에 놓인다.
        expect(button.bottom, moreOrLessEquals(toast.bottom));
        expect(toast.right, greaterThan(button.left));
      });
    }

    testWidgets('목록을 끝까지 내리면 마지막 줄이 기록 버튼 위로 올라온다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(_shell(_Calls())));
      final button = tester.getRect(
        find.ancestor(
          of: find.byIcon(LucideIcons.plus),
          matching: find.byType(InkWell),
        ),
      );

      // 내용은 바 밑으로 지나간다: 처음에는 화면 맨 아래까지 줄이 그려져 있다.
      final list = tester.getRect(find.byType(ListView));
      expect(list.bottom, 780);

      // 목록은 아직 그리지 않은 줄의 높이를 어림잡는다. 끝 위치가 한 번에
      // 정확히 나오지 않아, 더 움직이지 않을 때까지 끝으로 옮긴다.
      final position =
          tester.state<ScrollableState>(find.byType(Scrollable)).position;
      while (position.pixels < position.maxScrollExtent) {
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
      }
      final lastRow = tester.getRect(find.text('홈 줄 39'));
      expect(lastRow.bottom, lessThanOrEqualTo(button.top));
    });

    group('설정 탭의 기록 버튼', () {
      /// 메뉴바의 흰 알약 위쪽.
      double barTop(WidgetTester tester) =>
          tester
              .getRect(find.ancestor(
                of: _barItem('홈'),
                matching: find.byType(InkWell),
              ))
              .top -
          AppSpacing.xxs;

      Future<void> toEnd(WidgetTester tester) async {
        final position = tester
            .state<ScrollableState>(_inTab(find.byType(Scrollable)).first)
            .position;
        while (position.pixels < position.maxScrollExtent) {
          position.jumpTo(position.maxScrollExtent);
          await tester.pump();
        }
      }

      testWidgets('설정 탭에서는 숨고, 다른 탭으로 가면 다시 보인다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        final whole = tester.getRect(find.byType(AppTabBar));
        final button = tester.getRect(_recordButton());

        await tester.tap(_barItem('설정'));
        await tester.pumpAndSettle();
        expect(_currentTab(tester), MainTab.settings);
        expect(find.byTooltip('기록 추가'), findsNothing);
        expect(find.bySemanticsLabel('기록 추가'), findsNothing);
        // 메뉴바는 높이·자리를 바꾸지 않는다.
        expect(tester.getRect(find.byType(AppTabBar)), whole);

        for (final tab in ['마이 식단', '기록', '홈']) {
          await tester.tap(_barItem(tab));
          await tester.pumpAndSettle();
          expect(find.byTooltip('기록 추가'), findsOneWidget, reason: tab);
          expect(tester.getRect(_recordButton()), button, reason: tab);
          await tester.tap(_barItem('설정'));
          await tester.pumpAndSettle();
          expect(find.byTooltip('기록 추가'), findsNothing, reason: tab);
        }
      });

      testWidgets('설정 목록은 바 바로 위까지 내려오고, 토스트는 바 위 12에 뜬다',
          (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await tester.tap(_barItem('설정'));
        await tester.pumpAndSettle();

        await toEnd(tester);
        final lastRow = tester.getRect(find.text('설정 줄 39'));
        expect(lastRow.bottom, moreOrLessEquals(barTop(tester)));

        await tester.drag(
          _inTab(find.byType(ListView)).first,
          const Offset(0, 5000),
        );
        await tester.pumpAndSettle();
        await tester.tap(_inTab(find.text('설정 토스트 띄우기')));
        await tester.pump();
        expect(
          tester.getRect(find.byType(AppToastBar)).bottom,
          moreOrLessEquals(barTop(tester) - AppSpacing.sm),
        );
      });

      testWidgets('설정을 다녀와도 끝까지 내린 다른 탭의 자리는 그대로다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await toEnd(tester);
        final before = tester.getRect(find.text('홈 줄 39'));

        await tester.tap(_barItem('설정'));
        await tester.pumpAndSettle();
        await tester.tap(_barItem('홈'));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('홈 줄 39')), before);
      });

      testWidgets('설정 탭을 다녀와도 홈의 토스트는 같은 바 위 12에 뜬다',
          (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(_shell(_Calls())));
        await tester.tap(_barItem('설정'));
        await tester.pumpAndSettle();
        await tester.tap(_barItem('홈'));
        await tester.pumpAndSettle();
        await tester.tap(_inTab(find.text('홈 토스트 띄우기')));
        await tester.pump();
        expect(
          tester.getRect(find.byType(AppToastBar)).bottom,
          moreOrLessEquals(barTop(tester) - AppSpacing.sm),
        );
      });
    });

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
      await tester.tap(_barItem('기록'));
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
      await tester.tap(_barItem('기록'));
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
    Widget realShell({
      Stream<HomeWidgetAction>? actions,
      Future<NutritionScanQuotaStatus> Function()? fetchScanQuota,
      bool guide = false,
    }) =>
        MainTabShell(
          // 테스트의 빈 계정은 목표도 기록도 없어 불꽃이 안내가 뜬다. 안내를 보는
          // 테스트만 켠다.
          shouldShowHomeGuide: () => guide,
          markHomeGuideSeen: () {},
          tabBuilder: (context, tab, scope) => tab == MainTab.settings
              ? const Scaffold(body: Center(child: Text('가짜 설정')))
              : buildMainTab(context, tab, scope),
          widgetActions: actions ?? const Stream.empty(),
          takeInitialWidgetAction: () async => null,
          fetchScanQuota: fetchScanQuota,
        );

    /// 사진 인식 화면(성분표·음식 분석) 대신 끼우는 가짜 화면. 열린 화면의
    /// 종류·출처를 모으고, '가짜 결과'를 누르면 [result]를 돌려주며 닫힌다.
    List<(PhotoRecordKind, ImageSource)> fakeScanScreens({Object? result}) {
      final opened = <(PhotoRecordKind, ImageSource)>[];
      CalorieDashboardPage.debugScanScreen = (kind, source) {
        opened.add((kind, source));
        return Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context, result),
                child: const Text('가짜 결과'),
              ),
            ),
          ),
        );
      };
      addTearDown(() => CalorieDashboardPage.debugScanScreen = null);
      return opened;
    }

    Future<void> tapMenu(WidgetTester tester, String label) async {
      await tester.tap(_recordButton());
      await tester.pumpAndSettle();
      await tester.tap(_menuItem(label));
      await tester.pumpAndSettle();
    }

    testWidgets("목표 없는 카드: 정보 글자는 700이고 '굵은 텍스트'·글자 크기 설정이 kcal 까지 닿는다",
        (tester) async {
      _useNarrowView(tester);
      final kcal = find.textContaining(' kcal', findRichText: true).first;

      await tester.pumpWidget(_app(realShell()));
      await tester.pumpAndSettle();
      final drawn = drawnText(tester);
      expect(
        drawn.keys,
        containsAll(['오늘 먹은 칼로리', 'kcal', '탄수화물 0g', '이번 주', '아직 기록이 없어요']),
      );
      expect(drawnThinnerThan(tester, AppFontWeight.semibold), isEmpty);
      final thin = drawnThinnerThan(tester, AppFontWeight.bold).keys.toSet();
      expect(thin, {
        '내 몸에 맞는 하루 목표를 계산해드려요',
        '음식 사진 한 장이면 칼로리를 계산해요',
        // 안 고른 요일(홈은 오늘을 고른 채 열린다).
        for (final (i, day) in '일월화수목금토'.split('').indexed)
          if (i != DateTime.now().weekday % 7) day,
        // 안 고른 탭.
        '기록',
        '마이 식단',
        '설정',
      });
      final height = tester.getSize(kcal).height;

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(realShell(), textScale: 1.25));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(kcal).height, greaterThan(height * 1.2));

      useBoldText(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(realShell()));
      await tester.pumpAndSettle();
      expect(drawnThinnerThan(tester, AppFontWeight.bold), isEmpty);
    });

    testWidgets('불꽃이 안내가 실제 주간 줄과 목표 버튼을 짚는다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell(guide: true)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      Rect hole() => (tester
              .widget<CustomPaint>(
                find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is ScrimHolePainter,
                ),
              )
              .painter! as ScrimHolePainter)
          .hole
          .outerRect;

      // ① 주간 줄. 목표도 기록도 없는 계정도 처음부터 일반 홈이다.
      expect(find.text(keepAll('반가워, 난 불꽃이야!\n기록한 날마다 불씨가 켜져')), findsOneWidget);
      expect(hole(), tester.getRect(find.byType(WeekFlameStrip)).inflate(8));

      // ② 목표 없는 카드의 버튼. 밤색 카드 위 흰 면이다.
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      final goalButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '내 목표 계산하기'),
      );
      expect(
        goalButton.style!.backgroundColor!.resolve(const {}),
        AppColors.bgSurface,
      );
      expect(
        goalButton.style!.textStyle!.resolve(const {})!.fontWeight,
        AppFontWeight.heavy,
      );
      expect(
        hole(),
        tester
            .getRect(find.widgetWithText(FilledButton, '내 목표 계산하기'))
            .inflate(6),
      );

      // ③ 기록 버튼.
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(hole(), tester.getRect(find.byTooltip('기록 추가')).inflate(8));
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(HomeGuideOverlay), findsNothing);
    });

    testWidgets('사진으로 기록 배너는 식사 카드처럼 타일 없이 40 칸에 불꽃이 카메라를 둔다', (tester) async {
      // Figma 29절 B. 빈 계정은 사진으로 기록한 적이 없어 배너가 보인다.
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell()));
      await tester.pump();
      expect(tester.takeException(), isNull);

      expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
      final camera = find.byType(FlameCameraIcon);
      expect(camera, findsOneWidget);
      expect(
        tester.getSize(camera),
        Size(
          AppSizes.photoBannerCamera,
          AppSizes.photoBannerCamera / FlameCameraIcon.aspectRatio,
        ),
      );
      // 타일(바탕 있는 Container)은 없고, 칸은 식사 카드와 같은 40이다.
      expect(
        find.ancestor(
          of: camera,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                (w.decoration as BoxDecoration?)?.color ==
                    AppColors.bgIconTile,
          ),
        ),
        findsNothing,
      );
      final slot = find
          .ancestor(of: camera, matching: find.byType(SizedBox))
          .first;
      expect(tester.getSize(slot), const Size.square(AppSizes.mealIconTile));
      expect(tester.getCenter(camera), tester.getCenter(slot));
    });

    testWidgets('머리줄은 날짜 이동만, 기록 버튼은 메뉴바의 하나뿐, 탭 영역 48', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell(), textScale: 1.3));
      await tester.pump();
      expect(tester.takeException(), isNull);

      expect(find.byTooltip('설정'), findsNothing);
      expect(find.byTooltip('알림 설정'), findsNothing);
      expect(_inTab(find.text('캘린더')), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(_recordButton(), findsOneWidget);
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
      await tester.tap(_barItem('기록'));
      await tester.pumpAndSettle();
      expect(
        find.text('${yesterday.year}년 ${yesterday.month}월'),
        findsOneWidget,
      );
    });

    testWidgets('머리줄 화살표는 날짜와 꼬리표 글자가 바뀌어도 제자리에 있다', (tester) async {
      final now = DateTime.now();
      final dates = [
        now, // 꼬리표가 '오늘'
        DateTime(now.year - 1, 1, 1), // 가장 짧은 날짜
        DateTime(now.year - 1, 12, 28), // 가장 긴 날짜
      ];
      for (final (width, scale) in [(320.0, 1.25), (360.0, 1.0), (430.0, 1.0)]) {
        _useNarrowView(tester);
        tester.view.physicalSize = Size(width * 3, 2340);
        final date = SelectedDateNotifier(now);
        addTearDown(date.dispose);
        await tester.pumpWidget(
          _app(
            CalorieDashboardPage(key: UniqueKey(), selectedDate: date),
            textScale: scale,
          ),
        );
        await tester.pump();

        (double, double) arrows() => (
          tester.getCenter(find.byTooltip('이전 날')).dx,
          tester.getCenter(find.byTooltip('다음 날')).dx,
        );
        final first = arrows();
        expect((first.$1 + first.$2) / 2, moreOrLessEquals(width / 2));
        for (final d in dates) {
          date.value = d;
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('${d.month}.${d.day}'), findsOneWidget);
          expect(arrows(), first, reason: '$width × $scale, $d');
        }
      }
    });

    testWidgets('기록 버튼 → 검색 → 식사 고르기 → 검색 화면이 메뉴바를 덮는다',
        (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(realShell()));
      await tester.pump();
      await tester.tap(_barItem('기록'));
      await tester.pump();

      await tester.tap(_recordButton());
      await tester.pumpAndSettle();
      // Firebase 가 없어 남은 횟수 조회가 실패하면 그 줄은 숨긴다.
      expect(find.textContaining('무료 인식'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(_menuItem('검색'));
      await tester.pumpAndSettle();
      expect(find.text('어느 식사에 기록할까요?'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('점심')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppTabBar), findsNothing);
      expect(find.text('점심'), findsOneWidget);
      expect(find.text('기록 완료'), findsOneWidget);
    });

    testWidgets('기록 버튼 → 음식 촬영: 무료 횟수를 다 썼으면 바로 가지 않고 안내 시트를 띄운다',
        (tester) async {
      _useNarrowView(tester);
      const exhausted =
          NutritionScanQuotaStatus(isSubscribed: false, remaining: 0);
      await tester.pumpWidget(
        _app(realShell(fetchScanQuota: () async => exhausted)),
      );
      await tester.pump();

      await tester.tap(_recordButton());
      await tester.pumpAndSettle();
      expect(_menuItem(scanQuotaLabel(exhausted)), findsOneWidget);

      await tester.tap(_menuItem('음식 촬영'));
      await tester.pumpAndSettle();
      expect(find.text('사진으로 기록하기'), findsOneWidget);
      expect(find.byType(ScanQuotaExhaustedNotice), findsOneWidget);
      expect(find.byType(ScanSourceOption), findsNothing);
    });

    testWidgets('기록 버튼 → 영양성분표 촬영: 무료 횟수를 다 썼으면 카메라 대신 안내 시트를 띄운다',
        (tester) async {
      _useNarrowView(tester);
      const exhausted =
          NutritionScanQuotaStatus(isSubscribed: false, remaining: 0);
      final opened = fakeScanScreens();
      await tester.pumpWidget(
        _app(realShell(fetchScanQuota: () async => exhausted)),
      );
      await tester.pump();

      await tapMenu(tester, '영양성분표 촬영');
      expect(find.text('사진으로 기록하기'), findsOneWidget);
      expect(find.byType(ScanQuotaExhaustedNotice), findsOneWidget);

      // 안내를 닫아도 카메라(성분표 화면)는 열리지 않는다.
      await tester.tapAt(const Offset(180, 100));
      await tester.pumpAndSettle();
      expect(find.byType(ScanQuotaExhaustedNotice), findsNothing);
      expect(opened, isEmpty);
    });

    testWidgets('기록 버튼 → 영양성분표 촬영: 카메라로 성분표를 열고, 돌려받은 음식을 고른 식사에 기록한다',
        (tester) async {
      _useNarrowView(tester);
      const food = FoodRecord(name: '단백질바', carb: 20, protein: 15, fat: 7);
      final opened = fakeScanScreens(result: food);
      // Firebase 가 없어 남은 횟수 조회는 실패한다. 그래도 하루 무료 횟수로 보고
      // 이어 간다(실제 한도는 서버가 막는다).
      await tester.pumpWidget(_app(realShell()));
      await tester.pump();

      await tapMenu(tester, '영양성분표 촬영');
      expect(opened, [(PhotoRecordKind.nutritionLabel, ImageSource.camera)]);

      await tester.tap(find.text('가짜 결과'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('점심')),
      );
      await tester.pump();
      expect(find.text('점심에 기록했어요'), findsOneWidget);
    });

    testWidgets('영양성분표 화면에서 기록 없이 나오면 식사를 묻지 않는다', (tester) async {
      _useNarrowView(tester);
      fakeScanScreens();
      await tester.pumpWidget(_app(realShell()));
      await tester.pump();

      await tapMenu(tester, '영양성분표 촬영');
      await tester.tap(find.text('가짜 결과'));
      await tester.pumpAndSettle();
      expect(find.text('가짜 결과'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('기록 버튼 → 앨범에서 선택: 종류를 묻고, 고른 종류의 화면을 앨범으로 연다',
        (tester) async {
      _useNarrowView(tester);
      const food = FoodRecord(name: '그래놀라', carb: 30, protein: 5, fat: 6);
      final opened = fakeScanScreens(result: food);
      await tester.pumpWidget(_app(realShell(fetchScanQuota: () async => _quota)));
      await tester.pump();

      await tapMenu(tester, '앨범에서 선택');
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('앨범에서 선택')),
        findsOneWidget,
      );
      expect(find.byType(SheetOption), findsNWidgets(2));
      expect(opened, isEmpty);

      // 영양성분표 → 앨범으로 성분표 화면 → 돌려받은 음식을 고른 식사에 기록.
      await tester.tap(find.text('영양성분표'));
      await tester.pumpAndSettle();
      expect(opened, [(PhotoRecordKind.nutritionLabel, ImageSource.gallery)]);
      await tester.tap(find.text('가짜 결과'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(BottomSheet), matching: find.text('점심')),
      );
      await tester.pump();
      expect(find.text('점심에 기록했어요'), findsOneWidget);
    });

    testWidgets('앨범에서 선택 → 음식 사진: 음식 분석 화면을 앨범으로 연다', (tester) async {
      _useNarrowView(tester);
      final opened = fakeScanScreens();
      await tester.pumpWidget(_app(realShell(fetchScanQuota: () async => _quota)));
      await tester.pump();

      await tapMenu(tester, '앨범에서 선택');
      await tester.tap(find.text('음식 사진'));
      await tester.pumpAndSettle();
      expect(opened, [(PhotoRecordKind.foodPhoto, ImageSource.gallery)]);

      // 분석 없이 나오면 아무것도 기록하지 않는다.
      await tester.tap(find.text('가짜 결과'));
      await tester.pumpAndSettle();
      expect(find.text('가짜 결과'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('앨범에서 선택 → 음식 사진: 분석 결과의 음식을 고른 식사에 넣는다', (tester) async {
      _useNarrowView(tester);
      // 음식 분석 화면은 식사 id 로 돌려준다. id 를 알도록 오늘 식사를 먼저 둔다.
      final lunch = MealEntry(id: 'test-lunch', name: '점심', isFixed: true);
      FirestoreService.saveMealsForDate(
        DateTime.now(),
        [MealEntry(name: '아침', isFixed: true), lunch],
        goalKcal: null,
      );
      addTearDown(FirestoreService.debugReset);
      const food = FoodRecord(name: '비빔밥', carb: 80, protein: 15, fat: 12);
      final opened = fakeScanScreens(
        result: FoodPhotoLogResult(mealId: lunch.id, foods: const [food]),
      );
      await tester.pumpWidget(_app(realShell(fetchScanQuota: () async => _quota)));
      await tester.pump();

      await tapMenu(tester, '앨범에서 선택');
      await tester.tap(find.text('음식 사진'));
      await tester.pumpAndSettle();
      expect(opened, [(PhotoRecordKind.foodPhoto, ImageSource.gallery)]);

      await tester.tap(find.text('가짜 결과'));
      await tester.pump();
      expect(find.text('점심에 기록했어요'), findsOneWidget);
      expect(
        FirestoreService.loadMealsForDate(DateTime.now())
            .singleWhere((m) => m.id == lunch.id)
            .foods
            .map((f) => f.name),
        ['비빔밥'],
      );
    });

    testWidgets('앨범에서 선택: 무료 횟수를 다 썼으면 종류 대신 안내만 보이고 앨범을 열지 않는다',
        (tester) async {
      _useNarrowView(tester);
      const exhausted =
          NutritionScanQuotaStatus(isSubscribed: false, remaining: 0);
      final opened = fakeScanScreens();
      await tester.pumpWidget(
        _app(realShell(fetchScanQuota: () async => exhausted)),
      );
      await tester.pump();

      await tapMenu(tester, '앨범에서 선택');
      expect(find.byType(ScanQuotaExhaustedNotice), findsOneWidget);
      expect(find.byType(SheetOption), findsNothing);

      await tester.tapAt(const Offset(180, 100));
      await tester.pumpAndSettle();
      expect(find.byType(ScanQuotaExhaustedNotice), findsNothing);
      expect(opened, isEmpty);
    });

    testWidgets('앨범에서 선택: 구독을 열 수 있는 기기면 다 쓴 안내의 "구독하기"가 시트를 닫고 구독 화면을 연다',
        (tester) async {
      debugPaywallAvailableOverride = true;
      addTearDown(() => debugPaywallAvailableOverride = null);
      _useNarrowView(tester);
      const exhausted =
          NutritionScanQuotaStatus(isSubscribed: false, remaining: 0);
      final opened = fakeScanScreens();
      await tester.pumpWidget(
        _app(realShell(fetchScanQuota: () async => exhausted)),
      );
      await tester.pump();

      await tapMenu(tester, '앨범에서 선택');
      final subscribe = find.descendant(
        of: find.byType(ScanQuotaExhaustedNotice),
        matching: find.text('구독하기'),
      );
      expect(subscribe, findsOneWidget);
      await tester.tap(subscribe);
      await tester.pumpAndSettle();
      expect(find.byType(ScanQuotaExhaustedNotice), findsNothing);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(opened, isEmpty);
    });

    testWidgets('홈 화면 위젯의 사진 버튼은 촬영·앨범을 고르는 시트부터 연다', (tester) async {
      _useNarrowView(tester);
      final actions = StreamController<HomeWidgetAction>();
      addTearDown(actions.close);
      await tester.pumpWidget(_app(realShell(actions: actions.stream)));
      await tester.pump();

      actions.add(HomeWidgetAction.openPhoto);
      await tester.pumpAndSettle();
      expect(find.text('사진으로 기록하기'), findsOneWidget);
      expect(find.text('사진 촬영'), findsOneWidget);
      expect(find.text('앨범에서 선택'), findsOneWidget);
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
