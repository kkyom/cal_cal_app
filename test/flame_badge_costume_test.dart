import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 도감 뱃지의 차려입은 불꽃이(Figma 39절 산타, 40절 눈 맞은 불꽃이). 아래 칸 검사는 불꽃이 시안 상자
/// (136×120, 몸통 가운데 x 60) 좌표로 적는다. 뱃지 원은 그 좌표로 가운데
/// (60, 60), 반지름 109다.

const int _size = 240;

/// 시안 상자 1 이 뱃지에서 차지하는 픽셀: 상자 높이 120 이 반지름의 1.1배다.
const double _scale = _size / 2 * 1.1 / 120;

Future<ByteData> _render(WidgetTester tester, FlameBadgeTile tile) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(key: key, child: tile),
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

/// 시안 좌표 (x, y)가 든 칸의 ARGB. 투명이면 0.
int _argbAt(ByteData d, double x, double y) {
  final px = (_size / 2 + (x - 60) * _scale).floor();
  final py = (_size / 2 + (y - 60) * _scale).floor();
  final i = (py * _size + px) * 4;
  final a = d.getUint8(i + 3);
  if (a == 0) return 0;
  return (a << 24) |
      (d.getUint8(i) << 16) |
      (d.getUint8(i + 1) << 8) |
      d.getUint8(i + 2);
}

