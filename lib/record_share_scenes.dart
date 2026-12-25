import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import 'record_share_style.dart';
import 'record_share_winter.dart';
import 'theme/theme.dart';

/// 공유 이미지 풍경 그림 둘(구독 전용). 그릴지는 [RecordSharePalette.artFor]가
/// 정한다.
///
/// - 눈 온 날(겨울 파랑, Figma 44절 618:4060): 구름, 눈 덮인 나무, 눈사람, 썰매,
///   달력 카드 위에 쌓인 눈([RecordShareSnowCapPainter]). 크리스마스가 지나도 쓰게
///   가랜드·전구와 빨강·초록은 넣지 않는다.
/// - 2027 새해(새벽 보라, Figma 46절 620:4176): 해돋이, 연, 0이 양인 2027.
///
/// 좌표는 Figma 값 그대로이고(이미지 논리 크기 360 기준), 그림은 평면 도형뿐이다.
/// 달력·글자에 가려도 되는 것(구름, 해, 연)은 내용 뒤, 나머지는 내용 위에 그린다.

/// 풍경 한 층. [back]이면 내용 뒤, 아니면 내용 위다.
abstract class _ScenePainter extends CustomPainter {
  const _ScenePainter({required this.story, required this.back});

  /// 스토리용(360×640)인지. 아니면 게시물용(360×450).
  final bool story;
  final bool back;

  void paintBack(Canvas canvas);
  void paintFront(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // 구름처럼 이미지 밖으로 걸친 그림이 새지 않게 자른다.
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / AppSizes.shareImageWidth);
    back ? paintBack(canvas) : paintFront(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.runtimeType != runtimeType ||
      oldDelegate.story != story ||
      oldDelegate.back != back;
}

void _fill(Canvas canvas, Path path, Color color) =>
    canvas.drawPath(path, Paint()..color = color);

void _dot(Canvas canvas, double x, double y, double r, Color color) =>
    canvas.drawCircle(Offset(x, y), r, Paint()..color = color);

void _stroke(Canvas canvas, Path path, Color color, double width) =>
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );

/// [draw]의 원점을 ([x], [y])로 옮기고 [scale]배, [degrees]도(시계 방향)로 그린다.
void _place(
  Canvas canvas,
  double x,
  double y,
  void Function() draw, {
  double scale = 1,
  double scaleY = 1,
  double degrees = 0,
}) {
  canvas.save();
  canvas.translate(x, y);
  if (degrees != 0) canvas.rotate(degrees * math.pi / 180);
  canvas.scale(scale, scale * scaleY);
  draw();
  canvas.restore();
}

final Path _cloudPath = parseSvgPath(
  'M14 40C5 40 0 34 0 28C0 21 5 16 12 16C14 6 23 0 33 0C43 0 51 5 54 14'
  'C57 12 60 11 64 11C72 11 78 17 79 24C86 24 91 28 91 33C91 37 87 40 82 40Z',
);

void _cloud(Canvas canvas, double x, double y, double scale, Color color) =>
    _place(canvas, x, y, () => _fill(canvas, _cloudPath, color), scale: scale);

// --- 눈 온 날 ---

final Path _treeLower = parseSvgPath(
  'M0 -44C4 -36 13 -22 19 -13C21 -10 19 -7 16 -7H-16C-19 -7 -21 -10 -19 -13'
  'C-13 -22 -4 -36 0 -44Z',
);
final Path _treeUpper = parseSvgPath(
  'M0 -62C3 -62 14 -42 15.5 -37C16.5 -33.5 14 -32 11 -32H-11'
  'C-14 -32 -16.5 -33.5 -15.5 -37C-14 -42 -3 -62 0 -62Z',
);
final Path _treeSnow = parseSvgPath(
  'M0 -62C2 -62 7.5 -53 10.5 -46.5C8.5 -43.5 6 -44 4.5 -46.5'
  'C2.5 -43 -1 -42.5 -3 -46C-5 -43 -8.5 -43.5 -10.5 -46.5C-7.5 -53 -2 -62 0 -62Z'
  'M-13.5 -22C-11.5 -25 -9.5 -28.5 -8 -32H8C9.5 -28.5 11.5 -25 13.5 -22'
  'C11 -18.5 8 -19 6 -22C4 -18 -1 -17.5 -3.5 -21.5C-6 -18 -11 -18.5 -13.5 -22Z',
);

