part of 'flame_mascot.dart';

/// 웰컴 화면 그림 '불꽃이 왕국'(Figma `불꽃이 왕국 v2-1 · 성 앞 모임` 188:268).
///
/// 연한 성 앞에 불꽃이 일곱이 모여 화면 밖의 나를 본다. 가운데 왕관 쓴 왕,
/// 깃발 옆 윙크하는 호위, 외알 안경 신하, 탑 뒤에서 빼꼼, 아기 왕자, 숟가락
/// 요리사, 웃는 백성이다. 시안 360×292 좌표를 그대로 옮겨 받은 폭에 맞춰 같은
/// 비율로 그린다(평면, 그라데이션·그림자 없음). 부모 폭을 다 쓰고 높이는
/// [aspectRatio]로 정한다. 장식이라 읽기 도구에서 뺀다.
class FlameKingdom extends StatelessWidget {
  const FlameKingdom({super.key});

  /// 시안 비율(360×292).
  static const double aspectRatio = _kingdomW / _kingdomH;

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: CustomPaint(painter: FlameKingdomPainter()),
      ),
    );
  }
}

const double _kingdomW = 360;
const double _kingdomH = 292;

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
const Offset _kingBox = Offset(114, 136.4);
const double _kingScale = 1.1;
const Offset _princeBox = Offset(193.2, 177.92);
const double _princeScale = 0.88;

/// 왕 방석.
final RRect _kingCushion = RRect.fromRectAndRadius(
  const Rect.fromLTWH(134, 254, 96, 20),
  const Radius.circular(10),
);

/// 왕관 왼쪽 위 자리. 왕관은 이 점을 축으로 -8° 기울어 있다.
const Offset _kingCrownAt = Offset(172.6, 162.56);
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

/// 성 앞에 모인 불꽃이 일곱. [FlameKingdom]이 쓴다.
class FlameKingdomPainter extends CustomPainter {
  const FlameKingdomPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / _kingdomW;
    canvas.save();
    canvas.scale(s);
    final pens = _Pens(s);

    _paintCastle(canvas, pens);

    // 뒤에서 앞으로. 빼꼼은 왼쪽 탑 뒤에 있어 탑 앞면으로 몸을 가린다.
    _flame(canvas, s, _peekBox, _peekScale, _paintPeek);
    canvas.drawRect(_towerFront, pens.fill(AppColors.flameCushion));
    _flame(canvas, s, _citizenBox, _citizenScale, (c, p) {
      _paintBody(c, p, FlameState.reached);
      _drawFace(c, _Face.reached, p);
    });
    _flame(canvas, s, _monocleBox, _monocleScale, _paintMonocle);
    _flame(canvas, s, _chefBox, _chefScale, _paintChef);
    _flame(canvas, s, _guardBox, _guardScale, _paintWink);
    _paintGuardFlag(canvas, pens);

    canvas.drawRRect(_kingCushion, pens.fill(AppColors.flameCushion));
    _flame(canvas, s, _kingBox, _kingScale, (c, p) {
      _paintBody(c, p, FlameState.growing);
      _drawFace(c, _Face.growing, p);
    });
    _paintCrown(canvas, s, _kingCrownAt, 1);
    // 아기 왕자는 '어제 기록 없음' 몸통·얼굴만 쓴다(달력 소품 없음).
    _flame(canvas, s, _princeBox, _princeScale, (c, p) {
      _paintBody(c, p, FlameState.missedYesterday);
      _drawFace(c, _Face.missedYesterday, p);
    });
    _paintCrown(canvas, s, _princeCrownAt, _princeCrownScale);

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

  void _paintBody(Canvas canvas, _Pens p, FlameState state, {double dx = 0}) {
    final body = _bodyFor(state);
    canvas.drawPath(
      _scaledBody(body.scale, Offset(_bodyCenterX + dx, body.bottom)),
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

  // 숟가락(172:50): 소품 자리를 내느라 몸통·얼굴이 왼쪽으로 10 옮겨 있다.
  void _paintChef(Canvas canvas, _Pens p) {
    canvas.save();
    canvas.translate(-10, 0);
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

  @override
  bool shouldRepaint(FlameKingdomPainter oldDelegate) => false;
}
