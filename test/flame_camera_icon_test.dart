import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 홈 '사진으로 기록' 배너의 불꽃이 카메라(Figma 29절 B): 분석 중 화면에서
/// 불꽃이가 드는 카메라를 손 없이, 기울이지 않고 그린다. 아래 칸 검사는 카메라
/// 시안 단위(몸체 가운데가 원점, 몸체 폭 34)로 적는다.

/// 몸체 폭 34의 두 배로 그려 칸 가운데를 읽는다.
const int _w = 68;
const int _h = 51;

Future<ByteData> _render(WidgetTester tester) async {
  final data = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    const FlameCameraIconPainter().paint(
      Canvas(recorder),
      Size(_w.toDouble(), _h.toDouble()),
    );
    final image = await recorder.endRecording().toImage(_w, _h);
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
  final px = ((x + 17) * 2).floor();
  final py = ((y + 14.5) * 2).floor();
  final i = (py * _w + px) * 4;
  final a = d.getUint8(i + 3);
  if (a == 0) return 0;
  return (a << 24) |
      (d.getUint8(i) << 16) |
      (d.getUint8(i + 1) << 8) |
      d.getUint8(i + 2);
}

void main() {
  final ink = AppColors.flameInk.toARGB32();
  final white = AppColors.flameProp.toARGB32();

  testWidgets('기본 크기는 폭 30, 높이 22.5(몸체 34 : 25.5)', (tester) async {
    await tester.pumpWidget(const Center(child: FlameCameraIcon()));
    expect(
      tester.getSize(find.byType(FlameCameraIcon)),
      Size(
        AppSizes.photoBannerCamera,
        AppSizes.photoBannerCamera / FlameCameraIcon.aspectRatio,
      ),
    );
  });

  testWidgets('잉크 몸체·뷰파인더, 흰 렌즈 테·반짝임·플래시', (tester) async {
    final d = await _render(tester);
    expect(_argbAt(d, -10, 5), ink, reason: '몸체');
    expect(_argbAt(d, -6, -12.5), ink, reason: '뷰파인더 혹');
    expect(_argbAt(d, 8.5, 0.5), white, reason: '렌즈 테');
    expect(_argbAt(d, 1, 1.5), ink, reason: '렌즈');
    expect(_argbAt(d, 3.8, -1.3), white, reason: '반짝임');
    expect(_argbAt(d, -12, -5.5), white, reason: '플래시');
    expect(_argbAt(d, 8, -13), 0, reason: '혹 오른쪽은 비어 있다');
  });

  testWidgets('손이 없고 기울이지 않는다', (tester) async {
    final d = await _render(tester);
    // 10° 기울이면 x ±10 에서 윗선·아랫선이 1.7쯤 오르내려 한쪽이 빈다.
    for (final x in const [-10.0, 10.0]) {
      expect(_argbAt(d, x, -10.5), ink, reason: '윗선 안쪽 x $x');
      expect(_argbAt(d, x, 10.5), ink, reason: '아랫선 안쪽 x $x');
    }
    expect(_argbAt(d, -14, -12), 0, reason: '몸체 윗선 위 왼쪽');
    expect(_argbAt(d, 14, -12), 0, reason: '몸체 윗선 위 오른쪽');
    // 소품 카메라는 몸체 왼쪽 아래를 몸통색 손이 감싼다. 아이콘에는 없다.
    final body = AppColors.flameBody.toARGB32();
    for (var y = -14.0; y < 11; y += 0.5) {
      for (var x = -17.0; x < 17; x += 0.5) {
        expect(_argbAt(d, x, y), isNot(body), reason: '($x, $y)');
      }
    }
  });
}
