import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import 'record_share_christmas.dart';
import 'record_share_drawing.dart';
import 'record_share_style.dart';
import 'theme/theme.dart';

/// 공유 이미지 크리스마스 꾸밈 그림(구독 전용, Figma 20절·52절). 겨울 초록·버건디
/// 바탕에서 Remote Config `share_winter_decor`를 켰을 때만 그린다
/// ([RecordShareArt.winter]).
///
/// - 스토리용(52절 646:5930·646:6419): 위 가랜드와 매단 장식, 눈밭 장면, 내리는 눈.
/// - 게시물용(52절 646:6134·646:6623): 달력 카드 둘레 전구 줄
///   ([RecordShareBulbStringPainter]), 카드 모서리 잎 다발
///   ([RecordShareCornerSprigPainter]), 눈밭 장면, 내리는 눈.
/// - 눈밭 장면은 바탕마다 다르다([RecordShareWinterColors.scene]). 부품 그림은
///   `record_share_christmas.dart`에 있다.
/// - 고르기 칸: 겨울 색 원 안의 땡땡이([RecordShareWinterDotsPainter]).
///
/// 좌표는 Figma 값 그대로이고(이미지 논리 크기 360 기준), 그림은 평면 도형뿐이다.

/// 흰 눈 한 송이(중심·반지름, 옅으면 흰색 70%).
typedef ShareSnowFlake = (double x, double y, double r, bool faint);

/// 내리는 눈을 이미지 좌표 그대로 찍는다.
void paintShareSnowFlakes(Canvas canvas, List<ShareSnowFlake> flakes) {
  final paint = Paint();
  for (final (x, y, r, faint) in flakes) {
    paint.color = faint ? AppColors.shareSnowFaint : AppColors.shareSnow;
    canvas.drawCircle(Offset(x, y), r, paint);
  }
}

/// 바닥 눈의 물결 언덕 한 겹([back]이면 뒤 언덕). 높이 70 판을 이미지 아래끝에
/// 붙이고, 게시물용은 세로로 0.6배 누른다.
void paintShareSnowHill(
  Canvas canvas, {
  required bool back,
  required bool story,
  required Color color,
}) {
  canvas.save();
  canvas.translate(0, story ? _storyGroundTop : _postGroundTop);
  if (!story) canvas.scale(1, _postGroundScaleY);
  canvas.drawPath(back ? _groundBack : _groundFront, Paint()..color = color);
  canvas.restore();
}

/// 눈밭 장면: 나무, 뒤 언덕(바탕마다 다른 색), 주인공, 흰 앞 언덕, 앞에 놓인 것을
/// 차례로 쌓는다.
void _paintScene(
  Canvas canvas,
  RecordShareWinterColors colors, {
  required bool story,
}) {
  paintShareWinterTrees(canvas, colors, story: story);
  paintShareSnowHill(canvas, back: true, story: story, color: colors.hill);
  paintShareWinterFigures(canvas, colors, story: story);
  paintShareSnowHill(
    canvas,
    back: false,
    story: story,
    color: AppColors.shareSnow,
  );
  paintShareWinterForeground(canvas, colors, story: story);
}

// 바닥 눈(360×70 판, 마-2 313:1589·313:1590).
final Path _groundBack = parseSvgPath(
  'M0 34C33.33 20.67 70 18.67 110 28C156.67 38.67 203.33 36.67 250 22'
  'C290 11.33 326.67 12 360 24V70H0V34Z',
);
final Path _groundFront = parseSvgPath(
  'M0 48C46.67 36 93.33 35.33 140 46C186.67 55.33 233.33 54 280 42'
  'C313.33 34 340 33.33 360 40V70H0V48Z',
);

