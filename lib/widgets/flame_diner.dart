part of 'flame_mascot.dart';

/// 웰컴 화면 그림 '불꽃이 식당'(Figma 53-4절 `불꽃이 식당 · 안과 밖` 656:2259,
/// 2026-12-25 사용자 확정).
///
/// 식당 안(먹든)에는 숟가락 든 주인공과 패티를 뒤집는 셰프가 있고, 바깥(말든)
/// 오른쪽 길에서는 머리띠 맨 불꽃이가 덤벨을 든다. 왼쪽으로는 닭다리를 훔친 도둑이
/// 식당에서 달아나고 경찰이 쫓는다. 시안 360×227 좌표를 그대로 옮겨 받은 폭에 맞춰
/// 같은 비율로 그린다(평면, 그라데이션 없음). 부모 폭을 다 쓰고 높이는
/// [aspectRatio]로 정한다. 장식이라 읽기 도구에 아무것도 내지 않는다.
///
/// [intro]를 주면 등장 연출을 그린다. 진행 0에서는 주인공만 [introFrom](앱 시작
/// 로딩 화면 불꽃이 상자, 화면 좌표)에 로딩 화면과 똑같이 그려져 있고, 주인공이
/// 작아지며 제자리로 가는 동안 식당이 먼저, 이어서 손님이 차례로 나타나고 숟가락이
/// 손에 들어온다. 시간표는 `AppMotion.welcome*`이다. 진행 1과 [intro]가 없을 때는
/// 같은 정지 그림이다.
class FlameDiner extends LeafRenderObjectWidget {
  const FlameDiner({super.key, this.intro, this.introFrom});

