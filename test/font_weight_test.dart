import 'dart:convert';
import 'dart:io';

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/calendar_tab_screen.dart';
import 'package:cal_cal_app/direct_record_sheet.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_dashboard.dart';
import 'package:cal_cal_app/flame_dex.dart';
import 'package:cal_cal_app/flame_dex_screen.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_photo_analysis.dart';
import 'package:cal_cal_app/food_photo_analysis_screen.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/habit_reminder_sheet.dart';
import 'package:cal_cal_app/home_meal_list.dart';
import 'package:cal_cal_app/legal_document.dart';
import 'package:cal_cal_app/legal_document_screen.dart';
import 'package:cal_cal_app/login_sheet.dart';
import 'package:cal_cal_app/meal_picker_sheet.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/my_diet_card.dart';
import 'package:cal_cal_app/my_diet_category.dart';
import 'package:cal_cal_app/my_diet_category_form.dart';
import 'package:cal_cal_app/my_diet_category_sheets.dart';
import 'package:cal_cal_app/notice.dart';
import 'package:cal_cal_app/notice_screen.dart';
import 'package:cal_cal_app/notification_permission.dart';
import 'package:cal_cal_app/notification_settings_screen.dart';
import 'package:cal_cal_app/nutrition_label_ocr.dart';
import 'package:cal_cal_app/nutrition_label_scan_screen.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/onboarding_screen.dart';
import 'package:cal_cal_app/paywall_features.dart';
import 'package:cal_cal_app/paywall_launch_price.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/pro_access.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_summary_card.dart';
import 'package:cal_cal_app/scan_source_widgets.dart';
import 'package:cal_cal_app/search_feedback_sheet.dart';
import 'package:cal_cal_app/settings_screen.dart';
import 'package:cal_cal_app/subscription_service.dart';
import 'package:cal_cal_app/support_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/welcome_screen.dart';
import 'package:cal_cal_app/widget_guide_art.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'drawn_text.dart';

/// 글자 굵기 기준(2026-12-29 사용자 결정): 안내·설명·안 고른 항목 600, 정보·제목·
/// 고른 항목 700, 약관·공지 본문만 500. 굵기를 지정하지 않은 글자의 기본값과,
/// 기기의 '굵은 텍스트'가 닿지 않는 글자 조각도 지킨다.

/// 구독 화면에 넣는 가짜 결제. [products]가 비면 가격을 못 불러온 것이다.
class _Purchases implements SubscriptionPurchases {
  _Purchases(this.products, this.renewal);

  final Map<SubscriptionPlan, SubscriptionProduct> products;
  final SubscriptionRenewal? renewal;

  @override
  bool get isSupported => true;

  @override
  final ValueNotifier<PurchaseFlowState> flow = ValueNotifier(
    PurchaseFlowState.idle,
  );

  @override
  Future<Map<SubscriptionPlan, SubscriptionProduct>> loadProducts() async =>
      products;

  @override
  Future<SubscriptionRenewal?> loadRenewal() async => renewal;

  @override
  Future<PurchaseFlowState> buy(SubscriptionPlan plan) async => flow.value;

  @override
  Future<PurchaseFlowState> restore() async => flow.value;
}

