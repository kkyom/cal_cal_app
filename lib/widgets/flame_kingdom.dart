part of 'flame_mascot.dart';

/// 웰컴 화면 그림 '불꽃이 왕국'(Figma `불꽃이 왕국 v2-1 · 성 앞 모임` 188:268).
///
/// 연한 성 앞에 불꽃이 일곱이 모여 화면 밖의 나를 본다. 가운데 왕관 쓴 왕,
/// 깃발 옆 윙크하는 호위, 외알 안경 신하, 탑 뒤에서 빼꼼, 아기 왕자, 숟가락
/// 요리사, 웃는 백성이다. 시안 360×292 좌표를 그대로 옮겨 받은 폭에 맞춰 같은
/// 비율로 그린다(평면, 그라데이션·그림자 없음). 부모 폭을 다 쓰고 높이는
/// [aspectRatio]로 정한다. 장식이라 읽기 도구에 아무것도 내지 않는다.
///
/// [intro]를 주면 등장 연출을 그린다. 진행 0에서는 왕만 [introFrom](앱 시작
/// 로딩 화면 불꽃이 상자, 화면 좌표)에 로딩 화면과 똑같이 그려져 있고, 왕이
/// 작아지며 제자리로 가는 동안 성·신하·왕관이 차례로 나타난다. 시간표는
/// `AppMotion.welcome*`이다. 진행 1과 [intro]가 없을 때는 같은 정지 그림이다.
class FlameKingdom extends LeafRenderObjectWidget {
  const FlameKingdom({super.key, this.intro, this.introFrom});

  /// 시안 비율(360×292).
  static const double aspectRatio = _kingdomW / _kingdomH;

  /// 등장 연출 진행(0 → 1, 시간에 비례). [AppMotion.welcomeIntro] 동안 간다.
  final Animation<double>? intro;

  /// 연출이 시작될 때 왕이 있는 상자(화면 좌표). [FlameMascot]이 같은 상자에
  /// 그리는 '자라는 중' 불꽃이와 똑같은 자리·크기에서 출발한다.
  final Rect? introFrom;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFlameKingdom(intro, introFrom);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFlameKingdom)
      ..intro = intro
      ..introFrom = introFrom;
  }
}

class _RenderFlameKingdom extends RenderBox {
  _RenderFlameKingdom(this._intro, this._introFrom);

  Animation<double>? _intro;
  set intro(Animation<double>? value) {
    if (value == _intro) return;
    if (attached) {
      _intro?.removeListener(markNeedsPaint);
      value?.addListener(markNeedsPaint);
    }
    _intro = value;
    markNeedsPaint();
  }

  Rect? _introFrom;
  set introFrom(Rect? value) {
    if (value == _introFrom) return;
    _introFrom = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _intro?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _intro?.removeListener(markNeedsPaint);
    super.detach();
  }