  /// 시안 비율(360×227).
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
/// 바닥 가운데 기준), 왼쪽을 보게 좌우로 뒤집는지.
typedef _Seat = ({Offset bottom, double scale, double tilt, bool flip});

const double _dinerW = 360;
const double _dinerH = 227;

/// 장면 안에서 나타나는 부분을 덮는 레이어 범위(시안 좌표).
const Rect _dinerBounds = Rect.fromLTRB(-40, -40, 400, 267);

/// 주인공 자리. 몸 아래쪽은 카운터에 가린다.
const _HeroPose _heroHome = (bottom: Offset(209, 151.5), unit: 1);

const _Seat _chefSeat = (
  bottom: Offset(121, 150.5),
  scale: 0.76,
  tilt: 0,
  flip: false,
);
const _Seat _thiefSeat = (
  bottom: Offset(53, 214),
  scale: 0.56,
  tilt: 10,
  flip: true,
);
const _Seat _policeSeat = (
  bottom: Offset(130, 218),
  scale: 0.56,
  tilt: 6,
  flip: true,
);
const _Seat _gymSeat = (
  bottom: Offset(313, 218.5),
  scale: 0.6,
  tilt: 0,
  flip: false,
);

/// 손님이 튀어나오는 차례: 식당 안 셰프부터, 달아나는 도둑, 쫓는 경찰, 길에서
/// 운동하는 불꽃이.
enum _Guest { chef, thief, police, gym }

// --- 식당 (시안 좌표) ---

/// 식당 벽. 차양·카운터는 이보다 조금 넓다.
const Rect _shopWall = Rect.fromLTRB(84, 29, 284, 205);

/// 차양 줄무늬 아홉 칸: 왼쪽 끝 x, 칸 폭, 위 y, 곧은 부분이 끝나는 y.
const double _awningLeft = 75;
const int _awningStripes = 9;
const double _awningStripeW = 218 / _awningStripes;
const double _awningTop = 25;
const double _awningHem = 46;

/// 차양이 벽에 드리운 그늘이 줄무늬 밑단보다 내려온 거리.
const double _awningShade = 3.4;

/// 위가 좁고 아래가 넓은 차양 윤곽. 줄무늬를 이 모양으로 자른다.
final Path _awningShape = parseSvgPath(
  'M84 25L284 25L293 46L293 71L75 71L75 46Z',
);

/// 간판의 포크·나이프(각각 가운데가 원점).
final Path _signForkTines = parseSvgPath(
  'M-3.4 -6.4L-3.4 -3.2C-3.4 -0.4 3.4 -0.4 3.4 -3.2L3.4 -6.4',
);
final Path _signKnifeBlade = parseSvgPath(
  'M-1.15 -6.6C-1.15 -7.6 0 -7.6 0.8 -7C3.4 -5 3.8 -1.4 3.4 1.6L-1.15 1.6Z',
);

/// 카운터 앞면과 그 위 체크무늬 띠(두 줄).
const Rect _counterFront = Rect.fromLTRB(90, 151, 278, 205);
const Rect _counterChecks = Rect.fromLTRB(90, 154, 278, 164);
const int _checkColumns = 32;

// --- 소품 (136×120 시안 상자 좌표, 몸통 가운데 x 60) ---

/// 숟가락을 쥔 손 가운데. 숟가락은 이 점을 기준으로 커지며 손에 들어온다.
const Offset _spoonHand = Offset(100, 79);

/// 숟가락을 쥔 오른팔과, 몸속으로 들어가 보이지 않는 왼팔(몸통 안 끝, 손끝).
const (Offset, Offset) _heroArmRight = (Offset(86, 98), _spoonHand);
const (Offset, Offset) _heroArmLeft = (Offset(38, 97), Offset(38, 97));

const double _armWidth = 12;

const Offset _spatulaHand = Offset(103, 84);
const Offset _dumbbellHand = Offset(111.5, 60.4);
const Offset _drumstickHand = Offset(103, 81);

// 셰프 모자: 산타 모자처럼 얼굴 가운데(x 60)에 맞춰 머리 전체에 씌운다. 부푼
// 머리 셋이 불꽃 끝 둘(y 29.6·56.6)을 다 덮고, 밑단은 띠에 가린다.
final Path _chefHat = parseSvgPath(
  'M33 68C32.4 60 30.4 56 27.4 52C19.6 41.4 26.6 28 40.2 29.4'
  'C42.6 19.6 50.4 15 60 15C69.6 15 77.4 19.6 79.8 29.4'
  'C93.4 28 100.4 41.4 92.6 52C89.6 56 87.6 60 87 68Z',
);
final List<Path> _chefHatPleats = [
  'M46 54C46 48.6 44.8 45 42.4 41.8',
  'M60 53C60 47.4 60 43.4 60 39',
  'M74 54C74 48.6 75.2 45 77.6 41.8',
].map(parseSvgPath).toList();

/// 셰프 모자 띠(둥근 끝이 머리 옆을 감싼다)와 띠 윗선.
final Path _chefHatBand = parseSvgPath('M33.6 67C47 61.8 73 61.8 86.4 67');
final Path _chefHatSeam = parseSvgPath('M32 60.4C46 55.2 74 55.2 88 60.4');

/// 웃는 눈과 벌린 입.
final List<Path> _chefEyes = [
  'M44 88.6C46.6 83.8 51.8 83.8 54.4 88.6',
  'M65.6 88.6C68.2 83.8 73.4 83.8 76 88.6',
].map(parseSvgPath).toList();
final Path _chefMouth = parseSvgPath(
  'M53.2 96Q60 97.6 66.8 96C66.8 102.4 64 105.4 60 105.4'
  'C56 105.4 53.2 102.4 53.2 96Z',
);

/// 머리띠와 그 안의 줄. 두 봉우리 사이 골(y 70.4) 아래에 둘러 봉우리 둘이 띠 위로
/// 온전히 나온다.
final Path _headband = parseSvgPath('M29 73.4C44 77 76 77 91.2 73.4');
final Path _headbandStripe = parseSvgPath('M28.6 73.4C44 77 76 77 91.6 73.4');

/// 힘주는 얼굴: > < 눈과 일자 입.
final List<Path> _effortFace = [
  'M44.8 85.4L52.4 89.6L44.8 93.8',
  'M75.2 85.4L67.6 89.6L75.2 93.8',
  'M55.6 102L64.4 102',
].map(parseSvgPath).toList();

/// 땀방울(가운데가 원점)과 놓는 자리·배율.
final Path _sweatDrop = parseSvgPath(
  'M0 -7C-3.6 -1.4 -4.4 0.6 -4.4 2.6C-4.4 5.2 -2.4 7 0 7'
  'C2.4 7 4.4 5.2 4.4 2.6C4.4 0.6 3.6 -1.4 0 -7Z',
);
const List<(Offset, double)> _sweat = [
  (Offset(27, 47), 0.95),
  (Offset(17, 58), 0.65),
];

/// 도둑 눈가리개(몸통 윤곽으로 자른다), 뒤로 날리는 매듭 둘, 웃는 입.
final Path _mask = parseSvgPath('M18 85C40 89.6 80 89.6 102 85');
final List<Path> _maskKnot = [
  'M27 85C20 77 13 75 6 77C9 81 9 84 7 88C14 90 21 89 27 87Z',
  'M27 86C20 89 15 94 13 101C17 100 20 101 23 104C27 98 29 92 28 86Z',
].map(parseSvgPath).toList();
final Path _thiefGrin = parseSvgPath(
  'M53.6 101.4C57 105.4 63 105.4 66.4 101.4',
);

/// 닭다리 살(닭다리 상자 좌표: 손 쪽 뼈 끝이 원점 아래)과 윤기.
final Path _drumstickMeat = parseSvgPath(
  'M-3.4 -14C-14 -17 -18.4 -30 -12 -40C-5.4 -50 11 -50 15.4 -39'
  'C19.4 -28.4 10.6 -18 3.4 -14Z',
);
final Path _drumstickShine = parseSvgPath(
  'M-7.6 -34C-6.6 -39.4 -2.4 -42.6 2.2 -42.6',
);

// 경찰 모자: 셰프 모자처럼 얼굴 가운데에 맞춰 머리 전체에 씌운다. 넓은 윗부분,
// 띠, 앞챙, 휘장 차례로 얹는다.
final Path _policeCap = parseSvgPath(
  'M34 64C31 57 21.6 53 21.6 44C21.6 33.6 39 25.6 60 25.6'
  'C81 25.6 98.4 33.6 98.4 44C98.4 53 89 57 86 64Z',
);
final Path _policeCapBand = parseSvgPath(
  'M34.6 63.6C48 59.2 72 59.2 85.4 63.6',
);
final Path _policeVisor = parseSvgPath(
  'M33 67.4C48 62.4 72 62.4 87 67.4C93 69.8 92.4 76.6 86.4 76.8'
  'C70 72.2 50 72.2 33.6 76.8C27.6 76.6 27 69.8 33 67.4Z',
);
final Path _policeBadge = parseSvgPath(
  'M60 34.4L66.8 37.4L65.6 45.2L60 49L54.4 45.2L53.2 37.4Z',
);

// --- 음식 (음식 상자 좌표: 바닥 가운데가 원점) ---

final Path _burgerBun = parseSvgPath('M-28 -26C-28 -51 28 -51 28 -26Z');
final Path _burgerCheese = parseSvgPath('M-29 -22L29 -22L25 -26L-25 -26Z');
final Path _burgerDrip = parseSvgPath('M4 -23L18 -23L11 -15.5Z');
const List<Offset> _sesame = [
  Offset(-13, -34),
  Offset(0, -40),
  Offset(13, -34),
  Offset(-5, -31),
  Offset(7, -31),
];
final Path _friesBox = parseSvgPath(
  'M-18 -28C-8 -23 8 -23 18 -28L14.4 -2Q14 0 12 0L-12 0Q-14 0 -14.4 -2Z',
);
final Path _friesSmile = parseSvgPath('M-7 -13C-3.6 -8.4 3.6 -8.4 7 -13');

/// 감자튀김 다섯 가닥의 가운데 x, 윗끝 y, 기울기(도).
const List<(double, double, double)> _fries = [
  (-11, -45, -6),
  (-5, -53, -2),
  (1, -48, 0),
  (7, -54, 3),
  (12, -46, 7),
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
  final shop = AppMotion.fadeIn.transform(
    _span(ms, AppMotion.welcomeShopStart, AppMotion.welcomeShopFade),
  );

  // 손님 하나: 몸통 바닥 가운데를 기준으로 작은 크기에서 커지며 나타난다.
  // [scenery]는 함께 나타나는 그림자·속도선·패티로, 장면 좌표에서 그린다.
  void guest(
    _Guest who,
    _Seat seat,
    void Function(Canvas, _Pens) draw,
    void Function(Canvas, _Pens) scenery,
  ) {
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
      canvas.scale(pop.scale);
      canvas.save();
      canvas.translate(-seat.bottom.dx, -seat.bottom.dy);
      scenery(canvas, _Pens(s * pop.scale));
      canvas.restore();
      canvas.scale(seat.flip ? -seat.scale : seat.scale, seat.scale);
      if (seat.tilt != 0) canvas.rotate(seat.tilt * math.pi / 180);
      canvas.translate(-_bodyCenterX, -_bodyBottom);
      draw(canvas, _Pens(s * seat.scale * pop.scale));
      canvas.restore();
    }, bounds: _dinerBounds);
  }

  // 주인공과 셰프는 식당 안에 있어 벽·차양 앞, 카운터 뒤다.
  _faded(
    canvas,
    shop,
    () => _paintShopBack(canvas, pens),
    bounds: _dinerBounds,
  );
  _paintHero(canvas, s, ms, from);
  guest(_Guest.chef, _chefSeat, _paintChef, _paintPatty);
  _faded(canvas, shop, () => _paintCounter(canvas, pens), bounds: _dinerBounds);

  guest(_Guest.police, _policeSeat, _paintPolice, (canvas, p) {
    _paintShadow(canvas, p, const Offset(130, 221), 42);
    final line = p.line(AppColors.flameProp, 2.6);
    canvas.drawLine(const Offset(162, 175), const Offset(172, 175), line);
    canvas.drawLine(const Offset(166, 184), const Offset(179, 184), line);
    canvas.drawLine(const Offset(162, 193), const Offset(171, 193), line);
  });
  guest(
    _Guest.thief,
    _thiefSeat,
    _paintThief,
    (canvas, p) => _paintShadow(canvas, p, const Offset(52, 220), 40),
  );
  guest(
    _Guest.gym,
    _gymSeat,
    _paintGym,
    (canvas, p) => _paintShadow(canvas, p, const Offset(313, 221), 44),
  );
}

