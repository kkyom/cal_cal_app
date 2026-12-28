part of 'flame_mascot.dart';

/// 불꽃이가 내다보는 가장자리.
enum FlamePeekEdge { left, right }

/// 카드 옆 가장자리에서 기울어 내다보는 불꽃이. iOS 위젯의 빼꼼 불꽃이
/// (`ios/CalCalWidget/FlameMascot.swift`의 `PeekingFlame`, Figma 9절)를 앱 안에서
/// 그릴 때 쓴다. 면 윗선에 걸치는 빼꼼 불꽃이는 [FlamePeek]이다.
///
/// 카드 전체를 덮는 층으로 얹고, 가장자리 밖으로 나가는 몸은 카드가 자른다.
/// 상자가 아니라 눈을 기준으로 놓아 얼굴이 가장자리에서 늘 같은 거리에 온다.
/// 장식이라 읽기 도구와 누르기에서 빠진다.
class FlameSidePeek extends StatelessWidget {
  const FlameSidePeek({
    super.key,
    required this.edge,
    required this.eyeInset,
    required this.eyeY,
    required this.scale,
    required this.degrees,
  });

  final FlamePeekEdge edge;

  /// 가장자리에서 눈 바깥 끝까지.
  final double eyeInset;

  /// 카드 위에서 눈 가운데까지.
  final double eyeY;

  /// 시안 상자(136×120)를 몇 배로 그릴지.
  final double scale;

  /// 기울기. 시계 방향이 +.
  final double degrees;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: FlameSidePeekPainter(
            edge: edge,
            eyeInset: eyeInset,
            eyeY: eyeY,
            scale: scale,
            degrees: degrees,
          ),
        ),
      ),
    );
  }
}

// 옆을 보는 얼굴(시안 상자 좌표). 두 눈과 입이 보는 쪽으로 함께 쏠린다. 가장자리에
// 가까운 눈(기준 눈)은 오른쪽에서 왼쪽을 볼 때 오른눈, 왼쪽에서 볼 때 왼눈이다.
const double _sideEyeRadius = 4.45;
const double _sideEyeGap = 21;
const double _sideEyeY = 88.44;
const double _sideMouthY = 99;
const double _sideAnchorEyeFromRight = 61.44;
const double _sideAnchorEyeFromLeft = 58.44;

class FlameSidePeekPainter extends CustomPainter {
  const FlameSidePeekPainter({
    required this.edge,
    required this.eyeInset,
    required this.eyeY,
    required this.scale,
    required this.degrees,
  });

  final FlamePeekEdge edge;
  final double eyeInset;
  final double eyeY;
  final double scale;
  final double degrees;

  @override
  void paint(Canvas canvas, Size size) {
    final fromRight = edge == FlamePeekEdge.right;
    final eyeHalf = _sideEyeRadius * scale;
    final anchorX = fromRight
        ? _sideAnchorEyeFromRight
        : _sideAnchorEyeFromLeft;
    final leftEyeX = fromRight ? anchorX - _sideEyeGap : anchorX;

    canvas.save();
    // 기준 눈을 제자리에 놓고 그 눈을 축으로 돌린다.
    canvas.translate(
      fromRight ? size.width - eyeInset - eyeHalf : eyeInset + eyeHalf,
      eyeY,
    );
    canvas.rotate(degrees * math.pi / 180);
    canvas.scale(scale);
    canvas.translate(-anchorX, -_sideEyeY);

    final pens = _Pens(scale, minStroke: 0);
    final growing = _bodyFor(FlameState.growing);
    canvas.drawPath(
      _scaledBody(growing.scale, Offset(_bodyCenterX, growing.bottom)),
      pens.fill(AppColors.flameBody),
    );
    for (final x in [leftEyeX, leftEyeX + _sideEyeGap]) {
      canvas.drawCircle(Offset(x, _sideEyeY), _sideEyeRadius, pens.ink);
    }
    final mouthX = leftEyeX + 7.6;
    canvas.drawPath(
      Path()
        ..moveTo(mouthX, _sideMouthY)
        ..relativeCubicTo(2.77, 2.53, 5.53, 2.53, 8.3, 0),
      pens.line(AppColors.flameInk, 3.11),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameSidePeekPainter oldDelegate) =>
      edge != oldDelegate.edge ||
      eyeInset != oldDelegate.eyeInset ||
      eyeY != oldDelegate.eyeY ||
      scale != oldDelegate.scale ||
      degrees != oldDelegate.degrees;
}
