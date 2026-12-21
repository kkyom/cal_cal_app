part of 'flame_mascot.dart';

/// 불꽃이 도감의 뱃지 그림(둥근 타일). 달력 칸의 [FlameMark]와 같은 문법이다:
/// 모은 것은 밤색 타일, 못 모은 것은 옅은 회색 타일.
///
/// - 모음: 밤색 타일에 불꽃이([state]).
/// - 못 모음: 회색 타일에 불꽃이 실루엣, 둘레에 조건에 가까운 만큼([progress])
///   차오르는 테. [hidden]이면 실루엣 대신 물음표다(비밀의 불꽃이).
///
/// [state]를 비우면 소품 없는 '자라는 중' 모양을 쓴다. 그림이 아직 없는 뱃지의
/// 자리 채움이다. 넘음은 앱을 켤 때마다 바뀌는 모양이 아니라 한 모양으로 고정한다
/// (도감에서는 늘 같은 뱃지로 보여야 한다). 장식이라 읽기 도구에서 빠진다.
class FlameBadgeTile extends StatelessWidget {
  const FlameBadgeTile({
    super.key,
    required this.size,
    required this.earned,
    this.state,
    this.hidden = false,
    this.progress = 0,
    this.isNew = false,
  });

  final double size;
  final bool earned;
  final FlameState? state;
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
    required this.hidden,
    required this.progress,
    required this.isNew,
  });

  final bool earned;
  final FlameState state;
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

  void _paintSilhouette(Canvas canvas, Offset c, double r) {
    final body = _bodyFor(state);
    _inMascotBox(canvas, c.translate(0, -r * _lift), r * _mascotHeight, () {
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
      _paintMascot(canvas, c, r);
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
      oldDelegate.hidden != hidden ||
      oldDelegate.progress != progress ||
      oldDelegate.isNew != isNew;
}
