import 'package:flutter/material.dart';

import 'firestore_service.dart';
import 'food_item.dart';
import 'my_diet_card.dart';
import 'my_diet_category.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';

/// 카테고리에 담을 음식 고르기(Figma 60절 60-7). 저장한 음식을 모두 보이고, 카드를
/// 누르면 체크가 바뀐다. 아래 버튼을 눌러야 저장한다.
///
/// 비어 있던 카테고리면 버튼이 'N개 담기'(0개면 꺼짐), 담은 음식이 있던
/// 카테고리면 그 음식이 체크된 채 열리고 '저장'이다. 그냥 뒤로 가면 바꾸지 않는다.
class MyDietCategoryFoodScreen extends StatefulWidget {
  const MyDietCategoryFoodScreen({super.key, required this.category});

  final MyDietCategory category;

  @override
  State<MyDietCategoryFoodScreen> createState() =>
      _MyDietCategoryFoodScreenState();
}

class _MyDietCategoryFoodScreenState extends State<MyDietCategoryFoodScreen> {
  final List<MyDietItem> _items = FirestoreService.loadMyDiet();
  late final Set<String> _chosen = {
    for (final e in _items)
      if (widget.category.itemIds.contains(e.id)) e.id,
  };
  late final bool _wasEmpty = _chosen.isEmpty;

  void _toggle(String id) => setState(() {
    if (!_chosen.remove(id)) _chosen.add(id);
  });

  void _save() {
    FirestoreService.setMyDietCategoryItems(
      widget.category.id,
      shown: {for (final e in _items) e.id},
      chosen: _chosen,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.category.name}에 담을 음식'),
        centerTitle: true,
      ),
      body: ResponsiveContent(
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenHorizontal,
            vertical: AppSpacing.sm,
          ),
          itemCount: _items.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
          itemBuilder: (context, index) {
            final item = _items[index];
            return MyDietCard(
              item: item,
              checked: _chosen.contains(item.id),
              onTap: () => _toggle(item.id),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.sm,
            AppSpacing.screenHorizontal,
            AppSpacing.lg,
          ),
          child: FilledButton(
            onPressed: _wasEmpty && _chosen.isEmpty ? null : _save,
            style: AppButtonStyles.primaryCta,
            child: Text(_wasEmpty ? '${_chosen.length}개 담기' : '저장'),
          ),
        ),
      ),
    );
  }
}
