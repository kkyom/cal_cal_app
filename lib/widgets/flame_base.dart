part of 'flame_mascot.dart';

// 기본 상태 다섯(기록 전·기록 시작·자라는 중·목표 달성·어제 없음)의 얼굴·손·소품.
// Figma 47절 '불꽃이 기본 여섯 · 다듬은 안'(626:3907, 2026-12-25 사용자 확정)의
// 136×120 상자 좌표를 그대로 옮겼다. 목표 넘음은 이 시안을 쓰지 않고 예전 그림을
// 그대로 둔다(같은 날 사용자 결정).

/// 몸통 바닥 가운데 [bottom]을 원점으로, [k]배 한 좌표에서 얼굴을 그린다.
void _onFace(
  Canvas canvas,
  _Pens p,
  Offset bottom,
  double k,
  void Function(_Pens pens) draw,
) {
  canvas.save();
  canvas.translate(bottom.dx, bottom.dy);
  canvas.scale(k);
  draw(_Pens(p.scale * k, minStroke: p.minStroke));
  canvas.restore();
}

/// 몸통색 팔. [from]은 몸통 안, [to]가 손끝이다. 몸통과 색이 같아 이음매가 없다.
void _drawArm(Canvas canvas, _Pens p, Offset from, Offset to, double width) =>
    canvas.drawLine(from, to, p.line(AppColors.flameBody, width));

void _drawBlush(Canvas canvas, _Pens p, double dx, double y, Size size) {
  final blush = p.fill(AppColors.flameBlush);
  for (final side in const [-1, 1]) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(side * dx, y),
        width: size.width,
        height: size.height,
      ),
      blush,
    );
  }
}

void _drawRoundEyes(Canvas canvas, _Pens p, double radius) {
  for (final side in const [-1, 1]) {
    canvas.drawCircle(Offset(side * 13.5, -36), radius, p.ink);
  }
}

/// 벌린 입: 잉크색 입안 + 볼터치색 혀.
void _drawOpenMouth(Canvas canvas, _Pens p, Path mouth, Rect tongue) {
  canvas.drawPath(mouth, p.ink);
  canvas.drawPath(mouth, p.line(AppColors.flameInk, 2.6));
  canvas.drawOval(tongue, p.fill(AppColors.flameBlush));
}

const Size _blushSize = Size(12.8, 8.8);

/// 기록 시작·어제 없음의 눈. 두 얼굴은 몸통의 1.08배 좌표에서 그리므로, 몸통에 대한
/// 비율이 자라는 중(5.9)과 같도록 5.9 / 1.08 로 둔다. 기록할 때 눈 크기가 튀지 않는다.
const double _smallEyeRadius = 5.46;

final Path _growingArmsMouth = parseSvgPath(
  'M-6.5 -23.5C-3 -19 3 -19 6.5 -23.5',
);
final Path _startedMouth = parseSvgPath(
  'M-6 -26.5Q0 -24.9 6 -26.5C6 -19.75 3.3 -17.5 0 -17.5'
  'C-3.3 -17.5 -6 -19.75 -6 -26.5Z',
);
final Path _reachedMouth = parseSvgPath(
  'M-8.5 -25Q0 -23.4 8.5 -25C8.5 -16.375 4.675 -13.5 0 -13.5'
  'C-4.675 -13.5 -8.5 -16.375 -8.5 -25Z',
);
final Path _missedMouth = parseSvgPath(
  'M-6 -26Q0 -24.4 6 -26C6 -19.625 3.3 -17.5 0 -17.5'
  'C-3.3 -17.5 -6 -19.625 -6 -26Z',
);
final List<Path> _reachedEyes = [
  'M-20.5 -32.5C-16.5 -39 -10.5 -39 -6.5 -32.5',
  'M6.5 -32.5C10.5 -39 16.5 -39 20.5 -32.5',
].map(parseSvgPath).toList();

/// 기록 전: 일자로 감은 눈, 숨 쉬는 작은 입.
void _drawSleepyFace(Canvas canvas, _Pens p) => _onFace(
  canvas,
  p,
  const Offset(60, 105),
  0.6048,
  (pens) {
    _drawBlush(canvas, pens, 25, -26, _blushSize);
    final eye = pens.line(AppColors.flameInk, 4.2);
    canvas.drawLine(const Offset(-20, -33), const Offset(-8, -33), eye);
    canvas.drawLine(const Offset(8, -33), const Offset(20, -33), eye);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -22.5), width: 7.2, height: 8.4),
      pens.ink,
    );
  },
);

