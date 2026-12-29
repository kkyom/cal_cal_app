import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'search_feedback_service.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 검색 문의 유형. 고른 문구가 그대로 서버의 `category`가 된다(보안 규칙의
/// 길이 제한 [SearchFeedback.maxCategoryLength] 안).
abstract final class SearchFeedbackCategory {
  static const String brand = '브랜드, 제조사가 이상해요';
  static const String nutrition = '영양성분이 틀린 것 같아요';
  static const String name = '이름이 이상해요';
  static const String missing = '찾는 음식이 없어요';
  static const String other = '그 밖의 문제';

  static const List<String> all = [brand, nutrition, name, missing, other];
}

/// "검색 결과가 이상한가요?" 문의 시트(Figma 19절 K). 유형(필수) + 메모(선택)를
/// [onSend]로 보낸다. 보냈으면 true 로 닫는다.
///
/// [shownResultCount]는 문의에 같이 실릴 검색 결과 수(안내 문구에 쓴다).
Future<bool?> showSearchFeedbackSheet(
  BuildContext context, {
  required Future<bool> Function(String category, String note) onSend,
  required int shownResultCount,
  String? initialCategory,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => SearchFeedbackSheet(
      onSend: onSend,
      shownResultCount: shownResultCount,
      initialCategory: initialCategory,
    ),
  );
}

class SearchFeedbackSheet extends StatefulWidget {
  const SearchFeedbackSheet({
    super.key,
    required this.onSend,
    required this.shownResultCount,
    this.initialCategory,
  });

  /// 고른 유형과 메모를 보낸다. 보냈으면 true.
  final Future<bool> Function(String category, String note) onSend;
  final int shownResultCount;
  final String? initialCategory;

  @override
  State<SearchFeedbackSheet> createState() => _SearchFeedbackSheetState();
}

class _SearchFeedbackSheetState extends State<SearchFeedbackSheet> {
  final _noteCtrl = TextEditingController();
  final _noteFocus = FocusNode();
  late String? _selectedCategory = widget.initialCategory;

  /// 보내는 중. 버튼은 글자·색을 그대로 두고 누름만 막는다.
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _noteFocus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _noteFocus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  // 메모 칸 테두리가 포커스를 따라 바뀐다.
  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// 보내는 동안 시트를 열어 둔다. 실패하면 적은 내용이 남아 있어 다시 보낼 수
  /// 있다. 보냈으면 true 로 닫고, 보냈다는 토스트는 호출부가 띄운다.
  Future<void> _submit() async {
    final category = _selectedCategory;
    if (category == null || _sending) return;
    setState(() => _sending = true);
    final sent = await widget.onSend(category, _noteCtrl.text.trim());
    if (!mounted) return;
    if (sent) {
      Navigator.pop(context, true);
      return;
    }
    setState(() => _sending = false);
    showAppToast(
      context,
      '문의를 보내지 못했어요. 잠시 후 다시 시도해주세요',
      kind: AppToastKind.error,
    );
  }

  String get _attachNotice {
    final count = widget.shownResultCount.clamp(0, SearchFeedback.maxResults);
    return count == 0 ? '검색어를 함께 보내요' : '검색어와 보인 결과 $count개를 함께 보내요';
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    const guide = '어떤 점이 이상한지 알려주시면 검색을 고칠 때 참고할게요.';
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sheetHorizontal,
            AppSpacing.xs,
            AppSpacing.sheetHorizontal,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppSheetHeader(title: '검색 결과가 이상한가요?'),
              const SizedBox(height: AppSpacing.xs),
              Text(
                keepAll(guide),
                semanticsLabel: guide,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                  height: AppLineHeight.normal,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final category in SearchFeedbackCategory.all)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: _CategoryRow(
                    label: category,
                    selected: _selectedCategory == category,
                    onTap: _sending
                        ? null
                        : () => setState(() => _selectedCategory = category),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '자세한 내용 (선택)',
                style: AppTextStyles.small.copyWith(
                  color: _noteFocus.hasFocus
                      ? AppColors.brandPrimary
                      : AppColors.textPrimary,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _NoteField(
                controller: _noteCtrl,
                focusNode: _noteFocus,
                enabled: !_sending,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      keepAll(_attachNotice),
                      semanticsLabel: _attachNotice,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _noteCtrl,
                    builder: (context, value, _) => Text(
                      '${value.text.characters.length}/${SearchFeedback.maxNoteLength}',
                      semanticsLabel:
                          '${SearchFeedback.maxNoteLength}자 중 ${value.text.characters.length}자',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: (_selectedCategory == null || _sending)
                    ? null
                    : _submit,
                style: _sending
                    ? AppButtonStyles.primaryCtaBusy
                    : AppButtonStyles.primaryCta,
                child: const Text('보내기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 문의 유형 한 줄(높이 48, 모서리 12). 고른 줄은 옅은 남색 면 + 남색 굵은 글자 +
/// 체크 든 원, 나머지는 옅은 회색 면 + 빈 원.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.bgChoiceSelected : AppColors.bgFieldTint,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: AppTextStyles.small.copyWith(
                        color: selected
                            ? AppColors.brandPrimary
                            : AppColors.textPrimary,
                        fontWeight: selected
                            ? AppFontWeight.bold
                            : AppFontWeight.semibold,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ExcludeSemantics(
                    child: Icon(
                      selected ? LucideIcons.circleCheck : LucideIcons.circle,
                      size: AppSizes.iconMd,
                      color: selected
                          ? AppColors.brandPrimary
                          : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 여러 줄 메모 칸. `AppTextField`(한 줄 56)와 같은 면·테두리·글자를 쓰고 칸 안
/// 안내 글자를 둔다(7절: 여러 줄 메모는 공용 입력창 밖).
class _NoteField extends StatelessWidget {
  const _NoteField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final focused = focusNode.hasFocus;
    final radius = BorderRadius.circular(AppRadius.md);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? focusNode.requestFocus : null,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: enabled ? AppColors.bgSurface : AppColors.bgSubtle,
          borderRadius: radius,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: focused ? AppColors.brandPrimary : AppColors.borderDefault,
            width: focused ? 2 : 1,
          ),
        ),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          minLines: 3,
          maxLines: 5,
          cursorColor: AppColors.brandPrimary,
          inputFormatters: [
            LengthLimitingTextInputFormatter(SearchFeedback.maxNoteLength),
          ],
          style: AppTextStyles.bodyStrong.copyWith(color: AppColors.textStrong),
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: '찾던 음식이나 틀린 값을 적어주세요',
            hintStyle: AppTextStyles.body.copyWith(color: AppColors.textMuted),
          ),
        ),
      ),
    );
  }
}
