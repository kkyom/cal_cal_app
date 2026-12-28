import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'analytics_service.dart';
import 'auth_service.dart';
import 'calendar_tab_screen.dart';
import 'calorie_dashboard.dart';
import 'firestore_service.dart';
import 'flame_dex.dart';
import 'flame_dex_screen.dart';
import 'flame_report_open.dart';
import 'food_search_warmup.dart';
import 'home_tab.dart';
import 'home_widget_service.dart';
import 'meal_picker_sheet.dart';
import 'my_diet_screen.dart';
import 'nutrition_scan_quota.dart';
import 'paywall_screen.dart';
import 'pro_access.dart';
import 'settings_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 하단 메뉴바로 오가는 화면. 메뉴바 위 기록 버튼(+)은 화면이 아니라 메뉴라 없다.
enum MainTab { home, calendar, myDiet, settings }

/// 탭 화면을 만들 때 셸이 넘기는 것.
class MainShellScope {
  const MainShellScope({
    required this.selectedDate,
    required this.home,
    required this.showDayOnHome,
    required this.guideTargets,
    required this.replayHomeGuide,
  });

  /// 홈과 캘린더가 함께 보는 날짜.
  final SelectedDateNotifier selectedDate;

  /// 홈 탭(대시보드)에 일을 시킬 때. 마이 식단 탭의 기록도 여기를 거친다.
  final HomeTabController home;

  /// 그 날짜로 바꾸고 홈 탭으로 간다(캘린더에서 날짜를 눌렀을 때).
  final ValueChanged<DateTime> showDayOnHome;

  /// 불꽃이 안내가 짚을 홈 안의 자리. 홈이 주간 줄·목표 버튼에 키를 단다.
  final HomeGuideTargets guideTargets;

  /// 홈 탭으로 가서 불꽃이 안내를 처음부터 다시 보여 준다(설정의 "다시 보기").
  final VoidCallback replayHomeGuide;
}

/// 첫 홈에서 불꽃이 안내를 띄울지: 이 계정이 아직 안내를 본 적이 없거나, 웰컴
/// 로그인 시트로 방금 로그인했다([AuthService.takeSheetSignIn]). 목표·기록과는
/// 상관없다. 목표가 있으면 목표 버튼이 화면에 없어 그 단계만 건너뛴다.
///
/// 로그인 표시는 안내를 띄우든 말든 여기서 꺼내 지운다. 남겨 두면 나중에 다른
/// 계정의 첫 홈에서 잘못 쓰인다.
bool shouldShowHomeGuide() {
  final signedInFromSheet = AuthService.takeSheetSignIn();
  return signedInFromSheet || !FirestoreService.loadHomeGuideSeen();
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
        guideTargets: scope.guideTargets,
      );
    case MainTab.calendar:
      // 기록이 바뀌면(이 기기·다른 기기) 달성 점을 다시 그린다. 구독 상태도
      // 같은 스트림으로 오고, 디버그 구독 스위치는 따로 듣는다.
      return ValueListenableBuilder<bool>(
        valueListenable: debugProOverride,
        builder: (context, _, _) => StreamBuilder<void>(
          stream: FirestoreService.changes,
          builder: (context, _) => CalendarTabScreen(
            selectedDate: scope.selectedDate,
            onDaySelected: scope.showDayOnHome,
            markKindFor: achievementMarkKind,
            intakeKcalFor: recordedIntakeKcal,
            dex: readFlameDex(),
            onDexOpened: FirestoreService.markFlameDexSeen,
            isPro: isProUser(),
            dayIntakeFor: recordedDayIntake,
            reportDayFor: recordedReportDay,
            reportGoals: currentReportGoals(),
          ),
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
      return SettingsScreen(
        onReplayGuide: scope.replayHomeGuide,
        onEditGoal: () async => scope.home.actions?.openGoalEdit(),
      );
  }
}

