import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:flutter_test/flutter_test.dart';

FoodItem _food(String name, {double kcalPerUnit = 1}) => FoodItem.fromJson({
  'name': name,
  'servingAmount': 100,
  'servingUnit': 'g',
  'kcal': kcalPerUnit * 100,
  'kcalPerUnit': kcalPerUnit,
});

Map<String, dynamic> _dietItem(String id, String name) => {
  'id': id,
  'food': _food(name).toJson(),
};

void main() {
  group('mergeLegacyMyDiet', () {
    test('지금 목록을 앞에 두고 옛 목록에만 있는 음식을 뒤에 붙인다', () {
      final merged = mergeLegacyMyDiet(
        [_dietItem('2', '현미밥')],
        [_dietItem('1', '닭가슴살'), _dietItem('2', '현미밥(옛)')],
      );
      expect(merged.map((e) => e['id']), ['2', '1']);
      // 같은 id 는 지금 목록 것을 따른다.
      expect((merged.first['food'] as Map)['name'], '현미밥');
    });

    test('처음 옮길 때(지금 목록 없음)는 옛 목록 순서 그대로다', () {
      final merged = mergeLegacyMyDiet(const [], [
        _dietItem('1', '닭가슴살'),
        _dietItem('3', '바나나'),
      ]);
      expect(merged.map((e) => e['id']), ['1', '3']);
    });

    test('맵이 아닌 항목은 버린다', () {
      final merged = mergeLegacyMyDiet(
        ['깨진 값', null],
        [42, _dietItem('1', '닭가슴살')],
      );
      expect(merged.map((e) => e['id']), ['1']);
    });
  });

  group('mergeLegacyFlameDex', () {
    test('같은 뱃지는 지금 장부를 따르고 옛 장부에만 있는 뱃지는 남긴다', () {
      final merged = mergeLegacyFlameDex(
        {
          '_v': 1,
          'day7': {'at': '2026-12-10', 'seen': true, 'told': true},
        },
        {
          '_v': 1,
          'day7': {'at': '2026-12-01', 'seen': false, 'told': false},
          'santa': {'at': '2025-12-25', 'seen': true, 'told': true},
        },
      );
      expect(merged.keys, containsAll(['_v', 'day7', 'santa']));
      expect((merged['day7'] as Map)['at'], '2026-12-10');
      expect((merged['santa'] as Map)['at'], '2025-12-25');
    });

    test('지금 장부가 없으면 옛 장부를 그대로 쓴다', () {
      final merged = mergeLegacyFlameDex(null, {
        '_v': 1,
        'day7': {'at': '2026-12-01'},
      });
      expect(merged, {
        '_v': 1,
        'day7': {'at': '2026-12-01'},
      });
    });
  });

  group('사용자 문서와 떨어진 data 문서', () {
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    test('사용자 문서의 옛 필드는 더 이상 읽지 않는다', () {
      // 옛 필드는 init 때 data 문서로 옮기고 지운다. 그 뒤로는 data 문서만 본다.
      FirestoreService.debugReset(
        userDoc: {
          'myDiet': [_dietItem('1', '닭가슴살')],
          'flameDex': {
            '_v': 1,
            'day7': {'at': '2026-12-01'},
          },
        },
      );
      expect(FirestoreService.loadMyDiet(), isEmpty);
      expect(FirestoreService.hasFlameDexLedger(), isFalse);
      expect(FirestoreService.loadFlameDex(), isEmpty);
    });

    test('마이 식단 더하기·빼기', () {
      final chicken = _food('닭가슴살');
      final rice = _food('현미밥', kcalPerUnit: 1.5);
      FirestoreService.addToMyDiet(chicken);
      FirestoreService.addToMyDiet(rice);
      FirestoreService.addToMyDiet(chicken); // 같은 음식은 한 번만.
      expect(FirestoreService.loadMyDiet().map((e) => e.food.name), [
        '닭가슴살',
        '현미밥',
      ]);
      expect(FirestoreService.isInMyDiet(rice), isTrue);

      FirestoreService.removeFromMyDietMatching(chicken);
      expect(FirestoreService.loadMyDiet().map((e) => e.food.name), ['현미밥']);

      final id = FirestoreService.loadMyDiet().single.id;
      FirestoreService.removeFromMyDietById(id);
      expect(FirestoreService.loadMyDiet(), isEmpty);
    });

    test('이름과 영양이 같은 다른 회사 상품은 별을 따로 켜고 끈다', () {
      FoodItem riceCake(String code) => FoodItem.fromJson({
        ..._food('가래떡').toJson(),
        'foodCode': code,
      });
      expect(FirestoreService.addToMyDiet(riceCake('P-1')), isTrue);
      expect(FirestoreService.isInMyDiet(riceCake('P-2')), isFalse);
      expect(FirestoreService.addToMyDiet(riceCake('P-2')), isTrue);

      FirestoreService.removeFromMyDietMatching(riceCake('P-1'));
      expect(FirestoreService.loadMyDiet().single.food.foodCode, 'P-2');

      // 코드가 없는 예전 기록에서 별을 끄면 하나만 빠진다.
      FirestoreService.addToMyDiet(riceCake('P-1'));
      FirestoreService.removeFromMyDietMatching(_food('가래떡'));
      expect(FirestoreService.loadMyDiet().single.food.foodCode, 'P-1');
    });

    test('더할 때 들어온 길을 남기고, 이미 있으면 false', () {
      expect(
        FirestoreService.addToMyDiet(
          _food('엄마표 된장찌개'),
          source: MyDietSource.manual,
        ),
        isTrue,
      );
      expect(FirestoreService.addToMyDiet(_food('닭가슴살')), isTrue);
      expect(FirestoreService.addToMyDiet(_food('닭가슴살')), isFalse);

      final items = FirestoreService.loadMyDiet();
      expect(items.map((e) => e.isManual), [true, false]);
      // 검색 저장은 예전과 같은 모양(source 없음)으로 쓴다.
      expect(items[0].toMap()['source'], 'manual');
      expect(items[1].toMap().containsKey('source'), isFalse);
    });

    test('source 가 없는 예전 문서는 검색 저장으로 읽는다', () {
      FirestoreService.debugReset(
        myDietDoc: {
          'items': [
            _dietItem('1', '닭가슴살'),
            {..._dietItem('2', '현미밥'), 'source': 'manual'},
            // 앞으로 생길지 모르는 값도 깨지지 않고 검색 저장으로 읽는다.
            {..._dietItem('3', '바나나'), 'source': 'label'},
          ],
        },
      );
      final items = FirestoreService.loadMyDiet();
      expect(items.map((e) => e.food.name), ['닭가슴살', '현미밥', '바나나']);
      expect(items.map((e) => e.source), [
        MyDietSource.search,
        MyDietSource.manual,
        MyDietSource.search,
      ]);
    });

    test('항목 고치기는 자리·id·들어온 길을 그대로 두고, 같은 음식 검사는 '
        '고치는 항목을 빼고 본다', () {
      FirestoreService.addToMyDiet(_food('닭가슴살'));
      FirestoreService.addToMyDiet(
        _food('된장찌개', kcalPerUnit: 2),
        source: MyDietSource.manual,
      );
      final before = FirestoreService.loadMyDiet();

      final renamed = _food('엄마표 된장찌개', kcalPerUnit: 2);
      expect(FirestoreService.updateMyDietItem(before[1].id, renamed), isTrue);
      final after = FirestoreService.loadMyDiet();
      expect(after.map((e) => e.id), before.map((e) => e.id));
      expect(after[1].food.name, '엄마표 된장찌개');
      expect(after[1].isManual, isTrue);
      expect(FirestoreService.updateMyDietItem('없음', renamed), isFalse);

      expect(FirestoreService.isInMyDiet(_food('닭가슴살')), isTrue);
      expect(
        FirestoreService.isInMyDiet(_food('닭가슴살'), exceptId: before[0].id),
        isFalse,
      );
      expect(
        FirestoreService.isInMyDiet(_food('닭가슴살'), exceptId: before[1].id),
        isTrue,
      );
    });

    test('debugReset 은 data 문서도 비운다', () {
      FirestoreService.addToMyDiet(_food('닭가슴살'));
      FirestoreService.addFlameDexEarned(const [], on: DateTime(2026, 12, 16));
      expect(FirestoreService.hasFlameDexLedger(), isTrue);

      FirestoreService.debugReset();
      expect(FirestoreService.loadMyDiet(), isEmpty);
      expect(FirestoreService.hasFlameDexLedger(), isFalse);
    });
  });
}
