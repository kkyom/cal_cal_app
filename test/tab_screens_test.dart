import 'package:cal_cal_app/app_date_picker.dart';
import 'package:cal_cal_app/calendar_tab_screen.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/my_diet_screen.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/record_method_sheet.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 메뉴바 탭 화면과 기록 시트. Firebase 없이 띄울 수 있는 것만 본다.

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
  group('기록 시트', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배: 사진·검색 두 줄과 남은 무료 인식 횟수',
          (tester) async {
        _useNarrowView(tester);
        RecordMethodChoice? choice;
        await tester.pumpWidget(
          _app(
            _launcher(
              (c) async => choice = await showRecordMethodSheet(
                c,
                date: DateTime.now(),
                meals: _meals(),
                quota: Future.value(
                  const NutritionScanQuotaStatus(
                    isSubscribed: false,
                    remaining: 7,
                  ),
                ),
              ),
            ),
            textScale: scale,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('어떻게 기록할까요?'), findsOneWidget);
        expect(find.text('사진으로 기록'), findsOneWidget);
        expect(find.text('검색해서 기록'), findsOneWidget);
        expect(find.text('오늘 남은 무료 인식 7/10회'), findsOneWidget);
        // 오늘이면 날짜 안내를 붙이지 않는다.
        expect(find.textContaining('에 기록돼요'), findsNothing);

        final option = tester.getRect(
          find.ancestor(of: find.text('사진으로 기록'), matching: find.byType(InkWell)),
        );
        expect(option.height,
            greaterThanOrEqualTo(AppSizes.sheetOptionMinHeight));

        await tester.tap(find.text('사진으로 기록'));
        await tester.pumpAndSettle();
        expect(choice, isA<RecordWithPhoto>());
      });
    }

    testWidgets('검색해서 기록: 시트 안에서 식사를 고르고, 뒤로 갈 수 있다', (tester) async {
      _useNarrowView(tester);
      RecordMethodChoice? choice;
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) async => choice = await showRecordMethodSheet(
              c,
              date: DateTime.now(),
              meals: _meals(),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('검색해서 기록'));
      await tester.pumpAndSettle();
      expect(find.text('어느 식사에 기록할까요?'), findsOneWidget);
      expect(find.text('- kcal'), findsNWidgets(3));

      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();
      expect(find.text('어떻게 기록할까요?'), findsOneWidget);

      await tester.tap(find.text('검색해서 기록'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('점심'));
      await tester.pumpAndSettle();
      expect(choice, isA<RecordWithSearch>());
      expect((choice! as RecordWithSearch).mealId, 'l');
    });

    testWidgets('오늘이 아닌 날이면 기록될 날짜를 알려 준다', (tester) async {
      _useNarrowView(tester);
      final day = DateTime.now().subtract(const Duration(days: 3));
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showRecordMethodSheet(c, date: day, meals: _meals()),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(recordDateNotice(day)!), findsOneWidget);
      expect(
        recordDateNotice(DateTime(2026, 12, 8), now: DateTime(2026, 12, 11)),
        '12월 8일(화)에 기록돼요',
      );
    });

    testWidgets('남은 횟수 조회가 실패하면 그 줄만 숨긴다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showRecordMethodSheet(
              c,
              date: DateTime.now(),
              meals: _meals(),
              quota: Future<NutritionScanQuotaStatus>.error(
                Exception('오프라인'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('사진으로 기록'), findsOneWidget);
      expect(find.textContaining('무료 인식'), findsNothing);
    });

    testWidgets('마이 식단용 식사 고르기: 식사 목록부터, 뒤로 버튼 없음', (tester) async {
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
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('어느 식사에 기록할까요?'), findsOneWidget);
      expect(find.byTooltip('뒤로'), findsNothing);
      await tester.tap(find.text('저녁'));
      await tester.pumpAndSettle();
      expect(picked, 'd');
    });

    // 마이 식단 탭에서는 홈의 날짜가 안 보이므로, 오늘이 아닌 날에 들어가면
    // 고르기 전에 그 날짜를 알려야 한다.
    testWidgets('마이 식단용 식사 고르기: 오늘이 아니면 기록될 날짜를 보여준다', (tester) async {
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
    });
  });

  group('캘린더', () {
    testWidgets('캘린더 탭: 일요일부터, 날짜를 누르면 그 날짜를 넘기고 범례가 보인다',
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
          ),
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('2026년 12월'), findsOneWidget);
      // 고정 바 없이 제목을 본문 첫 줄에 둔다. 부제는 범례와 겹쳐 뺐다.
      expect(find.byType(AppBar), findsNothing);
      expect(find.widgetWithText(AppPageTitle, '캘린더'), findsOneWidget);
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

      await tester.tap(find.text('15'));
      expect(tapped, DateTime(2026, 12, 15));

      // 홈에서 다른 달로 옮기면 그 달을 보여준다.
      selected.value = DateTime(2026, 9, 2);
      await tester.pumpAndSettle();
      expect(find.text('2026년 9월'), findsOneWidget);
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
      expect(find.byIcon(Icons.arrow_back_ios), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.text('자주 먹는 음식에 별을 눌러 저장해보세요!'), findsOneWidget);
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
      expect(find.byIcon(Icons.arrow_back_ios), findsOneWidget);
      expect(find.byType(AppPageTitle), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back_ios));
      await tester.pumpAndSettle();
      expect(find.byType(MyDietScreen), findsNothing);
    });
  });
}