// 가랜드(마-2 306:1590~1622). 389.1×98 판에 그린 좌표라 이미지에는 (-11.5, -8)
// 만큼 옮겨 그린다. 전구·열매 자리는 사용자가 직접 옮긴 자리다.
const Offset _garlandOrigin = Offset(-11.5, -8);
const double _garlandWireWidth = 3;
final Path _garlandWire = parseSvgPath(
  'M1.5 12C64.83 58.67 128.17 66 191.5 34C254.83 66 318.17 58.67 381.5 12',
);
final Path _garlandLeaves = parseSvgPath(
  [
    'M12.9 20C20.77 22.67 27.1 20.6 31.9 13.8C24.03 11.07 17.7 13.13 12.9 20Z',
    'M33.8 32.4C41.93 34.27 48.03 31.57 52.1 24.3C43.97 22.43 37.87 25.13 33.8 32.4Z',
    'M54.7 41.9C62.97 42.9 68.73 39.57 72 31.9C63.67 30.9 57.9 34.23 54.7 41.9Z',
    'M75.6 48.7C83.93 48.57 89.23 44.5 91.5 36.5C83.17 36.57 77.87 40.63 75.6 48.7Z',
    'M96.5 52.5C104.77 51.3 109.5 46.6 110.7 38.4C102.43 39.53 97.7 44.23 96.5 52.5Z',
    'M117.4 53.5C125.4 51.23 129.43 45.93 129.5 37.6C121.5 39.87 117.47 45.17 117.4 53.5Z',
    'M138.3 51.6C145.97 48.27 149.23 42.47 148.1 34.2C140.5 37.53 137.23 43.33 138.3 51.6Z',
    'M159.2 46.9C166.33 42.63 168.83 36.47 166.7 28.4C159.57 32.67 157.07 38.83 159.2 46.9Z',
    'M180.1 39.3C186.7 34.17 188.43 27.73 185.3 20C178.77 25.13 177.03 31.57 180.1 39.3Z',
    'M202.9 39.3C211.17 40.57 217.03 37.43 220.5 29.9C212.3 28.63 206.43 31.77 202.9 39.3Z',
    'M223.8 46.9C232.13 47.17 237.57 43.33 240.1 35.4C231.83 35.13 226.4 38.97 223.8 46.9Z',
    'M244.7 51.6C252.97 50.8 257.87 46.3 259.4 38.1C251.13 38.9 246.23 43.4 244.7 51.6Z',
    'M265.6 53.5C273.73 51.57 278 46.43 278.4 38.1C270.27 40.03 266 45.17 265.6 53.5Z',
    'M286.5 52.5C294.23 49.5 297.73 43.83 297 35.5C289.27 38.5 285.77 44.17 286.5 52.5Z',
    'M307.4 48.7C314.67 44.63 317.4 38.53 315.6 30.4C308.33 34.47 305.6 40.57 307.4 48.7Z',
    'M328.3 41.9C335.03 37.03 337 30.67 334.2 22.8C327.47 27.73 325.5 34.1 328.3 41.9Z',
    'M349.2 32.4C355.33 26.8 356.57 20.23 352.9 12.7C346.77 18.37 345.53 24.93 349.2 32.4Z',
    'M370.1 20C375.63 13.8 376.2 7.13 371.8 0C366.27 6.27 365.7 12.93 370.1 20Z',
  ].join(),
);
final Path _garlandLeavesUnder = parseSvgPath(
  [
    'M12.9 20C8.5 27.07 9.07 33.7 14.6 39.9C19 32.83 18.43 26.2 12.9 20Z',
    'M33.8 32.4C30.13 39.87 31.37 46.4 37.5 52C41.17 44.53 39.93 38 33.8 32.4Z',
    'M54.7 41.9C51.9 49.77 53.87 56.17 60.6 61.1C63.4 53.23 61.43 46.83 54.7 41.9Z',
    'M75.6 48.7C73.8 56.83 76.53 62.9 83.8 66.9C85.6 58.77 82.87 52.7 75.6 48.7Z',
    'M96.5 52.5C95.77 60.83 99.27 66.5 107 69.5C107.73 61.17 104.23 55.5 96.5 52.5Z',
    'M117.4 53.5C117.8 61.83 122.07 66.97 130.2 68.9C129.8 60.57 125.53 55.43 117.4 53.5Z',
    'M138.3 51.6C139.83 59.8 144.73 64.33 153 65.2C151.47 57 146.57 52.47 138.3 51.6Z',
    'M159.2 46.9C161.8 54.83 167.23 58.67 175.5 58.4C172.97 50.47 167.53 46.63 159.2 46.9Z',
    'M180.1 39.3C183.63 46.9 189.5 50.07 197.7 48.8C194.23 41.27 188.37 38.1 180.1 39.3Z',
    'M202.9 39.3C199.83 47.03 201.57 53.47 208.1 58.6C211.23 50.87 209.5 44.43 202.9 39.3Z',
    'M223.8 46.9C221.67 54.97 224.17 61.13 231.3 65.4C233.43 57.4 230.93 51.23 223.8 46.9Z',
    'M244.7 51.6C243.63 59.87 246.9 65.67 254.5 69C255.63 60.73 252.37 54.93 244.7 51.6Z',
    'M265.6 53.5C265.67 61.83 269.7 67.13 277.7 69.4C277.63 61.07 273.6 55.77 265.6 53.5Z',
    'M286.5 52.5C287.7 60.77 292.43 65.47 300.7 66.6C299.5 58.4 294.77 53.7 286.5 52.5Z',
    'M307.4 48.7C309.67 56.7 314.97 60.73 323.3 60.8C321.03 52.8 315.73 48.77 307.4 48.7Z',
    'M328.3 41.9C331.5 49.63 337.27 53 345.6 52C342.33 44.33 336.57 40.97 328.3 41.9Z',
    'M349.2 32.4C353.27 39.67 359.37 42.37 367.5 40.5C363.43 33.23 357.33 30.53 349.2 32.4Z',
    'M370.1 20C374.9 26.8 381.23 28.87 389.1 26.2C384.3 19.33 377.97 17.27 370.1 20Z',
  ].join(),
);

