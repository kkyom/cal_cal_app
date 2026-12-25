import 'package:cal_cal_app/app_date_picker.dart';
import 'package:cal_cal_app/calendar_tab_screen.dart';
import 'package:cal_cal_app/flame_dex.dart';
import 'package:cal_cal_app/flame_dex_screen.dart';
import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_copy.dart';
import 'package:cal_cal_app/flame_report_screen.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/meal_picker_sheet.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/my_diet_screen.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/pro_access.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_share_sheet.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/record_summary_card.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fake_analytics.dart';

/// 메뉴바 탭 화면과 식사 고르기 시트. Firebase 없이 띄울 수 있는 것만 본다.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    );

Widget _launcher(Future<void> Function(BuildContext) onPressed) => Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => onPressed(context),
            child: const Text('open'),
          ),
        ),
      ),
    );

List<MealEntry> _meals() => [
      MealEntry(id: 'b', name: '아침', isFixed: true),
      MealEntry(id: 'l', name: '점심', isFixed: true),
      MealEntry(id: 'd', name: '저녁', isFixed: true),
    ];

void main() {
  group('식사 고르기 시트', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배: 식사 목록을 보여 주고 고른 식사를 돌려준다',
          (tester) async {
        _useNarrowView(tester);
        String? picked;
        await tester.pumpWidget(
          _app(
            _launcher(
              (c) async => picked = await showMealPickerSheet(
                c,
                date: DateTime.now(),
                meals: _meals(),
              ),
            ),
            textScale: scale,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('어느 식사에 기록할까요?'), findsOneWidget);
        // 방법 고르기는 기록 버튼 메뉴가 맡아, 시트에는 뒤로 갈 곳이 없다.
        expect(find.byTooltip('뒤로'), findsNothing);
        expect(find.text('- kcal'), findsNWidgets(3));
        // 오늘이면 날짜 안내를 붙이지 않는다.
        expect(find.textContaining('에 기록돼요'), findsNothing);
        // 홈 식사 카드와 같은 그림을 식사마다 다르게 둔다.
        expect(
          tester
              .widgetList<MealIcon>(find.byType(MealIcon))
              .map((icon) => icon.kind),
          [MealIconKind.breakfast, MealIconKind.lunch, MealIconKind.dinner],
        );

        final option = tester.getRect(
          find.ancestor(of: find.text('저녁'), matching: find.byType(InkWell)),
        );
        expect(option.height,
            greaterThanOrEqualTo(AppSizes.sheetOptionMinHeight));

        await tester.tap(find.text('저녁'));
        await tester.pumpAndSettle();
        expect(picked, 'd');
      });
    }

    // 마이 식단 탭에서는 홈의 날짜가 안 보이므로, 오늘이 아닌 날에 들어가면
    // 고르기 전에 그 날짜를 알려야 한다.
    testWidgets('오늘이 아니면 기록될 날짜를 보여준다', (tester) async {
      _useNarrowView(tester);
      final past = DateTime.now().subtract(const Duration(days: 3));
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showMealPickerSheet(c, date: past, meals: _meals()),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(recordDateNotice(past)!), findsOneWidget);
      expect(
        recordDateNotice(DateTime(2026, 12, 8), now: DateTime(2026, 12, 11)),
        '12월 8일(화)에 기록돼요',
      );
    });
  });

  group('캘린더', () {
    testWidgets('캘린더 탭: 일요일부터, 범례가 보이고 홈 날짜가 고른 날이다',
        (tester) async {
      _useNarrowView(tester);
      final selected = SelectedDateNotifier(DateTime(2026, 12, 11));
      addTearDown(selected.dispose);
      DateTime? tapped;
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: selected,
            onDaySelected: (d) => tapped = d,
            // 지난달(2026-11)을 보여 줘서 "앞으로 올 날" 처리와 무관하게 센다.
            markKindFor: (d) =>
                d.day == 3 ? FlameMarkKind.big : FlameMarkKind.empty,
            intakeKcalFor: (d) => d.day * 100,
          ),
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('2026년 12월'), findsOneWidget);
      // 고정 바 없이 제목을 본문 첫 줄에 둔다. 부제는 범례와 겹쳐 뺐다.
      expect(find.byType(AppBar), findsNothing);
      expect(find.widgetWithText(AppPageTitle, '기록'), findsOneWidget);
      expect(find.text('달성 여부를 한눈에 확인할 수 있어요'), findsNothing);
      // 범례 4개(달성·근접·기록만·기록 없음)는 Flame Mark 로 그린다.
      for (final label in ['달성', '근접', '기록만', '기록 없음']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        find.byWidgetPredicate(
          (w) => w is FlameMark && w.kind == FlameMarkKind.big,
        ),
        findsWidgets,
      );
      // 요일 줄은 일요일부터.
      final sun = tester.getRect(find.text('일')).left;
      final mon = tester.getRect(find.text('월')).left;
      expect(sun, lessThan(mon));
      expect(find.byTooltip('닫기'), findsNothing);
      // 처음에는 홈 날짜가 고른 날이다.
      expect(find.text('1,100 kcal', findRichText: true), findsOneWidget);
      expect(tapped, isNull);

      // 홈에서 다른 달로 옮기면 그 달을 보여 주고 그 날을 고른다.
      selected.value = DateTime(2026, 9, 2);
      await tester.pumpAndSettle();
      expect(find.text('2026년 9월'), findsOneWidget);
      expect(find.text('200 kcal', findRichText: true), findsOneWidget);
    });

    testWidgets('캘린더 탭: 누르면 고르기만 하고, 한 번 더 누르거나 kcal 을 누르면 넘긴다',
        (tester) async {
      _useNarrowView(tester);
      final selected = SelectedDateNotifier(DateTime(2026, 11, 20));
      addTearDown(selected.dispose);
      final tapped = <DateTime>[];
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: selected,
            onDaySelected: tapped.add,
            markKindFor: (_) => FlameMarkKind.empty,
            intakeKcalFor: (d) => d.day == 3 ? 1820 : null,
          ),
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      // 기록이 없는 날(처음 고른 홈 날짜)은 0 kcal 이다.
      expect(find.text('0 kcal', findRichText: true), findsOneWidget);

      // 기록이 있는 날: 처음 누르면 고르기만 하고 그날 kcal 을 보여준다.
      await tester.tap(find.text('3'));
      await tester.pump();
      expect(tapped, isEmpty);
      expect(selected.value, DateTime(2026, 11, 20), reason: '홈 날짜는 그대로');
      final kcal = find.text('1,820 kcal', findRichText: true);
      expect(kcal, findsOneWidget);
      // 360폭·글자 1.3배에서도 월 이름 오른쪽, 이전 버튼 왼쪽에 들어간다.
      expect(tester.takeException(), isNull);
      final prev = tester.getRect(find.byIcon(Icons.chevron_left));
      expect(tester.getRect(kcal).right, lessThanOrEqualTo(prev.left));
      expect(
        tester.getRect(kcal).left,
        greaterThanOrEqualTo(tester.getRect(find.text('2026년 11월')).right),
      );
      // 누르는 영역은 이전/다음 버튼과 같은 44다.
      expect(
        tester.getSize(find.ancestor(of: kcal, matching: find.byType(InkWell))),
        isA<Size>().having((s) => s.height, 'height', 44),
      );

      // 고른 날을 한 번 더 누르면 그 날짜로 넘긴다.
      await tester.tap(find.text('3'));
      expect(tapped, [DateTime(2026, 11, 3)]);

      // kcal 을 눌러도 넘긴다.
      await tester.tap(find.text('5'));
      await tester.pump();
      await tester.tap(find.text('0 kcal', findRichText: true));
      expect(tapped, [DateTime(2026, 11, 3), DateTime(2026, 11, 5)]);
    });

    testWidgets('캘린더 탭: 달을 넘기면 고른 날을 지우고, 달력 높이는 그대로다',
        (tester) async {
      _useNarrowView(tester);
      final selected = SelectedDateNotifier(DateTime(2026, 11, 20));
      addTearDown(selected.dispose);
      final tapped = <DateTime>[];
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: selected,
            onDaySelected: tapped.add,
            markKindFor: (_) => FlameMarkKind.empty,
            intakeKcalFor: (_) => 1820,
          ),
        ),
      );
      final calendar = find.byType(AppMonthCalendar);
      final kcal = find.text('1,820 kcal', findRichText: true);
      Rect navRect(IconData icon) => tester.getRect(find.byIcon(icon));
      final pickedHeight = tester.getSize(calendar).height;
      final prev = navRect(Icons.chevron_left);
      final next = navRect(Icons.chevron_right);
      expect(kcal, findsOneWidget);
      // 다음 버튼(누르는 영역 44)은 카드 안쪽 오른쪽 끝에 붙는다.
      expect(
        next.center.dx,
        moreOrLessEquals(tester.getRect(calendar).right - 22),
      );

      // 이전 달로 넘긴다. 고른 날이 없으면 kcal 도 없다.
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.text('2026년 10월'), findsOneWidget);
      expect(kcal, findsNothing);
      // kcal 이 있든 없든 달력 높이와 화살표 자리는 그대로다.
      expect(tester.getSize(calendar).height, pickedHeight);
      expect(navRect(Icons.chevron_left), prev);
      expect(navRect(Icons.chevron_right), next);

      // 다시 날짜를 누르면 고른다(이 달에 머문다).
      await tester.tap(find.text('7'));
      await tester.pumpAndSettle();
      expect(find.text('2026년 10월'), findsOneWidget);
      expect(kcal, findsOneWidget);
      expect(navRect(Icons.chevron_right), next);
      expect(tapped, isEmpty);

      // 손가락으로 넘겨도 지운다.
      await tester.fling(
        find.byType(PageView),
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('2026년 11월'), findsOneWidget);
      expect(kcal, findsNothing);
    });

    testWidgets('캘린더 탭: 기록이 있는 달에만 "공유하기"가 보이고 누르면 미리보기 시트가 뜬다',
        (tester) async {
      _useNarrowView(tester);
      // 화면이 실제 오늘을 기준으로 앞날을 가리므로 날짜를 오늘에서 계산한다.
      final now = DateTime.now();
      final lastMonth = DateTime(now.year, now.month - 1, 10);
      final nextMonth = DateTime(now.year, now.month + 1, 10);
      final selected = SelectedDateNotifier(lastMonth);
      addTearDown(selected.dispose);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: selected,
            onDaySelected: (_) {},
            // 지난달과 다음 달에만 기록이 있다(다음 달 것은 미리 적어 둔 기록).
            markKindFor: (d) => d.month != now.month && d.day <= 3
                ? FlameMarkKind.big
                : FlameMarkKind.empty,
          ),
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      final share = find.widgetWithText(TextButton, '공유하기');
      expect(share, findsOneWidget);
      // 범례 아래, 달력 카드 안 가운데에 둔다.
      expect(
        tester.getRect(share).top,
        greaterThan(tester.getRect(find.text('기록 없음')).bottom),
      );
      expect(
        tester.getCenter(share).dx,
        moreOrLessEquals(tester.getCenter(find.byType(AppMonthCalendar)).dx),
      );
      expect(tester.getSize(share).height, greaterThanOrEqualTo(44));
      // 읽기 도구에는 어느 달인지까지 읽힌다.
      expect(
        find.bySemanticsLabel('${lastMonth.month}월 기록 공유하기'),
        findsOneWidget,
      );
      semantics.dispose();

      // 기록이 하루도 없는 달(이번 달)은 버튼도 자리도 없다.
      selected.value = DateTime(now.year, now.month, 1);
      await tester.pumpAndSettle();
      expect(share, findsNothing);

      // 앞날의 달은 미리 적어 둔 기록이 있어도 버튼이 없다.
      selected.value = nextMonth;
      await tester.pumpAndSettle();
      expect(share, findsNothing);

      selected.value = lastMonth;
      await tester.pumpAndSettle();
      await tester.tap(share);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('나의 ${lastMonth.month}월 기록'), findsOneWidget);
      expect(find.text('이미지 공유하기'), findsOneWidget);
    });

    testWidgets('캘린더 탭: 표시를 주지 않으면 "공유하기"도 없다', (tester) async {
      _useNarrowView(tester);
      final selected = SelectedDateNotifier(DateTime(2026, 11, 10));
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(selectedDate: selected, onDaySelected: (_) {}),
        ),
      );
      expect(find.text('공유하기'), findsNothing);
    });

    group('달 요약 카드', () {
      // 화면이 실제 오늘을 기준으로 앞날을 가리므로 날짜를 오늘에서 계산한다.
      final now = DateTime.now();
      final lastMonth = DateTime(now.year, now.month - 1, 10);
      final twoMonthsAgo = DateTime(now.year, now.month - 2);
      final nextMonth = DateTime(now.year, now.month + 1, 10);
      const dex = FlameDexSnapshot(entries: [], recordedDays: 0);

      bool inLastMonth(DateTime d) =>
          d.year == lastMonth.year && d.month == lastMonth.month;

      // 지난달 1~3일에만 기록이 있다.
      Widget screen(
        SelectedDateNotifier selected, {
        required bool isPro,
        FlameDexSnapshot dexSnapshot = dex,
      }) =>
          _app(
            CalendarTabScreen(
              selectedDate: selected,
              onDaySelected: (_) {},
              markKindFor: (d) => inLastMonth(d) && d.day <= 3
                  ? FlameMarkKind.big
                  : FlameMarkKind.empty,
              intakeKcalFor: (_) => null,
              dex: dexSnapshot,
              isPro: isPro,
              dayIntakeFor: (d) => inLastMonth(d) && d.day <= 3
                  ? DayIntake(
                      kcal: 1000.0 + d.day * 250,
                      carb: 0,
                      protein: 0,
                      fat: 0,
                    )
                  : null,
            ),
          );

      // 360폭 그대로, 도감 줄까지 한 화면에 그려지게 높이만 늘린다.
      void useTallNarrowView(WidgetTester tester) {
        _useNarrowView(tester);
        tester.view.physicalSize = const Size(1080, 3600);
      }

      double calendarCardBottom(WidgetTester tester) =>
          tester.getRect(find.byType(AppMonthCalendar)).bottom + AppSpacing.md;

      testWidgets('구독하지 않았으면 카드도 여백도 없고 범례·"공유하기"는 그대로다',
          (tester) async {
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(screen(selected, isPro: false));
        expect(tester.takeException(), isNull);
        expect(find.byType(RecordSummaryCard), findsNothing);
        expect(find.textContaining('리포트'), findsNothing);
        for (final label in ['달성', '근접', '기록만', '기록 없음']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.widgetWithText(TextButton, '공유하기'), findsOneWidget);
        // 도감 줄은 달력 카드 바로 아래 12에 붙는다(지금과 같다).
        expect(
          tester.getRect(find.byType(FlameDexRow)).top,
          moreOrLessEquals(calendarCardBottom(tester) + AppSpacing.sm),
        );
      });

      testWidgets('구독을 열 수 있는 기기의 무료 사용자에게는 잠긴 카드가 있고 누르면 구독 화면을 연다',
          (tester) async {
        debugPaywallAvailableOverride = true;
        addTearDown(() => debugPaywallAvailableOverride = null);
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(screen(selected, isPro: false));
        expect(tester.takeException(), isNull);

        final card = find.byType(RecordSummaryCard);
        expect(card, findsOneWidget);
        expect(tester.widget<RecordSummaryCard>(card).locked, isTrue);
        expect(find.text('구독 전용'), findsOneWidget);
        // 숫자는 그리지 않는다.
        expect(find.text('3일'), findsNothing);
        expect(find.text('1,500 kcal'), findsNothing);
        // 구독자 카드와 같은 자리다.
        expect(
          tester.getRect(card).top,
          moreOrLessEquals(calendarCardBottom(tester) + AppSpacing.sm),
        );

        final analytics = FakeAnalytics.install();
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(analytics.named('paywall_opened'), [
          {'from': 'summary_card'},
        ]);
      });

      // 지난달 1~9일, 단백질과 지방이 목표에서 벗어난 기록.
      Widget previewScreen(SelectedDateNotifier selected) => _app(
        CalendarTabScreen(
          selectedDate: selected,
          onDaySelected: (_) {},
          markKindFor: (d) => inLastMonth(d) && d.day <= 9
              ? FlameMarkKind.big
              : FlameMarkKind.empty,
          intakeKcalFor: (_) => null,
          dex: dex,
          dayIntakeFor: (d) => inLastMonth(d) && d.day <= 9
              ? DayIntake(kcal: 1810, carb: 250, protein: 20, fat: 90)
              : null,
          reportDayFor: (d) => inLastMonth(d) && d.day <= 9
              ? ReportDay(
                  intake: DayIntake(
                    kcal: 1810,
                    carb: 250,
                    protein: 20,
                    fat: 90,
                  ),
                  goalKcal: 2000,
                )
              : null,
          reportGoals: const ReportGoals(carb: 250, protein: 80, fat: 60),
        ),
      );

      testWidgets('무료 사용자: 7일 이상 기록한 달은 미리보기를 열고, 버튼은 리포트 제목의 구독 화면을 연다',
          (tester) async {
        debugPaywallAvailableOverride = true;
        addTearDown(() => debugPaywallAvailableOverride = null);
        addTearDown(() => debugProOverride.value = false);
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(previewScreen(selected));
        final card = find.byType(RecordSummaryCard);
        expect(tester.widget<RecordSummaryCard>(card).preview, isTrue);
        expect(tester.widget<RecordSummaryCard>(card).bubbleCopy, '단백질 장작이 모자라');
        expect(find.text('미리보기'), findsOneWidget);

        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(FlameReportScreen), findsOneWidget);
        expect(find.byType(PaywallScreen), findsNothing);

        final analytics = FakeAnalytics.install();
        await tester.tap(find.text(flameReportUnlockLabel));
        await tester.pumpAndSettle();
        expect(
          tester.widget<PaywallScreen>(find.byType(PaywallScreen)).fromReport,
          isTrue,
        );
        // 미리보기 이벤트와 함께 나간다(둘 다 그대로 둔다).
        expect(analytics.events, [
          ['report_preview_subscribe_tap', {'from': 'button'}],
          ['paywall_opened', {'from': 'report'}],
        ]);

        // 구독하지 않고 닫으면 미리보기 그대로다.
        await tester.tap(find.byTooltip('닫기'));
        await tester.pumpAndSettle();
        expect(find.text(flameReportUnlockLabel), findsOneWidget);

        // 그사이 구독이 확인됐으면 구독 화면 없이 바로 열린다.
        debugProOverride.value = true;
        await tester.tap(find.text(flameReportUnlockLabel));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsNothing);
        expect(find.byType(FlameReportScreen), findsOneWidget);
        expect(find.text(flameReportUnlockLabel), findsNothing);
      });

      testWidgets('구독 화면이 열린 동안 구독이 확인되면 그냥 닫아도 리포트가 전부 열린다', (tester) async {
        debugPaywallAvailableOverride = true;
        addTearDown(() => debugPaywallAvailableOverride = null);
        addTearDown(() => debugProOverride.value = false);
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(previewScreen(selected));
        await tester.tap(find.byType(RecordSummaryCard));
        await tester.pumpAndSettle();
        await tester.tap(find.text(flameReportUnlockLabel));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsOneWidget);

        debugProOverride.value = true;
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('닫기'));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsNothing);
        expect(find.byType(FlameReportScreen), findsOneWidget);
        expect(find.text(flameReportUnlockLabel), findsNothing);
      });

      testWidgets('구독을 열 수 없는 기기의 무료 사용자에게는 미리보기 카드도 없다', (tester) async {
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(previewScreen(selected));
        expect(find.byType(RecordSummaryCard), findsNothing);
      });

      testWidgets('"공유하기": 무료 사용자도 꾸며보고, 꾸민 이미지를 공유하려면 시트 위로 구독 화면을 연다',
          (tester) async {
        debugPaywallAvailableOverride = true;
        addTearDown(() => debugPaywallAvailableOverride = null);
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(screen(selected, isPro: false));
        await tester.tap(find.widgetWithText(TextButton, '공유하기'));
        await tester.pumpAndSettle();
        expect(find.text('이미지 공유하기'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('겨울 초록 바탕'));
        await tester.pumpAndSettle();
        final analytics = FakeAnalytics.install();
        await tester.tap(find.text(recordShareSubscribeLabel));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(analytics.named('paywall_opened'), [
          {'from': 'share_decor'},
        ]);

        // 구독하지 않고 닫으면 꾸며본 시트가 그대로 남는다.
        await tester.tap(find.byTooltip('닫기'));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsNothing);
        expect(find.text(recordShareSubscribeLabel), findsOneWidget);
        handle.dispose();
      });

      for (final (opened, beforePaywall) in [
        ('시트가', true),
        ('구독 화면이', false),
      ]) {
        testWidgets('"공유하기": $opened 열린 동안 구독이 확인되면 꾸며본 그대로 풀린다',
            (tester) async {
          debugPaywallAvailableOverride = true;
          addTearDown(() => debugPaywallAvailableOverride = null);
          addTearDown(() => debugProOverride.value = false);
          useTallNarrowView(tester);
          final selected = SelectedDateNotifier(lastMonth);
          addTearDown(selected.dispose);
          final handle = tester.ensureSemantics();
          await tester.pumpWidget(screen(selected, isPro: false));
          await tester.tap(find.widgetWithText(TextButton, '공유하기'));
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel('겨울 초록 바탕'));
          await tester.pumpAndSettle();

          if (beforePaywall) debugProOverride.value = true;
          await tester.tap(find.text(recordShareSubscribeLabel));
          await tester.pumpAndSettle();
          if (beforePaywall) {
            // 이미 구독자라 구독 화면을 거치지 않는다.
            expect(find.byType(PaywallScreen), findsNothing);
          } else {
            expect(find.byType(PaywallScreen), findsOneWidget);
            debugProOverride.value = true;
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('닫기'));
            await tester.pumpAndSettle();
          }
          expect(find.text(recordShareSubscribeLabel), findsNothing);
          expect(find.text('이미지 공유하기'), findsOneWidget);
          final image = tester.widget<RecordShareImage>(
            find.byType(RecordShareImage),
          );
          expect(image.watermark, isFalse);
          expect(image.style.palette, RecordSharePalette.winterGreen);
          handle.dispose();
        });
      }

      testWidgets('"공유하기": 도감에서 모은 불꽃이로 꾸미기 칸이 뜨고, 구독을 열 수 없는 무료 기기에는 없다',
          (tester) async {
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        final handle = tester.ensureSemantics();
        // 완성한 불꽃이만 모았다.
        final earned = FlameDexSnapshot(
          entries: [
            for (final b in FlameBadge.all)
              FlameDexEntry(
                badge: b,
                progress: 1,
                earnedOn: b.state == FlameState.reached
                    ? DateTime(2026, 8, 1)
                    : null,
              ),
          ],
          recordedDays: 3,
        );
        Finder inSheet(String label) => find.descendant(
              of: find.byType(BottomSheet),
              matching: find.bySemanticsLabel(label),
            );

        await tester.pumpWidget(
          screen(selected, isPro: false, dexSnapshot: earned),
        );
        await tester.tap(find.widgetWithText(TextButton, '공유하기'));
        await tester.pumpAndSettle();
        expect(find.text('이미지 공유하기'), findsOneWidget);
        expect(inSheet('밤 바탕'), findsNothing);
        expect(inSheet('완성한 불꽃이'), findsNothing);
        Navigator.of(tester.element(find.text('이미지 공유하기'))).pop();
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          screen(selected, isPro: true, dexSnapshot: earned),
        );
        await tester.tap(find.widgetWithText(TextButton, '공유하기'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(inSheet('밤 바탕'), findsOneWidget);
        bool? enabled(String label) => tester
            .getSemantics(inSheet(label))
            .flagsCollection
            .isEnabled
            .toBoolOrNull();
        expect(enabled('완성한 불꽃이'), isTrue);
        // 자라는 중은 모으지 않았어도 기본 그림이라 고를 수 있다.
        expect(enabled('자라는 불꽃이'), isTrue);
        // 못 모은 불꽃이는 칸이 없다.
        expect(inSheet('넘친 불꽃이'), findsNothing);
        handle.dispose();
      });

      testWidgets('구독자: 달력과 도감 줄 사이에 보고 있는 달 요약이 있고 달을 따라간다',
          (tester) async {
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(screen(selected, isPro: true));
        expect(tester.takeException(), isNull);

        final card = find.byType(RecordSummaryCard);
        expect(card, findsOneWidget);
        // 달력 카드 → 12 → 요약 카드 → 12 → 도감 줄.
        expect(
          tester.getRect(card).top,
          moreOrLessEquals(calendarCardBottom(tester) + AppSpacing.sm),
        );
        final dexTop = tester.getRect(find.byType(FlameDexRow)).top;
        expect(
          dexTop,
          moreOrLessEquals(tester.getRect(card).bottom + AppSpacing.sm),
        );
        final cardHeight = tester.getSize(card).height;
        // 범례와 "공유하기"도 그대로 있다.
        expect(find.text('기록 없음'), findsOneWidget);
        expect(find.widgetWithText(TextButton, '공유하기'), findsOneWidget);

        // 지난달: 1~3일 기록, 평균 (1250 + 1500 + 1750) / 3 = 1500.
        expect(find.text('${lastMonth.month}월 리포트'), findsOneWidget);
        expect(find.text('3일'), findsOneWidget);
        expect(find.text('1,500 kcal'), findsOneWidget);

        // 사용자가 이전 달로 넘기면 그 달 요약으로 바뀐다(기록 없는 지난달).
        await tester.tap(find.byIcon(Icons.chevron_left));
        await tester.pumpAndSettle();
        expect(find.text('${twoMonthsAgo.month}월 리포트'), findsOneWidget);
        expect(find.text(keepAll('이 달은 모인 기록이 없어요')), findsOneWidget);
        expect(find.text('1,500 kcal'), findsNothing);
        // 빈 달도 카드 높이가 같다(달력 카드는 "공유하기"가 빠져 줄어든다).
        expect(tester.getSize(card).height, cardHeight);
        expect(
          tester.getRect(find.byType(FlameDexRow)).top,
          moreOrLessEquals(tester.getRect(card).bottom + AppSpacing.sm),
        );

        // 홈 날짜가 다른 달로 바뀌면 카드도 그 달로 간다.
        selected.value = DateTime(now.year, now.month, 1);
        await tester.pumpAndSettle();
        expect(find.text('${now.month}월 리포트'), findsOneWidget);
        expect(find.text(keepAll('첫 기록을 남기면 여기에 모여요')), findsOneWidget);

        selected.value = nextMonth;
        await tester.pumpAndSettle();
        expect(find.text('${nextMonth.month}월 리포트'), findsOneWidget);
        expect(find.text(keepAll('아직 오지 않은 달이에요')), findsOneWidget);

        selected.value = lastMonth;
        await tester.pumpAndSettle();
        expect(find.text('${lastMonth.month}월 리포트'), findsOneWidget);
        expect(find.text('1,500 kcal'), findsOneWidget);
        expect(tester.getRect(find.byType(FlameDexRow)).top, dexTop);
        // 리포트 기록 함수를 주지 않으면 누를 수 없다(지금과 같다).
        expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
        expect(
          find.descendant(
            of: card,
            matching: find.byIcon(LucideIcons.chevronRight),
          ),
          findsNothing,
        );
      });

      testWidgets('구독자: 기록 있는 달 카드를 누르면 그 달 리포트가 열리고, 빈 달은 누를 수 없다',
          (tester) async {
        useTallNarrowView(tester);
        final selected = SelectedDateNotifier(lastMonth);
        addTearDown(selected.dispose);
        await tester.pumpWidget(
          _app(
            CalendarTabScreen(
              selectedDate: selected,
              onDaySelected: (_) {},
              markKindFor: (d) => inLastMonth(d) && d.day <= 3
                  ? FlameMarkKind.big
                  : FlameMarkKind.empty,
              intakeKcalFor: (_) => null,
              dex: dex,
              isPro: true,
              dayIntakeFor: (d) => inLastMonth(d) && d.day <= 3
                  ? DayIntake(kcal: 2000, carb: 250, protein: 80, fat: 60)
                  : null,
              reportDayFor: (d) => inLastMonth(d) && d.day <= 3
                  ? ReportDay.ofMeals(
                      [
                        MealEntry(
                          name: '점심',
                          isFixed: true,
                          foods: const [
                            FoodRecord(
                              name: '비빔밥',
                              carb: 250,
                              protein: 80,
                              fat: 60,
                            ),
                          ],
                        ),
                      ],
                      goalKcal: 2000,
                    )
                  : null,
              reportGoals: const ReportGoals(carb: 250, protein: 80, fat: 60),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final card = find.byType(RecordSummaryCard);
        final chevron = find.descendant(
          of: card,
          matching: find.byIcon(LucideIcons.chevronRight),
        );
        expect(chevron, findsOneWidget);
        // 3일뿐이라 말풍선은 기존 문구다(지난달이라 '읽어봤어').
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Text &&
                w.semanticsLabel == '${lastMonth.month}월 기록, 내가 읽어봤어',
          ),
          findsOneWidget,
        );

        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(FlameReportScreen), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('${lastMonth.month}월 리포트'),
          ),
          findsOneWidget,
        );
        expect(find.text(keepAll('조금만 더 모아줘')), findsOneWidget);
        // 자주 먹는 음식은 맨 아래 카드라 화면 밖이다. 거기까지 내린다.
        await tester.scrollUntilVisible(
          find.text(keepAll('비빔밥')),
          200,
          scrollable: find.descendant(
            of: find.byType(FlameReportScreen),
            matching: find.byType(Scrollable),
          ),
        );
        expect(find.text(keepAll('비빔밥')), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(FlameReportScreen), findsNothing);

        // 빈 달(두 달 전)은 꺾쇠가 없고 눌러도 열리지 않는다.
        await tester.tap(find.byIcon(Icons.chevron_left));
        await tester.pumpAndSettle();
        expect(find.text(keepAll('이 달은 모인 기록이 없어요')), findsOneWidget);
        expect(chevron, findsNothing);
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(FlameReportScreen), findsNothing);
      });
    });

    testWidgets('캘린더 탭: 아래 안전 영역만큼 목록 아래를 더 띄운다', (tester) async {
      // 셸 안에서는 아래 안전 영역이 내용 위에 뜬 하단 메뉴바의 높이다.
      _useNarrowView(tester);
      final selected = SelectedDateNotifier(DateTime(2026, 12, 11));
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: selected,
            onDaySelected: (_) {},
            markKindFor: (_) => FlameMarkKind.empty,
          ),
        ),
      );
      final padding = tester.widget<ListView>(find.byType(ListView)).padding!;
      expect(padding.resolve(TextDirection.ltr).bottom, AppSpacing.lg + 34);
    });

    testWidgets('날짜 선택 대화창(목표일 등)은 그대로 열리고 고른 날을 돌려준다',
        (tester) async {
      _useNarrowView(tester);
      DateTime? picked;
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) async => picked = await showAppDatePicker(
              context: c,
              initialDate: DateTime(2027, 2, 15),
              firstDate: DateTime(2026, 12, 11),
              lastDate: DateTime(2031, 12, 11),
              helpText: '목표 날짜 변경하기',
              helpSubtitle: '변경한 날짜에 맞게 칼로리가 조정돼요',
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('목표 날짜 변경하기'), findsOneWidget);
      expect(find.text('2027년 2월'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      expect(find.text('2027년 3월'), findsOneWidget);
      await tester.tap(find.text('20'));
      await tester.pumpAndSettle();
      expect(picked, DateTime(2027, 3, 20));
      expect(find.text('목표 날짜 변경하기'), findsNothing);
    });
  });

  group('마이 식단', () {
    testWidgets('탭으로 열면 뒤로 가기 버튼이 없다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(MyDietScreen(onRecord: (_) async {})),
      );
      expect(find.widgetWithText(AppPageTitle, '마이 식단'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byIcon(LucideIcons.chevronLeft), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(
        find.text(keepAll('자주 먹는 음식을 모아두고 바로\u00A0기록해요')),
        findsOneWidget,
      );
      expect(find.text('음식 추가'), findsOneWidget);
    });

    testWidgets('검색 화면에서 push 하면 지금처럼 뒤로 가기로 돌아간다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => Navigator.of(c).push(
              MaterialPageRoute<void>(builder: (_) => const MyDietScreen()),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronLeft), findsOneWidget);
      expect(find.byType(AppPageTitle), findsNothing);
      // 식사를 담는 중에 연 화면이라 마이 식단에 더하는 버튼은 없다.
      expect(find.text(keepAll('아직 저장한 음식이 없어요')), findsOneWidget);
      expect(find.text(keepAll('검색 결과에서 별을 누르면 여기에\u00A0모여요')), findsOneWidget);
      expect(find.text('음식 추가'), findsNothing);
      await tester.tap(find.byIcon(LucideIcons.chevronLeft));
      await tester.pumpAndSettle();
      expect(find.byType(MyDietScreen), findsNothing);
    });
  });
}
