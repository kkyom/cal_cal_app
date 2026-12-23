import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 도감의 기록한 날 뱃지(Figma 43절 589:2980). 칸 검사는 불꽃이 시안 상자
/// (136×120, 몸통 가운데 x 60) 좌표로 적는다. 뱃지 원은 그 좌표로 가운데
/// (60, 60), 반지름 109다.

const int _size = 240;

/// 숫자 띠가 타일 아래로 넘친 부분까지 담는 높이.
const int _tall = 280;

/// 시안 상자 1 이 뱃지에서 차지하는 픽셀: 상자 높이 120 이 반지름의 1.1배다.
const double _scale = _size / 2 * 1.1 / 120;

Future<ByteData> _render(
  WidgetTester tester,
  int days, {
  bool earned = true,
  double progress = 0,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox(
            width: _size.toDouble(),
            height: _tall.toDouble(),
            child: Align(
              alignment: Alignment.topCenter,
              child: FlameBadgeTile(
                size: _size.toDouble(),
                earned: earned,
                recordDays: days,
                progress: progress,
              ),
            ),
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

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  final night = AppColors.flameNight.toARGB32();
  final body = AppColors.flameBody.toARGB32();
  final ink = AppColors.flameInk.toARGB32();
  final blush = AppColors.flameBlush.toARGB32();
  final white = AppColors.flameProp.toARGB32();
  final gold = AppColors.flameBandGold.toARGB32();
  final stone = AppColors.flameScene.toARGB32();

  testWidgets('여섯 단계 모두 얼굴이 장작에 가리지 않고 볼터치가 있다', (tester) async {
    for (final (days, scale, bottom) in const [
      (7, 0.82, 102.0),
      (15, 0.92, 101.0),
      (30, 1.0, 99.0),
      (60, 1.0, 99.0),
      (100, 1.0, 99.0),
      (365, 1.0, 99.0),
    ]) {
      final d = await _render(tester, days);
      final k = scale / 0.8;
      for (final side in const [-1, 1]) {
        expect(
          _argbAt(d, 60 + side * 11 * k, bottom - 29.5 * k),
          ink,
          reason: '$days일 눈',
        );
        expect(
          _argbAt(d, 60 + side * 21.5 * k, bottom - 24.6 * k),
          blush,
          reason: '$days일 볼터치',
        );
      }
      expect(_argbAt(d, 60, bottom - 17.6 * k), ink, reason: '$days일 입');
    }
  });

  testWidgets('단계마다 하나씩 는다: 장작 → 돌 → 마시멜로 → 고리', (tester) async {
    final d7 = await _render(tester, 7);
    expect(_argbAt(d7, 60, 113), night, reason: '7일은 장작이 없다');
    final d15 = await _render(tester, 15);
    expect(_argbAt(d15, 60, 105), AppColors.flameWood.toARGB32());
    expect(_argbAt(d15, 23, 92), body, reason: '장작에 걸친 손');
    final d30 = await _render(tester, 30);
    expect(_argbAt(d30, 75, 113), AppColors.flameWood.toARGB32());
    expect(_argbAt(d30, 0, 106), night, reason: '30일은 돌이 없다');
    final d60 = await _render(tester, 60);
    expect(_argbAt(d60, 0, 106), stone);
    expect(_argbAt(d60, 118, 47), night, reason: '60일은 마시멜로가 없다');
    final d100 = await _render(tester, 100);
    expect(_argbAt(d100, 0, 106), stone);
    expect(_argbAt(d100, 118, 47), white, reason: '마시멜로');
    expect(_argbAt(d100, 16, 2), gold, reason: '불티');
    final d365 = await _render(tester, 365);
    expect(_argbAt(d365, 118, 47), white, reason: '마시멜로');
    expect(_argbAt(d365, 44.3, -30.6), gold, reason: '고리의 불티');
    expect(_argbAt(d365, 75.7, -26), body, reason: '고리의 꼬마 불꽃');
  });

  testWidgets('숫자 띠: 단계마다 면 색이 다르고 타일 아래로 조금 넘친다', (tester) async {
    for (final (days, face) in const [
      (7, AppColors.flameBody),
      (15, AppColors.flameBody),
      (30, AppColors.flameBandBronze),
      (60, AppColors.flameCushion),
      (100, AppColors.flameBandGold),
      (365, AppColors.flameProp),
    ]) {
      final d = await _render(tester, days);
      // 테스트 글꼴의 숫자는 y 136~174 를 네모로 채운다. 면 색은 그 위에서 본다.
      expect(_argbAt(d, 60, 132.5), face.toARGB32(), reason: '$days일');
      expect(_argbAt(d, 60, 173.5), isNot(0), reason: '$days일 아래로 넘침');
      expect(_argbAt(d, 60, 180), 0, reason: '$days일 띠 밖');
    }
    final year = await _render(tester, 365);
    expect(_argbAt(year, 60, 129.5), gold, reason: '365일 띠의 금색 테');
  });

  testWidgets('못 모은 뱃지: 모은 뒤와 같은 자리에 회색 띠, 모닥불은 없다', (tester) async {
    final d = await _render(tester, 60, earned: false, progress: 0.6);
    final grey = AppColors.flameEmptyDot.toARGB32();
    expect(_argbAt(d, 60, 132.5), grey, reason: '회색 띠');
    expect(_argbAt(d, 60, 65), grey, reason: '실루엣');
    expect(_argbAt(d, 0, 106), AppColors.flameEmptyTile.toARGB32());
  });

  testWidgets('못 모은 실루엣도 단계만큼 자란다', (tester) async {
    // 30일 몸통에만 드는 자리(실루엣은 테 안쪽이라 0.861배로 그린다).
    const y = 60 + (5 - 60) * 0.861;
    const x = 60 + (68 - 60) * 0.861;
    final grey = AppColors.flameEmptyDot.toARGB32();
    final d7 = await _render(tester, 7, earned: false);
    expect(_argbAt(d7, x, y), AppColors.flameEmptyTile.toARGB32());
    final d30 = await _render(tester, 30, earned: false);
    expect(_argbAt(d30, x, y), grey);
  });

  testWidgets('날 수나 글꼴이 바뀌면 다시 그린다', (tester) async {
    Future<CustomPainter> painter(int days, String font) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DefaultTextStyle(
            style: TextStyle(fontFamily: font),
            child: FlameBadgeTile(size: 72, earned: true, recordDays: days),
          ),
        ),
      );
      return tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(FlameBadgeTile),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!;
    }

    final a = await painter(30, 'A');
    expect((await painter(30, 'A')).shouldRepaint(a), isFalse);
    expect((await painter(60, 'A')).shouldRepaint(a), isTrue);
    expect((await painter(30, 'B')).shouldRepaint(a), isTrue);
  });

  test('띠 숫자는 면과 4.5:1 넘게 대비된다', () {
    for (final (face, digits) in const [
      (AppColors.flameBody, AppColors.flameInk),
      (AppColors.flameBandBronze, AppColors.onFlameBandBronze),
      (AppColors.flameCushion, AppColors.onFlameBandSilver),
      (AppColors.flameBandGold, AppColors.onFlameBandGold),
      (AppColors.flameProp, AppColors.onFlameBandYear),
      (AppColors.flameEmptyDot, AppColors.flameNight),
    ]) {
      expect(_contrast(face, digits), greaterThan(4.5), reason: '$face');
    }
  });
}