/// 앞잎 사이를 채우는 짙은 뒷잎이 나는 자리: 줄 위의 점과 그 자리 줄의 기울기(도).
/// 한 자리에서 위아래로 한 장씩, 앞잎과 반대쪽으로 눕는다.
const List<(double, double, double)> _garlandBackLeafSpots = [
  (12.24, 19.54, 33.7),
  (32.89, 31.91, 28.0),
  (53.54, 41.50, 21.6),
  (74.20, 48.29, 14.7),
  (94.85, 52.30, 7.2),
  (115.50, 53.52, -0.5),
  (136.15, 51.95, -8.2),
  (156.81, 47.60, -15.6),
  (177.46, 40.45, -22.5),
  (202.24, 39.05, 23.5),
  (222.89, 46.64, 16.7),
  (243.54, 51.44, 9.4),
  (264.20, 53.46, 1.7),
  (284.85, 52.68, -6.0),
  (305.50, 49.12, -13.5),
  (326.15, 42.77, -20.6),
  (346.81, 33.63, -27.0),
  (367.46, 21.70, -32.8),
];
const double _garlandBackLeafTilt = 118;
final Path _garlandBackLeaves = () {
  final path = Path();
  for (final (x, y, slope) in _garlandBackLeafSpots) {
    for (final tilt in const [-_garlandBackLeafTilt, _garlandBackLeafTilt]) {
      path.addPath(shareWinterLeafPath(x, y, slope + tilt, 19, 8), Offset.zero);
    }
  }
  return path;
}();

/// 가운데 마디의 잎 다발: 방향(도), 길이, 밝은 잎인지.
const Offset _garlandKnot = Offset(191.7, 37);
const List<(double, double, bool)> _garlandKnotLeaves = [
  (-148, 22, false),
  (-32, 22, false),
  (90, 27, false),
  (163, 25, true),
  (17, 25, true),
  (125, 25, true),
  (55, 25, true),
];

/// 가랜드 위 동그라미: 전구와 열매. Figma 의 그리기 순서 그대로다.
enum _GarlandDot { bulb, berry, berryLight }

const List<(double, double, double, _GarlandDot)> _garlandDots = [
  (39.5, 38, 5, _GarlandDot.bulb),
  (120.5, 56.42, 5, _GarlandDot.bulb),
  (80.19, 50.69, 6.5, _GarlandDot.berry),
  (87.19, 45.69, 6.5, _GarlandDot.berryLight),
  (228, 49.5, 5, _GarlandDot.bulb),
  (330.5, 44, 5, _GarlandDot.bulb),
  (276.4, 52.74, 6.5, _GarlandDot.berry),
  (286.74, 58.84, 6.5, _GarlandDot.berry),
  (285.63, 48.9, 6.5, _GarlandDot.berryLight),
  (6.5, 14, 5.5, _GarlandDot.berry),
  (20, 25.5, 5.5, _GarlandDot.berryLight),
  (191, 32.5, 5.5, _GarlandDot.berry),
  (199, 38.5, 5.5, _GarlandDot.berryLight),
  (354, 32.5, 5.5, _GarlandDot.berry),
  (376.5, 14, 5.5, _GarlandDot.berryLight),
  (185, 38.5, 5.5, _GarlandDot.berryLight),
];