  static Size _fit(BoxConstraints c) {
    var width = c.hasBoundedWidth ? c.maxWidth : _kingdomW;
    var height = width / FlameKingdom.aspectRatio;
    if (height > c.maxHeight) {
      height = c.maxHeight;
      width = height * FlameKingdom.aspectRatio;
    }
    return c.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => _fit(constraints);

  @override
  void performLayout() => size = _fit(constraints);

  @override
  double computeMinIntrinsicWidth(double height) =>
      height.isFinite ? height * FlameKingdom.aspectRatio : 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      computeMinIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      width.isFinite ? width / FlameKingdom.aspectRatio : 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void paint(PaintingContext context, Offset offset) {
    final s = size.width / _kingdomW;
    final ms =
        (_intro?.value ?? 1) * AppMotion.welcomeIntro.inMilliseconds.toDouble();

    // 출발 자리: 로딩 화면 불꽃이 몸통의 바닥 가운데와 배율을 시안 좌표로 옮긴다.
    _KingPose? from;
    final box = _introFrom;
    if (box != null && ms < AppMotion.welcomeFlight.inMilliseconds) {
      final unit = box.height / _boxH;
      final bottom = globalToLocal(
        Offset(box.center.dx, box.top + _bodyBottom * unit),
      );
      from = (bottom: bottom / s, unit: unit / s);
    }

    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(s);
    _paintKingdom(canvas, s, ms, from);
    canvas.restore();
  }
}

/// 왕 몸통의 바닥 가운데(시안 좌표)와 136×120 상자 한 칸의 크기.
typedef _KingPose = ({Offset bottom, double unit});

const double _kingdomW = 360;
const double _kingdomH = 292;

/// 장면 안에서 나타나는 부분을 덮는 레이어 범위(시안 좌표).
const Rect _sceneBounds = Rect.fromLTRB(-40, -40, 400, 332);

// --- 성 (시안 좌표 그대로) ---

const List<Rect> _castleWalls = [
  Rect.fromLTWH(86, 70, 38, 128), // 왼쪽 탑
  Rect.fromLTWH(236, 70, 38, 128), // 오른쪽 탑
  Rect.fromLTWH(124, 122, 112, 76), // 성벽
  Rect.fromLTWH(152, 92, 56, 106), // 가운데 성채
  // 성가퀴
  Rect.fromLTWH(126, 112, 10, 10),
  Rect.fromLTWH(140, 112, 10, 10),
  Rect.fromLTWH(210, 112, 10, 10),
  Rect.fromLTWH(224, 112, 10, 10),
  Rect.fromLTWH(152, 82, 12, 10),
  Rect.fromLTWH(174, 82, 12, 10),
  Rect.fromLTWH(196, 82, 12, 10),
];

final List<Path> _castleRoofs = [
  parseSvgPath('M80 72L105 30L130 72Z'),
  parseSvgPath('M230 72L255 30L280 72Z'),
];

/// 위만 둥근 창. 바탕색으로 뚫린 것처럼 그린다.
const List<Rect> _castleWindows = [
  Rect.fromLTWH(99, 96, 12, 18),
  Rect.fromLTWH(249, 96, 12, 18),
  Rect.fromLTWH(174, 110, 12, 18),
];

/// 탑 뒤에서 빼꼼 내다보는 불꽃이의 몸을 가리는 왼쪽 탑 앞면.
const Rect _towerFront = Rect.fromLTWH(86, 140, 38, 58);

/// 성 위 불티(마름모): 가운데와 반지름.
const List<(Offset, double)> _kingdomSparks = [
  (Offset(40, 60), 4),
  (Offset(180, 40), 3.5),
  (Offset(322, 84), 4),
  (Offset(214, 58), 2.5),
];

// --- 불꽃이 자리: 136×120 시안 상자의 왼쪽 위와 배율 ---

const Offset _peekBox = Offset(38.2, 128.4);
const double _peekScale = 0.6;
const Offset _citizenBox = Offset(276, 132);
const double _citizenScale = 0.5;
const Offset _monocleBox = Offset(-1.2, 180.08);
const double _monocleScale = 0.62;
const Offset _chefBox = Offset(263, 179.44);
const double _chefScale = 0.66;
const Offset _guardBox = Offset(58, 180.8);
const double _guardScale = 0.7;
const Offset _princeBox = Offset(193.2, 177.92);
const double _princeScale = 0.88;

/// 왕은 상자 (114, 136.4)에 1.1배다. 연출은 몸통 바닥 가운데로 옮긴다.
const _KingPose _kingHome = (
  bottom: Offset(114 + _bodyCenterX * 1.1, 136.4 + _bodyBottom * 1.1),
  unit: 1.1,
);

/// 숟가락 요리사는 소품 자리를 내느라 몸통이 상자에서 왼쪽으로 10 옮겨 있다.
const double _chefShift = -10;

/// 신하가 튀어나올 때 커지는 기준점: 몸통 바닥 가운데.
Offset _bodyAnchor(Offset box, double scale, {double dx = 0}) =>
    box + Offset(_bodyCenterX + dx, _bodyBottom) * scale;

/// 왕 방석.
const Rect _kingCushion = Rect.fromLTWH(134, 254, 96, 20);

/// 왕관 왼쪽 위 자리(왕 상자 좌표). 왕관은 이 점을 축으로 -8° 기울어 있다.
/// 시안의 장면 좌표 (172.6, 162.56)을 왕 상자 (114, 136.4)·1.1배로 되돌린 값이라,
/// 왕을 따라 움직이고 다 앉으면 시안 자리에 온다.
const Offset _kingCrownAt = Offset((172.6 - 114) / 1.1, (162.56 - 136.4) / 1.1);
const double _kingCrownScale = 1 / 1.1;
const Offset _princeCrownAt = Offset(243.81, 237.65);
const double _crownAngle = -8 * math.pi / 180;

/// 아기 왕자 왕관은 왕 왕관(32.1 폭)을 12.6 폭으로 줄인 것이다.
const double _princeCrownScale = 12.6 / 32.1;

// 왕관(왕 크기, 왕관 상자 좌표): 뾰족 셋인 몸 + 끝 방울 셋 + 흰 보석.
final Path _crown = parseSvgPath(
  'M0 19.26L0 5.35L8.56 11.77L16.05 1.07L23.54 11.77L32.1 5.35L32.1 19.26Z',
);
const List<Offset> _crownBalls = [
  Offset(0, 5.35),
  Offset(16.05, 1.07),
  Offset(32.1, 5.35),
];
const double _crownBallRadius = 2.675;
const Offset _crownJewel = Offset(16.05, 13.37);
const double _crownJewelRadius = 2.46;
const double _crownStroke = 2.14;

// --- 자세별 얼굴·소품 (136×120 시안 상자 좌표) ---

// 외알 안경(129:2161): 왼눈 실눈, 오른눈 점 + 안경 + 줄.
final Path _monocleChain = parseSvgPath(
  'M70.5 98C71.83 104.67 75.83 109.33 82.5 112',
);

// 윙크(172:33): 왼눈만 감은 ∩.
final Path _winkEye = parseSvgPath(
  'M45.1 89.15C47.5 84.95 51.6 84.95 54 89.15',
);

/// 신하가 튀어나오는 차례: 왕 가까이부터 바깥으로.
enum _Subject { guard, prince, monocle, chef, peek, citizen }

/// [ms] 시점에 [start]부터 [length] 동안 간 정도(0~1).
double _span(double ms, Duration start, Duration length) =>
    ((ms - start.inMilliseconds) / length.inMilliseconds).clamp(0.0, 1.0);

/// 장면 전체를 시안 좌표로 그린다. [s]는 시안 1이 화면에서 차지하는 픽셀,
/// [ms]는 등장 연출 시점(다 끝났으면 [AppMotion.welcomeIntro]), [from]은 왕이
/// 출발하는 자리다(없으면 제자리).
void _paintKingdom(Canvas canvas, double s, double ms, _KingPose? from) {
  final pens = _Pens(s);

  final castle = AppMotion.fadeIn.transform(
    _span(ms, AppMotion.welcomeCastleStart, AppMotion.welcomeCastleFade),
  );
  _faded(
    canvas,
    castle,
    () => _paintCastle(canvas, pens),
    bounds: _sceneBounds,
  );

  final sparks = AppMotion.fadeIn.transform(
    _span(ms, AppMotion.welcomeSparksStart, AppMotion.welcomeSparksFade),
  );
  _faded(
    canvas,
    sparks,
    () => _paintSparks(canvas, pens),
    bounds: _sceneBounds,
  );

  // 신하 하나: [anchor]를 기준으로 작은 크기에서 커지며(살짝 넘쳤다 돌아옴)
  // 나타난다.
  void subject(_Subject who, Offset anchor, VoidCallback draw) {
    final p = _span(
      ms,
      AppMotion.welcomeSubjectsStart +
          AppMotion.welcomeSubjectStagger * who.index,
      AppMotion.welcomeSubjectPop,
    );
    if (p <= 0) return;
    const start = AppMotion.welcomeSubjectFromScale;
    final scale = start + (1 - start) * AppMotion.grow.transform(p);
    final opacity = AppMotion.fadeIn.transform((p * 2).clamp(0.0, 1.0));
    _faded(canvas, opacity, () {
      canvas.save();
      canvas.translate(anchor.dx, anchor.dy);
      canvas.scale(scale);
      canvas.translate(-anchor.dx, -anchor.dy);
      draw();
      canvas.restore();
    }, bounds: _sceneBounds);
  }

  // 뒤에서 앞으로. 빼꼼은 왼쪽 탑 뒤에 있어 탑 앞면으로 몸을 가린다. 탑
  // 앞면은 성이 다 나타난 뒤에만 그린다. 반투명한 성 위에 반투명으로 겹치면
  // 그 칸만 진해진다. 빼꼼은 성이 다 나타난 뒤에 튀어나오므로 늦지 않는다.
  subject(
    _Subject.peek,
    _bodyAnchor(_peekBox, _peekScale),
    () => _flame(canvas, s, _peekBox, _peekScale, _paintPeek),
  );
  if (castle >= 1) {
    canvas.drawRect(_towerFront, pens.fill(AppColors.flameCushion));
  }
  subject(
    _Subject.citizen,
    _bodyAnchor(_citizenBox, _citizenScale),
    () => _flame(canvas, s, _citizenBox, _citizenScale, (c, p) {
      _paintBody(c, p, FlameState.reached);
      _drawFace(c, _Face.reached, p);
    }),
  );
  subject(
    _Subject.monocle,
    _bodyAnchor(_monocleBox, _monocleScale),
    () => _flame(canvas, s, _monocleBox, _monocleScale, _paintMonocle),
  );
  subject(
    _Subject.chef,
    _bodyAnchor(_chefBox, _chefScale, dx: _chefShift),
    () => _flame(canvas, s, _chefBox, _chefScale, _paintChef),
  );
  subject(_Subject.guard, _bodyAnchor(_guardBox, _guardScale), () {
    _flame(canvas, s, _guardBox, _guardScale, _paintWink);
    _paintGuardFlag(canvas, pens);
  });

  // 방석은 왕이 거의 내려앉을 때 가운데에서 양옆으로 펴진다.
  final cushion = AppMotion.settle.transform(
    _span(ms, AppMotion.welcomeCushionStart, AppMotion.welcomeCushionGrow),
  );
  _faded(canvas, cushion, () {
    final r = _kingCushion;
    final width = r.width * (0.5 + 0.5 * cushion);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: r.center, width: width, height: r.height),
        Radius.circular(r.height / 2),
      ),
      pens.fill(AppColors.flameCushion),
    );
  }, bounds: _sceneBounds);

  _paintKing(canvas, s, ms, from);

  subject(_Subject.prince, _bodyAnchor(_princeBox, _princeScale), () {
    // 아기 왕자는 '어제 기록 없음' 몸통·얼굴만 쓴다(달력 소품 없음).
    _flame(canvas, s, _princeBox, _princeScale, (c, p) {
      _paintBody(c, p, FlameState.missedYesterday);
      _drawFace(c, _Face.missedYesterday, p);
    });
    _paintCrown(canvas, s, _princeCrownAt, _princeCrownScale);
  });
}