/// 기록 시작에서 성냥([_drawMatch])을 쥔 오른손.
const Offset _matchHand = Offset(97, 94);

/// 기록 시작: 동그란 눈, 벌어진 웃음, 오른손은 성냥을 쥔다.
void _drawStartedFace(Canvas canvas, _Pens p) {
  _drawArm(canvas, p, const Offset(82, 102), _matchHand, 11);
  _drawArm(canvas, p, const Offset(38, 102), const Offset(25, 95), 11);
  _onFace(canvas, p, const Offset(60, _bodyBottom), 0.7128, (pens) {
    _drawBlush(canvas, pens, 26, -27, _blushSize);
    _drawRoundEyes(canvas, pens, _smallEyeRadius);
    _drawOpenMouth(
      canvas,
      pens,
      _startedMouth,
      Rect.fromCenter(center: const Offset(0, -19.66), width: 6, height: 3.96),
    );
  });
}

/// 자라는 중의 벌린 두 팔(몸통 안 끝, 손끝).
const (Offset, Offset) _growingArmLeft = (Offset(32, 97), Offset(19, 89));
const (Offset, Offset) _growingArmRight = (Offset(88, 97), Offset(101, 89));

/// 자라는 중: 두 팔을 벌리고 웃는다.
void _drawGrowingFace(Canvas canvas, _Pens p) {
  _drawArm(canvas, p, _growingArmLeft.$1, _growingArmLeft.$2, 12);
  _drawArm(canvas, p, _growingArmRight.$1, _growingArmRight.$2, 12);
  _drawGrowingFeatures(canvas, p);
}

/// 자라는 중의 볼터치·눈·입(팔 없음). 식당 주인공([_paintHero])은 팔만 다르다.
void _drawGrowingFeatures(Canvas canvas, _Pens p) =>
    _onFace(canvas, p, const Offset(60, _bodyBottom), 0.80, (pens) {
      _drawBlush(canvas, pens, 26.5, -27, _blushSize);
      _drawRoundEyes(canvas, pens, 5.9);
      canvas.drawPath(_growingArmsMouth, pens.line(AppColors.flameInk, 3.9));
    });

/// 목표 달성: 웃는 눈과 활짝 벌린 입, 오른손은 깃대([_drawFlag])를 쥔다.
void _drawReachedFace(Canvas canvas, _Pens p) {
  _drawArm(canvas, p, const Offset(94, 93), const Offset(111, 85), 13.5);
  _drawArm(canvas, p, const Offset(26, 93), const Offset(9.5, 85), 13.5);
  _onFace(canvas, p, const Offset(60, _bodyBottom), 1, (pens) {
    _drawBlush(canvas, pens, 28, -26, const Size(13.2, 9.2));
    final eye = pens.line(AppColors.flameInk, 4.2);
    for (final line in _reachedEyes) {
      canvas.drawPath(line, eye);
    }
    _drawOpenMouth(
      canvas,
      pens,
      _reachedMouth,
      Rect.fromCenter(
        center: const Offset(0, -16.26),
        width: 8.5,
        height: 5.06,
      ),
    );
  });
}

/// 어제 없음: 왼손을 흔들고([_drawWave]) 오른손은 달력([_drawCalendar])에 얹는다.
/// 볼터치는 없다(2026-12-25 사용자 결정).
void _drawMissedFace(Canvas canvas, _Pens p) {
  _drawArm(canvas, p, const Offset(43, 102), const Offset(31, 92.5), 10);
  _drawArm(canvas, p, const Offset(80, 103), const Offset(87, 102), 10);
  _onFace(canvas, p, const Offset(60, _bodyBottom), 0.5832, (pens) {
    _drawRoundEyes(canvas, pens, _smallEyeRadius);
    _drawOpenMouth(
      canvas,
      pens,
      _missedMouth,
      Rect.fromCenter(center: const Offset(0, -19.54), width: 6, height: 3.74),
    );
  });
}