/// 스토리용 바닥 눈의 위끝(높이 70 판이 이미지 아래끝에 붙는다).
const double _storyGroundTop = 570;

/// 스토리용 내리는 눈(52절 647:6316). 매단 장식과 눈밭 주인공을 비켜 놓는다.
const List<ShareSnowFlake> _storyFlakes = [
  (12, 118, 3, true),
  (212, 82, 2.5, true),
  (12, 300, 2.5, true),
  (348, 236, 3, false),
  (11, 452, 3, false),
  (349, 404, 2.5, true),
  (346, 132, 2.5, true),
  (112, 574, 2.5, true),
  (236, 576, 3, false),
  (18, 536, 3, false),
  (180, 582, 2.5, true),
  (344, 524, 2.5, true),
];

/// 게시물용 바닥 눈: 스토리용 언덕을 세로로 0.6배 눌러(높이 42) 이미지 아래끝에
/// 붙인다(바-1 353:1874).
const double _postGroundTop = 408;
const double _postGroundScaleY = 0.6;

/// 게시물용 내리는 눈(52절 647:6420): 가장자리에만 10송이.
const List<ShareSnowFlake> _postFlakes = [
  (13, 55, 3, false),
  (346.5, 86.5, 2.5, true),
  (14.5, 152.5, 2.5, true),
  (348, 199, 3, false),
  (12, 253, 3, false),
  (348.5, 294.5, 2.5, true),
  (15.5, 342.5, 2.5, true),
  (346, 360, 3, false),
  (112, 421, 2.5, true),
  (242, 419, 2.5, false),
];

/// 스토리용(360×640) 크리스마스 그림: 위 가랜드와 매단 장식, 눈밭 장면, 내리는 눈.
/// 이미지 위에 덮어 그린다(Figma 에서도 꾸밈이 내용 위 층이다).
class RecordShareWinterStoryPainter extends CustomPainter {
  const RecordShareWinterStoryPainter(this.colors);

  final RecordShareWinterColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // 가랜드 잎과 나무가 이미지 밖으로 새지 않게 자른다.
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / AppSizes.shareImageWidth);

    paintShareWinterOrnaments(canvas, colors);
    canvas.save();
    canvas.translate(_garlandOrigin.dx, _garlandOrigin.dy);
    paintShareFill(canvas, _garlandBackLeaves, AppColors.shareWinterLeafDeep);
    canvas.drawPath(
      _garlandWire,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _garlandWireWidth
        ..strokeCap = StrokeCap.round
        ..color = AppColors.shareWinterWire,
    );
    canvas.drawPath(_garlandLeaves, Paint()..color = AppColors.shareWinterLeaf);
    canvas.drawPath(
      _garlandLeavesUnder,
      Paint()..color = AppColors.shareWinterLeafLight,
    );
    for (final (degrees, length, light) in _garlandKnotLeaves) {
      paintShareFill(
        canvas,
        shareWinterLeafPath(
          _garlandKnot.dx,
          _garlandKnot.dy,
          degrees,
          length,
          11,
        ),
        light ? AppColors.shareWinterLeafLight : AppColors.shareWinterLeaf,
      );
    }
    final dot = Paint();
    for (final (x, y, r, kind) in _garlandDots) {
      dot.color = switch (kind) {
        _GarlandDot.bulb => AppColors.shareWinterBulb,
        _GarlandDot.berry => colors.berry,
        _GarlandDot.berryLight => colors.berryLight,
      };
      canvas.drawCircle(Offset(x, y), r, dot);
    }
    canvas.restore();

    _paintScene(canvas, colors, story: true);
    paintShareSnowFlakes(canvas, _storyFlakes);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RecordShareWinterStoryPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