/// 바깥 손님 발밑의 평평한 그림자.
void _paintShadow(Canvas canvas, _Pens p, Offset center, double width) =>
    canvas.drawOval(
      Rect.fromCenter(center: center, width: width, height: 5.6),
      p.fill(AppColors.flameScene),
    );

/// 주인공: 로딩 화면 불꽃이와 같은 '자라는 중' 몸통·얼굴이 [from]에서 제자리로
/// 가며 작아진다. 몸통과 얼굴은 그대로이고, 벌리고 있던 오른팔은 숟가락을 쥘
/// 자리로 올라가고 왼팔은 몸속으로 들어간다. 다 오면 숟가락이 손에 쏙 들어오고,
/// 그때 주인공이 한 번 살짝 눌렸다 돌아온다.
void _paintHero(Canvas canvas, double s, double ms, _HeroPose? from) {
  var pose = _heroHome;
  var t = 1.0;
  if (from != null) {
    t = AppMotion.travel.transform(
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

  void arm((Offset, Offset) start, (Offset, Offset) end) => _drawArm(
    canvas,
    pens,
    Offset.lerp(start.$1, end.$1, t)!,
    Offset.lerp(start.$2, end.$2, t)!,
    _armWidth,
  );
  arm(_growingArmLeft, _heroArmLeft);
  arm(_growingArmRight, _heroArmRight);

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
      _drawSpoon(canvas, pens);
      canvas.restore();
    });
    _drawFist(canvas, pens, _spoonHand, 6.6);
  }
  _drawGrowingFeatures(canvas, pens);
  canvas.restore();
}

