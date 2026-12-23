part of 'flame_mascot.dart';

/// 도감 뱃지에서 불꽃이가 입는 차림. 홈 6상태 그림이 아닌 뱃지(비밀의 불꽃이)에
/// 쓴다. 공유 이미지에도 모은 차림을 넣을 수 있다([FlameMascot.costume]).
enum FlameCostume {
  /// 산타 불꽃이: 빨간 모자, 흰 수염과 콧수염, 빨간 코, 볼터치.
  santa,

  /// 눈 맞은 불꽃이: 머리 위에 쌓인 눈, 내리는 눈, 빨간 목도리, 볼터치.
  snow,
}

/// 불꽃이 도감의 뱃지 그림(둥근 타일). 달력 칸의 [FlameMark]와 같은 문법이다:
/// 모은 것은 밤색 타일, 못 모은 것은 옅은 회색 타일.
///
/// - 모음: 밤색 타일에 불꽃이([state]).
/// - 못 모음: 회색 타일에 불꽃이 실루엣, 둘레에 조건에 가까운 만큼([progress])
///   차오르는 테. [hidden]이면 실루엣 대신 물음표다(비밀의 불꽃이).
///
/// - [recordDays]를 주면 기록한 날 뱃지다: 그 단계의 모닥불을 그리고 날 수를
///   아래에 걸친 띠에 적는다(못 모았을 때도 띠는 회색으로 보인다). 띠는 타일
///   아래로 [size]의 4%쯤 넘친다.
///
/// [state]를 비우면 소품 없는 '자라는 중' 모양을 쓴다. 넘음은 앱을 켤 때마다 바뀌는 모양이 아니라 한 모양으로 고정한다
/// (도감에서는 늘 같은 뱃지로 보여야 한다). 장식이라 읽기 도구에서 빠진다.
class FlameBadgeTile extends StatelessWidget {
  const FlameBadgeTile({
    super.key,
    required this.size,
    required this.earned,
    this.state,
    this.costume,
    this.recordDays,
    this.hidden = false,
    this.progress = 0,
    this.isNew = false,
  });

  final double size;
  final bool earned;
  final FlameState? state;

  /// 모은 뱃지에 [state] 그림 대신 그리는 차림. 못 모은 뱃지에서는 보지 않는다.
  final FlameCostume? costume;

  /// 기록한 날 뱃지의 날 수. 주면 [state]와 [costume]은 보지 않는다.
  final int? recordDays;
  final bool hidden;

  /// 조건에 가까운 정도(0~1). 못 모은 뱃지의 테로만 보인다.
  final double progress;

  /// 모은 뒤 아직 보지 않은 뱃지. 오른쪽 위에 점을 찍는다.
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _FlameBadgePainter(
          earned: earned,
          state: state ?? FlameState.growing,
          costume: costume,
          recordDays: recordDays,
          fontFamily: DefaultTextStyle.of(context).style.fontFamily,
          hidden: hidden,
          progress: progress.clamp(0.0, 1.0),
          isNew: isNew,
        ),
      ),
    );
  }
}

class _FlameBadgePainter extends CustomPainter {
  _FlameBadgePainter({
    required this.earned,
    required this.state,
    required this.costume,
    required this.recordDays,
    required this.fontFamily,
    required this.hidden,
    required this.progress,
    required this.isNew,
  });

  final bool earned;
  final FlameState state;
  final FlameCostume? costume;
  final int? recordDays;

  /// 숫자 띠의 글꼴. 화면 글자와 같은 것을 받는다.
  final String? fontFamily;
  final bool hidden;
  final double progress;
  final bool isNew;

  // 모두 타일 반지름에 대한 비율이라 크기를 바꿔도 같은 그림이다.
  static const double _ringWidth = 1 / 12;
  static const double _ringGap = 1 / 18;

  /// 불꽃이 상자(136×120) 높이. 깃발·달력 소품까지 원 안에 든다.
  static const double _mascotHeight = 1.1;

  /// 타일 가운데에서 불꽃이 상자를 올리는 정도(타일 반지름에 대한 비율). 세
  /// 상태는 몸통이 작고 상자 바닥에 붙어 있어(졸린 불꽃이는 방석까지) 가운데에
  /// 두면 낮아 보인다(2026-12-21 사용자 요청). 막 붙은 불꽃이는 자라는 불꽃이와
  /// 높이를 맞춘다. 못 모은 실루엣도 같이 올려 모으기 전후 몸통 자리가 같다.
  double get _lift => switch (state) {
    FlameState.beforeRecord => 0.10,
    FlameState.started => 0.10,
    FlameState.missedYesterday => 0.15,
    _ => 0,
  };