void main() {
  final night = AppColors.flameNight.toARGB32();
  final body = AppColors.flameBody.toARGB32();
  final ink = AppColors.flameInk.toARGB32();
  final white = AppColors.flameProp.toARGB32();
  final red = AppColors.flameCostumeRed.toARGB32();
  final blush = AppColors.flameBlush.toARGB32();

  FlameBadgeTile tile({FlameCostume? costume, bool earned = true}) =>
      FlameBadgeTile(
        size: _size.toDouble(),
        earned: earned,
        costume: costume,
        hidden: true,
      );

  testWidgets('산타: 빨간 모자·흰 테와 방울·흰 수염·빨간 코·볼터치', (tester) async {
    final d = await _render(tester, tile(costume: FlameCostume.santa));
    expect(_argbAt(d, 60, 40), red, reason: '모자');
    expect(_argbAt(d, 60, 63), white, reason: '모자 테');
    expect(_argbAt(d, 99, 45), white, reason: '모자 방울');
    expect(_argbAt(d, 60, 80), body, reason: '테와 수염 사이 얼굴');
    expect(_argbAt(d, 49.52, 88.21), ink, reason: '왼쪽 눈');
    expect(_argbAt(d, 70.3, 88.21), ink, reason: '오른쪽 눈');
    expect(_argbAt(d, 40.5, 89.5), blush, reason: '왼쪽 볼터치');
    expect(_argbAt(d, 79.5, 89.5), blush, reason: '오른쪽 볼터치');
    expect(_argbAt(d, 59.9, 95.5), red, reason: '코');
    expect(_argbAt(d, 50, 100), white, reason: '왼쪽 콧수염');
    expect(_argbAt(d, 60, 115), white, reason: '수염 맨 아래 덩이');
    expect(_argbAt(d, 59.9, 107), ink, reason: '수염 위에 다시 그린 입');
  });

  testWidgets('산타: 수염이 몸통 옆선 밖으로 나가지 않고 좌우가 같다', (tester) async {
    final d = await _render(tester, tile(costume: FlameCostume.santa));
    // 몸통 옆선은 y 96.5 에서 x 24쯤. 그 바깥은 뱃지 바탕이다.
    expect(_argbAt(d, 21, 96.5), night);
    expect(_argbAt(d, 99, 96.5), night);
    // 맨 위 덩이(가운데 31.5 / 88.5, 반지름 7) 안쪽.
    expect(_argbAt(d, 28, 96.5), white);
    expect(_argbAt(d, 92, 96.5), white);
  });

  testWidgets('산타: 소품까지 밤색 원 안에 든다', (tester) async {
    final d = await _render(tester, tile(costume: FlameCostume.santa));
    // 원 둘레 바로 안쪽 한 바퀴는 모두 바탕색이다.
    const r = _size / 2 - 3;
    for (var deg = 0; deg < 360; deg += 5) {
      final v = Offset.fromDirection(deg * 3.141592653589793 / 180, r);
      final px = (_size / 2 + v.dx).floor();
      final py = (_size / 2 + v.dy).floor();
      final i = (py * _size + px) * 4;
      expect(
        (d.getUint8(i + 3) << 24) |
            (d.getUint8(i) << 16) |
            (d.getUint8(i + 1) << 8) |
            d.getUint8(i + 2),
        night,
        reason: '$deg도',
      );
    }
    expect(_argbAt(d, -45, -45), 0, reason: '원 밖 모서리는 비어 있다');
  });

  testWidgets('눈 맞은 불꽃이: 쌓인 눈·내리는 눈·빨간 목도리·볼터치, 얼굴은 그대로', (
    tester,
  ) async {
    final d = await _render(tester, tile(costume: FlameCostume.snow));
    expect(_argbAt(d, 66, 35), white, reason: '불꽃 끝을 덮은 눈');
    expect(_argbAt(d, 36, 66), white, reason: '왼쪽으로 늘어진 눈');
    expect(_argbAt(d, 88, 66), white, reason: '오른쪽으로 늘어진 눈');
    expect(_argbAt(d, 60, 70), body, reason: '눈 아랫선 가운데는 올라가 얼굴이 보인다');
    expect(_argbAt(d, 49.52, 88.21), ink, reason: '왼쪽 눈');
    expect(_argbAt(d, 70.3, 88.21), ink, reason: '오른쪽 눈');
    expect(_argbAt(d, 60, 100.4), ink, reason: '자라는 중 입 그대로');
    expect(_argbAt(d, 39, 90.5), blush, reason: '왼쪽 볼터치');
    expect(_argbAt(d, 81, 90.5), blush, reason: '오른쪽 볼터치');
    expect(_argbAt(d, 60, 107.4), red, reason: '목도리');
    expect(_argbAt(d, 77.5, 114), red, reason: '목도리 끝');
    expect(_argbAt(d, 106, 30), white, reason: '내리는 눈');
    expect(_argbAt(d, 22, 38), white, reason: '내리는 눈');
    expect(_argbAt(d, 100, 45), night, reason: '눈 사이는 바탕');
  });

  testWidgets('눈 맞은 불꽃이: 소품까지 밤색 원 안에 든다', (tester) async {
    final d = await _render(tester, tile(costume: FlameCostume.snow));
    const r = _size / 2 - 3;
    for (var deg = 0; deg < 360; deg += 5) {
      final v = Offset.fromDirection(deg * 3.141592653589793 / 180, r);
      final px = (_size / 2 + v.dx).floor();
      final py = (_size / 2 + v.dy).floor();
      final i = (py * _size + px) * 4;
      expect(
        (d.getUint8(i + 3) << 24) |
            (d.getUint8(i) << 16) |
            (d.getUint8(i + 1) << 8) |
            d.getUint8(i + 2),
        night,
        reason: '$deg도',
      );
    }
  });

  testWidgets('차림이 없으면 소품 없는 자라는 중 불꽃이', (tester) async {
    final d = await _render(tester, tile());
    expect(_argbAt(d, 60, 40), isNot(red));
    expect(_argbAt(d, 99, 45), night, reason: '모자 방울 자리');
    expect(_argbAt(d, 60, 115), body, reason: '수염 자리는 몸통');
  });

  testWidgets('못 모은 뱃지는 차림을 그리지 않는다', (tester) async {
    final d = await _render(
      tester,
      tile(costume: FlameCostume.santa, earned: false),
    );
    expect(_argbAt(d, 60, 40), isNot(red));
    expect(_argbAt(d, 59.9, 95.5), isNot(red));
  });
}
