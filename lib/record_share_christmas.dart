import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import 'record_share_drawing.dart';
import 'record_share_style.dart';
import 'theme/theme.dart';

/// 크리스마스 공유 이미지(겨울 초록·버건디, Figma 52절 646:5929)의 부품 그림과 그
/// 자리. 언덕·가랜드·눈송이와 겹치는 순서는 `record_share_winter.dart`가 정한다.
///
/// - 눈밭의 주인공: 사슴, 꾸민 트리, 선물 상자(초록) / 진저브레드 집과 사람,
///   지팡이 사탕(버건디). 원점은 모두 바닥 가운데이고 위가 음수다.
/// - 가랜드에 매단 공과 별, 가랜드 마디와 카드 모서리에 다는 잎.

/// 끝이 뾰족한 잎. ([x], [y])에서 [degrees]도 쪽으로 [length]만큼 뻗고, [width]가
/// 클수록 통통하다.
Path shareWinterLeafPath(
  double x,
  double y,
  double degrees,
  double length,
  double width,
) {
  final angle = degrees * math.pi / 180;
  final along = Offset(math.cos(angle), math.sin(angle)) * length;
  final across = Offset(-math.sin(angle), math.cos(angle)) * width * 0.62;
  final base = Offset(x, y);
  Offset p(double t, double side) => base + along * t + across * side;
  final tip = p(1, 0);
  final (a, b, c, d) = (p(.2, 1), p(.68, 1), p(.68, -1), p(.2, -1));
  return Path()
    ..moveTo(x, y)
    ..cubicTo(a.dx, a.dy, b.dx, b.dy, tip.dx, tip.dy)
    ..cubicTo(c.dx, c.dy, d.dx, d.dy, x, y)
    ..close();
}

/// 모서리를 둥글린 별.
void _star(Canvas canvas, double x, double y, double r) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final angle = -math.pi / 2 + i * math.pi / 5;
    final reach = i.isEven ? r : r / 2;
    final px = x + reach * math.cos(angle);
    final py = y + reach * math.sin(angle);
    i == 0 ? path.moveTo(px, py) : path.lineTo(px, py);
  }
  path.close();
  paintShareFill(canvas, path, AppColors.shareWinterBulb);
  paintShareStroke(canvas, path, AppColors.shareWinterBulb, r * 0.28);
}

void _roundedRect(
  Canvas canvas,
  double left,
  double top,
  double width,
  double height,
  double radius,
  Color color,
) => canvas.drawRRect(
  RRect.fromRectAndRadius(
    Rect.fromLTWH(left, top, width, height),
    Radius.circular(radius),
  ),
  Paint()..color = color,
);

void _oval(Canvas canvas, double x, double y, double rx, double ry, Color c) =>
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
      Paint()..color = c,
    );

// --- 가랜드에 매다는 것 ---

/// 줄 하나([x]의 [top]부터)에 매단 띠 두른 공. ([x], [y])는 공 가운데.
void _bauble(
  Canvas canvas,
  double x,
  double top,
  double y,
  double r,
  Color color,
  Color band,
) {
  paintShareStroke(
    canvas,
    Path()
      ..moveTo(x, top)
      ..lineTo(x, y - r - 2),
    AppColors.shareWinterLeafLight,
    1,
  );
  _roundedRect(
    canvas,
    x - 2.2,
    y - r - 2.6,
    4.4,
    3.6,
    1,
    AppColors.shareWinterBulb,
  );
  paintShareDot(canvas, x, y, r, color);
  // 아래로 휜 띠. 양끝은 공 옆선에 맞춰 자른다.
  final half = r * 0.26;
  final sag = r * 0.3;
  canvas.save();
  canvas.clipPath(
    Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)),
  );
  paintShareFill(
    canvas,
    Path()
      ..moveTo(x - r, y - half)
      ..quadraticBezierTo(x, y - half + sag, x + r, y - half)
      ..lineTo(x + r, y + half)
      ..quadraticBezierTo(x, y + half + sag, x - r, y + half)
      ..close(),
    band,
  );
  canvas.restore();
}

