import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'firestore_service.dart';
import 'food_item.dart';
import 'home_meal_list.dart' show ReorderSlotHaptics, withObjectParticle;
import 'my_diet_category.dart';
import 'my_diet_category_emoji.dart';
import 'my_diet_category_form.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

Future<T?> _showCategorySheet<T>(BuildContext context, Widget sheet) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => sheet,
    );

/// 음식 하나를 담을 카테고리를 고르는 시트(Figma 60절 60-9). 카드 메뉴의
/// '카테고리'가 연다. '저장'을 눌러야 바뀌고, 저장했으면 true.
///
/// 카테고리가 하나도 없으면 이 시트 대신 만들기 시트를 연다(부르는 쪽).
Future<bool> showMyDietItemCategorySheet(
  BuildContext context,
  MyDietItem item,
) async =>
    await _showCategorySheet<bool>(context, _ItemCategorySheet(item: item)) ??
    false;

/// 카테고리 순서 바꾸기 시트(Figma 60절 60-13). 놓을 때마다 바로 저장한다.
Future<void> showMyDietCategoryReorderSheet(BuildContext context) =>
    _showCategorySheet<void>(context, const _ReorderSheet());

class _ItemCategorySheet extends StatefulWidget {
  const _ItemCategorySheet({required this.item});

  final MyDietItem item;

  @override
  State<_ItemCategorySheet> createState() => _ItemCategorySheetState();
}

class _ItemCategorySheetState extends State<_ItemCategorySheet> {
  late List<MyDietCategory> _categories =
      FirestoreService.loadMyDietCategories();

  /// 저장된 상태. '저장'은 여기서 달라진 카테고리만 고친다.
  late final Set<String> _saved = _containing(_categories);
  late final Set<String> _chosen = {..._saved};

  Set<String> _containing(Iterable<MyDietCategory> categories) => {
    for (final e in categories)
      if (e.itemIds.contains(widget.item.id)) e.id,
  };

  void _toggle(String id) => setState(() {
    if (!_chosen.remove(id)) _chosen.add(id);
  });

  /// 이 음식을 담으려고 만드는 카테고리라 만들면서 바로 담는다. 시트로 돌아오면
  /// 체크된 채 목록 끝에 있다.
  Future<void> _create() async {
    if (_categories.length >= maxMyDietCategories) {
      showAppToast(context, myDietCategoryLimitMessage);
      return;
    }
    final created = await showMyDietCategoryForm(
      context,
      itemIds: [widget.item.id],
    );
    if (!mounted || created == null) return;
    final known = {for (final e in _categories) e.id};
    setState(() {
      _categories = FirestoreService.loadMyDietCategories();
      // 방금 만든 것과, 그사이 다른 기기에서 이 음식을 담아 만든 것.
      final appeared = _containing(
        _categories.where((e) => !known.contains(e.id)),
      );
      _saved.addAll(appeared);
      _chosen.addAll(appeared);
    });
  }

  void _save() {
    FirestoreService.changeCategoriesOfMyDietItem(
      widget.item.id,
      added: _chosen.difference(_saved),
      removed: _saved.difference(_chosen),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final message = '${withObjectParticle(widget.item.food.name)} 담을 카테고리를 골라요';
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sheetHorizontal,
              AppSpacing.xs,
              AppSpacing.sheetHorizontal,
              AppSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSheetHeader(title: '카테고리'),
                Text(
                  keepAll(message),
                  semanticsLabel: message,
                  style: AppTextStyles.small.copyWith(
                    color: AppColors.textSecondary,
                    height: AppLineHeight.normal,
                  ),
                ),
              ],
            ),
          ),
          // 카테고리가 많으면 줄만 스크롤하고 '저장'은 남긴다.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final category in _categories)
                    _SheetRow(
                      checked: _chosen.contains(category.id),
                      onTap: () => _toggle(category.id),
                      child: _CategoryLabel(
                        category,
                        trailing: AppCheckCircle(
                          checked: _chosen.contains(category.id),
                        ),
                      ),
                    ),
                  _SheetRow(
                    onTap: _create,
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.folderPlus,
                          size: AppSizes.iconMd,
                          color: AppColors.brandPrimary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            '새 카테고리 만들기',
                            style: AppTextStyles.bodyStrong.copyWith(
                              color: AppColors.brandPrimary,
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
              AppSpacing.sheetHorizontal,
              AppSpacing.md,
              AppSpacing.sheetHorizontal,
              AppSpacing.xl,
            ),
            child: FilledButton(
              onPressed: _save,
              style: AppButtonStyles.primaryCta,
              child: const Text('저장'),
            ),
          ),
        ],
      ),
    );
  }
}

/// 시트 폭을 다 쓰는 누르는 줄. [checked]를 주면 체크하는 줄로 읽힌다.
class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.onTap, required this.child, this.checked});

  final VoidCallback onTap;
  final Widget child;
  final bool? checked;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: checked == null,
        checked: checked,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.categoryRowMinHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sheetHorizontal,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 시트 줄의 이모지 + 이름 + 오른쪽 끝. 이모지마다 폭이 달라 칸에 넣어 이름을 맞춘다.
