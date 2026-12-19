import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 짚는 불꽃이·돋보기 불꽃이(Figma 37절 나, 2026-12-19 확정). 아래 칸 검사는
/// 각 시안 상자 단위(짚는 156×120, 돋보기 136×132)로 적는다.

/// 시안 1을 2픽셀로 그려 칸 가운데를 읽는다.
const double _k = 2;

class _Shot {
  _Shot(this.data, this.width);
  final ByteData data;
  final int width;

  /// 시안 좌표 (x, y)가 든 칸의 ARGB. 투명이면 0.
  int at(double x, double y) {
    final i = (((y * _k).floor()) * width + (x * _k).floor()) * 4;
    final a = data.getUint8(i + 3);
    if (a == 0) return 0;
    return (a << 24) |
        (data.getUint8(i) << 16) |
        (data.getUint8(i + 1) << 8) |
        data.getUint8(i + 2);
  }
}

Future<_Shot> _render(
  WidgetTester tester,
  CustomPainter painter,
  Size box,
) async {
  final w = (box.width * _k).round();
  final h = (box.height * _k).round();
  final data = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), Size(w.toDouble(), h.toDouble()));
    final image = await recorder.endRecording().toImage(w, h);
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    return bytes;
  });
  return _Shot(data!, w);
}

const Size _pointerBox = Size(156, 120);
const Size _magnifierBox = Size(136, 132);

