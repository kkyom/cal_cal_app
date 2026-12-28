import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// 불티 하나: 상자 왼쪽 위에서 [at]만큼, 지름(별은 한 변) [d].
typedef _Spark = ({Offset at, double d, Color color, bool star});

/// 불꽃이 리포트의 불티(작은 점 + 네 갈래 별). 평면 그림이고 장식이라 읽기
/// 도구에서 빠진다. 좌표는 Figma 34절 라(시상대는 59절 마) 그대로다.
///
/// - [ReportSparks.coach]: 불꽃이 한마디 카드(밤색 면) 오른쪽 위(463:1900~1905).
///   카드 오른쪽 위에서 [coachOffset]만큼 들여 놓는다.
/// - [ReportSparks.podium]: 시상대 1등 단 둘레(59절 740:257). 상자 왼쪽 위가
///   1등 칸 가운데·1등 단 윗선에서 [podiumOffset]만큼 떨어진 자리다.
class ReportSparks extends StatelessWidget {
  const ReportSparks.coach({super.key}) : _sparks = _coach, _size = coachSize;

  const ReportSparks.podium({super.key})
    : _sparks = _podium,
      _size = podiumSize;

  final List<_Spark> _sparks;
  final Size _size;

  /// 한마디 카드의 불티 상자 크기와, 카드 위·오른쪽 끝에서 들인 거리.
  static const Size coachSize = Size(59, 60);
  static const EdgeInsets coachOffset = EdgeInsets.only(top: 16, right: 15);

  /// 시상대 불티 상자 크기와, 1등 칸 가운데·1등 단 윗선에서 상자 왼쪽 위까지.
  static const Size podiumSize = Size(106, 32);
  static const Offset podiumOffset = Offset(-54, -44);

  static const List<_Spark> _coach = [
    (at: Offset(16, 10), d: 6, color: AppColors.reportSpark, star: false),
    (at: Offset(38, 0), d: 10, color: AppColors.reportSpark, star: false),
    (at: Offset(54, 28), d: 5, color: AppColors.reportSparkLight, star: false),
    (at: Offset(26, 34), d: 4, color: AppColors.reportSparkMuted, star: false),
    (at: Offset(0, 4), d: 4, color: AppColors.reportSparkLight, star: false),
    (at: Offset(42, 46), d: 14, color: AppColors.reportSpark, star: true),
  ];

  static const List<_Spark> _podium = [
    (at: Offset(16, 6), d: 5, color: AppColors.reportSpark, star: false),
    (at: Offset(96, 0), d: 7, color: AppColors.reportSpark, star: false),
    (at: Offset(102, 24), d: 4, color: AppColors.reportSparkMuted, star: false),
    (at: Offset(8, 28), d: 4, color: AppColors.reportSparkMuted, star: false),
    (at: Offset(0, 4), d: 12, color: AppColors.reportSpark, star: true),
  ];

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: CustomPaint(size: _size, painter: _SparksPainter(_sparks)),
      ),
    );
  }
}

class _SparksPainter extends CustomPainter {
  const _SparksPainter(this.sparks);

  final List<_Spark> sparks;

  /// 네 갈래 별의 안쪽 꼭짓점이 한 변에서 들어온 몫(Figma 별 14 에서 5.12).
  static const double _starInner = 0.3657;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final s in sparks) {
      paint.color = s.color;
      if (!s.star) {
        canvas.drawCircle(s.at + Offset(s.d / 2, s.d / 2), s.d / 2, paint);
        continue;
      }
      final x = s.at.dx, y = s.at.dy, d = s.d;
      final a = d * _starInner, b = d - a, c = d / 2;
      canvas.drawPath(
        Path()
          ..moveTo(x + c, y)
          ..lineTo(x + b, y + a)
          ..lineTo(x + d, y + c)
          ..lineTo(x + b, y + b)
          ..lineTo(x + c, y + d)
          ..lineTo(x + a, y + b)
          ..lineTo(x, y + c)
          ..lineTo(x + a, y + a)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SparksPainter old) => !identical(old.sparks, sparks);
}