/// 스토리용 가랜드 아래 매단 공 넷과 별(이미지 좌표). 말풍선과 불꽃이를 피해
/// 오른쪽에 모은다.
void paintShareWinterOrnaments(Canvas canvas, RecordShareWinterColors colors) {
  const gold = AppColors.shareWinterBulb;
  const cream = AppColors.shareWinterCream;
  _bauble(canvas, 136, 42, 68, 6.5, gold, colors.berry);
  _bauble(canvas, 232, 38, 70, 7.5, colors.berry, cream);
  paintShareStroke(
    canvas,
    Path()
      ..moveTo(262, 42)
      ..lineTo(262, 85.5),
    AppColors.shareWinterLeafLight,
    1,
  );
  _star(canvas, 262, 94, 8.5);
  _bauble(canvas, 294, 44, 76, 9, gold, colors.berry);
  _bauble(canvas, 330, 30, 102, 7.5, cream, colors.berry);
}

// --- 겨울 초록: 사슴, 트리, 선물 ---

final Path _deerAntlers = parseSvgPath(
  'M-6 -48C-9 -53 -13 -56 -14.5 -63M-10.4 -54.2C-14 -54.5 -17.5 -56 -19 -59.5'
  'M6 -48C9 -53 13 -56 14.5 -63M10.4 -54.2C14 -54.5 17.5 -56 19 -59.5',
);
final Path _deerBody = parseSvgPath(
  'M-9 -27C-15 -20 -18 -9 -17 0H17C18 -9 15 -20 9 -27Z',
);
final Path _deerBelly = parseSvgPath(
  'M-5.5 -20C-8.5 -14 -9 -6 -8 0H8C9 -6 8.5 -14 5.5 -20Z',
);
final Path _deerLegs = parseSvgPath('M-8 0V-9M8 0V-9');
final Path _deerHead = parseSvgPath(
  'M0 -52C8.5 -52 13 -46.5 12.5 -39.5C12 -31 7 -24.5 0 -24.5'
  'C-7 -24.5 -12 -31 -12.5 -39.5C-13 -46.5 -8.5 -52 0 -52Z',
);
final Path _deerSmile = parseSvgPath(
  'M-2.4 -28.6C-1.2 -27.4 1.2 -27.4 2.4 -28.6',
);
final Path _deerScarfTail = parseSvgPath(
  'M4 -23L10.5 -10C11 -9 10.6 -8 9.6 -7.7L6 -6.6C5 -6.3 4.1 -6.8 3.8 -7.8'
  'L-1 -22Z',
);
final Path _deerScarf = parseSvgPath(
  'M-10.5 -27C-4 -23 4 -23 10.5 -27C12 -27.8 13.2 -26.8 13 -25.3L12.6 -22.6'
  'C12.5 -21.7 12 -21 11.2 -20.7C4 -17.4 -4 -17.4 -11.2 -20.7'
  'C-12 -21 -12.5 -21.7 -12.6 -22.6L-13 -25.3C-13.2 -26.8 -12 -27.8 -10.5 -27Z',
);