/// 게시물용(360×450) 크리스마스 그림: 눈밭 장면과 내리는 눈. 카드 둘레 전구 줄과
/// 모서리 잎 다발은 카드를 따라가야 해서 [RecordShareBulbStringPainter]와
/// [RecordShareCornerSprigPainter]가 따로 그린다.
class RecordShareWinterPostPainter extends CustomPainter {
  const RecordShareWinterPostPainter(this.colors);

  final RecordShareWinterColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / AppSizes.shareImageWidth);
    _paintScene(canvas, colors, story: false);
    paintShareSnowFlakes(canvas, _postFlakes);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RecordShareWinterPostPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

/// 둥근 네모 가장자리를 윗변 가운데에서 시작해 시계 방향으로 잰 길이로 따라간다.
class _RoundedEdge {
  _RoundedEdge(this.rect, double radius)
    : r = math.min(radius, math.min(rect.width, rect.height) / 2);

  final Rect rect;
  final double r;

  double get _arc => math.pi * r / 2;
  double get _top => rect.width - 2 * r;
  double get _side => rect.height - 2 * r;

  double get length => 2 * (_top + _side) + 4 * _arc;

  /// 가장자리 위 [s] 자리의 점과 바깥쪽 법선 각도(라디안, 화면 좌표).
  (Offset, double) at(double s) {
    s %= length;
    // 윗변 오른쪽 반 → 오른쪽 위 모서리 → 오른쪽 변 → … → 윗변 왼쪽 반.
    final segments = <(double, (Offset, double) Function(double))>[
      (_top / 2, (t) => (Offset(rect.center.dx + t, rect.top), -math.pi / 2)),
      (
        _arc,
        (t) => _corner(Offset(rect.right - r, rect.top + r), -math.pi / 2, t),
      ),
      (_side, (t) => (Offset(rect.right, rect.top + r + t), 0)),
      (_arc, (t) => _corner(Offset(rect.right - r, rect.bottom - r), 0, t)),
      (_top, (t) => (Offset(rect.right - r - t, rect.bottom), math.pi / 2)),
      (
        _arc,
        (t) => _corner(Offset(rect.left + r, rect.bottom - r), math.pi / 2, t),
      ),
      (_side, (t) => (Offset(rect.left, rect.bottom - r - t), math.pi)),
      (_arc, (t) => _corner(Offset(rect.left + r, rect.top + r), math.pi, t)),
      (_top / 2, (t) => (Offset(rect.left + r + t, rect.top), -math.pi / 2)),
    ];
    for (final (len, point) in segments) {
      if (s <= len) return point(s);
      s -= len;
    }
    return segments.last.$2(segments.last.$1);
  }

  (Offset, double) _corner(Offset center, double start, double t) {
    final angle = start + (r == 0 ? 0 : t / r);
    return (center + Offset(math.cos(angle), math.sin(angle)) * r, angle);
  }
}

/// 게시물용 겨울 달력 카드 둘레의 전구 줄(바-1 354:1763, 구슬 전구 사진 기준).
///
/// 카드 가장자리를 따라 물결치는 전선과 바깥을 향한 동그란 전구를 같은 간격으로
/// 그린다. 첫 전구는 윗변 가운데이고 전구는 번갈아 ±8° 기운다. 시안 카드
/// (268.6×342.1, 모서리 20.7)에서 Figma 전구 40개 자리와 0.01 안쪽으로 같고,
/// 카드 높이가 달마다 달라도 간격을 지키도록 전구 수를 늘리고 줄인다(앱 달력의
/// 4·5·6주 카드는 시안보다 낮거나 높아 약 36·39·41개).
/// 이 페인터의 크기가 카드 크기이고, 전구는 카드 바깥 [reach]까지 그린다.
class RecordShareBulbStringPainter extends CustomPainter {
  const RecordShareBulbStringPainter({required this.radius});

  /// 카드 모서리 반지름.
  final double radius;

  /// 전선 가운데가 카드 가장자리에서 떨어진 거리와 물결 높이(±).
  static const double _wireOffset = 2.5;
  static const double _wireWave = 1;
  static const double _wireWidth = 1.5;

  /// 전선을 이어 그리는 간격(가장자리 길이).
  static const double _wireStep = 1.5;

  /// 가장자리 길이로 잰 전구 사이 간격. 시안 카드 둘레가 꼭 40개다.
  static const double _bulbSpacing = 29.65;
  static const double _bulbTilt = 8 * math.pi / 180;