/// 식당 뒤쪽: 바닥, 벽, 차양과 그늘, 간판.
void _paintShopBack(Canvas canvas, _Pens p) {
  canvas.drawRRect(
    RRect.fromLTRBR(4, 203, 356, 225, const Radius.circular(11)),
    p.fill(AppColors.flameGround),
  );
  canvas.drawRect(_shopWall, p.fill(AppColors.flameCushion));

  canvas.save();
  canvas.clipRect(_shopWall);
  final shade = p.fill(AppColors.flameScene);
  for (var i = 0; i < _awningStripes; i++) {
    canvas.drawPath(_awningStripe(i, _awningShade), shade);
  }
  canvas.restore();

  canvas.save();
  canvas.clipPath(_awningShape);
  final dark = p.fill(AppColors.flameSceneDeep);
  final white = p.fill(AppColors.flameProp);
  for (var i = 0; i < _awningStripes; i++) {
    canvas.drawPath(_awningStripe(i, 0), i.isEven ? dark : white);
  }
  canvas.restore();
  canvas.drawRRect(
    RRect.fromLTRBR(80, 22, 288, 27, const Radius.circular(2.5)),
    p.ink,
  );
  _paintSign(canvas, p);
}

/// 차양 줄무늬 [index]번째 칸: 아래 끝이 둥글다. [drop]만큼 내려 그리면 그늘이다.
Path _awningStripe(int index, double drop) {
  final left = _awningLeft + index * _awningStripeW;
  final right = left + _awningStripeW;
  final hem = _awningHem + drop;
  return Path()
    ..moveTo(left, _awningTop)
    ..lineTo(right, _awningTop)
    ..lineTo(right, hem)
    ..arcToPoint(
      Offset(left, hem),
      radius: const Radius.elliptical(
        _awningStripeW / 2,
        _awningStripeW / 2 * 0.82,
      ),
    )
    ..close();
}

