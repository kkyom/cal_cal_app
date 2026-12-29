import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';
import 'keep_all.dart';
import 'top_edge_overlay.dart';

/// 칸 위 고정 레이블 + 높이 56 칸 + 칸 안 오른쪽 단위 + 칸 아래 오류 줄.
///
/// ```dart
/// AppTextField(label: '현재 체중', suffix: 'kg', controller: _ctrl,
///   focusNode: _focus, keyboardType: TextInputType.number,
///   errorText: invalid ? '올바른 체중을 다시 입력해주세요' : null);
/// ```
///
/// `keyboard_actions` 를 쓰는 화면은 같은 [focusNode] 를 `KeyboardActionsItem`
/// 에도 넘기면 된다. 이 위젯은 받은 노드를 그대로 안쪽 `TextField` 에 단다.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.label,
    this.labelLeading,
    this.labelTrailing,
    this.suffix,
    this.hint,
    this.errorText,
    this.helperText,
    this.controller,
    this.focusNode,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.maxLength,
    this.autofocus = false,
    this.enabled = true,
    this.textAlign = TextAlign.start,
    this.boxTopOverlay,
  });

  /// 칸 위 레이블. 한 줄로 자른다(나란한 칸의 높이를 맞추려고).
  final String? label;

  /// 레이블 앞 장식(예: 매크로 색 점).
  final Widget? labelLeading;

  /// 레이블 줄 오른쪽 보조 문구(예: "1g당 4kcal").
  final String? labelTrailing;

  /// 칸(테두리 상자) 윗선 가운데에 바닥을 맞춰 겹쳐 그리는 장식([TopEdgeOverlay]).
  /// 영양성분표 분석의 빼꼼 불꽃이([FlamePeek]) 자리다. 칸 크기에 들어가지 않고
  /// 누르기를 막지 않는다. 위로 넘친 부분은 레이블 줄 오른쪽 빈 곳에 그려진다.
  final Widget? boxTopOverlay;

  /// 칸 안 오른쪽 단위(kg, cm, 세, g). 빈 칸에도 늘 보인다.
  /// 자리표시가 길어 단위와 함께 들어가지 않는 칸만 호출부가 비어 있는 동안 뺀다
  /// (영양성분표 분석의 열량 '자동 계산').
  final String? suffix;

  /// 빈 칸 자리표시(예: "0", "만 나이").
  final String? hint;

  /// 있으면 오류 상태: 빨강 테두리·레이블과 칸 아래 안내 문구.
  final String? errorText;

  /// 칸 아래 회색 보조 줄(예: "사용할 수 있는 닉네임이에요"). 오류가 있으면 오류
  /// 문구가 대신한다. 결과를 알리는 자리라 오류 줄과 같은 bold 다.
  /// 반폭 칸의 자리표시는 18 글자라 길면 잘리므로 긴 안내는 여기에 둔다.
  final String? helperText;

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// 키보드 동작 키('완료' 등)를 눌렀을 때. 넘기면 입력칸이 포커스를 놓지 않아
  /// 키보드가 그대로 남는다(넘기지 않으면 '완료'는 포커스를 놓아 키보드를
  /// 내린다). 저장을 기다리는 대화창처럼 키보드를 창과 함께 닫아야 할 때 쓴다.
  final VoidCallback? onEditingComplete;

  /// 글자 수 제한. 글자 수 표시는 하지 않는다.
  final int? maxLength;
  final bool autofocus;
  final bool enabled;
  final TextAlign textAlign;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  FocusNode? _ownedFocusNode;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(AppTextField oldWidget) {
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

  // 레이블·테두리 색이 포커스를 따라 바뀌어야 한다.
  void _onFocusChanged() => setState(() {});

  Widget _withBoxTopOverlay(Widget box) {
    final overlay = widget.boxTopOverlay;
    if (overlay == null) return box;
    return TopEdgeOverlay(overlay: overlay, child: box);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final trailing = widget.labelTrailing;
    final suffix = widget.suffix;
    final error = widget.errorText;
    final helper = widget.helperText;
    final hasError = error != null;
    final focused = _focusNode.hasFocus;

    final Color accent = hasError
        ? AppColors.textDanger
        : focused
            ? AppColors.brandPrimary
            : AppColors.textPrimary;
    final Color borderColor = hasError
        ? AppColors.textDanger
        : focused
            ? AppColors.brandPrimary
            : AppColors.borderDefault;
    final double borderWidth = hasError || focused ? 2 : 1;
    final radius = BorderRadius.circular(AppRadius.md);

    final field = TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      onEditingComplete: widget.onEditingComplete,
      maxLength: widget.maxLength,
      buildCounter: _noCounter,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      textAlign: widget.textAlign,
      cursorColor: AppColors.brandPrimary,
      style: AppTextStyles.title.copyWith(
        color: widget.enabled ? AppColors.textStrong : AppColors.textMuted,
      ),
      decoration: InputDecoration(
        isCollapsed: true,
        border: InputBorder.none,
        hintText: widget.hint,
        hintStyle: AppTextStyles.title.copyWith(color: AppColors.textMuted),
      ),
    );

    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null) ...[
            Row(
              children: [
                if (widget.labelLeading != null) ...[
                  widget.labelLeading!,
                  const SizedBox(width: AppSpacing.xs),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.small.copyWith(
                      color: accent,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    trailing,
                    maxLines: 1,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          // 단위·여백을 눌러도 입력이 시작되게 칸 전체를 탭 대상으로 둔다.
          _withBoxTopOverlay(GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? _focusNode.requestFocus : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              decoration: BoxDecoration(
                color: widget.enabled ? AppColors.bgSurface : AppColors.bgSubtle,
                borderRadius: radius,
              ),
              // 테두리를 앞면에 그려 1→2px 로 바뀌어도 글자가 밀리지 않게 한다.
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: borderColor, width: borderWidth),
              ),
              child: Row(
                children: [
                  Expanded(child: field),
                  if (suffix != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      suffix,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: AppFontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          )),
          if (hasError) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  // 13 글자 첫 줄 가운데에 아이콘을 맞춘다.
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.error,
                    size: AppSizes.iconXs,
                    color: AppColors.textDanger,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    keepAll(error),
                    semanticsLabel: error,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textDanger,
                      fontWeight: AppFontWeight.bold,
                      height: AppLineHeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (helper != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              keepAll(helper),
              semanticsLabel: helper,
              style: AppTextStyles.caption.copyWith(
                fontWeight: AppFontWeight.bold,
                color: AppColors.textTertiary,
                height: AppLineHeight.normal,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Widget? _noCounter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) =>
      null;
}

/// 반폭 입력창 두 칸을 나란히 둔다. 한쪽에만 오류 줄이 생겨도 다른 칸이
/// 위아래로 움직이지 않게 위쪽 정렬로 고정한다(Row 기본값 center 면 흔들린다).
class AppTextFieldRow extends StatelessWidget {
  const AppTextFieldRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(child: children[i]),
        ],
      ],
    );
  }
}
