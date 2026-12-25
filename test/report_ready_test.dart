import 'dart:io';

import 'package:cal_cal_app/calorie_dashboard.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_open.dart';
import 'package:cal_cal_app/flame_report_screen.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/pro_access.dart';
import 'package:cal_cal_app/report_ready.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 월초에 홈에서 지난달 리포트를 알리는 배너. 언제 뜨고, 언제 그만 뜨는지 본다.

/// 맥에만 있는 한글 글꼴. 없으면(CI) 글자 폭을 재는 테스트를 건너뛴다.
final _korean = [
  '/System/Library/Fonts/AppleSDGothicNeo.ttc',
  '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
].map(File.new).where((f) => f.existsSync()).firstOrNull;

/// [month]의 1일부터 [days]일 동안 기록한 계정.
void _record(DateTime month, int days) {
  for (var d = 1; d <= days; d++) {
    FirestoreService.saveMealsForDate(
      DateTime(month.year, month.month, d),
      [
        MealEntry(
          name: '아침',
          isFixed: true,
          foods: const [
            FoodRecord(name: '비빔밥', carb: 80, protein: 15, fat: 12),
          ],
        ),
      ],
      goalKcal: 2000,
    );
  }
}

Widget _app(Widget home, {double textScale = 1, String? fontFamily}) {
  final theme = AppTheme.light();
  return MaterialApp(
    theme: fontFamily == null
        ? theme
        : theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: fontFamily),
          ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: home,
  );
}

Widget _home() => MainTabShell(
      shouldShowHomeGuide: () => false,
      markHomeGuideSeen: () {},
      tabBuilder: (context, tab, scope) => tab == MainTab.home
          ? buildMainTab(context, tab, scope)
          : const Scaffold(),
      widgetActions: const Stream.empty(),
      takeInitialWidgetAction: () async => null,
    );

