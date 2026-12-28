import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  group('대용량 상품의 한 봉지 버튼', () {
    FoodItem chicken({String? pack = '800g'}) => FoodItem.fromApiRow({
          'FOOD_CD': 'P117-501050100-X001',
          'FOOD_NM_KR': '한입쏙 닭안심 블랙페퍼',
          'SERVING_SIZE': '100g',
          'AMT_NUM1': '105.000',
          'Z10500': '100g',
          'UNIT_NAME': '회분',
          'PACK_WEIGHT': ?pack,
        }, '');

    testWidgets('누르면 한 봉지로 채우고, 다시 누르면 1회분으로 되돌린다', (tester) async {
      FoodRecord? result;
      await _open(tester, FoodDetailScreen(food: chicken()),
          onResult: (r) => result = r);
      expect(find.text('1회분(100g)'), findsOneWidget);
      expect(find.text('105 kcal'), findsOneWidget);

      await tester.tap(find.text('한 봉지 800g'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '800'), findsOneWidget);
      expect(find.text('8회분(1회분 100g)'), findsOneWidget);
      expect(find.text('840 kcal'), findsOneWidget);
      expect(find.text('한 봉지 800g'), findsNothing);

      await tester.tap(find.text('1회분 100g'));
      await tester.pumpAndSettle();
      expect(find.text('105 kcal'), findsOneWidget);

      await tester.tap(find.text('한 봉지 800g'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('기록에 추가하기'));
      await tester.pumpAndSettle();
      expect(result?.sourceLoggedAmount, 800);
      expect(result?.kcal, closeTo(840, 0.001));
    });

    testWidgets('양을 직접 적거나 +/−로 한 봉지가 되어도 되돌리는 버튼이 된다',
        (tester) async {
      await _open(tester, FoodDetailScreen(food: chicken()));
      await tester.enterText(find.byType(TextField), '700');
      await tester.pumpAndSettle();
      expect(find.text('한 봉지 800g'), findsOneWidget);
      await tester.tap(find.byTooltip('늘리기'));
      await tester.pumpAndSettle();
      expect(find.text('1회분 100g'), findsOneWidget);
    });

    testWidgets('봉지 용량이 없는 음식(예전 서버, 보통 상품)에는 없다', (tester) async {
      await _open(tester, FoodDetailScreen(food: chicken(pack: null)));
      expect(find.textContaining('봉지'), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('기록한 음식을 다시 열어도 남는다', (tester) async {
      await _open(
        tester,
        FoodDetailScreen(
          food: FoodItem.fromFoodRecord(chicken().toRecord(800)),
          initialInputAmount: 800,
          editing: true,
        ),
      );
      expect(find.text('1회분 100g'), findsOneWidget);
    });

    testWidgets('먹은 양으로 저장한 마이 식단에서는 그 양으로 되돌린다', (tester) async {
      final record = chicken().toRecord(200);
      await _open(
        tester,
        FoodDetailScreen(food: FoodItem.fromFoodRecordAtLoggedAmount(record)),
      );
      await tester.tap(find.text('한 봉지 800g'));
      await tester.pumpAndSettle();
      expect(find.text('200g'), findsOneWidget);
    });

    test('마이 식단에서 이름이나 기준량을 고쳐도 봉지 용량은 남는다', () {
      expect(chicken().withServing(150).packAmount, 800);
      expect(chicken().withEdits(chicken().toRecord(150)).packAmount, 800);
    });

    testWidgets('한 봉지를 통째로 저장한 마이 식단에는 없다', (tester) async {
      final record = chicken().toRecord(800);
      await _open(
        tester,
        FoodDetailScreen(food: FoodItem.fromFoodRecordAtLoggedAmount(record)),
      );
      expect(find.byType(TextButton), findsNothing);
    });
  });

  group('이 양을 마이 식단에 저장', () {
    const label = '이 양을 마이 식단에 저장';

    TextButton button(WidgetTester tester) =>
        tester.widget<TextButton>(find.widgetWithText(TextButton, label));

    testWidgets('마이 식단에서 열 때만 "기록에 추가하기" 위에 있다', (tester) async {
      await _open(tester, FoodDetailScreen(food: _food()));
      expect(find.text(label), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _open(
        tester,
        FoodDetailScreen(food: _food(), onSaveServing: (_) => _food()),
      );
      final save = tester.getRect(find.widgetWithText(TextButton, label));
      final add = tester.getRect(find.widgetWithText(FilledButton, '기록에 추가하기'));
      expect(add.top, closeTo(save.bottom + AppSpacing.xs, 0.5));
      expect(save.width, add.width);
    });

    testWidgets('저장된 양과 다를 때만 눌리고, 꺼져도 면은 남으며, 켜지면 첫 프레임부터 '
        '진한 색이다', (tester) async {
      await _open(
        tester,
        FoodDetailScreen(food: _food(), onSaveServing: (_) => _food()),
      );
      expect(button(tester).onPressed, isNull);
      // 화면에 실제로 그려진 면·글자 색. 서서히 바뀌면 첫 프레임에 앞 색이 남는다.
      (Color?, Color?) drawn() {
        final body = find.widgetWithText(TextButton, label);
        return (
          tester
              .renderObject<RenderPhysicalShape>(
                find.descendant(
                  of: body,
                  matching: find.byType(PhysicalShape),
                ),
              )
              .color,
          tester.renderObject<RenderParagraph>(find.text(label)).text.style
              ?.color,
        );
      }

      expect(drawn(), (AppColors.bgNeutralButton, AppColors.textMuted));

      await tester.enterText(find.byType(TextField), '150');
      await tester.pump();
      expect(button(tester).onPressed, isNotNull);
      expect(drawn(), (AppColors.brandPrimary25, AppColors.textStrong));
      for (final same in ['210', '0', '0.04', '']) {
        await tester.enterText(find.byType(TextField), same);
        await tester.pump();
        expect(button(tester).onPressed, isNull, reason: same);
      }
    });

    testWidgets('누르면 화면은 그대로 두고 새 기준량을 따르고, 이어서 기록에 담는다', (tester) async {
      FoodRecord? result;
      final saved = <double>[];
      await _open(
        tester,
        FoodDetailScreen(
          food: _food(),
          onSaveServing: (amount) {
            saved.add(amount);
            return _food().withServing(amount);
          },
        ),
        onResult: (r) => result = r,
      );
      await tester.enterText(find.byType(TextField), '150');
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(saved, [150]);
      expect(find.text('마이 식단에 저장했어요'), findsOneWidget);
      // 토스트가 버튼을 가리지 않는다.
      expect(
        tester.getRect(find.text('마이 식단에 저장했어요')).bottom,
        lessThan(tester.getRect(find.widgetWithText(TextButton, label)).top),
      );
      expect(button(tester).onPressed, isNull);
      // 숫자 아래 줄과 영양성분 카드 머리. "1개(150g)"가 아니다.
      expect(find.text('150g 기준'), findsNWidgets(2));

      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byTooltip('늘리기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('기록에 추가하기'));
      await tester.pumpAndSettle();
      expect(result?.sourceLoggedAmount, 300);
    });

    testWidgets('그사이 지워진 음식이면 알리고 바꾸지 않는다', (tester) async {
      await _open(
        tester,
        FoodDetailScreen(food: _food(), onSaveServing: (_) => null),
      );
      await tester.enterText(find.byType(TextField), '150');
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
      expect(find.text('마이 식단에서 삭제된 음식이에요'), findsOneWidget);
      expect(button(tester).onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('360×640·글자 1.25배에서도 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(
        tester,
        FoodDetailScreen(food: _food(), onSaveServing: (_) => _food()),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.text(label)).height, lessThan(30));
    });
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