/// 지붕 위 간판: 포크, 불꽃, 나이프.
void _paintSign(Canvas canvas, _Pens p) {
  canvas.drawRRect(
    RRect.fromLTRBR(143, 2, 225, 25, const Radius.circular(7)),
    p.ink,
  );
  final handle = p.line(AppColors.flameProp, 2.3);

  canvas.save();
  canvas.translate(159, 13);
  canvas.drawLine(const Offset(0, -6), const Offset(0, 7), handle);
  canvas.drawPath(_signForkTines, p.line(AppColors.flameProp, 1.9));
  canvas.restore();

  canvas.save();
  canvas.translate(209, 13);
  canvas.drawLine(const Offset(0, -6), const Offset(0, 7), handle);
  canvas.drawPath(_signKnifeBlade, p.fill(AppColors.flameProp));
  canvas.restore();

  canvas.drawPath(
    _scaledBody(0.172, const Offset(184, 22.4)),
    p.fill(AppColors.flameBody),
  );
}

/// 카운터: 앞면, 체크무늬 띠, 받침, 상판과 그 위 빈 접시·햄버거·감자튀김. 음식은
/// 남색 면만 쓴다(주황은 불꽃이와 간판만).
void _paintCounter(Canvas canvas, _Pens p) {
  final scene = p.fill(AppColors.flameScene);
  final deep = p.fill(AppColors.flameSceneDeep);
  canvas.drawRect(_counterFront, scene);
  canvas.drawRect(_counterChecks, p.fill(AppColors.flameProp));
  final checkW = _counterChecks.width / _checkColumns;
  final checkH = _counterChecks.height / 2;
  for (var row = 0; row < 2; row++) {
    for (var i = 1 - row; i < _checkColumns; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(
          _counterChecks.left + i * checkW,
          _counterChecks.top + row * checkH,
          checkW,
          checkH,
        ),
        scene,
      );
    }
  }
  canvas.drawRect(const Rect.fromLTRB(90, 164, 278, 166), deep);
  canvas.drawRRect(
    RRect.fromLTRBR(87, 199, 281, 207, const Radius.circular(2)),
    deep,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(79, 144, 289, 154, const Radius.circular(5)),
    deep,
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(209, 144.6), width: 68, height: 12),
    p.fill(AppColors.flameProp),
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(209, 144), width: 46, height: 6.6),
    p.fill(AppColors.flameCushion),
  );
  _food(canvas, p, const Offset(161, 145), 0.44, _drawBurger);
  _food(canvas, p, const Offset(263, 145), 0.56, _drawFries);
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
    RRect.fromLTRBR(-28, -13, 28, 0, const Radius.circular(5.5)),
    bun,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(-30, -22, 30, -12, const Radius.circular(5)),
    p.fill(AppColors.flameSceneDeep),
  );
  canvas.drawPath(_burgerCheese, white);
  canvas.drawPath(_burgerDrip, white);
  canvas.drawPath(_burgerBun, bun);
  for (final c in _sesame) {
    canvas.drawOval(Rect.fromCenter(center: c, width: 4.6, height: 2.8), white);
  }
}

