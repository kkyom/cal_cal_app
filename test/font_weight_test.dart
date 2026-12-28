import 'package:cal_cal_app/calendar_tab_screen.dart';
import 'package:cal_cal_app/flame_dashboard.dart';
import 'package:cal_cal_app/flame_dex.dart';
import 'package:cal_cal_app/flame_dex_screen.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/home_meal_list.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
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

  // 500 은 안 고른 항목과 안내에만 남는다. 새 글자가 걸리면 정보인지 보고 600 으로 쓴다.
  group('정보가 든 글자는 semibold 부터 쓴다', () {
    Future<void> pump(WidgetTester tester, Widget screen) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Material(child: screen),
        ),
      );
      await tester.pump();
    }

    Set<String> thin(WidgetTester tester) =>
        drawnThinnerThan(tester, AppFontWeight.semibold).keys.toSet();

    final today = DateTime(2026, 12, 11);

    testWidgets('홈 대시보드 카드와 주간 띠: 요일은 고른 날·오늘·나머지 순으로 굵다', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            WeekFlameStrip(
              days: [for (var d = 6; d <= 12; d++) DateTime(2026, 12, d)],
              today: today,
              selected: DateTime(2026, 12, 9),
              markFor: (_) => FlameMarkKind.empty,
              streak: 5,
              onDayTap: (_) {},
            ),
            FlameDashboardCard(
              headerLabel: '오늘 먹은 칼로리',
              state: FlameState.growing,
              bubbleText: '말풍선',
              intakeKcal: 1200,
              goalKcal: 2000,
              macros: const [
                MacroProgress(
                  label: '탄수화물',
                  grams: 150,
                  goalGrams: 250,
                  color: AppColors.macroCarbOnDark,
                ),
              ],
              onEditGoal: () {},
            ),
          ],
        ),
      );
      expect(
        drawnText(tester).keys,
        containsAll(['이번 주', '오늘 먹은 칼로리', '탄수화물', '150 / 250g']),
      );
      expect(thin(tester), isEmpty);
      expect(drawnText(tester)['이번 주'], AppFontWeight.bold);
      // 11일(금)은 오늘, 9일(수)은 고른 날이다.
      for (final day in '일월화수목금토'.split('')) {
        expect(
          drawnText(tester)[day],
          switch (day) {
            '수' => AppFontWeight.heavy,
            '금' => AppFontWeight.bold,
            _ => AppFontWeight.semibold,
          },
          reason: day,
        );
      }
    });

    testWidgets('홈 식사 카드', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            MealCard(
              meal: MealEntry(
                name: '아침',
                foods: const [
                  FoodRecord(name: '김밥', carb: 60, protein: 10, fat: 8),
                ],
              ),
              onTap: () {},
            ),
            MealCard(meal: MealEntry(name: '점심'), onTap: () {}),
          ],
        ),
      );
      expect(
        drawnText(tester).keys,
        containsAll(['김밥', 'kcal', '아직 기록이 없어요']),
      );
      expect(thin(tester), isEmpty);
    });

    final dex = flameDexSnapshotOf(
      progress: const {},
      recordedDays: 9,
      ledger: {
        FlameBadge.ofDays(7).id: (earnedOn: today, seen: true, told: true),
      },
    );

    testWidgets('기록 탭: 안 고른 날짜만 500', (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(
        tester,
        CalendarTabScreen(
          selectedDate: ValueNotifier(DateTime(2026, 11, 20)),
          onDaySelected: (_) {},
          markKindFor: (d) =>
              d.day <= 9 ? FlameMarkKind.big : FlameMarkKind.empty,
          intakeKcalFor: (_) => 1820,
          dayIntakeFor: (_) =>
              const DayIntake(kcal: 1820, carb: 0, protein: 0, fat: 0),
          isPro: true,
          dex: dex,
          onDexOpened: () {},
        ),
      );
      expect(
        drawnText(tester).keys,
        containsAll(['kcal', '달성', '기록한 날', '기록한 날 평균', '14개 중 1개']),
      );
      for (final title in ['11월 리포트', '내가 모은 불꽃이']) {
        expect(drawnText(tester)[title], AppFontWeight.bold, reason: title);
      }
      expect(thin(tester), {
        for (var d = 1; d <= 30; d++)
          if (d != 20) '$d',
      });
    });

    for (final (name, days, sample) in [
      ('빈 달', 0, '첫 기록을 남기면 여기에 모여요'),
      ('무료 3일', 3, '기록한 날 3일'),
    ]) {
      testWidgets('달 요약 카드 $name', (tester) async {
        final summary = MonthRecordSummary.of(
          DateTime(2026, 12),
          markKindFor: (d) =>
              d.day <= days ? FlameMarkKind.big : FlameMarkKind.empty,
          today: today,
        );
        await pump(
          tester,
          RecordSummaryCard(
            summary: summary,
            average: MonthIntakeAverage.of(
              summary,
              intakeFor: (_) =>
                  const DayIntake(kcal: 1840, carb: 0, protein: 0, fat: 0),
            ),
            today: today,
            locked: days > 0,
            onTap: () {},
          ),
        );
        expect(drawnText(tester).keys, contains(sample));
        expect(thin(tester), isEmpty);
      });
    }

    testWidgets('도감: 판 제목과 모은 이름은 700, 못 모은 이름은 600', (tester) async {
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, FlameDexScreen(dex: dex));
      expect(
        drawnText(tester).keys,
        containsAll(['14개 중 1개를 모았어요', '1/6', '0/2']),
      );
      expect(thin(tester), isEmpty);
      expect(drawnText(tester)['오늘의 불꽃이'], AppFontWeight.bold);
      expect(
        drawnText(tester)[FlameBadge.ofDays(7).name],
        AppFontWeight.bold,
      );
      expect(
        drawnText(tester)[FlameBadge.ofDays(30).name],
        AppFontWeight.semibold,
      );

    });

    // 뱃지를 누르면 뜨는 시트의 조건과 보조 줄.
    for (final (badge, sample, guide) in [
      (FlameBadge.ofDays(7), '2026년 12월 11일에 만났어요', <String>{}),
      (FlameBadge.ofDays(30), '21일 남았어요', <String>{}),
      (
        FlameBadge.all.firstWhere((b) => b.group == FlameBadgeGroup.secret),
        '만나면 조건을 알 수 있어요',
        {'만나면 조건을 알 수 있어요'},
      ),
    ]) {
      testWidgets('도감 뱃지 시트: $sample', (tester) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showFlameBadgeSheet(
                context,
                entry: dex.entries.firstWhere((e) => e.badge.id == badge.id),
                recordedDays: 9,
              ),
              child: const Text('열기'),
            ),
          ),
        );
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        expect(drawnText(tester).keys, contains(sample));
        expect(thin(tester), guide);
      });
    }

    for (final (count, sample) in [
      (1, FlameBadge.all.first.condition),
      (5, '외 2개'),
    ]) {
      testWidgets('새로 만난 불꽃이 $count개 시트', (tester) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showNewFlamesSheet(
                context,
                entries: dex.entries.take(count).toList(),
              ),
              child: const Text('열기'),
            ),
          ),
        );
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        expect(drawnText(tester).keys, contains(sample));
        expect(
          drawnText(tester)[dex.entries.first.badge.name],
          AppFontWeight.bold,
        );
        expect(thin(tester), isEmpty);
      });
    }
  });

  testWidgets('불꽃이 말풍선은 어느 화면이든 bold 다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              const FlameBubble(text: '홈 카드', tailCenterX: 40),
              const LightBubble('흰 면'),
              const LightBubble('리포트', large: true),
              const PaywallBubble('구독 화면'),
              Expanded(
                child: FittedBox(
                  child: RecordShareImage(
                    summary: MonthRecordSummary.of(
                      DateTime(2026, 11),
                      markKindFor: (_) => FlameMarkKind.big,
                      today: DateTime(2026, 12, 14),
                    ),
                    shape: RecordShareShape.story,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final drawn = drawnText(tester);
    for (final text in ['홈 카드', '흰 면', '리포트', '구독 화면', '11월도 잘 탔다!']) {
      expect(drawn[text], AppFontWeight.bold, reason: text);
    }
  });
}
