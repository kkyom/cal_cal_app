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

  testWidgets('기록에 추가하기는 진한 밤색 주요 버튼이다', (tester) async {
    await _open(tester, FoodDetailScreen(food: _food()));

    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('기록에 추가하기'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.style, same(AppButtonStyles.primaryCtaNight));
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

    expect(find.text('2개 · 1개 210g'), findsOneWidget);
    expect(find.text('420g 기준'), findsOneWidget);
    expect(find.text('600 kcal'), findsOneWidget);

    await tester.tap(find.byTooltip('줄이기'));
    await tester.pumpAndSettle();
    expect(find.text('1개 · 1개 210g'), findsOneWidget);
    expect(find.text('210g 기준'), findsOneWidget);
  });

  testWidgets('양 바꾸기는 남색 주요 버튼 그대로다', (tester) async {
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
