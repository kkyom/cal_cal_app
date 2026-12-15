import 'package:flutter/material.dart';
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'keyboard_actions_config.dart';
import 'models.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 검색 화면 "직접 기록" 시트(Figma 19절 M). 음식명·먹은 양·탄단지(식이섬유는
/// 펼쳐서)를 받아 [FoodRecord]로 돌려준다. 닫으면 null.
Future<FoodRecord?> showDirectRecordSheet(BuildContext context) {
  return showModalBottomSheet<FoodRecord>(
    context: context,
    isScrollControlled: true,
    // 상태 표시줄 아래에서 멈춘다. 작은 화면에서 키보드가 올라와 시트가 화면을
    // 다 채워도 손잡이·제목이 상태 표시줄 밑으로 들어가지 않는다.
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const DirectRecordSheet(),
  );
}

/// 빈 칸은 0, 숫자가 아니거나 음수면 null. 소수점은 쉼표도 받는다.
double? _parseGram(String raw) {
  final t = raw.trim().replaceAll(',', '.');
  if (t.isEmpty) return 0;
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite || v < 0) return null;
  return v;
}

class DirectRecordSheet extends StatefulWidget {
  const DirectRecordSheet({super.key});

  @override
  State<DirectRecordSheet> createState() => _DirectRecordSheetState();
}

class _DirectRecordSheetState extends State<DirectRecordSheet> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _carbCtrl = TextEditingController();
  final _proteinCtrl = TextEditingController();
  final _fatCtrl = TextEditingController();
  final _fiberCtrl = TextEditingController();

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
  bool _fiberOpen = false;

  /// "기록에 추가하기"를 눌렀는데 입력이 모자라거나 틀렸을 때 버튼 위에 보이는
  /// 문구. 고치기 시작하면 지운다.
  String? _error;

  /// [_error]를 띄운 때의 입력값. 컨트롤러는 커서만 움직여도 알리므로(틀린
  /// 칸으로 옮겨 줄 때도) 글자가 실제로 바뀌었는지는 이 값과 견줘서 안다.
  String _inputAtError = '';

  String get _inputSnapshot => _controllers.map((c) => c.text).join('\n');

  bool get _hasFieldFocus => _focusNodes.any((n) => n.hasFocus);

  /// 키보드 완료 바의 위아래 이동 순서. 접힌 식이섬유 칸은 건너뛴다.
  List<FocusNode> get _visibleFocusNodes =>
      _fiberOpen ? _focusNodes : _focusNodes.sublist(0, 5);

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
      return _reject('먹은 양을 숫자로 입력해주세요', _amountFocus);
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

    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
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

  Widget _gramField({
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    Color? dot,
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return AppTextField(
      label: label,
      labelLeading: dot == null ? null : _MacroDot(color: dot),
      suffix: 'g',
      controller: controller,
      focusNode: focusNode,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: action,
      onSubmitted: onSubmitted,
    );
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
                      AppSpacing.xl,
                      AppSpacing.xs,
                      AppSpacing.xl,
                      0,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AppSheetHeader(title: '직접 기록'),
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
                                label: '먹은 양',
                                controller: _amountCtrl,
                                focusNode: _amountFocus,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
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
                                action: _fiberOpen
                                    ? TextInputAction.next
                                    : TextInputAction.done,
                                onSubmitted: _fiberOpen
                                    ? null
                                    : (_) => _submit(),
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
                          constraints: const BoxConstraints(
                            minHeight: AppSizes.minTouch,
                          ),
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
                                  icon: const Icon(
                                    LucideIcons.plus,
                                    size: AppSizes.iconSm,
                                  ),
                                  label: const Text('식이섬유'),
                                ),
                              const Spacer(),
                              Semantics(
                                liveRegion: true,
                                label: '계산된 칼로리 $kcal 킬로칼로리',
                                excludeSemantics: true,
                                child: Text(
                                  '$kcal kcal',
                                  style: AppTextStyles.body.copyWith(
                                    color: AppColors.textStrong,
                                    fontWeight: AppFontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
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
                        // 기록으로 이어지는 핵심 동작은 밤색(primaryCtaNight).
                        style: AppButtonStyles.primaryCtaNight,
                        child: const Text('기록에 추가하기'),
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
