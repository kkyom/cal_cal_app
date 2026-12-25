part of 'flame_mascot.dart';

/// 웰컴 화면 그림 '불꽃이 식당'(Figma 31절 `그림/불꽃이 식당 · 웰컴` 403:606,
/// 불꽃이는 30절 `웰컴 불꽃이` 402:1134).
///
/// 식탁 뒤 가운데에서 숟가락 든 불꽃이(주인공)가 화면 밖의 나를 본다. 왼쪽은
/// 뒤집개로 패티를 띄운 셰프, 오른쪽은 머리띠 매고 덤벨 드는 불꽃이(먹든 ↔
/// 말든)이고, 식탁 앞에서는 닭다리 든 도둑을 경찰이 쫓는다. 시안 360×212
/// 좌표를 그대로 옮겨 받은 폭에 맞춰 같은 비율로 그린다(평면, 그라데이션·그림자
/// 없음). 부모 폭을 다 쓰고 높이는 [aspectRatio]로 정한다. 장식이라 읽기 도구에
/// 아무것도 내지 않는다.
///
/// [intro]를 주면 등장 연출을 그린다. 진행 0에서는 주인공만 [introFrom](앱 시작
/// 로딩 화면 불꽃이 상자, 화면 좌표)에 로딩 화면과 똑같이 그려져 있고, 주인공이
/// 작아지며 제자리로 가는 동안 식탁·손님이 차례로 나타나고 숟가락이 손에 들어온다.
/// 시간표는 `AppMotion.welcome*`이다. 진행 1과 [intro]가 없을 때는 같은 정지
/// 그림이다.
class FlameDiner extends LeafRenderObjectWidget {
  const FlameDiner({super.key, this.intro, this.introFrom});

  /// 시안 비율(360×212).
  static const double aspectRatio = _dinerW / _dinerH;

  /// 등장 연출 진행(0 → 1, 시간에 비례). [AppMotion.welcomeIntro] 동안 간다.
  final Animation<double>? intro;

  /// 연출이 시작될 때 주인공이 있는 상자(화면 좌표). [FlameMascot]이 같은 상자에
  /// 그리는 '자라는 중' 불꽃이와 똑같은 자리·크기에서 출발한다.
  final Rect? introFrom;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFlameDiner(intro, introFrom);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFlameDiner)
      ..intro = intro
      ..introFrom = introFrom;
  }
}

class _RenderFlameDiner extends RenderBox {
  _RenderFlameDiner(this._intro, this._introFrom);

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
    var width = c.hasBoundedWidth ? c.maxWidth : _dinerW;
    var height = width / FlameDiner.aspectRatio;
    if (height > c.maxHeight) {
      height = c.maxHeight;
      width = height * FlameDiner.aspectRatio;
    }
    return c.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => _fit(constraints);

  @override
  void performLayout() => size = _fit(constraints);

  @override
  double computeMinIntrinsicWidth(double height) =>
      height.isFinite ? height * FlameDiner.aspectRatio : 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      computeMinIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      width.isFinite ? width / FlameDiner.aspectRatio : 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void paint(PaintingContext context, Offset offset) {
    final s = size.width / _dinerW;
    final ms =
        (_intro?.value ?? 1) * AppMotion.welcomeIntro.inMilliseconds.toDouble();

    // 출발 자리: 로딩 화면 불꽃이 몸통의 바닥 가운데와 배율을 시안 좌표로 옮긴다.
    _HeroPose? from;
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
    _paintDiner(canvas, s, ms, from);
    canvas.restore();
  }
}

/// 주인공 몸통의 바닥 가운데(시안 좌표)와 136×120 상자 한 칸의 크기.
typedef _HeroPose = ({Offset bottom, double unit});

/// 손님 불꽃이 자리: 몸통 바닥 가운데(시안 좌표), 배율, 앞으로 기운 각도(도,
/// 바닥 가운데 기준).
typedef _Seat = ({Offset bottom, double scale, double tilt});

const double _dinerW = 360;
const double _dinerH = 212;

