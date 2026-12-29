import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  double textScale = 1.0,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FoodServingKcalLine(
                    serving: '1공기(210g)',
                    kcal: '321',
                    style: AppTextStyles.small,
                  ),
                  FoodMacroLine(
                    carb: '70.6',
                    protein: '6.7',
                    fat: '1.1',
                    style: AppTextStyles.small,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

TextStyle _spanStyle(WidgetTester tester, String group, String text) {
  final rich = tester.widget<RichText>(find.text(group, findRichText: true));
  TextStyle? found;
  rich.text.visitChildren((span) {
    if (span is TextSpan && span.text == text) {
      found = span.style;
      return false;
    }
    return true;
  });
  return found!;
}

void main() {
  testWidgets('가운데점 없이 기준량·kcal, 탄단지 묶음을 따로 놓는다', (tester) async {
    await _pump(tester, width: 360);

    expect(find.text('1공기(210g)'), findsOneWidget);
    expect(find.text('321 kcal'), findsOneWidget);
    for (final group in ['탄 70.6g', '단 6.7g', '지 1.1g']) {
      expect(find.text(group, findRichText: true), findsOneWidget);
    }
    expect(find.textContaining('·', findRichText: true), findsNothing);

    // 넓으면 한 줄씩: kcal 은 기준량 오른쪽, 탄단지는 한 줄에 나란히.
    final serving = tester.getRect(find.text('1공기(210g)'));
    final kcal = tester.getRect(find.text('321 kcal'));
    expect(kcal.left, closeTo(serving.right + AppSpacing.sm, 0.01));
    expect(kcal.top, serving.top);
    final carb = tester.getRect(find.text('탄 70.6g', findRichText: true));
    final fat = tester.getRect(find.text('지 1.1g', findRichText: true));
    expect(fat.top, carb.top);
  });

  testWidgets('숫자만 진한 색: kcal 은 진하고 기준량·탄단지 라벨은 회색. 굵기는 모두 700', (tester) async {
    await _pump(tester, width: 360);

    final serving = tester.widget<Text>(find.text('1공기(210g)'));
    expect(serving.style!.color, AppColors.textSecondary);
    final kcal = tester.widget<Text>(find.text('321 kcal'));
    expect(kcal.style!.color, AppColors.textPrimary);
    expect(kcal.style!.fontWeight, AppFontWeight.bold);
    expect(serving.style!.fontWeight, AppFontWeight.bold);
    expect(_spanStyle(tester, '탄 70.6g', '탄 ').fontWeight, isNull);
    expect(kcal.style!.fontSize, AppTextStyles.small.fontSize);

    expect(_spanStyle(tester, '탄 70.6g', '탄 ').color, AppColors.textSecondary);
    expect(_spanStyle(tester, '탄 70.6g', '70.6g').color, AppColors.textPrimary);
  });

  testWidgets('좁고 글자가 크면 묶음이 통째로 다음 줄로 내려가고 넘치지 않는다', (tester) async {
    await _pump(tester, width: 160, textScale: 2.0);

    expect(tester.takeException(), isNull);
    // 묶음 하나는 한 줄 높이 그대로다(묶음 안에서 끊기지 않는다).
    final carb = tester.getRect(find.text('탄 70.6g', findRichText: true));
    final fat = tester.getRect(find.text('지 1.1g', findRichText: true));
    expect(carb.height, closeTo(fat.height, 0.01));
    // 한 줄에 다 들어가지 않아 뒤 묶음이 아래 줄로 내려갔다.
    expect(fat.top, greaterThan(carb.top));
    final kcal = tester.getRect(find.text('321 kcal'));
    final serving = tester.getRect(find.text('1공기(210g)'));
    expect(kcal.top, greaterThan(serving.top));
  });
}
