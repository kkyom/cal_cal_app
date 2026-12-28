import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_photo_analysis.dart';
import 'package:cal_cal_app/models.dart';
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

  group('담은 음식을 마이 식단에 저장할 때(forMyDiet)', () {
    test('검색한 음식은 먹은 양과 상관없이 1개로 저장한다', () {
      final egg = FoodItem.fromApiRow(
        eggRow(unitWeight: '55g', unitName: '개'),
        '계란',
      );

      for (final amount in [27.5, 55.0, 110.0]) {
        final saved = FoodItem.forMyDiet(egg.toRecord(amount));
        expect(saved.servingLabel, '1개(55g)', reason: '$amount');
        expect(saved.kcal, closeTo(77, 0.001), reason: '$amount');
      }
    });

    test('1개 무게를 모르는 원재료는 100g 기준으로 저장한다', () {
      final beef = FoodItem.fromApiRow(const {
        'FOOD_CD': 'R209-001000001-0000',
        'FOOD_NM_KR': '소고기',
        'SERVING_SIZE': '100g',
        'AMT_NUM1': '200',
      }, '소고기');

      final saved = FoodItem.forMyDiet(beef.toRecord(250));
      expect(saved.servingAmount, 100);
      expect(saved.isBasisAmount, isTrue);
    });

    test('마이 식단에서 기준량을 고친 음식은 고친 양을 지킨다', () {
      final egg = FoodItem.fromApiRow(
        eggRow(unitWeight: '55g', unitName: '개'),
        '계란',
      ).withServing(110);

      expect(FoodItem.forMyDiet(egg.toRecord(220)).servingAmount, 110);
    });

    test('사진으로 분석한 음식은 고쳐 담은 양으로 저장한다', () {
      const photo = FoodPhotoItem(
        name: '비빔밥',
        portion: '1그릇',
        grams: 400,
        kcal: 600,
        carb: 90,
        protein: 20,
        fat: 16,
      );

      final saved = FoodItem.forMyDiet(photo.toFoodItem().toRecord(300));
      expect(saved.servingAmount, 300);
      expect(saved.kcal, closeTo(450, 0.001));
    });

    test('직접 입력한 음식은 적은 양으로 저장한다', () {
      const poke = FoodRecord(
        name: '회사 앞 포케',
        carb: 52,
        protein: 28,
        fat: 14,
        sourceLoggedAmount: 350,
      );

      expect(FoodItem.forMyDiet(poke).servingLabel, '350g');
    });
  });

  test('먹은 양을 기준량으로 삼으면 "1개(110g)"라고 하지 않는다', () {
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

    final same = egg.withServing(55);
    expect(same.servingLabel, '1개(55g)');
    expect(same.kcal, egg.kcal);

    final bigger = egg.withServing(110);
    expect(bigger.servingLabel, '110g');
    expect(bigger.unitName, isEmpty);
    // 110g은 1개가 아니라 고친 기준량이다.
    expect(bigger.isCustomServing, isTrue);
    expect(FoodItem.fromJson(bigger.toJson()).isCustomServing, isTrue);
    expect(same.isCustomServing, isFalse);
    // 원재료의 "100g 기준"과는 다른 값이다(리포트가 다르게 센다).
    expect(bigger.isBasisAmount, isFalse);
    // 직접 입력한 음식은 적은 양이 곧 1개다.
    expect(
      egg.withServing(110, isManual: true).isCustomServing,
      isFalse,
    );
    expect(bigger.kcal, closeTo(154, 0.001));
    expect(bigger.kcalPerUnit, egg.kcalPerUnit);
    expect(bigger.proteinFor(100), closeTo(12.44, 0.001));
  });

  test('마이 식단의 음식 수정(withEdits): 고친 영양을 새 기준량의 값으로 두고, '
      '브랜드와 단위는 남긴다', () {
    final cola = FoodItem.fromApiRow(const {
      'FOOD_NM_KR': '콜라',
      'BRAND_DISPLAY': '코카콜라',
      'SERVING_SIZE': '100ml',
      'Z10500': '355ml',
      'AMT_NUM1': '43',
      'AMT_NUM6': '10.777',
    }, '콜라');

    // 영양과 양이 그대로면 1ml당 값도 그대로다.
    final renamed = cola.withEdits(
      FoodRecord(
        name: '점심 콜라',
        carb: cola.carb,
        protein: 0,
        fat: 0,
        kcalOverride: cola.kcal,
        sourceLoggedAmount: 355,
      ),
    );
    expect(renamed.name, '점심 콜라');
    expect(renamed.brand, '코카콜라');
    expect(renamed.servingLabel, '355ml');
    expect(renamed.kcalPerUnit, cola.kcalPerUnit);
    expect(renamed.carbPerUnit, cola.carbPerUnit);
    expect(renamed.isCustomServing, isFalse);

    final edited = cola.withEdits(
      const FoodRecord(
        name: '콜라',
        carb: 50,
        protein: 0,
        fat: 0,
        sourceLoggedAmount: 500,
      ),
    );
    expect(edited.servingLabel, '500ml');
    expect(edited.carb, 50);
    expect(edited.kcal, 200);
    expect(edited.kcalPerUnit, closeTo(0.4, 1e-9));
    expect(edited.isCustomServing, isTrue);
  });

  Map<String, dynamic> row(
    String code,
    String name, {
    String? unitWeight,
    String? unitName,
  }) => {
        'FOOD_CD': code,
        'FOOD_NM_KR': name,
        'SERVING_SIZE': '100g',
        'AMT_NUM1': '97.00',
        'BRAND_DISPLAY': '',
        'Z10500': ?unitWeight,
        'UNIT_NAME': ?unitName,
      };
  FoodItem tofu() => FoodItem.fromApiRow(
        row('R121-043020300-0000', '두부', unitWeight: '300g', unitName: '모'),
        '두부',
      );
  FoodItem beef() =>
      FoodItem.fromApiRow(row('R109-002000000-0000', '소고기'), '소고기');
  FoodItem packaged({String? unitWeight = '130g'}) => FoodItem.fromApiRow(
        row('P108-003000400-0970', '신라면', unitWeight: unitWeight),
        '신라면',
      );

  group('담은 양 글자(loggedLabel)', () {
    test('0.5 단위로 떨어지면 개수와 그램을 함께, 아니면 그램만 보여 준다', () {
      final egg = FoodItem.fromApiRow(
        eggRow(unitWeight: '55g', unitName: '개'),
        '계란',
      );
      expect(egg.loggedLabel(110), '2개(110g)');
      expect(egg.loggedLabel(82.5), '1.5개(82.5g)');
      expect(egg.loggedLabel(27.5), '0.5개(27.5g)');
      expect(egg.loggedLabel(70), '70g');
      expect(egg.loggedLabel(5), '5g');
    });

    test('두부는 "개"가 아니라 "모"로 센다', () {
      expect(tofu().servingLabel, '1모(300g)');
      expect(tofu().loggedLabel(150), '0.5모(150g)');
      expect(tofu().loggedLabel(600), '2모(600g)');
    });

    test('세는 말이 없는 음식은 양만 보여 준다', () {
      expect(beef().loggedLabel(200), '200g');
      expect(packaged().loggedLabel(260), '260g');
    });

    test('새 정보가 없는 예전 기록도 오류 없이 양만 보여 준다', () {
      const partial = FoodRecord(
        name: '현미밥',
        carb: 70,
        protein: 7,
        fat: 1,
        sourceFoodItemJson: {'servingUnit': 'ml'},
        sourceLoggedAmount: 210,
      );
      const noSource = FoodRecord(
        name: '계란',
        carb: 1,
        protein: 6,
        fat: 5,
        sourceLoggedAmount: 50,
      );
      expect(FoodItem.fromFoodRecord(partial).loggedLabel(210), '210ml');
      expect(FoodItem.fromFoodRecord(noSource).loggedLabel(50), '50g');
    });
  });

  group('기준량인지(isBasisAmount)', () {
    test('1개 무게를 모르는 원재료만 true다', () {
      expect(beef().isBasisAmount, isTrue);
      expect(tofu().isBasisAmount, isFalse);
      expect(packaged().isBasisAmount, isFalse);
      // 용량이 빈 포장 상품은 전과 같이 보여 준다.
      expect(packaged(unitWeight: null).isBasisAmount, isFalse);
    });

    test('저장했다 읽어도, 먹은 양으로 저장하거나 기준량을 고쳐도 남는다', () {
      final saved = FoodItem.fromJson(beef().toJson());
      expect(saved.isBasisAmount, isTrue);
      expect(
        FoodItem.fromFoodRecordAtLoggedAmount(beef().toRecord(200))
            .isBasisAmount,
        isTrue,
      );
      expect(
        beef().withServing(150).isBasisAmount,
        isTrue,
      );
    });

    test('이 값이 없는 예전 항목은 false로 읽고, 다시 저장해도 더하지 않는다', () {
      final old = beef().toJson()..remove('isBasisAmount');
      final read = FoodItem.fromJson(old);
      expect(read.isBasisAmount, isFalse);
      expect(read.toJson(), old);
    });
  });
}