/// 목도리를 두르고 앉은 사슴(높이 64).
void _deer(Canvas canvas, double x, double base, double scale, Color nose) =>
    paintSharePlaced(canvas, x, base, () {
      const coat = AppColors.shareWinterDeer;
      const deep = AppColors.shareWinterDeerDeep;
      const light = AppColors.shareWinterDeerLight;
      const ink = AppColors.shareInkOnLight;
      paintShareStroke(canvas, _deerAntlers, deep, 2.6);
      paintShareFill(canvas, _deerBody, coat);
      paintShareFill(canvas, _deerBelly, light);
      paintShareStroke(canvas, _deerLegs, deep, 1.4);
      paintShareFill(canvas, shareWinterLeafPath(-10, -42, 200, 13, 7.5), coat);
      paintShareFill(canvas, shareWinterLeafPath(10, -42, -20, 13, 7.5), coat);
      paintShareFill(canvas, _deerHead, coat);
      _oval(canvas, 0, -31, 7.6, 6, light);
      paintShareDot(canvas, -6, -40, 1.6, ink);
      paintShareDot(canvas, 6, -40, 1.6, ink);
      _oval(canvas, 0, -34, 3.7, 3, nose);
      paintShareStroke(canvas, _deerSmile, ink, 1.1);
      paintShareFill(canvas, _deerScarfTail, AppColors.shareWinterScarfDeep);
      paintShareFill(canvas, _deerScarf, AppColors.shareWinterBulb);
    }, scale: scale);

final Path _firLower = parseSvgPath(
  'M0 -46C7 -34 18 -20 27 -13C30.5 -10 29 -6 25 -6H-25C-29 -6 -30.5 -10 -27 -13'
  'C-18 -20 -7 -34 0 -46Z',
);
final Path _firMiddle = parseSvgPath(
  'M0 -62C6 -51 14 -40 21 -34C24 -31 22.5 -27.5 19 -27.5H-19'
  'C-22.5 -27.5 -24 -31 -21 -34C-14 -40 -6 -51 0 -62Z',
);
final Path _firUpper = parseSvgPath(
  'M0 -77C4 -68 9 -60 14.5 -54.5C17 -52 16 -48.5 12.5 -48.5H-12.5'
  'C-16 -48.5 -17 -52 -14.5 -54.5C-9 -60 -4 -68 0 -77Z',
);

/// 가운데 단과 윗단이 아랫단에 드리우는 그늘.
final Path _firShade = parseSvgPath(
  'M-19 -27.5H19C16 -23.5 -16 -23.5 -19 -27.5Z',
);
final Path _firShadeUpper = parseSvgPath(
  'M-12.5 -48.5H12.5C10 -45 -10 -45 -12.5 -48.5Z',
);
final Path _firRibbon = parseSvgPath(
  'M-14 -52C-7 -49.5 4 -51.5 9.5 -59M-20.5 -31.5C-9 -28 7 -32 15.5 -40'
  'M-26.5 -10.5C-12 -7.5 10 -12.5 20 -20',
);

/// 띠와 방울, 별을 단 트리(높이 86).
void _christmasTree(
  Canvas canvas,
  double x,
  double base,
  double scale,
  RecordShareWinterColors colors,
) => paintSharePlaced(canvas, x, base, () {
  const leaf = AppColors.shareWinterLeaf;
  const shade = AppColors.shareWinterWire;
  const gold = AppColors.shareWinterBulb;
  _roundedRect(canvas, -4.5, -10, 9, 12, 0, AppColors.shareSnowTrunk);
  paintShareFill(canvas, _firLower, leaf);
  paintShareFill(canvas, _firShade, shade);
  paintShareFill(canvas, _firMiddle, leaf);
  paintShareFill(canvas, _firShadeUpper, shade);
  paintShareFill(canvas, _firUpper, leaf);
  paintShareStroke(canvas, _firRibbon, AppColors.shareWinterCream, 1.6);
  for (final (dx, dy, r, color) in [
    (1.0, -61.0, 2.4, colors.berry),
    (-9.0, -36.0, 2.8, colors.berry),
    (4.0, -42.5, 2.5, gold),
    (13.0, -32.5, 2.8, colors.berryLight),
    (-16.0, -16.5, 3.0, gold),
    (-3.0, -19.5, 3.0, colors.berryLight),
    (11.0, -10.8, 3.0, colors.berry),
    (-6.0, -55.0, 2.2, gold),
  ]) {
    paintShareDot(canvas, dx, dy, r, color);
  }
  _star(canvas, 0, -79, 6.6);
}, scale: scale);