/// 눈 덮인 나무(높이 62). ([x], [base])는 밑동 가운데.
void _tree(Canvas canvas, double x, double base, double scale) =>
    _place(canvas, x, base, () {
      canvas.drawRect(
        const Rect.fromLTWH(-3, -10, 6, 12),
        Paint()..color = AppColors.shareSnowTrunk,
      );
      _fill(canvas, _treeLower, AppColors.shareSnowTree);
      _fill(canvas, _treeUpper, AppColors.shareSnowTree);
      _fill(canvas, _treeSnow, AppColors.shareSnow);
    }, scale: scale);

final Path _snowmanArms = parseSvgPath(
  'M-19 -24C-25 -27 -30 -31 -35 -38M-29.5 -31.8L-36 -31.5'
  'M19 -24C25 -26 30 -29 35 -34M30 -29.5L36.5 -28',
);
final Path _snowmanHat = parseSvgPath(
  'M-14.5 -58C-14.5 -67 -8.5 -72 0 -72C8.5 -72 14.5 -67 14.5 -58Z',
);
final Path _snowmanNose = parseSvgPath(
  'M-1.5 -47.5L-10 -44.5C-11 -44 -10.5 -43 -9.5 -43.2L-0.8 -44.2Z',
);
final Path _scarfTail = parseSvgPath(
  'M5 -36L14 -20.5C14.6 -19.4 14.2 -18.2 13 -17.8L8.5 -16.2'
  'C7.4 -15.8 6.3 -16.3 5.9 -17.4L0 -35Z',
);
final Path _scarf = parseSvgPath(
  'M-13.5 -41.5C-6 -36.5 6 -36.5 13.5 -41.5C15 -42.3 16.5 -41.2 16.3 -39.6'
  'L15.9 -36.8C15.8 -35.9 15.3 -35.2 14.5 -34.8C5.5 -30.5 -5.5 -30.5 -14.5 -34.8'
  'C-15.3 -35.2 -15.8 -35.9 -15.9 -36.8L-16.3 -39.6'
  'C-16.5 -41.2 -15 -42.3 -13.5 -41.5Z',
);

/// 눈덩이 오른쪽 그늘(초승달): [from]에서 [to]까지 바깥 호로 내려갔다가 조금 더
/// 큰 원의 호로 돌아온다.
Path _crescent(Offset from, Offset to, double outer, double inner) => Path()
  ..moveTo(from.dx, from.dy)
  ..arcToPoint(to, radius: Radius.circular(outer))
  ..arcToPoint(from, radius: Radius.circular(inner), clockwise: false)
  ..close();

final Path _snowmanShade = Path()
  ..addPath(
    _crescent(const Offset(13.5, -38.4), const Offset(-6, 0.17), 22, 24),
    Offset.zero,
  )
  ..addPath(
    _crescent(const Offset(9.5, -63.2), const Offset(-4, -36.02), 15.5, 17.5),
    Offset.zero,
  );

/// 눈사람(높이 77). ([x], [base])는 몸통 아래 가운데이고 아래쪽은 앞 언덕에 묻힌다.
void _snowman(Canvas canvas, double x, double base, double scale) =>
    _place(canvas, x, base, () {
      const ink = AppColors.shareInkOnLight;
      const scarf = AppColors.shareSnowScarf;
      _stroke(canvas, _snowmanArms, AppColors.shareSnowWoodDeep, 2.4);
      _dot(canvas, 0, -21, 22, AppColors.shareSnow);
      _dot(canvas, 0, -51, 15.5, AppColors.shareSnow);
      _fill(canvas, _snowmanShade, AppColors.shareSnowShade);
      _dot(canvas, 0, -73, 4, scarf);
      _fill(canvas, _snowmanHat, ink);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-16.5, -60.5, 33, 6),
          const Radius.circular(3),
        ),
        Paint()..color = scarf,
      );
      _dot(canvas, -6, -49.5, 1.7, ink);
      _dot(canvas, 5, -49.5, 1.7, ink);
      _fill(canvas, _snowmanNose, AppColors.shareSnowCarrot);
      _fill(canvas, _scarfTail, AppColors.shareSnowScarfDeep);
      _fill(canvas, _scarf, scarf);
      _dot(canvas, -2, -23, 1.7, ink);
      _dot(canvas, -2, -14, 1.7, ink);
    }, scale: scale);