void _drawFries(Canvas canvas, _Pens p) {
  final fry = p.fill(AppColors.flameProp);
  for (final (x, top, tilt) in _fries) {
    canvas.save();
    _rotateAbout(canvas, Offset(x, -20), tilt);
    canvas.drawRRect(
      RRect.fromLTRBR(
        x - 2.9,
        top,
        x + 2.9,
        top + 34,
        const Radius.circular(1.8),
      ),
      fry,
    );
    canvas.restore();
  }
  canvas.drawPath(_friesBox, p.fill(AppColors.flameSceneDeep));
  canvas.drawPath(_friesSmile, p.line(AppColors.flameProp, 2.6));
}

/// [center]를 축으로 [degrees]만큼 돌린다(시계 방향이 +).
void _rotateAbout(Canvas canvas, Offset center, double degrees) {
  canvas.translate(center.dx, center.dy);
  canvas.rotate(degrees * math.pi / 180);
  canvas.translate(-center.dx, -center.dy);
}

/// 소품을 쥔 손: 팔 끝에서 소품 위에 얹는 몸통색 원.
void _drawFist(Canvas canvas, _Pens p, Offset center, double radius) =>
    canvas.drawCircle(center, radius, p.fill(AppColors.flameBody));

/// 손님 볼터치: 얼굴 가운데(x 60)에서 [dx]만큼 떨어진 타원 둘.
void _drawGuestBlush(Canvas canvas, _Pens p, double dx, double y, Size size) {
  canvas.save();
  canvas.translate(_bodyCenterX, 0);
  _drawBlush(canvas, p, dx, y, size);
  canvas.restore();
}

/// 숟가락(12° 기울임). 손 가운데가 원점이다.
void _drawSpoon(Canvas canvas, _Pens p) {
  canvas.save();
  canvas.rotate(12 * math.pi / 180);
  canvas.drawRRect(
    RRect.fromLTRBR(-2.6, -22, 2.6, 14, const Radius.circular(2.6)),
    p.ink,
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(0, -32), width: 17.2, height: 22.8),
    p.ink,
  );
  _rotateAbout(canvas, const Offset(-2.8, -36), 8);
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(-2.8, -36), width: 4.2, height: 7.2),
    p.fill(AppColors.flameProp),
  );
  canvas.restore();
}

