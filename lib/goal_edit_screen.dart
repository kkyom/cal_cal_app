import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:keyboard_actions/keyboard_actions.dart';

import 'firestore_service.dart';
// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'goal_date.dart';
import 'keyboard_actions_config.dart';
import 'number_text.dart';
import 'onboarding_goal_calculator.dart';
import 'onboarding_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

// --- 목표 데이터 모델 ---
class GoalData {
  final double carb;
  final double protein;
  final double fat;

  const GoalData({
    required this.carb,
    required this.protein,
    required this.fat,
  });

  int get totalKcal => (carb * 4 + protein * 4 + fat * 9).round();
}

/// 목표 수정 화면에서 "저장"을 누른 결과. 바뀐 것이 없으면 화면은 이것 대신
/// null 을 돌려준다(뒤로 가기와 같다).
class GoalEditResult {
  const GoalEditResult({
    required this.goals,
    required this.goalDate,
    required this.goalDateChanged,
    required this.macrosEdited,
  });

  /// 화면에 보이던 탄단지(자동 목표면 새 목표일로 다시 계산한 미리보기 포함).
  final GoalData goals;

  /// 저장할 목표일. 목표일이 없고 고르지도 않았으면 null.
  final DateTime? goalDate;
  final bool goalDateChanged;

  /// 사용자가 탄단지 칸을 직접 바꿨는지. 목표일만 바꾼 저장은 예전 대시보드
  /// "목표일" 버튼처럼 다루고(자동 목표 유지), 칸을 바꾼 저장은 직접 입력
  /// 목표로 남긴다.
  final bool macrosEdited;

  /// 저장할 것이 있는지. 둘 다 false 인 결과는 만들지 않는다.
  bool get hasChanges => goalDateChanged || macrosEdited;
}

// --- 목표 수정 화면 ---
class GoalEditScreen extends StatefulWidget {
  final GoalData initial;

  /// 목표일 칸을 보일지. 체중 유지 목표에는 목표일이 없다.
  final bool showGoalDate;

  /// 지금 저장된 목표일. 설정 안 했으면 null.
  final DateTime? goalDate;

  /// 목표일이 없을 때 날짜 창을 여는 날(프로필 추천 목표일).
  final DateTime? suggestedGoalDate;

  /// 자동 계산 목표(`GoalsSource.auto`)인지. 자동이면 목표일을 바꿀 때
  /// [recalculate]로 탄단지를 다시 계산해 미리 보여준다.
  final bool autoGoals;

  /// 목표일로 자동 탄단지를 계산한다. 프로필이 모자라면 null(값을 그대로 둔다).
  final GoalData? Function(DateTime goalDate)? recalculate;

  const GoalEditScreen({
    super.key,
    required this.initial,
    this.showGoalDate = false,
    this.goalDate,
    this.suggestedGoalDate,
    this.autoGoals = false,
    this.recalculate,
  });

  @override
  State<GoalEditScreen> createState() => _GoalEditScreenState();
}

class _GoalEditScreenState extends State<GoalEditScreen> {
  late final TextEditingController _carbCtrl;
  late final TextEditingController _proteinCtrl;
  late final TextEditingController _fatCtrl;

  final FocusNode _carbFocus = FocusNode();
  final FocusNode _proteinFocus = FocusNode();
  final FocusNode _fatFocus = FocusNode();

  /// 탄단지 칸 하나에라도 포커스가 있는지. 있으면 키보드 위 완료 바가 본문
  /// 아래를 덮으므로 그만큼 본문을 줄인다. 그래야 누른 칸이나 바의 위·아래
  /// 화살표로 옮겨 간 칸이 바 위로 올라온다(영양성분표 분석과 같다).
  bool _hasFieldFocus = false;

  void _onFieldFocusChanged() {
    final has =
        _carbFocus.hasFocus || _proteinFocus.hasFocus || _fatFocus.hasFocus;
    if (has != _hasFieldFocus) setState(() => _hasFieldFocus = has);
  }

