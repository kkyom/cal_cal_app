import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// searchFood 응답의 한 행(운영 응답의 "더단백드링크 커피" 행 모양).
Map<String, dynamic> row({String? brandDisplay, String? makerNm}) => {
      'FOOD_CD': 'P109-201020000-1167',
      'FOOD_NM_KR': '더단백드링크 커피',
      'MAKER_NM': ?makerNm,
      'SERVING_SIZE': '100mL',
      'Z10500': '250.000mL',
      'AMT_NUM1': '44.00',
      'AMT_NUM3': '8.00',
      'AMT_NUM4': '0.40',
      'AMT_NUM6': '2.80',
      'BRAND_DISPLAY': ?brandDisplay,
    };

void main() {
  group('FoodItem.fromApiRow 브랜드', () {
    test('서버가 브랜드를 주면 그 값을 쓴다', () {
      final item = FoodItem.fromApiRow(
        row(brandDisplay: '빙그레', makerNm: '(주)빙그레'),
        '',
      );
      expect(item.brand, '빙그레');
    });

    test('서버가 브랜드를 빈 값으로 주면 제조사명으로 넘어가지 않는다', () {
      final item = FoodItem.fromApiRow(
        row(brandDisplay: '', makerNm: '(주)함소아제약 익산공장'),
        '',
      );
      expect(item.brand, '');
    });

    test('BRAND_DISPLAY가 없는 응답이면 제조사명을 쓴다', () {
      final item = FoodItem.fromApiRow(row(makerNm: '(주)빙그레'), '');
      expect(item.brand, '(주)빙그레');
    });

    test('브랜드의 null·- 표기는 빈 값으로 본다', () {
      for (final empty in ['null', 'NULL', '-']) {
        final item = FoodItem.fromApiRow(
          row(brandDisplay: empty, makerNm: '(주)빙그레'),
          '',
        );
        expect(item.brand, '', reason: empty);
      }
    });
  });

  group('FoodItem.isSameFood', () {
    FoodItem item({
      String? code = 'P101-000000000-0001',
      String name = '가래떡',
      String brand = '청양농부',
      String unit = 'g',
      String kcal = '230',
    }) => FoodItem.fromApiRow({
      'FOOD_CD': ?code,
      'FOOD_NM_KR': name,
      'BRAND_DISPLAY': brand,
      'SERVING_SIZE': '100$unit',
      'Z10500': '200$unit',
      'AMT_NUM1': kcal,
      'AMT_NUM6': '50',
    }, '');

    test('이름과 영양이 같아도 식품코드가 다르면 다른 음식이다', () {
      final other = item(code: 'P101-000000000-0002', brand: '윤가네떡');
      expect(item().isSameFood(other), isFalse);
    });

    test('식품코드가 같으면 이름·브랜드·단위 표시와 영양이 바뀌어도 같은 음식이다', () {
      final later = item(name: '우리쌀 가래떡', brand: '', unit: 'mL', kcal: '231');
      expect(item().isSameFood(later), isTrue);
    });

    test('한쪽이라도 코드가 없으면 이름과 단위당 영양으로 보고, g과 ml는 가르지 않는다', () {
      final old = item(code: null, unit: 'mL');
      expect(old.isSameFood(item()), isTrue);
      expect(item().isSameFood(old), isTrue);
      expect(old.isSameFood(item(code: null)), isTrue);
      expect(old.isSameFood(item(name: '떡국떡')), isFalse);
      expect(old.isSameFood(item(kcal: '231')), isFalse);
    });

    test('코드는 저장하고 다시 읽어도 남고, 없으면 키를 쓰지 않는다', () {
      expect(FoodItem.fromJson(item().toJson()).foodCode, 'P101-000000000-0001');
      expect(item(code: null).toJson().containsKey('foodCode'), isFalse);
      expect(FoodItem.fromJson(item(code: null).toJson()).foodCode, '');
    });

    test('기록했다가 먹은 양 기준으로 되살려도 코드가 남는다', () {
      final record = item().toRecord(150);
      expect(FoodItem.fromFoodRecord(record).foodCode, isNotEmpty);
      expect(
        FoodItem.fromFoodRecordAtLoggedAmount(record).isSameFood(item()),
        isTrue,
      );
    });

    test('검색 결과의 뱃지 글자는 서버가 보낸 그대로 읽고, 저장하지 않는다', () {
      final food = FoodItem.fromApiRow(const {
        'FOOD_NM_KR': '가래떡',
        'RECORD_BADGE': '1만회 이상 기록',
      }, '가래떡');
      expect(food.recordBadge, '1만회 이상 기록');
      expect(FoodItem.fromJson(food.toJson()).recordBadge, isEmpty);
      expect(food.toJson().values, isNot(contains('1만회 이상 기록')));
      expect(item().recordBadge, isEmpty);
    });

    test('마이 식단에서 양만 고치면 코드가 남고, 음식 수정을 거치면 뗀다', () {
      expect(
        item().withServing(100).foodCode,
        isNotEmpty,
      );
      final renamed = item().withEdits(
        const FoodRecord(
          name: '내 가래떡',
          carb: 50,
          protein: 4,
          fat: 1,
          sourceLoggedAmount: 200,
        ),
      );
      expect(renamed.foodCode, isEmpty);
      expect(renamed.isSameFood(item()), isFalse);
    });
  });
}
