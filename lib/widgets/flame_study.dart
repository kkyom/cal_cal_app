part of 'flame_mascot.dart';

// --- 짚는 불꽃이·돋보기 불꽃이(Figma 37절 525:1136, 2026-12-19 사용자 확정 '나') ---
//
// 둘 다 '자라는 중' 불꽃이(몸통 0.8배, 얼굴 growing)에 소품을 더한 그림이다.
// 상자가 136×120이 아니라서 [FlameMascotProp]로 끼우지 않고 자기 상자를 가진
// 위젯으로 둔다. 몸통 path·붓(_Pens)·색·얼굴은 [FlameMascot]과 같이 쓴다.
// 좌표는 모두 각 시안 상자 단위다(치수 글 527:1752·527:1753).

/// 밝은 바탕에 놓인 흰 종이의 잉크 테두리 두께(안쪽으로 그린다).
const double _lightPaperOutline = 1.5;

/// 불꽃이 리포트 '불꽃이 한마디' 카드와 홈 월초 리포트 안내 배너의 짚는
/// 불꽃이(Figma 37절 짚는 불꽃이 나).
/// 왼쪽 종이(물결 줄 넷, 위 가로대)를 지시봉으로 짚고, 동그란 안경을 썼다.
///
/// 상자는 156×120이고 불꽃이는 자라는 중 그림을 46 오른쪽으로 옮긴 자리(몸통
/// 가운데 x 106, 바닥 y 116)에 있다. 장식이라 읽기 도구에서 빠진다.
class FlamePointer extends StatelessWidget {
  const FlamePointer({
    super.key,
    required this.height,
    this.onLightSurface = false,
  });

  /// 상자 높이. 폭은 [aspectRatio]로 정해진다.
  final double height;

  /// 밝은 바탕에 놓일 때 켠다. 가로대·지시봉을 잉크색으로, 흰 종이에 잉크
  /// 테두리를 두른다. 끄면(밤색 카드) 둘 다 흰색이고 종이 테두리가 없다.
  final bool onLightSurface;

  /// 시안 상자 비율(156×120).
  static const double aspectRatio = _pointerBoxW / _boxH;

  /// 상자 왼쪽 끝에서 가로대 왼쪽 끝(둥근 끝 포함)까지의 빈 폭(높이 [height]로
  /// 그렸을 때). 그림 왼쪽 끝을 옆 글자의 왼쪽 선에 맞출 때 이만큼 당긴다.
  static double leftInset(double height) =>
      (_pointerBarStart.dx - _pointerBarWidth / 2) * height / _boxH;

  /// 몸통 오른쪽 끝에서 상자 오른쪽 끝까지의 빈 폭(높이 [height]로 그렸을 때).
  /// 말풍선을 몸통에 붙일 때 이만큼 자른다.
  static double rightInset(double height) =>
      (_pointerBoxW - _pointerBodyCenterX - _growingBodyWidth / 2) *
      height /
      _boxH;

  /// 몸통 바닥이 상자 위에서 얼마나 내려와 있는지([FlameMascot.floorY]와 같은 뜻).
  static double floorY(double height) => _bodyBottom * height / _boxH;

  /// 두 눈(안경 가운데)이 상자 위에서 얼마나 내려와 있는지. 말풍선 꼬리를 이
  /// 높이에 맞춘다(불꽃이 리포트 한마디 카드).
  static double eyeY(double height) => _glassesLeft.dy * height / _boxH;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * aspectRatio, height),
        painter: FlamePointerPainter(onLightSurface: onLightSurface),
      ),
    );
  }
}

/// 상자의 빈 자리를 잘라 낸 [FlamePointer]. 왼쪽 끝이 가로대, 오른쪽 끝과 아래끝이
/// 몸통이라 옆 글자와 선을 맞추기 쉽다. 머리 위 빈 자리는 [topCrop]만큼만 자른다.
class FlamePointerTrimmed extends StatelessWidget {
  const FlamePointerTrimmed({
    super.key,
    required this.height,
    required this.topCrop,
    this.onLightSurface = false,
  });

