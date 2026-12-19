import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:keyboard_actions/keyboard_actions.dart';

import 'app_date_picker.dart';
import 'app_identity.dart';
import 'keyboard_actions_config.dart';
import 'nutrition_calculator.dart';
import 'onboarding_calc_flame.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

enum OnboardingPurpose { diet, maintain, leanMass, bulk, ketogenic }

extension OnboardingPurposeX on OnboardingPurpose {
  String get label => switch (this) {
    OnboardingPurpose.diet => '다이어트',
    OnboardingPurpose.maintain => '체중 유지',
    OnboardingPurpose.leanMass => '린매스업',
    OnboardingPurpose.bulk => '벌크업',
    OnboardingPurpose.ketogenic => '키토제닉',
  };
}

enum OnboardingGender { female, male }

extension OnboardingGenderX on OnboardingGender {
  String get label => switch (this) {
    OnboardingGender.female => '여성',
    OnboardingGender.male => '남성',
  };
}

enum OnboardingActivity { veryLow, low, normal, high, veryHigh }

extension OnboardingActivityX on OnboardingActivity {
  String get label => switch (this) {
    OnboardingActivity.veryLow => '매우 적음',
    OnboardingActivity.low => '적음',
    OnboardingActivity.normal => '보통',
    OnboardingActivity.high => '많음',
    OnboardingActivity.veryHigh => '매우 많음',
  };
}

class OnboardingResult {
  final OnboardingPurpose purpose;
  final OnboardingGender gender;
  final int ageYears;
  final double heightCm;
  final OnboardingActivity activity;
  final double startWeightKg;
  final double goalWeightKg;

  /// 일일 목표 탄단지 계산에 사용한 목표 날짜(점검 화면에서 변경 가능).
  final DateTime goalDate;

  const OnboardingResult({
    required this.purpose,
    required this.gender,
    required this.ageYears,
    required this.heightCm,
    required this.activity,
    required this.startWeightKg,
    required this.goalWeightKg,
    required this.goalDate,
  });
}

class OnboardingScreen extends StatefulWidget {
  /// 완료 처리(저장)를 담당한다. 저장이 끝날 때까지 완료 버튼은 로딩 상태가
  /// 되고, 예외를 던지면 온보딩 화면에 머문 채 재시도 안내가 뜬다.
  final Future<void> Function(OnboardingResult result)? onFinished;