/// 로그인한 사용자의 최상위 화면: 탭 내용 + 하단 메뉴바.
///
/// - 탭 내용은 처음 열 때 만들고, 그 뒤로는 [IndexedStack]에 남겨 스크롤·입력
///   상태를 유지한다.
/// - 탭 위로 여는 화면(검색·상세·목표 수정 등)은 앱의 루트 Navigator 로 push 해
///   메뉴바를 덮고, 토스트를 메뉴바 위로 띄우는 [AppToastScope] 밖에 놓인다.
class MainTabShell extends StatefulWidget {
  const MainTabShell({
    super.key,
    this.tabBuilder = buildMainTab,
    this.widgetActions,
    this.takeInitialWidgetAction,
    this.fetchScanQuota,
    this.shouldShowHomeGuide,
    this.markHomeGuideSeen,
    this.reopenPaywall,
    this.readDex,
    this.meetSanta,
  });

  final MainTabBuilder tabBuilder;

  /// 홈 화면 위젯 탭. 테스트에서 바꿔 넣는다(기본: [HomeWidgetService.actions]).
  final Stream<HomeWidgetAction>? widgetActions;

  /// 위젯이 앱을 처음 띄웠을 때의 동작(기본: [HomeWidgetService.takeInitialAction]).
  final Future<HomeWidgetAction?> Function()? takeInitialWidgetAction;

  /// 남은 사진 인식 횟수 조회(기본: [fetchNutritionScanQuotaStatus]). 기록 버튼
  /// 메뉴를 펼칠 때 부른다. 테스트에서 바꿔 넣는다.
  final Future<NutritionScanQuotaStatus> Function()? fetchScanQuota;

  /// 첫 홈의 불꽃이 안내를 띄울지(기본: [shouldShowHomeGuide]). 셸이 처음 그려진
  /// 뒤 한 번 묻는다. 테스트에서 바꿔 넣는다.
  final bool Function()? shouldShowHomeGuide;

  /// 안내가 뜬 것을 남긴다(기본: [FirestoreService.markHomeGuideSeen]).
  final VoidCallback? markHomeGuideSeen;

  /// 계정이 바뀌는 로그인 뒤에 구독 화면을 다시 연다([PaywallReopen]). 닫히면
  /// 끝난다. 기본은 [openPaywall]이고, 새 계정이 이미 구독 중이면 열지 않는다.
  /// 테스트에서 바꿔 넣는다.
  final Future<void> Function(BuildContext context)? reopenPaywall;

  /// 기록 탭에 들어올 때 읽는 불꽃이 도감(기본: 내 정보를 읽은 뒤의
  /// [readFlameDex]). 알리지 않은 새 불꽃이가 있으면 시트를 올린다. null 을
  /// 돌려주면 아무것도 하지 않는다. 테스트에서 바꿔 넣는다.
  final FlameDexSnapshot? Function()? readDex;

  /// 켜 둔 앱에서 산타 불꽃이를 만나는 일(기본 [meetSantaFlame]). 테스트에서
  /// 바꿔 넣는다.
  final Future<bool> Function()? meetSanta;

  @override
  State<MainTabShell> createState() => MainTabShellState();
}

class MainTabShellState extends State<MainTabShell> {
  /// 메뉴바 칸. 순서는 [MainTab] 과 같다(칸 번호 = `MainTab.index`).
  /// 달력 탭의 칸 이름은 "기록"이다(지난 기록을 날짜별로 보는 곳).
  static const List<AppTabBarItem> _items = [
    AppTabBarItem(icon: LucideIcons.house, label: '홈'),
    AppTabBarItem(icon: LucideIcons.calendar, label: '기록'),
    AppTabBarItem(icon: LucideIcons.star, label: '마이 식단'),
    AppTabBarItem(icon: LucideIcons.settings, label: '설정'),
  ];

  /// 기록 버튼(+)의 이름. 칸 이름 "기록"과 헷갈리지 않게 동작을 적는다.
  /// 메뉴가 펼쳐져 있으면 같은 버튼이 닫는 버튼(×)이 된다.
  static const String _recordLabel = '기록 추가';
  static const String _recordCloseLabel = '닫기';