/// 왕: 로딩 화면 불꽃이와 같은 '자라는 중' 몸통·얼굴이 [from]에서 제자리로
/// 가며 작아진다. 모양은 그대로라 위치·크기만 이어서 바뀐다. 다 오면 왕관이
/// 위에서 내려와 앉고, 닿는 순간 왕이 한 번 살짝 눌렸다 돌아온다.
void _paintKing(Canvas canvas, double s, double ms, _KingPose? from) {
  var pose = _kingHome;
  if (from != null) {
    final t = AppMotion.travel.transform(
      _span(ms, Duration.zero, AppMotion.welcomeFlight),
    );
    pose = (
      bottom: Offset.lerp(from.bottom, _kingHome.bottom, t)!,
      unit: from.unit + (_kingHome.unit - from.unit) * t,
    );
  }
  final settle = _span(
    ms,
    AppMotion.welcomeKingSettleStart,
    AppMotion.welcomeKingSettle,
  );
  final squash =
      1 - (1 - AppMotion.welcomeKingSquash) * math.sin(math.pi * settle);

  canvas.save();
  canvas.translate(pose.bottom.dx, pose.bottom.dy);
  canvas.scale(pose.unit, pose.unit * squash);
  canvas.translate(-_bodyCenterX, -_bodyBottom);
  final pens = _Pens(s * pose.unit);
  _paintBody(canvas, pens, FlameState.growing);
  _drawFace(canvas, _Face.growing, pens);

  final crown = _span(
    ms,
    AppMotion.welcomeCrownStart,
    AppMotion.welcomeCrownDrop,
  );
  if (crown > 0) {
    final lift =
        AppMotion.welcomeCrownLift * (1 - AppMotion.settle.transform(crown));
    _faded(
      canvas,
      AppMotion.fadeIn.transform((crown * 1.6).clamp(0.0, 1.0)),
      () {
        _paintCrown(
          canvas,
          s * pose.unit,
          _kingCrownAt + Offset(0, -lift),
          _kingCrownScale,
        );
      },
    );
  }
  canvas.restore();
}