  const OnboardingScreen({super.key, this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  /// 목적 → 활동량 → 신체 정보 → 목표 점검.
  /// 앞의 두 화면은 고르면 바로 넘어가고, 타이핑은 신체 정보 한 화면에 모았다.
  static const int _stepCount = 4;

  /// 고르면 바로 다음으로 넘어가는 선택형 화면(목적, 활동량)의 수.
  static const int _choiceStepCount = 2;

  static const int _bodyStep = 2;

  /// 입력 허용 상한(이 값 미만만 유효).
  static const int _maxAgeYears = 150;
  static const double _maxHeightCm = 300;
  static const double _maxWeightKg = 350;

  static const String _ageErrorText = '올바른 나이를 다시 입력해 주세요';
  static const String _heightErrorText = '올바른 키를 다시 입력해 주세요';
  static const String _weightErrorText = '올바른 체중을 다시 입력해 주세요';
  static const String _genericErrorText = '올바른 값으로 다시 입력해 주세요';

  final PageController _pageController = PageController(initialPage: 0);
  int _currentStep = 0;

  /// 마지막 단계에서 완료를 눌러 저장이 진행 중인 동안 true.
  bool _submitting = false;

  /// 신체 정보 '다음'을 누른 뒤 목표 계산 연출([OnboardingCalcFlame])을
  /// 보이는 동안 true. 그동안 '다음'·뒤로 가기는 반응하지 않는다.
  bool _calculating = false;

  /// 지난번 계산 연출을 보인 때의 입력값([_calcInputs]). 목표 점검에서 뒤로
  /// 갔다가 고친 것 없이 다시 오면 연출을 건너뛴다.
  Object? _lastCalcInputs;

  OnboardingPurpose? _purpose;
  OnboardingGender? _gender;
  OnboardingActivity? _activity;

  late final TextEditingController _ageCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _startWeightCtrl;
  late final TextEditingController _goalWeightCtrl;

  final FocusNode _ageFocus = FocusNode();
  final FocusNode _heightFocus = FocusNode();
  final FocusNode _startWeightFocus = FocusNode();
  final FocusNode _goalWeightFocus = FocusNode();

  int? _ageYears;
  double? _heightCm;
  double? _startWeightKg;
  double? _goalWeightKg;

  /// 점검 화면용 목표 날짜(신체 정보 화면에서 '다음' 시 권장일로 초기화).
  DateTime? _reviewGoalDate;

  @override
  void initState() {
    super.initState();
    _ageCtrl = TextEditingController();
    _heightCtrl = TextEditingController();
    _startWeightCtrl = TextEditingController();
    _goalWeightCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ageCtrl.dispose();
    _heightCtrl.dispose();
    _startWeightCtrl.dispose();
    _goalWeightCtrl.dispose();
    _ageFocus.dispose();
    _heightFocus.dispose();
    _startWeightFocus.dispose();
    _goalWeightFocus.dispose();
    super.dispose();
  }

  bool get _isLastStep => _currentStep == _stepCount - 1;

  bool get _canGoBack => _currentStep > 0;

  bool get _isMaintain => _purpose == OnboardingPurpose.maintain;

  /// 목표 계산에 들어가는 앞 세 단계의 입력값(목적·활동량·신체 정보). 레코드라
  /// 값이 같으면 같다.
  Object get _calcInputs => (
    _purpose,
    _activity,
    _gender,
    _parseAge(),
    _parseHeight(),
    _parseStartWeight(),
    _parseGoalWeight(),
  );

  bool get _ageValid {
    final v = _parseAge();
    return v != null && v > 0 && v < _maxAgeYears;
  }

  bool get _heightValid {
    final v = _parseHeight();
    return v != null && v > 0 && v < _maxHeightCm;
  }

  bool get _startWeightValid {
    final v = _parseStartWeight();
    return v != null && v > 0 && v < _maxWeightKg;
  }

  bool get _goalWeightValid {
    final v = _parseGoalWeight();
    return v != null && v > 0 && v < _maxWeightKg;
  }

  bool get _canProceed {
    switch (_currentStep) {
      case 0:
        return _purpose != null;
      case 1:
        return _activity != null;
      case _bodyStep:
        return _gender != null &&
            _ageValid &&
            _heightValid &&
            _startWeightValid &&
            _goalWeightValid;
      case 3:
        return _reviewGoalDate != null && _computeReviewTargets() != null;
      default:
        return false;
    }
  }

  bool get _isChoiceStep => _currentStep < _choiceStepCount;

  /// 하단 "다음/완료" 버튼 아래 여백. 키보드가 있으면 "완료" 바 위로 이만큼 띄운다.
  /// 토스트도 같은 값으로 버튼 위치를 계산하므로 버튼과 토스트가 이 상수를 함께 쓴다.
  static const double _buttonBottomGap = AppSpacing.sm;
  static const double _buttonKeyboardGap = AppSpacing.xs;

  /// 토스트가 방금 누른 하단 버튼을 가리지 않도록 버튼 위로 띄운다.
  /// 이 Scaffold 는 키보드만큼 줄어들어 버튼이 키보드 위로 올라오므로, 키보드가
  /// 있을 때도 버튼 높이만큼 더한다.
  void _showToast(String message, {AppToastKind kind = AppToastKind.info}) {
    final hasButton = !_isChoiceStep;
    // 키보드가 떠 있으면 iOS 는 padding.bottom 을 0 으로 내리지만, 키보드가 내려간
    // 뒤 버튼 위치는 원래 안전 영역 기준이므로 변하지 않는 viewPadding 으로 잰다.
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    showAppToast(
      context,
      message,
      kind: kind,
      // SafeArea(minimum) 이라 버튼 아래 여백은 안전 영역과 _buttonBottomGap 중
      // 큰 값이고, 토스트는 이미 안전 영역 위에서 시작하므로 그 차이만 더한다.
      extraBottomInset: hasButton
          ? math.max(safeBottom, _buttonBottomGap) -
              safeBottom +
              AppSizes.primaryButtonHeight
          : 0,
      extraBottomInsetWithKeyboard: hasButton
          ? _buttonKeyboardGap + AppSizes.primaryButtonHeight
          : 0,
    );
  }

  /// 선택형 화면에서 항목을 고른 직후: 선택 표시가 보일 만큼만 기다렸다가
  /// 다음 화면으로 넘어간다("다음" 버튼을 따로 누르지 않는다).
  void _advanceAfterPick() {
    final step = _currentStep;
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (!mounted || _currentStep != step || !_canProceed) return;
      _goNext();
    });
  }