final Path _giftBow = parseSvgPath(
  'M0 0C-2 -7 -9 -9 -9.5 -4.5C-9.8 -1 -4 0 0 0Z'
  'M0 0C2 -7 9 -9 9.5 -4.5C9.8 -1 4 0 0 0Z',
);

/// 리본 묶은 선물 상자와 눈 위 그늘.
void _gift(
  Canvas canvas,
  double x,
  double base,
  double scale, {
  required double width,
  required double height,
  required Color box,
  required Color ribbon,
  required Color shade,
}) => paintSharePlaced(canvas, x, base, () {
  _oval(canvas, 0, 0, width * 0.74, 2.7, shade);
  _roundedRect(canvas, -width / 2, -height, width, height, 2, box);
  _roundedRect(
    canvas,
    -width / 2 - 1.5,
    -height - 1,
    width + 3,
    height * 0.3,
    1.6,
    box,
  );
  _roundedRect(
    canvas,
    -width * 0.09,
    -height - 1,
    width * 0.18,
    height + 1,
    0,
    ribbon,
  );
  canvas.translate(0, -height - 1);
  paintShareFill(canvas, _giftBow, ribbon);
}, scale: scale);

// --- 겨울 버건디: 진저브레드 집과 사람, 지팡이 사탕 ---

final Path _houseWall = parseSvgPath('M-25 -36L0 -61L25 -36V0H-25Z');
final Path _houseRoof = parseSvgPath('M-31 -31.5L0 -62.5L31 -31.5');
final Path _houseIcingTop = parseSvgPath('M-31.5 -34L0 -65.5L31.5 -34');
final Path _houseIcing = parseSvgPath(
  'M-34 -34.5C-34.5 -29.5 -29.5 -28.5 -28.6 -32.5C-27.5 -31 -24.5 -32 -25 -36'
  'C-23 -33.4 -19 -35 -19.6 -40.8C-17 -39.4 -13.4 -41.4 -14.2 -46.4'
  'C-11.6 -45.2 -8.4 -47.4 -9 -51.8C-5.6 -50 -3.4 -53.4 -3 -57.4'
  'C-1.4 -54.6 1.4 -54.6 3 -57.4C3.4 -53.4 5.6 -50 9 -51.8'
  'C8.4 -47.4 11.6 -45.2 14.2 -46.4C13.4 -41.4 17 -39.4 19.6 -40.8'
  'C19 -35 23 -33.4 25 -36C24.5 -32 27.5 -31 28.6 -32.5'
  'C29.5 -28.5 34.5 -29.5 34 -34.5L0 -66Z',
);
final Path _chimneySnow = parseSvgPath(
  'M10 -70.5C10 -73 12 -74 14 -73.4C15.5 -75 18.5 -75 20 -73.2'
  'C22 -73.6 23.3 -72 23 -70C23 -67.4 20.6 -67.6 19.6 -66.4'
  'C18.4 -65 16.6 -65.2 15.8 -66.6C14 -65.4 10 -66.6 10 -70.5Z',
);
final Path _doorFrame = parseSvgPath(
  'M-6.5 0V-16C-6.5 -20.5 -3.5 -23 0 -23C3.5 -23 6.5 -20.5 6.5 -16V0Z',
);
final Path _door = parseSvgPath(
  'M-4.8 0V-15.6C-4.8 -19 -2.6 -21.2 0 -21.2C2.6 -21.2 4.8 -19 4.8 -15.6V0Z',
);
final Path _windowBars = parseSvgPath('M0 -20.4V-12.6M-3.9 -16.5H3.9');

