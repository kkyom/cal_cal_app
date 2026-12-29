import 'dart:convert';
import 'dart:io';

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_report_pdf.dart';
import 'package:cal_cal_app/flame_report_screen.dart';
import 'package:cal_cal_app/font_licenses.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fake_analytics.dart';

/// 불꽃이 리포트 PDF 로 저장(Figma 63절 779:7942·779:8161).

const _names = ['닭가슴살 샐러드', '현미밥', '김치찌개', '아메리카노', '그릭요거트'];
const _longNames = [
  '[하림] 한입쏙 닭가슴살 오리지널 스테이크 대용량',
  '스타벅스 콜드브루 바닐라크림 라떼 그란데',
  '매콤 치즈 떡볶이와 모둠 튀김 세트',
  '아주아주 긴 이름을 가진 네 번째 음식 이름이라 줄을 바꿔요',
  '그릭요거트 플레인 무가당',
];

/// 12월에 [days]일(1일부터) 기록한 리포트.
FlameReport _report({
  int days = 12,
  bool ongoing = false,
  bool previous = true,
  bool goal = true,
  List<String> foods = _names,
}) {
  ReportDay day(int d) => ReportDay(
    intake: DayIntake(
      kcal: d == 5 ? 2640 : (d == 9 ? 1240 : 1700 + (d * 137) % 500),
      carb: 210,
      protein: 70,
      fat: 61,
    ),
    goalKcal: goal ? 2000 : null,
    foods: [
      for (final (i, name) in foods.indexed)
        if (d % (i + 1) == 0)
          FoodRecord(name: name, carb: 30, protein: 9, fat: 8),
    ],
  );
  return FlameReport.of(
    DateTime(2026, 12),
    today: ongoing ? DateTime(2026, 12, days) : DateTime(2027, 1, 3),
    dayFor: (d) => switch ((d.year, d.month)) {
      (2026, 12) when d.day <= days => day(d.day),
      (2026, 11) when previous && d.day <= 9 => day(d.day),
      _ => null,
    },
    goals: goal ? const ReportGoals(carb: 250, protein: 100, fat: 60) : null,
  );
}

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(2100, 18000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// 한글 시스템 글꼴. 테스트 기본 글꼴은 모든 글자가 1em 네모라 실제 폭과 다르다.
/// 없으면(리눅스 CI 등) 폭을 재는 테스트를 건너뛴다.
final _korean = [
  '/System/Library/Fonts/AppleSDGothicNeo.ttc',
  '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
].map(File.new).where((f) => f.existsSync()).firstOrNull;

Widget _app(Widget home, {double textScale = 1, String? font}) {
  final theme = AppTheme.light();
  return MaterialApp(
    theme: font == null
        ? theme
        : theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: font)),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale), boldText: true),
      child: child!,
    ),
    home: home,
  );
}

/// 한 쪽만 놓는다. 앞 쪽이 놓였던 자리를 물려받지 않게 쪽마다 새로 만든다.
Widget _page(FlameReportPdfPage page) => UnconstrainedBox(
  key: UniqueKey(),
  alignment: Alignment.topLeft,
  child: page,
);

final _shareButton = find.widgetWithIcon(IconButton, LucideIcons.share);