/// 셰프: 활짝 웃는 얼굴, 셰프 모자, 뒤집개(26°).
void _paintChef(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  _drawArm(canvas, p, const Offset(86, 99), _spatulaHand, _armWidth);

  canvas.save();
  canvas.translate(_spatulaHand.dx, _spatulaHand.dy);
  canvas.rotate(26 * math.pi / 180);
  canvas.drawRRect(
    RRect.fromLTRBR(-2.5, -26, 2.5, 14, const Radius.circular(2.5)),
    p.ink,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(-10, -46, 10, -23, const Radius.circular(4.5)),
    p.ink,
  );
  final slot = p.line(AppColors.flameCushion, 2.2);
  for (final x in const [-4.6, 0.0, 4.6]) {
    canvas.drawLine(Offset(x, -40.5), Offset(x, -29.5), slot);
  }
  canvas.restore();
  _drawFist(canvas, p, _spatulaHand, 6.4);

  canvas.drawPath(_chefHat, p.fill(AppColors.flameProp));
  final pleat = p.line(AppColors.flameScene, 2.8);
  for (final line in _chefHatPleats) {
    canvas.drawPath(line, pleat);
  }
  canvas.drawPath(_chefHatBand, p.line(AppColors.flameProp, 14));
  canvas.drawPath(_chefHatSeam, p.line(AppColors.flameScene, 2.4));

  final eye = p.line(AppColors.flameInk, 3.3);
  for (final line in _chefEyes) {
    canvas.drawPath(line, eye);
  }
  _drawGuestBlush(canvas, p, 21.2, 94.4, const Size(10.2, 7));
  _drawOpenMouth(
    canvas,
    p,
    _chefMouth,
    Rect.fromCenter(center: const Offset(60, 103.4), width: 7.2, height: 4.2),
  );
}

/// 셰프가 띄운 패티와 뒤집히는 선 둘(장면 좌표).
void _paintPatty(Canvas canvas, _Pens p) {
  canvas.save();
  _rotateAbout(canvas, const Offset(163, 79), -16);
  canvas.drawRRect(
    RRect.fromLTRBR(152, 74.8, 174, 83.2, const Radius.circular(4.2)),
    p.fill(AppColors.flameSceneDeep),
  );
  canvas.restore();
  final flip = p.line(AppColors.flameProp, 2.2);
  canvas.drawLine(const Offset(152.5, 87), const Offset(155, 90.4), flip);
  canvas.drawLine(const Offset(171.4, 86.4), const Offset(169.4, 90), flip);
}

/// 운동: 힘주는 얼굴, 흰 머리띠, 오른손으로 들어 올린 덤벨(−10°), 땀 두 방울.
void _paintGym(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  _drawArm(canvas, p, const Offset(84, 98), _dumbbellHand, _armWidth);
  _drawArm(canvas, p, const Offset(34, 100), const Offset(20, 93), _armWidth);

  canvas.save();
  canvas.translate(_dumbbellHand.dx, _dumbbellHand.dy);
  canvas.rotate(-10 * math.pi / 180);
  canvas.scale(0.88);
  canvas.drawRRect(
    RRect.fromLTRBR(-17, -2.4, 17, 2.4, const Radius.circular(2.4)),
    p.ink,
  );
  for (final side in const [-1.0, 1.0]) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(side * 17, 0), width: 5, height: 16),
        const Radius.circular(2.4),
      ),
      p.ink,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(side * 11.5, 0), width: 7, height: 24),
        const Radius.circular(3),
      ),
      p.ink,
    );
  }
  canvas.restore();
  _drawFist(canvas, p, _dumbbellHand, 6.4);

  canvas.drawPath(_headband, p.line(AppColors.flameProp, 9.6));
  canvas.drawPath(_headbandStripe, p.line(AppColors.flameSceneDeep, 2.4));

  final face = p.line(AppColors.flameInk, 3.2);
  for (final line in _effortFace) {
    canvas.drawPath(line, face);
  }
  _drawGuestBlush(canvas, p, 23, 97.4, const Size(9.6, 6.6));

  final sweat = p.fill(AppColors.flameSceneDeep);
  for (final (at, scale) in _sweat) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(scale);
    canvas.drawPath(_sweatDrop, sweat);
    canvas.restore();
  }
}

