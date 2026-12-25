import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_merge.dart';
import 'package:cal_cal_app/goal_date.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 목표일을 목표 수정 화면으로 옮긴 것과 마이 식단 합치기.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

const _initial = GoalData(carb: 329, protein: 198, fat: 73); // 2765kcal

/// 목표일로 다시 계산한 자동 목표 흉내: 날짜(일)에 따라 탄수화물만 바뀐다.
GoalData _recalc(DateTime d) =>
    GoalData(carb: d.day * 10, protein: 100, fat: 50);

/// 앞날만 고를 수 있으므로 두 달 뒤 달을 기준으로 쓴다.
final DateTime _now = DateTime.now();
final DateTime _current = DateTime(_now.year, _now.month + 2, 10);
final DateTime _picked = DateTime(_now.year, _now.month + 2, 20);

class _Harness {
  GoalEditResult? result;
  bool popped = false;
}

Future<_Harness> _open(
  WidgetTester tester, {
  bool auto = true,
  DateTime? goalDate,
  DateTime? suggested,
  bool showGoalDate = true,
  double textScale = 1,
}) async {
  final h = _Harness();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                h.result = await Navigator.push(
                  context,
                  MaterialPageRoute<GoalEditResult>(
                    builder: (_) => GoalEditScreen(
                      initial: _initial,
                      showGoalDate: showGoalDate,
                      goalDate: goalDate,
                      suggestedGoalDate: suggested,
                      autoGoals: auto,
                      recalculate: _recalc,
                    ),
                  ),
                );
                h.popped = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return h;
}

Future<void> _pickDay(WidgetTester tester, int day) async {
  await tester.ensureVisible(find.byType(AppInlinePickerField));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(AppInlinePickerField));
  await tester.pumpAndSettle();
  expect(find.text('목표일 바꾸기'), findsOneWidget);
  await tester.tap(find.text('$day').last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('저장'));
  await tester.tap(find.text('저장'));
  await tester.pumpAndSettle();
}

FoodRecord _searched(
  String name,
  double amount, {
  double kcalPerUnit = 1.2,
  String? code,
}) =>
    FoodItem.fromJson({
      'name': name,
      'foodCode': ?code,
      'brand': '',
      'rawServingSize': '100g',
      'servingAmount': 100,
      'servingUnit': 'g',
      'kcal': kcalPerUnit * 100,
      'carb': 20,
      'protein': 5,
      'fat': 1,
      'fiber': 0,
      'kcalPerUnit': kcalPerUnit,
      'carbPerUnit': 0.2,
      'proteinPerUnit': 0.05,
      'fatPerUnit': 0.01,
      'fiberPerUnit': 0,
    }).toRecord(amount);

