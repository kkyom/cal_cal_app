import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:lucide_icons_flutter/lucide_icons.dart';

// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'analytics_service.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'flame_dashboard.dart';
import 'flame_report.dart';
import 'flame_report_open.dart';
import 'flame_status.dart';
import 'food_merge.dart';
import 'food_photo_analysis_screen.dart';
import 'food_search_screen.dart';
import 'goal_date.dart';
import 'goal_edit_screen.dart';
import 'guest_upgrade.dart';
import 'home_meal_list.dart';
import 'home_tab.dart';
import 'meal_picker_sheet.dart';
import 'models.dart';
import 'notice.dart';
import 'notice_screen.dart';
import 'number_text.dart';
import 'nutrition_label_scan_screen.dart';
import 'nutrition_scan_quota.dart';
import 'onboarding_goal_calculator.dart';
import 'onboarding_screen.dart';
import 'paywall_screen.dart';
import 'pro_access.dart';
import 'record_reveal.dart';
import 'reminder_permission_screen.dart';
import 'report_ready.dart';
import 'responsive_content.dart';
import 'scan_source_widgets.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

// --- 색상 상수 ---

// --- 월별 캘린더 달성 여부 점 색상 ---

// --- 목표일 캘린더 헤더 색상 ---

// --- 칼로리 환산 상수 ---
const double _carbKcal = 4;
const double _proteinKcal = 4;
const double _fatKcal = 9;

// --- 대시보드용 매크로 집계 모델 ---
/// [intakeKcal]은 음식별 kcal 합([MealEntry.kcal])이다. 탄단지로 다시 셈하지
/// 않아야 식사 목록·불꽃이 상태·캘린더 달성 판정과 같은 숫자가 보인다(검색은
/// 식품 DB 열량, 사진은 추정 열량이라 탄단지 환산과 다를 수 있다).
class MacroData {
  final double carb;
  final double protein;
  final double fat;
  final double intakeKcal;
  final int totalKcal;

  const MacroData({
    required this.carb,
    required this.protein,
    required this.fat,
    required this.intakeKcal,
    required this.totalKcal,
  });

  double get remainKcal =>
      (totalKcal - intakeKcal).clamp(0.0, totalKcal.toDouble());

  double get overKcal => (intakeKcal - totalKcal).clamp(0.0, double.infinity);
}

// --- 메인 대시보드 페이지 ---
///
/// 하단 메뉴바 셸의 홈 탭. 보고 있는 날짜([selectedDate])는 셸이 갖고 캘린더
/// 탭과 함께 쓰며, 셸은 [homeController]로 기록 동작(사진·검색) 등을 연다. 둘 다 없으면
/// 혼자서도 동작한다(날짜는 자체 보관).
class CalorieDashboardPage extends StatefulWidget {
  const CalorieDashboardPage({
    super.key,
    this.selectedDate,
    this.homeController,
    this.guideTargets,
  });

  final SelectedDateNotifier? selectedDate;
  final HomeTabController? homeController;

  /// 불꽃이 안내가 짚을 자리. 셸이 넘기면 주간 줄과 목표 버튼에 키를 단다.
  final HomeGuideTargets? guideTargets;

  /// 테스트가 사진 인식 화면 대신 끼울 화면. null 이거나 null 을 돌려주면 실제
  /// 화면이다(영양성분표 [NutritionLabelScanScreen] · 음식 분석
  /// [FoodPhotoAnalysisScreen]). 끼운 화면도 실제 화면처럼 결과를 pop 으로
  /// 돌려준다(성분표는 [FoodRecord], 음식은 [FoodPhotoLogResult]).
  @visibleForTesting
  static Widget? Function(PhotoRecordKind kind, ImageSource source)?
      debugScanScreen;

  @override
  State<CalorieDashboardPage> createState() => _CalorieDashboardPageState();
}

