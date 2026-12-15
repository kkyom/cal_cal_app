import 'package:cal_cal_app/food_item.dart';
import 'package:flutter_test/flutter_test.dart';

/// 서버(searchFood)는 1개 무게를 아는 원재료 행에 Z10500(무게)과
/// UNIT_NAME("개")을 채워 보낸다(functions/raw-food-unit-weights.js).
/// 앱이 그 무게를 1개 용량으로 읽어야 계란 1개가 100g이 아니라 55g으로
/// 기록되고, 목록에 "1개(55g)"로 보인다.
void main() {
  // 서버가 보내는 "계란" 행의 모양(필요한 필드만).
  Map<String, dynamic> eggRow({String? unitWeight, String? unitName}) => {
        'FOOD_CD': 'R110-003000001-0000',
        'FOOD_NM_KR': '계란',
        'SERVING_SIZE': '100g',
        'AMT_NUM1': '140.000',
        'AMT_NUM3': '12.440',
        'AMT_NUM4': '9.530',
        'AMT_NUM6': '0.800',
        'BRAND_DISPLAY': '',
        'Z10500': ?unitWeight,
        'UNIT_NAME': ?unitName,
      };

  test('원재료 행의 Z10500을 1개 용량으로 쓰고 "1개(55g)"로 보여 준다', () {
    final egg = FoodItem.fromApiRow(
      eggRow(unitWeight: '55g', unitName: '개'),
      '계란',
    );

    expect(egg.servingAmount, 55);
    expect(egg.servingUnit, 'g');
    expect(egg.servingLabel, '1개(55g)');
    expect(egg.kcal, closeTo(77, 0.001));
    // 비례 계산은 여전히 100g 기준 값에서 나온다.
    expect(egg.kcalFor(100), closeTo(140, 0.001));
  });

  test('UNIT_NAME이 없으면(예전 서버) 무게만 보여 준다', () {
    final egg = FoodItem.fromApiRow(eggRow(unitWeight: '55g'), '계란');

    expect(egg.servingAmount, 55);
    expect(egg.servingLabel, '55g');
  });

  test('무게 없이 UNIT_NAME만 오면 100g을 "1개"라고 부르지 않는다', () {
    final egg = FoodItem.fromApiRow(eggRow(unitName: '개'), '계란');

    expect(egg.servingAmount, 100);
    expect(egg.kcal, closeTo(140, 0.001));
    expect(egg.servingLabel, '100g');
  });

  test('기록·마이 식단에 저장했다 다시 읽어도 "1개"가 남는다', () {
    final egg = FoodItem.fromApiRow(
      eggRow(unitWeight: '55g', unitName: '개'),
      '계란',
    );

    expect(FoodItem.fromJson(egg.toJson()).servingLabel, '1개(55g)');
  });

  test('2개를 먹고 마이 식단에 저장하면 "1개(110g)"라고 하지 않는다', () {
    final egg = FoodItem.fromApiRow(
      eggRow(unitWeight: '55g', unitName: '개'),
      '계란',
    );

    final saved = FoodItem.fromFoodRecordAtLoggedAmount(egg.toRecord(110));

    expect(saved.servingAmount, 110);
    expect(saved.servingLabel, '110g');
    // 1개를 먹은 기록은 그대로 1개다.
    final one = FoodItem.fromFoodRecordAtLoggedAmount(egg.toRecord(55));
    expect(one.servingLabel, '1개(55g)');
  });

  test('마이 식단에서 고칠 때(withServing): 기준량이 같으면 "1개(55g)"를 '
      '남기고, 바뀌면 용량만 보이며 1g당 영양으로 다시 셈한다', () {
    final egg = FoodItem.fromApiRow(
      eggRow(unitWeight: '55g', unitName: '개'),
      '계란',
    );

    final renamed = egg.withServing(name: '삶은 계란', amount: 55);
    expect(renamed.name, '삶은 계란');
    expect(renamed.servingLabel, '1개(55g)');
    expect(renamed.kcal, egg.kcal);

    final bigger = egg.withServing(name: '계란', amount: 110);
    expect(bigger.servingLabel, '110g');
    expect(bigger.unitName, isEmpty);
    expect(bigger.kcal, closeTo(154, 0.001));
    expect(bigger.kcalPerUnit, egg.kcalPerUnit);
    expect(bigger.proteinFor(100), closeTo(12.44, 0.001));
  });
}