final Path _sledRope = parseSvgPath(
  'M-33 -19C-41 -14 -47 -9 -48 -3C-48.5 0 -46 1 -43 0.5',
);
final Path _sledLegs = parseSvgPath('M-15 -2V-15M17 -2V-15');
final Path _sledRunner = parseSvgPath(
  'M33 -1.5H-19C-29 -1.5 -36 -7 -36 -14.5C-36 -20.5 -28.5 -21.5 -27.5 -16',
);
final Path _sledSnow = parseSvgPath(
  'M-20 -21C-20 -25 -16 -25.5 -12 -25C-7 -27.5 0 -27 4 -25.3'
  'C10 -27 17 -26.5 20 -24.8C24 -25.3 27 -24 27 -21Z',
);
final Path _sledTracks = parseSvgPath(
  'M341 610C349 609.5 355 610 362 611.5M337 615C347 614.5 355 615 362 616.5',
);

/// 앞이 왼쪽인 썰매와 오른쪽으로 난 자국.
void _sled(Canvas canvas) {
  _stroke(canvas, _sledTracks, AppColors.shareWinterHillOnBlue, 2);
  _place(
    canvas,
    304,
    612,
    () {
      _stroke(canvas, _sledRope, AppColors.shareSnowWoodDeep, 1.6);
      _stroke(canvas, _sledLegs, AppColors.shareSnowWoodDeep, 3.6);
      _stroke(canvas, _sledRunner, AppColors.shareInkOnLight, 3.4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-27, -21, 60, 6.5),
          const Radius.circular(3.25),
        ),
        Paint()..color = AppColors.shareSnowWood,
      );
      _fill(canvas, _sledSnow, AppColors.shareSnow);
    },
    scale: 0.92,
    degrees: -3,
  );
}

/// 내리는 눈(중심·반지름, 옅으면 흰색 70%). 말풍선이 가장 길 때(오른쪽 끝 262)와
/// 불꽃이 소품이 닿는 자리는 비운다.
const List<ShareSnowFlake> _snowDayStoryFlakes = [
  (236, 72, 3, false),
  (300, 104, 4, false),
  (338, 72, 2.5, true),
  (288, 124, 2.5, true),
  (12, 118, 3, true),
  (12, 300, 2.5, true),
  (348, 236, 3, false),
  (11, 452, 3, false),
  (349, 404, 2.5, true),
  (14, 546, 2.5, true),
  (300, 548, 3, false),
  (120, 22, 3, false),
  (206, 46, 2.5, true),
  (84, 58, 2.5, true),
  (24, 14, 2.5, true),
  (12, 210, 2.5, false),
  (349, 320, 2.5, false),
  (130, 580, 2.5, true),
  (214, 574, 3, false),
];
const List<ShareSnowFlake> _snowDayPostFlakes = [
  (13, 55, 3, false),
  (346.5, 86.5, 2.5, true),
  (14.5, 152.5, 2.5, true),
  (348, 199, 3, false),
  (12, 253, 3, false),
  (348.5, 294.5, 2.5, true),
  (15.5, 342.5, 2.5, true),
  (346, 352, 3, false),
  (90, 408, 2.5, true),
  (268, 402, 3, false),
  (24, 14, 2.5, true),
  (330, 16, 3, false),
  (200, 9, 2.5, true),
];

/// 눈 온 날(Figma 44-1 618:4067, 44-2 618:4261). 바닥이 낮은 게시물용은 썰매를
/// 뺀다.
class RecordShareSnowDayPainter extends _ScenePainter {
  const RecordShareSnowDayPainter({required super.story, required super.back});

  @override
  void paintBack(Canvas canvas) {
    if (!story) return;
    _cloud(canvas, -28, 22, 1, AppColors.shareSnowCloud);
    _cloud(canvas, 262, 40, 1.15, AppColors.shareSnowCloud);
    _cloud(canvas, 150, 6, 0.55, AppColors.shareSnowCloud);
  }