void main() {
  test('기본 글자 스타일은 semibold, 목록 제목과 버튼은 bold 다', () {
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
      expect(style.fontWeight, AppFontWeight.semibold, reason: name);
    }
    for (final (name, style) in [
      ('bodyStrong', AppTextStyles.bodyStrong),
      ('button', AppTextStyles.button),
    ]) {
      expect(style.fontWeight, AppFontWeight.bold, reason: name);
    }
  });

  test('medium 을 직접 적는 곳은 약관·공지 본문과 리포트 PDF 제목뿐이다', () {
    final users = {
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.readAsStringSync().contains('AppFontWeight.medium'))
          file.uri.pathSegments.last,
    };
    expect(users, {
      'legal_document_screen.dart',
      'notice_screen.dart',
      // 굵기가 하나뿐인 주아로 쓰는 AppTextStyles.reportPdfTitle.
      'app_typography.dart',
    });
    final typography = File('lib/theme/app_typography.dart').readAsStringSync();
    expect('fontWeight: AppFontWeight.medium'.allMatches(typography).length, 1);
    expect(AppTextStyles.reportPdfTitle.fontWeight, AppFontWeight.medium);
  });

  test('iOS 위젯: 글자 스타일마다 굵기를 적고, 안내와 설명만 semibold 다', () {
    // 테스트로 그릴 수 없어 코드를 읽는다. `.footnote` 등은 굵기를 적지 않으면
    // 400 이다. `.title3` 만 적은 줄은 아이콘이다.
    final fonts = [
      for (final file in Directory('ios/CalCalWidget').listSync())
        if (file is File && file.path.endsWith('.swift'))
          for (final line in file.readAsLinesSync())
            if (line.contains('.font('))
              (file: file.uri.pathSegments.last, font: line.trim()),
    ];
    expect(fonts.where((f) => f.font.contains('.bold')), isNotEmpty);
    expect(
      fonts.where(
        (f) =>
            f.font != '.font(.title3)' &&
            !RegExp(r'weight[(:] ?\.(bold|semibold)\b').hasMatch(f.font),
      ),
      isEmpty,
    );
    // 사진 위젯 설명과 로그인 전 안내.
    expect(
      [
        for (final f in fonts)
          if (f.font.contains('.semibold')) f.file,
      ],
      unorderedEquals(['PhotoLogWidget.swift', 'WidgetParts.swift']),
    );
  });

  testWidgets('Flutter 기본 화면(오픈소스 라이선스)이 쓰는 테마 칸도 600 부터다', (tester) async {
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
        greaterThanOrEqualTo(AppFontWeight.semibold.value),
        reason: name,
      );
    }
  });

  testWidgets('굵기를 지정하지 않은 글자와 길게 누르면 뜨는 이름표도 semibold 다', (tester) async {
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
      '스타일 없음': AppFontWeight.semibold,
      '크기만': AppFontWeight.semibold,
      '버튼': AppFontWeight.semibold,
      '이름표': AppFontWeight.semibold,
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
      testWidgets("$name: 600 부터 쓰고, '굵은 텍스트'를 켜면 모두 굵어진다", (tester) async {
        Future<void> pump() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            MaterialApp(theme: AppTheme.light(), home: screen),
          );
          await tester.pump();
        }

        await pump();
        expect(drawnText(tester), contains(sample));
        expect(drawnThinnerThan(tester, AppFontWeight.semibold), isEmpty);

        useBoldText(tester);
        await pump();
        expect(drawnText(tester), contains(sample));
        expect(drawnThinnerThan(tester, AppFontWeight.bold), isEmpty);
      });
    }
  });

  // 700 보다 얇은 글자는 안 고른 항목과 안내뿐이다. 새 글자가 걸리면 정보인지 보고
  // 700 으로 쓴다.
  group('정보가 든 글자는 bold 부터 쓴다', () {
    Future<void> pump(WidgetTester tester, Widget screen) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Material(child: screen),
        ),
      );
      await tester.pump();
    }

    /// 700 보다 얇은 글자. 600 보다 얇은 글자는 약관·공지 본문([body])뿐이다.
    Set<String> thin(WidgetTester tester, {Set<String> body = const {}}) {
      expect(
        drawnThinnerThan(tester, AppFontWeight.semibold).keys.toSet(),
        body,
        reason: '600 보다 얇은 글자',
      );
      return drawnThinnerThan(tester, AppFontWeight.bold).keys.toSet();
    }

    void tallView(WidgetTester tester) {
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<void> openSheet(
      WidgetTester tester,
      void Function(BuildContext context) open,
    ) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => open(context),
            child: const Text('열기'),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    final today = DateTime(2026, 12, 11);

    testWidgets('홈 대시보드 카드와 주간 띠: 안 고른 요일만 600', (tester) async {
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
        containsAll([
          '이번 주',
          '오늘 먹은 칼로리',
          '탄수화물',
          '150 / 250g',
          '수',
          '금',
        ]),
      );
      // 11일(금)은 오늘, 9일(수)은 고른 날이다.
      expect(thin(tester), {'일', '월', '화', '목', '토'});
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

    testWidgets('기록 탭: 안 고른 날짜만 600', (tester) async {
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
        containsAll([
          'kcal',
          '달성',
          '기록한 날',
          '기록한 날 평균',
          '14개 중 1개',
          '11월 리포트',
          '내가 모은 불꽃이',
        ]),
      );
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

    testWidgets('도감: 못 모은 이름만 600', (tester) async {
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, FlameDexScreen(dex: dex));
      expect(
        drawnText(tester).keys,
        containsAll([
          '14개 중 1개를 모았어요',
          '1/6',
          '0/2',
          '오늘의 불꽃이',
          FlameBadge.ofDays(7).name,
        ]),
      );
      expect(thin(tester), {
        for (final e in dex.entries)
          if (!e.earned)
            e.badge.group == FlameBadgeGroup.secret ? '???' : e.badge.name,
      });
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
        await openSheet(
          tester,
          (context) => showFlameBadgeSheet(
            context,
            entry: dex.entries.firstWhere((e) => e.badge.id == badge.id),
            recordedDays: 9,
          ),
        );
        expect(drawnText(tester).keys, contains(sample));
        expect(thin(tester), guide);
      });
    }

    testWidgets('식사 고르기 시트: 날짜와 kcal 까지 모두 700', (tester) async {
      await openSheet(
        tester,
        (context) => showMealPickerSheet(
          context,
          date: DateTime(2026, 12, 1),
          meals: [
            MealEntry(
              name: '아침',
              foods: const [
                FoodRecord(name: '김밥', carb: 60, protein: 10, fat: 8),
              ],
            ),
            MealEntry(name: '점심'),
          ],
        ),
      );
      expect(
        drawnText(tester).keys,
        containsAll(['12월 1일(화)에 기록돼요', '352 kcal', '- kcal']),
      );
      expect(thin(tester), isEmpty);
    });

    testWidgets('알림 시트와 시간 고르기 창: 안 고른 요일과 오전·오후만 600', (tester) async {
      tallView(tester);
      await openSheet(
        tester,
        (context) => showHabitReminderSheet(
          context,
          initial: const HabitReminder(
            id: 1,
            name: '영양제 먹기',
            hour: 9,
            minute: 0,
            weekdays: [1, 2, 3],
            enabled: true,
          ),
        ),
      );
      expect(drawnText(tester).keys, containsAll(['매일 받을래요', '월', '오전 9:00']));
      expect(thin(tester), {'목', '금', '토', '일'});

      await tester.tap(find.text('오전 9:00'));
      await tester.pumpAndSettle();
      expect(drawnText(tester).keys, containsAll(['오전', '시', '분']));
      expect(thin(tester), {'목', '금', '토', '일', '오후'});
    });

    for (final (count, sample) in [
      (1, FlameBadge.all.first.condition),
      (5, '외 2개'),
    ]) {
      testWidgets('새로 만난 불꽃이 $count개 시트', (tester) async {
        await openSheet(
          tester,
          (context) => showNewFlamesSheet(
            context,
            entries: dex.entries.take(count).toList(),
          ),
        );
        expect(
          drawnText(tester).keys,
          containsAll([sample, dex.entries.first.badge.name]),
        );
        expect(thin(tester), isEmpty);
      });
    }

    // 설정·알림·공지·온보딩·목표 수정. 화면마다 600 으로 남는 안내를 적는다.
    testWidgets('설정: 줄 제목·값·상태는 700, 안내와 계정 글자 버튼은 600', (tester) async {
      tallView(tester);
      AuthService.debugIsGuest = true;
      debugPaywallAvailableOverride = true;
      debugProOverride.value = true;
      FirestoreService.debugReset();
      addTearDown(() {
        AuthService.debugIsGuest = null;
        debugPaywallAvailableOverride = null;
        debugProOverride.value = false;
        FirestoreService.debugReset();
      });
      await pump(tester, const SettingsScreen());
      expect(
        drawnText(tester).keys,
        containsAll([
          '사진 무제한 · 리포트 · 꾸미기',
          notificationSummary(
            dailyReminderEnabled: FirestoreService.loadDailyReminderEnabled(),
            habitReminders: const [],
          ),
          '알림',
          '내 구독',
          '앱 정보',
          '구독 중',
          '켬',
        ]),
      );
      expect(thin(tester), {'로그인하면 지금 기록이 그대로 유지돼요', '기록 삭제'});
    });

    testWidgets('문의: 줄 제목은 700, 설명은 600', (tester) async {
      await pump(tester, const SupportScreen());
      expect(drawnText(tester).keys, contains('문의하기'));
      expect(thin(tester), {
        '기능 제안, 사용 중 궁금한 점',
        '검색이 안 되거나 값이 이상할 때',
        '메일 앱이 열리면서 앱 버전·기기 정보·사용자 식별자가 본문에 자동으로 채워져요. 문제를 빠르게 확인하는 데만 쓰이며, 원하지 않으면 지우고 보내도 돼요.',
      });
    });

    for (final (name, reminders, sample) in [
      ('알림이 없을 때', const <HabitReminder>[], '아직 만든 알림이 없어요'),
      (
        '알림이 있을 때',
        const [
          HabitReminder(
            id: 1,
            name: '영양제 먹기',
            hour: 9,
            minute: 0,
            weekdays: [1, 2, 3],
            enabled: true,
          ),
        ],
        '월, 화, 수 오전 9:00',
      ),
    ]) {
      testWidgets('알림 설정: $name 설명만 600', (tester) async {
        tallView(tester);
        NotificationPermission.debugState = NotificationPermissionState.denied;
        FirestoreService.debugReset(
          userDoc: {
            'habitReminders': [for (final r in reminders) r.toMap()],
          },
        );
        addTearDown(() {
          NotificationPermission.debugState = null;
          FirestoreService.debugReset();
        });
        await pump(tester, const NotificationSettingsScreen());
        expect(drawnText(tester).keys, contains(sample));
        expect(thin(tester), {
          '점심과 저녁에 기록이 없으면 알려드려요',
          '알림을 받으려면 기기 설정에서 허용해주세요',
        });
      });
    }

    testWidgets('공지: 본문만 500', (tester) async {
      await pump(
        tester,
        NoticePost(
          notice: Notice(
            id: 'n',
            title: '이용약관이 바뀌어요',
            body: '새 약관이 적용돼요.',
            publishedAt: DateTime(2026, 12, 19),
          ),
          isNew: true,
          expanded: false,
          onToggle: () {},
          onOpenLink: (_) {},
        ),
      );
      expect(
        drawnText(tester).keys,
        containsAll(['2026.12.19', '이용약관이 바뀌어요']),
      );
      const body = {'새 약관이 적용돼요.'};
      expect(thin(tester, body: body), body);
    });

    for (final (name, load, sample) in [
      ('빈 상태', () async => const <Notice>[], '아직 공지가 없어요'),
      (
        '오류',
        () => Future<List<Notice>>.error(Exception('없음')),
        '공지를 불러오지 못했어요',
      ),
    ]) {
      testWidgets('공지: $name', (tester) async {
        await pump(
          tester,
          NoticeScreen(
            load: load,
            lastSeenAt: () async => null,
            markSeen: (_) async {},
          ),
        );
        await tester.pumpAndSettle();
        expect(drawnText(tester).keys, contains(sample));
        expect(thin(tester), isEmpty);
      });
    }

    testWidgets('약관: 읽지 못했다는 글은 700', (tester) async {
      await pump(
        tester,
        LegalDocumentScreen(
          document: LegalDocument.terms,
          load: (_) async => throw Exception('없음'),
        ),
      );
      await tester.pump();
      expect(drawnText(tester).keys, contains('문서를 불러오지 못했어요'));
      expect(thin(tester), isEmpty);
    });

    testWidgets('약관: 본문과 표의 이름은 500, 표의 첫 칸 값은 600', (tester) async {
      tallView(tester);
      await pump(
        tester,
        LegalDocumentScreen(
          document: LegalDocument.terms,
          load: (_) async =>
              '## 제1조 (목적)\n\n'
              '이 약관은 **회사**와 이용자의 권리를 정해요.\n\n'
              '1. 첫째 항목\n\n'
              '| 제공받는 자 | 목적 | 기간 |\n|---|---|---|\n'
              '| 구글 | 음식 분석 | 1년 |\n',
        ),
      );
      await tester.pump();
      expect(
        drawnText(tester).keys,
        containsAll(['제1조 (목적)', '회사', '구글']),
      );
      const body = {
        '이 약관은',
        '와 이용자의 권리를 정해요.',
        '1.',
        '첫째 항목',
        '제공받는 자',
        '목적',
        '기간',
        '음식 분석',
        '1년',
      };
      expect(thin(tester, body: body), {...body, '구글'});
    });

    testWidgets('닉네임 수정: 쓸 수 있다는 결과는 700', (tester) async {
      await pump(
        tester,
        NicknameEditDialog(
          initialNickname: '불꽃',
          checkAvailable: (_) async => true,
        ),
      );
      await tester.enterText(find.byType(EditableText), '새 불꽃');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(drawnText(tester).keys, contains('사용할 수 있는 닉네임이에요'));
      expect(thin(tester), isEmpty);
    });

    testWidgets('웰컴: 시작하지 못했다는 오류는 700', (tester) async {
      tallView(tester);
      // 테스트에는 Firebase 가 없어 게스트 시작이 바로 실패한다.
      await pump(tester, const WelcomeScreen());
      await tester.pumpAndSettle();
      await tester.tap(find.text('로그인 없이 사용하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(keepAll('동의하고 계속하기')));
      await tester.pumpAndSettle();
      expect(
        drawnText(tester).keys,
        contains('시작하지 못했어요. 네트워크 상태를 확인하고 다시 시도해주세요.'),
      );
      expect(thin(tester), {'불꽃이가 지켜보는 식단 기록'});
    });

    testWidgets('로그인 시트: 로그인하지 못했다는 오류는 700', (tester) async {
      tallView(tester);
      await openSheet(tester, showLoginSheet);
      // 테스트에는 로그인 플러그인이 없어 바로 실패한다.
      await tester.tap(find.byType(SocialLoginButton).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(keepAll('동의하고 계속하기')));
      await tester.pumpAndSettle();
      expect(
        drawnText(tester).keys,
        contains('로그인하지 못했어요. 다시 시도해주세요.'),
      );
      expect(thin(tester), {'쓰던 계정이면 기록을 그대로 불러와요'});
    });

    testWidgets('목표 수정', (tester) async {
      for (final (autoGoals, tag) in [(true, '자동 계산'), (false, '직접 입력')]) {
        tallView(tester);
        await pump(
          tester,
          GoalEditScreen(
            key: UniqueKey(),
            initial: const GoalData(carb: 250, protein: 136, fat: 60),
            showGoalDate: true,
            goalDate: DateTime.now().add(const Duration(days: 70)),
            autoGoals: autoGoals,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          drawnText(tester).keys,
          containsAll([tag, 'g', '하루 목표', '70일 뒤', '544 kcal']),
        );
        expect(thin(tester), isEmpty);
      }
    });

    testWidgets('온보딩: 단위와 이름은 700, 안내는 600', (tester) async {
      tallView(tester);
      await pump(tester, const OnboardingScreen());
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
      }

      Future<void> type(String label, String value) => tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, label),
          matching: find.byType(TextField),
        ),
        value,
      );

      await tap('다이어트');
      await tap('보통');
      expect(drawnText(tester).keys, containsAll(['세', 'cm', 'kg']));
      expect(thin(tester), {'성별, 나이, 키와 현재·목표 체중을 입력해주세요'});

      await tap('여성');
      await type('나이', '30');
      await type('키', '165');
      await type('현재 체중', '70');
      await type('목표 체중', '60');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tap('다음');
      expect(drawnText(tester).keys, contains('일일 목표 칼로리'));
      expect(thin(tester), {
        '일주일에 0.3kg 감량을 기준으로 잡았어요',
        '단백질은 체중 1kg당 2.2g을 넘지 않도록 조정했고, '
            '남은 칼로리는 탄수화물과 지방에 비율대로 나눴어요',
        '본 앱의 목표 칼로리 정보는 일반적인 참고용이며 의료 조언이 아닙니다.',
      });
    });

    // 검색·음식 상세·사진 인식·직접 기록·마이 식단.

    /// 입력칸에 친 글자의 굵기([drawnText]는 입력칸을 보지 않는다).
    FontWeight? typed(WidgetTester tester) =>
        tester.widget<EditableText>(find.byType(EditableText).first)
            .style
            .fontWeight;

    /// 검색창에 쓰고 디바운스와 검색이 끝날 때까지 흘린다.
    Future<void> typeQuery(WidgetTester tester, String query) async {
      await tester.enterText(find.byType(EditableText).first, query);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump();
    }

    FoodItem food({
      String brand = '',
      String badge = '',
      bool isPhoto = false,
      bool isBasis = false,
    }) {
      final item = FoodItem.fromApiRow({
        'FOOD_NM_KR': '바나나 우유',
        'BRAND_DISPLAY': brand,
        'RECORD_BADGE': badge,
        'AMT_NUM1': '77',
        'AMT_NUM6': '20',
      }, '바나나 우유');
      return FoodItem.fromJson({
        ...item.toJson(),
        'isFromPhoto': isPhoto,
        'isBasisAmount': isBasis,
        'recordBadge': badge,
      });
    }

    const photoGuide = '음식을 누르면 양을 바꾸고, 왼쪽으로 밀면 빠져요.';

    testWidgets('음식 검색: 친 검색어와 결과 카드는 700, 자리표시와 안내는 600', (tester) async {
      final found = FoodItem.fromApiRow({
        'FOOD_NM_KR': '바나나 우유',
        'BRAND_DISPLAY': '빙그레',
        'RECORD_BADGE': '많이 기록한 음식',
        'AMT_NUM1': '77',
        'AMT_NUM6': '20',
      }, '바나나 우유');
      await pump(
        tester,
        FoodSearchScreen(
          mealName: '아침',
          initialFoods: const [],
          search: (q) async => switch (q) {
            '바나나' => (items: [found], error: null),
            '없음' => (items: const <FoodItem>[], error: null),
            _ => (items: const <FoodItem>[], error: '검색하지 못했어요'),
          },
        ),
      );
      const hint = '음식명을 검색하세요';
      expect(thin(tester), {hint, '찾고 있는 음식명을 검색해보세요'});

      await typeQuery(tester, '바나나');
      expect(typed(tester), AppFontWeight.bold);
      expect(
        drawnText(tester).keys,
        containsAll(['빙그레', '많이 기록한 음식', '100g', '77 kcal', '탄', '20g']),
      );
      expect(thin(tester).difference({hint}), isEmpty);

      await typeQuery(tester, '없음');
      expect(drawnText(tester).keys, contains('검색 결과가 없어요'));
      expect(thin(tester).difference({hint}), {'영양 정보를 알면 직접 기록할 수 있어요'});

      await typeQuery(tester, '실패');
      expect(drawnText(tester).keys, contains('검색하지 못했어요'));
      expect(thin(tester).difference({hint}), isEmpty);
    });

    testWidgets('음식 검색: 담은 음식의 탄단지 비율과 카드', (tester) async {
      tallView(tester);
      await pump(
        tester,
        const FoodSearchScreen(
          mealName: '아침',
          initialFoods: [FoodRecord(name: '밥', carb: 65, protein: 5, fat: 1)],
        ),
      );
      expect(drawnText(tester).keys, containsAll(['탄수화물', '90%', '65g']));
      expect(thin(tester), {'음식명을 검색하세요'});
    });

    testWidgets('검색 의견 시트: 글자 수와 적은 글은 700, 안내와 안 고른 유형은 600', (
      tester,
    ) async {
      tallView(tester);
      await openSheet(
        tester,
        (context) => showSearchFeedbackSheet(
          context,
          shownResultCount: 2,
          initialCategory: '이름이 이상해요',
          onSend: (_, _) async => true,
        ),
      );
      const hint = '찾던 음식이나 틀린 값을 적어주세요';
      expect(thin(tester), contains(hint));
      await tester.enterText(find.byType(EditableText), '곤약젤리');
      await tester.pumpAndSettle();
      expect(typed(tester), AppFontWeight.bold);
      expect(drawnText(tester).keys, containsAll(['4/500', '이름이 이상해요']));
      expect(thin(tester).difference({hint}), {
        '어떤 점이 이상한지 알려주시면 검색을 고칠 때 참고할게요.',
        '검색어와 보인 결과 2개를 함께 보내요',
        '찾는 음식이 없어요',
        '브랜드, 제조사가 이상해요',
        '영양성분이 틀린 것 같아요',
        '그 밖의 문제',
      });
    });

    for (final (name, basis, sample) in [
      ('개수로 세는 음식', false, '개(100g)'),
      ('기준량만 아는 음식', true, '100g 기준'),
    ]) {
      testWidgets('음식 상세: $name', (tester) async {
        tallView(tester);
        await pump(tester, FoodDetailScreen(food: food(isBasis: basis)));
        expect(
          drawnText(tester).keys,
          containsAll({sample, '100g 기준', '탄수화물', '식이섬유', 'g', 'kcal'}),
        );
        expect(thin(tester), isEmpty);
      });
    }

    /// 1x1 투명 PNG. 화면이 닫힐 때 사진을 지우므로 매번 새로 만든다.
    XFile newPhoto() {
      final dir = Directory.systemTemp.createTempSync('font_weight');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final file = File('${dir.path}/photo.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQAB'
            'DQottAAAAABJRU5ErkJggg==',
          ),
        );
      return XFile(file.path);
    }

    const quota = NutritionScanQuotaStatus(isSubscribed: false, remaining: 3);

    testWidgets('음식 분석: 안 고른 식사와 안내만 600', (tester) async {
      tallView(tester);
      await pump(
        tester,
        FoodPhotoAnalysisScreen(
          initialSource: ImageSource.camera,
          meals: [
            for (final (id, name) in [
              ('breakfast', '아침'),
              ('lunch', '점심'),
              ('dinner', '저녁'),
            ])
              MealEntry(id: id, name: name, isFixed: true),
          ],
          pickImage: (_) async => newPhoto(),
          analyze: (_) async => FoodPhotoAnalysis(
            isFood: true,
            foods: const [
              FoodPhotoItem(
                name: '김치찌개',
                portion: '1인분',
                grams: 400,
                kcal: 316,
                carb: 12,
                protein: 22,
                fat: 20,
              ),
            ],
          ),
          now: () => DateTime(2026, 12, 14, 12),
          quotaStream: () => Stream.value(quota),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(
        drawnText(tester).keys,
        containsAll([
          '오늘 남은 횟수',
          'kcal',
          '316 kcal',
          '탄수화물',
          'g',
          '1인분(400g)',
          '점심',
        ]),
      );
      expect(thin(tester), {'아침', '저녁', photoGuide});
      // 동작 이름과 kcal 은 굵기가 같아 색으로 가른다.
      final button = find.widgetWithText(FilledButton, '점심에 기록하기');
      final kcal = tester.widget<Text>(
        find.descendant(of: button, matching: find.text('316 kcal')),
      );
      expect(kcal.style?.color, AppColors.textOnDarkMuted);
    });

    testWidgets('분석 중: 지금 하는 일은 700, 걸리는 시간은 600', (tester) async {
      await pump(
        tester,
        const ScanAnalyzingFlame(
          lines: ScanAnalyzingFlame.labelLines,
          step: AppMotion.scanCopyStepLabel,
        ),
      );
      expect(
        drawnText(tester).keys,
        contains(ScanAnalyzingFlame.labelLines.first),
      );
      expect(thin(tester), {ScanAnalyzingFlame.hint});
      await tester.pumpWidget(const SizedBox());
    });

    const basis = NutritionBasis(label: '100g', amount: 100, unit: 'g');
    const total = NutritionBasis(label: '총 내용량', amount: 400, unit: 'g');
    for (final (name, reading, sample, guide) in [
      (
        '총 내용량과 기준',
        const NutritionLabelReading(
          kcal: 82,
          carb: 4,
          protein: 9,
          fat: 3,
          isPerHundred: true,
          nutrientBasis: basis,
          totalContent: total,
        ),
        '총 내용량 400g',
        {'아래 수치는', '이에요'},
      ),
      (
        '총 내용량을 못 읽음',
        const NutritionLabelReading(
          kcal: 82,
          carb: 4,
          protein: 9,
          fat: 3,
          isPerHundred: true,
          nutrientBasis: basis,
        ),
        '총 내용량은 인식되지 않았어요',
        {'아래 수치는', '이에요'},
      ),
      (
        '총 내용량이 곧 기준',
        const NutritionLabelReading(
          kcal: 82,
          carb: 4,
          protein: 9,
          fat: 3,
          totalContent: total,
        ),
        '총 내용량',
        <String>{},
      ),
    ]) {
      testWidgets('영양성분표 $name: 안내 문장만 600', (tester) async {
        tallView(tester);
        await pump(
          tester,
          NutritionLabelScanScreen(
            pickImage: (_) async => newPhoto(),
            recognize: (_) async => reading,
            quotaStream: () => Stream.value(quota),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        await tester.pump();
        expect(drawnText(tester).keys, containsAll([sample, '오늘 남은 횟수']));
        expect(thin(tester), guide);
      });
    }

    testWidgets('직접 기록 시트: 스위치 이름과 오류까지 모두 700', (tester) async {
      tallView(tester);
      await pump(tester, const DirectRecordSheet(offerMyDietSave: true));
      await tester.tap(find.text('기록에 추가하기'));
      await tester.pumpAndSettle();
      expect(
        drawnText(tester).keys,
        containsAll(['마이 식단에도 저장', '음식명을 입력해주세요']),
      );
      expect(thin(tester), isEmpty);
    });

    testWidgets('마이 식단 카드와 꼬리표', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            for (final (id, item, source) in [
              ('1', food(brand: '빙그레'), MyDietSource.search),
              ('2', food(isPhoto: true), MyDietSource.search),
              ('3', food(), MyDietSource.manual),
            ])
              MyDietCard(
                item: MyDietItem(id: id, food: item, source: source),
                onTap: () {},
                onMenu: null,
              ),
          ],
        ),
      );
      expect(
        drawnText(tester).keys,
        containsAll(['빙그레', '직접 입력', '사진 분석', '77 kcal', '20g']),
      );
      expect(thin(tester), isEmpty);
    });

    testWidgets('마이 식단에 추가: 검색 결과가 없다는 글은 700', (tester) async {
      await pump(
        tester,
        MyDietSearchScreen(
          search: (_) async => (items: const <FoodItem>[], error: null),
        ),
      );
      await typeQuery(tester, '없음');
      expect(drawnText(tester).keys, contains("'없음' 검색 결과가 없어요"));
      expect(thin(tester).difference({'음식명을 검색하세요'}), isEmpty);
    });

    testWidgets('마이 식단 카테고리: 오류는 700, 고르라는 안내는 600', (tester) async {
      tallView(tester);
      final item = MyDietItem(id: 'a', food: food());
      FirestoreService.debugReset(
        myDietDoc: {
          'items': [item.toMap()],
        },
        myDietCategoriesDoc: {
          'categories': [
            const MyDietCategory(id: 'c', name: '간식', itemIds: ['a']).toMap(),
          ],
        },
      );
      addTearDown(FirestoreService.debugReset);
      await openSheet(tester, showMyDietCategoryForm);
      await tester.enterText(find.byType(EditableText), '간식');
      await tester.pump();
      await tester.tap(find.text('만들기'));
      await tester.pumpAndSettle();
      expect(drawnText(tester).keys, contains('같은 이름의 카테고리가 이미 있어요'));
      expect(thin(tester), isEmpty);

      await tester.pumpWidget(const SizedBox());
      await openSheet(
        tester,
        (context) => showMyDietItemCategorySheet(context, item),
      );
      expect(drawnText(tester).keys, contains('간식'));
      expect(thin(tester), {'바나나 우유를 담을 카테고리를 골라요'});
    });

    /// 구독 화면을 끝까지 한 번에 그려지는 긴 화면에 띄운다.
    Future<void> openPaywallScreen(
      WidgetTester tester, {
      bool guest = false,
      bool subscribed = false,
      bool priced = true,
      SubscriptionRenewal? renewal,
    }) async {
      tester.view.physicalSize = const Size(400, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugPaywallNow = () => DateTime(2027, 1, 10);
      addTearDown(() => debugPaywallNow = null);
      SubscriptionProduct product(SubscriptionPlan plan, int won) =>
          SubscriptionProduct(
            plan: plan,
            priceLabel: '₩$won',
            rawPrice: won.toDouble(),
            currencyCode: 'KRW',
            currencySymbol: '₩',
          );
      await pump(
        tester,
        PaywallScreen(
          from: PaywallFrom.settings,
          purchases: _Purchases({
            if (priced)
              for (final (plan, won) in [
                (SubscriptionPlan.sixMonths, 11900),
                (SubscriptionPlan.monthly, 2900),
              ])
                plan: product(plan, won),
          }, renewal),
          isGuest: () => guest,
          isSubscribed: () => subscribed,
          winterDecor: () async => false,
          launchPrice: () async => PaywallLaunchPrice.tryParse(
            '{"last_day": "2027-01-31", "six_months": 14900, "monthly": 3900}',
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// 구독 화면에서 600 으로 두는 글자: 혜택 설명, 부제, 자동 갱신 고지와 글머리표,
    /// 예시 공유 이미지의 소개말.
    Set<String> paywallNotes() => {
      for (final b in PaywallBenefit.values) paywallBenefitCopy(b).description,
      kPaywallReportSubtitle,
      kPaywallShareSubtitle,
      ...paywallRenewalNoticeItems,
      '·',
      appTagline,
    };

    testWidgets('구독 화면: 값·날짜·버튼은 700, 설명과 고지는 600', (tester) async {
      await openPaywallScreen(tester);
      expect(
        drawnText(tester).keys,
        containsAll([
          '이미 구독했어요',
          '월 1,983원',
          '매달 결제',
          '2월부터 14,900원',
          '6개월마다 11,900원 · 언제든 해지할 수 있어요',
          '이용약관',
          '개인정보 처리방침',
          '단백질이 목표보다 하루 28g 모자라요',
          '주말 3일 가운데 2일을 넘었어요',
          'kcal',
          '6번',
        ]),
      );
      expect(thin(tester), {
        ...paywallNotes(),
        // 출시 가격 안내가 보이는 동안 고지에 더하는 문장.
        '1월 31일까지 구독하면 구독을 유지하는 동안 지금 가격으로 갱신돼요. '
            '구독이 끝나고 60일이 지나 다시 구독하면 그때의 가격이 적용돼요.',
      });
    });

    testWidgets('구독 화면: 게스트의 로그인 안내는 600', (tester) async {
      await openPaywallScreen(tester, guest: true);
      expect(
        drawnText(tester)['구독은 로그인한 계정에 연결돼요'],
        AppFontWeight.semibold,
      );
    });

    // 쓰는 상품, 자동 갱신 여부, 예약한 상품, 누를 상품, 버튼 위 줄의 앞부분.
    for (final (productId, renews, next, pick, line) in [
      (kProMonthlyProductId, true, null, null, '2월 15일에 갱신 예정'),
      (kProMonthlyProductId, false, null, null, '2월 15일까지 이용할'),
      (kProMonthlyProductId, true, null, '6개월', '오늘 11,900원이 결제되고'),
      (kProSixMonthsProductId, true, null, '1개월', '2월 15일부터 1개월'),
      (
        kProSixMonthsProductId,
        true,
        SubscriptionPlan.monthly,
        '1개월',
        '2월 15일부터 1개월',
      ),
    ]) {
      final state = next == null ? '' : ', 바꾸기 예약함';
      testWidgets('구독 화면: 구독 중인 게스트에게도 "$line" 줄은 700$state', (tester) async {
        FirestoreService.debugReset(subscriptionDoc: {'productId': productId});
        addTearDown(FirestoreService.debugReset);
        await openPaywallScreen(
          tester,
          guest: true,
          subscribed: true,
          renewal: SubscriptionRenewal(
            willAutoRenew: renews,
            nextPlan: next,
            periodEnd: DateTime(2099, 2, 15),
          ),
        );
        if (pick != null) {
          await tester.tap(find.text(pick));
          await tester.pumpAndSettle();
        }
        final summary = drawnText(
          tester,
        ).entries.singleWhere((e) => e.key.startsWith(line));
        expect(summary.value, AppFontWeight.bold);
      });
    }

    testWidgets('구독 화면: 가격을 못 불러오면 연결 안내만 600', (tester) async {
      await openPaywallScreen(tester, priced: false);
      expect(drawnText(tester).keys, contains('가격을 불러오지 못했어요'));
      expect(thin(tester), {
        ...paywallNotes(),
        '인터넷 연결을 확인하고 다시 시도해주세요',
      });
    });
  });

  testWidgets('위젯 안내 그림: 사진 위젯 설명과 안 고른 메뉴만 600', (tester) async {
    const menu = {'사용자화', '배경화면 편집', '페이지 편집'};
    for (final (scene, notes) in [
      (WidgetGuideScene.widgets, {'찍으면 바로', '칼로리를 계산해요'}),
      (WidgetGuideScene.brushMenu, menu),
      (WidgetGuideScene.editMenu, menu),
      (WidgetGuideScene.plusButton, <String>{}),
      (WidgetGuideScene.gallery, <String>{}),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Material(child: Center(child: WidgetGuideArt(scene))),
        ),
      );
      expect(drawnText(tester), isNotEmpty, reason: '$scene');
      expect(
        drawnThinnerThan(tester, AppFontWeight.semibold),
        isEmpty,
        reason: '$scene',
      );
      expect(
        drawnThinnerThan(tester, AppFontWeight.bold).keys.toSet(),
        notes,
        reason: '$scene',
      );
    }
  });

  testWidgets('설정 줄 부제: 설명은 600, 지금 상태면 700', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              SettingsRow(icon: Icons.info, title: '줄', subtitle: '설명'),
              SettingsRow(
                icon: Icons.info,
                title: '다른 줄',
                subtitle: '상태',
                infoSubtitle: true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(drawnText(tester), {
      '줄': AppFontWeight.bold,
      '설명': AppFontWeight.semibold,
      '다른 줄': AppFontWeight.bold,
      '상태': AppFontWeight.bold,
    });
  });

  testWidgets('버튼·추가 칸·토스트는 700, 안 고른 요일 칸은 600', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(onPressed: () {}, child: const Text('저장')),
                OutlinedButton(onPressed: () {}, child: const Text('다시')),
                TextButton(
                  onPressed: () => showAppToast(context, '저장했어요'),
                  child: const Text('토스트'),
                ),
                DashedAddSlot(label: '간식 추가', onPressed: () {}),
                WeekdayPicker(selected: const {1}, onChanged: (_) {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('토스트'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      drawnText(tester).keys,
      containsAll(['저장', '다시', '토스트', '간식 추가', '저장했어요', '월']),
    );
    expect(drawnThinnerThan(tester, AppFontWeight.semibold), isEmpty);
    expect(drawnThinnerThan(tester, AppFontWeight.bold).keys.toSet(), {
      '화',
      '수',
      '목',
      '금',
      '토',
      '일',
    });
  });

  testWidgets('공유 이미지: 앱 이름 뒤 소개말만 600, 나머지는 700 부터', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: FittedBox(
            child: RecordShareImage(
              summary: MonthRecordSummary.of(
                DateTime(2026, 11),
                markKindFor: (d) =>
                    d.day <= 9 ? FlameMarkKind.big : FlameMarkKind.empty,
                today: DateTime(2026, 12, 14),
              ),
              shape: RecordShareShape.story,
            ),
          ),
        ),
      ),
    );
    expect(
      drawnText(tester).keys,
      containsAll(['기록한 날', '일', '30', '달성', appName]),
    );
    expect(drawnThinnerThan(tester, AppFontWeight.semibold), isEmpty);
    expect(
      drawnThinnerThan(tester, AppFontWeight.bold).keys.toSet(),
      {appTagline},
    );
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
