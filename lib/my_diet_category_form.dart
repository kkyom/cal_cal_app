import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'firestore_service.dart';
import 'keyboard_dismiss.dart';
import 'my_diet_category.dart';
import 'my_diet_category_emoji.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 카테고리 만들기·수정 시트(Figma 60절 60-6·60-11). 저장까지 하고 저장한
/// 카테고리를 돌려준다. 닫으면 null.
///
/// [initial]을 주면 수정이다. [itemIds]는 만들면서 함께 담을 음식(카드 메뉴에서
/// 열었을 때)이다. 개수 상한([maxMyDietCategories])은 부르는 쪽이 먼저 본다.
Future<MyDietCategory?> showMyDietCategoryForm(
  BuildContext context, {
  MyDietCategory? initial,
  List<String> itemIds = const [],
}) {
  return showModalBottomSheet<MyDietCategory>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _CategoryForm(initial: initial, itemIds: itemIds),
  );
}

class _CategoryForm extends StatefulWidget {
  const _CategoryForm({required this.initial, required this.itemIds});

  final MyDietCategory? initial;
  final List<String> itemIds;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name,
  );
  late String? _emoji = widget.initial?.emoji;
  String? _error;

  /// 같은 시트 안에서 이모지 고르기 단계로 바꾼다. 적던 이름은 남는다.
  bool _pickingEmoji = false;

  /// 시트를 열 때와, 이름이 빈 채 이모지에서 돌아올 때만 키보드를 올린다.
  bool _autofocus = true;

  String get _trimmed => _name.text.trim();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _openEmoji() {
    FocusScope.of(context).unfocus();
    setState(() => _pickingEmoji = true);
  }

  void _closeEmoji() => setState(() {
    _pickingEmoji = false;
    _autofocus = _trimmed.isEmpty;
  });

  void _pickEmoji(String? emoji) {
    _emoji = emoji;
    _closeEmoji();
  }

  void _submit() {
    final name = _trimmed;
    if (name.isEmpty) return;
    final initial = widget.initial;
    final error = myDietCategoryNameError(
      name,
      FirestoreService.loadMyDietCategories(),
      exceptId: initial?.id,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      initial == null
          ? FirestoreService.addMyDietCategory(
              name: name,
              emoji: _emoji,
              itemIds: widget.itemIds,
            )
          : FirestoreService.editMyDietCategory(
              initial.id,
              name: name,
              emoji: _emoji,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 이모지 단계의 시스템 뒤로 가기는 시트를 닫지 않고 앞 단계로 간다.
      canPop: !_pickingEmoji,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeEmoji();
      },
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _pickingEmoji ? _emojiStep() : _nameStep(),
          ),
        ),
      ),
    );
  }

  static const EdgeInsets _headerPadding = EdgeInsets.fromLTRB(
    AppSpacing.sheetHorizontal,
    AppSpacing.xs,
    AppSpacing.sheetHorizontal,
    0,
  );

  List<Widget> _nameStep() {
    final editing = widget.initial != null;
    return [
      Padding(
        padding: _headerPadding,
        child: AppSheetHeader(title: editing ? '카테고리 수정' : '카테고리 만들기'),
      ),
      // 작은 화면에 키보드가 올라오면 여기만 스크롤하고 버튼은 남긴다.
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sheetHorizontal,
            AppSpacing.xs,
            AppSpacing.sheetHorizontal,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: _Avatar(emoji: _emoji, onTap: _openEmoji),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: '이름',
                hint: '최대 $maxMyDietCategoryNameLength자',
                controller: _name,
                maxLength: maxMyDietCategoryNameLength,
                autofocus: _autofocus,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _error = null),
                // 막힌 이름이면 키보드를 남겨 바로 고치게 한다.
                onEditingComplete: _submit,
              ),
            ],
          ),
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
            const SizedBox(height: AppSpacing.xl),
            // 키보드가 시트보다 먼저 내려가지 않게 한다.
            KeepKeyboardOnTap(
              child: FilledButton(
                onPressed: _trimmed.isEmpty ? null : _submit,
                style: AppButtonStyles.primaryCta,
                child: Text(editing ? '저장' : '만들기'),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _emojiStep() => [
    Padding(
      padding: _headerPadding,
      child: AppSheetHeader(
        title: '이모지 고르기',
        onBack: _closeEmoji,
        trailing: _emoji == null
            ? null
            : TextButton(
                onPressed: () => _pickEmoji(null),
                child: const Text('빼기', semanticsLabel: '이모지 빼기'),
              ),
      ),
    ),
    Flexible(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sheetHorizontal,
          AppSpacing.xxs,
          AppSpacing.sheetHorizontal,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, (title, emojis)) in myDietEmojiGroups.indexed) ...[
              if (i > 0) const SizedBox(height: AppSpacing.sm),
              Text(
                title,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Row(
                children: [
                  for (final emoji in emojis)
                    Expanded(
                      child: _EmojiCell(
                        emoji: emoji,
                        selected: emoji == _emoji,
                        onTap: () => _pickEmoji(emoji),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  ];
}

/// 만들기 시트 가운데의 이모지 원. 누르면 이모지 고르기로 간다.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.emoji, required this.onTap});

  final String? emoji;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final emoji = this.emoji;
    // 배지의 흰 테두리까지 합친 지름. 테두리 두께만큼 원 밖으로 나간다.
    const badge =
        AppSizes.categoryAvatarBadge + AppSizes.categoryAvatarBadgeBorder * 2;
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: '이모지 고르기',
        value: emoji,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: AppColors.bgSurfaceTint,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox.square(
                  dimension: AppSizes.categoryAvatar,
                  child: Center(
                    child: MyDietCategoryEmoji(
                      emoji,
                      size: emoji == null
                          ? AppSizes.categoryAvatarIcon
                          : AppSizes.categoryAvatarEmoji,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: -AppSpacing.xxs,
              bottom: -AppSizes.categoryAvatarBadgeBorder,
              child: IgnorePointer(
                child: Container(
                  width: badge,
                  height: badge,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.brandPrimary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.bgSurface,
                      width: AppSizes.categoryAvatarBadgeBorder,
                    ),
                  ),
                  child: Icon(
                    emoji == null ? LucideIcons.plus : LucideIcons.pencil,
                    size: AppSizes.iconXs,
                    color: AppColors.textOnDark,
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

/// 이모지 한 칸. 누르면 바로 골라진다.
class _EmojiCell extends StatelessWidget {
  const _EmojiCell({
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.emojiCell),
        child: MergeSemantics(
          child: Semantics(
            button: true,
            selected: selected,
            label: emoji,
            child: Material(
              color: selected ? AppColors.bgChoiceSelected : Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                child: SizedBox(
                  width: double.infinity,
                  height: AppSizes.emojiCell,
                  child: Center(
                    child: MyDietCategoryEmoji(
                      emoji,
                      size: AppSizes.emojiGlyph,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