final Path _cushion = parseSvgPath(
  'M22 100C18 94 24 89 31 92C50 96 70 96 89 92C96 89 102 94 98 100'
  'C96 104 96 108 98 112C101 118 96 121 89 118.5C70 116 50 116 31 118.5'
  'C24 121 19 118 22 112C24 108 24 104 22 100Z',
);
final Path _cushionSeam = parseSvgPath('M36 110.5C52 108.5 68 108.5 84 110.5');

/// 기록 전 불꽃이가 앉은 베개와 눌린 주름 한 줄.
void _drawCushion(Canvas canvas, _Pens p) {
  canvas.drawPath(_cushion, p.fill(AppColors.flameCushion));
  canvas.drawPath(_cushionSeam, p.line(AppColors.flameScene, 2.2));
}

/// Zzz 셋(작은 것부터): 왼쪽 위 자리, 폭, 선 굵기. 높이는 폭의 1.08배다.
const List<({Offset at, double width, double stroke})> _zzz = [
  (at: Offset(88, 60), width: 7, stroke: 2.4),
  (at: Offset(99, 43), width: 9.5, stroke: 2.9),
  (at: Offset(112, 21), width: 12.5, stroke: 3.5),
];

/// [scatter] 0 이면 제자리, 1 이면 위로 흩어진 자리. [onLight]면 밝은 바탕용으로
/// 흰색 대신 잉크색으로 그린다.
void _drawZzz(
  Canvas canvas,
  _Pens p, {
  double scatter = 0,
  bool onLight = false,
}) {
  final color = onLight ? AppColors.flameInk : AppColors.flameProp;
  for (var i = 0; i < _zzz.length; i++) {
    final (:at, :width, :stroke) = _zzz[i];
    final o = at + _zzzScatter[i] * scatter;
    canvas.drawPath(
      Path()
        ..moveTo(o.dx, o.dy)
        ..relativeLineTo(width, 0)
        ..relativeLineTo(-width, width * 1.08)
        ..relativeLineTo(width, 0),
      p.line(color, stroke),
    );
  }
}

/// 기록 시작 불꽃이가 오른손에 든 성냥. 14° 기울었고, 손이 쥐도록 몸통보다 먼저
/// 그린다. 원점은 손 자리다.
void _drawMatch(Canvas canvas, _Pens p) {
  canvas.save();
  canvas.translate(_matchHand.dx, _matchHand.dy);
  canvas.rotate(14 * math.pi / 180);
  canvas.drawRRect(
    RRect.fromLTRBR(-2.6, -34, 2.6, 15, const Radius.circular(2)),
    p.fill(AppColors.flameWood),
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(0, -34), width: 10.4, height: 14),
    p.fill(AppColors.flameCostumeRed),
  );
  canvas.restore();
}

// 깃발 천: 왼쪽 위(112, 8), 폭 24, 높이 18, 세로로 2.6 물결친다. 4×3 칸이다.
const Rect _flagCloth = Rect.fromLTWH(112, 8, 24, 18);
const double _flagWave = 2.6;
const int _flagColumns = 4;
const int _flagRows = 3;

/// 물결친 천에서 [cell](펼친 천의 좌표)이 차지하는 자리.
Path _flagPatch(Rect cell) {
  const steps = 8;
  Offset at(double x, double y) => Offset(
    x,
    y -
        _flagWave *
            math.sin((x - _flagCloth.left) / _flagCloth.width * 2 * math.pi),
  );
  return Path()..addPolygon([
    for (var i = 0; i <= steps; i++)
      at(cell.left + cell.width * i / steps, cell.top),
    for (var i = steps; i >= 0; i--)
      at(cell.left + cell.width * i / steps, cell.bottom),
  ], true);
}

final Path _flagClothPath = _flagPatch(_flagCloth);

/// 잉크색 칸(행 + 열이 홀수인 칸).
final List<Path> _flagInkCells = [
  for (var row = 0; row < _flagRows; row++)
    for (var column = 0; column < _flagColumns; column++)
      if ((row + column).isOdd)
        _flagPatch(
          Rect.fromLTWH(
            _flagCloth.left + _flagCloth.width * column / _flagColumns,
            _flagCloth.top + _flagCloth.height * row / _flagRows,
            _flagCloth.width / _flagColumns,
            _flagCloth.height / _flagRows,
          ),
        ),
];