  /// 자르기 전 [FlamePointer] 상자 높이.
  final double height;
  final double topCrop;
  final bool onLightSurface;

  @override
  Widget build(BuildContext context) {
    final left = FlamePointer.leftInset(height);
    return SizedBox(
      width:
          height * FlamePointer.aspectRatio -
          left -
          FlamePointer.rightInset(height),
      height: FlamePointer.floorY(height) - topCrop,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -left,
            top: -topCrop,
            child: FlamePointer(height: height, onLightSurface: onLightSurface),
          ),
        ],
      ),
    );
  }
}

/// 온보딩 신체 정보 → 목표 점검 사이 계산 연출의 돋보기 불꽃이(Figma 37절 돋보기 불꽃이 나).
/// 종이를 들고 그 위로 빼꼼 내다보며, 왼쪽 눈 앞에 돋보기를 댔다. 입은 종이에
/// 가린다.
///
/// 상자는 136×132이고(종이가 몸통 바닥 아래로 내려간다) 불꽃이는 자라는 중
/// 그림을 8 오른쪽으로 옮긴 자리(몸통 가운데 x 68 = 상자 가운데, 바닥 y 116)에
/// 있다. 장식이라 읽기 도구에서 빠진다.
class FlameMagnifier extends StatelessWidget {
  const FlameMagnifier({
    super.key,
    required this.height,
    this.onLightSurface = false,
  });

  /// 상자 높이. 폭은 [aspectRatio]로 정해진다.
  final double height;

  /// 밝은 바탕에 놓일 때 켠다. 돋보기 테·손잡이를 잉크색으로, 흰 종이에 잉크
  /// 테두리를 두른다. 끄면(밤색 바탕) 둘 다 흰색이고 종이 테두리가 없다.
  final bool onLightSurface;

  /// 시안 상자 비율(136×132).
  static const double aspectRatio = _boxW / _magnifierBoxH;

  /// 위젯 상자 안에서 몸통 바닥 가운데의 자리(136×132 상자의 (68, 116)).
  /// 흔들 때 축으로 쓴다(온보딩 계산 연출).
  static const Alignment bodyBottomAlignment = Alignment(
    _magnifierBodyCenterX * 2 / _boxW - 1,
    _bodyBottom * 2 / _magnifierBoxH - 1,
  );

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * aspectRatio, height),
        painter: FlameMagnifierPainter(onLightSurface: onLightSurface),
      ),
    );
  }
}

// --- 공통 ---

/// 자라는 중 몸통(0.8배)의 폭.
const double _growingBodyWidth = 0.80 * _bodyWidth;

/// 물결 한 개가 줄 위아래로 오르내리는 정도.
const double _waveRise = 1.5;

/// [x0]에서 [x1]까지 물결 [count]개로 된 줄 하나. 물결 한 개는 3차 곡선 둘이다:
/// 앞 반은 조절점 둘을 모두 (폭의 1/4, y − [_waveRise])에, 뒤 반은 (폭의 3/4,
/// y + [_waveRise])에 둔다.
Path _waveLine(double x0, double x1, double y, int count) {
  final w = (x1 - x0) / count;
  final path = Path()..moveTo(x0, y);
  for (var i = 0; i < count; i++) {
    final x = x0 + i * w;
    final up = Offset(x + w / 4, y - _waveRise);
    final down = Offset(x + w * 3 / 4, y + _waveRise);
    path
      ..cubicTo(up.dx, up.dy, up.dx, up.dy, x + w / 2, y)
      ..cubicTo(down.dx, down.dy, down.dx, down.dy, x + w, y);
  }
  return path;
}