/// 도둑: 머리에 두른 눈가리개 속에서 뒤쫓는 경찰을 곁눈질하며 닭다리 들고 달아남.
void _paintThief(Canvas canvas, _Pens p) {
  _drawArm(canvas, p, const Offset(86, 99), _drumstickHand, _armWidth);
  for (final knot in _maskKnot) {
    canvas.drawPath(knot, p.ink);
  }
  _paintBody(canvas, p, FlameState.growing);
  final body = _bodyFor(FlameState.growing);
  canvas.save();
  canvas.clipPath(_scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)));
  canvas.drawPath(_mask, p.line(AppColors.flameInk, 16));
  canvas.restore();

  final white = p.fill(AppColors.flameProp);
  for (final x in const [49.0, 71.0]) {
    canvas.drawCircle(Offset(x, 88), 5, white);
    canvas.drawCircle(Offset(x - 1.8, 88), 2.5, p.ink);
  }
  _drawGuestBlush(canvas, p, 20.5, 100.4, const Size(9.2, 6));
  canvas.drawPath(_thiefGrin, p.line(AppColors.flameInk, 3.1));

  // 뼈는 밝은 화면 바탕 위에 놓이므로 흰색이 아니라 연한 남색이다.
  canvas.save();
  canvas.translate(103, 80);
  canvas.rotate(20 * math.pi / 180);
  final bone = p.fill(AppColors.flameScene);
  canvas.drawRRect(
    RRect.fromLTRBR(-2.6, -18, 2.6, 10, const Radius.circular(2.6)),
    bone,
  );
  canvas.drawCircle(const Offset(-3, 10), 3.9, bone);
  canvas.drawCircle(const Offset(3, 10), 3.9, bone);
  canvas.drawPath(_drumstickMeat, p.fill(AppColors.flameSceneDeep));
  canvas.drawPath(_drumstickShine, p.line(AppColors.flameScene, 2.8));
  canvas.restore();
  _drawFist(canvas, p, _drumstickHand, 6.4);
}

/// 경찰: 결심한 눈썹·점 눈, 호루라기, 경찰 모자, 앞뒤로 휘젓는 두 팔.
void _paintPolice(Canvas canvas, _Pens p) {
  _paintBody(canvas, p, FlameState.growing);
  _drawArm(canvas, p, const Offset(84, 100), const Offset(104, 92), _armWidth);
  _drawArm(canvas, p, const Offset(34, 100), const Offset(20, 96), _armWidth);

  canvas.drawPath(_policeCap, p.ink);
  canvas.drawPath(_policeCapBand, p.line(AppColors.flameScene, 7));
  canvas.drawPath(_policeVisor, p.ink);
  canvas.drawPath(_policeBadge, p.fill(AppColors.flameProp));

  canvas.drawCircle(const Offset(49.2, 88.6), 4.4, p.ink);
  canvas.drawCircle(const Offset(70.8, 88.6), 4.4, p.ink);
  final brow = p.line(AppColors.flameInk, 2.8);
  canvas.drawLine(const Offset(43, 80.4), const Offset(53.6, 83.6), brow);
  canvas.drawLine(const Offset(77, 80.4), const Offset(66.4, 83.6), brow);
  _drawGuestBlush(canvas, p, 21.2, 96.4, const Size(10.2, 7));

  canvas.drawRRect(
    RRect.fromLTRBR(55, 96.6, 69, 103.6, const Radius.circular(3.5)),
    p.ink,
  );
  canvas.drawCircle(const Offset(72, 101.4), 5.2, p.ink);
  canvas.drawCircle(const Offset(72, 101.4), 1.9, p.fill(AppColors.flameProp));
}

void _paintBody(Canvas canvas, _Pens p, FlameState state) {
  final body = _bodyFor(state);
  canvas.drawPath(
    _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
    p.fill(AppColors.flameBody),
  );
}