/// 아이싱이 흘러내린 진저브레드 집(높이 74).
void _gingerbreadHouse(
  Canvas canvas,
  double x,
  double base,
  double scale,
  Color candy,
) => paintSharePlaced(canvas, x, base, () {
  const cookie = AppColors.shareWinterCookie;
  const deep = AppColors.shareWinterCookieDeep;
  const icing = AppColors.shareSnow;
  const light = AppColors.shareWinterBulb;
  _roundedRect(canvas, 12, -68, 9, 22, 0, deep);
  paintShareFill(canvas, _chimneySnow, icing);
  paintShareFill(canvas, _houseWall, cookie);
  paintShareStroke(canvas, _houseRoof, deep, 8);
  paintShareStroke(canvas, _houseIcingTop, icing, 5);
  paintShareFill(canvas, _houseIcing, icing);
  paintShareDot(canvas, 0, -41, 5.4, icing);
  paintShareDot(canvas, 0, -41, 3.7, light);
  paintShareFill(canvas, _doorFrame, icing);
  paintShareFill(canvas, _door, deep);
  paintShareDot(canvas, 2.6, -10, 1, light);
  for (final dx in const [-16.0, 16.0]) {
    _roundedRect(canvas, dx - 5.5, -22, 11, 11, 2, icing);
    _roundedRect(canvas, dx - 3.9, -20.4, 7.8, 7.8, 1, light);
    paintShareStroke(canvas, _windowBars.shift(Offset(dx, 0)), icing, 1.2);
  }
  for (final (dx, color) in [
    (-20.0, candy),
    (-12.5, AppColors.shareWinterLeaf),
    (12.5, candy),
    (20.0, AppColors.shareWinterLeaf),
  ]) {
    paintShareDot(canvas, dx, -4.5, 2, color);
  }
}, scale: scale);

final Path _gingerBody = parseSvgPath(
  'M0 -46C6.5 -46 11 -41.4 11 -35.4C11 -32.2 9.6 -29.6 7.6 -27.6'
  'C11 -27.4 14.6 -28.8 17 -29.6C20 -30.6 22.6 -28.6 22.6 -25.8'
  'C22.6 -23.6 21 -22.4 19 -21.6C15.4 -20.2 11.4 -19 9.4 -18.4'
  'C9.4 -14 11 -8.4 12.4 -4.6C13.4 -1.6 11.4 1 8.4 1C6.2 1 4.8 -0.2 4 -2.2'
  'L0 -10.4L-4 -2.2C-4.8 -0.2 -6.2 1 -8.4 1C-11.4 1 -13.4 -1.6 -12.4 -4.6'
  'C-11 -8.4 -9.4 -14 -9.4 -18.4C-11.4 -19 -15.4 -20.2 -19 -21.6'
  'C-21 -22.4 -22.6 -23.6 -22.6 -25.8C-22.6 -28.6 -20 -30.6 -17 -29.6'
  'C-14.6 -28.8 -11 -27.4 -7.6 -27.6C-9.6 -29.6 -11 -32.2 -11 -35.4'
  'C-11 -41.4 -6.5 -46 0 -46Z',
);
final Path _gingerIcing = parseSvgPath(
  'M-18.4 -29.4C-17.6 -27.6 -17.8 -25 -18.8 -23.2'
  'M18.4 -29.4C17.6 -27.6 17.8 -25 18.8 -23.2'
  'M-11.6 -5C-9.6 -5.8 -7 -5.4 -5.2 -4M11.6 -5C9.6 -5.8 7 -5.4 5.2 -4',
);
final Path _gingerSmile = parseSvgPath(
  'M-2.6 -32.4C-1.2 -31 1.2 -31 2.6 -32.4',
);
final Path _gingerTie = parseSvgPath(
  'M0 -26C-2 -28.6 -7 -29.4 -7.2 -26C-7 -22.6 -2 -23.4 0 -26'
  'C2 -28.6 7 -29.4 7.2 -26C7 -22.6 2 -23.4 0 -26Z',
);