  @override
  void paintFront(Canvas canvas) {
    if (story) {
      _tree(canvas, 103, 602, 0.62);
      _tree(canvas, 262, 596, 0.72);
      _tree(canvas, 342, 592, 0.86);
    } else {
      _tree(canvas, 300, 423, 0.6);
      _tree(canvas, 335, 427, 0.8);
    }
    paintShareSnowHill(
      canvas,
      back: true,
      story: story,
      color: AppColors.shareWinterHillOnBlue,
    );
    story ? _snowman(canvas, 50, 614, 0.96) : _snowman(canvas, 48, 436, 0.72);
    paintShareSnowHill(
      canvas,
      back: false,
      story: story,
      color: AppColors.shareSnow,
    );
    if (story) _sled(canvas);
    paintShareSnowFlakes(
      canvas,
      story ? _snowDayStoryFlakes : _snowDayPostFlakes,
    );
  }
}

/// 달력 카드 위에 쌓인 눈(Figma 44-1 618:4550). 카드 폭에 맞춰 늘고 줄며, 카드
/// 양옆으로 6.5, 위로 약 17(낮은 눈은 7)까지 나간다. 달의 주 수에 따라 카드 자리가 바뀌므로
/// 이미지가 아니라 카드의 `foregroundPainter`로 그린다.
class RecordShareSnowCapPainter extends CustomPainter {
  const RecordShareSnowCapPainter({required this.lift, this.low = false});

  /// 카드 머리 글자에 닿지 않게 위로 올리는 정도(카드 폭 312 기준).
  final double lift;

  /// 위에 말풍선이 있어 눈을 낮게 쌓을지(스토리용).
  final bool low;

  /// 시안 카드(24, 144) 312 폭.
  static const double _cardWidth = 312;
  static const Offset _cardOrigin = Offset(24, 144);

  static final Path _cap = parseSvgPath(
    'M18 160C15 147 25 137 42 138C62 131 92 134 112 138C146 131 184 135 206 139'
    'C236 132 272 133 296 137C304 136 312 136 320 138C336 139 345 147 342 160'
    'C341 168 330 168 328 160C326 153 318 152 312 154C300 158 294 153 284 152'
    'C272 151 270 158 258 158C246 158 244 152 232 152C204 152 200 155 186 154'
    'C172 153 170 159 156 159C142 159 142 152 128 152C108 152 104 155 90 154'
    'C78 153 74 157 64 157C54 157 50 152 42 153C35 154 33 157 32 163'
    'C31 170 20 169 18 160Z',
  );

  /// 스토리용의 낮은 눈: [_cap]에서 카드 윗변 위쪽만 0.65배로 눌렀다. 말풍선이 카드
  /// 가까이 있어, 높으면 흰 눈과 흰 말풍선이 붙어 보인다.
  static final Path _lowCap = parseSvgPath(
    'M18 160C15 148.1 25 141.6 42 142.2C62 137.7 92 139.6 112 142.2'
    'C146 137.7 184 140.2 206 142.8C236 138.3 272 138.9 296 141.6'
    'C304 140.9 312 140.9 320 142.2C336 142.8 345 148.1 342 160'
    'C341 168 330 168 328 160C326 153 318 152 312 154C300 158 294 153 284 152'
    'C272 151 270 158 258 158C246 158 244 152 232 152C204 152 200 155 186 154'
    'C172 153 170 159 156 159C142 159 142 152 128 152C108 152 104 155 90 154'
    'C78 153 74 157 64 157C54 157 50 152 42 153C35 154 33 157 32 163'
    'C31 170 20 169 18 160Z',
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _cardWidth);
    canvas.translate(-_cardOrigin.dx, -_cardOrigin.dy - lift);
    // 흰 카드와 갈리게 아래로 2.5 옅은 그늘을 둔다.
    final cap = low ? _lowCap : _cap;
    _fill(canvas, cap.shift(const Offset(0, 2.5)), AppColors.shareSnowShade);
    _fill(canvas, cap, AppColors.shareSnow);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RecordShareSnowCapPainter oldDelegate) =>
      oldDelegate.lift != lift || oldDelegate.low != low;
}

// --- 2027 새해 ---

