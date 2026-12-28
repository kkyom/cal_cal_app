/// 마이 식단 카테고리(Figma 60절 749:10). 사용자가 만들고 이름·이모지를 정한다.
///
/// 음식을 옮겨 담지 않고 마이 식단 항목의 id 만 갖는다. 그래서 음식 하나가 여러
/// 카테고리에 들어갈 수 있고, 카테고리를 지워도 음식은 마이 식단에 남는다.
library;

/// 만들 수 있는 카테고리 수(2026-12-28 사용자 결정). '전체'는 세지 않는다.
const int maxMyDietCategories = 15;

/// 카테고리 이름의 최대 글자 수.
const int maxMyDietCategoryNameLength = 10;

/// 거르지 않은 상태의 알약 이름. 저장하는 카테고리가 아니라서 같은 이름은 막는다.
const String myDietAllLabel = '전체';

/// 더 만들 수 없을 때 만들기 시트 대신 띄우는 토스트.
const String myDietCategoryLimitMessage =
    '카테고리는 $maxMyDietCategories개까지 만들 수 있어요';

class MyDietCategory {
  const MyDietCategory({
    required this.id,
    required this.name,
    this.emoji,
    this.itemIds = const [],
  });

  final String id;
  final String name;

  /// 고르지 않았으면 null.
  final String? emoji;

  /// 담은 음식(`MyDietItem.id`). 지금 마이 식단에 없는 id 가 섞여 있을 수 있어
  /// 보일 때 거른다. 앱을 켤 때 지우지 않는다: 마이 식단 문서가 늦게 도착하면
  /// 멀쩡한 음식까지 빠진다. 순서는 뜻이 없다(마이 식단 순서로 보인다).
  final List<String> itemIds;

  MyDietCategory withItemIds(List<String> itemIds) =>
      MyDietCategory(id: id, name: name, emoji: emoji, itemIds: itemIds);

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'emoji': ?emoji,
    'itemIds': itemIds,
  };

  factory MyDietCategory.fromMap(Map map) {
    final emoji = map['emoji'];
    final itemIds = map['itemIds'];
    return MyDietCategory(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      emoji: emoji is String && emoji.isNotEmpty ? emoji : null,
      itemIds: itemIds is List
          ? [for (final id in itemIds) id.toString()]
          : const [],
    );
  }
}

/// [name](앞뒤 띄어쓰기를 뗀 것)을 쓸 수 없으면 그 까닭. [exceptId]는 고치는 중인
/// 그 카테고리라 빼고 본다.
String? myDietCategoryNameError(
  String name,
  List<MyDietCategory> categories, {
  String? exceptId,
}) {
  if (name == myDietAllLabel) return "'$myDietAllLabel'는 쓸 수 없는 이름이에요";
  if (categories.any((c) => c.id != exceptId && c.name == name)) {
    return '같은 이름의 카테고리가 이미 있어요';
  }
  return null;
}