/// 나비넥타이를 맨 진저브레드 사람(높이 47).
void _gingerbreadMan(
  Canvas canvas,
  double x,
  double base,
  double scale,
  Color tie,
) => paintSharePlaced(canvas, x, base, () {
  const icing = AppColors.shareSnow;
  const ink = AppColors.shareInkOnLight;
  paintShareFill(canvas, _gingerBody, AppColors.shareWinterCookie);
  paintShareStroke(canvas, _gingerIcing, icing, 1.5);
  paintShareDot(canvas, -4, -36.5, 1.5, ink);
  paintShareDot(canvas, 4, -36.5, 1.5, ink);
  paintShareStroke(canvas, _gingerSmile, ink, 1.2);
  paintShareFill(canvas, _gingerTie, tie);
  paintShareDot(canvas, 0, -19.4, 1.5, icing);
  paintShareDot(canvas, 0, -14.6, 1.5, icing);
}, scale: scale);

final Path _caneStick = parseSvgPath('M0 0V-32C0 -42 14 -42 14 -32');
final Path _caneStripes = parseSvgPath(
  [
    for (final y in const [-3.0, -11.0, -19.0, -27.0])
      'M-3.2 ${y + 2.2}L3.2 ${y - 2.2}V${y - 5.6}L-3.2 ${y - 1.2}Z',
    'M-2.7 -35.6L3.6 -34.4L6.2 -36.6L2.4 -41.4C0.2 -40.2 -1.8 -38.2 -2.7 -35.6Z',
    'M8.2 -42.4L8.2 -36.2C9.6 -35.6 10.4 -34.6 10.7 -33.2L16.6 -36'
        'C15 -39.6 12 -41.8 8.2 -42.4Z',
  ].join(),
);

/// 지팡이 사탕(높이 43).
void _candyCane(
  Canvas canvas,
  double x,
  double base,
  double scale,
  Color stripe,
) => paintSharePlaced(canvas, x, base, () {
  paintShareStroke(canvas, _caneStick, AppColors.shareSnow, 6.4);
  paintShareFill(canvas, _caneStripes, stripe);
}, scale: scale);

// --- 장면 ---

/// 뒤 언덕 너머의 나무들. 초록은 바탕에 가까운 짙은 나무, 버건디는 눈 덮인 나무.
void paintShareWinterTrees(
  Canvas canvas,
  RecordShareWinterColors colors, {
  required bool story,
}) {
  final (leaf, snow, trees) = switch (colors.scene) {
    RecordShareWinterScene.deerAndTree => (
      AppColors.shareWinterLeafDeep,
      null,
      story
          ? const [
              (18.0, 604.0, .72),
              (94.0, 601.0, .5),
              (262.0, 598.0, .56),
              (350.0, 596.0, .68),
            ]
          : const [
              (16.0, 428.0, .42),
              (98.0, 427.0, .34),
              (262.0, 424.0, .36),
              (349.0, 422.5, .42),
            ],
    ),
    RecordShareWinterScene.gingerbread => (
      AppColors.shareWinterWire,
      AppColors.shareSnow,
      story
          ? const [
              (12.0, 602.0, .62),
              (98.0, 600.0, .5),
              (252.0, 598.0, .46),
              (347.0, 597.0, .74),
            ]
          : const [
              (13.0, 427.0, .4),
              (94.0, 426.0, .36),
              (262.0, 423.0, .34),
              (346.0, 423.0, .48),
            ],
    ),
  };
  for (final (x, base, scale) in trees) {
    paintShareTree(canvas, x, base, scale, leaf: leaf, snow: snow);
  }
}

