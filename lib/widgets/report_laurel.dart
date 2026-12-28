import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 불꽃이 리포트 시상대 1등 숫자 양옆의 월계수 잎(Figma 59절 마, 744:20). 숫자를
/// 감싸는 원을 따라 두 가지가 아래에서 위로 벌어진다. 상자 가운데가 원의
/// 가운데라, 숫자와 가운데를 맞춰 겹친다. 평면 그림이고 장식이라 읽기 도구에서
/// 빠진다.
class ReportLaurel extends StatelessWidget {
  const ReportLaurel({super.key, required this.color});

  static const Size size = Size(60, 48);

  /// 숫자와 같은 색.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: CustomPaint(
          size: size,
          painter: _LaurelPainter(color),
        ),
      ),
    );
  }
}

class _LaurelPainter extends CustomPainter {
  const _LaurelPainter(this.color);

  final Color color;

  static const double _radius = 18;

  /// 줄기가 원 위에서 시작하고 끝나는 각(맨 아래 0, 옆 90).
  static const double _stemFrom = 18;
  static const double _stemTo = 116;

  /// 바깥 잎·안쪽 잎이 한 쌍으로 붙는 각.
  static const List<double> _pairs = [32, 55, 78, 101];

  static double _rad(double degrees) => degrees * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (final side in const [1.0, -1.0]) {
      Offset at(double degrees) =>
          center +
          Offset(side * math.sin(_rad(degrees)), math.cos(_rad(degrees))) *
              _radius;
      // 줄기가 자라는 방향에서 바깥으로 [turn]만큼 돌린 방향.
      Offset toward(double degrees, double turn) {
        final a = _rad(degrees), t = _rad(turn);
        return Offset(side * math.cos(a - t), -math.sin(a - t));
      }

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: _radius),
        math.pi / 2 - side * _rad(_stemFrom),
        -side * _rad(_stemTo - _stemFrom),
        false,
        stroke,
      );
      final leaves = Path();
      for (final degrees in _pairs) {
        _leaf(leaves, at(degrees), toward(degrees, 42), 8, 4.4);
        _leaf(leaves, at(degrees), toward(degrees, -38), 6.5, 3.8);
      }
      _leaf(leaves, at(114), toward(114, 0), 8, 4.2);
      canvas.drawPath(leaves, fill);
    }
  }

  /// [base]에서 [direction]으로 뻗은 잎 하나. [bulge]는 두 곡선 조절점이 가운데서
  /// 벌어진 거리(잎 폭은 그만큼이다).
  static void _leaf(
    Path path,
    Offset base,
    Offset direction,
    double length,
    double bulge,
  ) {
    final tip = base + direction * length;
    final middle = base + direction * (length / 2);
    final side = Offset(-direction.dy, direction.dx) * bulge;
    path
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(
        middle.dx + side.dx,
        middle.dy + side.dy,
        tip.dx,
        tip.dy,
      )
      ..quadraticBezierTo(
        middle.dx - side.dx,
        middle.dy - side.dy,
        base.dx,
        base.dy,
      )
      ..close();
  }

  @override
  bool shouldRepaint(_LaurelPainter old) => old.color != color;
}