  double _carb = 0;
  double _protein = 0;
  double _fat = 0;

  /// 사용자가 손대지 않았을 때의 탄단지. 자동 목표에서 목표일을 바꾸면 다시
  /// 계산한 값으로 바뀐다. 칸 값이 이것과 다르면 직접 수정한 것으로 본다.
  late GoalData _baseline;
  DateTime? _goalDate;

  bool get _goalDateChanged {
    final a = _goalDate;
    final b = widget.goalDate;
    if (a == null || b == null) return a != b;
    return a.year != b.year || a.month != b.month || a.day != b.day;
  }

  bool get _macrosEdited =>
      _carb != _baseline.carb ||
      _protein != _baseline.protein ||
      _fat != _baseline.fat;

  @override
  void initState() {
    super.initState();
    _baseline = widget.initial;
    _goalDate = widget.goalDate;
    _carb = widget.initial.carb;
    _protein = widget.initial.protein;
    _fat = widget.initial.fat;
    _carbCtrl = TextEditingController(text: _carb.toStringAsFixed(0));
    _proteinCtrl = TextEditingController(text: _protein.toStringAsFixed(0));
    _fatCtrl = TextEditingController(text: _fat.toStringAsFixed(0));
    for (final node in [_carbFocus, _proteinFocus, _fatFocus]) {
      node.addListener(_onFieldFocusChanged);
    }
  }

  /// 날짜 창에서 목표일을 고른다. 저장 전까지는 미리보기라 아무것도 쓰지 않는다.
  /// 자동 목표이고 탄단지를 직접 바꾸지 않았으면 새 목표일로 다시 계산해 칸을
  /// 채운다(저장하면 대시보드가 같은 함수로 계산해 자동 목표로 저장한다).
  Future<void> _pickGoalDate() async {
    final picked = await pickGoalDate(
      context,
      current: _goalDate,
      suggested: widget.suggestedGoalDate,
    );
    if (!mounted || picked == null) return;
    final shouldRecalc = widget.autoGoals && !_macrosEdited;
    setState(() => _goalDate = picked);
    if (!shouldRecalc) return;
    final goals = widget.recalculate?.call(picked);
    if (goals == null) return;
    setState(() {
      _baseline = goals;
      _carb = goals.carb;
      _protein = goals.protein;
      _fat = goals.fat;
      _carbCtrl.text = goals.carb.toStringAsFixed(0);
      _proteinCtrl.text = goals.protein.toStringAsFixed(0);
      _fatCtrl.text = goals.fat.toStringAsFixed(0);
    });
  }

  /// 카드 꼬리표가 '자동 계산'인지. 자동 목표이고 탄단지를 직접 바꾸지 않았을
  /// 때만이다. 이때만 목표일을 바꾸면 칼로리가 다시 계산된다. 아니면 '직접
  /// 입력'이고 목표일을 바꿔도 칼로리는 그대로다.
  bool get _autoCalculated => widget.autoGoals && !_macrosEdited;

  @override
  void dispose() {
    _carbCtrl.dispose();
    _proteinCtrl.dispose();
    _fatCtrl.dispose();
    _carbFocus.dispose();
    _proteinFocus.dispose();
    _fatFocus.dispose();
    super.dispose();
  }

  int get _totalKcal => (_carb * 4 + _protein * 4 + _fat * 9).round();

  /// 탄단지 묶음 위 간격. 탄수화물 칸 윗선에 건 빼꼼 불꽃이의 보이는 높이
  /// (약 40)에 `xs`를 더해 머리가 위 줄(목표일, 합계 카드)에 닿지 않게 한다.
  static final double _peekClearance =
      FlamePeek.visibleHeight(AppSizes.reviewPeekHeight) + AppSpacing.xs;

  void _onChanged() {
    setState(() {
      _carb = double.tryParse(_carbCtrl.text) ?? 0;
      _protein = double.tryParse(_proteinCtrl.text) ?? 0;
      _fat = double.tryParse(_fatCtrl.text) ?? 0;
    });
  }