void _paintCastle(Canvas canvas, _Pens p) {
  final wall = p.fill(AppColors.flameCushion);
  for (final r in _castleWalls) {
    canvas.drawRect(r, wall);
  }
  for (final roof in _castleRoofs) {
    canvas.drawPath(roof, wall);
  }
  final hole = p.fill(AppColors.bgApp);
  for (final r in _castleWindows) {
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        r,
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      ),
      hole,
    );
  }
  // 탑 깃발: 깃대 + 꼭지 + 주황 삼각 깃발.
  for (final dx in const [0.0, 150.0]) {
    _paintFlag(
      canvas,
      p,
      pole: Rect.fromLTWH(104 + dx, 12, 2, 19),
      cloth: Rect.fromLTWH(106 + dx, 16, 13, 9),
    );
  }
}

void _paintSparks(Canvas canvas, _Pens p) {
  final spark = p.fill(AppColors.flameBody);
  for (final (c, r) in _kingdomSparks) {
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - r)
        ..lineTo(c.dx + r, c.dy)
        ..lineTo(c.dx, c.dy + r)
        ..lineTo(c.dx - r, c.dy)
        ..close(),
      spark,
    );
  }
}

/// 깃대(잉크, 둥근 끝) 위에 지름 5 꼭지를 얹고, 깃대 오른쪽에 [cloth] 상자를
/// 채우는 오른쪽 뾰족 삼각 깃발을 단다.
void _paintFlag(
  Canvas canvas,
  _Pens p, {
  required Rect pole,
  required Rect cloth,
}) {
  canvas.drawRRect(
    RRect.fromRectAndRadius(pole, const Radius.circular(1)),
    p.ink,
  );
  canvas.drawCircle(pole.topCenter, 2.5, p.ink);
  canvas.drawPath(
    Path()
      ..moveTo(cloth.left, cloth.top)
      ..lineTo(cloth.right, cloth.center.dy)
      ..lineTo(cloth.left, cloth.bottom)
      ..close(),
    p.fill(AppColors.flameBody),
  );
}