/// 흰 종이 한 장. [onLight]면 안쪽에 잉크 테두리(1.5)를 두른다(달력과 같은 방식).
void _drawStudyPaper(Canvas canvas, _Pens p, RRect paper, bool onLight) {
  canvas.drawRRect(paper, p.fill(AppColors.flameProp));
  if (!onLight) return;
  final line = p.line(AppColors.flameInk, _lightPaperOutline);
  canvas.drawRRect(paper.deflate(line.strokeWidth / 2), line);
}

/// 자라는 중 몸통을 몸통 가운데 [centerX]에 그린다.
void _drawGrowingBody(Canvas canvas, _Pens p, double centerX) {
  canvas.drawPath(
    _scaledBody(
      _bodyFor(FlameState.growing).scale,
      Offset(centerX, _bodyBottom),
    ),
    p.fill(AppColors.flameBody),
  );
}

/// 몸통색 손 하나: 가운데 [center], 반지름 [radii], [degrees]만큼 돌린 타원.
void _drawStudyHand(
  Canvas canvas,
  _Pens p,
  Offset center,
  Size radii, {
  double degrees = 0,
}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  if (degrees != 0) canvas.rotate(degrees * math.pi / 180);
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset.zero,
      width: radii.width * 2,
      height: radii.height * 2,
    ),
    p.fill(AppColors.flameBody),
  );
  canvas.restore();
}

// --- 짚는 불꽃이(156×120) ---

const double _pointerBoxW = 156;

/// 자라는 중 그림을 옮긴 거리. 몸통 가운데가 x 106에 온다.
const double _pointerShift = 46;
const double _pointerBodyCenterX = _bodyCenterX + _pointerShift;

/// 종이: (8, 36)에서 46×62, 모서리 3.
final RRect _pointerPaper = RRect.fromRectAndRadius(
  const Rect.fromLTWH(8, 36, 46, 62),
  const Radius.circular(3),
);

/// 종이 위 가로대.
const Offset _pointerBarStart = Offset(5, 36);
const Offset _pointerBarEnd = Offset(57, 36);
const double _pointerBarWidth = 4.5;

/// 물결 줄 넷(x 15 → 47, 물결 5개).
const double _pointerLineStart = 15;
const double _pointerLineEnd = 47;
const List<double> _pointerLineYs = [50, 61.33, 72.67, 84];
const int _pointerWaves = 5;
const double _pointerLineWidth = 2;

/// 안경: 두 눈 가운데(자라는 중 눈 + 46)에 반지름 8.2 원, 그 사이 다리.
const Offset _glassesLeft = Offset(95.52, 88.21);
const Offset _glassesRight = Offset(116.3, 88.21);
const double _glassesRadius = 8.2;
const double _glassesLineWidth = 2;
const Offset _glassesBridgeStart = Offset(103.72, 87.21);
const Offset _glassesBridgeControl = Offset(105.91, 84.81);
const Offset _glassesBridgeEnd = Offset(108.1, 87.21);

/// 지시봉: 손 아래 몸통 위(78.5, 92)에서 종이 오른쪽 위(57, 52.5)까지.
const Offset _pointerStickStart = Offset(78.5, 92);
const Offset _pointerStickEnd = Offset(57, 52.5);
const double _pointerStickWidth = 2.6;

/// 지시봉을 쥔 손.
const Offset _pointerHand = Offset(70.2, 77.6);
const Size _pointerHandRadii = Size(5.4, 6.6);
const double _pointerHandDegrees = -28;

/// [FlamePointer]를 그린다. 시안 순서: 종이 → 줄 → 가로대 → 불꽃이 → 안경 →
/// 지시봉 → 손.
class FlamePointerPainter extends CustomPainter {
  const FlamePointerPainter({this.onLightSurface = false});

  final bool onLightSurface;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / _boxH;
    canvas.save();
    canvas.scale(s);
    final p = _Pens(s);
    final frame = onLightSurface ? AppColors.flameInk : AppColors.flameProp;

