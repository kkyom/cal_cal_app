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

/// 가장자리 선 바깥의 바탕까지 보도록 그림 둘레에 바탕을 둔다.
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
  final gold = AppColors.flameCostumeGold.toARGB32();
  final white = AppColors.flameProp.toARGB32();

  testWidgets('산타: 밝은 바탕에서는 흰 소품과 금색 바깥 가장자리에 잉크 선, 얼굴 위는 그대로', (tester) async {
    final d = await _render(tester, FlameCostume.santa, onLight: true);
    // 모자 방울(가운데 (104.5, 45.5), 반지름 9): 안은 흰색, 바깥 0.75 는 잉크.
    expect(_argbAt(d, 104.5, 45.5), white, reason: '모자 방울');
    expect(_argbAt(d, 114.25, 45.5), ink, reason: '모자 방울 오른쪽 가장자리');
    expect(_argbAt(d, 116.5, 45.5), pink, reason: '선 바깥은 바탕');
    // 모자 테 왼쪽 끝(가운데 (31.5, 65.5), 반지름 7.5)은 몸통 밖으로 나간다.
    expect(_argbAt(d, 23.25, 65.5), ink, reason: '모자 테 왼쪽 가장자리');
    // 반짝임(가운데 (13, 60), 반지름 5)의 오목한 옆: 안은 금색, 바깥은 잉크.
    expect(_argbAt(d, 13, 60), gold, reason: '반짝임');
    expect(_argbAt(d, 13, 54.25), ink, reason: '반짝임 위 꼭지 바깥');
    // 몸통 위(모자 테와 털 깃 사이 얼굴)에는 선이 없다.
    expect(_argbAt(d, 60, 80), body, reason: '얼굴');
    expect(_argbAt(d, 60, 74.5), body, reason: '모자 테 바로 아래 얼굴');
  });

  testWidgets('눈 맞은 불꽃이: 밝은 바탕에서는 내리는 눈 둘레에 잉크 선', (tester) async {
    final d = await _render(tester, FlameCostume.snow, onLight: true);
    // 눈송이(가운데 (106, 30), 반지름 4).
    expect(_argbAt(d, 106, 30), white, reason: '눈송이');
    expect(_argbAt(d, 110.75, 30), ink, reason: '눈송이 오른쪽 가장자리');
    expect(_argbAt(d, 113, 30), pink, reason: '선 바깥은 바탕');
  });

  testWidgets('기본 불꽃이: 몸통과 얼굴만 있고 볼터치와 손이 없다', (tester) async {
    for (final onLight in [true, false]) {
      final d = await _render(tester, FlameCostume.plain, onLight: onLight);
      expect(_argbAt(d, 49.5, 88), ink, reason: '왼쪽 눈');
      expect(_argbAt(d, 70.3, 88), ink, reason: '오른쪽 눈');
      // 새 자라는 중 그림의 볼터치(60±21.2, 94.4)와 손(19·101, 89) 자리.
      expect(_argbAt(d, 38.8, 94.4), body, reason: '왼쪽 볼');
      expect(_argbAt(d, 81.2, 94.4), body, reason: '오른쪽 볼');
      expect(_argbAt(d, 17, 89), pink, reason: '왼손');
      expect(_argbAt(d, 103, 89), pink, reason: '오른손');
    }
  });

  testWidgets('어두운 바탕(밝은 바탕 아님)에서는 원래 그림 그대로 선이 없다', (tester) async {
    final santa = await _render(tester, FlameCostume.santa, onLight: false);
    expect(_argbAt(santa, 114.25, 45.5), pink, reason: '모자 방울 바깥');
    expect(_argbAt(santa, 23.25, 65.5), pink, reason: '모자 테 바깥');
    expect(_argbAt(santa, 13, 54.25), pink, reason: '반짝임 바깥');
    final snow = await _render(tester, FlameCostume.snow, onLight: false);
    expect(_argbAt(snow, 110.75, 30), pink, reason: '눈송이 바깥');
  });
}