  static const double _newDotRadius = 0.16;
  static const double _newDotOutline = 0.06;

  /// 타일 가운데 [c]에 높이 [h]인 불꽃이 상자를 놓고 [draw]를 부른다. 몸통
  /// 가운데(60)가 타일 가운데에 오고, 여기부터 좌표는 시안 상자 그대로다.
  void _inMascotBox(Canvas canvas, Offset c, double h, VoidCallback draw) {
    final s = h / _boxH;
    canvas.save();
    canvas.translate(c.dx - _bodyCenterX * s, c.dy - h / 2);
    canvas.scale(s);
    draw();
    canvas.restore();
  }

  void _paintMascot(Canvas canvas, Offset c, double r) {
    final h = r * _mascotHeight;
    final w = h * FlameMascot.aspectRatio;
    canvas.save();
    canvas.translate(c.dx - w / 2, c.dy - r * _lift - h / 2);
    FlameMascotPainter(
      state,
      overPose: FlameOverPose.tilted,
    ).paint(canvas, Size(w, h));
    canvas.restore();
  }

  /// 차려입은 불꽃이. 상태 그림과 같은 자리·크기의 상자에 그린다.
  void _paintCostume(Canvas canvas, Offset c, double r, FlameCostume costume) {
    final h = r * _mascotHeight;
    _inMascotBox(canvas, c, h, () {
      final pens = _Pens(h / _boxH);
      _drawCostume(canvas, costume, pens);
    });
  }

  /// 기록한 날 뱃지의 모닥불. 못 모은 뱃지는 실루엣만 그린다.
  void _paintRecordDay(Canvas canvas, Offset c, double r, int days) {
    final h = r * _mascotHeight;
    _inMascotBox(canvas, c, h, () {
      _drawRecordDay(canvas, _RecordDayStage.of(days), _Pens(h / _boxH));
    });
  }

  /// 숫자 띠. 못 모은 뱃지도 테까지 포함한 반지름 [r]로 재서 모으기 전후 크기와
  /// 자리가 같다.
  void _paintDayBand(Canvas canvas, Offset c, double r, int days) {
    final h = r * _mascotHeight;
    _inMascotBox(canvas, c, h, () {
      _drawDayBand(
        canvas,
        _Pens(h / _boxH),
        days: days,
        earned: earned,
        fontFamily: fontFamily,
      );
    });
  }

  void _paintSilhouette(Canvas canvas, Offset c, double r) {
    final days = recordDays;
    final stage = days == null ? null : _RecordDayStage.of(days);
    final body = stage == null
        ? _bodyFor(state)
        : (scale: stage.bodyScale, bottom: stage.bodyBottom);
    final lift = stage == null ? _lift : 0;
    _inMascotBox(canvas, c.translate(0, -r * lift), r * _mascotHeight, () {
      canvas.drawPath(
        _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
        Paint()..color = AppColors.flameEmptyDot,
      );
    });
  }

