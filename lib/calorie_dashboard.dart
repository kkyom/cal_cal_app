import 'dart:async';

import 'package:flutter/material.dart';
// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'analytics_service.dart';
import 'auth_service.dart';
import 'models.dart';
import 'goal_edit_screen.dart';
import 'guest_upgrade.dart';
import 'food_search_screen.dart';
import 'nutrition_calculator.dart';
import 'firestore_service.dart';
import 'center_toast.dart';
import 'app_date_picker.dart';
import 'settings_screen.dart';
import 'notification_settings_screen.dart';
// import 'subscription_screen.dart'; // 결제 비활성화
import 'onboarding_goal_calculator.dart';
import 'onboarding_screen.dart';
import 'reminder_permission_screen.dart';
import 'food_photo_analysis_screen.dart';
import 'home_widget_service.dart';
import 'nutrition_scan_quota.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';

// --- 색상 상수 ---

// --- 월별 캘린더 달성 여부 점 색상 ---

// --- 목표일 캘린더 헤더 색상 ---

/// 날짜 네비 행에서 '캘린더' 슬롯과 동일 너비(왼쪽 여백) — 가운데 날짜가 화면 중앙에 맞도록 함
const double _monthlyNavSlotWidth = 84;

// --- 칼로리 환산 상수 ---
const double _carbKcal = 4;
const double _proteinKcal = 4;
const double _fatKcal = 9;

// --- 대시보드용 매크로 집계 모델 ---
class MacroData {
  final double carb;
  final double protein;
  final double fat;
  final int totalKcal;

  const MacroData({
    required this.carb,
    required this.protein,
    required this.fat,
    required this.totalKcal,
  });

  double get intakeKcal =>
      carb * _carbKcal + protein * _proteinKcal + fat * _fatKcal;

  double get remainKcal =>
      (totalKcal - intakeKcal).clamp(0.0, totalKcal.toDouble());

  bool get isOverGoal => intakeKcal > totalKcal;

  double get overKcal => (intakeKcal - totalKcal).clamp(0.0, double.infinity);
}

// --- 메인 대시보드 페이지 ---
class CalorieDashboardPage extends StatefulWidget {
  const CalorieDashboardPage({super.key});

  @override
  State<CalorieDashboardPage> createState() => _CalorieDashboardPageState();
}

class _CalorieDashboardPageState extends State<CalorieDashboardPage> {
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

  int _activeMacroIndex = 1;

  List<MealEntry> _meals = [];

  bool _reorderMode = false;

  DateTime? _goalDate;

  /// 사진 AI 기록 안내 배너를 닫았거나 한 번 써봤는지. true면 배너 대신
  /// 우하단 플로팅 버튼을 보여준다.
  bool _photoAiIntroDone = false;

  /// 기기 로컬 날짜 기준으로 보고 있는 날 (식단·매크로는 이 날짜에만 묶임)
  late DateTime _selectedDate;

