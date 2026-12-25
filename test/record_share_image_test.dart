import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_christmas.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_share_scenes.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/record_share_watermark.dart';
import 'package:cal_cal_app/record_share_winter.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  Set<RecordShareArt> arts = const {},
  bool watermark = false,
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
                arts: arts,
                watermark: watermark,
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
Future<List<Offset>> _flameInk(RecordShareStyle style) async {
  const k = 4;
  const w = 160 * k, h = 120 * k;
  final recorder = ui.PictureRecorder();
  FlameMascotPainter(
    style.flame,
    costume: style.costume,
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

  testWidgets('스토리용: 말풍선 아래끝은 몸통 아래끝에 맞고 꼬리는 손 바로 옆·눈 근처다', (tester) async {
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
    // growing 불꽃이 그림 상자(136×120)에서 몸통은 y 116 까지, 꼬리 높이의 오른쪽
    // 끝은 벌린 손(x 115)이다.
    final bodyBottom = mascot.top + mascot.height * 116 / 120;
    final handRight = mascot.left + mascot.width * 115 / 136;
    expect(bubble.bottom, moreOrLessEquals(bodyBottom, epsilon: 0.5));
    // 꼬리(몸통 쪽으로 8 튀어나온다) 끝이 손에서 조금(화면 절반 배율로 4/2) 떨어진다.
    final tailTip = bubble.left - AppSizes.bubbleTailHeight / 2;
    expect(
      tailTip - handRight,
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
    // 오늘의 불꽃이 여섯과 비밀의 불꽃이 차림.
    final flames = {
      for (final state in FlameState.values)
        state.name: RecordShareStyle(flame: state),
      for (final costume in FlameCostume.values)
        costume.name: RecordShareStyle(costume: costume),
    };
    final inks = <String, List<Offset>>{};
    setUpAll(() async {
      for (final MapEntry(:key, :value) in flames.entries) {
        inks[key] = await _flameInk(value);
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
        // 비밀의 불꽃이 차림도 그대로 넘긴다. 밝은 바탕·흰 카드 위에서는 흰
        // 소품 바깥 가장자리에 잉크 선을 두른다(onLightSurface).
        for (final costume in FlameCostume.values) {
          final style = RecordShareStyle(palette: palette, costume: costume);
          for (final shape in RecordShareShape.values) {
            await tester.pumpWidget(_app(_august(31), shape, style: style));
            final mascot = tester.widget<FlameMascot>(find.byType(FlameMascot));
            expect(mascot.costume, costume, reason: '$style $shape');
            expect(mascot.state, FlameState.growing);
            expect(
              mascot.onLightSurface,
              shape == RecordShareShape.post || palette.isLight,
              reason: '$style $shape',
            );
          }
        }
      }
    });

    for (final MapEntry(key: name, value: style) in flames.entries) {
      testWidgets('스토리용 $name: 말풍선(꼬리 포함)이 그림과 겹치지 않고 꼬리 끝은 '
          '그 높이 그림의 오른쪽에서 조금 떨어진다', (tester) async {
        await tester.pumpWidget(
          _app(_august(31), RecordShareShape.story, style: style),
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

        final ink = inks[name]!;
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

      testWidgets('눈 온 날 $name: 불꽃이와 말풍선이 다른 바탕과 같은 자리다', (tester) async {
        Future<(Rect, Rect)> rects(RecordSharePalette palette) async {
          await tester.pumpWidget(
            _app(
              _august(31),
              RecordShareShape.story,
              style: style.withPalette(palette),
              arts: const {...RecordShareArt.values},
            ),
          );
          return (
            tester.getRect(find.byType(FlameMascot)),
            _bubbleRect(tester, '8월도 잘 탔다!'),
          );
        }

        final night = await rects(RecordSharePalette.night);
        expect(await rects(RecordSharePalette.winterBlue), night);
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
          moreOrLessEquals(0, epsilon: 4),
          reason: flame.name,
        );
      }
      expect(
        (await bubbleLeft(FlameState.missedYesterday)) - growing,
        greaterThan(5),
      );
    });
  });

  group('겨울 꾸밈', () {
    const winterPalettes = [
      RecordSharePalette.winterGreen,
      RecordSharePalette.winterBurgundy,
    ];

    /// 이미지 위에 덮어 그리는 겨울 그림.
    Finder overlay<T extends CustomPainter>() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is T,
    );

    /// 게시물용 카드 둘레 전구 줄(그 크기가 카드 크기다).
    final bulbString = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is RecordShareBulbStringPainter,
    );

    for (final palette in winterPalettes) {
      testWidgets('${palette.label}: 스토리용은 가랜드·눈, 게시물용은 전구 줄·눈을 그 바탕 색으로 '
          '그린다', (tester) async {
        final style = RecordShareStyle(palette: palette);
        await tester.pumpWidget(
          _app(
            _august(31),
            RecordShareShape.story,
            style: style,
            arts: const {RecordShareArt.winter},
          ),
        );
        expect(tester.takeException(), isNull);
        final story = tester.widget<CustomPaint>(
          overlay<RecordShareWinterStoryPainter>(),
        );
        expect(
          (story.foregroundPainter! as RecordShareWinterStoryPainter).colors,
          palette.winter,
        );
        expect(bulbString, findsNothing);
        // 스토리용은 말풍선·카드 자리를 그대로 둔다.
        expect(find.text('8월도 잘 탔다!'), findsOneWidget);

        await tester.pumpWidget(
          _app(
            _august(31),
            RecordShareShape.post,
            style: style,
            arts: const {RecordShareArt.winter},
          ),
        );
        expect(tester.takeException(), isNull);
        final sprig = tester.widget<CustomPaint>(
          overlay<RecordShareCornerSprigPainter>(),
        );
        expect(
          (sprig.foregroundPainter! as RecordShareCornerSprigPainter).colors,
          palette.winter,
        );
        final post = tester.widget<CustomPaint>(
          overlay<RecordShareWinterPostPainter>(),
        );
        expect(
          (post.foregroundPainter! as RecordShareWinterPostPainter).colors,
          palette.winter,
        );
        expect(bulbString, findsOneWidget);
      });
    }

    testWidgets('꾸밈을 끄거나 겨울 바탕이 아니면 아무것도 덧그리지 않는다', (tester) async {
      for (final palette in RecordSharePalette.values) {
        for (final winter in [false, true]) {
          // 다른 계절 그림을 켜 두어도 이 꾸밈은 나오지 않는다.
          final arts = {...RecordShareArt.values};
          if (!winter) arts.remove(RecordShareArt.winter);
          if (winter && winterPalettes.contains(palette)) continue;
          for (final shape in RecordShareShape.values) {
            await tester.pumpWidget(
              _app(
                _august(31),
                shape,
                style: RecordShareStyle(palette: palette),
                arts: arts,
              ),
            );
            final reason = '${palette.label} $winter ${shape.label}';
            expect(
              overlay<RecordShareWinterStoryPainter>(),
              findsNothing,
              reason: reason,
            );
            expect(
              overlay<RecordShareWinterPostPainter>(),
              findsNothing,
              reason: reason,
            );
            expect(bulbString, findsNothing, reason: reason);
            expect(
              overlay<RecordShareCornerSprigPainter>(),
              findsNothing,
              reason: reason,
            );
          }
        }
      }
    });

    /// [month] 달(2026년)을 날마다 달성으로 채운 요약.
    MonthRecordSummary full(int month) => MonthRecordSummary.of(
      DateTime(2026, month),
      markKindFor: (_) => FlameMarkKind.big,
      today: DateTime(2026, 12, 14),
    );

    // 2026년 2월은 4주, 10월은 5주, 8월은 6주다.
    for (final (month, weeks) in [(2, 4), (10, 5), (8, 6)]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('게시물용 $weeks주 달: 카드를 86%로 줄여 위 28·아래 37을 뺀 자리 가운데에 '
            '앱 이름과 함께 두고 전구 줄이 이미지 안에 든다(글자 $scale배)', (tester) async {
          await tester.pumpWidget(
            _app(
              full(month),
              RecordShareShape.post,
              style: const RecordShareStyle(
                palette: RecordSharePalette.winterGreen,
              ),
              arts: const {RecordShareArt.winter},
              textScale: scale,
            ),
          );
          expect(tester.takeException(), isNull);
          final image = tester.getRect(find.byType(RecordShareImage));
          // 화면에는 절반으로 줄어 있다: 이미지 좌표 = 화면 거리 × 2.
          Rect logical(Rect r) => Rect.fromLTRB(
            (r.left - image.left) * 2,
            (r.top - image.top) * 2,
            (r.right - image.left) * 2,
            (r.bottom - image.top) * 2,
          );
          final card = logical(tester.getRect(bulbString));
          final name = logical(
            tester.getRect(find.text(_footer, findRichText: true)),
          );
          const contentWidth = 360 - AppSpacing.xl * 2;
          const cardWidth = contentWidth * AppSizes.shareWinterCardScale;
          const top = AppSizes.shareWinterCardTop;
          const bottom = 450 - AppSizes.shareWinterContentBottom;
          // 넘치는 6주 달만 통째로 조금 줄고, 그 밖에는 시안 폭 그대로다.
          final fit = card.width / cardWidth;
          if (weeks < 6) {
            expect(fit, moreOrLessEquals(1, epsilon: 0.001));
          } else {
            expect(fit, inInclusiveRange(0.9, 0.99));
            expect(card.top, moreOrLessEquals(top, epsilon: 0.5));
            expect(name.bottom, moreOrLessEquals(bottom, epsilon: 0.5));
          }
          expect(card.center.dx, moreOrLessEquals(180, epsilon: 0.1));
          // 카드~앱 이름 묶음이 자리 가운데에 온다.
          expect(
            card.top - top,
            moreOrLessEquals(bottom - name.bottom, epsilon: 0.5),
          );
          expect(
            name.top - card.bottom,
            moreOrLessEquals(AppSizes.shareWinterNameGap * fit, epsilon: 0.5),
          );
          // 전구 줄(카드 바깥 reach 까지)이 이미지 안에 들고 앱 이름과 닿지 않는다.
          const reach = RecordShareBulbStringPainter.reach;
          expect(card.top - reach * fit, greaterThan(0));
          expect(card.left - reach * fit, greaterThan(0));
          expect(card.bottom + reach * fit, lessThan(name.top));
        });
      }
    }

    testWidgets('게시물용: 카드가 높은 달일수록 같은 간격을 지키도록 전구가 많다', (tester) async {
      Future<int> bulbs(int month) async {
        await tester.pumpWidget(
          _app(
            full(month),
            RecordShareShape.post,
            style: const RecordShareStyle(
              palette: RecordSharePalette.winterGreen,
            ),
            arts: const {RecordShareArt.winter},
          ),
        );
        // 페인터가 받는 크기(줄이기 전 카드 크기).
        final painted = tester.getSize(bulbString);
        expect(
          painted.width,
          moreOrLessEquals(
            (360 - AppSpacing.xl * 2) * AppSizes.shareWinterCardScale,
            epsilon: 0.01,
          ),
        );
        return RecordShareBulbStringPainter.bulbCount(
          painted,
          AppRadius.xl * AppSizes.shareWinterCardScale,
        );
      }

      final four = await bulbs(2);
      final five = await bulbs(10);
      final six = await bulbs(8);
      expect(four, lessThan(five));
      expect(five, lessThan(six));
      // 시안 카드(40개) 근처.
      expect([four, five, six], everyElement(inInclusiveRange(34, 44)));
    });

    // 찍힌 그림(이미지 좌표 × 3)에서 꾸밈 자리 색을 읽는다. 마지막 값은 꾸밈을
    // 꺼도 같은 배치라 그 자리가 바탕색이어야 하는지다(게시물용은 끄면 카드가
    // 커져 자리가 달라진다).
    for (final (shape, checks) in [
      (
        RecordShareShape.story,
        <(String, Offset, Color Function(RecordSharePalette), bool)>[
          // 가랜드 첫 전구(Figma 39.5, 38 → 이미지 28, 30).
          (
            '가랜드 전구',
            const Offset(28, 30),
            (_) => AppColors.shareWinterBulb,
            true,
          ),
          // 가랜드 열매(Figma 80.19, 50.69 → 이미지 68.7, 42.7).
          ('가랜드 열매', const Offset(68.7, 42.7), (p) => p.winter!.berry, true),
          // 매단 공(294, 76, 반지름 9)의 띠와 별(262, 94).
          ('매단 공 띠', const Offset(294, 77.5), (p) => p.winter!.berry, true),
          (
            '매단 별',
            const Offset(262, 94),
            (_) => AppColors.shareWinterBulb,
            true,
          ),
          // 내리는 눈(348, 236, 반지름 3).
          ('눈송이', const Offset(348, 236), (_) => AppColors.shareSnow, true),
          // 눈밭 주인공: 초록은 사슴 이마, 버건디는 집의 둥근 창.
          (
            '왼쪽 주인공',
            const Offset(54, 571),
            (p) => p == RecordSharePalette.winterGreen
                ? AppColors.shareWinterDeer
                : AppColors.shareWinterBulb,
            true,
          ),
          // 오른쪽 주인공: 트리 꼭대기 별 / 진저브레드 사람 이마.
          (
            '트리 별',
            const Offset(317, 542.5),
            (p) => p == RecordSharePalette.winterGreen
                ? AppColors.shareWinterBulb
                : p.background,
            true,
          ),
          (
            '진저브레드 사람',
            const Offset(281, 568),
            (p) => p == RecordSharePalette.winterBurgundy
                ? AppColors.shareWinterCookie
                : p.background,
            true,
          ),
          // 바닥 눈: 뒤 언덕(위끝 592)과 앞 언덕(위끝 618) 사이, 앞 언덕 안.
          ('뒤 언덕', const Offset(250, 605), (p) => p.winter!.hill, true),
          ('앞 언덕', const Offset(250, 635), (_) => AppColors.shareSnow, true),
        ],
      ),
      (
        RecordShareShape.post,
        <(String, Offset, Color Function(RecordSharePalette), bool)>[
          // 6주 달은 묶음이 약 0.945배로 줄어 카드 위끝이 28 이다. 윗변 가운데 첫
          // 전구는 +8° 기울어 몸통 가운데가 약 (180.8, 18.8).
          (
            '카드 위 전구',
            const Offset(180.8, 18.8),
            (_) => AppColors.shareWinterBulb,
            false,
          ),
          // 내리는 눈(13, 55, 반지름 3).
          ('눈송이', const Offset(13, 55), (_) => AppColors.shareSnow, true),
          // 눈밭 주인공(6주 달에서도 자리가 그대로다): 사슴 이마 / 집의 둥근 창.
          (
            '왼쪽 주인공',
            const Offset(52, 408),
            (p) => p == RecordSharePalette.winterGreen
                ? AppColors.shareWinterDeer
                : AppColors.shareWinterBulb,
            false,
          ),
          // 오른쪽 주인공: 트리 꼭대기 별 / 진저브레드 사람 이마.
          (
            '트리 별',
            const Offset(316, 384.5),
            (p) => p == RecordSharePalette.winterGreen
                ? AppColors.shareWinterBulb
                : p.background,
            false,
          ),
          (
            '진저브레드 사람',
            const Offset(290, 405.5),
            (p) => p == RecordSharePalette.winterBurgundy
                ? AppColors.shareWinterCookie
                : p.background,
            false,
          ),
          // 바닥 눈(0.6배): 뒤 언덕 위끝 421, 앞 언덕 위끝 437.
          ('뒤 언덕', const Offset(250, 428), (p) => p.winter!.hill, false),
          ('앞 언덕', const Offset(250, 446), (_) => AppColors.shareSnow, false),
        ],
      ),
    ]) {
      testWidgets('${shape.label}: 찍힌 그림에 꾸밈이 담기고, 끄면 그 자리가 바탕색이다', (
        tester,
      ) async {
        for (final palette in winterPalettes) {
          for (final winter in [true, false]) {
            final key = GlobalKey();
            await tester.pumpWidget(
              _app(
                _august(31),
                shape,
                boundaryKey: key,
                style: RecordShareStyle(palette: palette),
                arts: winter ? const {RecordShareArt.winter} : const {},
              ),
            );
            final png = await tester.runAsync(
              () => captureRecordShareImage(key),
            );
            final pixel = (await tester.runAsync(() => _decode(png!)))!;
            for (final (name, at, color, sameWhenOff) in checks) {
              if (!winter && !sameWhenOff) continue;
              expect(
                pixel(
                  (at.dx * RecordShareShape.pixelRatio).round(),
                  (at.dy * RecordShareShape.pixelRatio).round(),
                ),
                winter ? color(palette) : palette.background,
                reason: '${palette.label} $winter $name',
              );
            }
          }
        }
      });
    }
  });

  group('눈 온 날·2027 새해 그림', () {
    /// [year]년 [month]월을 날마다 달성으로 채운 요약.
    MonthRecordSummary full(int year, int month) => MonthRecordSummary.of(
      DateTime(year, month),
      markKindFor: (_) => FlameMarkKind.big,
      today: DateTime(2028),
    );

    /// 이미지 전체를 덮는 풍경의 [back] 층.
    Finder scene<T extends CustomPainter>({required bool back}) =>
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint && (back ? w.painter : w.foregroundPainter) is T,
        );
    final snowCap = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint && w.foregroundPainter is RecordShareSnowCapPainter,
    );
    const all = {...RecordShareArt.values};
    const blue = RecordShareStyle(palette: RecordSharePalette.winterBlue);
    const dawn = RecordShareStyle(palette: RecordSharePalette.dawnViolet);

    for (final shape in RecordShareShape.values) {
      testWidgets('${shape.label}: 겨울 파랑은 앞뒤 풍경과 카드 위 눈을 그리고, 끄면 무늬가 '
          '없다', (tester) async {
        await tester.pumpWidget(
          _app(full(2026, 8), shape, style: blue, arts: all),
        );
        expect(tester.takeException(), isNull);
        for (final back in [true, false]) {
          expect(scene<RecordShareSnowDayPainter>(back: back), findsOneWidget);
          expect(scene<RecordShareNewYearPainter>(back: back), findsNothing);
        }
        expect(snowCap, findsOneWidget);

        await tester.pumpWidget(
          _app(
            full(2026, 8),
            shape,
            style: blue,
            arts: all.difference(const {RecordShareArt.snowDay}),
          ),
        );
        expect(scene<RecordShareSnowDayPainter>(back: true), findsNothing);
        expect(snowCap, findsNothing);
      });

      testWidgets('${shape.label}: 새벽 보라는 켜져 있어도 2026년 12월부터 2027년 달까지만 '
          '새해 그림을 그린다', (tester) async {
        for (final (year, month, drawn) in [
          (2026, 11, false),
          (2026, 12, true),
          (2027, 1, true),
          (2027, 12, true),
          (2028, 1, false),
        ]) {
          await tester.pumpWidget(
            _app(full(year, month), shape, style: dawn, arts: all),
          );
          expect(tester.takeException(), isNull);
          for (final back in [true, false]) {
            expect(
              scene<RecordShareNewYearPainter>(back: back),
              drawn ? findsOneWidget : findsNothing,
              reason: '$year.$month $back',
            );
          }
          expect(snowCap, findsNothing);
        }

        await tester.pumpWidget(_app(full(2027, 1), shape, style: dawn));
        expect(scene<RecordShareNewYearPainter>(back: true), findsNothing);
      });
    }

    // 4·5·6주 달. 게시물용은 카드를 줄여 아래 풍경 자리를 비운다.
    for (final (year, month, weeks) in [
      (2026, 2, 4),
      (2027, 2, 5),
      (2027, 1, 6),
    ]) {
      for (final (style, bottom) in [
        (blue, AppSizes.shareWinterContentBottom),
        if (year == 2027) (dawn, AppSizes.shareNewYearContentBottom),
      ]) {
        testWidgets('게시물용 $weeks주 달 ${style.palette.label}: 앱 이름이 아래 풍경 자리 '
            '위에 있다', (tester) async {
          await tester.pumpWidget(
            _app(
              full(year, month),
              RecordShareShape.post,
              style: style,
              arts: all,
            ),
          );
          expect(tester.takeException(), isNull);
          final image = tester.getRect(find.byType(RecordShareImage));
          final name = tester.getRect(find.text(_footer, findRichText: true));
          // 화면에는 절반으로 줄어 있다.
          expect(
            (image.bottom - name.bottom) * 2,
            greaterThanOrEqualTo(bottom - 0.01),
          );
        });
      }
    }

    testWidgets('스토리용 겨울 파랑: 카드 윗변에 눈이 쌓이고, 흰 말풍선과 흰 눈 사이에 바탕이 '
        '보인다', (tester) async {
      for (final flame in [FlameState.reached, FlameState.growing]) {
        final key = GlobalKey();
        await tester.pumpWidget(
          _app(
            full(2026, 8),
            RecordShareShape.story,
            boundaryKey: key,
            style: blue.withFlame(flame),
            arts: all,
          ),
        );
        final image = tester.getRect(find.byType(RecordShareImage));
        final bubble = _bubbleRect(tester, '8월도 잘 탔다!');
        final card = tester.getRect(snowCap);
        final png = await tester.runAsync(() => captureRecordShareImage(key));
        final pixel = (await tester.runAsync(() => _decode(png!)))!;
        // 화면 1 = 찍힌 그림 2 × 3배.
        const toPx = 2 * RecordShareShape.pixelRatio;
        Color at(double x, double y) => pixel(
          ((x - image.left) * toPx).round(),
          ((y - image.top) * toPx).round(),
        );
        // 말풍선 아래 2.5(이미지 좌표 5)까지는 폭 전체가 바탕색이다.
        for (var x = bubble.left; x <= bubble.right; x += 2) {
          expect(
            at(x, bubble.bottom + 2.5),
            blue.palette.background,
            reason: '${flame.name} $x',
          );
        }
        // 쌓인 눈은 카드 윗변 위로 올라온다.
        expect(at(card.center.dx, card.top - 1), AppColors.shareSnow);
      }
    });

    testWidgets('스토리용 새벽 보라: 해는 앱 이름 뒤 층에 그려진다', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        _app(
          full(2027, 1),
          RecordShareShape.story,
          boundaryKey: key,
          style: dawn,
          arts: all,
        ),
      );
      final png = await tester.runAsync(() => captureRecordShareImage(key));
      final pixel = (await tester.runAsync(() => _decode(png!)))!;
      expect(pixel(180 * 3, 568 * 3), AppColors.shareDawnSun);
    });

    testWidgets('찍힌 그림에 풍경이 담기고, 끄면 그 자리가 바탕색이다', (tester) async {
      // 앞 언덕(맨 아래 가운데쯤)과 그 위 하늘. 위 하늘은 켜도 바탕 그대로다.
      for (final (style, hill) in [
        (blue, AppColors.shareSnow),
        (dawn, AppColors.shareDawnHill),
      ]) {
        for (final on in [true, false]) {
          for (final shape in RecordShareShape.values) {
            final key = GlobalKey();
            await tester.pumpWidget(
              _app(
                full(2027, 1),
                shape,
                boundaryKey: key,
                style: style,
                arts: on ? all : const {},
              ),
            );
            final png = await tester.runAsync(
              () => captureRecordShareImage(key),
            );
            final pixel = (await tester.runAsync(() => _decode(png!)))!;
            final bottom = _pngSize(png!).height.toInt() - 4;
            final reason = '${style.palette.label} $on ${shape.label}';
            expect(
              pixel(540, bottom),
              on ? hill : style.palette.background,
              reason: reason,
            );
            expect(pixel(2, 2), style.palette.background, reason: reason);
          }
        }
      }
    });
  });

  group('워터마크(무료 사용자가 꾸며본 미리보기)', () {
    for (final shape in RecordShareShape.values) {
      testWidgets('${shape.label}: 바탕과 달력 카드에 모두 깔리고 배치는 그대로다', (tester) async {
        const style = RecordShareStyle(palette: RecordSharePalette.pink);
        final key = GlobalKey();
        // 6주 달은 자리에 맞게 줄어, 카드 좌표가 이미지 좌표와 다르다.
        Future<ByteData> capture() async => (await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final picture = await boundary.toImage();
          final bytes = await picture.toByteData();
          picture.dispose();
          return bytes!;
        }))!;
        Future<(ByteData, Rect)> shoot({required bool watermark}) async {
          await tester.pumpWidget(
            _app(
              _august(20),
              shape,
              boundaryKey: key,
              style: style,
              watermark: watermark,
            ),
          );
          final card = find
              .ancestor(
                of: find.text('2026년 8월'),
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is DecoratedBox &&
                      (w.decoration as BoxDecoration).color ==
                          AppColors.bgSurface,
                ),
              )
              .first;
          final image = tester.getRect(find.byType(RecordShareImage));
          final rect = tester.getRect(card).shift(-image.topLeft);
          final data = await capture();
          // 화면에는 절반으로 줄여 띄웠으니 이미지 좌표로 되돌린다.
          return (
            data,
            Rect.fromLTRB(
              rect.left * 2,
              rect.top * 2,
              rect.right * 2,
              rect.bottom * 2,
            ),
          );
        }

        final (plain, plainCard) = await shoot(watermark: false);
        expect(find.byType(RecordShareWatermark), findsNothing);
        final (marked, markedCard) = await shoot(watermark: true);
        expect(find.byType(RecordShareWatermark), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        expect(markedCard, plainCard);

        // 이미지 크기 한 장에 이어 그린 무늬. 카드 위 글자도 이 자리에 있어야 바탕의
        // 사선과 이어진다.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Center(
                child: SizedBox.fromSize(
                  size: shape.logicalSize / 2,
                  child: FittedBox(
                    child: RepaintBoundary(
                      key: key,
                      child: RecordShareWatermark(
                        color: AppColors.textStrong,
                        child: SizedBox.fromSize(size: shape.logicalSize),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final pattern = await capture();

        var onCard = 0;
        var onCardOffPattern = 0;
        var onBackground = 0;
        final width = shape.logicalSize.width.toInt();
        for (var i = 0; i < plain.lengthInBytes; i += 4) {
          if (plain.getUint32(i) == marked.getUint32(i)) continue;
          final p = i ~/ 4;
          final at = Offset(p % width + 0.5, (p ~/ width) + 0.5);
          if (!markedCard.contains(at)) {
            onBackground++;
            continue;
          }
          onCard++;
          if (pattern.getUint8(i + 3) == 0) onCardOffPattern++;
        }
        expect(onCard, greaterThan(1000));
        // 줄여 그린 글자의 가장자리만 조금 어긋난다.
        expect(onCardOffPattern / onCard, lessThan(0.05));
        expect(onBackground, greaterThan(300));
      });
    }
  });
}