void main() {
  group('목표 수정 화면의 목표일', () {
    testWidgets('자동 목표: 목표일을 바꾸면 바로 다시 계산해 보여주고, 저장 때 목표일만 바꾼 것으로 돌려준다', (
      tester,
    ) async {
      _useNarrowView(tester);
      final h = await _open(tester, goalDate: _current);
      expect(find.text(formatGoalDate(_current)), findsOneWidget);
      expect(find.text('2,765 kcal'), findsOneWidget);

      await _pickDay(tester, 20);
      expect(find.text(formatGoalDate(_picked)), findsOneWidget);
      // 자동 계산이라 목표일을 바꾸면 칼로리가 다시 계산된다.
      expect(find.text('자동 계산'), findsOneWidget);
      // 200*4 + 100*4 + 50*9 = 1650. 저장 전 미리보기.
      expect(find.text('1,650 kcal'), findsOneWidget);

      await _save(tester);
      final r = h.result!;
      expect(r.goalDateChanged, isTrue);
      expect(r.goalDate, _picked);
      // 칸을 직접 바꾸지 않았으니 대시보드는 예전 목표일 버튼처럼 자동 목표로 저장한다.
      expect(r.macrosEdited, isFalse);
      expect(r.goals.carb, 200);
    });

    testWidgets('직접 입력한 목표: 목표일을 바꿔도 칼로리는 그대로', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, auto: false, goalDate: _current);
      expect(find.text('직접 입력'), findsOneWidget);
      await _pickDay(tester, 20);
      expect(find.text('2,765 kcal'), findsOneWidget);
      await _save(tester);
      expect(h.result!.goalDateChanged, isTrue);
      expect(h.result!.macrosEdited, isFalse);
      expect(h.result!.goals.carb, 329);
    });

    testWidgets('자동 목표라도 탄단지를 먼저 바꿨으면 목표일로 덮지 않는다', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, goalDate: _current);
      await tester.enterText(find.byType(TextField).at(2), '100');
      await tester.pump();
      await _pickDay(tester, 20);
      expect(find.text('3,008 kcal'), findsOneWidget); // 329*4 + 198*4 + 100*9
      await _save(tester);
      expect(h.result!.macrosEdited, isTrue);
      expect(h.result!.goalDateChanged, isTrue);
      expect(h.result!.goals.fat, 100);
    });

    testWidgets('저장하지 않고 나가면 목표일·미리보기를 모두 버린다', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, goalDate: _current);
      await _pickDay(tester, 20);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(h.popped, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('같은 날을 다시 고르면 바뀐 것이 아니다', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, goalDate: _current);
      await _pickDay(tester, 10);
      await _save(tester);
      // 바뀐 것이 없으니 닫기만 하고 결과를 돌려주지 않는다.
      expect(h.popped, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('목표일이 없으면 안내를 보이고 추천 목표일 달에서 창을 연다', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, suggested: _current);
      expect(find.text('정해주세요'), findsOneWidget);
      await _pickDay(tester, 20);
      expect(find.text(formatGoalDate(_picked)), findsOneWidget);
      await _save(tester);
      expect(h.result!.goalDate, _picked);
      expect(h.result!.goalDateChanged, isTrue);
    });

    testWidgets('목표일이 없고 저장만 하면 아무것도 돌려주지 않는다', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester);
      await _save(tester);
      expect(h.popped, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('체중 유지 목표에는 목표일 칸이 없다', (tester) async {
      _useNarrowView(tester);
      await _open(tester, showGoalDate: false, goalDate: _current);
      expect(find.byType(AppInlinePickerField), findsNothing);
    });

    for (final scale in const [1.0, 1.3]) {
      testWidgets('360폭 × 글자 $scale배: 목표일 칸이 넘치지 않고 탭 영역 56', (tester) async {
        _useNarrowView(tester);
        await _open(tester, goalDate: _current, textScale: scale);
        expect(tester.takeException(), isNull);
        final box = find.descendant(
          of: find.byType(AppInlinePickerField),
          matching: find.byType(InkWell),
        );
        expect(
          tester.getSize(box).height,
          greaterThanOrEqualTo(AppSizes.inputHeight),
        );
        await _pickDay(tester, 20);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('바뀐 것 없이 저장 — 호출부가 아무것도 쓰지 않도록 null 로 닫는다', () {
    // 대시보드는 null 이면 바로 돌아간다(saveGoals·saveGoalDate·위젯 갱신 없음,
    // source 그대로). calorie_dashboard.dart 의 _openGoalEdit 첫 줄 참고.
    testWidgets('자동 목표 무변경', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, goalDate: _current);
      await _save(tester);
      expect(h.popped, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('자동 목표에서 칸을 바꿨다가 같은 값으로 되돌림', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, goalDate: _current);
      final fat = find.byType(TextField).at(2);
      await tester.enterText(fat, '100');
      await tester.pump();
      expect(find.text('3,008 kcal'), findsOneWidget);
      await tester.enterText(fat, '73');
      await tester.pump();
      await _save(tester);
      expect(h.popped, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('직접 입력 목표 무변경', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, auto: false, goalDate: _current);
      await _save(tester);
      expect(h.popped, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('회귀: 직접 입력 목표에서 칸을 바꾸면 결과를 돌려준다', (tester) async {
      _useNarrowView(tester);
      final h = await _open(tester, auto: false, goalDate: _current);
      await tester.enterText(find.byType(TextField).first, '300');
      await tester.pump();
      await _save(tester);
      expect(h.result!.hasChanges, isTrue);
      expect(h.result!.macrosEdited, isTrue);
      expect(h.result!.goalDateChanged, isFalse);
      expect(h.result!.goals.carb, 300);
    });

    test('hasChanges 는 목표일·칸 중 하나라도 바뀌면 true', () {
      GoalEditResult r({required bool date, required bool macros}) =>
          GoalEditResult(
            goals: _initial,
            goalDate: null,
            goalDateChanged: date,
            macrosEdited: macros,
          );
      expect(r(date: false, macros: false).hasChanges, isFalse);
      expect(r(date: true, macros: false).hasChanges, isTrue);
      expect(r(date: false, macros: true).hasChanges, isTrue);
    });
  });

  group('같은 음식 합치기(검색·마이 식단 공용)', () {
    test('같은 식품이면 섭취량을 합쳐 그 자리를 바꾼다', () {
      final rice = _searched('쌀밥', 100);
      final other = _searched('김치', 50, kcalPerUnit: 0.3);
      final r = addOrMergeFood([rice, other], _searched('쌀밥', 150));
      expect(r.foods, hasLength(2));
      expect(r.foods.first.sourceLoggedAmount, 250);
      expect(r.foods.first.kcal, closeTo(300, 1e-9));
      expect(r.replaced, same(rice));
      expect(r.added, same(r.foods.first));
      expect(r.foods.last, same(other));
    });

    test('다른 회사 상품(식품코드가 다름)은 이름과 영양이 같아도 따로 둔다', () {
      final r = addOrMergeFood([
        _searched('가래떡', 100, code: 'P-1'),
      ], _searched('가래떡', 100, code: 'P-2'));
      expect(r.foods, hasLength(2));
      expect(r.replaced, isNull);
    });

    test('코드가 같아도 단위당 영양이 바뀌었으면 따로 둔다(열량이 틀리지 않게)', () {
      final r = addOrMergeFood([
        _searched('가래떡', 100, code: 'P-1', kcalPerUnit: 1),
      ], _searched('가래떡', 100, code: 'P-1', kcalPerUnit: 3));
      expect(r.foods, hasLength(2));
      expect(r.foods.fold<double>(0, (s, f) => s + f.kcal), closeTo(400, 1e-9));
    });

    test('코드가 없는 예전 기록에는 이름과 영양이 같으면 합친다', () {
      final r = addOrMergeFood([
        _searched('가래떡', 100),
      ], _searched('가래떡', 50, code: 'P-1'));
      expect(r.foods.single.sourceLoggedAmount, 150);
    });

    test('이름이 같아도 단위당 영양이 다르면 따로 둔다', () {
      final r = addOrMergeFood([
        _searched('쌀밥', 100),
      ], _searched('쌀밥', 100, kcalPerUnit: 1.5));
      expect(r.foods, hasLength(2));
      expect(r.replaced, isNull);
    });

    test(
      '마이 식단 실제 경로: 저장·불러온 즐겨찾기 → 상세 화면 기록(toRecord) → 저장·불러온 식사에 두 번 기록하면 한 줄',
      () {
        // 마이 식단은 FoodItem 스냅샷으로 저장되고(MyDietItem.toMap/fromMap),
        // 상세 화면은 food.toRecord(섭취량)으로 기록을 만든다.
        final favorite = MyDietItem.fromMap(
          MyDietItem(
            id: 'a',
            food: FoodItem.fromJson(_searched('쌀밥', 1).sourceFoodItemJson!),
          ).toMap(),
        );
        final first = favorite.food.toRecord(210);
        // 식사 기록은 Firestore 를 거쳐 다시 읽힌다(FoodRecord.toMap/fromMap).
        final stored = FoodRecord.fromMap(first.toMap());
        final r = addOrMergeFood([stored], favorite.food.toRecord(105));
        expect(r.foods, hasLength(1));
        expect(r.foods.single.sourceLoggedAmount, 315);
        expect(r.foods.single.kcal, closeTo(1.2 * 315, 1e-9));
      },
    );

    test('직접 입력 기록(원본 식품 없음)은 합치지 않는다', () {
      const manual = FoodRecord(name: '쌀밥', carb: 10, protein: 1, fat: 0);
      final r = addOrMergeFood([manual], manual);
      expect(r.foods, hasLength(2));
      expect(sameSourceFoodIndex([manual], manual), -1);
    });
  });
}