  StreamSubscription<void>? _syncSub;
  StreamSubscription<HomeWidgetAction>? _widgetSub;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _reloadDashboardFromCache();
    // 다른 기기에서 데이터가 바뀌면 실시간으로 반영한다.
    _syncSub = FirestoreService.changes.listen((_) {
      if (mounted) _reloadDashboardFromCache();
    });
    // 홈 화면 위젯 탭: 앱이 실행 중이면 스트림으로, 위젯이 앱을 처음 띄웠으면
    // 첫 프레임 뒤에 한 번 처리한다.
    _widgetSub = HomeWidgetService.actions.listen(_handleWidgetAction);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // 게스트에서 다른 계정으로 넘어온 직후라면 기록이 어떻게 됐는지 알려준다.
      switch (FirestoreService.takeImportOutcome()) {
        case GuestImportOutcome.imported:
          _showCenterToast('지금까지의 기록을 계정으로 옮겼어요');
        case GuestImportOutcome.keptExisting:
          _showCenterToast('기존 계정의 기록을 불러왔어요');
        case null:
          break;
      }
      final action = await HomeWidgetService.takeInitialAction();
      if (action != null && mounted) _handleWidgetAction(action);
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    _widgetSub?.cancel();
    super.dispose();
  }

  /// 위젯에서 들어오면 오늘 화면으로 맞추고, 사진 버튼이었으면 사진 AI 기록을 연다.
  /// 다른 화면(검색, 목표 편집, 시트 등)을 쓰는 중이면 입력을 잃지 않도록 건드리지 않는다.
  void _handleWidgetAction(HomeWidgetAction action) {
    unawaited(
      AnalyticsService.logWidgetTap(
        action: action == HomeWidgetAction.openPhoto ? 'photo' : 'today',
      ),
    );
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (!_isSelectedToday()) _goToDay(DateTime.now());
    if (action == HomeWidgetAction.openPhoto) unawaited(_openPhotoAi());
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  void _openNotificationSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
    );
  }

  // void _openSubscription() {
  //   Navigator.of(context).push(
  //     MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
  //   );
  // } // 결제 비활성화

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

  void _goToDay(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    setState(() {
      _selectedDate = d;
      _meals = FirestoreService.loadMealsForDate(d);
    });
  }

  void _goToPreviousDay() {
    _goToDay(_selectedDate.subtract(const Duration(days: 1)));
  }

  void _goToNextDay() {
    _goToDay(_selectedDate.add(const Duration(days: 1)));
  }

  static Color? _achievementDotColor(DateTime day) {
    switch (FirestoreService.achievementForDate(day)) {
      case GoalAchievement.good:
        return AppColors.achievementGood;
      case GoalAchievement.warn:
        return AppColors.achievementWarn;
      case GoalAchievement.bad:
        return AppColors.achievementBad;
      case GoalAchievement.none:
        return null;
    }
  }

  Future<void> _pickDayFromCalendar() async {
    final now = DateTime.now();
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: '날짜 선택',
      helpSubtitle: '달성 여부를 한눈에 확인할 수 있어요',
      dayDotColorBuilder: _achievementDotColor,
      dotLegend: const [
        CalendarDotLegendItem(color: AppColors.achievementGood, label: '목표 달성'),
        CalendarDotLegendItem(color: AppColors.achievementWarn, label: '목표 근접'),
        CalendarDotLegendItem(color: AppColors.achievementBad, label: '목표 벗어남'),
      ],
    );
    if (!mounted || picked == null) return;
    _goToDay(picked);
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

  /// 프로필로 매크로 목표를 계산할 수 있으면 반환한다. 필수 값이 없으면 null.
  NutritionTargets? _macroGoalsFromProfile({required DateTime goalDate}) {
    final gender = FirestoreService.loadGender();
    final age = FirestoreService.loadAgeYears();
    final height = FirestoreService.loadHeightCm();
    final currentW = FirestoreService.loadCurrentWeightKg();
    final goalW = FirestoreService.loadGoalWeightKg();
    final activity = FirestoreService.loadActivity();
    final purpose = FirestoreService.loadPurpose();

    if (gender == null ||
        age == null ||
        height == null ||
        currentW == null ||
        goalW == null ||
        activity == null ||
        purpose == null) {
      return null;
    }

    return NutritionCalculator.calculate(
      gender: gender,
      ageYears: age,
      heightCm: height,
      currentWeightKg: currentW,
      goalWeightKg: goalW,
      activityMultiplier: NutritionCalculator.activityMultiplierFrom(activity),
      purpose: purpose,
      goalDate: goalDate,
      today: DateTime.now(),
    );
  }

  /// 목표가 자동 출처일 때만 프로필·목표일로 매크로를 다시 계산해 저장한다.
  /// 사용자가 목표 편집에서 직접 수정한 경우(`GoalsSource.manual`)는 건너뛴다.
  void _refreshAutoMacroGoalsIfNeeded() {
    if (FirestoreService.loadGoalsSource() == GoalsSource.manual) return;

    final currentW = FirestoreService.loadCurrentWeightKg();
    final goalW = FirestoreService.loadGoalWeightKg();
    final purpose = FirestoreService.loadPurpose();
    final today = DateTime.now();
    final goalDate =
        _goalDate ??
        (currentW != null && goalW != null && purpose != null
            ? NutritionCalculator.recommendedGoalDate(
                today: today,
                currentWeightKg: currentW,
                goalWeightKg: goalW,
                purpose: purpose,
              )
            : null);
    if (goalDate == null) return;

    if (_goalDate == null) {
      FirestoreService.saveGoalDate(goalDate);
      setState(() => _goalDate = goalDate);
    }

    final targets = _macroGoalsFromProfile(goalDate: goalDate);
    if (targets == null) return;

    final carb = targets.carbGrams.roundToDouble();
    final protein = targets.proteinGrams.roundToDouble();
    final fat = targets.fatGrams.roundToDouble();

    setState(() {
      _carbGoal = carb;
      _proteinGoal = protein;
      _fatGoal = fat;
    });

    FirestoreService.saveGoals(
      carb: carb,
      protein: protein,
      fat: fat,
      source: GoalsSource.auto,
    );
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickGoalDate() async {
    final currentW = FirestoreService.loadCurrentWeightKg();
    final goalW = FirestoreService.loadGoalWeightKg();
    final purpose = FirestoreService.loadPurpose();
    final now = DateTime.now();
    final firstDate = NutritionCalculator.dateOnly(now);
    final rawInitial =
        _goalDate ??
        (currentW != null && goalW != null && purpose != null
            ? NutritionCalculator.recommendedGoalDate(
                today: now,
                currentWeightKg: currentW,
                goalWeightKg: goalW,
                purpose: purpose,
              )
            : now.add(const Duration(days: 28)));
    final initial = rawInitial.isBefore(firstDate) ? firstDate : rawInitial;

    final picked = await showAppDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: now.add(const Duration(days: 365 * 5)),
      helpText: '목표 날짜 변경하기',
      helpSubtitle: '변경한 날짜에 맞게 칼로리가 조정돼요',
      headerColor: AppColors.brandGoalCalendar,
    );

    if (!mounted || picked == null) return;
    FirestoreService.saveGoalDate(picked);
    setState(() => _goalDate = picked);
    // 자동 목표일 때만 남은 일수 변화에 맞춰 매크로를 갱신한다.
    _refreshAutoMacroGoalsIfNeeded();
  }

  static double _macroPercent(double value, double target) {
    if (target == 0) return 0;
    return (value / target).clamp(0.0, double.infinity) * 100;
  }

  void _addMeal() {
    if (_countAddedMeals(_meals) >= _maxAddedMeals) {
      _showCenterToast('간식 추가는 $_maxAddedMeals개까지 가능해요');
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
    _showCenterToast('추가 완료!');
  }

  /// 홈의 배너·플로팅 버튼에서 여는 음식 사진 AI 기록.
  /// 촬영 방법을 고르고, 분석 결과에서 고른 식사에 음식들을 한 번에 추가한다.
  Future<void> _openPhotoAi() async {
    NutritionScanQuotaStatus quota;
    try {
      quota = await fetchNutritionScanQuotaStatus();
    } catch (e) {
      // 남은 횟수 조회가 실패해도 기능은 쓸 수 있게 한다 — 실제 한도는 서버가 막는다.
      debugPrint('사진 AI 남은 횟수 조회 실패: $e');
      quota = const NutritionScanQuotaStatus(
        isSubscribed: false,
        remaining: kFreeDailyScanLimit,
      );
    }
    if (!mounted) return;

    final source = await showFoodPhotoSourceSheet(context, quota);
    if (source == null || !mounted) return;

    final result = await Navigator.push<FoodPhotoLogResult>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodPhotoAnalysisScreen(
          initialSource: source,
          meals: List.of(_meals),
        ),
      ),
    );
    if (!mounted || result == null || result.foods.isEmpty) return;

    final index = _meals.indexWhere((m) => m.id == result.mealId);
    if (index < 0) {
      _showCenterToast('기록할 식사를 찾지 못했어요');
      return;
    }
    final meal = _meals[index];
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
    _showCenterToast('${meal.name}에 기록했어요');
    unawaited(_afterMealLogged());
  }

  /// 음식을 기록한 직후. 아직 묻지 않았다면 하루 기록 리마인더를 받을지 묻는다.
  Future<void> _afterMealLogged() async {
    if (!mounted) return;
    await maybeShowReminderPrompt(context);
  }

  /// 첫 기록 카드의 "검색해서 기록": 지금 시간대에 맞는 끼니의 검색 화면을 연다.
  void _openFirstRecordSearch() {
    if (_meals.isEmpty) return;
    final hour = DateTime.now().hour;
    final byTime = hour < 11 ? 0 : (hour < 16 ? 1 : 2);
    unawaited(_openFoodSearch(byTime.clamp(0, _meals.length - 1)));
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

  void _dismissPhotoAiBanner() {
    setState(() => _photoAiIntroDone = true);
    FirestoreService.markPhotoAiIntroDone();
  }

  void _showCenterToast(String message) {
    showCenterToast(context, message);
  }

  Future<void> _openGoalEdit() async {
    final result = await Navigator.push<GoalData>(
      context,
      MaterialPageRoute(
        builder: (_) => GoalEditScreen(
          initial: GoalData(
            carb: _carbGoal,
            protein: _proteinGoal,
            fat: _fatGoal,
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _carbGoal = result.carb;
      _proteinGoal = result.protein;
      _fatGoal = result.fat;
    });
    // 직접 수정한 값은 이후 동기화/로드에서 자동 재계산으로 덮지 않는다.
    FirestoreService.saveGoals(
      carb: result.carb,
      protein: result.protein,
      fat: result.fat,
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
      totalKcal: _totalKcal,
    );
    final isMaintain =
        FirestoreService.loadPurpose() == OnboardingPurpose.maintain;

    final showPhotoFab = _photoAiIntroDone && !_reorderMode;

    // 목표도 기록도 없는 첫 진입: 대시보드 카드 자리에 "첫 기록" 카드를 둔다.
    final showFirstRecord = !_hasGoal && !FirestoreService.hasAnyRecord();
    // 안내 배너는 한 번에 하나만: 사진 AI 배너가 끝난 뒤에 백업 배너를 보여준다.
    final showBackupBanner =
        _photoAiIntroDone &&
        shouldShowBackupNudge(
          isGuest: AuthService.isGuest,
          recordedDays: FirestoreService.recordedDayCount(),
          dismissCount: FirestoreService.loadBackupNudgeDismissCount(),
          lastDismissedAt: FirestoreService.loadBackupNudgeDismissedAt(),
          now: DateTime.now(),
        );

    return Scaffold(
      floatingActionButton: showPhotoFab
          ? FloatingActionButton.extended(
              onPressed: _openPhotoAi,
              backgroundColor: AppColors.brandPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text(
                '사진으로 기록',
                style: TextStyle(fontSize: AppFontSize.body, fontWeight: AppFontWeight.semibold),
              ),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          // 플로팅 버튼이 마지막 식사 카드를 가리지 않도록 그만큼 더 띄운다.
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.paddingOf(context).bottom + (showPhotoFab ? 80 : 0),
          ),
          child: ResponsiveContent(
            maxWidth: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                  Row(
                    children: [
                      SizedBox(
                        width: _monthlyNavSlotWidth,
                        child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: _openSettings,
                            icon: const Icon(
                              Icons.settings_outlined,
                              size: 20,
                            ),
                            color: Colors.black45,
                            tooltip: '설정',
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            onPressed: _openNotificationSettings,
                            icon: const Icon(
                              Icons.notifications_outlined,
                              size: 20,
                            ),
                            color: Colors.black45,
                            tooltip: '알림 설정',
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                          // 결제 비활성화로 Pro 배지 버튼 임시 제거
                          // TextButton(
                          //   onPressed: _openSubscription,
                          //   style: TextButton.styleFrom(
                          //     foregroundColor: AppColors.brandPrimary,
                          //     backgroundColor: const Color(
                          //       0xFF3F5F8B,
                          //     ).withValues(alpha: 0.10),
                          //     shape: const StadiumBorder(),
                          //     padding: const EdgeInsets.symmetric(
                          //       horizontal: 12,
                          //       vertical: 6,
                          //     ),
                          //     minimumSize: const Size(0, 32),
                          //     tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          //     textStyle: const TextStyle(
                          //       fontWeight: FontWeight.w700,
                          //       fontSize: 13,
                          //     ),
                          //   ),
                          //   child: const Text('Pro'),
                          // ),
                        ],
                        ),
                      ),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: _goToPreviousDay,
                              icon: const Icon(Icons.chevron_left),
                              color: Colors.black87,
                              style: IconButton.styleFrom(
                                padding: const EdgeInsets.all(2),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            // 양옆 버튼 슬롯이 고정 폭이라 360폭에서 두 자리 월
                            // 날짜가 넘칠 수 있다. 탭 대상이 아닌 날짜 묶음만 줄인다.
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_selectedDate.month}.${_selectedDate.day}',
                                      style: const TextStyle(
                                        fontSize: AppFontSize.title,
                                        fontWeight: AppFontWeight.heavy,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _isSelectedToday()
                                            ? AppColors.textPrimary
                                            : AppColors.textDisabled,
                                        borderRadius: BorderRadius.circular(AppRadius.pill),
                                      ),
                                      child: Text(
                                        _isSelectedToday()
                                            ? '오늘'
                                            : _weekdayShortKo[_selectedDate
                                                      .weekday -
                                                  1],
                                        style: const TextStyle(
                                          color: AppColors.textOnDark,
                                          fontSize: AppFontSize.caption,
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
                              color: Colors.black87,
                              style: IconButton.styleFrom(
                                padding: const EdgeInsets.all(2),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: _monthlyNavSlotWidth,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _pickDayFromCalendar,
                            icon: const Icon(
                              Icons.calendar_month_outlined,
                              size: 15,
                            ),
                            label: const Text('캘린더'),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.brandPrimary,
                              backgroundColor: AppColors.brandPrimaryTint,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontWeight: AppFontWeight.bold,
                                fontSize: AppFontSize.caption,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (!_hasGoal)
                    const SizedBox.shrink()
                  else if (isMaintain)
                    Text(
                      '체중 유지를 위해 힘내봐요!',
                      style: TextStyle(
                        fontSize: AppFontSize.small,
                        fontWeight: AppFontWeight.semibold,
                        color: AppColors.textSecondary,
                      ),
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _goalDate == null
                                ? '목표 날짜를 설정해 주세요'
                                : '목표 날짜: ${_formatDate(_goalDate!)}',
                            style: TextStyle(
                              fontSize: AppFontSize.small,
                              fontWeight: AppFontWeight.semibold,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _pickGoalDate,
                          icon: const Icon(Icons.flag_outlined, size: 15),
                          label: const Text('목표일'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.brandPrimary,
                            backgroundColor: AppColors.brandPrimaryTint,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            // 보이는 알약(32)은 그대로 두고 탭 영역만 48 로 넓힌다.
                            minimumSize: const Size(0, 32),
                            textStyle: const TextStyle(
                              fontWeight: AppFontWeight.bold,
                              fontSize: AppFontSize.caption,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 10),
                  if (showFirstRecord)
                    _FirstRecordCard(
                      onPhoto: _openPhotoAi,
                      onSearch: _openFirstRecordSearch,
                    )
                  else if (!_hasGoal)
                    _NoGoalCard(
                      intakeKcal: data.intakeKcal,
                      carbGram: totalCarb,
                      proteinGram: totalProtein,
                      fatGram: totalFat,
                      onSetGoal: _openGoalSetup,
                    )
                  else
                  _DashboardCard(
                    data: data,
                    totalKcal: _totalKcal,
                    carbGram: totalCarb,
                    proteinGram: totalProtein,
                    fatGram: totalFat,
                    carbGoal: _carbGoal,
                    proteinGoal: _proteinGoal,
                    fatGoal: _fatGoal,
                    activeMacroIndex: _activeMacroIndex,
                    onMacroTap: (i) => setState(() => _activeMacroIndex = i),
                    macroPercent: _macroPercent,
                    onEditGoal: _openGoalEdit,
                  ),

                  if (!_photoAiIntroDone && !showFirstRecord) ...[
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

                  const SizedBox(height: 16),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '식단 기록',
                        style: TextStyle(
                          fontSize: AppFontSize.title,
                          fontWeight: AppFontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton.icon(
                            onPressed: _reorderMode ? null : _addMeal,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('추가'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.red,
                              textStyle: const TextStyle(
                                fontWeight: AppFontWeight.semibold,
                                fontSize: AppFontSize.body,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () =>
                                setState(() => _reorderMode = !_reorderMode),
                            icon: Icon(
                              _reorderMode ? Icons.check : Icons.swap_vert,
                            ),
                            color: AppColors.brandPrimary,
                            tooltip: _reorderMode ? '완료' : '순서 변경',
                          ),
                        ],
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, index, animation) => Material(
                      type: MaterialType.transparency,
                      child: child,
                    ),
                    itemCount: _meals.length,
                    itemBuilder: (context, index) => Padding(
                      key: ValueKey(_meals[index].id),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MealItem(
                        meal: _meals[index],
                        reorderMode: _reorderMode,
                        dragHandle: _reorderMode
                            ? ReorderableDragStartListener(
                                index: index,
                                child: const Icon(
                                  Icons.drag_handle,
                                  color: Colors.black38,
                                ),
                              )
                            : null,
                        onTap: () => _openFoodSearch(index),
                        onRename: _meals[index].isFixed
                            ? null
                            : (newName) {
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
                              },
                        onDelete: _meals[index].isFixed
                            ? null
                            : () {
                                final deletedName = _meals[index].name;
                                setState(() {
                                  _meals.removeAt(index);
                                  _meals = _renumberAddedMeals(_meals);
                                });
                                FirestoreService.saveMealsForDate(
                                  _selectedDate,
                                  _meals,
                                  goalKcal: _goalKcalSnapshot,
                                );
                                _showCenterToast('$deletedName 삭제 완료!');
                              },
                      ),
                    ),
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

                  const SizedBox(height: 20),
                  // Center(child: AdBannerWidget(adUnitId: AdUnitIds.dashboard)), // 광고 비활성화
                ],
              ),
            ),
          ),
        ),
      );
  }
}

// --- 대시보드 카드 위젯 ---
class _DashboardCard extends StatelessWidget {
  final MacroData data;
  final int totalKcal;
  final double carbGram;
  final double proteinGram;
  final double fatGram;
  final double carbGoal;
  final double proteinGoal;
  final double fatGoal;
  final int activeMacroIndex;
  final ValueChanged<int> onMacroTap;
  final double Function(double, double) macroPercent;
  final VoidCallback onEditGoal;

  const _DashboardCard({
    required this.data,
    required this.totalKcal,
    required this.carbGram,
    required this.proteinGram,
    required this.fatGram,
    required this.carbGoal,
    required this.proteinGoal,
    required this.fatGoal,
    required this.activeMacroIndex,
    required this.onMacroTap,
    required this.macroPercent,
    required this.onEditGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 16, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.black12, width: 1.5),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x33FFFFFF), Color(0x26000000)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onEditGoal,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white70,
                textStyle: const TextStyle(
                  fontSize: AppFontSize.small,
                  fontWeight: AppFontWeight.heavy,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.tune, size: 16),
                  SizedBox(width: 4),
                  Text('목표 수정'),
                ],
              ),
            ),
          ),

          const SizedBox(height: 4),

          RichText(
            text: TextSpan(
              style: const TextStyle(
                color: Colors.white,
                fontSize: AppFontSize.headline,
                fontWeight: AppFontWeight.semibold,
              ),
              children: [
                TextSpan(
                  text: data.intakeKcal.toStringAsFixed(0),
                  style: const TextStyle(
                    fontSize: AppFontSize.hero,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
                const TextSpan(text: " / "),
                TextSpan(
                  text: "$totalKcal kcal",
                  style: const TextStyle(fontSize: AppFontSize.headline, color: AppColors.textOnDarkMuted),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _MacroBadge(
                label: "탄",
                percent: macroPercent(carbGram, carbGoal),
                active: true,
              ),
              const SizedBox(width: 8),
              _MacroBadge(
                label: "단",
                percent: macroPercent(proteinGram, proteinGoal),
                active: true,
              ),
              const SizedBox(width: 8),
              _MacroBadge(
                label: "지",
                percent: macroPercent(fatGram, fatGoal),
                active: true,
              ),
            ],
          ),

          const SizedBox(height: 16),

          Center(
            child: Text(
              data.isOverGoal
                  ? "${data.overKcal.toStringAsFixed(0)}kcal 더 먹었어요"
                  : "${data.remainKcal.toStringAsFixed(0)}kcal 더 먹을 수 있어요",
              style: const TextStyle(
                color: AppColors.statusRemain,
                fontSize: AppFontSize.body,
                fontWeight: AppFontWeight.semibold,
              ),
            ),
          ),

          const SizedBox(height: 16),

          _MacroRow(
            title: "탄수화물",
            value: carbGram,
            target: carbGoal,
            color: AppColors.macroCarb,
          ),
          const SizedBox(height: 12),
          _MacroRow(
            title: "단백질",
            value: proteinGram,
            target: proteinGoal,
            color: AppColors.macroProtein,
          ),
          const SizedBox(height: 12),
          _MacroRow(
            title: "지방",
            value: fatGram,
            target: fatGoal,
            color: AppColors.macroFat,
          ),
        ],
      ),
    );
  }
}

// --- 첫 기록 안내 ---
/// 목표도 기록도 없는 첫 진입에서 대시보드 카드 자리에 두는 안내.
/// 카드 없이 제목만 두고, 사진·검색 두 가지 시작 방법을 나란히 보여준다.
class _FirstRecordCard extends StatelessWidget {
  final VoidCallback onPhoto;
  final VoidCallback onSearch;

  const _FirstRecordCard({required this.onPhoto, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        const Text(
          '오늘 먹은 음식을\n기록해 보세요',
          style: TextStyle(
            color: AppColors.textInk,
            fontSize: AppFontSize.display,
            height: 1.25,
            fontWeight: AppFontWeight.heavy,
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _FirstRecordTile(
                icon: Icons.photo_camera_outlined,
                label: '사진으로 기록',
                caption: 'AI가 칼로리 계산',
                filled: true,
                onTap: onPhoto,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FirstRecordTile(
                icon: Icons.search,
                label: '검색해서 기록',
                caption: '음식 이름으로 찾기',
                filled: false,
                onTap: onSearch,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _FirstRecordTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String caption;
  final bool filled;
  final VoidCallback onTap;

  const _FirstRecordTile({
    required this.icon,
    required this.label,
    required this.caption,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color fg = filled ? AppColors.textOnDark : AppColors.textInk;
    return Material(
      color: filled ? AppColors.brandPrimary : AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 26, color: filled ? AppColors.textOnDark : AppColors.brandPrimary),
              const SizedBox(height: 22),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: AppFontSize.body,
                  fontWeight: AppFontWeight.heavy,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                caption,
                style: TextStyle(
                  color: fg.withValues(alpha: 0.6),
                  fontSize: AppFontSize.caption,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 목표 미설정 카드 ---
/// 기록은 있지만 아직 목표를 정하지 않았을 때의 대시보드 카드.
/// 목표 대비 달성률 없이 섭취량만 보여주고, 목표 계산(온보딩)을 권한다.
class _NoGoalCard extends StatelessWidget {
  final double intakeKcal;
  final double carbGram;
  final double proteinGram;
  final double fatGram;
  final VoidCallback onSetGoal;

  const _NoGoalCard({
    required this.intakeKcal,
    required this.carbGram,
    required this.proteinGram,
    required this.fatGram,
    required this.onSetGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
      decoration: BoxDecoration(
        color: AppColors.brandPrimary,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '이 날 먹은 칼로리',
            style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.caption),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: const TextStyle(color: Colors.white),
              children: [
                TextSpan(
                  text: intakeKcal.toStringAsFixed(0),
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
          Text(
            '탄수화물 ${carbGram.toStringAsFixed(0)}g · '
            '단백질 ${proteinGram.toStringAsFixed(0)}g · '
            '지방 ${fatGram.toStringAsFixed(0)}g',
            style: const TextStyle(color: AppColors.textMacroLabel, fontSize: AppFontSize.small),
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 16),
          const Text(
            '하루에 얼마나 먹어야 할까요?',
            style: TextStyle(
              color: Colors.white,
              fontSize: AppFontSize.body,
              fontWeight: AppFontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '몇 가지만 알려주시면 내 몸에 맞는 하루 목표를 계산해 드려요',
            style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.small),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: AppSizes.primaryButtonHeight,
            child: ElevatedButton(
              onPressed: onSetGoal,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusRemain,
                foregroundColor: AppColors.textInk,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                textStyle: const TextStyle(
                  fontSize: AppFontSize.body,
                  fontWeight: AppFontWeight.heavy,
                ),
              ),
              child: const Text('내 목표 계산하기 · 1분'),
            ),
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
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: const BorderSide(color: AppColors.borderDefault, width: 1.2),
      ),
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
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: AppFontSize.body,
                        fontWeight: AppFontWeight.semibold,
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
                icon: const Icon(Icons.close, size: 18),
                color: Colors.black38,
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
/// 사라지고, 그 뒤로는 우하단 플로팅 버튼으로 같은 기능을 연다.
class _PhotoAiBanner extends StatelessWidget {
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _PhotoAiBanner({required this.onTap, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.brandPrimary,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.photo_camera_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '사진으로 AI 기록',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: AppFontSize.body,
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '음식 사진 한 장이면 칼로리를 계산해요',
                      style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.small),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 18),
                color: Colors.white70,
                tooltip: '배너 닫기',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 식사 항목 위젯 ---
class _MealItem extends StatelessWidget {
  final MealEntry meal;
  final bool reorderMode;
  final Widget? dragHandle;
  final VoidCallback onTap;
  final ValueChanged<String>? onRename;
  final VoidCallback? onDelete;

  const _MealItem({
    required this.meal,
    this.reorderMode = false,
    this.dragHandle,
    required this.onTap,
    this.onRename,
    required this.onDelete,
  });

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
        title: const Text(
          '식사 삭제',
          style: TextStyle(
            color: AppColors.brandPrimary,
            fontWeight: AppFontWeight.bold,
          ),
        ),
        content: const Text(
          '삭제하시겠습니까?',
          style: TextStyle(fontWeight: AppFontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textNeutralAction80,
              textStyle: const TextStyle(
                fontSize: AppFontSize.body,
                fontWeight: AppFontWeight.bold,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: const Text('아니오'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brandPrimary80,
              textStyle: const TextStyle(
                fontSize: AppFontSize.body,
                fontWeight: AppFontWeight.bold,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: const Text('예'),
          ),
        ],
      ),
    );
    if (context.mounted && (confirmed ?? false)) onDelete?.call();
  }

  Future<void> _editName(BuildContext context) async {
    final newName = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _MealNameEditDialog(initialName: meal.name),
    );
    if (newName == null) return;
    onRename?.call(newName);
  }

  Future<void> _showMealActions(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: AppColors.brandPrimary),
              title: const Text(
                '이름 변경',
                style: TextStyle(
                  color: AppColors.brandPrimary,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              // 흰 시트 위 글자라 대비 4.5:1 이상인 위험 색을 쓴다.
              leading: const Icon(Icons.delete_outline, color: AppColors.textDanger),
              title: const Text(
                '삭제',
                style: TextStyle(
                  color: AppColors.textDanger,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'rename':
        await _editName(context);
      case 'delete':
        await _confirmDelete(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = onRename != null || onDelete != null;
    return GestureDetector(
      onTap: reorderMode ? null : onTap,
      onLongPress:
          !reorderMode && canEdit ? () => _showMealActions(context) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.borderDefault, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.bgIconTile,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: const Icon(
                Icons.restaurant_menu,
                size: 20,
                color: Colors.black,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                meal.name,
                style: const TextStyle(
                  fontSize: AppFontSize.body,
                  fontWeight: AppFontWeight.semibold,
                  color: Colors.black,
                ),
              ),
            ),
            Text(
              meal.kcal > 0 ? '${meal.kcal.toStringAsFixed(0)} kcal' : '- kcal',
              style: const TextStyle(
                fontSize: AppFontSize.small,
                color: Colors.black45,
                fontWeight: AppFontWeight.semibold,
              ),
            ),
            const SizedBox(width: 4),
            if (dragHandle != null)
              dragHandle!
            else
              const Icon(Icons.chevron_right, color: Colors.black38, size: 20),
          ],
        ),
      ),
    );
  }
}

// --- 식사 이름 변경 다이얼로그 ---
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
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      title: const Text(
        '이름 변경',
        style: TextStyle(
          color: AppColors.brandPrimary,
          fontWeight: AppFontWeight.bold,
        ),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: _maxNameLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(counterText: ''),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textNeutralAction80,
            textStyle: const TextStyle(
              fontSize: AppFontSize.body,
              fontWeight: AppFontWeight.bold,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          child: const Text('취소'),
        ),
        TextButton(
          onPressed: _submit,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.brandPrimary80,
            textStyle: const TextStyle(
              fontSize: AppFontSize.body,
              fontWeight: AppFontWeight.bold,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          child: const Text('저장'),
        ),
      ],
    );
  }
}

class _MacroBadge extends StatelessWidget {
  final String label;
  final double percent;
  final bool active;

  const _MacroBadge({
    required this.label,
    required this.percent,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: active
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: AppFontWeight.semibold,
              fontSize: AppFontSize.caption,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            "${percent.toStringAsFixed(0)}%",
            style: const TextStyle(color: AppColors.textOnDark, fontSize: AppFontSize.caption),
          ),
        ],
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  final String title;
  final double value;
  final double target;
  final Color color;

  const _MacroRow({
    required this.title,
    required this.value,
    required this.target,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final double ratio = target == 0 ? 0 : (value / target).clamp(0.0, 1.0);
    final bool isOverGoal = target > 0 && value > target;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: const TextStyle(color: AppColors.textOnDark, fontSize: AppFontSize.small),
            ),
            RichText(
              text: TextSpan(
                style: const TextStyle(color: AppColors.textMacroLabel, fontSize: AppFontSize.small),
                children: [
                  TextSpan(
                    text: value.toStringAsFixed(0),
                    style: TextStyle(
                      color: isOverGoal ? AppColors.statusOver : AppColors.textMacroLabel,
                      fontWeight: isOverGoal
                          ? AppFontWeight.bold
                          : AppFontWeight.regular,
                    ),
                  ),
                  TextSpan(text: " / ${target.toStringAsFixed(0)}g"),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

// --- 화면 중앙에 잠시 표시되는 토스트 메시지 ---