  /// 기록 버튼 메뉴가 펼쳐져 있는지.
  bool _recordMenuOpen = false;

  /// 불꽃이 안내가 짚을 자리: 홈 안의 둘과 메뉴바 위 기록 버튼.
  final HomeGuideTargets _guideTargets = HomeGuideTargets();
  final GlobalKey _recordButtonKey = GlobalKey(debugLabel: 'guide-record');

  /// 지금 보이는 안내 단계([_guideSteps]의 번호). 안내가 없으면 null.
  int? _guideIndex;

  /// 메뉴를 펼칠 때 조회를 시작한 남은 사진 인식 횟수. 메뉴에 한 줄로 보여 주고,
  /// 사진을 고르면 홈에 그대로 넘겨 다시 조회하지 않는다.
  Future<NutritionScanQuotaStatus>? _recordQuota;

  /// 마지막으로 받은 남은 횟수. 메뉴를 펼치는 순간에는 이 값을 바로 보이고, 새
  /// 조회가 끝나면 바꾼다(조회는 서버를 다녀와서 메뉴가 뜬 뒤에야 끝난다).
  NutritionScanQuotaStatus? _lastQuota;

  MainTab _tab = MainTab.home;
  final Set<MainTab> _opened = {MainTab.home};
  final SelectedDateNotifier _date = SelectedDateNotifier(DateTime.now());
  final HomeTabController _home = HomeTabController();
  late final MainShellScope _scope = MainShellScope(
    selectedDate: _date,
    home: _home,
    showDayOnHome: _showDayOnHome,
    guideTargets: _guideTargets,
    replayHomeGuide: _replayGuide,
  );
  StreamSubscription<HomeWidgetAction>? _widgetSub;

  /// 기록이 바뀔 때마다 불꽃이 도감 장부를 맞춘다([_syncFlameDex]).
  StreamSubscription<void>? _dexSub;

  /// 켜 둔 채 달을 넘긴 앱을 다시 열기만 해도 산타 불꽃이(12월에 앱을 열기)를
  /// 만난다([_meetSanta]).
  late final AppLifecycleListener _dexResume;

  /// 홈 밖 탭의 스크롤. 탭마다 [PrimaryScrollController]로 내려 주어, 탭 화면의
  /// 세로 목록(controller 를 지정하지 않은 것)이 저절로 이것을 쓴다. 같은 탭을
  /// 다시 누르면 맨 위로 올린다. 홈은 자기 컨트롤러를 [HomeTabActions]로 올린다.
  final Map<MainTab, ScrollController> _tabScrolls = {
    for (final tab in MainTab.values)
      if (tab != MainTab.home) tab: ScrollController(),
  };

  MainTab get currentTab => _tab;

