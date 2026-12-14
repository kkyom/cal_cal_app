import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'analytics_service.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'flame_dashboard.dart';
import 'flame_status.dart';
import 'food_merge.dart';
import 'food_photo_analysis_screen.dart';
import 'food_search_screen.dart';
import 'goal_date.dart';
import 'goal_edit_screen.dart';
import 'guest_upgrade.dart';
import 'home_tab.dart';
import 'meal_picker_sheet.dart';
import 'models.dart';
import 'nutrition_scan_quota.dart';
// import 'subscription_screen.dart'; // 결제 비활성화
import 'onboarding_goal_calculator.dart';
import 'onboarding_screen.dart';
import 'record_reveal.dart';
import 'reminder_permission_screen.dart';
import 'responsive_content.dart';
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
///
/// 하단 메뉴바 셸의 홈 탭. 보고 있는 날짜([selectedDate])는 셸이 갖고 캘린더
/// 탭과 함께 쓰며, 셸은 [homeController]로 기록 동작(사진·검색) 등을 연다. 둘 다 없으면
/// 혼자서도 동작한다(날짜는 자체 보관).
class CalorieDashboardPage extends StatefulWidget {
  const CalorieDashboardPage({
    super.key,
    this.selectedDate,
    this.homeController,
  });

  final SelectedDateNotifier? selectedDate;
  final HomeTabController? homeController;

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

  @override
  void initState() {
    super.initState();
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
    _syncSub?.cancel();
    _dateNotifier.removeListener(_onSelectedDateChanged);
    widget.homeController?.detach(this);
    // 셸이 넘긴 날짜는 셸이 정리한다.
    _ownDate?.dispose();
    _scroll.dispose();
    _headerScrolled.dispose();
    super.dispose();
  }

