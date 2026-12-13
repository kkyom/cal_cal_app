import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'calendar_tab_screen.dart';
import 'calorie_dashboard.dart';
import 'firestore_service.dart';
import 'food_search_warmup.dart';
import 'home_tab.dart';
import 'home_widget_service.dart';
import 'my_diet_screen.dart';
import 'settings_screen.dart';
import 'widgets/widgets.dart';

/// 하단 메뉴바로 오가는 화면. 가운데 "기록" 칸은 화면이 아니라 시트라 없다.
enum MainTab { home, calendar, myDiet, settings }

/// 탭 화면을 만들 때 셸이 넘기는 것.
class MainShellScope {
  const MainShellScope({
    required this.selectedDate,
    required this.home,
    required this.showDayOnHome,
  });

  /// 홈과 캘린더가 함께 보는 날짜.
  final SelectedDateNotifier selectedDate;

  /// 홈 탭(대시보드)에 일을 시킬 때. 마이 식단 탭의 기록도 여기를 거친다.
  final HomeTabController home;

  /// 그 날짜로 바꾸고 홈 탭으로 간다(캘린더에서 날짜를 눌렀을 때).
  final ValueChanged<DateTime> showDayOnHome;
}

typedef MainTabBuilder = Widget Function(
  BuildContext context,
  MainTab tab,
  MainShellScope scope,
);

/// 실제 앱의 탭 화면.
Widget buildMainTab(BuildContext context, MainTab tab, MainShellScope scope) {
  switch (tab) {
    case MainTab.home:
      return CalorieDashboardPage(
        selectedDate: scope.selectedDate,
        homeController: scope.home,
      );
    case MainTab.calendar:
      // 기록이 바뀌면(이 기기·다른 기기) 달성 점을 다시 그린다.
      return StreamBuilder<void>(
        stream: FirestoreService.changes,
        builder: (context, _) => CalendarTabScreen(
          selectedDate: scope.selectedDate,
          onDaySelected: scope.showDayOnHome,
          markKindFor: achievementMarkKind,
        ),
      );
    case MainTab.myDiet:
      return MyDietScreen(
        onRecord: (record) async {
          await scope.home.actions?.recordFood(
            record,
            method: AnalyticsService.logMethodMyDiet,
          );
        },
      );
    case MainTab.settings:
      return const SettingsScreen();
  }
}

/// 로그인한 사용자의 최상위 화면: 탭 내용 + 하단 메뉴바.
///
/// - 탭 내용은 처음 열 때 만들고, 그 뒤로는 [IndexedStack]에 남겨 스크롤·입력
///   상태를 유지한다.
/// - 탭 위로 여는 화면(검색·상세·목표 수정 등)은 앱의 루트 Navigator 로 push 해
///   메뉴바를 덮고, 메뉴바 높이만큼 띄우는 [AppToastScope] 밖에 놓인다.
class MainTabShell extends StatefulWidget {
  const MainTabShell({
    super.key,
    this.tabBuilder = buildMainTab,
    this.widgetActions,
    this.takeInitialWidgetAction,
  });

  final MainTabBuilder tabBuilder;

  /// 홈 화면 위젯 탭. 테스트에서 바꿔 넣는다(기본: [HomeWidgetService.actions]).
  final Stream<HomeWidgetAction>? widgetActions;

  /// 위젯이 앱을 처음 띄웠을 때의 동작(기본: [HomeWidgetService.takeInitialAction]).
  final Future<HomeWidgetAction?> Function()? takeInitialWidgetAction;

  @override
  State<MainTabShell> createState() => MainTabShellState();
}

class MainTabShellState extends State<MainTabShell> {
  static const List<AppTabBarItem> _items = [
    AppTabBarItem(icon: Icons.home_outlined, label: '홈'),
    AppTabBarItem(icon: Icons.calendar_month_outlined, label: '캘린더'),
    AppTabBarItem(icon: Icons.add, label: '기록', isAction: true),
    AppTabBarItem(icon: Icons.star_border, label: '마이 식단'),
    AppTabBarItem(icon: Icons.settings_outlined, label: '설정'),
  ];

  /// 메뉴바 칸 번호 → 탭. null 은 가운데 "기록"(시트).
  static const List<MainTab?> _tabOfItem = [
    MainTab.home,
    MainTab.calendar,
    null,
    MainTab.myDiet,
    MainTab.settings,
  ];

  MainTab _tab = MainTab.home;
  final Set<MainTab> _opened = {MainTab.home};
  final SelectedDateNotifier _date = SelectedDateNotifier(DateTime.now());
  final HomeTabController _home = HomeTabController();
  late final MainShellScope _scope = MainShellScope(
    selectedDate: _date,
    home: _home,
    showDayOnHome: _showDayOnHome,
  );
  StreamSubscription<HomeWidgetAction>? _widgetSub;