class _CalorieDashboardPageState extends State<CalorieDashboardPage>
    implements HomeTabActions {
  double carbGram = 0;
  double proteinGram = 0;
  double fatGram = 0;

  double _carbGoal = 410;
  double _proteinGoal = 140;
  double _fatGoal = 70;

  int get _totalKcal =>
      (_carbGoal * _carbKcal +
              _proteinGoal * _proteinKcal +
              _fatGoal * _fatKcal)
          .round();

  /// 온보딩(목표 설정)을 마쳤는지. false면 목표 대비 달성률 대신 섭취량만
  /// 보여주고, 목표 카드로 온보딩을 권한다.
  bool _hasGoal = true;

  /// 식단 저장 때 함께 남기는 목표 kcal 스냅샷. 목표가 없으면 남기지 않는다
  /// (기본값을 실제 목표처럼 캘린더 달성 여부에 쓰지 않기 위함).
  double? get _goalKcalSnapshot => _hasGoal ? _totalKcal.toDouble() : null;

  List<MealEntry> _meals = [];

  bool _reorderMode = false;

  /// 순서 바꾸기에서 자리가 바뀔 때마다 햅틱을 낸다(Figma 15절 E-A).
  final ReorderSlotHaptics _reorderHaptics = ReorderSlotHaptics();

  /// 식사 줄(카드 + 아래 간격)의 자리를 재려고 다는 키. 끌기를 시작할 때 쓴다.
  final Map<String, GlobalKey> _mealRowKeys = {};

  DateTime? _goalDate;

  /// 사진 AI 기록 안내 배너를 닫았거나 한 번 써봤는지. true면 배너를 숨긴다
  /// (사진 기록은 하단 메뉴바 위 기록 버튼에서 연다).
  bool _photoAiIntroDone = false;

  SelectedDateNotifier? _ownDate;

  /// 기기 로컬 날짜 기준으로 보고 있는 날 (식단·매크로는 이 날짜에만 묶임).
  /// 셸이 있으면 셸의 것을 캘린더 탭과 함께 쓴다.
  SelectedDateNotifier get _dateNotifier =>
      widget.selectedDate ?? (_ownDate ??= SelectedDateNotifier(DateTime.now()));

  DateTime get _selectedDate => _dateNotifier.value;

  final ScrollController _scroll = ScrollController();

  /// 내용이 고정 머리줄 밑으로 스크롤됐는지. 머리줄 아래 선만 다시 그린다.
  final ValueNotifier<bool> _headerScrolled = ValueNotifier(false);

  void _onScroll() {
    final scrolled = _scroll.offset > 0;
    if (_headerScrolled.value != scrolled) _headerScrolled.value = scrolled;
  }

  /// 말풍선 문구 순서. 탭을 오가도 이 State 는 남아 있어 앱이 켜져 있는 동안 이어진다.
  final FlameBubbleRotation _bubbleRotation = FlameBubbleRotation();

  /// 기록 직후 연출. 기록·수정·삭제 경로에서 [RecordRevealController.arm]만 부른다.
  final RecordRevealController _reveal = RecordRevealController();

  StreamSubscription<void>? _syncSub;

  /// 앱으로 돌아올 때 새 공지를 다시 확인한다(간격은 [NoticeService]가 둔다).
  late final AppLifecycleListener _noticeLifecycle;

  @override
  void initState() {
    super.initState();
    _noticeLifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(NoticeService.refreshUnread());
        // 켜 둔 채 달이나 날이 바뀌었으면 월초 리포트 안내를 다시 따진다.
        setState(() {});
      },
    );
    ReportReadySeen.instance.addListener(_onReportReadySeen);
    unawaited(NoticeService.refreshUnread());
    _scroll.addListener(_onScroll);
    _dateNotifier.addListener(_onSelectedDateChanged);
    widget.homeController?.attach(this);
    _reloadDashboardFromCache();
    // 다른 기기에서 데이터가 바뀌면 실시간으로 반영한다.
    _syncSub = FirestoreService.changes.listen((_) {
      if (mounted) _reloadDashboardFromCache();
    });
    // 홈 화면 위젯 탭은 어느 탭에 있든 받도록 셸(MainTabShell)이 처리한다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 게스트에서 다른 계정으로 넘어온 직후라면 기록이 어떻게 됐는지 알려준다.
      switch (FirestoreService.takeImportOutcome()) {
        case GuestImportOutcome.imported:
          _showToast('지금까지의 기록을 계정으로 옮겼어요', kind: AppToastKind.success);
        case GuestImportOutcome.keptExisting:
          _showToast('기존 계정의 기록을 불러왔어요', kind: AppToastKind.success);
        case null:
          break;
      }
    });
  }

  @override
  void didUpdateWidget(covariant CalorieDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate != widget.selectedDate) {
      (oldWidget.selectedDate ?? _ownDate)?.removeListener(
        _onSelectedDateChanged,
      );
      _dateNotifier.addListener(_onSelectedDateChanged);
      _onSelectedDateChanged();
    }
    if (oldWidget.homeController != widget.homeController) {
      oldWidget.homeController?.detach(this);
      widget.homeController?.attach(this);
    }
  }

  @override
  void dispose() {
    _noticeLifecycle.dispose();
    ReportReadySeen.instance.removeListener(_onReportReadySeen);
    _syncSub?.cancel();
    _dateNotifier.removeListener(_onSelectedDateChanged);
    widget.homeController?.detach(this);
    // 셸이 넘긴 날짜는 셸이 정리한다.
    _ownDate?.dispose();
    _scroll.dispose();
    _headerScrolled.dispose();
    super.dispose();
  }

  void _onReportReadySeen() {
    if (mounted) setState(() {});
  }

  /// 날짜가 바뀌면(머리줄 이동, 캘린더 탭, 홈 재탭, 위젯) 그 날의 식단을 읽는다.
  void _onSelectedDateChanged() {
    if (!mounted) return;
    setState(() {
      _meals = FirestoreService.loadMealsForDate(_selectedDate);
    });
  }

  /// Firestore 인메모리 캐시에서 대시보드 상태를 다시 읽는다.
  /// 자동 목표(`GoalsSource.auto`)일 때만 프로필 기반으로 매크로를 갱신한다.
  void _reloadDashboardFromCache() {
    setState(() {
      _meals = FirestoreService.loadMealsForDate(_selectedDate);
      _hasGoal = FirestoreService.loadOnboardingCompleted();
      _carbGoal = FirestoreService.loadCarbGoal();
      _proteinGoal = FirestoreService.loadProteinGoal();
      _fatGoal = FirestoreService.loadFatGoal();
      _goalDate = FirestoreService.loadGoalDate();
      _photoAiIntroDone = FirestoreService.loadPhotoAiIntroDone();
    });

    unawaited(ReportReadySeen.instance.load(FirestoreService.currentUid));
    _refreshAutoMacroGoalsIfNeeded();
  }

  static const List<String> _weekdayShortKo = [
    '월',
    '화',
    '수',
    '목',
    '금',
    '토',
    '일',
  ];

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isSelectedToday() {
    final n = DateTime.now();
    return _isSameCalendarDay(_selectedDate, n);
  }

  /// 대시보드 카드 머리줄. 목표가 있든 없든 같은 문구를 쓴다.
  String _intakeHeaderLabel() =>
      _isSelectedToday() ? '오늘 먹은 칼로리' : '이날 먹은 칼로리';

  /// 식단은 [_onSelectedDateChanged]가 다시 읽는다.
  void _goToDay(DateTime day) {
    _dateNotifier.value = day;
  }

  void _goToPreviousDay() {
    _goToDay(_selectedDate.subtract(const Duration(days: 1)));
  }

  void _goToNextDay() {
    _goToDay(_selectedDate.add(const Duration(days: 1)));
  }

  static const int _maxAddedMeals = 5;

  bool _isAddedMeal(MealEntry m) => !m.isFixed;

  int _countAddedMeals(List<MealEntry> meals) =>
      meals.where(_isAddedMeal).length;

  /// 이름을 직접 바꾸지 않은 추가 식사만 "간식 N"으로 순번을 다시 매긴다.
  List<MealEntry> _renumberAddedMeals(List<MealEntry> meals) {
    var n = 1;
    return meals.map((m) {
      if (!_isAddedMeal(m) || m.isCustomNamed) return m;
      final newName = '간식 $n';
      n++;
      if (m.name == newName) return m;
      return m.copyWith(name: newName);
    }).toList();
  }

  /// 목표가 자동 출처일 때만 프로필·목표일로 매크로를 다시 계산해 저장한다.
  /// 사용자가 목표 편집에서 직접 수정한 경우(`GoalsSource.manual`)는 건너뛴다.
  /// 계산은 목표 수정 화면의 목표일 미리보기와 같은 함수(`goal_date.dart`)를 쓴다.
  void _refreshAutoMacroGoalsIfNeeded() {
    if (FirestoreService.loadGoalsSource() == GoalsSource.manual) return;

    final goalDate =
        _goalDate ?? recommendedGoalDateFromProfile(DateTime.now());
    if (goalDate == null) return;

    if (_goalDate == null) {
      FirestoreService.saveGoalDate(goalDate);
      setState(() => _goalDate = goalDate);
    }

    final goals = autoMacroGoalsFor(goalDate);
    if (goals == null) return;

    setState(() {
      _carbGoal = goals.carb;
      _proteinGoal = goals.protein;
      _fatGoal = goals.fat;
    });

    FirestoreService.saveGoals(
      carb: goals.carb,
      protein: goals.protein,
      fat: goals.fat,
      source: GoalsSource.auto,
    );
  }

  void _addMeal() {
    if (_countAddedMeals(_meals) >= _maxAddedMeals) {
      _showToast('간식은 $_maxAddedMeals개까지 추가할 수 있어요', kind: AppToastKind.error);
      return;
    }
    setState(() {
      _meals = _renumberAddedMeals(_meals);
      final next = _countAddedMeals(_meals) + 1;
      _meals.add(MealEntry(name: '간식 $next'));
      FirestoreService.saveMealsForDate(
        _selectedDate,
        _meals,
        goalKcal: _goalKcalSnapshot,
      );
    });
    _showToast('간식 칸을 추가했어요', kind: AppToastKind.success);
  }

  // --- 식단 기록 목록(Figma 15절 A·E-A·P·M2·D, `home_meal_list.dart`) ---

  void _toggleReorderMode() => setState(() => _reorderMode = !_reorderMode);

  /// 식사 한 줄: 카드 + 아래 간격. 간격까지 한 항목이라 끄는 카드가 차지하는
  /// 자리도 같다.
  Widget _buildMealRow(int index) {
    final meal = _meals[index];
    Widget card = MealCard(
      meal: meal,
      onTap: _reorderMode ? null : () => _openFoodSearch(index),
      // 아침·점심·저녁은 이름을 바꾸거나 지울 수 없어 메뉴가 없다.
      onLongPress: _reorderMode || meal.isFixed
          ? null
          : (anchor) => _openMealMenu(meal.id, anchor),
      // 손잡이는 끌 수 있다는 표시다. 끌기는 카드 전체가 받는다.
      trailing: _reorderMode ? const MealDragHandle() : null,
    );
    if (_reorderMode) {
      // 카드 어디든 닿자마자 끌린다. 그동안 카드 위에서 밀면 홈이 스크롤되지
      // 않고 끌린다(순서 바꾸기 중에는 끌기가 먼저다).
      card = ReorderableDragStartListener(index: index, child: card);
    }
    return KeyedSubtree(
      key: ValueKey(meal.id),
      child: Padding(
        key: _mealRowKeys.putIfAbsent(meal.id, GlobalKey.new),
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: card,
      ),
    );
  }

  /// 끌려 떠 있는 카드: 조금 커지고 남색 테두리.
  Widget _buildMealDragProxy(int index, Animation<double> animation) {
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) => Transform.scale(
            scale: 1 +
                (AppMotion.dragLiftScale - 1) *
                    AppMotion.settle.transform(animation.value),
            child: child,
          ),
          child: MealCard(
            meal: _meals[index],
            lifted: true,
            trailing: const MealDragHandle(),
          ),
        ),
      ),
    );
  }

  /// 지금 식사 줄들의 화면 자리(목록 순서). 하나라도 못 재면 null.
  List<Rect>? _mealRowRects() {
    final rects = <Rect>[];
    for (final meal in _meals) {
      final box = _mealRowKeys[meal.id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return null;
      rects.add(box.localToGlobal(Offset.zero) & box.size);
    }
    return rects;
  }

  int _mealIndexOf(String mealId) => _meals.indexWhere((m) => m.id == mealId);

  /// 길게 누른 간식 카드 바로 아래의 '이름 바꾸기'·'삭제'.
  Future<void> _openMealMenu(String mealId, Rect anchor) async {
    final index = _mealIndexOf(mealId);
    if (index < 0) return;
    final action =
        await showMealMenu(context, anchor: anchor, meal: _meals[index]);
    if (!mounted || action == null) return;
    switch (action) {
      case MealMenuAction.rename:
        await _renameMeal(mealId);
      case MealMenuAction.delete:
        await _confirmDeleteMeal(mealId);
    }
  }

  Future<void> _renameMeal(String mealId) async {
    final before = _mealIndexOf(mealId);
    if (before < 0) return;
    final newName = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _MealNameEditDialog(initialName: _meals[before].name),
    );
    // 창이 떠 있는 동안 다른 기기 기록이 들어와 목록이 바뀌었을 수 있다.
    final index = _mealIndexOf(mealId);
    if (!mounted || newName == null || index < 0) return;
    setState(() {
      _meals[index] = _meals[index].copyWith(
        name: newName,
        isCustomNamed: true,
      );
    });
    FirestoreService.saveMealsForDate(
      _selectedDate,
      _meals,
      goalKcal: _goalKcalSnapshot,
    );
  }

  Future<void> _confirmDeleteMeal(String mealId) async {
    final before = _mealIndexOf(mealId);
    if (before < 0) return;
    final meal = _meals[before];
    final foodCount = meal.foods.length;
    final confirmed = await showConfirmDialog(
      context,
      title: '${withObjectParticle(meal.name)} 삭제할까요?',
      message: foodCount == 0 ? null : '담아둔 음식 $foodCount개도 함께 지워져요.',
      confirmLabel: '삭제',
      destructive: true,
      barrierDismissible: false,
    );
    final index = _mealIndexOf(mealId);
    if (!mounted || !confirmed || index < 0) return;
    _reveal.arm();
    setState(() {
      _meals.removeAt(index);
      _meals = _renumberAddedMeals(_meals);
    });
    FirestoreService.saveMealsForDate(
      _selectedDate,
      _meals,
      goalKcal: _goalKcalSnapshot,
    );
    _showToast('${withObjectParticle(meal.name)} 삭제했어요');
  }

  /// 홈의 안내 배너·기록 버튼 메뉴·홈 화면 위젯에서 여는
  /// 음식 사진 AI 기록. 촬영 방법을 고르고, 분석 결과에서 고른 식사에 음식들을
  /// 한 번에 추가한다. [quota]는 기록 버튼 메뉴가 이미 조회를 시작한 남은 횟수.
  ///
  /// [source]를 받으면(기록 버튼 메뉴에서 촬영을 이미 골랐다) 고르는 시트를
  /// 건너뛴다. 무료 횟수를 다 썼을 때는 시트의 안내를 보여 줘야 하므로 띄운다.
  Future<void> _openPhotoAi({
    Future<NutritionScanQuotaStatus>? quota,
    ImageSource? source,
  }) async {
    // 남은 횟수를 기다리는 동안은 메뉴바·캘린더를 누를 수 있다. 그 사이 홈의
    // 날짜가 바뀌면 사용자가 고른 날과 다른 날에 기록되지 않도록 멈춘다.
    final date = _selectedDate;
    final status = await _awaitScanQuota(quota);
    if (!mounted || !_isSameCalendarDay(_selectedDate, date)) return;

    final picked = (source != null && !status.isExhausted)
        ? source
        : await showFoodPhotoSourceSheet(context, status);
    if (picked == null || !mounted) return;
    await _analyzeFoodPhoto(picked);
  }

  /// 음식 분석 화면을 [source]로 연다. 분석 결과에서 고른 식사에 음식들을 한
  /// 번에 추가한다.
  Future<void> _analyzeFoodPhoto(ImageSource source) async {
    final result = await Navigator.push<FoodPhotoLogResult>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CalorieDashboardPage.debugScanScreen?.call(
              PhotoRecordKind.foodPhoto,
              source,
            ) ??
            FoodPhotoAnalysisScreen(
              initialSource: source,
              meals: List.of(_meals),
            ),
      ),
    );
    if (!mounted || result == null || result.foods.isEmpty) return;

    final index = _meals.indexWhere((m) => m.id == result.mealId);
    if (index < 0) {
      _showToast('기록할 식사를 찾지 못했어요', kind: AppToastKind.error);
      return;
    }
    final meal = _meals[index];
    _reveal.arm();
    setState(() {
      _meals[index] = meal.copyWith(foods: [...meal.foods, ...result.foods]);
      _photoAiIntroDone = true;
    });
    unawaited(
      AnalyticsService.logMealLogged(
        method: AnalyticsService.logMethodPhotoAi,
        foodCount: result.foods.length,
      ),
    );
    FirestoreService.saveMealsForDate(
      _selectedDate,
      _meals,
      goalKcal: _goalKcalSnapshot,
    );
    FirestoreService.markPhotoAiIntroDone();
    _showToast('${meal.name}에 기록했어요', kind: AppToastKind.success);
    unawaited(_afterMealLogged());
  }

  /// 남은 사진 인식 횟수. 조회가 실패해도 기능은 쓸 수 있게 하루 무료 횟수로
  /// 본다 — 실제 한도는 서버가 막는다.
  Future<NutritionScanQuotaStatus> _awaitScanQuota(
    Future<NutritionScanQuotaStatus>? quota,
  ) async {
    try {
      return await (quota ?? fetchNutritionScanQuotaStatus());
    } catch (e) {
      debugPrint('사진 AI 남은 횟수 조회 실패: $e');
      return const NutritionScanQuotaStatus(
        isSubscribed: false,
        remaining: kFreeDailyScanLimit,
      );
    }
  }

  @override
  Future<void> openLabelRecord({
    Future<NutritionScanQuotaStatus>? quota,
  }) async {
    final date = _selectedDate;
    final status = await _awaitScanQuota(quota);
    if (!mounted || !_isSameCalendarDay(_selectedDate, date)) return;

    if (status.isExhausted) {
      // 횟수를 다 썼으면 시트가 선택지 대신 안내만 보인다(고를 것이 없다).
      await showPhotoRecordSheet(
        context,
        quota: status,
        only: PhotoRecordKind.nutritionLabel,
        onSubscribe: paywallFromSheet(context),
        onWatchAd: closeSheetForPendingAdCharge,
      );
      return;
    }
    await _recordLabelScan(ImageSource.camera, date);
  }

  @override
  Future<void> openAlbumRecord({
    Future<NutritionScanQuotaStatus>? quota,
  }) async {
    final date = _selectedDate;
    final status = await _awaitScanQuota(quota);
    if (!mounted || !_isSameCalendarDay(_selectedDate, date)) return;

    // 영양성분표 / 음식 사진을 고르면 바로 앨범으로 간다(Figma 22절 C). 횟수를
    // 다 썼으면 시트가 선택지 대신 안내만 보이고 아무것도 돌려주지 않는다.
    final choice = await showPhotoRecordSheet(
      context,
      quota: status,
      source: ImageSource.gallery,
      onSubscribe: paywallFromSheet(context),
      onWatchAd: closeSheetForPendingAdCharge,
    );
    if (choice == null || !mounted) return;
    switch (choice.kind) {
      case PhotoRecordKind.nutritionLabel:
        await _recordLabelScan(choice.source, date);
      case PhotoRecordKind.foodPhoto:
        await _analyzeFoodPhoto(choice.source);
    }
  }

  /// 영양성분표 화면을 [source]로 연다. 화면이 상세(먹은 양)까지 거쳐 돌려준
  /// 음식 하나를 식사 고르기 시트([recordFood])로 [date]에 기록한다.
  Future<void> _recordLabelScan(ImageSource source, DateTime date) async {
    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CalorieDashboardPage.debugScanScreen?.call(
              PhotoRecordKind.nutritionLabel,
              source,
            ) ??
            NutritionLabelScanScreen(initialSource: source),
      ),
    );
    if (!mounted || record == null) return;
    if (!_isSameCalendarDay(_selectedDate, date)) return;
    await recordFood(record, method: AnalyticsService.logMethodLabelScan);
  }

  /// 음식을 기록한 직후. 아직 묻지 않았다면 식사 기록 리마인더를 받을지 묻는다.
  /// 홈이 보여 기록 직후 연출이 돌거나 곧 돌면 끝난 뒤에 묻는다(창이 불꽃이가
  /// 바뀌는 장면을 가리지 않게). 홈이 안 보이거나 연출이 없으면 바로 묻는다.
  Future<void> _afterMealLogged() async {
    if (!mounted) return;
    await _reveal.whenSettled();
    if (!mounted) return;
    await maybeShowReminderPrompt(context);
  }

  /// 목표 카드에서 여는 온보딩(목표 설정). 저장이 끝나면 대시보드로 돌아오고,
  /// 게스트에게는 방금 만든 목표를 계정에 저장하도록 로그인을 권한다.
  Future<void> _openGoalSetup() async {
    unawaited(AnalyticsService.logGoalSetupStart());
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (onboardingContext) => OnboardingScreen(
          onFinished: (result) async {
            final goal = calculateGoalsFromOnboarding(result);
            // 프로필·목표·목표일·완료 플래그를 한 번의 쓰기로 저장하고 서버
            // 반영까지 기다린다. 실패하면 예외가 OnboardingScreen 으로
            // 전파돼 재시도 안내가 뜨고, 온보딩 화면에 머문다.
            await FirestoreService.completeOnboarding(
              profile: result,
              carbGoal: goal.carb,
              proteinGoal: goal.protein,
              fatGoal: goal.fat,
              goalDate: result.goalDate,
            );
            unawaited(AnalyticsService.logOnboardingComplete());
            if (onboardingContext.mounted) {
              Navigator.of(onboardingContext).pop(true);
            }
          },
        ),
      ),
    );
    if (!mounted || done != true) return;
    _reloadDashboardFromCache();
    // 목표가 생기기 전에 저장한 이 날의 기록에도 목표 스냅샷을 남겨, 캘린더에
    // 달성 여부가 표시되게 한다.
    if (FirestoreService.hasRecordForDate(_selectedDate)) {
      FirestoreService.saveMealsForDate(
        _selectedDate,
        _meals,
        goalKcal: _goalKcalSnapshot,
      );
    }
    if (!AuthService.isGuest) return;
    await runGuestUpgrade(
      context,
      source: 'onboarding',
      title: '이 목표를 계정에 저장할까요?',
      message: '로그인하면 방금 만든 목표와 기록이 안전하게 보관되고, '
          '기기를 바꿔도 이어서 쓸 수 있어요.',
      laterLabel: '나중에 할게요',
    );
  }

  Future<void> _openBackupFromBanner() async {
    await runGuestUpgrade(context, source: 'backup_banner');
    if (mounted) setState(() {});
  }

  void _dismissBackupBanner() {
    unawaited(AnalyticsService.logBackupBannerDismissed());
    setState(FirestoreService.dismissBackupNudge);
  }

  /// 월초 안내 배너로 알릴 지난달. 이 계정이 이미 열었거나 닫았으면 null.
  /// `pending`은 알릴 달은 있는데 본 기록을 아직 읽는 중이라는 뜻이다. 그동안 다음
  /// 순서 배너를 그리면 잠깐 보였다가 리포트 배너로 바뀌므로 아무것도 띄우지 않는다.
  ({DateTime? month, bool pending}) _reportReady() {
    final month = reportReadyMonth(
      now: reportReadyNow(),
      canOpen: isProUser() || paywallAvailable(),
      hasRecord: FirestoreService.hasRecordForDate,
    );
    if (month == null) return (month: null, pending: false);
    final uid = FirestoreService.currentUid;
    final seen = ReportReadySeen.instance;
    return (
      month: seen.canShow(uid, month) ? month : null,
      pending: !seen.isLoaded(uid),
    );
  }

  void _openReadyReport(DateTime month) {
    openFlameReport(
      context,
      FlameReport.of(
        month,
        today: reportReadyNow(),
        dayFor: recordedReportDay,
        goals: currentReportGoals(),
      ),
      isPro: isProUser(),
    );
  }

  void _dismissReportReady(DateTime month) {
    unawaited(
      ReportReadySeen.instance.markSeen(FirestoreService.currentUid, month),
    );
  }

  void _dismissPhotoAiBanner() {
    setState(() => _photoAiIntroDone = true);
    FirestoreService.markPhotoAiIntroDone();
  }

  /// 하단 메뉴바 위에 뜬다(셸의 AppToastScope). 이 화면에는 하단 고정 버튼이 없다.
  void _showToast(String message, {AppToastKind kind = AppToastKind.info}) {
    showAppToast(context, message, kind: kind);
  }

  // --- 셸(하단 메뉴바)이 시키는 일. 기록은 모두 지금 보고 있는 날짜에 들어간다. ---

  @override
  Future<void> openPhotoRecord({
    ImageSource? source,
    Future<NutritionScanQuotaStatus>? quota,
  }) =>
      _openPhotoAi(quota: quota, source: source);

  @override
  Future<void> openSearchRecord() async {
    final date = _selectedDate;
    final mealId = await showMealPickerSheet(
      context,
      date: date,
      meals: List.of(_meals),
    );
    if (!mounted || mealId == null) return;
    if (!_isSameCalendarDay(_selectedDate, date)) return;
    final index = _meals.indexWhere((m) => m.id == mealId);
    if (index < 0) {
      _showToast('기록할 식사를 찾지 못했어요', kind: AppToastKind.error);
      return;
    }
    await _openFoodSearch(index);
  }

  @override
  Future<void> recordFood(FoodRecord record, {required String method}) async {
    final date = _selectedDate;
    final mealId = await showMealPickerSheet(
      context,
      date: date,
      meals: List.of(_meals),
    );
    if (!mounted || mealId == null) return;
    if (!_isSameCalendarDay(_selectedDate, date)) return;
    final index = _meals.indexWhere((m) => m.id == mealId);
    if (index < 0) {
      _showToast('기록할 식사를 찾지 못했어요', kind: AppToastKind.error);
      return;
    }
    final meal = _meals[index];
    // 같은 식품이 이미 있으면 섭취량을 합친다(음식 검색 화면과 같은 규칙).
    final merged = addOrMergeFood(meal.foods, record);
    _reveal.arm();
    setState(() {
      _meals[index] = meal.copyWith(foods: merged.foods);
    });
    unawaited(AnalyticsService.logMealLogged(method: method, foodCount: 1));
    FirestoreService.saveMealsForDate(
      _selectedDate,
      _meals,
      goalKcal: _goalKcalSnapshot,
    );
    _showToast('${meal.name}에 기록했어요', kind: AppToastKind.success);
    unawaited(_afterMealLogged());
  }

  @override
  Future<void> openGoalSetup() => _openGoalSetup();

  @override
  Future<void> openGoalEdit() => _hasGoal ? _openGoalEdit() : _openGoalSetup();

  @override
  void scrollToTop({bool animate = true}) {
    if (!_scroll.hasClients) return;
    if (!animate) {
      _scroll.jumpTo(0);
      return;
    }
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _openGoalEdit() async {
    final isMaintain =
        FirestoreService.loadPurpose() == OnboardingPurpose.maintain;
    final result = await Navigator.push<GoalEditResult>(
      context,
      MaterialPageRoute(
        builder: (_) => GoalEditScreen(
          initial: GoalData(
            carb: _carbGoal,
            protein: _proteinGoal,
            fat: _fatGoal,
          ),
          // 체중 유지 목표에는 목표일이 없다(예전 대시보드 줄도 숨겼다).
          showGoalDate: !isMaintain,
          goalDate: _goalDate,
          suggestedGoalDate: recommendedGoalDateFromProfile(DateTime.now()),
          autoGoals:
              FirestoreService.loadGoalsSource() != GoalsSource.manual,
          recalculate: autoMacroGoalsFor,
        ),
      ),
    );
    // 바뀐 것이 없으면 아무것도 쓰지 않는다(자동 목표가 manual 로 바뀌지 않고,
    // saveGoals 가 부르는 홈 화면 위젯 갱신도 돌지 않는다).
    if (!mounted || result == null || !result.hasChanges) return;
    final pickedDate = result.goalDate;
    if (result.goalDateChanged && pickedDate != null) {
      FirestoreService.saveGoalDate(pickedDate);
      setState(() => _goalDate = pickedDate);
    }
    if (result.goalDateChanged && !result.macrosEdited) {
      // 목표일만 바꿨다: 예전 대시보드 "목표일" 버튼과 같다. 자동 목표면
      // 새 목표일로 다시 계산해 자동으로 저장하고, 직접 입력한 목표는 그대로 둔다.
      _refreshAutoMacroGoalsIfNeeded();
      return;
    }
    final goals = result.goals;
    setState(() {
      _carbGoal = goals.carb;
      _proteinGoal = goals.protein;
      _fatGoal = goals.fat;
    });
    // 직접 수정한 값은 이후 동기화/로드에서 자동 재계산으로 덮지 않는다.
    FirestoreService.saveGoals(
      carb: goals.carb,
      protein: goals.protein,
      fat: goals.fat,
      source: GoalsSource.manual,
    );
  }

  Future<void> _openFoodSearch(int index) async {
    final result = await Navigator.push<List<FoodRecord>>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodSearchScreen(
          mealName: _meals[index].name,
          initialFoods: _meals[index].foods,
        ),
      ),
    );
    // 검색 화면 안의 기록(검색·직접 입력·마이 식단·영양성분표)은 경로별로
    // 그 화면이 저장 시점에 Analytics 에 남긴다.
    if (!mounted || result == null) return;
    _reveal.arm();
    setState(() {
      _meals[index] = _meals[index].copyWith(foods: result);
    });
    FirestoreService.saveMealsForDate(
      _selectedDate,
      _meals,
      goalKcal: _goalKcalSnapshot,
    );
    if (result.isNotEmpty) unawaited(_afterMealLogged());
  }

  /// 카드 위 "이번 주" 줄. 보고 있는 날이 든 주(일~토)를 보여주고, 연속 기록은
  /// 보고 있는 날과 관계없이 오늘 기준으로 센다. 모두 캐시에서 읽는다(로그인 때
  /// 식사 기록 전체를 읽어 두므로 Firestore 를 더 읽지 않는다).
  Widget _buildWeekStrip({FlameMarkTransition? markTransition}) {
    final today = DateTime.now();
    return WeekFlameStrip(
      key: widget.guideTargets?.weekStrip,
      days: sundayWeekOf(_selectedDate),
      today: today,
      selected: _selectedDate,
      markFor: (day) => flameMarkKindFor(
        achievement: FirestoreService.achievementForDate(day),
        hasRecord: FirestoreService.hasRecordForDate(day),
        day: day,
        today: today,
      ),
      streak: recordStreak(
        today: today,
        hasRecord: FirestoreService.hasRecordForDate,
      ),
      onDayTap: _goToDay,
      markTransition: markTransition,
    );
  }

  /// 확정 대시보드 카드. 불꽃이 상태와 큰 숫자 모두 음식별 kcal 합
  /// ([MacroData.intakeKcal], 식사 목록·캘린더 달성 판정과 같은 기준)이다.
  /// 위의 주간 줄과 함께 기록 직후 연출([RecordRevealHost])로 감싼다.
  Widget _buildFlameCard(
    MacroData data,
    double carb,
    double protein,
    double fat,
  ) {
    final goal = _totalKcal.toDouble();
    final yesterday = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day - 1,
    );
    final hasRecord = _meals.any((m) => m.foods.isNotEmpty);
    final state = flameStateFor(
      hasRecord: hasRecord,
      intakeKcal: data.intakeKcal,
      goalKcal: goal,
      yesterdayHasRecord: FirestoreService.hasRecordForDate(yesterday),
    );
    final day = _selectedDate;
    final macros = [
      MacroProgress(
        label: '탄수화물',
        grams: carb,
        goalGrams: _carbGoal,
        color: AppColors.macroCarbOnDark,
      ),
      MacroProgress(
        label: '단백질',
        grams: protein,
        goalGrams: _proteinGoal,
        color: AppColors.macroProteinOnDark,
      ),
      MacroProgress(
        label: '지방',
        grams: fat,
        goalGrams: _fatGoal,
        color: AppColors.macroFatOnDark,
      ),
    ];
    // 문구는 이 watcher 의 builder 안에서 빌드마다 한 번만 골라야 돌아옴 표시가
    // 같은 빌드에 반영된다(연출의 프레임마다 고르지 않는다).
    return HomeReturnWatcher(
      onReturn: _bubbleRotation.markReturned,
      builder: (_) {
        final bubbleText = _bubbleRotation.copyFor(
          day: day,
          state: state,
          priorRunLength: () =>
              flamePriorRunLengthFromCache(day, state, goalKcal: goal),
        );
        return RecordRevealHost(
          controller: _reveal,
          values: RecordRevealValues(
            day: day,
            headerLabel: _intakeHeaderLabel(),
            intakeKcal: data.intakeKcal,
            goalKcal: _totalKcal,
            macros: macros,
            state: state,
            bubbleText: bubbleText,
            weekMark: flameMarkKindFor(
              achievement: FirestoreService.achievementForDate(day),
              hasRecord: hasRecord,
              day: day,
              today: DateTime.now(),
            ),
            hasRecord: hasRecord,
          ),
          builder: (context, frame) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildWeekStrip(markTransition: frame.weekMark),
              // 시안 79:3248: 주간 줄과 카드 사이 12.
              const SizedBox(height: AppSpacing.sm),
              FlameDashboardCard(
                headerLabel: _intakeHeaderLabel(),
                state: state,
                bubbleText: bubbleText,
                intakeKcal: data.intakeKcal,
                goalKcal: _totalKcal,
                macros: macros,
                onEditGoal: _openGoalEdit,
                reveal: frame.card,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // 모든 식사에서 합산한 매크로
    final totalCarb = _meals.fold<double>(
      0,
      (sum, m) => sum + m.foods.fold(0, (s, f) => s + f.carb),
    );
    final totalProtein = _meals.fold<double>(
      0,
      (sum, m) => sum + m.foods.fold(0, (s, f) => s + f.protein),
    );
    final totalFat = _meals.fold<double>(
      0,
      (sum, m) => sum + m.foods.fold(0, (s, f) => s + f.fat),
    );

    final data = MacroData(
      carb: totalCarb,
      protein: totalProtein,
      fat: totalFat,
      intakeKcal: _meals.fold<double>(0, (sum, m) => sum + m.kcal),
      totalKcal: _totalKcal,
    );
    // 안내 배너는 한 번에 하나만: 월초에만 뜨는 리포트 안내가 먼저고, 그다음이
    // 사진 AI 배너, 백업 배너다.
    final (month: reportReady, pending: reportPending) = _reportReady();
    final reportTakesSlot = reportReady != null || reportPending;
    final showPhotoAiBanner = !reportTakesSlot && !_photoAiIntroDone;
    final showBackupBanner =
        !reportTakesSlot &&
        _photoAiIntroDone &&
        shouldShowBackupNudge(
          isGuest: AuthService.isGuest,
          recordedDays: FirestoreService.recordedDayCount(),
          dismissCount: FirestoreService.loadBackupNudgeDismissCount(),
          lastDismissedAt: FirestoreService.loadBackupNudgeDismissedAt(),
          now: DateTime.now(),
        );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 날짜 머리줄은 스크롤해도 남긴다(보고 있는 날짜를 잃지 않게).
            // 위 여백은 상태 표시줄 바로 아래로 얇게 둔다.
            ResponsiveContent(
              maxWidth: 420,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.xxs,
                  AppSpacing.screenHorizontal,
                  0,
                ),
                child: Row(
                  children: [
                    // 오른쪽 공지 벨만큼 왼쪽을 비워 날짜를 가운데에 둔다.
                    const SizedBox(width: AppSizes.minTouch),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                    IconButton(
                      onPressed: _goToPreviousDay,
                      icon: const Icon(Icons.chevron_left),
                      color: AppColors.textPrimary,
                      tooltip: '이전 날',
                    ),
                    // 큰 글자에서 날짜 묶음이 넘치지 않도록 탭 대상이 아닌 이
                    // 묶음만 줄인다.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${_selectedDate.month}.${_selectedDate.day}',
                              style: AppTextStyles.headline.copyWith(
                                color: AppColors.textStrong,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _isSelectedToday()
                                    ? AppColors.brandPrimary
                                    : AppColors.textDisabled,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                _isSelectedToday()
                                    ? '오늘'
                                    : _weekdayShortKo[
                                        _selectedDate.weekday - 1],
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.textOnDark,
                                  fontWeight: AppFontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _goToNextDay,
                      icon: const Icon(Icons.chevron_right),
                      color: AppColors.textPrimary,
                      tooltip: '다음 날',
                    ),
                        ],
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: NoticeService.hasUnread,
                      builder: (_, hasUnread, _) => IconButton(
                        onPressed: () => openNoticeScreen(context),
                        icon: NoticeBellIcon(hasUnread: hasUnread),
                        tooltip: hasUnread ? '공지사항, 새 공지 있음' : '공지사항',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 내용이 머리줄 밑으로 들어갈 때만 1px 선을 보인다.
            ValueListenableBuilder<bool>(
              valueListenable: _headerScrolled,
              builder: (_, scrolled, _) => Container(
                height: 1,
                color: scrolled ? AppColors.divider : Colors.transparent,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                // 셸 안에서는 padding.bottom 이 내용 위에 뜬 하단 메뉴바와 기록
                // 버튼의 높이다. 그만큼 띄워야 마지막 줄이 버튼 위로 올라온다.
                padding: EdgeInsets.fromLTRB(
                  20,
                  AppSpacing.xxs,
                  20,
                  20 + MediaQuery.paddingOf(context).bottom,
                ),
                child: ResponsiveContent(
                  maxWidth: 420,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 목표가 있으면 주간 줄과 카드를 함께 그린다(기록 직후 연출).
                      // 목표도 기록도 없는 첫 진입도 같은 홈이다(주간 줄 + 목표 없는
                      // 카드). 처음이면 셸이 그 위에 불꽃이 안내를 띄운다.
                      if (_hasGoal)
                        _buildFlameCard(data, totalCarb, totalProtein, totalFat)
                      else
                        _buildWeekStrip(),
                      // 시안 79:3248: 주간 줄과 카드 사이 12. 목표일 줄은 목표 수정
                      // 화면으로 옮겼다.
                      if (!_hasGoal) const SizedBox(height: AppSpacing.sm),
                      if (!_hasGoal)
                        _NoGoalCard(
                          buttonKey: widget.guideTargets?.goalButton,
                          headerLabel: _intakeHeaderLabel(),
                          intakeKcal: data.intakeKcal,
                          carbGram: totalCarb,
                          proteinGram: totalProtein,
                          fatGram: totalFat,
                          onSetGoal: _openGoalSetup,
                        ),

                      if (reportReady != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        ReportReadyBanner(
                          month: reportReady,
                          onTap: () => _openReadyReport(reportReady),
                          onDismiss: () => _dismissReportReady(reportReady),
                        ),
                      ],

                      if (showPhotoAiBanner) ...[
                        const SizedBox(height: 16),
                        _PhotoAiBanner(
                          onTap: _openPhotoAi,
                          onDismiss: _dismissPhotoAiBanner,
                        ),
                      ],

                      if (showBackupBanner) ...[
                        const SizedBox(height: 16),
                        _BackupBanner(
                          recordedDays: FirestoreService.recordedDayCount(),
                          onTap: _openBackupFromBanner,
                          onDismiss: _dismissBackupBanner,
                        ),
                      ],

                      const SizedBox(height: AppSpacing.lg),

                      // Figma 15절 A: 머리줄에는 '순서' 글자 버튼 하나. 간식 추가는 목록
                      // 끝 점선 칸이고, 순서 바꾸기 중에는 '완료'로 바뀐다.
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '식단 기록',
                              style: AppTextStyles.title.copyWith(
                                color: AppColors.textStrong,
                              ),
                            ),
                          ),
                          if (_reorderMode)
                            TextButton.icon(
                              onPressed: _toggleReorderMode,
                              icon: const Icon(
                                LucideIcons.check,
                                size: AppSizes.iconSm,
                              ),
                              label: const Text('완료'),
                              style: AppButtonStyles.pillTonal,
                            )
                          else
                            TextButton.icon(
                              onPressed: _toggleReorderMode,
                              icon: const Icon(
                                LucideIcons.arrowUpDown,
                                size: AppSizes.iconSm,
                              ),
                              label: const Text('순서'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                textStyle: const TextStyle(
                                  fontSize: AppFontSize.small,
                                  fontWeight: AppFontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),

                      // 손가락 위치를 받아 끄는 카드의 자리가 바뀌는 순간을 잰다.
                      Listener(
                        onPointerDown: (e) =>
                            _reorderHaptics.pointerDown(e.position),
                        onPointerMove: (e) =>
                            _reorderHaptics.pointerMove(e.position),
                        child: ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          proxyDecorator: (child, index, animation) =>
                              _buildMealDragProxy(index, animation),
                          itemCount: _meals.length,
                          itemBuilder: (context, index) => _buildMealRow(index),
                          onReorderStart: (index) =>
                              _reorderHaptics.start(index, _mealRowRects()),
                          onReorderEnd: (_) => _reorderHaptics.end(),
                          onReorderItem: (oldIndex, newIndex) {
                            setState(() {
                              final item = _meals.removeAt(oldIndex);
                              _meals.insert(newIndex, item);
                            });
                            FirestoreService.saveMealsForDate(
                              _selectedDate,
                              _meals,
                              goalKcal: _goalKcalSnapshot,
                            );
                          },
                        ),
                      ),

                      if (!_reorderMode) MealAddButton(onPressed: _addMeal),

                      const SizedBox(height: 20),
                      // Center(child: AdBannerWidget(adUnitId: AdUnitIds.dashboard)), // 광고 비활성화
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- 목표 미설정 카드 ---
/// 아직 목표를 정하지 않았을 때의 대시보드 카드(기록이 없는 첫 진입도 같다).
/// 목표 대비 달성률 없이 섭취량만 보여주고, 목표 계산(온보딩)을 권한다.
class _NoGoalCard extends StatelessWidget {
  final String headerLabel;
  final double intakeKcal;
  final double carbGram;
  final double proteinGram;
  final double fatGram;
  final VoidCallback onSetGoal;

  /// "내 목표 계산하기" 버튼에 다는 키(불꽃이 안내가 짚는다).
  final Key? buttonKey;

  const _NoGoalCard({
    this.buttonKey,
    required this.headerLabel,
    required this.intakeKcal,
    required this.carbGram,
    required this.proteinGram,
    required this.fatGram,
    required this.onSetGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      // 목표가 있을 때의 대시보드 카드와 같은 밤색 면.
      decoration: BoxDecoration(
        color: AppColors.flameNight,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            headerLabel,
            style: const TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.caption),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: const TextStyle(color: AppColors.textOnDark),
              children: [
                TextSpan(
                  text: kcalNumber(intakeKcal),
                  style: const TextStyle(
                    fontSize: AppFontSize.hero,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
                const TextSpan(
                  text: ' kcal',
                  style: TextStyle(fontSize: AppFontSize.title, fontWeight: AppFontWeight.semibold),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 값은 가운데점 대신 간격으로 가른다. 넘치면 묶음째 다음 줄로 내려간다.
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final (name, gram) in [('탄수화물', carbGram), ('단백질', proteinGram), ('지방', fatGram)])
                Text(
                  '$name ${gram.toStringAsFixed(0)}g',
                  softWrap: false,
                  style: const TextStyle(color: AppColors.textMacroLabel, fontSize: AppFontSize.small),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: AppColors.dividerOnDark),
          const SizedBox(height: 16),
          const Text(
            '하루에 얼마나 먹어야 할까요?',
            style: TextStyle(
              color: AppColors.textOnDark,
              fontSize: AppFontSize.body,
              fontWeight: AppFontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '내 몸에 맞는 하루 목표를 계산해드려요',
            style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.small),
          ),
          const SizedBox(height: 14),
          FilledButton(
            key: buttonKey,
            onPressed: onSetGoal,
            // 밤색 면 위에서 가장 먼저 눈에 띄도록 흰 면 + 밤색 글자로 둔다.
            // merge 는 앞쪽 값이 이기므로 색·글자를 앞에 두고 primaryCta 의 크기·모양만 받는다.
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.bgSurface,
              foregroundColor: AppColors.flameNight,
              textStyle: const TextStyle(
                fontSize: AppFontSize.body,
                fontWeight: AppFontWeight.heavy,
              ),
            ).merge(AppButtonStyles.primaryCta),
            child: const Text('내 목표 계산하기'),
          ),
        ],
      ),
    );
  }
}

// --- 게스트 백업 안내 배너 ---
/// 기록이 며칠 쌓인 게스트에게, 그 기록이 이 기기에만 있음을 알리고 로그인을
/// 권하는 배너. 닫으면 한동안 다시 뜨지 않는다.
class _BackupBanner extends StatelessWidget {
  final int recordedDays;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _BackupBanner({
    required this.recordedDays,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    // 식사 줄과 같은 흰 면. 테두리 없이 배경과의 명도 차로 구분한다.
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
          child: Row(
            children: [
              const Icon(Icons.cloud_upload_outlined, color: AppColors.brandPrimary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$recordedDays일치 기록이 이 기기에만 있어요',
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '로그인하고 안전하게 백업하세요',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: AppFontSize.small),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: AppSizes.iconSm),
                color: AppColors.textMuted,
                tooltip: '배너 닫기',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 사진 AI 기록 안내 배너 ---
/// 처음 쓰는 사람에게 사진 AI 기록을 알려주는 배너. 닫거나 한 번 쓰면
/// 사라지고, 그 뒤로는 하단 메뉴바 위 기록 버튼으로 같은 기능을 연다.
/// 흰 면에 바로 아래 식사 카드처럼 타일 없이, 분석 중 화면에서 불꽃이가
/// 드는 카메라([FlameCameraIcon])를 크게 그린다(Figma 29절 B · 35절 가).
class _PhotoAiBanner extends StatelessWidget {
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _PhotoAiBanner({required this.onTap, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              const SizedBox.square(
                dimension: AppSizes.mealIconTile,
                child: Center(child: FlameCameraIcon()),
              ),
              // 식사 카드와 같은 간격이라 글자 시작 자리가 아래 카드와 맞는다.
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '사진으로 기록',
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.textStrong,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '음식 사진 한 장이면 칼로리를 계산해요',
                      style: AppTextStyles.small.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: AppSizes.iconSm),
                color: AppColors.textMuted,
                tooltip: '배너 닫기',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 식사 이름 바꾸기 대화창 ---
class _MealNameEditDialog extends StatefulWidget {
  final String initialName;

  const _MealNameEditDialog({required this.initialName});

  @override
  State<_MealNameEditDialog> createState() => _MealNameEditDialogState();
}

class _MealNameEditDialogState extends State<_MealNameEditDialog> {
  static const int _maxNameLength = 10;

  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.pop(context, trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '이름 바꾸기',
      content: AppTextField(
        controller: _controller,
        autofocus: true,
        maxLength: _maxNameLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        AppDialogAction(
          label: '취소',
          variant: AppDialogActionVariant.neutral,
          onPressed: () => Navigator.pop(context),
        ),
        AppDialogAction(label: '저장', onPressed: _submit),
      ],
    );
  }
}

// --- 화면 중앙에 잠시 표시되는 토스트 메시지 ---
