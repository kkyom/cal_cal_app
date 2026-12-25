import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import 'theme/theme.dart';

/// 공유 이미지 계절 그림이 함께 쓰는 붓질: SVG 경로 읽기, 채우기·선·옮겨 그리기,
/// 나무. 그림 자체는 `record_share_winter.dart`(크리스마스)와
/// `record_share_scenes.dart`(눈 온 날·새해)에 있다.

/// Figma 에서 내보낸 SVG 경로(절대 좌표 `M`·`L`·`H`·`V`·`C`·`Z`만)를 [Path]로.
/// 그 밖의 명령(상대 좌표 소문자 포함)은 잘못 그리지 않게 [FormatException]을 낸다.
Path parseSvgPath(String d) {
  final tokens = RegExp(
    r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)',
  ).allMatches(d).map((m) => m[0]!).toList();
  final path = Path();
  var i = 0;
  var command = '';
  var x = 0.0;
  var y = 0.0;
  // 지금 조각의 시작점. Z 로 닫으면 현재 위치가 여기로 돌아간다(SVG 규칙).
  var startX = 0.0;
  var startY = 0.0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp(r'^[A-Za-z]$').hasMatch(tokens[i])) {
      command = tokens[i++];
      if (command == 'Z') {
        path.close();
        x = startX;
        y = startY;
        continue;
      }
    }
    switch (command) {
      case 'M':
        x = startX = next();
        y = startY = next();
        path.moveTo(x, y);
        // 이어지는 좌표 쌍은 선이다(SVG 규칙).
        command = 'L';
      case 'L':
        x = next();
        y = next();
        path.lineTo(x, y);
      case 'H':
        x = next();
        path.lineTo(x, y);
      case 'V':
        y = next();
        path.lineTo(x, y);
      case 'C':
        final x1 = next();
        final y1 = next();
        final x2 = next();
        final y2 = next();
        x = next();
        y = next();
        path.cubicTo(x1, y1, x2, y2, x, y);
      default:
        throw FormatException('지원하지 않는 SVG 경로: $command', d);
    }
  }
  return path;
}

/// [path]를 [color]로 채운다.
void paintShareFill(Canvas canvas, Path path, Color color) =>
    canvas.drawPath(path, Paint()..color = color);

/// 가운데 ([x], [y]), 반지름 [r]인 동그라미.
void paintShareDot(Canvas canvas, double x, double y, double r, Color color) =>
    canvas.drawCircle(Offset(x, y), r, Paint()..color = color);

/// 끝과 꺾인 곳이 둥근 선.
void paintShareStroke(Canvas canvas, Path path, Color color, double width) =>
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
void paintSharePlaced(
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

/// 나무(높이 62). ([x], [base])는 밑동 가운데이고, [snow]를 주면 눈이 덮인다.
void paintShareTree(
  Canvas canvas,
  double x,
  double base,
  double scale, {
  required Color leaf,
  Color? snow,
}) => paintSharePlaced(canvas, x, base, () {
  canvas.drawRect(
    const Rect.fromLTWH(-3, -10, 6, 12),
    Paint()..color = AppColors.shareSnowTrunk,
  );
  paintShareFill(canvas, _treeLower, leaf);
  paintShareFill(canvas, _treeUpper, leaf);
  if (snow != null) paintShareFill(canvas, _treeSnow, snow);
}, scale: scale);