void main() {
  group('PDF로 저장', () {
    final fakePdf = Uint8List.fromList([4, 5, 6]);

    Future<void> savePdf(WidgetTester tester) async {
      await tester.tap(_shareButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PDF로 저장'));
      // 토스트가 사라질 때까지 돌리지 않게 시트가 닫힐 만큼만 기다린다.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    for (final sent in [true, false]) {
      testWidgets('두 쪽을 만들어 공유 창에 넘긴다(내보냄: $sent)', (tester) async {
        _useTallView(tester);
        final analytics = FakeAnalytics.install();
        List<Widget>? pages;
        String? madeTitle;
        Uint8List? file;
        String? name;
        Rect? from;
        await tester.pumpWidget(
          _app(
            FlameReportScreen(
              report: _report(),
              makePdf: (context, p, {required title}) async {
                pages = p;
                madeTitle = title;
                return fakePdf;
              },
              sendPdf: (pdf, {required fileName, origin}) async {
                file = pdf;
                name = fileName;
                from = origin;
                return sent;
              },
              capture: (context, image) async => fail('이미지는 찍지 않는다'),
            ),
          ),
        );
        final button = tester.getRect(_shareButton);
        await savePdf(tester);

        expect(madeTitle, '2026년 12월 리포트');
        expect(pages, hasLength(2));
        expect(file, fakePdf);
        expect(name, 'meokdeunmaldeun-report-2026-12.pdf');
        expect(from, button);
        expect(analytics.events, [
          if (sent)
            [
              'image_shared',
              {'content': 'report_pdf'},
            ],
        ]);
      });
    }

    testWidgets('만들지 못하면 PDF 문구로 알리고 다시 눌린다', (tester) async {
      _useTallView(tester);
      await tester.pumpWidget(
        _app(
          FlameReportScreen(
            report: _report(),
            makePdf: (context, pages, {required title}) async =>
                throw StateError('boom'),
            sendPdf: (pdf, {required fileName, origin}) async =>
                fail('넘기면 안 된다'),
          ),
        ),
      );
      await savePdf(tester);
      expect(find.byType(AppToastBar), findsOneWidget);
      expect(
        find.textContaining('PDF를 저장하지 못했어요. 잠시 후 다시 시도해주세요'),
        findsOneWidget,
      );
      expect(tester.widget<IconButton>(_shareButton).onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  });

  group('쪽', () {
    testWidgets('첫 쪽은 한마디와 음식, 둘째 쪽은 칼로리와 기록한 날', (tester) async {
      _useTallView(tester);
      final pages = flameReportPdfPages(_report(ongoing: true));
      for (final (page, titles) in [
        (pages[0], ['불꽃이 한마디', '탄단지 비율', '자주 먹는 음식']),
        (pages[1], ['하루 평균', '지난달과 비교', '기록한 날']),
      ]) {
        await tester.pumpWidget(_app(_page(page), textScale: 2));
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(FlameReportPdfPage)),
          const Size(595, 842),
        );
        expect(find.text('2026년 12월 리포트'), findsOneWidget);
        expect(find.text('12월 12일까지 기록'), findsOneWidget);
        expect(find.text('$appName $appTagline'), findsOneWidget);
        expect(find.text('${page.page} / 2'), findsOneWidget);
        for (final title in titles) {
          expect(find.text(title), findsWidgets, reason: title);
        }
        // 기기의 글자 크기·굵게 설정을 따르지 않는다.
        final context = tester.element(find.text('2026년 12월 리포트'));
        expect(MediaQuery.textScalerOf(context), TextScaler.noScaling);
        expect(MediaQuery.boldTextOf(context), isFalse);
      }
    });

    testWidgets('끝난 달에는 "까지 기록"을 적지 않는다', (tester) async {
      _useTallView(tester);
      await tester.pumpWidget(_app(_page(flameReportPdfPages(_report())[0])));
      expect(find.textContaining('까지 기록'), findsNothing);
    });

    testWidgets('내용이 한 쪽보다 높으면 카드를 더 줄여 쪽 번호를 덮지 않는다', (tester) async {
      _useTallView(tester);
      // 테스트 기본 글꼴은 글자가 넓어 긴 이름이 여러 줄로 늘어난다.
      final page = flameReportPdfPages(
        _report(days: 31, foods: [for (final n in _longNames) '$n $n $n']),
      )[0];
      await tester.pumpWidget(_app(_page(page)));
      expect(tester.takeException(), isNull);
      final pair = tester.getRect(find.byType(EqualHeightPair));
      expect(pair.width, lessThan(595 - 36 * 2 - 1));
      expect(pair.center.dx, closeTo(595 / 2, 0.5));
      expect(pair.bottom, lessThan(tester.getRect(find.text('1 / 2')).top));
    });

    final cases = {
      '31일': _report(days: 31),
      '31일 진행 중': _report(days: 31, ongoing: true),
      '긴 음식 이름': _report(days: 31, foods: _longNames, previous: false),
      '목표 없음·음식 둘': _report(days: 4, goal: false, foods: ['현미밥', '김치찌개']),
      '음식 이름 없음': _report(foods: const []),
      '하루': _report(days: 1, ongoing: true, previous: false),
    };
    for (final MapEntry(key: name, value: report) in cases.entries) {
      testWidgets('$name: 넘치지 않고 카드가 제목 줄과 같은 폭이다', skip: _korean == null, (
        tester,
      ) async {
        _useTallView(tester);
        await (FontLoader('KoreanTest')..addFont(
              Future.value(ByteData.sublistView(_korean!.readAsBytesSync())),
            ))
            .load();
        for (final page in flameReportPdfPages(report)) {
          await tester.pumpWidget(_app(_page(page), font: 'KoreanTest'));
          expect(tester.takeException(), isNull);
          final pair = tester.getRect(find.byType(EqualHeightPair));
          expect(pair.left, closeTo(36, 0.5), reason: '${page.page}쪽');
          expect(pair.right, closeTo(595 - 36, 0.5), reason: '${page.page}쪽');
          expect(
            pair.bottom,
            lessThan(tester.getRect(find.text('${page.page} / 2')).top),
          );
        }
      });
    }
  });

  testWidgets('나란한 두 장은 높은 쪽에 맞추고, 내용이 바뀌면 다시 맞춘다', (tester) async {
    Future<void> pump(double left, double right) => tester.pumpWidget(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 220,
          child: EqualHeightPair(
            gap: 20,
            left: ColoredBox(
              key: const ValueKey('left'),
              color: AppColors.bgSurface,
              child: SizedBox(height: left),
            ),
            right: ColoredBox(
              key: const ValueKey('right'),
              color: AppColors.bgSurface,
              child: SizedBox(height: right),
            ),
          ),
        ),
      ),
    );
    await pump(80, 200);
    expect(tester.getRect(find.byKey(const ValueKey('left'))).height, 200);
    expect(
      tester.getRect(find.byKey(const ValueKey('right'))),
      const Rect.fromLTWH(120, 0, 100, 200),
    );
    await pump(80, 60);
    expect(tester.getSize(find.byType(EqualHeightPair)).height, 80);
  });

  testWidgets('화면 밖에 그려 A4 두 쪽 PDF 로 묶고 층을 뺀다', (tester) async {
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
    final pdf = await tester.runAsync(() async {
      final made = makeFlameReportPdf(
        appContext,
        flameReportPdfPages(_report()),
        title: '2026년 12월 리포트',
      );
      await tester.pump();
      return made;
    });
    await tester.pump();
    expect(find.byType(FlameReportPdfPage), findsNothing);
    final text = latin1.decode(pdf!);
    expect(text, startsWith('%PDF'));
    expect(RegExp(r'/Type\s*/Page\b').allMatches(text), hasLength(2));
    // 595×842 를 4배로 찍는다.
    expect(RegExp(r'/Width\s+2380\b').allMatches(text), hasLength(2));
    expect(RegExp(r'/Height\s+3368\b').allMatches(text), hasLength(2));
    // 압축되어 메신저로 보내기 좋은 크기다(압축하지 않으면 약 48MB).
    expect(pdf.length, lessThan(3 * 1024 * 1024));
  });

  test('파일 이름은 영문, 달은 두 자리', () {
    expect(
      flameReportPdfFileName(DateTime(2027, 1)),
      'meokdeunmaldeun-report-2027-01.pdf',
    );
  });

  test('제목 글꼴에 열두 달 제목의 글자가 다 있다', () {
    final font = ByteData.sublistView(
      File('assets/fonts/Jua-ReportTitle.ttf').readAsBytesSync(),
    );
    final glyphs = _cmap(font);
    for (var month = 1; month <= 12; month++) {
      for (final year in [2026, 2027, 2028, 2029, 2030, 2145]) {
        for (final rune in flameReportPdfTitle(DateTime(year, month)).runes) {
          expect(glyphs, contains(rune), reason: String.fromCharCode(rune));
        }
      }
    }
  });

  testWidgets('주아 글꼴의 라이선스가 오픈소스 라이선스 목록에 실린다', (tester) async {
    registerFontLicenses();
    final jua = await tester.runAsync(
      () => LicenseRegistry.licenses
          .where((entry) => entry.packages.contains('Jua'))
          .toList(),
    );
    expect(jua, hasLength(1));
    final text = jua!.single.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('Copyright'));
    expect(text, contains('SIL OPEN FONT LICENSE'));
  });
}

/// 글꼴 파일이 가진 글자(cmap format 4).
Set<int> _cmap(ByteData font) {
  final tables = font.getUint16(4);
  for (var i = 0; i < tables; i++) {
    final record = 12 + i * 16;
    if (font.getUint32(record) != 0x636d6170) continue; // 'cmap'
    final cmap = font.getUint32(record + 8);
    for (var j = 0; j < font.getUint16(cmap + 2); j++) {
      final table = cmap + font.getUint32(cmap + 4 + j * 8 + 4);
      if (font.getUint16(table) != 4) continue;
      final count = font.getUint16(table + 6) ~/ 2;
      return {
        for (var k = 0; k < count; k++)
          for (
            var c = font.getUint16(table + 16 + count * 2 + k * 2);
            c <= font.getUint16(table + 14 + k * 2) && c != 0xffff;
            c++
          )
            c,
      };
    }
  }
  return const {};
}
