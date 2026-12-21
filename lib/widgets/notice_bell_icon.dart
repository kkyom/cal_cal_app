import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// 홈 머리줄의 공지 벨(Figma 36절 A, 502:2200). Lucide 벨이 아니라 직접 그린다:
/// 머리가 둥글고 아랫단 끝을 말아 올렸으며, 추가 몸통에서 떨어지지 않고
/// 아랫단에 붙어 있다.
///
/// [hasUnread]면 오른쪽 위에 빨간 점([AppColors.noticeUnread])을 찍는다. 점
/// 둘레는 [surface] 색으로 한 겹 비워 벨 선과 붙어 보이지 않게 한다.
///
/// 꾸밈 그림이라 읽기 도구에는 알리지 않는다. 버튼 쪽이 이름을 붙인다.
class NoticeBellIcon extends StatelessWidget {
  const NoticeBellIcon({
    super.key,
    this.hasUnread = false,
    this.size = AppSizes.iconNav,
    this.color = AppColors.textPrimary,
    this.surface = AppColors.bgApp,
  });

  final bool hasUnread;

  /// 가로·세로 크기. 그림은 24 격자에서 이 크기로 늘이거나 줄인다.
  final double size;

  /// 벨 선 색.
  final Color color;

  /// 벨이 놓인 바탕색. 점 둘레를 이 색으로 비운다.
  final Color surface;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: NoticeBellPainter(
          hasUnread: hasUnread,
          color: color,
          surface: surface,
        ),
      ),
    ),
  );
}

/// [NoticeBellIcon]을 그린다. 24 × 24 격자 좌표로 그리고 캔버스 크기에 맞게
/// 늘인다.
class NoticeBellPainter extends CustomPainter {
  const NoticeBellPainter({
    required this.hasUnread,
    required this.color,
    required this.surface,
  });

  final bool hasUnread;
  final Color color;
  final Color surface;

  /// 선 굵기(24 격자 기준). 옆의 날짜 화살표, 하단바 Lucide 아이콘과 같다.
  static const double _stroke = 2;

  /// 새 공지 점: 가운데와 반지름, 그 둘레를 비우는 반지름.
  static const Offset dotCenter = Offset(18.5, 5.5);
  static const double dotRadius = 4;
  static const double _dotGapRadius = 5;

  /// 몸통: 반지름 6.5 반원 머리에서 곧게 내려와, 아랫단 끝을 반지름 1.1로
  /// 말아 올린 닫힌 모양.
  static final Path _body = Path()
    ..moveTo(5.5, 10.5)
    ..arcToPoint(const Offset(18.5, 10.5), radius: const Radius.circular(6.5))
    ..lineTo(18.5, 13)
    ..cubicTo(18.5, 14.4, 19, 15.2, 19.6, 15.9)
    ..arcToPoint(const Offset(18.8, 17.8), radius: const Radius.circular(1.1))
    ..lineTo(5.2, 17.8)
    ..arcToPoint(const Offset(4.4, 15.9), radius: const Radius.circular(1.1))
    ..cubicTo(5, 15.2, 5.5, 14.4, 5.5, 13)
    ..close();

  /// 추: 아랫단 선 위에 양 끝을 올린 반지름 3 반원. 몸통과 이어져 보인다.
  static final Path _clapper = Path()
    ..moveTo(9, 17.8)
    ..arcToPoint(
      const Offset(15, 17.8),
      radius: const Radius.circular(3),
      clockwise: false,
    );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_body, line);
    canvas.drawPath(_clapper, line);
    if (hasUnread) {
      canvas.drawCircle(dotCenter, _dotGapRadius, Paint()..color = surface);
      canvas.drawCircle(
        dotCenter,
        dotRadius,
        Paint()..color = AppColors.noticeUnread,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(NoticeBellPainter oldDelegate) =>
      oldDelegate.hasUnread != hasUnread ||
      oldDelegate.color != color ||
      oldDelegate.surface != surface;
}
