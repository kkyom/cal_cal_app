import 'package:cal_cal_app/food_item.dart';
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
}