void main() {
  final ink = AppColors.flameInk.toARGB32();
  final white = AppColors.flameProp.toARGB32();
  final body = AppColors.flameBody.toARGB32();

  group('짚는 불꽃이', () {
    testWidgets('크기는 높이의 156/120, 안 잘린 여백은 시안 그대로', (tester) async {
      await tester.pumpWidget(
        const Center(child: FlamePointer(height: AppSizes.reportMascotHeight)),
      );
      final size = tester.getSize(find.byType(FlamePointer));
      expect(
        size.width,
        moreOrLessEquals(AppSizes.reportMascotHeight * 156 / 120),
      );
      expect(size.height, AppSizes.reportMascotHeight);
      // 가로대 왼쪽 끝(5 − 선 반 2.25), 몸통 오른쪽 끝(106 + 0.8×91.58/2).
      expect(FlamePointer.leftInset(120), moreOrLessEquals(2.75));
      expect(
        FlamePointer.rightInset(120),
        moreOrLessEquals(156 - 106 - 0.8 * 91.58 / 2),
      );
      expect(FlamePointer.floorY(120), 116);
      expect(FlamePointer.eyeY(120), moreOrLessEquals(88.21));
    });

    testWidgets('여러 크기와 두 바탕을 예외 없이 그린다', (tester) async {
      for (final h in const [24.0, 48.0, 96.0, 200.0]) {
        for (final light in const [false, true]) {
          await tester.pumpWidget(
            Center(
              child: FlamePointer(height: h, onLightSurface: light),
            ),
          );
          expect(tester.takeException(), isNull, reason: '$h $light');
        }
      }
    });

    testWidgets('밤색 바탕: 흰 종이(테두리 없음)·가로대·지시봉, 잉크 줄·안경', (tester) async {
      final d = await _render(tester, const FlamePointerPainter(), _pointerBox);
      expect(d.at(30, 92), white, reason: '종이 안');
      expect(d.at(8.6, 60), white, reason: '종이 가장자리에 테두리가 없다');
      expect(d.at(30, 36), white, reason: '가로대');
      expect(d.at(15.3, 50), ink, reason: '첫 물결 줄 시작');
      expect(d.at(62.4, 62.4), white, reason: '지시봉');
      expect(d.at(70.2, 77.6), body, reason: '지시봉 쥔 손');
      expect(d.at(103.72, 88.21), ink, reason: '왼쪽 안경테');
      expect(d.at(116.3 + 8.2, 88.21), ink, reason: '오른쪽 안경테');
      expect(d.at(95.52, 88.21), ink, reason: '안경 속 눈');
      expect(d.at(95.52 + 6.3, 88.21), body, reason: '안경알은 비어 있다');
      expect(d.at(106, 108), body, reason: '몸통(가운데 x 106)');
      expect(d.at(3, 20), 0, reason: '왼쪽 위는 비어 있다');
      expect(d.at(150, 110), 0, reason: '몸통 오른쪽은 비어 있다');
    });

    testWidgets('밝은 바탕: 가로대·지시봉은 잉크, 흰 종이에 잉크 테두리', (tester) async {
      final d = await _render(
        tester,
        const FlamePointerPainter(onLightSurface: true),
        _pointerBox,
      );
      expect(d.at(30, 92), white, reason: '종이 안');
      expect(d.at(8.6, 60), ink, reason: '종이 테두리');
      expect(d.at(30, 36), ink, reason: '가로대');
      expect(d.at(62.4, 62.4), ink, reason: '지시봉');
      expect(d.at(103.72, 88.21), ink, reason: '안경은 그대로 잉크');
    });
  });

  group('돋보기 불꽃이', () {
    testWidgets('크기는 높이의 136/132, 흔드는 축은 (68, 116)', (tester) async {
      await tester.pumpWidget(
        const Center(
          child: FlameMagnifier(height: AppSizes.reviewMagnifierHeight),
        ),
      );
      final size = tester.getSize(find.byType(FlameMagnifier));
      expect(
        size.width,
        moreOrLessEquals(AppSizes.reviewMagnifierHeight * 136 / 132),
      );
      expect(size.height, AppSizes.reviewMagnifierHeight);
      final axis = FlameMagnifier.bodyBottomAlignment.alongSize(_magnifierBox);
      expect(axis.dx, moreOrLessEquals(68));
      expect(axis.dy, moreOrLessEquals(116));
      expect(FlameMagnifier.headTop(132), moreOrLessEquals(116 - 0.8 * 108));
    });

    testWidgets('여러 크기와 두 바탕을 예외 없이 그린다', (tester) async {
      for (final h in const [24.0, 48.0, 70.4, 200.0]) {
        for (final light in const [false, true]) {
          await tester.pumpWidget(
            Center(
              child: FlameMagnifier(height: h, onLightSurface: light),
            ),
          );
          expect(tester.takeException(), isNull, reason: '$h $light');
        }
      }
    });

    testWidgets('밝은 바탕: 잉크 테·손잡이, 큰 눈, 흰 28% 렌즈, 종이가 입을 가린다', (tester) async {
      final d = await _render(
        tester,
        const FlameMagnifierPainter(onLightSurface: true),
        _magnifierBox,
      );
      expect(d.at(78.3, 88.21), ink, reason: '오른쪽 눈(자라는 중 + 8)');
      expect(d.at(58, 81.3), ink, reason: '렌즈로 커진 눈');
      expect(d.at(70.5, 80.5), ink, reason: '렌즈 테');
      expect(d.at(45.8, 93.5), ink, reason: '손잡이');
      expect(d.at(39.1, 100.94), body, reason: '돋보기 쥔 손');
      expect(d.at(98.5, 104), body, reason: '종이 쥔 손');
      // 반짝임: 렌즈 가운데에서 r 9.6, 두 끝점 사이 가운데(−132.5°).
      const a = -132.5 * math.pi / 180;
      expect(
        d.at(57.5 + 9.6 * math.cos(a), 80.5 + 9.6 * math.sin(a)),
        white,
        reason: '반짝임',
      );
      // 렌즈 안은 몸통 위에 흰색 28%를 얹은 색이다.
      final glass = Color.alphaBlend(
        AppColors.flameProp.withAlpha((0.28 * 255).round()),
        AppColors.flameBody,
      );
      final seen = Color(d.at(47.5, 80.5));
      expect((seen.r - glass.r).abs(), lessThan(0.02));
      expect((seen.g - glass.g).abs(), lessThan(0.02));
      expect((seen.b - glass.b).abs(), lessThan(0.02));
      // 종이와 줄(−4° 돌림), 테두리.
      expect(d.at(68, 114.3), white, reason: '종이 안');
      expect(d.at(68, 111.2), ink, reason: '둘째 물결 줄');
      expect(d.at(69.33, 130.3), ink, reason: '종이 아래 테두리');
      // 입 자리(자라는 중 입 + 8)는 종이 밑이다.
      expect(d.at(68, 99.5), white, reason: '입은 종이에 가린다');
      expect(d.at(5, 5), 0, reason: '왼쪽 위는 비어 있다');
    });

    testWidgets('밤색 바탕: 테·손잡이는 흰색, 종이 테두리 없음', (tester) async {
      final d = await _render(
        tester,
        const FlameMagnifierPainter(),
        _magnifierBox,
      );
      expect(d.at(70.5, 80.5), white, reason: '렌즈 테');
      expect(d.at(45.8, 93.5), white, reason: '손잡이');
      expect(d.at(69.33, 130.3), white, reason: '종이 가장자리에 테두리가 없다');
      expect(d.at(58, 81.3), ink, reason: '큰 눈은 그대로 잉크');
      expect(d.at(68, 111.2), ink, reason: '물결 줄은 그대로 잉크');
    });
  });
}