  void _paintQuestion(Canvas canvas, Offset c, double r) {
    // 갈고리(왼쪽 → 위 → 오른쪽 아래) → 가운데로 꺾여 내려오는 줄기 → 점.
    final o = c.translate(0, -r * 0.08);
    final width = r * 0.16;
    final hook = Rect.fromCircle(
      center: o.translate(0, -r * 0.20),
      radius: r * 0.26,
    );
    final path = Path()
      ..arcTo(hook, math.pi, math.pi * 1.25, true)
      ..quadraticBezierTo(o.dx, o.dy + r * 0.08, o.dx, o.dy + r * 0.26);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.flameEmptyDot
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      o.translate(0, r * 0.52),
      width * 0.62,
      Paint()..color = AppColors.flameEmptyDot,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    if (earned) {
      canvas.drawCircle(c, r, Paint()..color = AppColors.flameNight);
      final costume = this.costume;
      if (recordDays case final days?) {
        _paintRecordDay(canvas, c, r, days);
      } else if (costume != null) {
        _paintCostume(canvas, c, r, costume);
      } else {
        _paintMascot(canvas, c, r);
      }
    } else {
      final ring = r * _ringWidth;
      final tile = r - ring - r * _ringGap;
      final track = Rect.fromCircle(center: c, radius: r - ring / 2);
      Paint pen(Color color) => Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring
        ..strokeCap = StrokeCap.round;
      canvas.drawCircle(c, tile, Paint()..color = AppColors.flameEmptyTile);
      canvas.drawOval(track, pen(AppColors.flameEmptyTile));
      if (progress > 0) {
        canvas.drawArc(
          track,
          -math.pi / 2,
          2 * math.pi * progress,
          false,
          pen(AppColors.flameBody),
        );
      }
      if (hidden) {
        _paintQuestion(canvas, c, tile);
      } else {
        _paintSilhouette(canvas, c, tile);
      }
    }
    if (recordDays case final days?) _paintDayBand(canvas, c, r, days);
    if (isNew) {
      // 타일 오른쪽 위 가장자리. 바탕색 테로 타일과 떼어 놓는다.
      final at = c + Offset(r, -r) * math.sqrt1_2;
      canvas.drawCircle(
        at,
        r * (_newDotRadius + _newDotOutline),
        Paint()..color = AppColors.bgSurface,
      );
      canvas.drawCircle(
        at,
        r * _newDotRadius,
        Paint()..color = AppColors.flameBody,
      );
    }
  }

  @override
  bool shouldRepaint(_FlameBadgePainter oldDelegate) =>
      oldDelegate.earned != earned ||
      oldDelegate.state != state ||
      oldDelegate.costume != costume ||
      oldDelegate.recordDays != recordDays ||
      oldDelegate.fontFamily != fontFamily ||
      oldDelegate.hidden != hidden ||
      oldDelegate.progress != progress ||
      oldDelegate.isNew != isNew;
}

/// 시안 상자(136×120) 좌표계에 차림 불꽃이를 그린다. [onLight]면 밝은 바탕용으로
/// 흰 소품이 바탕에 닿는 바깥 가장자리에 잉크 선을 두른다(Figma 42절 라,
/// 569:1893·569:1931).
void _drawCostume(
  Canvas canvas,
  FlameCostume costume,
  _Pens p, {
  bool onLight = false,
}) {
  switch (costume) {
    case FlameCostume.santa:
      if (onLight) _drawSantaEdge(canvas, p);
      _drawSanta(canvas, p);
    case FlameCostume.snow:
      if (onLight) _drawSnowEdge(canvas, p);
      _drawSnow(canvas, p, flakeEdge: onLight);
  }
}

/// 밝은 바탕에서 흰 소품 둘레에 두르는 잉크 선 두께(시안 좌표). 25절 '크기 고정
/// 밝음' 달력 종이 테와 같은 값이다.
const double _costumeEdge = 1.5;

/// 흰 조각 [shape]를 [_costumeEdge]만큼 넓힌 잉크 면. 차림보다 먼저(몸통 아래)
/// 그려, 몸통과 흰 조각이 덮고 남은 바깥 가장자리만 선으로 보이게 한다.
void _drawEdgeUnder(Canvas canvas, Path shape, _Pens p) {
  canvas.drawPath(shape, p.fill(AppColors.flameInk));
  canvas.drawPath(shape, p.line(AppColors.flameInk, _costumeEdge * 2));
}

// --- 산타 불꽃이(Figma 39절 '시안 39/산타 마' 551:2056, 시안 좌표 그대로) ---
//
// 자라는 중 몸통·눈에 소품을 얹는다. 입은 수염에 가려 아래에 다시 그린다.
// 수염 맨 아래 덩이는 상자 바닥(120)을 2.5 넘는다. 뱃지 원 안이라 잘리지 않는다.

final Path _santaHat = parseSvgPath(
  'M33 64C33 40 47 19 64 17C80 15 94 25 99 42C93 38 88 39 86 45'
  'C88 50 89 57 89 64Z',
);

/// 모자 테. 머리 곡선을 따라 휜 선을 [_santaBrimWidth] 두께로 긋는다.
final Path _santaBrim = parseSvgPath('M36 66C48 61.5 74 61.5 87 66');
const double _santaBrimWidth = 16;