final Path _digitTwo = parseSvgPath(
  'M-10.5 -32C-10.5 -38.5 -6 -42 0.5 -42C7 -42 11.5 -38 11.5 -32'
  'C11.5 -24.5 3 -17 -10.5 -4.5H12',
);
final Path _digitSeven = parseSvgPath('M-11.5 -42H11.5C4 -31 0 -19 -1.5 -4.5');
final Path _sheepLegs = parseSvgPath('M-6 -5V-1.5M6 -5V-1.5');
final Path _sheepEars = parseSvgPath(
  'M-9 -26.5C-13 -29.5 -17.5 -28.5 -18.5 -25.5C-16.5 -22.5 -12 -22 -9 -23.5Z'
  'M9 -26.5C13 -29.5 17.5 -28.5 18.5 -25.5C16.5 -22.5 12 -22 9 -23.5Z',
);
final Path _sheepSmile = parseSvgPath('M-1.8 -18.5C-1 -17.3 1 -17.3 1.8 -18.5');

/// 숫자 0 자리에 선 양: 둥근 털이 0의 획, 얼굴이 0의 안쪽이다.
void _sheep(Canvas canvas) {
  const wool = AppColors.shareSnow;
  const face = AppColors.shareDawnSheepFace;
  const ink = AppColors.shareInkOnLight;
  _stroke(canvas, _sheepLegs, face, 4);
  const curls = 11;
  for (var i = 0; i < curls; i++) {
    final a = -math.pi / 2 + 2 * math.pi * i / curls;
    _dot(canvas, 13.2 * math.cos(a), -24.5 + 16.2 * math.sin(a), 6.2, wool);
  }
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(0, -24.5), width: 28, height: 34),
    Paint()..color = wool,
  );
  _fill(canvas, _sheepEars, face);
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(0, -22.5), width: 18, height: 22),
    Paint()..color = face,
  );
  _dot(canvas, -4, -32, 4.2, wool);
  _dot(canvas, 4, -32, 4.2, wool);
  _dot(canvas, 0, -33.5, 4.2, wool);
  _dot(canvas, -3.7, -22.5, 1.4, ink);
  _dot(canvas, 3.7, -22.5, 1.4, ink);
  _stroke(canvas, _sheepSmile, ink, 1.2);
  _dot(canvas, -6, -19, 1.5, AppColors.shareDawnCheek);
  _dot(canvas, 6, -19, 1.5, AppColors.shareDawnCheek);
}

/// 언덕에 선 2027(높이 46.5). ([x], [base])는 네 글자 가운데 아래.
void _year2027(Canvas canvas, double x, double base, double scale) {
  void digit(double dx, Path path) => _place(
    canvas,
    dx,
    0,
    () => _stroke(canvas, path, AppColors.shareDawnCream, 9),
  );
  _place(canvas, x, base, () {
    digit(-57, _digitTwo);
    _place(canvas, -17.5, 0, () => _sheep(canvas));
    digit(22.5, _digitTwo);
    digit(58.5, _digitSeven);
  }, scale: scale);
}

final Path _shieldTop = parseSvgPath(
  'M-15 -17C-15 -18.1 -14.1 -19 -13 -19H13C14.1 -19 15 -18.1 15 -17V-10H-15Z',
);
final Path _shieldCorners = parseSvgPath(
  'M-15 10L-4 19H-13C-14.1 19 -15 18.1 -15 17Z'
  'M15 10L4 19H13C14.1 19 15 18.1 15 17Z',
);

/// 방패연(30×38). 가운데 구멍으로 바탕이 보인다.
void _shieldKite(
  Canvas canvas,
  double x,
  double y,
  double scale,
  double degrees,
) => _place(
  canvas,
  x,
  y,
  () {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-15, -19, 30, 38),
        const Radius.circular(2),
      ),
      Paint()..color = AppColors.shareDawnCream,
    );
    _fill(canvas, _shieldTop, AppColors.shareDawnSun);
    _fill(canvas, _shieldCorners, AppColors.shareInkOnLight);
    _dot(canvas, 0, 1, 6.5, AppColors.shareDawnSun);
    _dot(canvas, 0, 1, 3.4, AppColors.shareDawnViolet);
  },
  scale: scale,
  degrees: degrees,
);

final Path _rayTail = parseSvgPath('M0 13C-3 20 3 25 0 32C-2 37 1 40 0 43');
final Path _rayFins = parseSvgPath(
  'M-14 1C-16 6 -13 9 -15 14M14 1C16 6 13 9 15 14',
);
final Path _rayBody = parseSvgPath('M0 -15L15 0L0 14L-15 0Z');
final Path _rayHead = parseSvgPath('M0 -15L7.5 -7.5H-7.5Z');

