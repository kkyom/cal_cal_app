import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 기록 탭 공유 이미지: 담는 것, 크기, PNG 로 찍기.

/// 이미지 아래 이름 줄: 앱 이름 + 설명.
const _footer = '$appName $appTagline';

/// 2026년 8월(6주짜리 달). 1~[days]일을 달성·근접·기록만으로 돌려 가며 기록했다.
MonthRecordSummary _august(int days) => MonthRecordSummary.of(
  DateTime(2026, 8),
  markKindFor: (d) => d.day > days
      ? FlameMarkKind.empty
      : const [
          FlameMarkKind.big,
          FlameMarkKind.small,
          FlameMarkKind.ember,
        ][d.day % 3],
  today: DateTime(2026, 12, 14),
);

/// 화면보다 큰 이미지를 시트의 미리보기처럼 절반으로 줄여 띄운다.
Widget _app(
  MonthRecordSummary summary,
  RecordShareShape shape, {
  Key? boundaryKey,
  double textScale = 1,
  RecordShareStyle style = RecordShareStyle.standard,
}) {
  final size = shape.logicalSize;
  return MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale), boldText: true),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: size.width / 2,
          height: size.height / 2,
          child: FittedBox(
            child: RepaintBoundary(
              key: boundaryKey,
              child: RecordShareImage(
                summary: summary,
                shape: shape,
                style: style,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 말풍선(꼬리를 그리는 CustomPaint) 자리.
Rect _bubbleRect(WidgetTester tester, String copy) => tester.getRect(
  find.ancestor(of: find.text(copy), matching: find.byType(CustomPaint)).first,
);

/// 크기 고정 불꽃이를 4배로 그려 칠해진 점(위젯 좌표, 상자 높이 120 기준)을 모은다.
/// 위젯 상자 밖으로 나간 소품도 담게 넓게 찍는다.
Future<List<Offset>> _flameInk(FlameState state) async {
  const k = 4;
  const w = 160 * k, h = 120 * k;
  final recorder = ui.PictureRecorder();
  FlameMascotPainter(
    state,
    fixedBodySize: true,
  ).paint(Canvas(recorder), const Size(136.0 * k, 120.0 * k));
  final image = await recorder.endRecording().toImage(w, h);
  final data = (await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  image.dispose();
  return [
    for (var y = 0; y < h; y++)
      for (var x = 0; x < w; x++)
        if (data.getUint8((y * w + x) * 4 + 3) > 0)
          Offset((x + 0.5) / k, (y + 0.5) / k),
  ];
}

/// PNG 를 풀어 (x, y) 픽셀 색을 돌려주는 함수로 바꾼다.
Future<Color Function(int x, int y)> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final width = image.width;
  final data = (await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  image.dispose();
  return (x, y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  };
}

/// PNG 머리(IHDR)에 적힌 가로·세로 픽셀 수.
Size _pngSize(Uint8List png) {
  final data = ByteData.sublistView(png);
  return Size(data.getUint32(16).toDouble(), data.getUint32(20).toDouble());
}

void main() {
  for (final shape in RecordShareShape.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('${shape.label}: 6주짜리 달도 넘치지 않고 크기가 고정이다(글자 $scale배)', (
        tester,
      ) async {
        await tester.pumpWidget(_app(_august(31), shape, textScale: scale));
        expect(tester.takeException(), isNull);
        // 기기 글자 크기와 무관하게 논리 크기가 같다.
        expect(
          tester.getSize(find.byType(RecordShareImage)),
          shape.logicalSize,
        );
        // 글자가 두 배로 커졌다면 한 줄 높이가 글자 크기의 두 배를 넘는다.
        expect(
          tester.getSize(find.text(_footer, findRichText: true)).height,
          lessThan(AppFontSize.small * 2),
        );
      });
    }
  }

  testWidgets('스토리용: 달·기록한 날·종류별 일수·불꽃이 말풍선·앱 이름을 담는다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    expect(find.text('2026년 8월'), findsOneWidget);
    expect(find.text('기록한 날 31일', findRichText: true), findsOneWidget);
    // 3으로 나눈 나머지 0(달성) 10일, 1(근접) 11일, 2(기록만) 10일.
    expect(find.text('달성 10', findRichText: true), findsOneWidget);
    expect(find.text('근접 11', findRichText: true), findsOneWidget);
    expect(find.text('기록만 10', findRichText: true), findsOneWidget);
    expect(find.text('8월도 잘 탔다!'), findsOneWidget);
    expect(find.text(_footer, findRichText: true), findsOneWidget);
    expect(find.byType(FlameMascot), findsOneWidget);
    // 요일 줄은 일요일부터.
    expect(
      tester.getRect(find.text('일')).left,
      lessThan(tester.getRect(find.text('월')).left),
    );
    // 날짜 31칸 + 범례 3칸.
    expect(find.byType(FlameMark), findsNWidgets(31 + 3));
  });

  testWidgets('기록 없는 날은 표시도 숫자도 드러내지 않는다', (tester) async {
    await tester.pumpWidget(_app(_august(3), RecordShareShape.story));
    // 기록한 3일 + 범례(하루라도 있는 종류만).
    expect(find.byType(FlameMark), findsNWidgets(3 + 3));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is FlameMark &&
            (w.kind == FlameMarkKind.empty || w.kind == FlameMarkKind.blank),
      ),
      findsNothing,
    );
    expect(find.textContaining('기록 없', findRichText: true), findsNothing);
    expect(find.textContaining('/31', findRichText: true), findsNothing);
    expect(find.textContaining('%', findRichText: true), findsNothing);
    expect(find.textContaining('kcal', findRichText: true), findsNothing);
    // 적은 달은 다짐하는 문구.
    expect(find.text('이제 진짜 불 붙인다'), findsOneWidget);
  });

  testWidgets('범례는 하루도 없는 종류를 뺀다', (tester) async {
    final summary = MonthRecordSummary.of(
      DateTime(2026, 8),
      markKindFor: (d) => d.day <= 9 ? FlameMarkKind.big : FlameMarkKind.empty,
      today: DateTime(2026, 12, 14),
    );
    await tester.pumpWidget(_app(summary, RecordShareShape.story));
    expect(find.text('달성 9', findRichText: true), findsOneWidget);
    expect(find.textContaining('근접', findRichText: true), findsNothing);
    expect(find.textContaining('기록만', findRichText: true), findsNothing);
  });

  testWidgets('게시물용: 불꽃이는 카드 머리로 들어가고 말풍선은 뺀다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.post));
    expect(tester.takeException(), isNull);
    expect(find.byType(FlameMascot), findsOneWidget);
    expect(find.text('8월도 잘 탔다!'), findsNothing);
    expect(find.text('2026년 8월'), findsOneWidget);
    expect(find.text('기록한 날 31일', findRichText: true), findsOneWidget);
    expect(find.text(_footer, findRichText: true), findsOneWidget);
  });

  testWidgets('스토리용: 내용이 위아래 안전 영역 안에 든다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    final image = tester.getRect(find.byType(RecordShareImage));
    // 화면에는 절반으로 줄어 있다.
    const inset = AppSizes.shareStorySafeInset / 2;
    final mascot = tester.getRect(find.byType(FlameMascot));
    final name = tester.getRect(find.text(_footer, findRichText: true));
    expect(mascot.top, greaterThanOrEqualTo(image.top + inset - 0.01));
    expect(name.bottom, lessThanOrEqualTo(image.bottom - inset + 0.01));
  });

  testWidgets('스토리용: 말풍선 아래끝은 몸통 아래끝에 맞고 꼬리는 몸통 바로 옆·눈 근처다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    final mascot = tester.getRect(find.byType(FlameMascot));
    final bubble = tester.getRect(
      find
          .ancestor(
            of: find.text('8월도 잘 탔다!'),
            matching: find.byType(CustomPaint),
          )
          .first,
    );
    // growing 불꽃이 그림 상자(136×120)에서 몸통은 y 116 까지, x 104.75 까지다.
    final bodyBottom = mascot.top + mascot.height * 116 / 120;
    final bodyRight = mascot.left + mascot.width * 104.75 / 136;
    expect(bubble.bottom, moreOrLessEquals(bodyBottom, epsilon: 0.5));
    // 꼬리(몸통 쪽으로 8 튀어나온다) 끝이 몸통에서 조금(화면 절반 배율로 4/2) 떨어진다.
    final tailTip = bubble.left - AppSizes.bubbleTailHeight / 2;
    expect(
      tailTip - bodyRight,
      moreOrLessEquals(AppSpacing.xxs / 2, epsilon: 1),
    );
    // 꼬리(말풍선 가운데)는 눈(y 88.21) 근처를 가리킨다. 글꼴 높이에 따라 조금 다르다.
    final eyeY = mascot.top + mascot.height * 88.21 / 120;
    expect(bubble.center.dy, moreOrLessEquals(eyeY, epsilon: 3));
  });

  testWidgets('게시물용: 불꽃이 몸통이 달 이름 윗부분부터 기록한 날 아래끝까지 온다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.post));
    final mascot = tester.getRect(find.byType(FlameMascot));
    final title = tester.getRect(find.text('2026년 8월'));
    final count = tester.getRect(find.text('기록한 날 31일', findRichText: true));
    final bodyTop = mascot.top + mascot.height * 29.75 / 120;
    final bodyBottom = mascot.top + mascot.height * 116 / 120;
    // 몸통 가운데가 글자 묶음 가운데에 온다.
    expect(
      (bodyTop + bodyBottom) / 2,
      moreOrLessEquals((title.top + count.bottom) / 2, epsilon: 0.5),
    );
    // 글자 줄 상자는 글자 모양보다 위아래로 조금 크다(글꼴마다 다르다).
    expect(bodyTop, moreOrLessEquals(title.top, epsilon: 3));
    expect(bodyBottom, moreOrLessEquals(count.bottom, epsilon: 3));
  });

  testWidgets('읽기 도구에는 이미지 속 글자를 낱낱이 읽히지 않는다', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    expect(find.bySemanticsLabel(RegExp('8월')), findsNothing);
    handle.dispose();
  });

  for (final (shape, pixels) in [
    (RecordShareShape.story, const Size(1080, 1920)),
    (RecordShareShape.post, const Size(1080, 1350)),
  ]) {
    testWidgets('${shape.label}: 줄여 보이고 있어도 ${pixels.width.toInt()}×'
        '${pixels.height.toInt()} PNG 로 찍힌다', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(_app(_august(31), shape, boundaryKey: key));
      final png = await tester.runAsync(() => captureRecordShareImage(key));
      expect(png, isNotNull);
      // PNG 서명.
      expect(png!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(_pngSize(png), pixels);
    });
  }

  testWidgets('그려지지 않은 자리를 찍으려 하면 오류를 낸다', (tester) async {
    await tester.pumpWidget(const SizedBox());
    await expectLater(captureRecordShareImage(GlobalKey()), throwsStateError);
  });

  group('꾸밈', () {
    final inks = <FlameState, List<Offset>>{};
    setUpAll(() async {
      for (final state in FlameState.values) {
        inks[state] = await _flameInk(state);
      }
    });

    for (final palette in RecordSharePalette.values) {
      testWidgets('${palette.label}: 바탕·말풍선·앱 이름이 고른 색이다', (tester) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          _app(
            _august(31),
            RecordShareShape.story,
            boundaryKey: key,
            style: RecordShareStyle(palette: palette),
          ),
        );
        expect(
          tester.widget<Text>(find.text('8월도 잘 탔다!')).style?.color,
          palette.onBubble,
        );
        final footer = tester.widget<RichText>(
          find.text(_footer, findRichText: true),
        );
        // Text.rich 는 기본 글자 모양 span 안에 우리 span 을 넣는다.
        final span = (footer.text as TextSpan).children!.single as TextSpan;
        expect(span.style?.color, palette.appName);

        // 찍힌 그림에서 바탕(왼쪽 위 모서리)과 말풍선 면(글자 왼쪽 여백)을 읽는다.
        final image = tester.getRect(find.byType(RecordShareImage));
        final bubble = _bubbleRect(tester, '8월도 잘 탔다!');
        final png = await tester.runAsync(() => captureRecordShareImage(key));
        final pixel = (await tester.runAsync(() => _decode(png!)))!;
        // 화면에는 절반으로 줄어 있으므로 화면 1 = 찍힌 그림 2 × 3배.
        const toPx = 2 * RecordShareShape.pixelRatio;
        expect(pixel(2, 2), palette.background);
        expect(
          pixel(
            ((bubble.left - image.left + 3) * toPx).round(),
            ((bubble.center.dy - image.top) * toPx).round(),
          ),
          palette.bubble,
        );
      });
    }

    testWidgets('고른 불꽃이를 크기 고정 그림으로 그리고, 밝은 바탕·흰 카드 위에서는 소품을 잉크로 그린다', (
      tester,
    ) async {
      for (final palette in RecordSharePalette.values) {
        for (final flame in FlameState.values) {
          final style = RecordShareStyle(palette: palette, flame: flame);
          await tester.pumpWidget(
            _app(_august(31), RecordShareShape.story, style: style),
          );
          var mascot = tester.widget<FlameMascot>(find.byType(FlameMascot));
          expect(mascot.state, flame);
          expect(mascot.fixedBodySize, isTrue);
          expect(mascot.onLightSurface, palette.isLight, reason: '$style');

          await tester.pumpWidget(
            _app(_august(31), RecordShareShape.post, style: style),
          );
          mascot = tester.widget<FlameMascot>(find.byType(FlameMascot));
          expect(mascot.state, flame);
          expect(mascot.fixedBodySize, isTrue);
          // 게시물용은 불꽃이가 흰 카드 머리에 있다.
          expect(mascot.onLightSurface, isTrue, reason: '$style');
        }
      }
    });

    for (final flame in FlameState.values) {
      testWidgets('스토리용 ${flame.name}: 말풍선(꼬리 포함)이 그림과 겹치지 않고 꼬리 끝은 '
          '그 높이 그림의 오른쪽에서 조금 떨어진다', (tester) async {
        await tester.pumpWidget(
          _app(
            _august(31),
            RecordShareShape.story,
            style: RecordShareStyle(flame: flame),
          ),
        );
        expect(tester.takeException(), isNull);
        final mascot = tester.getRect(find.byType(FlameMascot));
        final bubble = _bubbleRect(tester, '8월도 잘 탔다!');
        // 화면 좌표 → 불꽃이 상자 좌표(높이 120).
        final unit = mascot.height / 120;
        final toLogical = mascot.height / AppSizes.shareMascotHeight;
        final body = Rect.fromLTRB(
          (bubble.left - mascot.left) / unit,
          (bubble.top - mascot.top) / unit,
          (bubble.right - mascot.left) / unit,
          (bubble.bottom - mascot.top) / unit,
        );
        // 꼬리: 말풍선 왼쪽 끝(1 겹침)에서 왼쪽으로 튀어나온 삼각형.
        final out = (AppSizes.bubbleTailHeight - 1) * toLogical / unit;
        final half = AppSizes.bubbleTailWidth / 2 * toLogical / unit;
        final tip = Offset(body.left - out, body.center.dy);
        bool inTail(Offset p) =>
            p.dx >= tip.dx &&
            p.dx <= body.left &&
            (p.dy - tip.dy).abs() <= half * (p.dx - tip.dx) / out;

        final ink = inks[flame]!;
        final hits = ink.where((p) => body.contains(p) || inTail(p));
        expect(hits, isEmpty, reason: '말풍선에 걸린 그림 ${hits.take(3)}');

        // 꼬리가 걸치는 높이에서 그림의 오른쪽 끝.
        final right = ink
            .where((p) => (p.dy - tip.dy).abs() <= half)
            .map((p) => p.dx)
            .reduce(math.max);
        final gap = AppSpacing.xxs * toLogical / unit;
        expect(tip.dx - right, moreOrLessEquals(gap, epsilon: 1.5));
      });
    }

    testWidgets('어제 없음만 달력만큼 말풍선을 밀고, 나머지는 자라는 중과 거의 같은 자리다', (tester) async {
      Future<double> bubbleLeft(FlameState flame) async {
        await tester.pumpWidget(
          _app(
            _august(31),
            RecordShareShape.story,
            style: RecordShareStyle(flame: flame),
          ),
        );
        return _bubbleRect(tester, '8월도 잘 탔다!').left;
      }

      final growing = await bubbleLeft(FlameState.growing);
      // 화면은 절반 배율이라 1 = 실제 2.
      for (final flame in [
        FlameState.beforeRecord,
        FlameState.started,
        FlameState.reached,
        FlameState.over,
      ]) {
        expect(
          (await bubbleLeft(flame)) - growing,
          moreOrLessEquals(0, epsilon: 2.5),
          reason: flame.name,
        );
      }
      expect(
        (await bubbleLeft(FlameState.missedYesterday)) - growing,
        greaterThan(5),
      );
    });
  });
}