const Offset _santaPompom = Offset(99, 45);
const double _santaPompomRadius = 7.5;

/// 수염 덩이(가운데, 반지름). 왼쪽만 적고 오른쪽은 몸통 가운데로 뒤집어 그린다.
/// 덩이가 몸통 옆선 밖으로 나가지 않는 자리다(2026-12-21 사용자가 옮김).
const List<(Offset, double)> _santaBeardLeft = [
  (Offset(31.5, 96.5), 7),
  (Offset(37, 101), 8.5),
  (Offset(50, 107.5), 11),
];
const (Offset, double) _santaBeardBottom = (Offset(_bodyCenterX, 112.5), 9.5);

/// 덩이 사이를 메우는 타원.
final Rect _santaBeardFill = Rect.fromCenter(
  center: const Offset(_bodyCenterX, 105),
  width: 60,
  height: 21,
);

/// 콧수염 한쪽(왼쪽). 가운데를 축으로 [_santaMustacheTilt]만큼 기울인다.
const Offset _santaMustacheLeft = Offset(52.5, 99);
const Size _santaMustacheSize = Size(16, 9.6);
const double _santaMustacheTilt = 10 * math.pi / 180;

const Offset _santaNose = Offset(59.9, 95.5);
const double _santaNoseRadius = 3.8;

const Offset _santaBlushLeft = Offset(40.5, 89.5);
const Size _santaBlushSize = Size(7.2, 5.2);

final Path _santaMouth = parseSvgPath(
  'M56.3 105.6C58.7 107.8 61.1 107.8 63.5 105.6',
);

/// 몸통 가운데(x 60)를 축으로 좌우를 뒤집은 점.
Offset _mirrored(Offset o) => Offset(2 * _bodyCenterX - o.dx, o.dy);

/// 산타의 밝은 바탕 가장자리: 수염 덩이, 모자 테, 방울. 콧수염은 몸통 안이라
/// 가장자리가 보이지 않아 뺀다.
void _drawSantaEdge(Canvas canvas, _Pens p) {
  final beard = Path()
    ..addOval(
      Rect.fromCircle(
        center: _santaBeardBottom.$1,
        radius: _santaBeardBottom.$2,
      ),
    )
    ..addOval(_santaBeardFill);
  for (final (at, radius) in _santaBeardLeft) {
    beard
      ..addOval(Rect.fromCircle(center: at, radius: radius))
      ..addOval(Rect.fromCircle(center: _mirrored(at), radius: radius));
  }
  _drawEdgeUnder(canvas, beard, p);
  canvas.drawPath(
    _santaBrim,
    p.line(AppColors.flameInk, _santaBrimWidth + _costumeEdge * 2),
  );
  _drawEdgeUnder(
    canvas,
    Path()..addOval(
      Rect.fromCircle(center: _santaPompom, radius: _santaPompomRadius),
    ),
    p,
  );
}

void _drawSanta(Canvas canvas, _Pens p) {
  final white = p.fill(AppColors.flameProp);
  final red = p.fill(AppColors.flameCostumeRed);
  final blush = p.fill(AppColors.flameBlush);

  canvas.drawPath(
    _scaledBody(_fixedBodyScale, const Offset(_bodyCenterX, _bodyBottom)),
    p.fill(AppColors.flameBody),
  );
  canvas.drawCircle(_growingEyeLeft, _growingEyeRadius, p.ink);
  canvas.drawCircle(_growingEyeRight, _growingEyeRadius, p.ink);
  for (final at in [_santaBlushLeft, _mirrored(_santaBlushLeft)]) {
    canvas.drawOval(
      Rect.fromCenter(
        center: at,
        width: _santaBlushSize.width,
        height: _santaBlushSize.height,
      ),
      blush,
    );
  }

  canvas.drawPath(_santaHat, red);
  canvas.drawPath(_santaBrim, p.line(AppColors.flameProp, _santaBrimWidth));
  canvas.drawCircle(_santaPompom, _santaPompomRadius, white);

  for (final (at, radius) in _santaBeardLeft) {
    canvas.drawCircle(at, radius, white);
    canvas.drawCircle(_mirrored(at), radius, white);
  }
  canvas.drawCircle(_santaBeardBottom.$1, _santaBeardBottom.$2, white);
  canvas.drawOval(_santaBeardFill, white);

  // 콧수염: 왼쪽은 바깥 끝이 올라가게, 오른쪽은 그 반대로 기울인다.
  for (final (at, tilt) in [
    (_santaMustacheLeft, -_santaMustacheTilt),
    (_mirrored(_santaMustacheLeft), _santaMustacheTilt),
  ]) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(tilt);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: _santaMustacheSize.width,
        height: _santaMustacheSize.height,
      ),
      white,
    );
    canvas.restore();
  }
  canvas.drawCircle(_santaNose, _santaNoseRadius, red);
  canvas.drawPath(_santaMouth, p.line(AppColors.flameInk, 2.6));
}