/// 가오리연(30×58, 꼬리 포함).
void _rayKite(
  Canvas canvas,
  double x,
  double y,
  double scale,
  double degrees,
) => _place(
  canvas,
  x,
  y,
  () {
    _stroke(canvas, _rayTail, AppColors.shareDawnGold, 2.6);
    _stroke(canvas, _rayFins, AppColors.shareDawnGold, 2.2);
    _fill(canvas, _rayBody, AppColors.shareDawnCream);
    _fill(canvas, _rayHead, AppColors.shareDawnGold);
    _dot(canvas, 0, 1, 3.6, AppColors.shareDawnSun);
  },
  scale: scale,
  degrees: degrees,
);

// 연줄은 달력 카드 뒤에서 끝난다. 스토리용은 주 수가 적은 달에 카드가 내려가도
// 끝이 드러나지 않게 230까지 내린다.
final Path _storyKiteStrings = parseSvgPath(
  'M254 48C248 80 262 112 258 150C257 180 262 205 260 230'
  'M315 68C306 96 318 120 322 150C324 180 318 205 320 230',
);
final Path _postKiteStrings = parseSvgPath(
  'M335 62C334 88 326 110 310 128M24 104C28 122 38 134 50 142',
);

// 산(360×74 판)과 숫자가 서는 앞 언덕.
final Path _mountains = parseSvgPath(
  'M0 22C14 10 28 2 42 2C62 2 78 26 104 40C128 52 152 56 180 56'
  'C210 56 236 50 258 36C280 22 296 -4 318 -4C334 -4 348 8 360 18V74H0V22Z',
);
final Path _dawnHill = parseSvgPath(
  'M0 54C40 44 70 40 110 42C160 44 210 44 250 41C290 38 330 42 360 50V74H0Z',
);

final Path _sparkPath = parseSvgPath(
  'M0 -5C0.7 -1.5 1.5 -0.7 5 0C1.5 0.7 0.7 1.5 0 5'
  'C-0.7 1.5 -1.5 0.7 -5 0C-1.5 -0.7 -0.7 -1.5 0 -5Z',
);

/// 반짝임(중심·배율).
const List<(double, double, double)> _storySparks = [
  (14, 172, 1),
  (347, 250, 1.2),
  (13, 430, 1.2),
  (226, 70, 1.1),
  (28, 556, 0.9),
  (330, 548, 1.1),
];
const List<(double, double, double)> _postSparks = [
  (14, 30, 1.1),
  (300, 14, 1),
  (16, 240, 1.2),
  (346, 300, 1.2),
  (60, 394, 1),
  (306, 388, 1.1),
];

/// 별(중심·반지름).
const List<(double, double, double)> _storyStars = [
  (12, 96, 2),
  (106, 64, 1.8),
  (348, 120, 2),
  (12, 300, 2),
  (348, 400, 2),
  (346, 500, 1.8),
  (72, 30, 1.8),
  (84, 574, 1.8),
  (280, 572, 1.8),
];
const List<(double, double, double)> _postStars = [
  (120, 12, 1.8),
  (210, 16, 1.8),
  (30, 180, 1.8),
  (12, 330, 2),
  (348, 170, 1.8),
  (30, 372, 1.8),
  (338, 360, 2),
];

/// 2027 새해(Figma 46-1 620:4183, 46-2 620:4412).
class RecordShareNewYearPainter extends _ScenePainter {
  const RecordShareNewYearPainter({required super.story, required super.back});

  @override
  void paintBack(Canvas canvas) {
    final (cy, outer, inner, sun) = story
        ? (652.0, 138.0, 112.0, 90.0)
        : (470.0, 104.0, 84.0, 66.0);
    _dot(canvas, 180, cy, outer, AppColors.shareDawnRingOuter);
    _dot(canvas, 180, cy, inner, AppColors.shareDawnRingInner);
    _dot(canvas, 180, cy, sun, AppColors.shareDawnSun);
    if (story) {
      _cloud(canvas, -34, 6, 1, AppColors.shareDawnCloud);
      _cloud(canvas, 128, 14, 0.6, AppColors.shareDawnCloud);
    }
    _stroke(
      canvas,
      story ? _storyKiteStrings : _postKiteStrings,
      AppColors.shareDawnString,
      1,
    );
    if (story) {
      _rayKite(canvas, 256, 32, 0.82, 14);
      _shieldKite(canvas, 312, 48, 1, 12);
    } else {
      _rayKite(canvas, 22, 96, 0.68, -12);
      _shieldKite(canvas, 337, 50, 0.68, 10);
    }
  }