/// 장면 안에서 나타나는 부분을 덮는 레이어 범위(시안 좌표).
const Rect _dinerBounds = Rect.fromLTRB(-40, -40, 400, 252);

/// 주인공은 바닥 가운데 (180, 122)에 1.1배다. 몸 아래쪽은 식탁에 가린다.
const _HeroPose _heroHome = (bottom: Offset(180, 122), unit: 1.1);

const _Seat _chefSeat = (bottom: Offset(38, 178), scale: 0.62, tilt: 0);
const _Seat _gymSeat = (bottom: Offset(310, 178), scale: 0.6, tilt: 0);
const _Seat _policeSeat = (bottom: Offset(148, 204), scale: 0.46, tilt: 8);
const _Seat _thiefSeat = (bottom: Offset(218, 204), scale: 0.46, tilt: 10);

/// 손님이 튀어나오는 차례: 식탁 양옆부터, 추격전은 달아나는 도둑이 먼저.
enum _Guest { chef, gym, thief, police }

/// 식탁 위 불티(마름모): 가운데와 반지름.
const List<(Offset, double)> _dinerSparks = [
  (Offset(52, 48), 4),
  (Offset(326, 44), 4),
  (Offset(252, 16), 2.6),
  (Offset(112, 24), 3),
];

// --- 소품 (136×120 시안 상자 좌표, 몸통 가운데 x 60) ---

/// 숟가락을 쥔 손 가운데. 숟가락은 이 점을 기준으로 커지며 손에 들어온다.
const Offset _spoonHand = Offset(95.5, 90);

// 셰프 모자: 둥근 머리 셋과 띠를 이은 한 윤곽선. 왼쪽 띠 옆선은 머리 왼선을 선
// 굵기 반(1.3)만큼 안으로 민 곡선이라 잉크 바깥 가장자리가 머리선과 이어지고,
// 오른쪽 옆선은 곧은 선이며 아래 모서리만 머리 오른선 위에 있다.
final Path _chefHat = parseSvgPath(
  'M49.13 63.16C49.52 60.13 50.18 57.4 51.25 54.44'
  'C49.75 50.44 44.25 48.44 44.25 42.44C44.25 35.94 49.75 31.94 55.75 32.94'
  'C57.75 26.94 63.25 23.94 69.25 23.94C75.25 23.94 80.75 26.94 82.75 32.94'
  'C88.75 31.94 94.25 35.94 94.25 42.44C94.25 48.44 88.75 50.44 86.25 54.44'
  'L88.53 63.8C76.53 67.2 61.13 66.56 49.13 63.16Z',
);

/// 띠 윗선(위로 볼록)과 그 선 가운데에서 솟는 주름 셋.
final List<Path> _chefHatLines = [
  parseSvgPath('M51.25 54.44C62.75 51.94 74.75 51.94 86.25 54.44'),
  parseSvgPath('M59.95 53.03C59.95 48.94 58.75 45.44 56.75 42.44'),
  parseSvgPath('M68.75 52.57C68.75 47.44 69.25 43.44 70.45 39.94'),
  parseSvgPath('M77.55 53.03C77.55 49.24 78.85 45.94 80.85 43.24'),
];

// 머리띠: 양 끝이 몸 왼옆선(작은 봉우리 바깥선)·머리 오른선을 선 굵기 반(1.2)만큼
// 안으로 민 곡선이다.
final Path _headband = parseSvgPath(
  'M25.61 75.81C26.38 72.89 27.4 70.56 28.88 68.12C48 61.5 72 61.5 91.48 68.08'
  'C92.86 70.58 93.78 72.94 94.47 75.78C72 69.5 48 69.5 25.61 75.81Z',
);

/// 힘주는 얼굴: > < 눈과 일자 입.
final List<Path> _effortFace = [
  parseSvgPath('M44.5 83.5L52 88.2L44.5 93'),
  parseSvgPath('M75.3 83.5L67.8 88.2L75.3 93'),
  parseSvgPath('M56 100.5L64 100.5'),
];

final List<Path> _sweatDrops = [
  parseSvgPath('M30 40C26 46.5 26 51 30 51C34 51 34 46.5 30 40Z'),
  parseSvgPath('M21 52C18 57 18 60.5 21 60.5C24 60.5 24 57 21 52Z'),
];