  void _goBack() {
    if (!_canGoBack || _calculating) return;
    FocusScope.of(context).unfocus();
    _pageController.animateToPage(
      _currentStep - 1,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  int? _parseAge() => _ageYears ?? int.tryParse(_ageCtrl.text.trim());

  double? _parseHeight() =>
      _heightCm ??
      double.tryParse(_heightCtrl.text.trim().replaceAll(',', '.'));

  double? _parseStartWeight() =>
      _startWeightKg ??
      double.tryParse(_startWeightCtrl.text.trim().replaceAll(',', '.'));

  double? _parseGoalWeight() {
    // 체중 유지는 '현재 체중'만 입력받고 목표 체중을 동일하게 사용한다.
    if (_isMaintain) return _parseStartWeight();
    return _goalWeightKg ??
        double.tryParse(_goalWeightCtrl.text.trim().replaceAll(',', '.'));
  }

  NutritionTargets? _computeReviewTargets() {
    final purpose = _purpose;
    final gender = _gender;
    final activity = _activity;
    final gd = _reviewGoalDate;
    final age = _parseAge();
    final height = _parseHeight();
    final startW = _parseStartWeight();
    final goalW = _parseGoalWeight();
    if (purpose == null ||
        gender == null ||
        activity == null ||
        gd == null ||
        age == null ||
        height == null ||
        startW == null ||
        goalW == null) {
      return null;
    }
    return NutritionCalculator.calculate(
      gender: gender,
      ageYears: age,
      heightCm: height,
      currentWeightKg: startW,
      goalWeightKg: goalW,
      activityMultiplier: NutritionCalculator.activityMultiplierFrom(activity),
      purpose: purpose,
      goalDate: gd,
      today: DateTime.now(),
    );
  }

  Future<void> _pickReviewGoalDate() async {
    final now = DateTime.now();
    final first = NutritionCalculator.dateOnly(now);
    final picked = await showAppDatePicker(
      context: context,
      initialDate: NutritionCalculator.dateOnly(_reviewGoalDate ?? first),
      firstDate: first,
      lastDate: now.add(const Duration(days: 365 * 5)),
      helpText: '목표 날짜 선택',
    );
    if (picked == null) return;
    if (!context.mounted) return;
    setState(() => _reviewGoalDate = picked);
  }

  void _goNext() {
    if (_calculating) return;
    FocusScope.of(context).unfocus();

    if (_isLastStep) {
      _finishOnboarding();
      return;
    }

    if (_currentStep == _bodyStep) {
      final startW = _parseStartWeight();
      final goalW = _parseGoalWeight();
      final purpose = _purpose;
      if (purpose == null ||
          startW == null ||
          goalW == null ||
          !_startWeightValid ||
          !_goalWeightValid) {
        _showToast(_weightErrorText, kind: AppToastKind.error);
        return;
      }
      final inputs = _calcInputs;
      final recalculated = inputs != _lastCalcInputs;
      setState(() {
        _reviewGoalDate = NutritionCalculator.recommendedGoalDate(
          today: DateTime.now(),
          currentWeightKg: startW,
          goalWeightKg: goalW,
          purpose: purpose,
        );
        // 입력이 지난번과 다를 때만 계산 연출을 보이고, 끝나면 목표 점검으로
        // 바로 옮긴다(_finishCalc).
        if (recalculated) {
          _calculating = true;
          _lastCalcInputs = inputs;
        }
      });
      if (recalculated) return;
    }

    _pageController.animateToPage(
      _currentStep + 1,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  /// 계산 연출이 끝나면 목표 점검을 미끄러지지 않고 바로 보인다(연출 화면이
  /// 신체 정보를 덮고 있어 그 사이 신체 정보가 다시 보이지 않게).
  void _finishCalc() {
    if (!mounted) return;
    _pageController.jumpToPage(_bodyStep + 1);
    setState(() => _calculating = false);
  }

  Future<void> _finishOnboarding() async {
    if (_submitting) return;

    final purpose = _purpose;
    final gender = _gender;
    final activity = _activity;
    final goalDate = _reviewGoalDate;

    final age = _parseAge();
    final height = _parseHeight();
    final startW = _parseStartWeight();
    final goalW = _parseGoalWeight();

    if (purpose == null ||
        gender == null ||
        activity == null ||
        goalDate == null ||
        age == null ||
        height == null ||
        startW == null ||
        goalW == null ||
        !_ageValid ||
        !_heightValid ||
        !_startWeightValid ||
        !_goalWeightValid) {
      _showToast(_genericErrorText, kind: AppToastKind.error);
      return;
    }

    final result = OnboardingResult(
      purpose: purpose,
      gender: gender,
      ageYears: age,
      heightCm: height,
      activity: activity,
      startWeightKg: startW,
      goalWeightKg: goalW,
      goalDate: goalDate,
    );

    final onFinished = widget.onFinished;
    if (onFinished == null) {
      Navigator.pop(context, result);
      return;
    }

    setState(() => _submitting = true);
    try {
      await onFinished(result);
      // 성공하면 호출부가 이 화면을 닫으므로 여기서 _submitting 을 되돌릴
      // 필요가 없다(위젯이 곧 dispose).
    } catch (e) {
      debugPrint('온보딩 저장 실패: $e');
      if (!mounted) return;
      setState(() => _submitting = false);
      _showToast(
        '저장에 실패했어요. 네트워크 상태를 확인하고 다시 시도해 주세요',
        kind: AppToastKind.error,
      );
    }
  }

  void _updateStartWeight(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    setState(() => _startWeightKg = v);
  }

  void _updateGoalWeight(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    setState(() => _goalWeightKg = v);
  }

  void _updateAge(String raw) {
    final v = int.tryParse(raw.trim());
    setState(() => _ageYears = v);
  }

  void _updateHeight(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    setState(() => _heightCm = v);
  }

  Widget _buildProgress() {
    final List<int> activeSteps = List<int>.generate(_stepCount, (i) => i);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          // 뒤로·닫기 버튼을 48 로 키운 만큼 여백을 줄여 아이콘 위치를 유지한다.
          padding: const EdgeInsets.fromLTRB(6, 6, 16, 2),
          child: Row(
            children: [
              SizedBox(
                width: AppSizes.minTouch,
                height: AppSizes.minTouch,
                child: _canGoBack
                    ? IconButton(
                        iconSize: 20,
                        splashRadius: 20,
                        onPressed: _calculating ? null : _goBack,
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: AppColors.brandPrimary,
                        ),
                        tooltip: '이전',
                      )
                    // 첫 화면에서는 온보딩을 그만두고 돌아갈 수 있게 한다.
                    : Navigator.of(context).canPop()
                    ? IconButton(
                        iconSize: 22,
                        splashRadius: 20,
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.brandPrimary,
                        ),
                        tooltip: '닫기',
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '설정 ${_currentStep + 1} / $_stepCount',
                  style: const TextStyle(
                    fontSize: AppFontSize.small,
                    fontWeight: AppFontWeight.bold,
                    color: AppColors.brandPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
          child: Row(
            children: activeSteps.map((i) {
              final bool done = i < _currentStep;
              final bool current = i == _currentStep;
              Color color;
              if (done) {
                color = AppColors.statusRemain;
              } else if (current) {
                color = AppColors.brandPrimary;
              } else {
                color = Colors.black.withValues(alpha: 0.12);
              }
              return Expanded(
                child: Container(
                  height: 10,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    color: color,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // 1단계: 목표 설정 화면 (고르면 바로 다음으로)
  Widget _buildPurposeStep() {
    return _OnboardingStep(
      title: '목표 설정',
      description: '$appName을 사용하는 목표를 선택해 주세요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BigOption<OnboardingPurpose>(
            value: OnboardingPurpose.diet,
            selected: _purpose == OnboardingPurpose.diet,
            label: OnboardingPurpose.diet.label,
            subtitle: '체중 감량이 목표에요',
            onTap: (v) {
              setState(() => _purpose = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingPurpose>(
            value: OnboardingPurpose.maintain,
            selected: _purpose == OnboardingPurpose.maintain,
            label: OnboardingPurpose.maintain.label,
            subtitle: '현재 체중과 컨디션 유지가 목표에요',
            onTap: (v) {
              setState(() => _purpose = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingPurpose>(
            value: OnboardingPurpose.leanMass,
            selected: _purpose == OnboardingPurpose.leanMass,
            label: OnboardingPurpose.leanMass.label,
            subtitle: '체지방은 최소로, 근육도 천천히 증가시키고 싶어요',
            onTap: (v) {
              setState(() => _purpose = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingPurpose>(
            value: OnboardingPurpose.bulk,
            selected: _purpose == OnboardingPurpose.bulk,
            label: OnboardingPurpose.bulk.label,
            subtitle: '근육 증가가 목표에요',
            onTap: (v) {
              setState(() => _purpose = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingPurpose>(
            value: OnboardingPurpose.ketogenic,
            selected: _purpose == OnboardingPurpose.ketogenic,
            label: OnboardingPurpose.ketogenic.label,
            subtitle: '저탄수, 고지방 위주로 먹을 예정이에요',
            onTap: (v) {
              setState(() => _purpose = v);
              _advanceAfterPick();
            },
          ),
        ],
      ),
    );
  }

  // 2단계: 평소 활동량 설정 화면 (고르면 바로 다음으로)
  Widget _buildActivityStep() {
    return _OnboardingStep(
      title: '평소 활동량',
      description: '일상에서의 활동량을 선택해 주세요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BigOption<OnboardingActivity>(
            value: OnboardingActivity.veryLow,
            selected: _activity == OnboardingActivity.veryLow,
            label: OnboardingActivity.veryLow.label,
            subtitle: '집이 좋아! 활동이 거의 없어요',
            onTap: (v) {
              setState(() => _activity = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingActivity>(
            value: OnboardingActivity.low,
            selected: _activity == OnboardingActivity.low,
            label: OnboardingActivity.low.label,
            subtitle: '주로 앉아있는 학생, 직장인이고 주 1회 운동해요',
            onTap: (v) {
              setState(() => _activity = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingActivity>(
            value: OnboardingActivity.normal,
            selected: _activity == OnboardingActivity.normal,
            label: OnboardingActivity.normal.label,
            subtitle: '출퇴근, 주 2~3회 운동해요',
            onTap: (v) {
              setState(() => _activity = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingActivity>(
            value: OnboardingActivity.high,
            selected: _activity == OnboardingActivity.high,
            label: OnboardingActivity.high.label,
            subtitle: '거의 매일 뛰거나 주 4~5회 운동해요',
            onTap: (v) {
              setState(() => _activity = v);
              _advanceAfterPick();
            },
          ),
          const SizedBox(height: 14),
          _BigOption<OnboardingActivity>(
            value: OnboardingActivity.veryHigh,
            selected: _activity == OnboardingActivity.veryHigh,
            label: OnboardingActivity.veryHigh.label,
            subtitle: '운동 관련 직업, 매일 강도높게 운동해요',
            onTap: (v) {
              setState(() => _activity = v);
              _advanceAfterPick();
            },
          ),
        ],
      ),
    );
  }

  // 3단계: 신체 정보 화면 — 성별·나이·키·체중을 한 화면에서 받는다.
  // 키보드가 한 번만 올라오고, 필드 사이는 키보드의 "다음"으로 이동한다.
  Widget _buildBodyStep() {
    final bool isMaintain = _isMaintain;
    final bool showAgeError = _ageCtrl.text.trim().isNotEmpty && !_ageValid;
    final bool showHeightError =
        _heightCtrl.text.trim().isNotEmpty && !_heightValid;
    final bool showStartError =
        _startWeightCtrl.text.trim().isNotEmpty && !_startWeightValid;
    final bool showGoalError =
        _goalWeightCtrl.text.trim().isNotEmpty && !_goalWeightValid;
    final decimalFormatters = [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
    ];
    const decimalKeyboard = TextInputType.numberWithOptions(decimal: true);

    return _OnboardingStep(
      title: '신체 정보',
      description: isMaintain
          ? '성별, 나이, 키와 현재 체중을 입력해 주세요'
          : '성별, 나이, 키와 현재·목표 체중을 입력해 주세요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _BigOption<OnboardingGender>(
                  value: OnboardingGender.female,
                  selected: _gender == OnboardingGender.female,
                  label: OnboardingGender.female.label,
                  onTap: (v) => setState(() => _gender = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _BigOption<OnboardingGender>(
                  value: OnboardingGender.male,
                  selected: _gender == OnboardingGender.male,
                  label: OnboardingGender.male.label,
                  onTap: (v) => setState(() => _gender = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // 입력칸은 한 줄에 하나씩: 눈이 위에서 아래로만 움직이고, 한 칸의 오류
          // 문구가 옆 칸을 밀지 않는다. "다음"으로 넘어가는 순서도 보이는 순서와 같다.
          AppTextField(
            label: '나이',
            hint: '만 나이',
            suffix: '세',
            errorText: showAgeError ? _ageErrorText : null,
            controller: _ageCtrl,
            focusNode: _ageFocus,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
            onChanged: _updateAge,
            onSubmitted: (_) => _heightFocus.requestFocus(),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: '키',
            suffix: 'cm',
            errorText: showHeightError ? _heightErrorText : null,
            controller: _heightCtrl,
            focusNode: _heightFocus,
            keyboardType: decimalKeyboard,
            inputFormatters: decimalFormatters,
            textInputAction: TextInputAction.next,
            onChanged: _updateHeight,
            onSubmitted: (_) => _startWeightFocus.requestFocus(),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: '현재 체중',
            suffix: 'kg',
            errorText: showStartError ? _weightErrorText : null,
            controller: _startWeightCtrl,
            focusNode: _startWeightFocus,
            keyboardType: decimalKeyboard,
            inputFormatters: decimalFormatters,
            textInputAction: isMaintain
                ? TextInputAction.done
                : TextInputAction.next,
            onChanged: _updateStartWeight,
            onSubmitted: (_) {
              if (!isMaintain) {
                _goalWeightFocus.requestFocus();
              } else if (_canProceed) {
                _goNext();
              }
            },
          ),
          if (!isMaintain) ...[
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: '목표 체중',
              suffix: 'kg',
              errorText: showGoalError ? _weightErrorText : null,
              controller: _goalWeightCtrl,
              focusNode: _goalWeightFocus,
              keyboardType: decimalKeyboard,
              inputFormatters: decimalFormatters,
              textInputAction: TextInputAction.done,
              onChanged: _updateGoalWeight,
              onSubmitted: (_) => _canProceed ? _goNext() : null,
            ),
          ],
        ],
      ),
    );
  }

  // 4단계: 목표 점검 화면
  Widget _buildReviewStep() {
    final targets = _computeReviewTargets();
    final gd = _reviewGoalDate;
    final purpose = _purpose;
    final startW = _parseStartWeight();

    if (targets == null || gd == null || purpose == null || startW == null) {
      // 4단계가 화면에 있을 때는 값이 다 차 있다. 앞 단계에서 PageView가
      // 이 페이지를 미리 만들 때만 여기 온다(화면 밖이라 보이지 않는다).
      return const SizedBox.shrink();
    }

    final isMaintain = purpose == OnboardingPurpose.maintain;
    final today = NutritionCalculator.dateOnly(DateTime.now());
    final goalDay = NutritionCalculator.dateOnly(gd);
    final rawDays = goalDay.difference(today).inDays;
    final totalDays = rawDays < 1 ? 1 : rawDays;

    final ratioLabel = NutritionCalculator.macroRatioLabel(purpose);
    final proteinPerKg = targets.proteinGrams / startW;
    final paceLabel = NutritionCalculator.recommendedPaceLabel(purpose);
    final proteinNote = targets.proteinCapped
        ? '단백질은 체중 1kg당 2.2g을 넘지 않도록 조정했고, 남은 칼로리는 탄수화물과 지방에 비율대로 나눴어요'
        : '단백질은 체중 1kg당 ${proteinPerKg.toStringAsFixed(1)}g으로 계산했어요';
    // 두 줄이 되면 "의료 조언이 아닙니다."가 통째로 둘째 줄에 오게 줄바꿈 없는
    // 띄어쓰기로 잇는다. 402폭에서 "아닙니다."만 혼자 남았다(2026-12-16).
    const disclaimer =
        '본 앱의 목표·칼로리 정보는 일반적인 참고용이며 의료 조언이 아닙니다.';
    final kcalLabel = '${targets.targetCalories.round()}';

    // 탄수화물 카드 오른쪽 끝 윗선에 세운 돋보기 불꽃이. 머리는 일일 목표 칼로리
    // 숫자 줄의 오른쪽 빈 곳까지 올라오므로, 숫자 줄은 그 폭만큼 비운다.
    const double peekEndInset = AppSpacing.sm;
    const double peekWidth =
        AppSizes.reviewMagnifierHeight * FlameMagnifier.aspectRatio;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '목표 점검',
            style: const TextStyle(
              fontSize: AppFontSize.display,
              fontWeight: AppFontWeight.heavy,
              color: AppColors.textInk,
            ),
          ),
          if (!isMaintain) ...[
            const SizedBox(height: 8),
            Text(
              keepAll(paceLabel),
              semanticsLabel: paceLabel,
              style: AppTextStyles.small.copyWith(
                height: AppLineHeight.normal,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    '총 $totalDays일 소요',
                    style: const TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: AppFontWeight.heavy,
                      color: AppColors.brandPrimary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _pickReviewGoalDate,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.brandPrimary,
                    textStyle: const TextStyle(
                      fontWeight: AppFontWeight.bold,
                      fontSize: AppFontSize.body,
                    ),
                  ),
                  child: const Text('기간 변경'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '목표일: ${gd.year}.${gd.month.toString().padLeft(2, '0')}.${gd.day.toString().padLeft(2, '0')}',
              style: TextStyle(
                fontSize: AppFontSize.body,
                color: Colors.black.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ] else
            const SizedBox(height: AppSpacing.lg),
          // 목표 수정 화면의 "총 목표 칼로리"와 같은 모양: 이름 한 줄 + 큰 숫자.
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '일일 목표 칼로리',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: peekWidth + peekEndInset,
                  ),
                  // 아주 큰 글자에서 불꽃이 자리까지 넘으면 통째로 줄인다.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          kcalLabel,
                          style: AppTextStyles.hero.copyWith(
                            color: AppColors.textStrong,
                            fontWeight: AppFontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Text(
                          'kcal',
                          style: AppTextStyles.title.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TopEdgeOverlay(
            alignment: AlignmentDirectional.topEnd,
            padding: const EdgeInsetsDirectional.only(end: peekEndInset),
            overlay: const FlameMagnifier(
              height: AppSizes.reviewMagnifierHeight,
              onLightSurface: true,
            ),
            child: _ReadOnlyMacroTile(
              label: '탄수화물',
              grams: targets.carbGrams,
              color: AppColors.macroCarbOnLight,
            ),
          ),
          const SizedBox(height: 12),
          _ReadOnlyMacroTile(
            label: '단백질',
            grams: targets.proteinGrams,
            color: AppColors.macroProteinOnLight,
          ),
          const SizedBox(height: 12),
          _ReadOnlyMacroTile(
            label: '지방',
            grams: targets.fatGrams,
            color: AppColors.macroFatOnLight,
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '탄:단:지 비율 $ratioLabel',
                  style: const TextStyle(
                    fontSize: AppFontSize.body,
                    fontWeight: AppFontWeight.bold,
                    color: AppColors.textInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  keepAll(proteinNote),
                  semanticsLabel: proteinNote,
                  style: AppTextStyles.small.copyWith(
                    height: AppLineHeight.normal,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            keepAll(disclaimer),
            semanticsLabel: disclaimer,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              height: AppLineHeight.normal,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String buttonText = _isLastStep ? '완료' : '다음';
    final bool keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return KeyboardActions(
      disableScroll: true,
      config: buildKeyboardActionsConfig([
        _ageFocus,
        _heightFocus,
        _startWeightFocus,
        _goalWeightFocus,
      ]),
      child: Scaffold(
        body: SafeArea(
          top: true,
          bottom: false,
          child: ResponsiveContent(
            child: Column(
              children: [
                _buildProgress(),
                Expanded(
                  child: Stack(
                    children: [
                      // 계산 연출 동안 밑의 입력칸은 누름·읽기 도구에서 뺀다.
                      ExcludeSemantics(
                        excluding: _calculating,
                        child: AbsorbPointer(
                          absorbing: _calculating,
                          child: PageView(
                            controller: _pageController,
                            physics: const NeverScrollableScrollPhysics(),
                            onPageChanged: (i) =>
                                setState(() => _currentStep = i),
                            children: [
                              _buildPurposeStep(),
                              _buildActivityStep(),
                              _buildBodyStep(),
                              _buildReviewStep(),
                            ],
                          ),
                        ),
                      ),
                      // 화면 바탕과 같은 면으로 신체 정보를 덮는다. 키보드가 열린
                      // 채 '다음'을 누르면 키보드가 다 내려간 뒤에 띄운다: 이 칸은
                      // 키보드만큼 줄어 있다가 커지므로, 먼저 띄우면 가운데의
                      // 불꽃이가 키보드를 따라 아래로 미끄러진다. 연출 시간(1초)은
                      // 연출이 처음 보인 때부터 잰다.
                      if (_calculating && !keyboardOpen)
                        Positioned.fill(
                          child: ColoredBox(
                            color: AppColors.bgApp,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xl,
                                ),
                                child: OnboardingCalcFlame(
                                  onDone: _finishCalc,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // 선택형 화면은 고르면 바로 넘어가므로 "다음" 버튼을 두지 않는다.
                if (!_isChoiceStep)
                SafeArea(
                  top: false,
                  // 키보드가 올라오면 "완료" 툴바가 버튼을 덮으므로 그만큼 띄운다.
                  minimum: EdgeInsets.fromLTRB(
                    20,
                    0,
                    20,
                    keyboardOpen
                        ? kKeyboardActionsBarHeight + _buttonKeyboardGap
                        : _buttonBottomGap,
                  ),
                  // 토스트가 버튼 위치를 계산할 수 있게 높이를 토큰으로 고정한다.
                  child: SizedBox(
                    width: double.infinity,
                    height: AppSizes.primaryButtonHeight,
                    child: FilledButton(
                      onPressed: (_canProceed && !_submitting && !_calculating)
                          ? _goNext
                          : null,
                      // 신체 정보 "다음"은 다 입력하기 전까지 흰 면으로 덜 강조하고,
                      // 마지막 "완료"는 핵심 동작이라 밤색이다(2026-12-16 사용자
                      // 결정). 저장 중·계산 연출 중에는 글자·색을 그대로 둔다
                      // (스피너 없음).
                      style: _isLastStep
                          ? (_submitting
                              ? AppButtonStyles.primaryCtaNightBusy
                              : AppButtonStyles.primaryCtaNight)
                          // 계산 연출 중에는 누름만 막고 켜진 모양 그대로 둔다.
                          : (_calculating
                              ? AppButtonStyles.primaryCtaBusy
                              : AppButtonStyles.primaryCtaQuietDisabled),
                      child: Text(
                        buttonText,
                        style: const TextStyle(
                          fontSize: AppFontSize.title,
                          fontWeight: AppFontWeight.heavy,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyMacroTile extends StatelessWidget {
  final String label;
  final double grams;
  final Color color;

  const _ReadOnlyMacroTile({
    required this.label,
    required this.grams,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: AppFontSize.body,
                fontWeight: AppFontWeight.bold,
                color: AppColors.textInk,
              ),
            ),
          ),
          Text(
            '${grams.round()} g',
            style: const TextStyle(
              fontSize: AppFontSize.title,
              fontWeight: AppFontWeight.heavy,
              color: AppColors.brandPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingStep extends StatelessWidget {
  final String title;
  final String description;
  final Widget child;

  const _OnboardingStep({
    required this.title,
    required this.description,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: AppFontSize.display,
              fontWeight: AppFontWeight.heavy,
              color: AppColors.textInk,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(
              fontSize: AppFontSize.body,
              color: Colors.black.withValues(alpha: 0.62),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 22),
          child,
        ],
      ),
    );
  }
}

class _BigOption<T> extends StatelessWidget {
  final T value;
  final bool selected;
  final String label;
  final String? subtitle;
  final ValueChanged<T> onTap;

  const _BigOption({
    required this.value,
    required this.selected,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color selectedBg = AppColors.brandPrimary;
    final Color unselectedBg = Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => onTap(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: selected ? selectedBg : unselectedBg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: selected
                  ? AppColors.brandPrimary
                  : Colors.black.withValues(alpha: 0.06),
              width: 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: AppFontSize.title,
                        fontWeight: AppFontWeight.heavy,
                        color: selected ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: AppFontSize.small,
                          height: 1.25,
                          color: selected
                              ? Colors.white.withValues(alpha: 0.78)
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected
                    ? Colors.white
                    : Colors.black.withValues(alpha: 0.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
