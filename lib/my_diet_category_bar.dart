import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'my_diet_category.dart';
import 'my_diet_category_emoji.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 고른 카테고리 알약의 메뉴를 띄울 자리. [pill]은 덮개 위에 그릴 같은 모양이다.
typedef MyDietCategoryMenuOpener =
    void Function(
      MyDietCategory category,
      Rect anchor,
      Widget pill,
      AnchoredMenuAlign align,
    );

/// 마이 식단 위의 카테고리 알약 줄(Figma 60절 60-1·60-2·60-3·60-10).
///
/// '전체' + 만든 순서대로의 카테고리. 넘치면 옆으로 밀고, 고른 알약이 가려져
/// 있으면 보이게 밀어 준다. 만들기 버튼은 하나도 없으면 '전체' 옆의 글자 버튼,
/// 하나라도 있으면 오른쪽 끝에 고정된 폴더 버튼이다. [onCreate]·[onMenu]를 주지
/// 않으면(식사를 기록하는 중에 연 화면) 거르기만 한다.
class MyDietCategoryBar extends StatefulWidget {
  const MyDietCategoryBar({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelected,
    this.onCreate,
    this.onMenu,
  });

  final List<MyDietCategory> categories;

  /// 고른 카테고리. null 이면 '전체'.
  final String? selectedId;
  final ValueChanged<String?> onSelected;
  final VoidCallback? onCreate;

  /// 고른 카테고리 알약을 다시 누르거나 길게 눌렀다.
  final MyDietCategoryMenuOpener? onMenu;

  static const String createLabel = '카테고리 만들기';

  @override
  State<MyDietCategoryBar> createState() => _MyDietCategoryBarState();
}

class _MyDietCategoryBarState extends State<MyDietCategoryBar> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _selectedKey = GlobalKey();

  @override
  void didUpdateWidget(MyDietCategoryBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _reveal(
          MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.categoryReveal,
        );
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 고른 알약이 다 보이게 이 줄만 민다. `Scrollable.ensureVisible`은 바깥 세로
  /// 목록까지 움직이므로 쓰지 않는다.
  void _reveal(Duration duration) {
    final pill = _selectedKey.currentContext?.findRenderObject();
    if (pill == null || !_scroll.hasClients) return;
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      _scroll.position.ensureVisible(
        pill,
        duration: duration,
        curve: AppMotion.settle,
        alignmentPolicy: policy,
      );
    }
  }

  void _openMenu(MyDietCategory category) {
    // 반쯤 가려진 알약에 메뉴를 붙이지 않는다.
    _reveal(Duration.zero);
    final box = _selectedKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    widget.onMenu!(
      category,
      anchor,
      // 메뉴는 이 자리를 탭 영역(48) 크기로 꽉 채워 그린다. 제 크기로 둔다.
      Center(child: _categoryPill(category, selected: true, onPressed: () {})),
      // 오른쪽에 있는 알약에 왼쪽 끝을 맞추면 '순서 바꾸기'가 들어갈 자리가 없다.
      anchor.center.dx <= MediaQuery.sizeOf(context).width / 2
          ? AnchoredMenuAlign.start
          : AnchoredMenuAlign.end,
    );
  }

  Widget _categoryPill(
    MyDietCategory category, {
    Key? key,
    required bool selected,
    required VoidCallback onPressed,
    VoidCallback? onLongPress,
  }) => _Pill(
    key: key,
    label: category.name,
    emoji: category.emoji,
    selected: selected,
    hasMenu: selected && widget.onMenu != null,
    onPressed: onPressed,
    onLongPress: onLongPress,
  );

  @override
  Widget build(BuildContext context) {
    final onCreate = widget.onCreate;
    final pinnedCreate = onCreate != null && widget.categories.isNotEmpty;
    final allSelected = widget.selectedId == null;
    final pills = SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.only(
        left: AppSpacing.screenHorizontal,
        right: pinnedCreate ? 0 : AppSpacing.screenHorizontal,
      ),
      child: Row(
        spacing: AppSpacing.xs,
        children: [
          _Pill(
            key: allSelected ? _selectedKey : null,
            label: myDietAllLabel,
            selected: allSelected,
            onPressed: () => widget.onSelected(null),
          ),
          for (final category in widget.categories)
            if (category.id == widget.selectedId)
              _categoryPill(
                category,
                key: _selectedKey,
                selected: true,
                onPressed: widget.onMenu == null
                    ? () {}
                    : () => _openMenu(category),
                onLongPress: widget.onMenu == null
                    ? null
                    : () {
                        unawaited(HapticFeedback.mediumImpact());
                        _openMenu(category);
                      },
              )
            else
              _categoryPill(
                category,
                selected: false,
                onPressed: () => widget.onSelected(category.id),
              ),
          if (onCreate != null && !pinnedCreate)
            TextButton.icon(
              onPressed: onCreate,
              style: AppButtonStyles.pillTonal,
              icon: const Icon(LucideIcons.folderPlus, size: AppSizes.iconSm),
              label: const Text(MyDietCategoryBar.createLabel),
            ),
        ],
      ),
    );
    if (!pinnedCreate) {
      return Align(alignment: AlignmentDirectional.centerStart, child: pills);
    }
    return Row(
      children: [
        Expanded(child: pills),
        // 알약이 잘리는 자리와 보이는 원 사이는 8이다(탭 영역이 원보다 4씩 크다).
        const SizedBox(width: AppSpacing.xxs),
        IconButton(
          onPressed: onCreate,
          tooltip: MyDietCategoryBar.createLabel,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.brandPrimaryTint,
            foregroundColor: AppColors.brandPrimary,
            minimumSize: const Size.square(AppSizes.categoryPillHeight),
            maximumSize: const Size.square(AppSizes.categoryPillHeight),
            padding: EdgeInsets.zero,
          ),
          iconSize: AppSizes.iconMd,
          icon: const Icon(LucideIcons.folderPlus),
        ),
        const SizedBox(width: AppSpacing.screenHorizontal - AppSpacing.xxs),
      ],
    );
  }
}

/// 알약 하나. 보이는 높이 40, 탭 영역 48. 고르면 남색 면 + 흰 글자, 아니면 흰 면.
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.emoji,
    this.hasMenu = false,
    this.onLongPress,
  });

  final String label;
  final String? emoji;
  final bool selected;

  /// 다시 누르면 메뉴가 열린다는 꺾쇠를 둔다.
  final bool hasMenu;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        hint: hasMenu ? '누르면 메뉴를 열어요' : null,
        child: TextButton(
          onPressed: onPressed,
          onLongPress: onLongPress,
          style: TextButton.styleFrom(
            backgroundColor: selected
                ? AppColors.brandPrimary
                : AppColors.bgSurface,
            foregroundColor: selected
                ? AppColors.textOnDark
                : AppColors.textStrong,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            minimumSize: const Size(
              AppSizes.minTouch,
              AppSizes.categoryPillHeight,
            ),
            textStyle: AppTextStyles.small.copyWith(
              fontWeight: AppFontWeight.bold,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (emoji case final emoji?) ...[
                MyDietCategoryEmoji(emoji, size: AppSizes.iconXs),
                const SizedBox(width: AppSpacing.xxs),
              ],
              Text(label, maxLines: 1),
              if (hasMenu) ...[
                const SizedBox(width: AppSpacing.xxs),
                const Icon(LucideIcons.chevronDown, size: AppSizes.iconXs),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