/// 손에 쥔 깃발. 깃대가 손 뒤로 지나가도록 몸통보다 먼저 그린다. [onLight]면
/// 깃대·깃봉·테두리를 잉크색으로 그린다. 흰 칸은 그대로 흰색이다.
void _drawFlag(Canvas canvas, _Pens p, {bool onLight = false}) {
  final frame = onLight ? AppColors.flameInk : AppColors.flameProp;
  canvas.drawLine(const Offset(112, 6), _flagBase, p.line(frame, 3.6));
  canvas.drawPath(_flagClothPath, p.fill(AppColors.flameProp));
  for (final cell in _flagInkCells) {
    canvas.drawPath(cell, p.ink);
  }
  canvas.drawPath(_flagClothPath, p.line(frame, 1.8));
  canvas.drawCircle(const Offset(112, 5), 3.2, p.fill(frame));
}

/// 달성 불꽃이 둘레의 축하 불티(반짝이 하나와 점 셋). 달성이 되는 순간 튀었다
/// 사라지는 [FlameSparksPainter]와 달리 달성 그림에 늘 있다.
void _drawReachedSparks(Canvas canvas, _Pens p) {
  final gold = p.fill(AppColors.flameCostumeGold);
  const c = Offset(20, 24);
  const r = 7.0;
  const q = r * 0.13;
  canvas.drawPath(
    Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + q, c.dy - q, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + q, c.dy + q, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - q, c.dy + q, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - q, c.dy - q, c.dx, c.dy - r)
      ..close(),
    gold,
  );
  canvas.drawCircle(const Offset(36, 14), 2.8, gold);
  canvas.drawCircle(const Offset(8, 42), 2.4, gold);
  canvas.drawCircle(const Offset(94, 18), 2.6, gold);
}

/// 어제 없음의 달력: 흰 종이, 빨간 머리, 고리 둘, 오늘 칸의 불꽃. 바닥 가운데
/// ([_calendarBase])에서 6° 기울었다. 손이 얹히도록 몸통보다 먼저 그린다.
/// [onLight]면 종이 안쪽에 잉크 테두리를 두르고 고리도 잉크색이다.
void _drawCalendar(Canvas canvas, _Pens p, {bool onLight = false}) {
  canvas.save();
  canvas.translate(_calendarBase.dx, _calendarBase.dy);
  canvas.rotate(6 * math.pi / 180);
  final paper = RRect.fromLTRBR(-17, -34, 17, 0, const Radius.circular(5));
  canvas.drawRRect(paper, p.fill(AppColors.flameProp));
  if (onLight) {
    final line = p.line(AppColors.flameInk, 1.8);
    // 선 가운데를 굵기 반만큼 안으로 들여 바깥 크기가 그대로다.
    canvas.drawRRect(paper.deflate(line.strokeWidth / 2), line);
  }
  canvas.drawRRect(
    RRect.fromLTRBAndCorners(
      -17,
      -34,
      17,
      -25,
      topLeft: const Radius.circular(5),
      topRight: const Radius.circular(5),
    ),
    p.fill(AppColors.flameCostumeRed),
  );
  final ring = p.line(
    onLight ? AppColors.flameInk : AppColors.flameCushion,
    3.4,
  );
  for (final x in const [-8.0, 8.0]) {
    canvas.drawLine(Offset(x, -37), Offset(x, -31), ring);
  }
  canvas.drawPath(
    _scaledBody(0.155, const Offset(0, -3.5)),
    p.fill(AppColors.flameBody),
  );
  canvas.restore();
}

final List<Path> _waveLines = [
  'M19.5 87C18.3 82.5 19.3 78.5 22 75.8',
  'M12.5 86.5C11.5 79.5 13 74 17 70',
].map(parseSvgPath).toList();

/// 어제 없음 불꽃이가 흔드는 왼손 옆의 움직임 선 둘.
void _drawWave(Canvas canvas, _Pens p) {
  final line = p.line(AppColors.flameCostumeGold, 2.4);
  for (final path in _waveLines) {
    canvas.drawPath(path, line);
  }
}
