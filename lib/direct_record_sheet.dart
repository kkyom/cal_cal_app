import 'package:flutter/material.dart';
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'food_item.dart';
import 'home_meal_list.dart' show withObjectParticle;
import 'keyboard_actions_config.dart';
import 'models.dart';
import 'number_text.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 직접 기록 시트([DirectRecordSheet])가 닫히며 돌려주는 것.
class DirectRecordResult {
  const DirectRecordResult(this.record, {this.saveToMyDiet = false});

  /// 적은 음식. 양은 [FoodRecord.sourceLoggedAmount] 다.
  final FoodRecord record;

  /// '마이 식단에도 저장'을 켠 채 눌렀다.
  final bool saveToMyDiet;
}

/// 식사를 기록하는 중에 여는 "직접 기록" 시트(Figma 19절 M). 음식명·먹은 양·
/// 탄단지(식이섬유는 펼쳐서)를 받고, 버튼 위 '마이 식단에도 저장' 스위치(기본
/// 꺼짐)를 켜면 마이 식단에도 저장하라고 알린다. 닫으면 null.
///
/// [offerMyDietSave]가 false 면 스위치를 두지 않는다. 게스트는 마이 식단을
/// 쓰지 못한다(Figma 28절 J-5).
Future<DirectRecordResult?> showDirectRecordSheet(
  BuildContext context, {
  bool offerMyDietSave = true,
}) => showFoodEntrySheet(
  context,
  DirectRecordSheet(offerMyDietSave: offerMyDietSave),
);

/// [sheet]를 바텀시트로 띄운다. 직접 기록·마이 식단 직접 입력이 같이 쓴다.
///
/// 시트는 상태 표시줄 아래에서 멈춘다(`useSafeArea`). 작은 화면에서 키보드가
/// 올라와 시트가 화면을 다 채워도 손잡이·제목이 상태 표시줄 밑으로 들어가지
/// 않는다.
Future<DirectRecordResult?> showFoodEntrySheet(
  BuildContext context,
  DirectRecordSheet sheet,
) {
  return showModalBottomSheet<DirectRecordResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => sheet,
  );
}

