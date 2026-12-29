import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_screen.dart';
import 'package:cal_cal_app/flame_report_share.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fake_analytics.dart';

/// 불꽃이 리포트 공유하기: 앱바 아이콘 → 고르는 시트(Figma 63절 779:7471) → 이미지.
/// PDF 는 flame_report_pdf_test.dart 가 본다.

ReportDay _day(double kcal) => ReportDay(
  intake: DayIntake(kcal: kcal, carb: 230, protein: 70, fat: 61),
  goalKcal: 2000,
  foods: [
    FoodRecord(name: '닭가슴살 샐러드', carb: 30, protein: 35, fat: 8),
    FoodRecord(
      name: kcal > 2000 ? '김치찌개' : '현미밥',
      carb: 30,
      protein: 10,
      fat: 8,
    ),
  ],
);

/// 11월에 [days]일(1일부터) 기록한 리포트.
FlameReport _report({int days = 20}) {
  final records = <DateTime, ReportDay>{
    for (var d = 1; d <= days; d++)
      DateTime(2026, 11, d): _day(d.isEven ? 1840 : (d % 3 == 0 ? 2600 : 1500)),
  };
  return FlameReport.of(
    DateTime(2026, 11),
    today: DateTime(2026, 12, 15),
    dayFor: (d) => records[DateTime(d.year, d.month, d.day)],
    goals: const ReportGoals(carb: 250, protein: 100, fat: 60),
  );
}

