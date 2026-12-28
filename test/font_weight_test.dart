import 'package:cal_cal_app/calendar_tab_screen.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/home_meal_list.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_summary_card.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drawn_text.dart';

/// 앱에서 400 굵기를 쓰지 않는다(2026-12-28 사용자 결정). 굵기를 지정하지 않은
/// 글자의 기본값과, 기기의 '굵은 텍스트'가 닿지 않는 글자 조각을 지킨다.

void main() {
  test('기본 글자 스타일은 가장 얇아도 medium 이다', () {
    final theme = AppTheme.light();
    final slots = theme.textTheme;
    for (final (name, style) in [
      ('caption', AppTextStyles.caption),
      ('small', AppTextStyles.small),
      ('body', AppTextStyles.body),
      ('테마 bodyLarge', slots.bodyLarge!),
      ('테마 bodyMedium', slots.bodyMedium!),
      ('테마 bodySmall', slots.bodySmall!),
      ('대화창 본문', theme.dialogTheme.contentTextStyle!),
      ('스낵바', theme.snackBarTheme.contentTextStyle!),
    ]) {
      expect(style.fontWeight, AppFontWeight.medium, reason: name);
    }
  });

  testWidgets('Flutter 기본 화면(오픈소스 라이선스)이 쓰는 테마 칸도 400 이 없다', (tester) async {
    // 지정하지 않은 굵기는 Theme.of 가 언어에 맞는 기본값을 합칠 때 채워진다.
    late TextTheme slots;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) {
            slots = Theme.of(context).textTheme;
            return const SizedBox();
          },
        ),
      ),
    );
    for (final (name, style) in [
      ('displayLarge', slots.displayLarge),
      ('displayMedium', slots.displayMedium),
      ('displaySmall', slots.displaySmall),
      ('headlineLarge', slots.headlineLarge),
      ('headlineMedium', slots.headlineMedium),
      ('headlineSmall', slots.headlineSmall),
      ('titleLarge', slots.titleLarge),
      ('titleMedium', slots.titleMedium),
      ('titleSmall', slots.titleSmall),
      ('labelLarge', slots.labelLarge),
      ('labelMedium', slots.labelMedium),
      ('labelSmall', slots.labelSmall),
    ]) {
      expect(
        style!.fontWeight!.value,
        greaterThanOrEqualTo(AppFontWeight.medium.value),
        reason: name,
      );
    }
  });

  testWidgets('굵기를 지정하지 않은 글자와 길게 누르면 뜨는 이름표도 medium 이다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              Text('스타일 없음'),
              Text('크기만', style: TextStyle(fontSize: AppFontSize.body)),
              Tooltip(message: '이름표', child: Text('버튼')),
            ],
          ),
        ),
      ),
    );
    await tester.longPress(find.text('버튼'));
    await tester.pump(const Duration(seconds: 1));
    expect(drawnText(tester), {
      '스타일 없음': AppFontWeight.medium,
      '크기만': AppFontWeight.medium,
      '버튼': AppFontWeight.medium,
      '이름표': AppFontWeight.medium,
    });
  });

  group('숫자와 단위처럼 한 줄 안에서 조각을 나눈 글자', () {
    final summary = MonthRecordSummary.of(
      DateTime(2026, 11),
      markKindFor: (d) => d.day <= 9 ? FlameMarkKind.big : FlameMarkKind.empty,
      today: DateTime(2026, 12, 14),
    );
    final screens = <String, (Widget, String)>{
      '음식 카드 탄단지': (
        const Scaffold(
          body: FoodMacroLine(
            carb: '70.6',
            protein: '6.7',
            fat: '1.1',
            style: AppTextStyles.small,
          ),
        ),
        '70.6g',
      ),
      '홈 식사 카드': (
        Scaffold(
          body: MealCard(
            meal: MealEntry(
              name: '아침',
              foods: const [
                FoodRecord(name: '김밥', carb: 60, protein: 10, fat: 8),
              ],
            ),
            onTap: () {},
          ),
        ),
        'kcal',
      ),
      '달 요약 카드': (
        Scaffold(
          body: RecordSummaryCard(
            summary: summary,
            average: MonthIntakeAverage.of(
              summary,
              intakeFor: (_) =>
                  const DayIntake(kcal: 1840, carb: 0, protein: 0, fat: 0),
            ),
            today: DateTime(2026, 12, 14),
          ),
        ),
        'kcal',
      ),
      '기록 탭': (
        CalendarTabScreen(
          selectedDate: ValueNotifier(DateTime(2026, 12, 14)),
          onDaySelected: (_) {},
          markKindFor: (_) => FlameMarkKind.empty,
          intakeKcalFor: (_) => 1820,
        ),
        'kcal',
      ),
      '음식 상세': (
        FoodDetailScreen(
          food: FoodItem.fromJson({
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
          }),
        ),
        'kcal',
      ),
    };

    for (final MapEntry(key: name, value: (screen, sample))
        in screens.entries) {
      testWidgets("$name: 400 이 없고, '굵은 텍스트'를 켜면 모두 굵어진다", (tester) async {
        Future<void> pump() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            MaterialApp(theme: AppTheme.light(), home: screen),
          );
          await tester.pump();
        }

        await pump();
        expect(drawnText(tester), contains(sample));
        expect(drawnThinnerThan(tester, AppFontWeight.medium), isEmpty);

        useBoldText(tester);
        await pump();
        expect(drawnText(tester), contains(sample));
        expect(drawnThinnerThan(tester, AppFontWeight.bold), isEmpty);
      });
    }
  });
}