    _drawStudyPaper(canvas, p, _pointerPaper, onLightSurface);
    final lines = p.line(AppColors.flameInk, _pointerLineWidth);
    for (final y in _pointerLineYs) {
      canvas.drawPath(
        _waveLine(_pointerLineStart, _pointerLineEnd, y, _pointerWaves),
        lines,
      );
    }
    canvas.drawLine(
      _pointerBarStart,
      _pointerBarEnd,
      p.line(frame, _pointerBarWidth),
    );

    canvas.save();
    canvas.translate(_pointerShift, 0);
    _drawGrowingBody(canvas, p, _bodyCenterX);
    _drawFace(canvas, _Face.growing, p);
    canvas.restore();

    // 안경은 몸통 위라 바탕과 상관없이 잉크색이다.
    final glasses = p.line(AppColors.flameInk, _glassesLineWidth);
    canvas.drawCircle(_glassesLeft, _glassesRadius, glasses);
    canvas.drawCircle(_glassesRight, _glassesRadius, glasses);
    canvas.drawPath(
      Path()
        ..moveTo(_glassesBridgeStart.dx, _glassesBridgeStart.dy)
        ..quadraticBezierTo(
          _glassesBridgeControl.dx,
          _glassesBridgeControl.dy,
          _glassesBridgeEnd.dx,
          _glassesBridgeEnd.dy,
        ),
      glasses,
    );

    canvas.drawLine(
      _pointerStickStart,
      _pointerStickEnd,
      p.line(frame, _pointerStickWidth),
    );
    _drawStudyHand(
      canvas,
      p,
      _pointerHand,
      _pointerHandRadii,
      degrees: _pointerHandDegrees,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlamePointerPainter oldDelegate) =>
      oldDelegate.onLightSurface != onLightSurface;
}

// --- 돋보기 불꽃이(136×132) ---

const double _magnifierBoxH = 132;

/// 자라는 중 그림을 옮긴 거리. 몸통 가운데가 x 68(상자 가운데)에 온다.
const double _magnifierShift = 8;
const double _magnifierBodyCenterX = _bodyCenterX + _magnifierShift;

/// 종이: (37, 97)에서 62×34, 모서리 3. (68, 112)를 중심으로 −4° 돌린다.
final RRect _magnifierPaper = RRect.fromRectAndRadius(
  const Rect.fromLTWH(37, 97, 62, 34),
  const Radius.circular(3),
);
const Offset _magnifierPaperPivot = Offset(68, 112);
const double _magnifierPaperDegrees = -4;

/// 물결 줄 넷(종이와 함께 돈다, x 45 → 91, 물결 6개).
const double _magnifierLineStart = 45;
const double _magnifierLineEnd = 91;
const List<double> _magnifierLineYs = [105, 111.2, 117.4, 123.6];
const int _magnifierWaves = 6;
const double _magnifierLineWidth = 1.9;

/// 종이를 쥔 손(오른쪽).
const Offset _magnifierPaperHand = Offset(98.5, 104);
const Size _magnifierPaperHandRadii = Size(5.2, 6.2);

/// 돋보기 손잡이.
const Offset _magnifierHandleStart = Offset(47.80, 91.28);
const Offset _magnifierHandleEnd = Offset(37.76, 102.42);
const double _magnifierHandleWidth = 5;

/// 렌즈: 안쪽은 흰색 [_lensGlassOpacity], 테는 선 3.
const Offset _lensCenter = Offset(57.5, 80.5);
const double _lensRadius = 13;
const double _lensRimWidth = 3;
const double _lensGlassOpacity = 0.28;

/// 렌즈로 커진 왼쪽 눈.
const Offset _magnifiedEye = Offset(58, 81.3);
const double _magnifiedEyeRadius = 7.8;