void _paintGuardFlag(Canvas canvas, _Pens p) => _paintFlag(
  canvas,
  p,
  pole: const Rect.fromLTWH(129, 170, 2, 90),
  cloth: const Rect.fromLTWH(131, 174, 22, 16),
);

/// 시안 상자 [box]에 [scale]배로 불꽃이 하나를 그린다. 붓 굵기 하한은
/// 화면 배율 [s]까지 곱한 실제 크기로 잰다.
void _flame(
  Canvas canvas,
  double s,
  Offset box,
  double scale,
  void Function(Canvas, _Pens) draw,
) {
  canvas.save();
  canvas.translate(box.dx, box.dy);
  canvas.scale(scale);
  draw(canvas, _Pens(s * scale));
  canvas.restore();
}

void _paintBody(Canvas canvas, _Pens p, FlameState state) {
  final body = _bodyFor(state);
  canvas.drawPath(
    _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
    p.fill(AppColors.flameBody),
  );
}

// 빼꼼 놀람(129:2190): 얼굴이 몸통 왼쪽으로 치우친 큰 눈·동그란 입.
void _paintPeek(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  canvas.drawCircle(const Offset(40.5, 87.5), 5.5, p.ink);
  canvas.drawCircle(const Offset(61.5, 87.5), 5.5, p.ink);
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(51, 103), width: 7, height: 9),
    p.ink,
  );
}

void _paintMonocle(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  canvas.drawLine(
    const Offset(45.5, 88.5),
    const Offset(53.5, 88.5),
    p.line(AppColors.flameInk, 3),
  );
  canvas.drawCircle(const Offset(70.44, 88.44), 4.44, p.ink);
  canvas.drawCircle(
    const Offset(70.5, 88.5),
    8.25,
    p.line(AppColors.flameInk, 2.5),
  );
  canvas.drawPath(_monocleChain, p.line(AppColors.flameInk, 1.5));
  canvas.drawLine(
    const Offset(57, 102),
    const Offset(63, 102),
    p.line(AppColors.flameInk, 2.5),
  );
}

void _paintChef(Canvas canvas, _Pens p) {
  canvas.save();
  canvas.translate(_chefShift, 0);
  _paintBody(canvas, p, FlameState.growing);
  _drawFace(canvas, _Face.growing, p);
  canvas.restore();
  canvas.drawOval(const Rect.fromLTWH(90, 58, 16, 20), p.ink);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(95.5, 74, 5, 30),
      const Radius.circular(2.5),
    ),
    p.ink,
  );
}

void _paintWink(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  canvas.drawPath(_winkEye, p.line(AppColors.flameInk, 3.11));
  canvas.drawCircle(const Offset(70.3, 88.21), 4.44, p.ink);
  canvas.drawPath(_growingMouth, p.line(AppColors.flameInk, 3.11));
}

/// 왕관을 [at](왼쪽 위)에 -8° 기울여 [scale]배로 그린다. [s]는 지금 좌표 1이
/// 화면에서 차지하는 픽셀이다.
void _paintCrown(Canvas canvas, double s, Offset at, double scale) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(_crownAngle);
  canvas.scale(scale);
  final p = _Pens(s * scale);
  canvas.drawPath(_crown, p.ink);
  canvas.drawPath(_crown, p.line(AppColors.flameInk, _crownStroke));
  for (final c in _crownBalls) {
    canvas.drawCircle(c, _crownBallRadius, p.ink);
  }
  canvas.drawCircle(
    _crownJewel,
    _crownJewelRadius,
    p.fill(AppColors.flameProp),
  );
  canvas.restore();
}
