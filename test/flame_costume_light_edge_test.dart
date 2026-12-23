import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 공유 이미지의 차림 불꽃이(Figma 42절 라). 밝은 바탕에서는 흰 소품이 바탕에
/// 닿는 바깥 가장자리에만 잉크 선(시안 1.5)을 두르고, 몸통 위에는 선이 없다.
/// 검사 칸은 불꽃이 시안 상자(136×120, 몸통 가운데 x 60) 좌표로 적는다.

/// 시안 상자 1 이 차지하는 픽셀.
const double _scale = 2;
const double _height = 120 * _scale;

/// 수염 맨 아래 덩이가 상자 바닥 밑으로 나가서, 그림 둘레에 바탕을 둔다.
const double _margin = 20;
const double _width = 136 * _scale + _margin * 2;
const double _tall = _height + _margin * 2;

Future<ByteData> _render(
  WidgetTester tester,
  FlameCostume costume, {
  required bool onLight,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(
        key: key,
        child: Container(
          width: _width,
          height: _tall,
          color: AppColors.sharePink,
          padding: const EdgeInsets.all(_margin),
          child: FlameMascot(
            state: FlameState.growing,
            costume: costume,
            height: _height,
            onLightSurface: onLight,
          ),
        ),
      ),
    ),
  );
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    return bytes;
  });
  return data!;
}

/// 시안 좌표 (x, y)가 든 칸의 ARGB. 몸통 가운데(60)가 그림 폭 가운데에 온다.
int _argbAt(ByteData d, double x, double y) {
  final px = (_width / 2 + (x - 60) * _scale).floor();
  final py = (_margin + y * _scale).floor();
  final i = (py * _width.toInt() + px) * 4;
  return (d.getUint8(i + 3) << 24) |
      (d.getUint8(i) << 16) |
      (d.getUint8(i + 1) << 8) |
      d.getUint8(i + 2);
}

void main() {
  final pink = AppColors.sharePink.toARGB32();
  final body = AppColors.flameBody.toARGB32();
  final ink = AppColors.flameInk.toARGB32();
  final white = AppColors.flameProp.toARGB32();

  testWidgets('산타: 밝은 바탕에서는 방울·수염 바깥 가장자리에 잉크 선, 얼굴 위는 그대로', (tester) async {
    final d = await _render(tester, FlameCostume.santa, onLight: true);
    // 방울(가운데 (99, 45), 반지름 7.5): 안은 흰색, 바깥 0.75 는 잉크.
    expect(_argbAt(d, 99, 45), white, reason: '방울');
    expect(_argbAt(d, 107.25, 45), ink, reason: '방울 오른쪽 가장자리');
    expect(_argbAt(d, 109.5, 45), pink, reason: '선 바깥은 바탕');
    // 수염 맨 아래 덩이(가운데 (60, 112.5), 반지름 9.5)는 몸통 바닥 밑으로 나간다.
    expect(_argbAt(d, 60, 121), white, reason: '수염 맨 아래');
    expect(_argbAt(d, 60, 122.75), ink, reason: '수염 아래 가장자리');
    // 몸통 위(모자 테와 수염 사이 얼굴)에는 선이 없다.
    expect(_argbAt(d, 60, 80), body, reason: '얼굴');
  });

  testWidgets('눈 맞은 불꽃이: 밝은 바탕에서는 내리는 눈 둘레에 잉크 선', (tester) async {
    final d = await _render(tester, FlameCostume.snow, onLight: true);
    // 눈송이(가운데 (106, 30), 반지름 4).
    expect(_argbAt(d, 106, 30), white, reason: '눈송이');
    expect(_argbAt(d, 110.75, 30), ink, reason: '눈송이 오른쪽 가장자리');
    expect(_argbAt(d, 113, 30), pink, reason: '선 바깥은 바탕');
  });

  testWidgets('어두운 바탕(밝은 바탕 아님)에서는 원래 그림 그대로 선이 없다', (tester) async {
    final santa = await _render(tester, FlameCostume.santa, onLight: false);
    expect(_argbAt(santa, 107.25, 45), pink, reason: '방울 바깥');
    expect(_argbAt(santa, 60, 122.75), pink, reason: '수염 아래 바깥');
    final snow = await _render(tester, FlameCostume.snow, onLight: false);
    expect(_argbAt(snow, 110.75, 30), pink, reason: '눈송이 바깥');
  });
}