class _CategoryLabel extends StatelessWidget {
  const _CategoryLabel(this.category, {required this.trailing});

  final MyDietCategory category;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: AppSizes.iconLg,
          child: Center(
            child: MyDietCategoryEmoji(category.emoji, size: AppSizes.iconMd),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            category.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body.copyWith(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        trailing,
      ],
    );
  }
}

class _ReorderSheet extends StatefulWidget {
  const _ReorderSheet();

  @override
  State<_ReorderSheet> createState() => _ReorderSheetState();
}

class _ReorderSheetState extends State<_ReorderSheet> {
  late final List<MyDietCategory> _categories = [
    ...FirestoreService.loadMyDietCategories(),
  ];
  final Map<String, GlobalKey> _rowKeys = {};
  final ReorderSlotHaptics _haptics = ReorderSlotHaptics();

  /// 줄마다 지금 자리(화면 좌표). 화면 밖이라 아직 안 만든 줄이 있으면 null 이고,
  /// 그때는 끌어도 햅틱만 없다.
  List<Rect>? _rowRects() {
    final rects = <Rect>[];
    for (final category in _categories) {
      final box = _rowKeys[category.id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return null;
      rects.add(box.localToGlobal(Offset.zero) & box.size);
    }
    return rects;
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      _categories.insert(newIndex, _categories.removeAt(oldIndex));
    });
    FirestoreService.reorderMyDietCategories([
      for (final e in _categories) e.id,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sheetHorizontal,
              AppSpacing.xs,
              AppSpacing.sheetHorizontal,
              AppSpacing.xs,
            ),
            child: AppSheetHeader(
              title: '순서 바꾸기',
              trailing: TextButton(
                onPressed: () => Navigator.pop(context),
                style: AppButtonStyles.pillTonalSmall,
                child: const Text('완료'),
              ),
            ),
          ),
          Flexible(
            child: Listener(
              onPointerDown: (e) => _haptics.pointerDown(e.position),
              onPointerMove: (e) => _haptics.pointerMove(e.position),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sheetHorizontal,
                  0,
                  AppSpacing.sheetHorizontal,
                  AppSpacing.md,
                ),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  return KeyedSubtree(
                    key: ValueKey(category.id),
                    child: _ReorderRow(
                      key: _rowKeys.putIfAbsent(category.id, GlobalKey.new),
                      category: category,
                      index: index,
                    ),
                  );
                },
                proxyDecorator: (_, index, animation) => _ReorderProxy(
                  category: _categories[index],
                  animation: animation,
                ),
                onReorderStart: (index) => _haptics.start(index, _rowRects()),
                onReorderEnd: (_) => _haptics.end(),
                onReorderItem: _reorder,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 순서 바꾸기 한 줄 + 아래 간격. 손잡이만 끌린다: 줄 어디서나 끌리면 목록
/// 스크롤이나 시트를 내려 닫는 손짓과 부딪친다.
class _ReorderRow extends StatelessWidget {
  const _ReorderRow({
    super.key,
    required this.category,
    this.index,
    this.lifted = false,
  });

  final MyDietCategory category;

  /// 손잡이가 끌 자리. 끌려 떠 있는 모양([lifted])에는 없다.
  final int? index;
  final bool lifted;

  static const Widget _handle = SizedBox.square(
    dimension: AppSizes.minTouch,
    child: Center(
      child: Icon(
        LucideIcons.gripVertical,
        size: AppSizes.iconMd,
        color: AppColors.textMuted,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AppSizes.categoryRowMinHeight,
        ),
        padding: const EdgeInsets.only(
          left: AppSpacing.sm,
          right: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: lifted ? AppColors.bgSurface : AppColors.bgSurfaceTint,
          borderRadius: radius,
        ),
        // 테두리는 앞면에 그려 떠오를 때 글자가 밀리지 않게 한다.
        foregroundDecoration: lifted
            ? BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: AppColors.brandPrimary,
                  width: AppSizes.mealDragBorder,
                ),
              )
            : null,
        child: _CategoryLabel(
          category,
          trailing: switch (index) {
            final index? => ReorderableDragStartListener(
              index: index,
              child: _handle,
            ),
            null => _handle,
          },
        ),
      ),
    );
  }
}

/// 끌려 떠 있는 줄: 홈 식사 카드처럼 조금 커지고 흰 면 + 남색 테두리.
class _ReorderProxy extends StatelessWidget {
  const _ReorderProxy({required this.category, required this.animation});

  final MyDietCategory category;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Transform.scale(
          scale:
              1 +
              (AppMotion.dragLiftScale - 1) *
                  AppMotion.settle.transform(animation.value),
          child: child,
        ),
        child: _ReorderRow(category: category, lifted: true),
      ),
    );
  }
}