void _useView(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width * 3, 780 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

final _banner = find.byType(ReportReadyBanner);
final _photoBanner = find.byType(FlameCameraIcon);

void main() {
  final november = DateTime(2026, 11);
  final december = DateTime(2026, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReportReadySeen.instance.debugReset();
    debugReportReadyNow = () => DateTime(2026, 12, 3);
    debugPaywallAvailableOverride = true;
    debugProOverride.value = false;
  });
  tearDown(() {
    debugReportReadyNow = null;
    debugPaywallAvailableOverride = null;
    debugProOverride.value = false;
    FirestoreService.debugReset();
  });

  group('알릴 달', () {
    DateTime? ready(DateTime now, {int days = 7, bool canOpen = true}) =>
        reportReadyMonth(
          now: now,
          canOpen: canOpen,
          hasRecord: (day) => day.day <= days,
        );

    test('1일부터 7일까지만 알린다', () {
      expect(ready(DateTime(2026, 12, 1)), november);
      expect(ready(DateTime(2026, 12, 7, 23, 59)), november);
      expect(ready(DateTime(2026, 12, 8)), isNull);
    });

    test('지난달에 7일 이상 기록했을 때만 알린다', () {
      expect(ready(DateTime(2026, 12, 3), days: 6), isNull);
      expect(ready(DateTime(2026, 12, 3), days: 7), november);
    });

    test('1월에는 지난해 12월을 보고, 다른 달 기록은 세지 않는다', () {
      final asked = <DateTime>[];
      final month = reportReadyMonth(
        now: DateTime(2027, 1, 2),
        canOpen: true,
        hasRecord: (day) {
          asked.add(day);
          return day.day > 24;
        },
      );
      expect(month, december);
      expect(asked.first, DateTime(2026, 12, 1));
      expect(asked.last, DateTime(2026, 12, 31));
    });

    test('리포트도 미리보기도 열 수 없으면 알리지 않는다', () {
      expect(ready(DateTime(2026, 12, 3), canOpen: false), isNull);
    });
  });

  group('본 기록', () {
    final seen = ReportReadySeen.instance;

    test('다 읽기 전에는 보이지 않고, 앱을 다시 켜도 계정마다 따로 남는다', () async {
      final loading = seen.load('a');
      expect(seen.isLoaded('a'), isFalse);
      expect(seen.canShow('a', november), isFalse);
      await loading;
      await seen.load('b');
      expect(seen.isLoaded('a'), isTrue);
      expect(seen.canShow('a', november), isTrue);

      await seen.markSeen('a', november);
      expect(seen.canShow('a', november), isFalse);
      expect(seen.canShow('b', november), isTrue);

      seen.debugReset();
      await seen.load('a');
      await seen.load('b');
      expect(seen.canShow('a', november), isFalse);
      expect(seen.canShow('b', november), isTrue);
      // 다음 달 안내는 다시 뜬다.
      expect(seen.canShow('a', december), isTrue);
    });

    test('읽는 동안 끝낸 것을 저장된 옛 값이 덮지 않는다', () async {
      SharedPreferences.setMockInitialValues({'reportReadySeen.a': '2026-10'});
      final loading = seen.load('a');
      await seen.markSeen('a', november);
      await loading;
      expect(seen.canShow('a', november), isFalse);
    });
  });

  group('홈 배너', () {
    testWidgets('사진으로 기록 배너보다 먼저, 하나만 뜨고 닫으면 다시 뜨지 않는다', (tester) async {
      _useView(tester, 360);
      _record(november, 7);
      await tester.pumpWidget(_app(_home()));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text(keepAll('11월 리포트가 완성됐어요')), findsOneWidget);
      expect(_photoBanner, findsNothing);
      // 바뀌어 떠도 같은 모양이다: 식사 카드와 갈리는 테두리를 두른 흰 면.
      void expectNoticeBorder() {
        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(HomeNoticeBanner),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, AppColors.bgSurface);
        expect(
          (material.shape! as RoundedRectangleBorder).side.color,
          AppColors.borderHomeNotice,
        );
      }

      expectNoticeBorder();
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.byTooltip('배너 닫기'),
                matching: find.byType(IconButton),
              ),
            )
            .height,
        greaterThanOrEqualTo(AppSizes.minTouch),
      );

      await tester.tap(find.byTooltip('배너 닫기'));
      await tester.pump();
      expect(_banner, findsNothing);
      expect(_photoBanner, findsOneWidget);
      expectNoticeBorder();

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(_home()));
      await tester.pump();
      expect(_banner, findsNothing);
    });

    for (final pro in [true, false]) {
      testWidgets('누르면 ${pro ? '구독자는 지난달 리포트' : '무료는 지난달 미리보기'}가 열리고 배너는 사라진다',
          (tester) async {
        _useView(tester, 360);
        debugProOverride.value = pro;
        _record(november, 9);
        await tester.pumpWidget(_app(_home()));
        await tester.pump();
        await tester.tap(find.text(keepAll('11월 리포트가 완성됐어요')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final screen = tester.widget<FlameReportScreen>(
          find.byType(FlameReportScreen),
        );
        expect(screen.report.month, november);
        expect(screen.onUnlock, pro ? isNull : isNotNull);

        Navigator.of(tester.element(find.byType(FlameReportScreen))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(CalorieDashboardPage), findsOneWidget);
        expect(_banner, findsNothing);
      });
    }

    testWidgets('구독을 열 수 없는 기기의 무료 사용자에게는 뜨지 않는다', (tester) async {
      _useView(tester, 360);
      debugPaywallAvailableOverride = false;
      _record(november, 9);
      await tester.pumpWidget(_app(_home()));
      await tester.pump();
      expect(_banner, findsNothing);
      expect(_photoBanner, findsOneWidget);
    });

    testWidgets('앱을 켜 둔 채 달이 바뀌면 돌아왔을 때 뜬다', (tester) async {
      _useView(tester, 360);
      debugReportReadyNow = () => DateTime(2026, 11, 30, 23);
      _record(november, 9);
      await tester.pumpWidget(_app(_home()));
      await tester.pump();
      expect(_banner, findsNothing);

      debugReportReadyNow = () => DateTime(2026, 12, 1, 8);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(_banner, findsOneWidget);
    });

    testWidgets('다른 곳에서 지난달 리포트를 열어도 끝나고, 다른 달은 그대로다', (tester) async {
      _record(november, 9);
      _record(DateTime(2026, 10), 9);
      await ReportReadySeen.instance.load(null);
      late BuildContext context;
      await tester.pumpWidget(
        _app(Builder(builder: (c) {
          context = c;
          return const Scaffold();
        })),
      );
      void open(DateTime month) => openFlameReport(
            context,
            FlameReport.of(
              month,
              today: DateTime(2026, 12, 3),
              dayFor: recordedReportDay,
              goals: null,
            ),
            isPro: true,
          );

      open(DateTime(2026, 10));
      expect(ReportReadySeen.instance.canShow(null, november), isTrue);
      open(november);
      expect(ReportReadySeen.instance.canShow(null, november), isFalse);
      await tester.pumpAndSettle();
    });
  });

  // 가장 긴 문구(두 자리 달)를 실제 한글 폭으로 잰다.
  for (final (width, scale, lines) in [
    (360.0, 1.0, 1),
    (320.0, 1.0, 2),
    (320.0, 1.25, 2),
  ]) {
    testWidgets(
      '폭 $width·글자 $scale배에서 문구가 잘리지 않고 $lines줄 안이다',
      skip: _korean == null,
      (tester) async {
        _useView(tester, width);
        await (FontLoader('KoreanTest')
              ..addFont(
                Future.value(
                  ByteData.sublistView(_korean!.readAsBytesSync()),
                ),
              ))
            .load();
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenHorizontal,
                ),
                child: Column(
                  children: [
                    ReportReadyBanner(
                      month: november,
                      onTap: () {},
                      onDismiss: () {},
                    ),
                  ],
                ),
              ),
            ),
            textScale: scale,
            fontFamily: 'KoreanTest',
          ),
        );
        expect(tester.takeException(), isNull);
        final text = find.text(keepAll('11월 리포트가 완성됐어요'));
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)),
        );
        expect(paragraph.text.style!.fontFamily, 'KoreanTest');
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: paragraph.text.toPlainText().length,
          ),
        );
        expect(
          boxes.map((b) => b.top.round()).toSet().length,
          lessThanOrEqualTo(lines),
        );
      },
    );
  }
}
