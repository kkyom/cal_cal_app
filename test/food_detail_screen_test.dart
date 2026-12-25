import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 음식 상세(먹은 양 정하기) 화면의 하단 버튼.

FoodItem _food() => FoodItem.fromJson({
      'name': '현미밥',
      'rawServingSize': '210g',
      'servingAmount': 210,
      'servingUnit': 'g',
      'kcal': 300,
      'carb': 65,
      'protein': 6,
      'fat': 2,
      'fiber': 3,
      'kcalPerUnit': 300 / 210,
      'carbPerUnit': 65 / 210,
      'proteinPerUnit': 6 / 210,
      'fatPerUnit': 2 / 210,
      'fiberPerUnit': 3 / 210,
    });

/// [screen]을 띄우는 화면을 그리고, 상세가 닫히며 돌려준 값을 [onResult]로 받는다.
Future<void> _open(
  WidgetTester tester,
  FoodDetailScreen screen, {
  ValueChanged<FoodRecord?>? onResult,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final record = await Navigator.push<FoodRecord>(
                context,
                MaterialPageRoute(builder: (_) => screen),
              );
              onResult?.call(record);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('새로 담을 때는 "기록에 추가하기"로 기록을 돌려준다', (tester) async {
    FoodRecord? result;
    await _open(tester, FoodDetailScreen(food: _food()),
        onResult: (r) => result = r);

    expect(find.text('양 바꾸기'), findsNothing);
    await tester.tap(find.text('기록에 추가하기'));
    await tester.pumpAndSettle();
    expect(result?.name, '현미밥');
    expect(result?.sourceLoggedAmount, 210);
  });

  testWidgets('담은 음식을 고치려고 열면 "양 바꾸기"다', (tester) async {
    FoodRecord? result;
    await _open(
      tester,
      FoodDetailScreen(food: _food(), initialInputAmount: 105, editing: true),
      onResult: (r) => result = r,
    );

    expect(find.text('기록에 추가하기'), findsNothing);
    await tester.tap(find.text('양 바꾸기'));
    await tester.pumpAndSettle();
    expect(result?.sourceLoggedAmount, 105);
  });

  testWidgets('기록에 추가하기는 밤색 주요 버튼이다', (tester) async {
    await _open(tester, FoodDetailScreen(food: _food()));

    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('기록에 추가하기'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.style, same(AppButtonStyles.primaryCta));
    expect(
      tester.getSize(find.byWidget(button)).height,
      AppSizes.primaryButtonHeight,
    );
  });

  testWidgets('섭취량 숫자 칸은 화면 가운데 축에 있다', (tester) async {
    await _open(tester, FoodDetailScreen(food: _food()));

    final field = tester.getRect(find.byType(TextField));
    final screen = tester.getRect(find.byType(FoodDetailScreen));
    expect(field.center.dx, closeTo(screen.center.dx, 0.5));
    expect(field.width, AppSizes.detailAmountFieldWidth);
  });

  testWidgets('숫자 아래 한 줄에 개수와 1개 용량을, 카드 머리에 기준 양을 보인다',
      (tester) async {
    await _open(
      tester,
      FoodDetailScreen(food: _food(), initialInputAmount: 420),
    );

    expect(find.text('2개(1개 210g)'), findsOneWidget);
    expect(find.text('420g 기준'), findsOneWidget);
    expect(find.text('600 kcal'), findsOneWidget);

    await tester.tap(find.byTooltip('줄이기'));
    await tester.pumpAndSettle();
    expect(find.text('1개(210g)'), findsOneWidget);
    expect(find.text('210g 기준'), findsOneWidget);
  });

  FoodItem apiFood(String code, String name, {String? weight, String? unit}) =>
      FoodItem.fromApiRow({
        'FOOD_CD': code,
        'FOOD_NM_KR': name,
        'SERVING_SIZE': '100g',
        'AMT_NUM1': '97',
        'Z10500': ?weight,
        'UNIT_NAME': ?unit,
      }, name);

  testWidgets('두부는 "모"로 세고 그램을 함께 보인다', (tester) async {
    final tofu =
        apiFood('R121-043020300-0000', '두부', weight: '300g', unit: '모');
    await _open(tester, FoodDetailScreen(food: tofu));
    expect(find.text('1모(300g)'), findsOneWidget);

    await tester.tap(find.byTooltip('줄이기'));
    await tester.pumpAndSettle();
    expect(find.text('0.5모(1모 300g)'), findsOneWidget);
    expect(find.text('150g 기준'), findsOneWidget);
  });

  testWidgets('1개 무게를 모르는 원재료는 양을 바꿔도 "100g 기준"이고 개수가 없다',
      (tester) async {
    final beef = apiFood('R109-002000000-0000', '소고기');
    await _open(tester, FoodDetailScreen(food: beef));
    // 숫자 아래 줄과 영양성분 카드 머리.
    expect(find.text('100g 기준'), findsNWidgets(2));

    await tester.tap(find.byTooltip('늘리기'));
    await tester.pumpAndSettle();
    expect(find.text('100g 기준'), findsOneWidget);
    expect(find.text('200g 기준'), findsOneWidget);
    expect(find.textContaining('개('), findsNothing);
  });

  testWidgets('기준량 표시가 없는 예전 소고기 기록은 전과 같이 보인다', (tester) async {
    final json = apiFood('R109-002000000-0000', '소고기').toJson()
      ..remove('isBasisAmount');
    await _open(
      tester,
      FoodDetailScreen(food: FoodItem.fromJson(json), initialInputAmount: 200),
    );
    expect(find.text('2개(1개 100g)'), findsOneWidget);
  });

  testWidgets('양 바꾸기도 같은 밤색 주요 버튼이다', (tester) async {
    await _open(
      tester,
      FoodDetailScreen(food: _food(), initialInputAmount: 105, editing: true),
    );

    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('양 바꾸기'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.style, same(AppButtonStyles.primaryCta));
  });
}