  /// 소켓(전선 쪽, 길이 2.2 × 폭 4)과 몸통(타원 반지름 길이 4.3 × 폭 3.7).
  /// 소켓 밑동은 전선 물결의 바깥 끝(가장자리 바깥 3.5)에 닿는다.
  static const double _socketLength = 2.2;
  static const double _socketWidth = 4;
  static const double _socketRadius = 0.8;
  static const double _bodyRadiusAlong = 4.3;
  static const double _bodyRadiusAcross = 3.7;
  static const double _bodyCenterFromSocket = 5.1;

  /// 전구 줄이 카드 바깥으로 나가는 거리(몸통 끝까지, 약 14).
  static const double reach =
      _wireOffset +
      _wireWave +
      _socketLength / 2 +
      _bodyCenterFromSocket +
      _bodyRadiusAlong;

  /// 이 둘레에 놓을 전구 수.
  @visibleForTesting
  static int bulbCount(Size size, double radius) => math.max(
    4,
    (_RoundedEdge(Offset.zero & size, radius).length / _bulbSpacing).round(),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final edge = _RoundedEdge(Offset.zero & size, radius);
    final count = bulbCount(size, radius);
    final period = edge.length / count;

    // 전선: 전구 자리에서 바깥으로 가장 멀다.
    final wire = Path();
    final steps = (edge.length / _wireStep).ceil();
    for (var i = 0; i <= steps; i++) {
      final s = edge.length * i / steps;
      final (point, normal) = edge.at(s);
      final offset =
          _wireOffset + _wireWave * math.cos(2 * math.pi * s / period);
      final p = point + Offset(math.cos(normal), math.sin(normal)) * offset;
      i == 0 ? wire.moveTo(p.dx, p.dy) : wire.lineTo(p.dx, p.dy);
    }
    wire.close();
    canvas.drawPath(
      wire,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _wireWidth
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.shareWinterWire,
    );

    final socket = Paint()..color = AppColors.shareWinterWire;
    final body = Paint()..color = AppColors.shareWinterBulb;
    for (var k = 0; k < count; k++) {
      final (point, normal) = edge.at(k * period);
      final base =
          point +
          Offset(math.cos(normal), math.sin(normal)) *
              (_wireOffset + _wireWave);
      canvas.save();
      canvas.translate(base.dx, base.dy);
      // +x 가 전구가 향하는 쪽(바깥에서 번갈아 ±8°).
      canvas.rotate(normal + (k.isEven ? _bulbTilt : -_bulbTilt));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: const Offset(_socketLength / 2, 0),
            width: _socketLength,
            height: _socketWidth,
          ),
          const Radius.circular(_socketRadius),
        ),
        socket,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(_socketLength / 2 + _bodyCenterFromSocket, 0),
          width: _bodyRadiusAlong * 2,
          height: _bodyRadiusAcross * 2,
        ),
        body,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RecordShareBulbStringPainter oldDelegate) =>
      oldDelegate.radius != radius;
}

/// 고르기 칸의 겨울 색 원 안 땡땡이(Figma 308:1589): 지름 36 원 안에 엇갈린 흰
/// 점 12개(가로 간격 12, 줄 간격 6, 점 지름 3.6). 원 가장자리에 걸리는 점은 뺐다.
class RecordShareWinterDotsPainter extends CustomPainter {
  const RecordShareWinterDotsPainter();

  static const double _dotRadius = 1.8;

  /// 36 원 판 좌표.
  static const List<Offset> _dots = [
    Offset(12, 6),
    Offset(24, 6),
    Offset(6, 12),
    Offset(18, 12),
    Offset(30, 12),
    Offset(12, 18),
    Offset(24, 18),
    Offset(6, 24),
    Offset(18, 24),
    Offset(30, 24),
    Offset(12, 30),
    Offset(24, 30),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / AppSizes.sharePickerSwatch;
    final paint = Paint()..color = AppColors.shareSnow;
    for (final dot in _dots) {
      canvas.drawCircle(dot * scale, _dotRadius * scale, paint);
    }
  }

  @override
  bool shouldRepaint(RecordShareWinterDotsPainter oldDelegate) => false;
}