/// 도둑 눈가리개 뒤로 날리는 매듭과 웃는 입.
final Path _maskKnot = parseSvgPath('M24 79L35 84L35 92L22 95L27 87Z');
final Path _thiefGrin = parseSvgPath('M53 100.5C57 104.5 63 104.5 67 100.5');

/// 닭다리 살(닭다리 상자 좌표: 손 쪽 뼈 끝이 원점 아래)과 윤기.
final Path _drumstickMeat = parseSvgPath(
  'M-3 -14C-13 -17 -17 -30 -11 -39C-5 -48 10 -48 14 -38C18 -28 10 -18 3 -14Z',
);
final Path _drumstickShine = parseSvgPath('M-7 -33C-6 -38 -2 -41 2 -41');

// 경찰 모자: 윗면이 납작하고 위가 넓은 정모 한 덩어리. 띠(y 54~62) 옆선은 머리
// 윤곽 그대로이고, 챙은 띠 아랫선에서 이어져 오른쪽 앞으로 나온다. 윗면이 불꽃
// 끝(y 29.6)을 덮는다.
final Path _policeCap = parseSvgPath(
  'M47.99 62C48.4 59.3 49.08 56.63 50.03 54'
  'C47.5 50 43 45 41.5 38.5C40.6 34.5 42.5 30.5 47.5 29.3'
  'C57 27 79 26 88 27C93.5 27.6 95.6 31.3 94.4 35.6C92.8 41.5 87 48.5 80.65 54'
  'C82.22 55.52 83.88 57.06 85.58 58.63C86.72 59.72 87.77 60.84 88.74 62'
  'C92.5 62 96.5 62.2 98.8 63.2C101.6 64.4 101 68.6 97.2 68.6'
  'C85 68.6 72 66.4 62 64.6C56 63.6 51.5 62.6 47.99 62Z',
);
final Path _policeCapStripe = parseSvgPath(
  'M48.47 59.4C48.7 58.33 48.98 57.26 49.3 56.2L82.96 56.2'
  'C83.82 57 84.69 57.81 85.58 58.63C85.84 58.89 86.1 59.14 86.36 59.4Z',
);
final Path _policeBadge = parseSvgPath(
  'M67 35L72.5 37.3L71.6 41.9L67 43.8L62.4 41.9L61.5 37.3Z',
);

// --- 음식 (음식 상자 좌표: 바닥 가운데가 원점) ---

final Path _burgerBun = parseSvgPath('M-28 -24C-28 -48 28 -48 28 -24Z');
final Path _burgerCheese = parseSvgPath('M-27 -21L27 -21L24 -24L-24 -24Z');
final Path _burgerDrip = parseSvgPath('M8 -21L16 -21L12 -15Z');
const List<Offset> _sesame = [
  Offset(-12, -33),
  Offset(0, -38),
  Offset(12, -33),
  Offset(-4, -29),
  Offset(8, -29),
];
final Path _friesBox = parseSvgPath('M-18 -28L18 -28L14 0L-14 0Z');
final Path _friesSmile = parseSvgPath('M-8 -18C-4 -12 4 -12 8 -18');

/// 감자튀김 다섯 가닥의 가운데 x와 윗끝 y(폭 5, 길이 26).
const List<Offset> _fries = [
  Offset(-11, -46),
  Offset(-5, -52),
  Offset(1, -47),
  Offset(7, -53),
  Offset(12, -45),
];

/// [ms] 시점에 [start]부터 [length] 동안 간 정도(0~1).
double _span(double ms, Duration start, Duration length) =>
    ((ms - start.inMilliseconds) / length.inMilliseconds).clamp(0.0, 1.0);

/// 튀어나오는 정도 [p](0~1)의 크기(작은 크기에서 살짝 넘쳤다 돌아옴)와 불투명도.
({double scale, double opacity}) _pop(double p) {
  const start = AppMotion.welcomeGuestFromScale;
  return (
    scale: start + (1 - start) * AppMotion.grow.transform(p),
    opacity: AppMotion.fadeIn.transform((p * 2).clamp(0.0, 1.0)),
  );
}

