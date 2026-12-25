import 'food_item.dart';
import 'models.dart';

/// 원본 식품 정보가 있는 두 기록이 같은 음식인지([FoodItem.isSameFood]).
/// 직접 입력처럼 원본 식품 정보가 없는 기록은 합치지 않는다.
///
/// 식품코드가 같아도 단위당 영양이 다르면(데이터를 새로 받아 값이 바뀐 음식)
/// 합치지 않는다. 합치면 새로 담은 양까지 옛 값으로 계산된다.
bool sameSourceFood(FoodRecord a, FoodRecord b) {
  final aj = a.sourceFoodItemJson;
  final bj = b.sourceFoodItemJson;
  if (aj == null || bj == null || aj.isEmpty || bj.isEmpty) return false;
  final foodA = FoodItem.fromJson(aj);
  final foodB = FoodItem.fromJson(bj);
  return foodA.isSameFood(foodB) && foodA.hasSameNutrition(foodB);
}

/// [food]를 [foods]에 더한다. 같은 식품이 이미 있으면 섭취량을 합쳐 그 자리의
/// 기록을 바꾸고([replaced]가 바뀐 옛 기록), 없으면 끝에 붙인다.
/// 음식 검색 화면과 마이 식단 탭 기록이 같은 규칙을 쓴다.
({List<FoodRecord> foods, FoodRecord added, FoodRecord? replaced})
addOrMergeFood(List<FoodRecord> foods, FoodRecord food) {
  final index = sameSourceFoodIndex(foods, food);
  if (index < 0) return (foods: [...foods, food], added: food, replaced: null);
  final existing = foods[index];
  final totalAmount =
      (existing.sourceLoggedAmount ?? 0) + (food.sourceLoggedAmount ?? 0);
  final merged = FoodItem.fromJson(
    existing.sourceFoodItemJson!,
  ).toRecord(totalAmount);
  return (
    foods: [...foods]..[index] = merged,
    added: merged,
    replaced: existing,
  );
}

/// [foods]에서 [food]와 같은 식품의 자리. 없거나 합칠 수 없는 기록이면 -1.
int sameSourceFoodIndex(List<FoodRecord> foods, FoodRecord food) {
  final json = food.sourceFoodItemJson;
  if (json == null || json.isEmpty) return -1;
  return foods.indexWhere((e) => sameSourceFood(e, food));
}
