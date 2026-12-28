import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';
import 'keep_all.dart';

/// 레이블이 칸 안 왼쪽에 있는 한 줄 입력칸. 칸 하나(높이 56)에 이름과 값을
/// 함께 두어, 칸 위 레이블 줄이 없는 만큼 세로 자리를 덜 쓴다(목표 수정의
/// 탄수화물·단백질·지방).
///
/// ```dart
/// AppInlineTextField(label: '탄수화물', meta: '1,316 kcal', suffix: 'g',
///   leading: dot, controller: _ctrl, focusNode: _focus,
///   keyboardType: const TextInputType.numberWithOptions(decimal: true));
/// ```
///
/// 테두리·포커스·오류 모양은 [AppTextField]와 같다(1px `borderDefault`, 포커스
/// `brandPrimary` 2px, 오류 `textDanger` 2px + 칸 아래 오류 줄). 값은 오른쪽에
/// 붙고, 줄 어디를 눌러도 입력이 시작된다. `keyboard_actions` 화면은 같은
/// [focusNode]를 `KeyboardActionsItem`에도 넘기면 된다.
///
/// 읽기 도구는 줄 하나를 한 덩어리로 읽는다: 이름과 [meta]가 레이블, 입력한
/// 숫자가 값, [suffix](단위)가 그 뒤 힌트다.
class AppInlineTextField extends StatefulWidget {
  const AppInlineTextField({
    super.key,
    required this.label,
    this.leading,
    this.meta,
    this.suffix,
    this.hint,
    this.errorText,
    this.controller,
    this.focusNode,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.onChanged,
  });

  /// 칸 안 왼쪽 이름(굵게).
  final String label;

  /// 이름 앞 장식(예: 탄단지 색 점).
  final Widget? leading;

  /// 이름 옆 작은 보조 글자(예: "1,316 kcal"). 자리가 모자라면 이것부터 줄인다.
  final String? meta;

  /// 값 오른쪽 단위(g).
  final String? suffix;

  /// 빈 칸 자리표시(예: "0").
  final String? hint;

  /// 있으면 오류 상태: 빨강 테두리·이름과 칸 아래 안내 문구.
  final String? errorText;

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  @override
  State<AppInlineTextField> createState() => _AppInlineTextFieldState();
}

class _AppInlineTextFieldState extends State<AppInlineTextField> {
  FocusNode? _ownedFocusNode;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(AppInlineTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownedFocusNode)?.removeListener(_onFocusChanged);
      if (widget.focusNode != null) {
        _ownedFocusNode?.dispose();
        _ownedFocusNode = null;
      }
      _focusNode.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    // 받은 노드는 호출부(keyboard_actions 설정 포함)가 소유하므로 닫지 않는다.
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  // 테두리 색이 포커스를 따라 바뀌어야 한다.
  void _onFocusChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final error = widget.errorText;
    final hasError = error != null;
    final focused = _focusNode.hasFocus;
    final suffix = widget.suffix;
    final meta = widget.meta;