/// 장면 전체를 시안 좌표로 그린다. [s]는 시안 1이 화면에서 차지하는 픽셀,
/// [ms]는 등장 연출 시점(다 끝났으면 [AppMotion.welcomeIntro]), [from]은 주인공이
/// 출발하는 자리다(없으면 제자리).
void _paintDiner(Canvas canvas, double s, double ms, _HeroPose? from) {
  final pens = _Pens(s);

  final sparks = AppMotion.fadeIn.transform(
    _span(ms, AppMotion.welcomeSparksStart, AppMotion.welcomeSparksFade),
  );
  _faded(
    canvas,
    sparks,
    () => _paintDinerSparks(canvas, pens),
    bounds: _dinerBounds,
  );

  // 주인공은 식탁 뒤에 앉아 몸 아래쪽이 식탁에 가린다.
  _paintHero(canvas, s, ms, from);

  final table = AppMotion.fadeIn.transform(
    _span(ms, AppMotion.welcomeTableStart, AppMotion.welcomeTableFade),
  );
  _faded(canvas, table, () => _paintTable(canvas, pens), bounds: _dinerBounds);

  // 손님 하나: 몸통 바닥 가운데를 기준으로 작은 크기에서 커지며 나타난다.
  void guest(_Guest who, _Seat seat, void Function(Canvas, _Pens) draw) {
    final p = _span(
      ms,
      AppMotion.welcomeGuestsStart + AppMotion.welcomeGuestStagger * who.index,
      AppMotion.welcomeGuestPop,
    );
    if (p <= 0) return;
    final pop = _pop(p);
    _faded(canvas, pop.opacity, () {
      canvas.save();
      canvas.translate(seat.bottom.dx, seat.bottom.dy);
      canvas.scale(seat.scale * pop.scale);
      if (seat.tilt != 0) canvas.rotate(seat.tilt * math.pi / 180);
      canvas.translate(-_bodyCenterX, -_bodyBottom);
      draw(canvas, _Pens(s * seat.scale * pop.scale));
      canvas.restore();
    }, bounds: _dinerBounds);
  }

  guest(_Guest.chef, _chefSeat, _paintChef);
  guest(_Guest.gym, _gymSeat, _paintGym);
  guest(_Guest.police, _policeSeat, _paintPolice);
  guest(_Guest.thief, _thiefSeat, _paintThief);
}

/// 주인공: 로딩 화면 불꽃이와 같은 '자라는 중' 몸통·얼굴이 [from]에서 제자리로
/// 가며 작아진다. 몸통은 그대로이고, 얼굴은 날아가는 동안 볼터치·두 팔이 있는 로딩
/// 화면 얼굴에서 식당 얼굴로 바뀐다. 다 오면
/// 숟가락이 손에 쏙 들어오고, 그때 주인공이 한 번 살짝 눌렸다 돌아온다.
void _paintHero(Canvas canvas, double s, double ms, _HeroPose? from) {
  var pose = _heroHome;
  if (from != null) {
    final t = AppMotion.travel.transform(
      _span(ms, Duration.zero, AppMotion.welcomeFlight),
    );
    pose = (
      bottom: Offset.lerp(from.bottom, _heroHome.bottom, t)!,
      unit: from.unit + (_heroHome.unit - from.unit) * t,
    );
  }
  final settle = _span(
    ms,
    AppMotion.welcomeHeroSettleStart,
    AppMotion.welcomeHeroSettle,
  );
  final squash =
      1 - (1 - AppMotion.welcomeHeroSquash) * math.sin(math.pi * settle);

  canvas.save();
  canvas.translate(pose.bottom.dx, pose.bottom.dy);
  canvas.scale(pose.unit, pose.unit * squash);
  canvas.translate(-_bodyCenterX, -_bodyBottom);
  final pens = _Pens(s * pose.unit);
  _paintBody(canvas, pens, FlameState.growing);
  // 로딩 화면의 불꽃이(볼터치·두 팔)에서 식당 손님 얼굴로 날아가며 바뀐다. 숟가락을
  // 쥐는 손은 따로 있어 두 팔은 그 전에 사라진다.
  final arrived = from == null
      ? 1.0
      : _span(ms, Duration.zero, AppMotion.welcomeFlight);
  _faded(
    canvas,
    1 - arrived,
    () => _drawFace(canvas, _Face.growingArms, pens),
  );
  _faded(canvas, arrived, () => _drawFace(canvas, _Face.growing, pens));

  final spoon = _span(
    ms,
    AppMotion.welcomeSpoonStart,
    AppMotion.welcomeSpoonPop,
  );
  if (spoon > 0) {
    final pop = _pop(spoon);
    _faded(canvas, pop.opacity, () {
      canvas.save();
      canvas.translate(_spoonHand.dx, _spoonHand.dy);
      canvas.scale(pop.scale);
      canvas.translate(-_spoonHand.dx, -_spoonHand.dy);
      _drawSpoon(canvas, pens);
      canvas.restore();
    });
  }
  canvas.restore();
}