/// 고칠 때 칸에 미리 채울 숫자. 정수면 소수점 없이, 아니면 소수 셋째 자리까지
/// 두고 끝의 0은 뗀다(나눗셈에서 생긴 14.000000000000002 같은 꼬리를 감춘다).
String _inputText(double v) {
  if (v.isNaN || v.isInfinite) return '';
  return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

/// 읽기 전용 영양 줄의 숫자. 목록 카드와 같이 정수 근처면 정수, 아니면 한 자리.
String _displayText(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  if ((v - v.round()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

/// 빈 칸은 0, 숫자가 아니거나 음수면 null. 소수점은 쉼표도 받는다.
double? _parseGram(String raw) {
  final t = raw.trim().replaceAll(',', '.');
  if (t.isEmpty) return 0;
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite || v < 0) return null;
  return v;
}

/// 음식명 + 양 한 줄, 탄수화물·단백질·지방 한 줄(Figma 19절 M)로 음식 하나를
/// 적는 시트. 쓰는 곳마다 제목·양 칸 이름·버튼 글자·처음 값·스위치를 바꾼다.
///
/// - 식사 기록 중 "직접 기록"([showDirectRecordSheet]): 기본값 그대로, 스위치를
///   둔다. 버튼은 기록으로 이어지는 핵심 동작이라 밤색(`primaryCtaNight`).
/// - 마이 식단 "직접 입력": 제목 '직접 입력', 칸 이름 '기준량', 버튼 '마이 식단에
///   저장'. 기록이 아니라 [recordsMeal] false 로 남색(`primaryCta`).
/// - 마이 식단 "음식 수정": 제목 '음식 수정', 버튼 '저장'. 직접 입력한 음식은
///   [initialFood]로 모든 칸을 채워 열고, 검색한 음식은 [nutritionLocked]로 이름과
///   기준량만 받고 영양은 1g(ml)당 값으로 셈해 읽기 전용으로 보인다.
///
/// 입력이 모자라거나 틀리면 버튼 위 한 줄로 알리고 그 칸으로 옮긴다. 버튼 줄은
/// 스크롤 밖 아래에 붙어 있어, 작은 화면에서 키보드가 올라와 칸이 스크롤돼도
/// 버튼과 거절 문구는 키보드 위에 보인다.
class DirectRecordSheet extends StatefulWidget {
  const DirectRecordSheet({
    super.key,
    this.title = '직접 기록',
    this.amountLabel = '먹은 양',
    this.submitLabel = '기록에 추가하기',
    this.recordsMeal = true,
    this.initialName = '',
    this.offerMyDietSave = false,
    this.validate,
    this.initialFood,
    this.nutritionLocked = false,
  }) : assert(!nutritionLocked || initialFood != null);

  /// 시트 제목.
  final String title;

  /// 양 칸 이름. 식사에 담을 때 '먹은 양', 마이 식단에 둘 때 '기준량'(이 양
  /// 기준의 영양 값).
  final String amountLabel;

  /// 아래 채운 버튼 글자.
  final String submitLabel;

  /// 버튼을 누르면 식사에 기록되는가. 그러면 버튼 면이 밤색이다(디자인 규칙
  /// 2절 "기록으로 이어지는 버튼").
  final bool recordsMeal;

  /// 처음 음식명 칸 값(마이 식단 검색에서 결과가 없을 때의 검색어).
  final String initialName;

  /// 버튼 위에 '마이 식단에도 저장' 스위치를 둔다(식사 기록 중에만).
  final bool offerMyDietSave;

  /// 칸 검사를 다 통과한 뒤 한 번 더 보는 검사. 문구를 돌려주면 버튼 위에
  /// 보이고 음식명 칸으로 옮긴다(마이 식단에 같은 음식이 이미 있을 때).
  final String? Function(FoodRecord record)? validate;

  /// 고칠 때 칸에 미리 채울 음식(이름·기준량·탄단지·식이섬유). 식이섬유가
  /// 있으면 그 칸을 펼쳐 둔다. 주면 [initialName]은 쓰지 않는다.
  final FoodItem? initialFood;

  /// 검색한 음식을 고칠 때(Figma 20절 I-2): 이름과 양만 받고, 영양은
  /// [initialFood]의 1g(ml)당 값에 양을 곱해 읽기 전용으로 보인다. 양 칸 단위는
  /// 그 음식의 단위(g 또는 ml)다.
  final bool nutritionLocked;

  @override
  State<DirectRecordSheet> createState() => _DirectRecordSheetState();
}

class _DirectRecordSheetState extends State<DirectRecordSheet> {
  late final _nameCtrl = TextEditingController(
    text: widget.initialFood?.name ?? widget.initialName,
  );
  late final _amountCtrl = _initial((f) => f.servingAmount);
  late final _carbCtrl = _initial((f) => f.carb);
  late final _proteinCtrl = _initial((f) => f.protein);
  late final _fatCtrl = _initial((f) => f.fat);
  late final _fiberCtrl = _initial((f) => f.fiber);

  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _carbFocus = FocusNode();
  final _proteinFocus = FocusNode();
  final _fatFocus = FocusNode();
  final _fiberFocus = FocusNode();

  late final List<FocusNode> _focusNodes = [
    _nameFocus,
    _amountFocus,
    _carbFocus,
    _proteinFocus,
    _fatFocus,
    _fiberFocus,
  ];

  late final List<TextEditingController> _controllers = [
    _nameCtrl,
    _amountCtrl,
    _carbCtrl,
    _proteinCtrl,
    _fatCtrl,
    _fiberCtrl,
  ];

  /// "+ 식이섬유"를 눌러 식이섬유 칸을 펼쳤는가. 한 번 펼치면 접지 않는다.
  /// 고치는 음식에 식이섬유가 있으면 펼친 채로 연다.
  late bool _fiberOpen =
      !widget.nutritionLocked && (widget.initialFood?.fiber ?? 0) > 0;

  /// '마이 식단에도 저장' 스위치. 시트를 열 때마다 꺼진 채로 시작한다.
  bool _saveToMyDiet = false;

  /// 버튼을 눌렀는데 입력이 모자라거나 틀렸을 때 버튼 위에 보이는 문구.
  /// 고치기 시작하면 지운다.
  String? _error;

  /// [_error]를 띄운 때의 입력값. 컨트롤러는 커서만 움직여도 알리므로(틀린
  /// 칸으로 옮겨 줄 때도) 글자가 실제로 바뀌었는지는 이 값과 견줘서 안다.
  String _inputAtError = '';

  String get _inputSnapshot => _controllers.map((c) => c.text).join('\n');

  bool get _hasFieldFocus => _focusNodes.any((n) => n.hasFocus);

  /// 키보드 완료 바의 위아래 이동 순서. 접힌 식이섬유 칸은 건너뛴다. 영양을
  /// 고칠 수 없으면 음식명·양뿐이다.
  List<FocusNode> get _visibleFocusNodes {
    if (widget.nutritionLocked) return _focusNodes.sublist(0, 2);
    return _fiberOpen ? _focusNodes : _focusNodes.sublist(0, 5);
  }

  /// 양 칸 단위. 검색한 음식은 그 음식의 단위(g 또는 ml).
  String get _amountUnit =>
      widget.nutritionLocked ? widget.initialFood!.servingUnit : 'g';

  TextEditingController _initial(double Function(FoodItem food) pick) {
    final food = widget.initialFood;
    return TextEditingController(
      text: food == null ? '' : _inputText(pick(food)),
    );
  }

  @override
  void initState() {
    super.initState();
    for (final node in _focusNodes) {
      node.addListener(_onFocusChanged);
    }
    for (final ctrl in _controllers) {
      ctrl.addListener(_onInputChanged);
    }
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node
        ..removeListener(_onFocusChanged)
        ..dispose();
    }
    for (final ctrl in _controllers) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// 글자가 바뀌면 칼로리를 다시 그리고, 고치기 시작했으면 거절 문구를 지운다.
  void _onInputChanged() {
    if (!mounted) return;
    setState(() {
      if (_error != null && _inputSnapshot != _inputAtError) _error = null;
    });
  }

  /// 입력 중인 탄단지로 셈한 칼로리. 기록과 같은 식([FoodRecord.kcal])을 쓴다.
  /// 숫자가 아닌 칸은 0으로 본다.
  double get _kcal => FoodRecord(
    name: '',
    carb: _parseGram(_carbCtrl.text) ?? 0,
    protein: _parseGram(_proteinCtrl.text) ?? 0,
    fat: _parseGram(_fatCtrl.text) ?? 0,
    fiber: _parseGram(_fiberCtrl.text) ?? 0,
  ).kcal;

  /// 식이섬유 칸을 펼치고, 그려진 뒤 그 칸으로 옮긴다.
  void _openFiber() {
    setState(() => _fiberOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fiberFocus.requestFocus();
    });
  }

  /// 틀린 곳을 알리고 그 칸으로 옮겨 준다. 접힌 식이섬유 칸이면 펼친다.
  void _reject(String message, FocusNode field) {
    setState(() {
      _error = message;
      _inputAtError = _inputSnapshot;
    });
    if (field == _fiberFocus && !_fiberOpen) {
      _openFiber();
    } else {
      field.requestFocus();
    }
  }

  void _submit() {
    if (!mounted) return;
    final name = _nameCtrl.text.trim();
    final amount = _parseGram(_amountCtrl.text);
    final carb = _parseGram(_carbCtrl.text);
    final protein = _parseGram(_proteinCtrl.text);
    final fat = _parseGram(_fatCtrl.text);
    final fiber = _parseGram(_fiberCtrl.text);

    if (name.isEmpty) {
      return _reject('음식명을 입력해주세요', _nameFocus);
    }
    if (amount == null || amount <= 0) {
      return _reject(
        '${withObjectParticle(widget.amountLabel)} 숫자로 입력해주세요',
        _amountFocus,
      );
    }
    if (widget.nutritionLocked) {
      final food = widget.initialFood!;
      return _accept(
        FoodRecord(
          name: name,
          carb: food.carbFor(amount),
          protein: food.proteinFor(amount),
          fat: food.fatFor(amount),
          fiber: food.fiberFor(amount),
          kcalOverride: food.kcalFor(amount),
          sourceLoggedAmount: amount,
        ),
      );
    }
    if (carb == null) {
      return _reject('탄수화물은 숫자로 입력해주세요', _carbFocus);
    }
    if (protein == null) {
      return _reject('단백질은 숫자로 입력해주세요', _proteinFocus);
    }
    if (fat == null) {
      return _reject('지방은 숫자로 입력해주세요', _fatFocus);
    }
    if (fiber == null) {
      return _reject('식이섬유는 숫자로 입력해주세요', _fiberFocus);
    }
    if ((carb + protein + fat) <= 0) {
      return _reject('탄수화물·단백질·지방 중 하나는 입력해주세요', _carbFocus);
    }
    if (fiber > carb) {
      return _reject('식이섬유는 탄수화물보다 많을 수 없어요', _fiberFocus);
    }

    _accept(
      FoodRecord(
        name: name,
        carb: carb,
        protein: protein,
        fat: fat,
        fiber: fiber,
        sourceLoggedAmount: amount,
      ),
    );
  }

  /// 칸 검사를 통과한 [record]를 마지막 검사([DirectRecordSheet.validate])에
  /// 걸고, 통과하면 시트를 닫으며 돌려준다.
  void _accept(FoodRecord record) {
    if (widget.validate?.call(record) case final message?) {
      return _reject(message, _nameFocus);
    }

    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      DirectRecordResult(
        record,
        saveToMyDiet: widget.offerMyDietSave && _saveToMyDiet,
      ),
    );
  }

  Widget _gramField({
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    Color? dot,
    String unit = 'g',
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return AppTextField(
      label: label,
      labelLeading: dot == null ? null : _MacroDot(color: dot),
      suffix: unit,
      controller: controller,
      focusNode: focusNode,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: action,
      onSubmitted: onSubmitted,
    );
  }

  static const String _lockedNote = '검색한 음식은 영양 값을 고칠 수 없어요';

  /// 스크롤하는 칸들: 머리 → 음식명·양 → 탄단지 → (식이섬유) → 칼로리 줄 →
  /// (스위치). 검색한 음식을 고칠 때는 탄단지 대신 읽기 전용 영양 상자.
  Widget _fields(int kcal) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSheetHeader(title: widget.title),
        if (widget.nutritionLocked) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            keepAll(_lockedNote),
            semanticsLabel: _lockedNote,
            style: AppTextStyles.small.copyWith(color: AppColors.textSecondary),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppTextField(
                label: '음식명',
                controller: _nameCtrl,
                focusNode: _nameFocus,
                textInputAction: TextInputAction.next,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            SizedBox(
              width: AppSizes.directAmountFieldWidth,
              child: _gramField(
                label: widget.amountLabel,
                controller: _amountCtrl,
                focusNode: _amountFocus,
                unit: _amountUnit,
                action: widget.nutritionLocked
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: widget.nutritionLocked ? (_) => _submit() : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (widget.nutritionLocked)
          _LockedNutrition(
            food: widget.initialFood!,
            amount: _parseGram(_amountCtrl.text) ?? 0,
          )
        else
          ..._macroFields(kcal),
        if (widget.offerMyDietSave)
          _MyDietSaveSwitch(
            value: _saveToMyDiet,
            onChanged: (v) => setState(() => _saveToMyDiet = v),
          ),
      ],
    );
  }

  /// 탄단지 줄 → (식이섬유) → 칼로리 줄. 영양을 고칠 수 있을 때만.
  List<Widget> _macroFields(int kcal) {
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _gramField(
              label: '탄수화물',
              dot: AppColors.macroCarbOnLight,
              controller: _carbCtrl,
              focusNode: _carbFocus,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: _gramField(
              label: '단백질',
              dot: AppColors.macroProteinOnLight,
              controller: _proteinCtrl,
              focusNode: _proteinFocus,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: _gramField(
              label: '지방',
              dot: AppColors.macroFatOnLight,
              controller: _fatCtrl,
              focusNode: _fatFocus,
              action: _fiberOpen ? TextInputAction.next : TextInputAction.done,
              onSubmitted: _fiberOpen ? null : (_) => _submit(),
            ),
          ),
        ],
      ),
      if (_fiberOpen) ...[
        const SizedBox(height: AppSpacing.md),
        _gramField(
          label: '식이섬유 (선택)',
          dot: AppColors.macroFiber,
          controller: _fiberCtrl,
          focusNode: _fiberFocus,
          action: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
      ],
      const SizedBox(height: AppSpacing.xs),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
        child: Row(
          children: [
            if (!_fiberOpen)
              TextButton.icon(
                onPressed: _openFiber,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.brandPrimary,
                  textStyle: AppTextStyles.small.copyWith(
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
                icon: const Icon(LucideIcons.plus, size: AppSizes.iconSm),
                label: const Text('식이섬유'),
              ),
            const Spacer(),
            Semantics(
              liveRegion: true,
              label: '계산된 칼로리 $kcal 킬로칼로리',
              excludeSemantics: true,
              child: Text(
                '${withThousands(kcal)} kcal',
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    // 툴바 패딩은 포커스에 묶어 키보드 dismiss와 동시에 줄인다.
    // (viewInsets == 0이 된 뒤에 툴바 높이를 빼면 한 단계 더 떨어지는 느낌이 난다.)
    final barInset = _hasFieldFocus ? kKeyboardActionsBarHeight : 0.0;
    final kcal = _kcal.round();

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: AnimatedPadding(
        // 올라올 때는 즉시, 내려갈 때만 툴바 dismiss와 맞춘다.
        duration: barInset > 0 ? Duration.zero : AppMotion.keyboardBarDismiss,
        curve: AppMotion.keyboardBarDismissCurve,
        padding: EdgeInsets.only(bottom: barInset),
        child: KeyboardActions(
          disableScroll: true,
          config: buildKeyboardActionsConfig(_visibleFocusNodes),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 자리가 모자라면(작은 화면 + 키보드) 칸만 스크롤하고 아래
                // 버튼 줄은 남긴다. 누른 칸은 스크롤이 보이는 곳으로 옮긴다.
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sheetHorizontal,
                      AppSpacing.xs,
                      AppSpacing.sheetHorizontal,
                      0,
                    ),
                    child: _fields(kcal),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sheetHorizontal,
                    0,
                    AppSpacing.sheetHorizontal,
                    AppSpacing.xl,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error case final error?) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            keepAll(error),
                            semanticsLabel: error,
                            style: AppTextStyles.small.copyWith(
                              color: AppColors.textDanger,
                              fontWeight: AppFontWeight.semibold,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      FilledButton(
                        onPressed: _submit,
                        // 기록으로 이어지는 핵심 동작은 밤색(primaryCtaNight),
                        // 마이 식단에만 두는 저장은 남색(primaryCta).
                        style: widget.recordsMeal
                            ? AppButtonStyles.primaryCtaNight
                            : AppButtonStyles.primaryCta,
                        child: Text(widget.submitLabel),
                      ),
                    ],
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

/// 직접 기록 시트 버튼 위의 '마이 식단에도 저장' 줄. 글자를 눌러도 켜고 끈다.
/// 읽기 도구에는 글자와 스위치를 한 덩이로 알린다.
class _MyDietSaveSwitch extends StatelessWidget {
  const _MyDietSaveSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  static const String _label = '마이 식단에도 저장';

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => onChanged(!value),
              child: Text(
                keepAll(_label),
                semanticsLabel: _label,
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.textStrong,
                ),
              ),
            ),
          ),
          AppSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 검색한 음식을 고칠 때의 영양(Figma 20절 I-2): 지금 양에 맞춰 셈한 kcal 과
/// 탄단지 한 줄. 고칠 수 없어 입력칸이 아니라 옅은 면 위 글자다. 양을 바꾸면
/// 읽기 도구가 바뀐 값을 알린다.
class _LockedNutrition extends StatelessWidget {
  const _LockedNutrition({required this.food, required this.amount});

  final FoodItem food;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final basis = FoodItem.formatServingLabel(amount, food.servingUnit);
    final kcal = _displayText(food.kcalFor(amount));
    final secondary = AppTextStyles.small.copyWith(
      color: AppColors.textSecondary,
    );
    return Semantics(
      liveRegion: true,
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: AppColors.bgApp,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text('영양성분 ($basis 기준)', style: secondary)),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '${groupThousands(kcal)} kcal',
                    style: AppTextStyles.bodyStrong.copyWith(
                      color: AppColors.textStrong,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              FoodMacroLine(
                carb: _displayText(food.carbFor(amount)),
                protein: _displayText(food.proteinFor(amount)),
                fat: _displayText(food.fatFor(amount)),
                style: AppTextStyles.small,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 입력칸 레이블 앞 매크로 색 점(8).
class _MacroDot extends StatelessWidget {
  const _MacroDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.legendDot,
      height: AppSizes.legendDot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