// --- 눈 맞은 불꽃이(Figma 40절 '시안 40/눈 산-1' 562:2825, 시안 좌표 그대로) ---
//
// 자라는 중 몸통·얼굴 그대로에 소품만 얹는다. 내리는 눈은 몸통 뒤에 그린다.

/// 머리 위에 쌓인 눈. 윗선은 몸통 윗선을 따라 조금 올라오고, 아랫선은 양옆이
/// 늘어지고 가운데가 올라간 곡선 하나다. 옆으로 몸통보다 2쯤 넘친다.
final Path _snowCap = parseSvgPath(
  'M25.5 68C24.5 58 31 50 39 50.5C43 50.5 45.5 53 46.5 56.5'
  'C48 46 56 33 66.5 25C69.5 23 72.5 25 72 30C72 38 79 45 87.5 52.5'
  'C92.5 57 95.5 63 95 69C93.5 73 88 74 83 71.5C76 67.5 68 62.5 60 62.5'
  'C53 62.5 49 72 39 73.5C33 74.5 26.5 73 25.5 68Z',
);

/// 내리는 눈(가운데, 반지름).
const List<(Offset, double)> _snowFlakes = [
  (Offset(22, 38), 3.2),
  (Offset(42, 22), 2.6),
  (Offset(92, 14), 2.6),
  (Offset(106, 30), 4),
  (Offset(112, 60), 2.6),
  (Offset(14, 72), 2.6),
];

/// 목도리: 몸통을 감은 띠와 오른쪽으로 내려온 끝. 둘 다 [_snowScarfWidth] 두께.
final Path _snowScarf = parseSvgPath('M31 101C45 109.5 75 109.5 89 101');
const Offset _snowScarfTailTop = Offset(77.5, 107);
const Offset _snowScarfTailBottom = Offset(77.5, 115.5);
const double _snowScarfWidth = 8;

const Offset _snowBlushLeft = Offset(39, 90.5);
const Size _snowBlushSize = Size(9.2, 6.4);

/// 눈 맞은 불꽃이의 밝은 바탕 가장자리: 쌓인 눈. 내리는 눈은 [_drawSnow]가
/// 둘레 전체에 두른다.
void _drawSnowEdge(Canvas canvas, _Pens p) =>
    _drawEdgeUnder(canvas, _snowCap, p);

/// [flakeEdge]면 내리는 눈 둘레에 잉크 선을 두른다(밝은 바탕).
void _drawSnow(Canvas canvas, _Pens p, {bool flakeEdge = false}) {
  final white = p.fill(AppColors.flameProp);
  final blush = p.fill(AppColors.flameBlush);
  final scarf = p.line(AppColors.flameCostumeRed, _snowScarfWidth);

  for (final (at, radius) in _snowFlakes) {
    if (flakeEdge) {
      _drawEdgeUnder(
        canvas,
        Path()..addOval(Rect.fromCircle(center: at, radius: radius)),
        p,
      );
    }
    canvas.drawCircle(at, radius, white);
  }
  canvas.drawPath(
    _scaledBody(_fixedBodyScale, const Offset(_bodyCenterX, _bodyBottom)),
    p.fill(AppColors.flameBody),
  );
  _drawFace(canvas, _Face.growing, p);
  for (final at in [_snowBlushLeft, _mirrored(_snowBlushLeft)]) {
    canvas.drawOval(
      Rect.fromCenter(
        center: at,
        width: _snowBlushSize.width,
        height: _snowBlushSize.height,
      ),
      blush,
    );
  }
  canvas.drawPath(_snowCap, white);
  canvas.drawPath(_snowScarf, scarf);
  canvas.drawLine(_snowScarfTailTop, _snowScarfTailBottom, scarf);
}
