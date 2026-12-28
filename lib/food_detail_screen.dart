import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'food_item.dart';
import 'keyboard_actions_config.dart';
import 'number_text.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

class FoodDetailScreen extends StatefulWidget {
  final FoodItem food;

  /// 기록에서 다시 열 때 등, 텍스트필드·비례 계산의 초기 섭취량.
  final double? initialInputAmount;

  /// 이미 담은 음식의 양을 고치려고 열었는지(검색 화면의 담은 목록, 사진 분석
  /// 결과의 수정). true면 하단 버튼이 '양 바꾸기'다.
  final bool editing;

  /// 지금 양을 마이 식단의 기준량으로 저장하고, 저장된 음식을 돌려준다. 그사이
  /// 다른 기기에서 지워져 저장할 항목이 없으면 null. 마이 식단에서 열 때만
  /// 넘기고, 넘기면 주요 버튼 위에 '이 양을 마이 식단에 저장'이 보인다.
  final FoodItem? Function(double amount)? onSaveServing;

  const FoodDetailScreen({
    super.key,
    required this.food,
    this.initialInputAmount,
    this.editing = false,
    this.onSaveServing,
  });

  @override
  State<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends State<FoodDetailScreen> {
  late final TextEditingController _ctrl;
  final FocusNode _amountFocus = FocusNode();
  late double _inputAmount;

  /// +/- 버튼이 다루는 최소·최대 "개수"(1개 용량 배수).
  static const double _minServings = 0.5;
  static const double _maxServings = 99;

  /// 하단 주요 버튼 아래 여백(안전 영역 위, 음식 검색 '기록 완료'와 같다).
  /// 토스트가 이 버튼을 비킬 때도 같은 값을 쓴다.
  static const double _buttonBottomGap = AppSpacing.lg;

  /// 보여 주는 음식. 기준량을 저장하면([_saveServing]) 저장된 것으로 바뀐다.
  late FoodItem _food = widget.food;

  /// 하단 버튼 묶음의 높이. 토스트가 버튼을 가리지 않게 띄울 때 쓴다.
  double get _buttonsHeight => widget.onSaveServing == null
      ? AppSizes.primaryButtonHeight
      : AppSizes.primaryButtonHeight * 2 + AppSpacing.xs;

  /// 지금 양이 저장된 기준량과 다른지. 화면에 보이는 소수 한 자리까지만 본다.
  bool get _canSaveServing =>
      _inputAmount >= 0.05 && (_inputAmount - _servingBase).abs() >= 0.05;

  /// 1개 용량(g 또는 ml). 없으면 0.
  double get _servingBase =>
      _food.servingAmount > 0 ? _food.servingAmount : 0;

  /// 현재 입력량을 "개수"로 환산 (1개 용량이 없으면 null).
  double? get _servingCount {
    final base = _servingBase;
    if (base <= 0) return null;
    return _inputAmount / base;
  }

  bool get _canDecrement {
    final count = _servingCount;
    if (count == null) return _inputAmount > 0;
    return count > _minServings + 0.001;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialInputAmount;
    _inputAmount = (initial != null && initial > 0)
        ? initial
        : _food.servingAmount;
    _ctrl = TextEditingController(text: _formatAmount(_inputAmount));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  String _formatAmount(double v) {
    if ((v - v.round()).abs() < 0.05) return v.round().toString();
    return v.toStringAsFixed(1);
  }

  String _formatNutrient(double v) {
    if (v.isNaN || v.isInfinite) return '0';
    if ((v - v.round()).abs() < 0.05) return v.round().toString();
    return v.toStringAsFixed(1);
  }

  void _onAmountChanged(String text) {
    final parsed = double.tryParse(text.replaceAll(',', '.')) ?? 0;
    setState(() => _inputAmount = parsed);
  }

  /// [dir] < 0 이면 감소, > 0 이면 증가.
  /// 1개 용량 배수로 이동한다: … 0.5개 → 1개 → 2개 → 3개 …
  /// 음식마다 단위(g/ml)가 달라도 항상 "1개 용량"만큼 더하고 빼므로 동일하게 동작.
  void _stepServing(int dir) {
    final base = _servingBase > 0 ? _servingBase : _inputAmount;
    if (base <= 0) return;

    // 근사 정수/0.5는 스냅해서 부동소수 오차 제거.
    final raw = _inputAmount / base;
    var count = raw;
    if ((raw - raw.round()).abs() < 0.02) count = raw.round().toDouble();

    double next;
    if (dir < 0) {
      if (count <= 1.0 + 0.001) {
        next = _minServings; // 1개 이하 → 0.5개까지만
      } else {
        next = (count.ceil() - 1).toDouble(); // 2개대 → 이전 정수 개수
      }
    } else {
      next = count < 1.0 - 0.001 ? 1.0 : (count.floor() + 1).toDouble();
      if (next > _maxServings) next = _maxServings;
    }

    _setAmount(next * base);
  }

  /// 버튼으로 양을 바꾼다. 숫자 칸의 글자도 함께 맞춘다.
  void _setAmount(double amount) {
    setState(() {
      _inputAmount = amount;
      _ctrl.text = _formatAmount(amount);
      _ctrl.selection =
          TextSelection.collapsed(offset: _ctrl.text.length);
    });
  }

  /// 방금 누른 하단 버튼을 가리지 않게 그 위로 토스트를 띄운다. 키보드가 올라오면
  /// 이 화면은 줄어들지 않아 버튼이 키보드 밑에 가려지므로 더하지 않는다.
  void _showToast(String message, AppToastKind kind) => showAppToast(
        context,
        message,
        kind: kind,
        extraBottomInset: _buttonBottomGap + _buttonsHeight,
        extraBottomInsetWithKeyboard: 0,
      );

  /// 지금 양을 마이 식단의 기준량으로 저장한다. 화면은 닫지 않아 이어서 기록에
  /// 담을 수 있고, 개수 줄과 +/−는 새 기준량을 따른다.
  void _saveServing() {
    final saved = widget.onSaveServing!(_inputAmount);
    if (saved == null) {
      _showToast('마이 식단에서 삭제된 음식이에요', AppToastKind.error);
      return;
    }
    setState(() => _food = saved);
    _showToast('마이 식단에 저장했어요', AppToastKind.success);
  }

  void _addRecord() {
    if (_inputAmount <= 0) {
      _showToast('섭취량을 0보다 큰 숫자로 입력해주세요', AppToastKind.error);
      return;
    }
    final record = _food.toRecord(_inputAmount);
    Navigator.pop(context, record);
  }

  Widget _buildAmountField() {
    return TextField(
      controller: _ctrl,
      focusNode: _amountFocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: AppFontSize.hero,
        fontWeight: AppFontWeight.bold,
        color: AppColors.textStrong,
      ),
      onChanged: _onAmountChanged,
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: AppColors.borderDefault,
            width: AppSizes.detailAmountLine,
          ),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: AppColors.brandPrimary,
            width: AppSizes.detailAmountLineFocused,
          ),
        ),
      ),
    );
  }

  /// 숫자 아래 한 줄: "2개(1개 105g)", 1개면 음식 카드처럼 "1개(105g)". 숫자만
  /// 굵고 '개'와 괄호 안은 이 화면의 다른 단위처럼 가장 얇은 회색이다. 두부처럼
  /// 세는 말이 따로 있으면 "0.5모(1모 300g)"다. 1개 용량이 없으면 개수 없이
  /// 용량만. 1개 무게를 모르는 원재료(소고기)는 양을 바꿔도 늘 "100g 기준"이고,
  /// 마이 식단에서 기준량을 고친 검색 음식도 "110g 기준"이다.
  Widget _buildServingLine() {
    final count = _servingCount;
    final raw = _food.rawServingSize.trim();
    final secondary = AppTextStyles.small.copyWith(
      color: AppColors.textSecondary,
    );
    if ((_food.isBasisAmount || _food.isCustomServing) && raw.isNotEmpty) {
      return Text('$raw 기준', style: secondary);
    }
    if (count == null) {
      if (raw.isEmpty) return const SizedBox.shrink();
      return Text('1개 용량 $raw', style: secondary);
    }
    final countText = _formatAmount(count);
    final one = countText == '1';
    final unit = _food.unitName.isEmpty ? '개' : _food.unitName;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: countText,
            style: const TextStyle(
              fontWeight: AppFontWeight.bold,
              color: AppColors.textStrong,
            ),
          ),
          TextSpan(
            text: raw.isEmpty ? unit : '$unit(${one ? '' : '1$unit '}$raw)',
          ),
        ],
      ),
      style: secondary,
    );
  }

  /// 1회분으로 보여 주는 대용량 상품의 "한 봉지 800g" 버튼(Figma 56절). 한 봉지가
  /// 모두 몇 g인지 알려 주고, 누르면 그 양을 채운다. 채워져 있으면 처음 양으로
  /// 되돌리는 "1회분 100g"이 된다. 봉지 용량을 모르거나 기준량이 이미 한 봉지
  /// 이상이면(한 봉지를 먹은 양으로 마이 식단에 저장한 것) null.
  Widget? _buildPackButton() {
    final pack = _food.packAmount;
    if (pack <= _servingBase) return null;
    final isPack = (_inputAmount - pack).abs() < 0.05;
    final amount = isPack ? _servingBase : pack;
    final name = !isPack
        ? '한 봉지 '
        : _food.unitName.isEmpty
        ? ''
        : '1${_food.unitName} ';
    return TextButton(
      style: AppButtonStyles.pillTonal,
      onPressed: () => _setAmount(amount),
      child: Text(
        '$name${FoodItem.formatServingLabel(amount, _food.servingUnit)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final packButton = _buildPackButton();
    final kcal = _food.kcalFor(_inputAmount);
    final carb = _food.carbFor(_inputAmount);
    final protein = _food.proteinFor(_inputAmount);
    final fat = _food.fatFor(_inputAmount);
    final fiber = _food.fiberFor(_inputAmount);
    final netCarb = carb - fiber < 0 ? 0.0 : carb - fiber;

    return KeyboardActions(
      disableScroll: true,
      config: buildKeyboardActionsConfig([_amountFocus]),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: Text(
            _food.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          centerTitle: true,
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.xxl,
                  AppSpacing.screenHorizontal,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── 섭취량 입력 ──────────────────────────────
                    // 숫자 칸을 화면 가운데 축에 두고 단위는 그 오른쪽에 붙인다
                    // (Figma 21절 E′). −/+ 는 양 끝에서 같은 거리.
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Row(
                        children: [
                          _StepButton(
                            icon: LucideIcons.minus,
                            tooltip: '줄이기',
                            onTap: _canDecrement
                                ? () => _stepServing(-1)
                                : null,
                          ),
                          const Spacer(),
                          SizedBox(
                            width: AppSizes.detailAmountFieldWidth,
                            child: _buildAmountField(),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: AppSpacing.xs,
                              ),
                              child: Text(
                                _food.servingUnit,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.headline.copyWith(
                                  fontWeight: AppFontWeight.bold,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          _StepButton(
                            icon: LucideIcons.plus,
                            tooltip: '늘리기',
                            onTap: () => _stepServing(1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Center(child: _buildServingLine()),
                    if (packButton != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Center(child: packButton),
                    ],
                    const SizedBox(height: AppSpacing.xxl),

                    // ── 영양성분 카드 ──────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: AppColors.bgSurface,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '영양성분',
                                  style: AppTextStyles.small.copyWith(
                                    fontWeight: AppFontWeight.bold,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              // 아래 수치가 지금 고른 양 기준임을 알린다.
                              Text(
                                '${_formatAmount(_inputAmount)}'
                                '${_food.servingUnit} 기준',
                                style: AppTextStyles.small.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _NutrientRow(
                            label: '에너지',
                            value: groupThousands(_formatNutrient(kcal)),
                            unit: 'kcal',
                            isHighlight: true,
                          ),
                          const _Divider(),
                          _NutrientRow(
                            label: '탄수화물',
                            dot: AppColors.macroCarbOnLight,
                            value: _formatNutrient(carb),
                            unit: 'g',
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          _SubNutrientRow(
                            label: '식이섬유',
                            value: '${_formatNutrient(fiber)} g',
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          _SubNutrientRow(
                            label: '순탄수화물',
                            value: '${_formatNutrient(netCarb)} g',
                          ),
                          const _Divider(),
                          _NutrientRow(
                            label: '단백질',
                            dot: AppColors.macroProteinOnLight,
                            value: _formatNutrient(protein),
                            unit: 'g',
                          ),
                          const _Divider(),
                          _NutrientRow(
                            label: '지방',
                            dot: AppColors.macroFatOnLight,
                            value: _formatNutrient(fat),
                            unit: 'g',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── 하단 고정 버튼 ──────────────────────────────────
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.sm,
                  AppSpacing.screenHorizontal,
                  _buttonBottomGap,
                ),
                // 토스트가 버튼 위치를 계산할 수 있게 높이를 토큰으로 고정한다
                // ([_buttonsHeight]).
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.onSaveServing != null) ...[
                      SizedBox(
                        height: AppSizes.primaryButtonHeight,
                        child: TextButton(
                          onPressed: _canSaveServing ? _saveServing : null,
                          style: AppButtonStyles.secondaryCtaFaceDisabled,
                          child: const Text('이 양을 마이 식단에 저장'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                    SizedBox(
                      height: AppSizes.primaryButtonHeight,
                      child: FilledButton(
                        onPressed: _addRecord,
                        style: AppButtonStyles.primaryCta,
                        child: Text(widget.editing ? '양 바꾸기' : '기록에 추가하기'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 재사용 위젯 ──────────────────────────────────────────────

/// 영양성분 한 줄. 에너지([isHighlight])는 굵은 이름과 큰 숫자(카드의 대표
/// 숫자), 탄단지는 색 점 + 보통 이름. 숫자는 굵게, 단위는 회색(Figma 21절 E′).
class _NutrientRow extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final bool isHighlight;

  /// 이름 앞 탄단지 색 점. null 이면 점 없이.
  final Color? dot;

  const _NutrientRow({
    required this.label,
    required this.value,
    required this.unit,
    this.isHighlight = false,
    this.dot,
  });

  @override
  Widget build(BuildContext context) {
    final dot = this.dot;
    return Row(
      children: [
        if (dot != null) ...[
          Container(
            width: AppSizes.legendDot,
            height: AppSizes.legendDot,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: _SubNutrientRow.dotGap),
        ],
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.body.copyWith(
              fontWeight: isHighlight
                  ? AppFontWeight.bold
                  : AppFontWeight.medium,
              color: AppColors.textStrong,
            ),
          ),
        ),
        // RichText 는 기기 글자 크기 설정을 따르지 않아 Text.rich 로 쓴다.
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: value,
                style: TextStyle(
                  fontSize: isHighlight
                      ? AppFontSize.display
                      : AppFontSize.body,
                  fontWeight: AppFontWeight.bold,
                  color: AppColors.textStrong,
                ),
              ),
              TextSpan(
                text: ' $unit',
                style: const TextStyle(
                  fontSize: AppFontSize.small,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 탄수화물 아래 식이섬유 · 순탄수화물 줄. 이름은 위 줄 이름 글자와 같은 왼쪽.
class _SubNutrientRow extends StatelessWidget {
  const _SubNutrientRow({required this.label, required this.value});

  final String label;
  final String value;

  /// 점과 이름 사이. 아래 줄은 점 + 이 틈만큼 들여 위 이름과 줄을 맞춘다.
  static const double dotGap = AppSpacing.xs;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.small.copyWith(color: AppColors.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(left: AppSizes.legendDot + dotGap),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// −/+ 버튼. 흰 면 + 테두리의 둥근 네모(48). 못 누르면 테두리·아이콘을 옅게.
class _StepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _StepButton({required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final radius = BorderRadius.circular(AppRadius.md);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: enabled ? AppColors.borderDefault : AppColors.borderSubtle,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: AppSizes.minTouch,
            height: AppSizes.minTouch,
            child: Icon(
              icon,
              size: AppSizes.iconMd,
              color: enabled ? AppColors.textStrong : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

/// 영양성분 묶음 사이 선. 위아래로 `sm` 틈을 둔다.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Divider(height: 1, thickness: 1, color: AppColors.borderSubtle),
    );
  }
}