  /// 날짜가 바뀌면(머리줄 이동, 캘린더 탭, 홈 재탭, 위젯) 그 날의 식단을 읽는다.
  void _onSelectedDateChanged() {
    if (!mounted) return;
    setState(() {
      _meals = FirestoreService.loadMealsForDate(_selectedDate);
    });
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

  /// 홈의 안내 배너·첫 기록 카드·기록 버튼 메뉴·홈 화면 위젯에서 여는
  /// 음식 사진 AI 기록. 촬영 방법을 고르고, 분석 결과에서 고른 식사에 음식들을
  /// 한 번에 추가한다. [quota]는 기록 버튼 메뉴가 이미 조회를 시작한 남은 횟수.
  ///
  /// [source]를 받으면(기록 버튼 메뉴에서 촬영·앨범을 이미 골랐다) 고르는 시트를
  /// 건너뛴다. 무료 횟수를 다 썼을 때는 시트의 안내를 보여 줘야 하므로 띄운다.
  Future<void> _openPhotoAi({
    Future<NutritionScanQuotaStatus>? quota,
    ImageSource? source,
  }) async {
    // 남은 횟수를 기다리는 동안은 메뉴바·캘린더를 누를 수 있다. 그 사이 홈의
    // 날짜가 바뀌면 사용자가 고른 날과 다른 날에 기록되지 않도록 멈춘다.
    final date = _selectedDate;
    NutritionScanQuotaStatus status;
    try {
      status = await (quota ?? fetchNutritionScanQuotaStatus());
    } catch (e) {
      // 남은 횟수 조회가 실패해도 기능은 쓸 수 있게 한다 — 실제 한도는 서버가 막는다.
      debugPrint('사진 AI 남은 횟수 조회 실패: $e');
      status = const NutritionScanQuotaStatus(
        isSubscribed: false,
        remaining: kFreeDailyScanLimit,
      );
    }
    if (!mounted || !_isSameCalendarDay(_selectedDate, date)) return;

    final picked = (source != null && !status.isExhausted)
        ? source
        : await showFoodPhotoSourceSheet(context, status);
    if (picked == null || !mounted) return;

    final result = await Navigator.push<FoodPhotoLogResult>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodPhotoAnalysisScreen(
          initialSource: picked,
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

  /// 음식을 기록한 직후. 아직 묻지 않았다면 하루 기록 리마인더를 받을지 묻는다.
  /// 홈이 보여 기록 직후 연출이 돌거나 곧 돌면 끝난 뒤에 묻는다(창이 불꽃이가
  /// 바뀌는 장면을 가리지 않게). 홈이 안 보이거나 연출이 없으면 바로 묻는다.
  Future<void> _afterMealLogged() async {
    if (!mounted) return;
    await _reveal.whenSettled();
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
  void scrollToTop() {
    if (!_scroll.hasClients) return;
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

  /// 확정 대시보드 카드. 불꽃이 상태는 음식별 kcal 합(식사 목록·캘린더 달성
  /// 판정과 같은 기준)으로 고르고, 큰 숫자는 지금처럼 탄단지로 계산한 값을 둔다.
  /// 위의 주간 줄과 함께 기록 직후 연출([RecordRevealHost])로 감싼다.
  Widget _buildFlameCard(
    MacroData data,
    double carb,
    double protein,
    double fat,
  ) {
    final goal = _totalKcal.toDouble();
    final intakeByFood = _meals.fold<double>(0, (sum, m) => sum + m.kcal);
    final yesterday = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day - 1,
    );
    final hasRecord = _meals.any((m) => m.foods.isNotEmpty);
    final state = flameStateFor(
      hasRecord: hasRecord,
      intakeKcal: intakeByFood,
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
      totalKcal: _totalKcal,
    );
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
                      if (!showFirstRecord)
                        if (_hasGoal)
                          _buildFlameCard(
                              data, totalCarb, totalProtein, totalFat)
                        else
                          _buildWeekStrip(),
                      // 시안 79:3248: 주간 줄과 카드 사이 12. 목표일 줄은 목표 수정
                      // 화면으로 옮겼다.
                      if (!_hasGoal) const SizedBox(height: AppSpacing.sm),
                      if (showFirstRecord)
                        _FirstRecordCard(
                          onPhoto: _openPhotoAi,
                          onSearch: _openFirstRecordSearch,
                        )
                      else if (!_hasGoal)
                        _NoGoalCard(
                          headerLabel: _intakeHeaderLabel(),
                          intakeKcal: data.intakeKcal,
                          carbGram: totalCarb,
                          proteinGram: totalProtein,
                          fatGram: totalFat,
                          onSetGoal: _openGoalSetup,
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

                      const SizedBox(height: AppSpacing.lg),

                      // Figma Meal Section Header v2: 빨강은 삭제·초과에만 남기고
                      // "추가"는 옅은 네이비 알약으로 둔다.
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
                          TextButton.icon(
                            onPressed: _reorderMode ? null : _addMeal,
                            icon: const Icon(Icons.add, size: AppSizes.iconSm),
                            label: const Text('추가'),
                            style: AppButtonStyles.pillTonal,
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          IconButton(
                            onPressed: () =>
                                setState(() => _reorderMode = !_reorderMode),
                            icon: Icon(
                              _reorderMode ? Icons.check : Icons.swap_vert,
                            ),
                            color: AppColors.textPrimary,
                            tooltip: _reorderMode ? '완료' : '순서 변경',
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
                                      color: AppColors.textMuted,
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
                                    _showToast('식사를 삭제했어요');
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
          ],
        ),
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
              Icon(
                icon,
                size: AppSizes.iconLg,
                color: filled ? AppColors.textOnDark : AppColors.brandPrimary,
              ),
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
  final String headerLabel;
  final double intakeKcal;
  final double carbGram;
  final double proteinGram;
  final double fatGram;
  final VoidCallback onSetGoal;

  const _NoGoalCard({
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
            '몇 가지만 알려주시면 내 몸에 맞는 하루 목표를 계산해 드려요',
            style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.small),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onSetGoal,
            // 밤색 면 위에서 가장 먼저 눈에 띄도록 흰 면 + 밤색 글자로 둔다.
            style: AppButtonStyles.primaryCta.merge(
              FilledButton.styleFrom(
                backgroundColor: AppColors.bgSurface,
                foregroundColor: AppColors.flameNight,
              ),
            ),
            child: const Text('내 목표 계산하기 · 1분'),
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
/// 바로 위 밤색 카드와 남색 면이 겹치지 않도록 흰 면에 옅은 네이비 아이콘을 둔다.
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
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.brandPrimaryTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.photo_camera_outlined,
                  color: AppColors.brandPrimary,
                  size: AppSizes.iconMd,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '사진으로 AI 기록',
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
    final confirmed = await showConfirmDialog(
      context,
      title: '식사 삭제',
      message: '이 식사를 삭제할까요?',
      confirmLabel: '삭제',
      destructive: true,
      barrierDismissible: false,
    );
    if (context.mounted && confirmed) onDelete?.call();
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
      // 이름 바꾸기·삭제 대화창만 여는 메뉴라 닫혀도 말풍선 문구를 넘기지 않는다.
      routeSettings: const RouteSettings(name: homeQuietRouteName),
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
      // Figma Meal Item v2: 흰 면만으로 배경과 구분(테두리·그림자 없음).
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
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
                size: AppSizes.iconSm,
                color: AppColors.textStrong,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                meal.name,
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.textStrong,
                ),
              ),
            ),
            Text(
              meal.kcal > 0 ? '${meal.kcal.toStringAsFixed(0)} kcal' : '- kcal',
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            if (dragHandle != null)
              dragHandle!
            else
              const Icon(
                Icons.chevron_right,
                color: AppColors.textTertiary,
                size: AppSizes.iconSm,
              ),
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
    return AppDialog(
      title: '이름 변경',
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