  @override
  void paintFront(Canvas canvas) {
    _place(canvas, 0, story ? 570 : 404, () {
      _fill(canvas, _mountains, AppColors.shareDawnMountain);
      _fill(canvas, _dawnHill, AppColors.shareDawnHill);
    }, scaleY: story ? 1 : 0.62);
    story
        ? _year2027(canvas, 180, 618, 0.98)
        : _year2027(canvas, 180, 440, 0.66);
    for (final (x, y, s) in story ? _storySparks : _postSparks) {
      _place(
        canvas,
        x,
        y,
        () => _fill(canvas, _sparkPath, AppColors.shareDawnGold),
        scale: s,
      );
    }
    for (final (x, y, r) in story ? _storyStars : _postStars) {
      _dot(canvas, x, y, r, AppColors.shareDawnStar);
    }
  }
}

// --- 고르기 칸 표시 ---

/// 고르기 칸 색 원 안에 그리는 작은 그림. 지름 [AppSizes.sharePickerSwatch](36)
/// 판에 그리고 색 원의 실제 크기에 맞춰 키운다. 원 밖으로 나간 부분은 자른다.
abstract class _SwatchPainter extends CustomPainter {
  const _SwatchPainter();

  void paintSwatch(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipPath(Path()..addOval(Offset.zero & size));
    canvas.scale(size.shortestSide / AppSizes.sharePickerSwatch);
    paintSwatch(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SwatchPainter oldDelegate) =>
      oldDelegate.runtimeType != runtimeType;
}

// 고르기 칸 가랜드(Figma 51절 644:5966 을 4로 나눈 36 판 좌표).
final Path _swatchGarlandWire = parseSvgPath('M-2 3C8 22 28 22 38 3');
final Path _swatchGarlandLeaves = parseSvgPath(
  'M22.48 16.68C21.27 13.12 22.94 10.39 26.67 9.87C27.88 13.43 26.21 16.16 22.48 16.68Z'
  'M13.52 16.68C9.79 16.16 8.12 13.43 9.33 9.87C13.06 10.39 14.73 13.12 13.52 16.68Z'
  'M28.94 13.69C26.57 10.76 27.2 7.63 30.51 5.84C32.88 8.77 32.25 11.91 28.94 13.69Z'
  'M7.06 13.69C3.75 11.91 3.12 8.77 5.49 5.84C8.8 7.63 9.43 10.76 7.06 13.69Z'
  'M34.72 8.13C31.58 6.06 31.23 2.87 33.86 0.18C37 2.25 37.34 5.43 34.72 8.13Z'
  'M1.28 8.13C-1.34 5.43 -1 2.25 2.14 0.18C4.77 2.87 4.42 6.06 1.28 8.13Z',
);
final Path _swatchGarlandLeavesUnder = parseSvgPath(
  'M22.48 16.68C25.9 15.1 28.78 16.48 29.69 20.14C26.28 21.71 23.39 20.33 22.48 16.68Z'
  'M13.52 16.68C12.61 20.33 9.72 21.71 6.31 20.14C7.22 16.48 10.1 15.1 13.52 16.68Z'
  'M28.94 13.69C31.6 11.02 34.78 11.32 36.9 14.43C34.24 17.1 31.06 16.8 28.94 13.69Z'
  'M7.06 13.69C4.94 16.8 1.76 17.1 -0.9 14.43C1.22 11.32 4.4 11.02 7.06 13.69Z'
  'M34.72 8.13C36.45 4.79 39.58 4.11 42.54 6.44C40.81 9.78 37.68 10.46 34.72 8.13Z'
  'M1.28 8.13C-1.68 10.46 -4.81 9.78 -6.54 6.44C-3.58 4.11 -0.45 4.79 1.28 8.13Z'
  'M18 17C21.74 17.86 23.32 20.83 21.94 24.42C18.2 23.55 16.62 20.59 18 17Z'
  'M18 17C19.38 20.59 17.8 23.55 14.06 24.42C12.68 20.83 14.26 17.86 18 17Z',
);

/// 고르기 칸의 크리스마스 표시(겨울 초록·버건디): 공유 이미지 위에 걸리는 가랜드의
/// 가운데 마디와 눈송이. 열매 색만 바탕을 따른다.
class RecordShareGarlandSwatchPainter extends _SwatchPainter {
  const RecordShareGarlandSwatchPainter(this.colors);