void _paintDinerSparks(Canvas canvas, _Pens p) {
  final spark = p.fill(AppColors.flameBody);
  for (final (c, r) in _dinerSparks) {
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

/// 식탁: 연한 식탁보(아래 가장자리 물결) + 상판 + 가운데 빈 접시, 왼쪽 햄버거와
/// 오른쪽 감자튀김. 음식은 남색 면만 쓴다(주황은 불꽃이만).
void _paintTable(Canvas canvas, _Pens p) {
  final cloth = p.fill(AppColors.flameCushion);
  canvas.drawRect(const Rect.fromLTWH(80, 122, 200, 46), cloth);
  for (var x = 84.0; x <= 276; x += 16) {
    canvas.drawCircle(Offset(x, 168), 8, cloth);
  }
  canvas.drawRRect(
    RRect.fromLTRBR(74, 114, 286, 124, const Radius.circular(5)),
    p.fill(AppColors.flameScene),
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(180, 113), width: 80, height: 14),
    p.fill(AppColors.flameProp),
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(180, 113), width: 54, height: 8),
    cloth,
  );
  _food(canvas, p, const Offset(112, 114), 0.82, _drawBurger);
  _food(canvas, p, const Offset(254, 114), 0.78, _drawFries);
}

/// 음식 하나를 바닥 가운데 [at]에 [scale]배로 그린다.
void _food(
  Canvas canvas,
  _Pens p,
  Offset at,
  double scale,
  void Function(Canvas, _Pens) draw,
) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(scale);
  draw(canvas, _Pens(p.scale * scale));
  canvas.restore();
}

void _drawBurger(Canvas canvas, _Pens p) {
  final bun = p.fill(AppColors.flameScene);
  final white = p.fill(AppColors.flameProp);
  canvas.drawRRect(
    RRect.fromLTRBR(-28, -12, 28, 0, const Radius.circular(5)),
    bun,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(-30, -21, 30, -11, const Radius.circular(5)),
    p.fill(AppColors.flameSceneDeep),
  );
  canvas.drawPath(_burgerCheese, white);
  canvas.drawPath(_burgerDrip, white);
  canvas.drawPath(_burgerBun, bun);
  for (final c in _sesame) {
    canvas.drawOval(Rect.fromCenter(center: c, width: 4.4, height: 2.6), white);
  }
}

void _drawFries(Canvas canvas, _Pens p) {
  final fry = p.fill(AppColors.flameCushion);
  for (final f in _fries) {
    canvas.drawRRect(
      RRect.fromLTRBR(
        f.dx - 2.5,
        f.dy,
        f.dx + 2.5,
        f.dy + 26,
        const Radius.circular(1.5),
      ),
      fry,
    );
  }
  canvas.drawPath(_friesBox, p.fill(AppColors.flameScene));
  canvas.drawPath(_friesSmile, p.line(AppColors.flameProp, 2.6));
}