void _useTallView(WidgetTester tester, {double width = 360}) {
  tester.view.physicalSize = Size(width * 3, 18000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

final Uint8List _fakePng = Uint8List.fromList([1, 2, 3]);

/// 앱바의 공유 아이콘 버튼.
final _shareButton = find.widgetWithIcon(IconButton, LucideIcons.share);

/// 시트에서 '이미지로 공유'까지 누르고 시트가 닫히기를 기다린다. 토스트가 사라질
/// 때까지 돌리지 않게 1초만 센다.
Future<void> _shareImage(WidgetTester tester) async {
  await tester.tap(_shareButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text('이미지로 공유'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  for (final (name, sent) in [('내보내면', true), ('공유 창을 닫으면', false)]) {
    testWidgets('$name image_shared 를 ${sent ? '한 번 보낸다' : '보내지 않는다'}', (
      tester,
    ) async {
      _useTallView(tester);
      final analytics = FakeAnalytics.install();
      await tester.pumpWidget(
        _app(
          FlameReportScreen(
            report: _report(),
            capture: (context, image) async => _fakePng,
            send: (png, {required fileName, origin}) async => sent,
          ),
        ),
      );
      await _shareImage(tester);

      expect(analytics.events, [
        if (sent) ['image_shared', {'content': 'report'}],
      ]);
    });
  }

  testWidgets('앱바 오른쪽 공유 아이콘 > 이미지로 공유: 그림을 찍어 공유 창에 넘긴다', (tester) async {
    _useTallView(tester);
    Widget? captured;
    Uint8List? sent;
    String? sentName;
    Rect? sentOrigin;
    await tester.pumpWidget(
      _app(
        FlameReportScreen(
          report: _report(),
          capture: (context, image) async {
            captured = image;
            return _fakePng;
          },
          send: (png, {required fileName, origin}) async {
            sent = png;
            sentName = fileName;
            sentOrigin = origin;
            return true;
          },
        ),
      ),
    );

    expect(_shareButton, findsOneWidget);
    final button = tester.getRect(_shareButton);
    // 앱바 오른쪽 끝, 탭 영역 48. 목록 맨 아래에는 버튼이 없다.
    expect(button.right, greaterThan(360 - AppSpacing.screenHorizontal));
    // 화면 끝에서 아이콘까지 16(왼쪽 뒤로 아이콘과 같다).
    expect(360 - tester.getRect(find.byIcon(LucideIcons.share)).right, 16);
    expect(button.height, greaterThanOrEqualTo(48));
    expect(button.bottom, lessThanOrEqualTo(kToolbarHeight));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byTooltip('공유하기'), findsOneWidget);

    await _shareImage(tester);

    expect(captured, isA<FlameReportShareImage>());
    expect((captured! as FlameReportShareImage).month, DateTime(2026, 11));
    expect(sent, _fakePng);
    expect(sentName, 'meokdeunmaldeun-report-2026-11.png');
    expect(sentOrigin, button);
    // 공유 창을 닫든 내보내든 화면은 그대로다.
    expect(find.byType(FlameReportScreen), findsOneWidget);
    expect(find.byType(AppToastBar), findsNothing);
  });

  testWidgets('만드는 동안 아이콘은 색 그대로 누름만 막고, 끝나면 다시 눌린다', (tester) async {
    _useTallView(tester);
    var calls = 0;
    await tester.pumpWidget(
      _app(
        FlameReportScreen(
          report: _report(),
          capture: (context, image) {
            calls++;
            return Future.delayed(const Duration(seconds: 5), () => _fakePng);
          },
          send: (png, {required fileName, origin}) async => true,
        ),
      ),
    );

    await _shareImage(tester);
    final busy = tester.widget<IconButton>(_shareButton);
    expect(busy.onPressed, isNull);
    expect(busy.disabledColor, busy.color);

    await tester.tap(_shareButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('이미지로 공유'), findsNothing);
    expect(calls, 1);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(tester.widget<IconButton>(_shareButton).onPressed, isNotNull);
  });

  testWidgets('시트를 띄운 채 화면을 돌려도 공유 창은 지금 아이콘 자리에 붙는다', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1180, 820);
    addTearDown(tester.view.reset);
    Rect? sentOrigin;
    await tester.pumpWidget(
      _app(
        FlameReportScreen(
          report: _report(),
          capture: (context, image) async => _fakePng,
          send: (png, {required fileName, origin}) async {
            sentOrigin = origin;
            return true;
          },
        ),
      ),
    );
    await tester.tap(_shareButton);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(820, 1180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('이미지로 공유'));
    await tester.pumpAndSettle();

    expect(sentOrigin, tester.getRect(_shareButton));
    expect(sentOrigin!.right, lessThanOrEqualTo(820));
  });

  testWidgets('시트를 그냥 닫으면 아무것도 만들지 않고 다시 눌린다', (tester) async {
    _useTallView(tester);
    final analytics = FakeAnalytics.install();
    await tester.pumpWidget(
      _app(
        FlameReportScreen(
          report: _report(),
          capture: (context, image) async => fail('찍으면 안 된다'),
          makePdf: (context, pages, {required title}) async =>
              fail('만들면 안 된다'),
        ),
      ),
    );
    await tester.tap(_shareButton);
    await tester.pumpAndSettle();
    expect(find.text('긴 그림 한 장으로 내보내요'), findsOneWidget);
    expect(find.text('PDF로 저장'), findsOneWidget);
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    expect(find.text('PDF로 저장'), findsNothing);
    expect(tester.widget<IconButton>(_shareButton).onPressed, isNotNull);
    expect(find.byType(AppToastBar), findsNothing);
    expect(analytics.events, isEmpty);
  });

  testWidgets('찍는 동안 화면을 닫으면 공유 창을 띄우지 않는다', (tester) async {
    _useTallView(tester);
    var sent = false;
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        navigatorKey: navigatorKey,
        home: const SizedBox.shrink(),
      ),
    );
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => FlameReportScreen(
          report: _report(),
          capture: (context, image) =>
              Future.delayed(const Duration(seconds: 5), () => _fakePng),
          send: (png, {required fileName, origin}) async => sent = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _shareImage(tester);
    navigatorKey.currentState!.pop();
    // 닫히는 움직임이 다 끝난 뒤에 찍기가 끝난다.
    await tester.pumpAndSettle();
    expect(find.byType(FlameReportScreen), findsNothing);
    await tester.pump(const Duration(seconds: 5));

    expect(sent, isFalse);
  });

  testWidgets('그림을 만들지 못하면 오류 토스트, 아이콘은 다시 눌린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var sent = false;
    await tester.pumpWidget(
      _app(
        FlameReportScreen(
          report: _report(),
          capture: (context, image) async => throw StateError('boom'),
          send: (png, {required fileName, origin}) async => sent = true,
        ),
      ),
    );
    await _shareImage(tester);

    expect(sent, isFalse);
    final toast = find.byType(AppToastBar);
    expect(toast, findsOneWidget);
    expect(
      find.textContaining('이미지를 공유하지 못했어요. 잠시 후 다시 시도해주세요'),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(_shareButton).onPressed, isNotNull);
    // 토스트가 사라질 때까지 기다려 남은 타이머를 정리한다.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('화면에서 눌러 둔 막대(꼬리표)는 그림에 담기지 않는다', (tester) async {
    _useTallView(tester);
    Widget? captured;
    await tester.pumpWidget(
      _app(
        FlameReportScreen(
          report: _report(),
          capture: (context, image) async {
            captured = image;
            return _fakePng;
          },
          send: (png, {required fileName, origin}) async => true,
        ),
      ),
    );
    final chart = tester.getRect(
      find.byKey(const ValueKey('flame-report-day-chart')),
    );
    const tag = '1일 (일) 1,500 kcal';
    await tester.tapAt(Offset(chart.left + 2, chart.bottom - 30));
    await tester.pump();
    expect(find.text(tag), findsOneWidget);

    await _shareImage(tester);

    await tester.pumpWidget(
      _app(Scaffold(body: SingleChildScrollView(child: captured!))),
    );
    expect(find.text(tag), findsNothing);
    // 최고 값은 눌러 두지 않은 그래프처럼 막대 위에 떠 있다.
    expect(find.text('2,600'), findsOneWidget);
  });

  group('나가는 그림', () {
    Widget image(FlameReport report) => Builder(
      builder: (context) => FlameReportShareImage(
        month: report.month,
        cards: [
          // 카드 대신 같은 자리의 흰 상자. 카드 모양은 화면 테스트가 본다.
          Container(height: 120, color: AppColors.bgSurface),
        ],
      ),
    );

    for (final scale in [1.0, 2.0]) {
      testWidgets('글자 $scale배 기기에서도 폭 360·글자 크기 그대로', (tester) async {
        _useTallView(tester, width: 320);
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: image(_report()),
              ),
            ),
            textScale: scale,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(FlameReportShareImage)).width,
          AppSizes.shareImageWidth,
        );
        final title = find.text('11월 리포트');
        expect(title, findsOneWidget);
        final context = tester.element(title);
        expect(MediaQuery.textScalerOf(context), TextScaler.noScaling);
        expect(MediaQuery.boldTextOf(context), isFalse);
        expect(
          find.textContaining('$appName $appTagline', findRichText: true),
          findsOneWidget,
        );
      });
    }

    testWidgets('화면 카드 그대로 담아도 넘치지 않는다', (tester) async {
      _useTallView(tester);
      Widget? captured;
      await tester.pumpWidget(
        _app(
          FlameReportScreen(
            report: _report(days: 30),
            capture: (context, image) async {
              captured = image;
              return _fakePng;
            },
            send: (png, {required fileName, origin}) async => true,
          ),
          textScale: 2,
        ),
      );
      await _shareImage(tester);

      await tester.pumpWidget(
        _app(
          Scaffold(body: SingleChildScrollView(child: captured!)),
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      for (final title in [
        '불꽃이 한마디',
        '지난달과 비교',
        '기록한 날',
        '하루 평균',
        '탄단지 비율',
        '자주 먹는 음식',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
    });

    testWidgets('화면 밖에 그려 1080폭 PNG 로 찍고, 찍은 뒤에는 층을 뺀다', (tester) async {
      _useTallView(tester);
      late BuildContext appContext;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) {
                appContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );

      final shot = OffscreenImageShot.show(appContext, image(_report()));
      await tester.pump();
      final painted = tester.getRect(find.byType(FlameReportShareImage));
      // 화면 왼쪽 밖이라 보이지 않는다.
      expect(painted.right, lessThanOrEqualTo(0));
      // Material 이 없는 루트 Overlay 에서도 앱 기본 글자 스타일을 받는다
      // (오류 표시용 밑줄·monospace 가 아니다).
      final titleStyle = DefaultTextStyle.of(
        tester.element(find.text('11월 리포트')),
      ).style;
      expect(titleStyle.decoration, isNot(TextDecoration.underline));
      expect(titleStyle.fontFamily, isNot('monospace'));

      final png = await tester.runAsync(shot.capture);
      final decoded = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(png!);
        final frame = await codec.getNextFrame();
        return frame.image;
      });
      expect(decoded!.width, 1080);
      expect(decoded.height, (painted.height * 3).round());
      decoded.dispose();

      shot.remove();
      shot.remove();
      await tester.pump();
      expect(find.byType(FlameReportShareImage), findsNothing);
    });
  });

  test('파일 이름은 영문, 달은 두 자리', () {
    expect(
      flameReportShareFileName(DateTime(2027, 1)),
      'meokdeunmaldeun-report-2027-01.png',
    );
  });
}