  /// 홈 밖 탭의 스크롤. 탭마다 [PrimaryScrollController]로 내려 주어, 탭 화면의
  /// 세로 목록(controller 를 지정하지 않은 것)이 저절로 이것을 쓴다. 같은 탭을
  /// 다시 누르면 맨 위로 올린다. 홈은 자기 컨트롤러를 [HomeTabActions]로 올린다.
  final Map<MainTab, ScrollController> _tabScrolls = {
    for (final tab in MainTab.values)
      if (tab != MainTab.home) tab: ScrollController(),
  };

  MainTab get currentTab => _tab;

  @override
  void initState() {
    super.initState();
    // 홈 화면 위젯 탭: 앱이 실행 중이면 스트림으로, 위젯이 앱을 처음 띄웠으면
    // 첫 프레임 뒤에 한 번 처리한다.
    _widgetSub = (widget.widgetActions ?? HomeWidgetService.actions)
        .listen(_handleWidgetAction);
    // 검색 함수가 내려가 있으면 첫 검색이 느리다. 앱이 뜰 때와 백그라운드에서
    // 돌아올 때 미리 깨워 둔다.
    FoodSearchWarmup.attach();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final take =
          widget.takeInitialWidgetAction ?? HomeWidgetService.takeInitialAction;
      final action = await take();
      if (action != null && mounted) _handleWidgetAction(action);
    });
  }

  @override
  void dispose() {
    FoodSearchWarmup.detach();
    _widgetSub?.cancel();
    _date.dispose();
    for (final c in _tabScrolls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _selectTab(MainTab tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
  }

  void _onItemTap(int index) {
    final tab = _tabOfItem[index];
    if (tab == null) {
      // 화면을 바꾸지 않고 지금 탭 위에 시트만 연다. 기록은 홈의 날짜에 들어간다.
      unawaited(_home.actions?.openRecordSheet());
      return;
    }
    if (tab == _tab) {
      // 지금 탭을 다시 누르면 맨 위로(제목 줄이 다시 보인다). 홈은 오늘로도 간다.
      if (tab == MainTab.home) {
        _date.goToToday();
        _home.actions?.scrollToTop();
      } else {
        _scrollToTop(_tabScrolls[tab]);
      }
      return;
    }
    _selectTab(tab);
  }

  void _scrollToTop(ScrollController? controller) {
    if (controller == null || !controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildTab(BuildContext context, MainTab tab) {
    final child = widget.tabBuilder(context, tab, _scope);
    final scroll = _tabScrolls[tab];
    if (scroll == null) return child;
    return PrimaryScrollController(controller: scroll, child: child);
  }

  void _showDayOnHome(DateTime day) {
    _date.value = day;
    _selectTab(MainTab.home);
  }

  /// 위젯에서 들어오면 홈 탭의 오늘로 옮기고, 사진 버튼이었으면 사진 기록을 연다.
  /// 다른 화면(검색, 목표 편집, 시트 등)이 위에 떠 있으면 입력을 잃지 않도록
  /// 건드리지 않는다.
  void _handleWidgetAction(HomeWidgetAction action) {
    unawaited(
      AnalyticsService.logWidgetTap(
        action: action == HomeWidgetAction.openPhoto ? 'photo' : 'today',
      ),
    );
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _date.goToToday();
    _selectTab(MainTab.home);
    if (action == HomeWidgetAction.openPhoto) {
      unawaited(_home.actions?.openPhotoRecord());
    }
  }

  @override
  Widget build(BuildContext context) {
    final barHeight = AppTabBar.heightFor(MediaQuery.textScalerOf(context));
    return PopScope(
      // 홈이 아닌 탭에서 뒤로 가기는 홈으로, 홈에서는 앱을 나간다.
      canPop: _tab == MainTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(MainTab.home);
      },
      child: Scaffold(
        body: AppToastScope(
          bottomInset: barHeight,
          child: IndexedStack(
            index: _tab.index,
            children: [
              for (final tab in MainTab.values)
                _opened.contains(tab)
                    ? TickerMode(
                        enabled: tab == _tab,
                        child: KeyedSubtree(
                          key: ValueKey(tab),
                          child: _buildTab(context, tab),
                        ),
                      )
                    : const SizedBox.shrink(),
            ],
          ),
        ),
        bottomNavigationBar: AppTabBar(
          items: _items,
          selectedIndex: _tabOfItem.indexOf(_tab),
          onTap: _onItemTap,
        ),
      ),
    );
  }
}