/// [center]를 축으로 [degrees]만큼 돌린다(시계 방향이 +).
void _rotateAbout(Canvas canvas, Offset center, double degrees) {
  canvas.translate(center.dx, center.dy);
  canvas.rotate(degrees * math.pi / 180);
  canvas.translate(-center.dx, -center.dy);
}

/// 소품을 쥔 손: 카메라 엄지처럼 몸통색 타원을 몸통 옆선에 반쯤 걸쳐 소품 위에
/// 얹는다.
void _drawHand(
  Canvas canvas,
  _Pens p,
  Offset center,
  Size size,
  double degrees,
) {
  canvas.save();
  _rotateAbout(canvas, center, degrees);
  canvas.drawOval(
    Rect.fromCenter(center: center, width: size.width, height: size.height),
    p.fill(AppColors.flameBody),
  );
  canvas.restore();
}

/// 오른손에 세워 든 숟가락(12° 기울임)과 손.
void _drawSpoon(Canvas canvas, _Pens p) {
  canvas.save();
  _rotateAbout(canvas, const Offset(96, 90), 12);
  canvas.drawRRect(
    RRect.fromLTRBR(93.6, 62, 98.4, 102, const Radius.circular(2.4)),
    p.ink,
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(96, 54), width: 16, height: 21),
    p.ink,
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(93.6, 50.5), width: 4.4, height: 7.2),
    p.fill(AppColors.flameProp),
  );
  canvas.restore();
  _drawHand(canvas, p, _spoonHand, const Size(11, 13), 12);
}

/// 셰프: 기본 얼굴, 셰프 모자, 뒤집개(28°)로 패티를 띄운 순간.
void _paintChef(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  _drawFace(canvas, _Face.growing, p);

  final hatLine = p.line(AppColors.flameInk, 2.6);
  canvas.drawPath(_chefHat, p.fill(AppColors.flameProp));
  canvas.drawPath(_chefHat, hatLine);
  for (final line in _chefHatLines) {
    canvas.drawPath(line, hatLine);
  }

  canvas.save();
  _rotateAbout(canvas, const Offset(96, 92), 28);
  canvas.drawRRect(
    RRect.fromLTRBR(93.6, 58, 98.4, 102, const Radius.circular(2.4)),
    p.ink,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(86, 36, 106, 60, const Radius.circular(4)),
    p.ink,
  );
  final slot = p.line(AppColors.flameProp, 2.2);
  for (final x in const [91.5, 96.0, 100.5]) {
    canvas.drawLine(Offset(x, 41), Offset(x, 53), slot);
  }
  canvas.restore();
  _drawHand(canvas, p, const Offset(95.5, 92), const Size(11, 13), 28);

  canvas.save();
  canvas.translate(110, 16);
  canvas.rotate(-14 * math.pi / 180);
  canvas.drawRRect(
    RRect.fromLTRBR(-13, -5, 13, 5, const Radius.circular(5)),
    p.fill(AppColors.flameSceneDeep),
  );
  canvas.restore();
  final flip = p.line(AppColors.flameScene, 2.4);
  canvas.drawLine(const Offset(98, 22), const Offset(101, 26), flip);
  canvas.drawLine(const Offset(120, 24), const Offset(117, 28), flip);
}

/// 덤벨: 힘주는 얼굴, 흰 머리띠, 오른손에 세워 든 덤벨(−10°), 땀 두 방울.
void _paintGym(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  final face = p.line(AppColors.flameInk, 3.1);
  for (final line in _effortFace) {
    canvas.drawPath(line, face);
  }
  canvas.drawPath(_headband, p.fill(AppColors.flameProp));
  canvas.drawPath(_headband, p.line(AppColors.flameInk, 2.4));

  canvas.save();
  _rotateAbout(canvas, const Offset(102, 80), -10);
  canvas.drawRRect(
    RRect.fromLTRBR(86, 77.6, 118, 82.4, const Radius.circular(2.4)),
    p.ink,
  );
  for (final x in const [84.0, 111.0]) {
    canvas.drawRRect(
      RRect.fromLTRBR(x, 69, x + 9, 91, const Radius.circular(3)),
      p.ink,
    );
  }
  canvas.restore();
  _drawHand(canvas, p, const Offset(102, 80), const Size(11, 13), -10);

  final sweat = p.fill(AppColors.flameScene);
  for (final drop in _sweatDrops) {
    canvas.drawPath(drop, sweat);
  }
}