  /// 기록 버튼(+)을 보일지. 설정 탭에서는 기록할 일이 없어 숨긴다. 메뉴바 높이는
  /// 그대로이고, 설정 탭만 아래 여백에서 버튼 몫을 뺀다([_buildTab]).
  bool get _showsRecordButton => _tab != MainTab.settings;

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
    // 앱을 켠 지금의 상태(기록 전·쉬다 돌아옴)와, 그 뒤 기록이 바뀔 때마다.
    _syncFlameDex(opened: true);
    _dexSub = FirestoreService.changes.listen(
      (_) => _syncFlameDex(opened: false),
    );
    _dexResume = AppLifecycleListener(onResume: _meetSanta);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // 구독 화면에서 로그인해 계정이 바뀌었으면 구독 화면부터 다시 연다. 안내는
      // 그 화면을 닫은 뒤에 시작한다.
      final reopen = PaywallReopen.take(uid: FirestoreService.currentUid);
      if (reopen != null) {
        await _reopenPaywall(reopen);
        if (!mounted) return;
      }
      // 안내를 처음 보는 계정이거나 방금 로그인했으면 불꽃이 안내를 한 번 띄운다.
      if ((widget.shouldShowHomeGuide ?? shouldShowHomeGuide)()) _startGuide();
      final take =
          widget.takeInitialWidgetAction ?? HomeWidgetService.takeInitialAction;
      final action = await take();
      if (action != null && mounted) _handleWidgetAction(action);
    });
    // 기록 메뉴를 처음 펼칠 때도 남은 횟수가 선택지와 함께 뜨도록 미리 받아 둔다.
    _fetchQuota();
  }

  @override
  void dispose() {
    FoodSearchWarmup.detach();
    _widgetSub?.cancel();
    _dexSub?.cancel();
    _dexResume.dispose();
    _date.dispose();
    for (final c in _tabScrolls.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// 새로 조건을 채운 도감 뱃지를 장부에 적는다. 지나가는 상태(첫 기록 직후의
  /// '막 붙은 불꽃이' 등)를 놓치지 않으려고 도감을 열 때가 아니라 여기서 한다.
  /// 내 정보를 읽기 전에는 장부가 없는 계정으로 보여 소급이 잘못 돌므로 건너뛴다.
  void _syncFlameDex({required bool opened}) {
    if (FirestoreService.isLoaded) syncFlameDex(opened: opened);
  }

  Future<bool> _meetSanta() => (widget.meetSanta ?? meetSantaFlame)();

  void _selectTab(MainTab tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _opened.add(tab);
      // 기록 버튼이 숨는 탭으로 가면 펼친 메뉴도 접는다(접을 버튼이 없다).
      if (!_showsRecordButton) _recordMenuOpen = false;
    });
    // 기록 탭이 그려진 다음에 올린다(탭이 바뀌기 전 화면 위에 뜨지 않게).
    if (tab == MainTab.calendar) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        unawaited(_tellNewFlames());
        // 앱을 보는 채로 12월을 맞았으면 여기서 만나고 바로 알린다.
        if (await _meetSanta()) unawaited(_tellNewFlames());
      });
    }
  }

  /// 다른 탭에서 기록 탭으로 들어왔을 때: 모았는데 아직 알리지 않은 불꽃이가
  /// 있으면 시트로 알린다. 뜨는 순간 알린 것으로 남겨 다음에는 뜨지 않는다.
  /// 도감의 새 표시(주황 점, "새 불꽃이 N")는 도감을 열 때까지 그대로다.
  Future<void> _tellNewFlames() async {
    if (!mounted || _tab != MainTab.calendar) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final read =
        widget.readDex ??
        () => FirestoreService.isReady ? readFlameDex() : null;
    final dex = read();
    final fresh = dex?.untold ?? const <FlameDexEntry>[];
    if (dex == null || fresh.isEmpty) return;
    FirestoreService.markFlameDexTold([for (final e in fresh) e.badge.id]);
    final open = await showNewFlamesSheet(context, entries: fresh);
    if (!open || !mounted) return;
    // 도감 줄을 눌렀을 때와 같다: 받은 스냅샷의 새 표시를 보여 주고 지운다.
    unawaited(Navigator.of(context).push(FlameDexScreen.route(dex)));
    FirestoreService.markFlameDexSeen();
  }

  /// 기록 버튼(+): 화면을 바꾸지 않고 지금 탭 위에 메뉴를 펼치거나 접는다.
  void _toggleRecordMenu() {
    if (!_showsRecordButton) return;
    if (_recordMenuOpen) {
      _closeRecordMenu();
      return;
    }
    setState(() {
      _recordMenuOpen = true;
      _recordQuota = _fetchQuota();
    });
  }

  /// 남은 사진 인식 횟수를 조회하고 받은 값을 [_lastQuota] 에 남긴다.
  Future<NutritionScanQuotaStatus> _fetchQuota() {
    final quota = (widget.fetchScanQuota ?? fetchNutritionScanQuotaStatus)();
    // 조회가 실패해도 처리되지 않은 오류로 남지 않게 한다. 실패하면 남은 횟수
    // 줄은 마지막 값(없으면 숨김)으로 두고, 사진 기록은 홈이 기본값으로 이어 간다.
    quota.then((status) => _lastQuota = status).ignore();
    return quota;
  }

  void _closeRecordMenu() {
    if (!_recordMenuOpen) return;
    setState(() => _recordMenuOpen = false);
  }

  /// 메뉴에서 하나를 골랐다. 메뉴를 접고 홈에 시킨다. 기록은 홈의 날짜에 들어간다.
  void _pickRecord(Future<void> Function(HomeTabActions home) run) {
    _closeRecordMenu();
    final home = _home.actions;
    if (home != null) unawaited(run(home));
  }

  List<RecordMenuItem> _recordMenuItems() => [
        RecordMenuItem(
          icon: LucideIcons.search,
          label: '검색',
          onTap: () => _pickRecord((home) => home.openSearchRecord()),
        ),
        // 앨범은 영양성분표 / 음식 사진 중 무엇을 고를지 먼저 묻는다(Figma 22절 C).
        RecordMenuItem(
          icon: LucideIcons.image,
          label: '앨범에서 선택',
          iconColor: AppColors.recordMenuAlbum,
          iconFace: AppColors.recordMenuAlbumFace,
          onTap: () => _pickRecord(
            (home) => home.openAlbumRecord(quota: _recordQuota),
          ),
        ),
        RecordMenuItem(
          icon: LucideIcons.scanText,
          label: '영양성분표 촬영',
          iconColor: AppColors.recordMenuLabel,
          iconFace: AppColors.recordMenuLabelFace,
          onTap: () => _pickRecord(
            (home) => home.openLabelRecord(quota: _recordQuota),
          ),
        ),
        // 가장 자주 쓰는 것을 버튼 바로 위(엄지에 가까운 자리)에 둔다.
        RecordMenuItem(
          icon: LucideIcons.camera,
          label: '음식 촬영',
          iconColor: AppColors.recordMenuFood,
          iconFace: AppColors.recordMenuFoodFace,
          onTap: () => _pickRecord(
            (home) => home.openPhotoRecord(
              source: ImageSource.camera,
              quota: _recordQuota,
            ),
          ),
        ),
      ];

  /// 메뉴 위 안내 줄: 오늘이 아니면 기록될 날짜, 조회가 끝나면 남은 사진 인식 횟수.
  List<Widget> _recordMenuNotices() => [
        ValueListenableBuilder<DateTime>(
          valueListenable: _date,
          builder: (context, date, _) {
            final notice = recordDateNotice(date);
            if (notice == null) return const SizedBox.shrink();
            return RecordMenuNotice(notice, strong: true);
          },
        ),
        FutureBuilder<NutritionScanQuotaStatus>(
          future: _recordQuota,
          builder: (context, snapshot) {
            final status = snapshot.data ?? _lastQuota;
            if (status == null) return const SizedBox.shrink();
            return RecordMenuNotice(scanQuotaLabel(status));
          },
        ),
      ];

  // --- 불꽃이 안내 ---

  /// 안내 순서: 주간 줄 → 목표 버튼 → 기록 버튼. 문구는 Figma 섹션 11 표 F.
  late final List<HomeGuideStep> _guideSteps = [
    HomeGuideStep(
      target: _guideTargets.weekStrip,
      text: '반가워, 난 불꽃이야!\n기록한 날마다 불씨가 켜져',
      holePadding: AppSpacing.xs,
      holeRadius: AppRadius.lg,
    ),
    HomeGuideStep(
      target: _guideTargets.goalButton,
      text: '목표를 정하면\n불꽃을 키울 수 있어',
      holePadding: _goalHolePadding,
      holeRadius: AppRadius.lg + _goalHolePadding,
    ),
    HomeGuideStep(
      target: _recordButtonKey,
      text: '여기서 먹은 음식을 기록해\n이름이나 사진 한 장이면 돼',
      holePadding: AppSpacing.xs,
      placement: HomeGuidePlacement.beside,
    ),
  ];

  /// 목표 버튼 구멍이 버튼보다 큰 만큼. 카드 안쪽 여백(24)을 넘지 않게 좁게 둔다.
  static const double _goalHolePadding = 6;

  /// [asked]가 true 로 끝나면(로그인 흐름이 화면을 다 걷은 뒤다) 구독 화면을 열고
  /// 닫힐 때까지 기다린다.
  Future<void> _reopenPaywall(Future<bool> asked) async {
    if (!await asked || !mounted) return;
    await (widget.reopenPaywall ?? _openPaywallAgain)(context);
  }

  Future<void> _openPaywallAgain(BuildContext context) async {
    // 넘어간 계정이 이미 구독 중이면 다시 결제할 일이 없다.
    if (isProUser() || !paywallAvailable()) return;
    // 셸은 탭 안 토스트 기준([AppToastScope]) 밖이라, 구독 성공 토스트가 메뉴바
    // 위에 뜨도록 바 높이를 직접 넘긴다.
    await openPaywall(
      context,
      from: PaywallFrom.loginReturn,
      toastInset: AppTabBar.heightFor(
        MediaQuery.textScalerOf(context),
        safeBottom: MediaQuery.paddingOf(context).bottom,
        showRecordButton: false,
      ),
    );
  }

  /// [from]부터 짚을 것이 화면에 있는 첫 단계. 없으면 null.
  int? _guideIndexFrom(int from) {
    for (var i = from; i < _guideSteps.length; i++) {
      if (_guideSteps[i].target.currentContext != null) return i;
    }
    return null;
  }

  /// 처음부터 띄운다. 홈이 아직 그려지지 않아 첫 단계(주간 줄)를 짚을 수 없으면
  /// 띄우지 않고, 본 것으로 남기지도 않는다.
  ///
  /// 홈 탭에서만 띄운다: 다른 탭에서는 홈이 [IndexedStack] 뒤에 그려지지 않은
  /// 채 남아 있어 구멍이 빈 자리를 짚고, 설정 탭에서는 기록 버튼도 숨어 있다.
  void _startGuide() {
    if (_tab != MainTab.home) return;
    if (_guideTargets.weekStrip.currentContext == null) return;
    final first = _guideIndexFrom(0);
    if (first == null) return;
    (widget.markHomeGuideSeen ?? FirestoreService.markHomeGuideSeen)();
    setState(() {
      _recordMenuOpen = false;
      _guideIndex = first;
    });
  }

  void _nextGuideStep() {
    final current = _guideIndex;
    if (current == null) return;
    setState(() => _guideIndex = _guideIndexFrom(current + 1));
  }

  void _endGuide() {
    if (_guideIndex == null) return;
    setState(() => _guideIndex = null);
  }

  /// 설정의 "불꽃이 안내 다시 보기": 홈 탭 맨 위로 가서 처음부터 보여 준다.
  void _replayGuide() {
    _selectTab(MainTab.home);
    _home.actions?.scrollToTop(animate: false);
    _startGuide();
  }

  void _onItemTap(int index) {
    // 메뉴가 펼쳐진 채 칸을 누르면 메뉴를 접고 그 칸으로 간다.
    _closeRecordMenu();
    final tab = MainTab.values[index];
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
    Widget child = widget.tabBuilder(context, tab, _scope);
    final scroll = _tabScrolls[tab];
    if (scroll != null) {
      child = PrimaryScrollController(controller: scroll, child: child);
    }
    if (tab == MainTab.settings) {
      // 설정 탭에서는 기록 버튼이 숨으므로(그 탭이 보일 때는 늘 숨어 있다) 아래
      // 여백에서 버튼 몫을 빼 마지막 줄이 바 바로 위까지 내려오게 한다. 메뉴바
      // 높이를 바꾸지 않고 이 탭만 줄여, 다른 탭의 여백·스크롤은 그대로다.
      child = _WithoutRecordButtonSpace(child: child);
    }
    return child;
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
    _endGuide();
    _closeRecordMenu();
    _date.goToToday();
    _selectTab(MainTab.home);
    if (action == HomeWidgetAction.openPhoto) {
      unawaited(_home.actions?.openPhotoRecord());
    }
  }

  @override
  Widget build(BuildContext context) {
    // 탭 안의 토스트는 모든 탭에서 바(알약) 바로 위 12에 뜬다. 기록 버튼 몫은
    // 빼므로 버튼이 있는 탭에서는 토스트가 버튼과 겹친다(토스트는 누름을 막지
    // 않는다).
    final toastInset = AppTabBar.heightFor(
      MediaQuery.textScalerOf(context),
      safeBottom: MediaQuery.paddingOf(context).bottom,
      showRecordButton: false,
    );
    final guideIndex = _guideIndex;
    return PopScope(
      // 뒤로 가기: 불꽃이 안내가 떠 있으면 끝내고, 기록 메뉴가 펼쳐져 있으면
      // 접고, 홈이 아닌 탭에서는 홈으로, 홈에서는 앱을 나간다.
      canPop: _tab == MainTab.home && !_recordMenuOpen && guideIndex == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (guideIndex != null) {
          _endGuide();
        } else if (_recordMenuOpen) {
          _closeRecordMenu();
        } else {
          _selectTab(MainTab.home);
        }
      },
      // 불꽃이 안내는 메뉴바까지 덮어야 해서 Scaffold 위에 한 층 더 둔다.
      child: Stack(
        fit: StackFit.expand,
        children: [
          Scaffold(
            // 메뉴바가 내용 위에 뜬다: 본문을 바 밑까지 잇고, 바 높이는 본문의 아래
            // 안전 영역(MediaQuery.padding.bottom)으로 내려간다.
            extendBody: true,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AppToastScope(
                  bottomInset: toastInset,
                  child: IndexedStack(
                    index: _tab.index,
                    children: [
                      for (final tab in MainTab.values)
                        _opened.contains(tab)
                            ? TickerMode(
                                enabled: tab == _tab,
                                child: MainTabActive(
                                  active: tab == _tab,
                                  covered: _recordMenuOpen || guideIndex != null,
                                  child: KeyedSubtree(
                                    key: ValueKey(tab),
                                    child: _buildTab(context, tab),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                    ],
                  ),
                ),
                // 기록 버튼 메뉴. 덮개가 탭 내용을 가리고, 하단 메뉴바와 기록 버튼은
                // (Scaffold 가 본문 위에 그려) 그대로 남는다.
                Positioned.fill(
                  child: RecordMenu(
                    open: _recordMenuOpen,
                    items: _recordMenuItems(),
                    notices: _recordMenuNotices(),
                    onDismiss: _closeRecordMenu,
                  ),
                ),
              ],
            ),
            bottomNavigationBar: AppTabBar(
              items: _items,
              selectedIndex: _tab.index,
              onTap: _onItemTap,
              onRecord: _toggleRecordMenu,
              recordLabel: _recordMenuOpen ? _recordCloseLabel : _recordLabel,
              recordOpen: _recordMenuOpen,
              showRecordButton: _showsRecordButton,
              recordButtonKey: _recordButtonKey,
            ),
          ),
          if (guideIndex != null)
            HomeGuideOverlay(
              step: _guideSteps[guideIndex],
              last: _guideIndexFrom(guideIndex + 1) == null,
              onNext: _nextGuideStep,
              onClose: _endGuide,
            ),
        ],
      ),
    );
  }
}

/// 셸 본문의 아래 여백(메뉴바 + 기록 버튼 높이)에서 기록 버튼 몫
/// ([AppTabBar.recordButtonSpace])을 뺀다. 기록 버튼을 숨기는 탭에 쓴다.
class _WithoutRecordButtonSpace extends StatelessWidget {
  const _WithoutRecordButtonSpace({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    final bottom = (data.padding.bottom - AppTabBar.recordButtonSpace)
        .clamp(0.0, double.infinity);
    return MediaQuery(
      data: data.copyWith(padding: data.padding.copyWith(bottom: bottom)),
      child: child,
    );
  }
}