  final RecordShareWinterColors colors;

  @override
  void paintSwatch(Canvas canvas) {
    _stroke(canvas, _swatchGarlandWire, AppColors.shareWinterWire, 1.8);
    _fill(canvas, _swatchGarlandLeaves, AppColors.shareWinterLeaf);
    _fill(canvas, _swatchGarlandLeavesUnder, AppColors.shareWinterLeafLight);
    _dot(canvas, 7.6, 13.4, 2.5, AppColors.shareWinterBulb);
    _dot(canvas, 28.4, 13.4, 2.5, AppColors.shareWinterBulb);
    _dot(canvas, 15.2, 17.4, 3.2, colors.berry);
    _dot(canvas, 20.8, 17.4, 3.2, colors.berryLight);
    _dot(canvas, 9, 26.5, 1.4, AppColors.shareSnow);
    _dot(canvas, 18.5, 31, 1.6, AppColors.shareSnow);
    _dot(canvas, 28, 27, 1.2, AppColors.shareSnow);
  }

  @override
  bool shouldRepaint(covariant RecordShareGarlandSwatchPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

final Path _swatchHill = parseSvgPath(
  'M0 31.5C8 29.5 14 30 20 31C26 32 31 31.5 36 30V36H0Z',
);

/// 고르기 칸의 눈 온 날 표시: 얼굴을 크게 잡은 눈사람. 흰 몸이 흰 시트와 붙어 색
/// 원의 아래가 흐려지지 않게 앞에 옅은 파란 눈 언덕을 둔다.
class RecordShareSnowmanSwatchPainter extends _SwatchPainter {
  const RecordShareSnowmanSwatchPainter();

  @override
  void paintSwatch(Canvas canvas) {
    _snowman(canvas, 18, 45, 0.56);
    _fill(canvas, _swatchHill, AppColors.shareWinterHillOnBlue);
    for (final (x, y, r) in const [
      (5.0, 14.0, 1.3),
      (31.0, 13.0, 1.5),
      (4.0, 23.0, 1.0),
      (31.0, 22.0, 1.0),
    ]) {
      _dot(canvas, x, y, r, AppColors.shareSnow);
    }
  }
}

final Path _digitZero = Path()
  ..addOval(const Rect.fromLTRB(-10.5, -42, 10.5, -4.5));

/// 고르기 칸의 2027 새해 표시: 떠오르는 해 위의 2027. 이 크기에서는 양이 뭉개져
/// 0을 숫자로 쓴다.
class RecordShareNewYearSwatchPainter extends _SwatchPainter {
  const RecordShareNewYearSwatchPainter();

  @override
  void paintSwatch(Canvas canvas) {
    _dot(canvas, 18, 38, 17, AppColors.shareDawnRingInner);
    _dot(canvas, 18, 38, 12, AppColors.shareDawnSun);
    _place(canvas, 18, 20, () {
      for (final (dx, digit) in [
        (-54.0, _digitTwo),
        (-18.0, _digitZero),
        (18.0, _digitTwo),
        (54.0, _digitSeven),
      ]) {
        _place(
          canvas,
          dx,
          0,
          () => _stroke(canvas, digit, AppColors.shareDawnCream, 8.5),
        );
      }
    }, scale: 0.21);
  }
}

/// 고르기 칸의 [palette] 색 원에 찍는 표시. [art]를 그리는 칸에만 있다(null 이면
/// 무늬 없음).
CustomPainter? recordShareSwatchPainter(
  RecordSharePalette palette,
  RecordShareArt? art,
) => switch (art) {
  RecordShareArt.winter => switch (palette.winter) {
    final colors? => RecordShareGarlandSwatchPainter(colors),
    null => null,
  },
  RecordShareArt.snowDay => const RecordShareSnowmanSwatchPainter(),
  RecordShareArt.newYear2027 => const RecordShareNewYearSwatchPainter(),
  null => null,
};