/// 몸 뒤로 남는 속도선 셋(달리는 도둑·경찰).
void _drawSpeedLines(Canvas canvas, _Pens p) {
  final line = p.line(AppColors.flameScene, 4);
  canvas.drawLine(const Offset(-4, 74), const Offset(10, 74), line);
  canvas.drawLine(const Offset(-12, 88), const Offset(6, 88), line);
  canvas.drawLine(const Offset(-4, 102), const Offset(10, 102), line);
}

/// 도둑: 눈가리개(뒤로 날리는 매듭) 아래 흰 눈, 웃는 입, 닭다리 들고 달아남.
void _paintThief(Canvas canvas, _Pens p) {
  _drawSpeedLines(canvas, p);
  _paintBody(canvas, p, FlameState.growing);
  canvas.drawPath(_maskKnot, p.ink);
  canvas.drawRRect(
    RRect.fromLTRBR(34, 80.5, 85, 96, const Radius.circular(7.75)),
    p.ink,
  );
  final white = p.fill(AppColors.flameProp);
  canvas.drawCircle(const Offset(49.52, 88.21), 3, white);
  canvas.drawCircle(const Offset(70.3, 88.21), 3, white);
  canvas.drawPath(_thiefGrin, p.line(AppColors.flameInk, 3.1));

  canvas.save();
  canvas.translate(97, 90);
  canvas.rotate(24 * math.pi / 180);
  final bone = p.fill(AppColors.flameScene);
  canvas.drawRect(const Rect.fromLTWH(-2.6, -16, 5.2, 24), bone);
  canvas.drawCircle(const Offset(-3, 9), 3.8, bone);
  canvas.drawCircle(const Offset(3, 9), 3.8, bone);
  canvas.drawPath(_drumstickMeat, p.fill(AppColors.flameSceneDeep));
  canvas.drawPath(_drumstickShine, p.line(AppColors.flameCushion, 2.6));
  canvas.restore();
  _drawHand(canvas, p, const Offset(96.5, 90), const Size(11, 12), 24);
}

/// 경찰: 결심한 눈썹·점 눈, 호루라기, 경찰 모자, 호루라기 소리 선 셋.
void _paintPolice(Canvas canvas, _Pens p) {
  _drawSpeedLines(canvas, p);
  _paintBody(canvas, p, FlameState.growing);
  canvas.drawCircle(const Offset(49.52, 88.21), 4, p.ink);
  canvas.drawCircle(const Offset(70.3, 88.21), 4, p.ink);
  final brow = p.line(AppColors.flameInk, 2.8);
  canvas.drawLine(const Offset(43.5, 79.5), const Offset(53.5, 82.5), brow);
  canvas.drawLine(const Offset(76.3, 79.5), const Offset(66.3, 82.5), brow);
  canvas.drawRRect(
    RRect.fromLTRBR(55, 96.5, 70, 103.5, const Radius.circular(3.5)),
    p.ink,
  );
  canvas.drawCircle(const Offset(72.5, 102), 5.2, p.ink);
  canvas.drawCircle(const Offset(72.5, 102), 1.9, p.fill(AppColors.flameProp));

  canvas.drawPath(_policeCap, p.ink);
  canvas.drawPath(_policeCapStripe, p.fill(AppColors.flameScene));
  canvas.drawPath(_policeBadge, p.fill(AppColors.flameProp));

  final sound = p.line(AppColors.flameInk, 2.6);
  canvas.drawLine(const Offset(101, 84), const Offset(109, 79.5), sound);
  canvas.drawLine(const Offset(103, 92.5), const Offset(112, 92.5), sound);
  canvas.drawLine(const Offset(101, 101), const Offset(109, 105.5), sound);
}

void _paintBody(Canvas canvas, _Pens p, FlameState state) {
  final body = _bodyFor(state);
  canvas.drawPath(
    _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
    p.fill(AppColors.flameBody),
  );
}