    final field = TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      textAlign: TextAlign.end,
      cursorColor: AppColors.brandPrimary,
      style: AppTextStyles.title.copyWith(color: AppColors.textStrong),
      decoration: InputDecoration(
        isCollapsed: true,
        border: InputBorder.none,
        hintText: widget.hint,
        hintStyle: AppTextStyles.title.copyWith(color: AppColors.textMuted),
      ),
    );

    return MergeSemantics(
      // 이름·보조 글자는 레이블, 단위는 값 뒤에 읽는 힌트로 넘기고 화면 글자는
      // 읽기에서 뺀다. 값은 안쪽 TextField 가 준다. 모두 한 마디로 합친다.
      child: Semantics(
        label: [widget.label, meta].whereType<String>().join(', '),
        hint: suffix,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 이름·여백·단위를 눌러도 입력이 시작되게 줄 전체를 탭 대상으로 둔다.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _focusNode.requestFocus,
              child: _InlineBox(
                focused: focused,
                hasError: hasError,
                child: _InlineRow(
                  leading: widget.leading,
                  label: widget.label,
                  meta: meta,
                  labelColor: hasError
                      ? AppColors.textDanger
                      : AppColors.textStrong,
                  gap: AppSpacing.md,
                  right: Row(
                    children: [
                      Expanded(child: field),
                      if (suffix != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        ExcludeSemantics(
                          child: Text(
                            suffix,
                            style: AppTextStyles.body.copyWith(
                              fontWeight: AppFontWeight.semibold,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: AppSpacing.xs),
              _InlineError(error),
            ],
          ],
        ),
      ),
    );
  }
}

/// 레이블이 칸 안 왼쪽에 있는 한 줄 고르기 칸. 누르면 고르기 창(날짜 등)을
/// 열고 키보드는 뜨지 않는다. [AppInlineTextField]와 같은 56 칸·테두리라
/// 그 칸들 사이에 두어도 어긋나지 않는다.
///
/// ```dart
/// AppInlinePickerField(label: '목표일', meta: '72일 뒤', value: '2027.03.01',
///   onTap: _pickGoalDate);
/// ```
class AppInlinePickerField extends StatelessWidget {
  const AppInlinePickerField({
    super.key,
    required this.label,
    required this.onTap,
    this.meta,
    this.value,
    this.placeholder,
    this.icon = LucideIcons.calendar,
  });

  final String label;

  /// 이름 옆 작은 보조 글자(예: "72일 뒤"). 자리가 모자라면 이것부터 줄인다.
  final String? meta;

  /// 고른 값. null 이면 [placeholder]를 흐리게 보여준다.
  final String? value;
  final String? placeholder;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return Semantics(
      button: true,
      label: label,
      // 칸 전체를 한 덩어리로 읽으므로 이름 옆 보조 글자도 값에 붙인다.
      value: [value ?? placeholder, meta].whereType<String>().join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: _InlineRow(
                label: label,
                meta: meta,
                labelColor: AppColors.textStrong,
                gap: AppSpacing.sm,
                right: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        value ?? placeholder ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title.copyWith(
                          color: value == null
                              ? AppColors.textMuted
                              : AppColors.textStrong,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      icon,
                      size: AppSizes.iconSm,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 칸 안 한 줄: 왼쪽 [leading] · 이름 · 보조 글자, 오른쪽 [right](값).
///
/// 왼쪽 묶음은 자기 폭만 쓰고 남은 폭은 모두 [right]가 가져가 값이 칸 오른쪽
/// 끝에 붙는다. 왼쪽 묶음은 줄 폭의 [_leftMaxWidthFactor]까지만 쓰고, 넘치면
/// 보조 글자부터 말줄임한다(이름은 줄이지 않는다). 그래서 아주 큰 글자에서도
/// 값 자리가 남고 줄이 넘치지 않는다. 이름 쪽은 읽기에서 빼고 칸 위젯이
/// 레이블로 넘긴다.
class _InlineRow extends StatelessWidget {
  const _InlineRow({
    this.leading,
    required this.label,
    this.meta,
    required this.labelColor,
    required this.gap,
    required this.right,
  });

  final Widget? leading;
  final String label;
  final String? meta;
  final Color labelColor;
  final double gap;
  final Widget right;

  static const double _leftMaxWidthFactor = 0.65;

  @override
  Widget build(BuildContext context) {
    final meta = this.meta;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth * _leftMaxWidthFactor,
            ),
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    style: AppTextStyles.body.copyWith(
                      color: labelColor,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                  if (meta != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.small.copyWith(
                          fontWeight: AppFontWeight.semibold,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(width: gap),
          Expanded(child: right),
        ],
      ),
    );
  }
}

/// 입력칸의 높이 56 흰 칸. 테두리는 [AppTextField]와 같은 값을 앞면에 그려
/// 1→2px 로 바뀌어도 글자가 밀리지 않게 한다. 고르기 칸은 눌림 물결이 면 위에
/// 보이도록 `Material` 로 따로 그리고, 테두리는 포커스가 없어 늘 1px 이다.
class _InlineBox extends StatelessWidget {
  const _InlineBox({
    required this.focused,
    required this.hasError,
    required this.child,
  });

  final bool focused;
  final bool hasError;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Color borderColor = hasError
        ? AppColors.textDanger
        : focused
        ? AppColors.brandPrimary
        : AppColors.borderDefault;
    final double borderWidth = hasError || focused ? 2 : 1;
    final radius = BorderRadius.circular(AppRadius.md);
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: radius,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: child,
    );
  }
}

/// 칸 아래 오류 줄. [AppTextField]의 오류 줄과 같은 모양이다.
class _InlineError extends StatelessWidget {
  const _InlineError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          // 13 글자 첫 줄 가운데에 아이콘을 맞춘다.
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            LucideIcons.circleAlert,
            size: AppSizes.iconXs,
            color: AppColors.textDanger,
          ),
        ),
        const SizedBox(width: AppSpacing.xxs),
        Expanded(
          child: Text(
            keepAll(message),
            semanticsLabel: message,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textDanger,
              fontWeight: AppFontWeight.semibold,
              height: AppLineHeight.normal,
            ),
          ),
        ),
      ],
    );
  }
}