  /// "저장": 바뀐 것이 없으면 null 로 닫는다. 결과를 돌려주면 호출부가 자동
  /// 목표를 직접 입력(manual)으로 바꿔 저장해 버린다. 버튼을 끄지 않는 것은,
  /// 손대지 않고 "저장"으로 나가려는 사람에게 눌리지 않는 버튼보다 닫히는 편이
  /// 덜 헷갈려서다.
  void _save() {
    if (!_goalDateChanged && !_macrosEdited) {
      Navigator.pop(context);
      return;
    }
    Navigator.pop(
      context,
      GoalEditResult(
        goals: GoalData(carb: _carb, protein: _protein, fat: _fat),
        goalDate: _goalDate,
        goalDateChanged: _goalDateChanged,
        macrosEdited: _macrosEdited,
      ),
    );
  }

  /// "처음부터 다시 설정": 확인 창을 거쳐 이 화면을 온보딩으로 바꾼다.
  Future<void> _restartGoalSetup() async {
    final confirmed = await showConfirmDialog(
      context,
      title: '목표 재설정',
      message: '목표 설정을 처음부터 다시 해볼까요?',
      confirmLabel: '다시 설정',
      barrierDismissible: false,
    );
    if (!confirmed) return;
    if (!mounted) return;

    // GoalEdit만 온보딩으로 교체한다. AuthGate(루트)는 유지해야
    // 이후 로그아웃 시 로그인 화면으로 돌아갈 수 있다.
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (onboardingContext) => OnboardingScreen(
          onFinished: (result) async {
            final goal = calculateGoalsFromOnboarding(result);
            // 프로필·목표(자동 계산)·목표일·완료 플래그를 한 번의
            // 쓰기로 저장하고 서버 반영까지 기다린다. 실패하면
            // 예외가 OnboardingScreen 으로 전파돼 재시도 안내가 뜬다.
            await FirestoreService.completeOnboarding(
              profile: result,
              carbGoal: goal.carb,
              proteinGoal: goal.protein,
              fatGoal: goal.fat,
              goalDate: result.goalDate,
            );

            // 새 대시보드를 push하지 않고, AuthGate 아래 기존
            // 대시보드까지 pop한다. 목표 변경은 Firestore 리스너로 반영된다.
            if (!onboardingContext.mounted) return;
            Navigator.of(
              onboardingContext,
            ).popUntil((route) => route.isFirst);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return KeyboardActions(
      disableScroll: true,
      config: buildKeyboardActionsConfig([
        _carbFocus,
        _proteinFocus,
        _fatFocus,
      ]),
      child: Scaffold(
        appBar: AppBar(title: const Text('목표 수정')),
        // "저장"·"처음부터 다시 설정"은 화면 아래에 고정한다(2026-12-19 사용자
        // 결정). 키보드가 올라오면 Scaffold 가 본문만 키보드 위로 줄이고 이
        // 줄은 화면 맨 아래, 키보드 밑에 남는다. 버튼 둘(약 120)까지 키보드
        // 위로 올리면 작은 화면에서 고치는 칸이 보일 자리가 없다. 키보드 밑에
        // 있는 동안은 그리지도, 읽기 도구에 알리지도 않는다: iOS 26 키보드는
        // 반투명이라 밤색 "저장"이 키보드 너머로 비친다. 자리는 그대로 두어
        // 본문 배치는 바뀌지 않는다.
        bottomNavigationBar: Visibility(
          visible: !keyboardOpen,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: _GoalEditActions(
            onSave: _save,
            onRestart: _restartGoalSetup,
          ),
        ),
        // 완료 바가 덮는 만큼 본문을 줄인다. 올라올 때는 바로, 내려갈 때만
        // 바가 사라지는 움직임에 맞춘다.
        body: AnimatedPadding(
          duration: _hasFieldFocus
              ? Duration.zero
              : AppMotion.keyboardBarDismiss,
          curve: AppMotion.keyboardBarDismissCurve,
          padding: EdgeInsets.only(
            bottom: _hasFieldFocus ? kKeyboardActionsBarHeight : 0,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xs,
              AppSpacing.screenHorizontal,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TotalKcalCard(
                  totalKcal: _totalKcal,
                  carbKcal: _carb * 4,
                  proteinKcal: _protein * 4,
                  fatKcal: _fat * 9,
                  autoCalculated: _autoCalculated,
                ),

                // 목표일 줄이 없으면(체중 유지) 카드 바로 아래가 탄단지 칸이라
                // 불꽃이 머리 자리를 둔다.
                SizedBox(
                  height: widget.showGoalDate ? AppSpacing.xl : _peekClearance,
                ),

                if (widget.showGoalDate) ...[
                  AppInlinePickerField(
                    label: '목표일',
                    // 남은 날 수는 이름 옆 작은 글자, 날짜는 오른쪽 값이다.
                    meta: _goalDate == null
                        ? null
                        : formatGoalDaysLeft(_goalDate!),
                    value: _goalDate == null ? null : formatGoalDate(_goalDate!),
                    placeholder: '정해주세요',
                    onTap: _pickGoalDate,
                  ),
                  SizedBox(height: _peekClearance),
                ],

                // 탄수화물 칸 오른쪽 끝 윗선에 빼꼼 불꽃이를 건다(온보딩 목표
                // 점검과 같은 자리와 크기). 머리가 위 줄에 닿지 않게 위 간격을
                // 보이는 높이만큼 둔다([_peekClearance]).
                TopEdgeOverlay(
                  alignment: AlignmentDirectional.topEnd,
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  overlay: const FlamePeek(height: AppSizes.reviewPeekHeight),
                  child: _MacroField(
                    label: '탄수화물',
                    grams: _carb,
                    kcalPerGram: 4,
                    controller: _carbCtrl,
                    focusNode: _carbFocus,
                    onChanged: (_) => _onChanged(),
                    color: AppColors.macroCarbOnLight,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _MacroField(
                  label: '단백질',
                  grams: _protein,
                  kcalPerGram: 4,
                  controller: _proteinCtrl,
                  focusNode: _proteinFocus,
                  onChanged: (_) => _onChanged(),
                  color: AppColors.macroProteinOnLight,
                ),
                const SizedBox(height: AppSpacing.md),
                _MacroField(
                  label: '지방',
                  grams: _fat,
                  kcalPerGram: 9,
                  controller: _fatCtrl,
                  focusNode: _fatFocus,
                  onChanged: (_) => _onChanged(),
                  color: AppColors.macroFatOnLight,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 목표 수정 아래 고정 줄: "저장"(`primaryCta`) 위, "처음부터 다시 설정"
/// (`secondaryCta`) 아래, 사이 `xs`. 사진 인식의 `ScanRetakeBar`와 같은 쌓기다.
/// 아래 여백은 온보딩 "다음/완료"처럼 안전 영역과 `sm` 중 큰 값이다.
class _GoalEditActions extends StatelessWidget {
  const _GoalEditActions({required this.onSave, required this.onRestart});

  final VoidCallback onSave;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.sm,
        AppSpacing.screenHorizontal,
        AppSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: AppSizes.primaryButtonHeight,
            child: FilledButton(
              onPressed: onSave,
              style: AppButtonStyles.primaryCta,
              child: const Text('저장'),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            height: AppSizes.primaryButtonHeight,
            child: TextButton(
              onPressed: onRestart,
              style: AppButtonStyles.secondaryCta,
              child: const Text('처음부터 다시 설정'),
            ),
          ),
        ],
      ),
    );
  }
}

/// 하루 목표 칼로리 + 계산 방식 꼬리표 + 탄단지 몫 막대(Figma 523:98).
class _TotalKcalCard extends StatelessWidget {
  const _TotalKcalCard({
    required this.totalKcal,
    required this.carbKcal,
    required this.proteinKcal,
    required this.fatKcal,
    required this.autoCalculated,
  });

  final int totalKcal;
  final double carbKcal;
  final double proteinKcal;
  final double fatKcal;
  final bool autoCalculated;

  @override
  Widget build(BuildContext context) {
    final colors = [
      AppColors.macroCarbOnLight,
      AppColors.macroProteinOnLight,
      AppColors.macroFatOnLight,
    ];
    // flex 는 정수라 0.1kcal 단위로 나눈다. 모두 0 이면 막대를 그리지 않는다.
    final flexes = [
      for (final kcal in [carbKcal, proteinKcal, fatKcal]) (kcal * 10).round(),
    ];
    final hasBar = flexes.any((f) => f > 0);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '하루 목표',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _GoalSourceTag(autoCalculated: autoCalculated),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          // 한 글자 덩이라 아주 좁거나 글자가 크면 'kcal'만 다음 줄로 내려간다
          // (Row 였으면 쉼표가 든 숫자가 칸을 넘쳤다).
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: withThousands(totalKcal),
                  style: AppTextStyles.hero.copyWith(
                    color: AppColors.textStrong,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
                TextSpan(
                  text: ' kcal',
                  style: AppTextStyles.title.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (hasBar) ...[
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(
                AppSizes.compositionBarHeight / 2,
              ),
              child: SizedBox(
                height: AppSizes.compositionBarHeight,
                child: Row(
                  children: [
                    for (var i = 0; i < flexes.length; i++)
                      if (flexes[i] > 0)
                        Expanded(
                          flex: flexes[i],
                          child: Container(
                            color: colors[i],
                            // 몫 사이 2px 틈은 카드 면(흰색)으로 둔다.
                            margin: EdgeInsets.only(
                              left: flexes.take(i).any((f) => f > 0) ? 2 : 0,
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 하루 목표가 어떻게 정해지는지 알리는 꼬리표. 마이 식단 '직접 입력'
/// 꼬리표(`_GreyTag`)와 같은 모양이고, '자동 계산'만 옅은 브랜드 면이다.
/// 예전 목표일 칸 아래 안내 세 가지와 '저장 전' 표시를 이것 하나로 바꿨다.
class _GoalSourceTag extends StatelessWidget {
  const _GoalSourceTag({required this.autoCalculated});

  final bool autoCalculated;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs / 2,
      ),
      decoration: BoxDecoration(
        color: autoCalculated
            ? AppColors.brandPrimaryTint
            : AppColors.tagNeutral,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        autoCalculated ? '자동 계산' : '직접 입력',
        maxLines: 1,
        style: AppTextStyles.caption.copyWith(
          color: autoCalculated
              ? AppColors.brandPrimary
              : AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// 탄단지 칸 이름 앞 색 막대(온보딩 목표 점검과 같은 모양). 색을 짚는
/// 그래픽이라 흰 면 위 탄수화물 색도 쓸 수 있다.
class _MacroBar extends StatelessWidget {
  const _MacroBar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: AppSizes.macroLabelBarWidth,
    height: AppSizes.macroLabelBarHeight,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.xs),
    ),
  );
}

/// 탄단지 g 입력. 칸 안 왼쪽에 색 막대(그래픽)·이름·그 줄의 kcal, 오른쪽에 g.
class _MacroField extends StatelessWidget {
  final String label;
  final double grams;
  final int kcalPerGram;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final Color color;

  const _MacroField({
    required this.label,
    required this.grams,
    required this.kcalPerGram,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return AppInlineTextField(
      label: label,
      leading: _MacroBar(color: color),
      // 앱의 숫자 표기(천 단위 쉼표 + kcal 앞 띄어쓰기, DESIGN_RULES 8절).
      meta: '${kcalNumber(grams * kcalPerGram)} kcal',
      suffix: 'g',
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
      ],
    );
  }
}