/// 두 언덕 사이에 선 주인공들. 앞 언덕이 발치를 덮는다.
void paintShareWinterFigures(
  Canvas canvas,
  RecordShareWinterColors colors, {
  required bool story,
}) {
  final berry = colors.berry;
  switch (colors.scene) {
    case RecordShareWinterScene.deerAndTree:
      if (story) {
        _deer(canvas, 54, 611, 1, berry);
        _christmasTree(canvas, 317, 611, .87, colors);
      } else {
        _deer(canvas, 52, 433.5, .66, berry);
        _christmasTree(canvas, 316, 432, .6, colors);
      }
    case RecordShareWinterScene.gingerbread:
      if (story) {
        _gingerbreadHouse(canvas, 54, 612.5, 1, berry);
        _gingerbreadMan(canvas, 281, 612, 1.05, berry);
        _candyCane(canvas, 313, 611, 1, berry);
      } else {
        _gingerbreadHouse(canvas, 52, 433.5, .62, berry);
        _gingerbreadMan(canvas, 290, 434, .68, berry);
        _candyCane(canvas, 315, 433, .66, berry);
      }
  }
}

/// 앞 언덕 위에 놓는 것: 트리 앞 선물 상자 둘(초록만).
void paintShareWinterForeground(
  Canvas canvas,
  RecordShareWinterColors colors, {
  required bool story,
}) {
  if (colors.scene != RecordShareWinterScene.deerAndTree) return;
  const gold = AppColors.shareWinterBulb;
  final (big, small, scale) = story
      ? (const Offset(270, 622), const Offset(292, 626), .95)
      : (const Offset(284, 440), const Offset(299, 442.5), .627);
  _gift(
    canvas,
    big.dx,
    big.dy,
    scale,
    width: 20,
    height: 16,
    box: colors.berry,
    ribbon: gold,
    shade: colors.hill,
  );
  _gift(
    canvas,
    small.dx,
    small.dy,
    scale,
    width: 16,
    height: 13,
    box: gold,
    ribbon: colors.berry,
    shade: colors.hill,
  );
}

/// 게시물용 달력 카드 오른쪽 위 모서리에 다는 잎 다발(Figma 52절 카드).
///
/// 달의 주 수에 따라 카드 자리가 바뀌므로 이미지가 아니라 카드에 그린다. 이
/// 페인터의 크기가 카드 크기이고, 다발은 카드 밖으로 조금 나간다.
class RecordShareCornerSprigPainter extends CustomPainter {
  const RecordShareCornerSprigPainter(this.colors);

  final RecordShareWinterColors colors;

  /// 다발 가운데가 카드 오른쪽 위 꼭짓점에서 왼쪽·아래로 떨어진 거리.
  static const Offset _inset = Offset(10.1, 9);
  static const double _scale = .95;

  @override
  void paint(Canvas canvas, Size size) =>
      paintSharePlaced(canvas, size.width - _inset.dx, _inset.dy, () {
        const deep = AppColors.shareWinterLeafDeep;
        const leaf = AppColors.shareWinterLeaf;
        const light = AppColors.shareWinterLeafLight;
        for (final (degrees, length, color) in const [
          (176.0, 40.0, deep),
          (150.0, 31.0, deep),
          (94.0, 40.0, deep),
          (120.0, 31.0, deep),
          (163.0, 34.0, leaf),
          (188.0, 30.0, light),
          (107.0, 34.0, light),
          (82.0, 30.0, leaf),
          (225.0, 19.0, leaf),
          (45.0, 19.0, light),
          (-42.0, 21.0, leaf),
          (-8.0, 20.0, light),
        ]) {
          paintShareFill(
            canvas,
            shareWinterLeafPath(0, 0, degrees, length, 10),
            color,
          );
        }
        paintShareDot(canvas, -19, 1, 4, AppColors.shareWinterBulb);
        paintShareDot(canvas, -1, 19, 4, AppColors.shareWinterBulb);
        paintShareDot(canvas, -5, 3, 5.6, colors.berry);
        paintShareDot(canvas, 5, -3, 5.6, colors.berryLight);
        paintShareDot(canvas, 3, 6.5, 5.6, colors.berry);
      }, scale: _scale);

  @override
  bool shouldRepaint(RecordShareCornerSprigPainter oldDelegate) =>
      oldDelegate.colors != colors;
}