/// 반짝임: 렌즈 가운데에서 반지름 9.6인 호. 두 끝점 사이를 시계 방향으로 잇는다.
const double _lensGlintRadius = 9.6;
const Offset _lensGlintStart = Offset(48.80, 76.44);
const Offset _lensGlintEnd = Offset(54.22, 71.48);
const double _lensGlintWidth = 1.8;

/// 돋보기를 쥔 손(왼쪽).
const Offset _magnifierHand = Offset(39.10, 100.94);
const Size _magnifierHandRadii = Size(5.4, 6.4);
const double _magnifierHandDegrees = 42;

/// 렌즈 가운데에서 본 [point]의 각도(라디안, 화면 좌표).
double _angleFromLens(Offset point) =>
    math.atan2(point.dy - _lensCenter.dy, point.dx - _lensCenter.dx);

/// [FlameMagnifier]를 그린다. 시안 순서: 불꽃이 → 종이와 줄 → 종이 손 →
/// 손잡이 → 렌즈 안 → 큰 눈 → 테 → 반짝임 → 돋보기 손.
class FlameMagnifierPainter extends CustomPainter {
  const FlameMagnifierPainter({this.onLightSurface = false});

  final bool onLightSurface;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / _magnifierBoxH;
    canvas.save();
    canvas.scale(s);
    final p = _Pens(s);
    final frame = onLightSurface ? AppColors.flameInk : AppColors.flameProp;

    // 불꽃이: 왼쪽 눈은 렌즈 속 큰 눈이 대신하고, 입은 종이에 가린다.
    canvas.save();
    canvas.translate(_magnifierShift, 0);
    _drawGrowingBody(canvas, p, _bodyCenterX);
    canvas.drawCircle(_growingEyeRight, _growingEyeRadius, p.ink);
    canvas.restore();

    canvas.save();
    canvas.translate(_magnifierPaperPivot.dx, _magnifierPaperPivot.dy);
    canvas.rotate(_magnifierPaperDegrees * math.pi / 180);
    canvas.translate(-_magnifierPaperPivot.dx, -_magnifierPaperPivot.dy);
    _drawStudyPaper(canvas, p, _magnifierPaper, onLightSurface);
    final lines = p.line(AppColors.flameInk, _magnifierLineWidth);
    for (final y in _magnifierLineYs) {
      canvas.drawPath(
        _waveLine(_magnifierLineStart, _magnifierLineEnd, y, _magnifierWaves),
        lines,
      );
    }
    canvas.restore();

    _drawStudyHand(canvas, p, _magnifierPaperHand, _magnifierPaperHandRadii);
    canvas.drawLine(
      _magnifierHandleStart,
      _magnifierHandleEnd,
      p.line(frame, _magnifierHandleWidth),
    );

    // 렌즈 안은 정해 둔 반투명이라 레이어 도우미로 덮는다(5절 반투명 규칙).
    _faded(
      canvas,
      _lensGlassOpacity,
      () => canvas.drawCircle(
        _lensCenter,
        _lensRadius,
        p.fill(AppColors.flameProp),
      ),
      bounds: Rect.fromCircle(center: _lensCenter, radius: _lensRadius),
    );
    canvas.drawCircle(_magnifiedEye, _magnifiedEyeRadius, p.ink);
    canvas.drawCircle(_lensCenter, _lensRadius, p.line(frame, _lensRimWidth));
    final start = _angleFromLens(_lensGlintStart);
    canvas.drawArc(
      Rect.fromCircle(center: _lensCenter, radius: _lensGlintRadius),
      start,
      _angleFromLens(_lensGlintEnd) - start,
      false,
      p.line(AppColors.flameProp, _lensGlintWidth),
    );

    _drawStudyHand(
      canvas,
      p,
      _magnifierHand,
      _magnifierHandRadii,
      degrees: _magnifierHandDegrees,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameMagnifierPainter oldDelegate) =>
      oldDelegate.onLightSurface != onLightSurface;
}
