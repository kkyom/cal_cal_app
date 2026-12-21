import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// 홈 식사 카드 왼쪽 아이콘의 종류.
enum MealIconKind {
  /// 아침: 지평선 위로 반쯤 뜬 해.
  breakfast,

  /// 점심: 빛살 여덟 개를 두른 해.
  lunch,

  /// 저녁: 초승달과 작은 별.
  dinner,

  /// 추가한 식사(간식 등): 한입 베어 문 쿠키.
  snack,
}

/// 홈 식사 카드의 아이콘. 남색([AppColors.textStrong])과 주황
/// ([AppColors.mealIconAccent]) 두 색의 납작한 면 그림이다(Figma 26절 C,
/// 375:1729). Lucide 선 아이콘이 아니라 직접 그린다. 식사 카드에서는 타일
/// 없이 [AppSizes.mealIcon] 크기로 둔다(Figma 35절 가).
///
/// 꾸밈 그림이라 읽기 도구에는 알리지 않는다. 식사 이름 글자가 뜻을 전한다.
class MealIcon extends StatelessWidget {
  const MealIcon(this.kind, {super.key, this.size = AppSizes.iconSm});

  final MealIconKind kind;

  /// 가로·세로 크기. 그림은 24 격자에서 이 크기로 늘이거나 줄인다.
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: MealIconPainter(kind)),
    ),
  );
}

/// [MealIcon]을 그린다. 24 × 24 격자 좌표로 그리고 캔버스 크기에 맞게 늘인다.
class MealIconPainter extends CustomPainter {
  const MealIconPainter(this.kind);

  final MealIconKind kind;

  /// 빛살·지평선 굵기(24 격자 기준). Figma 시안의 20 아이콘 2px 선과 같다.
  static const double _stroke = 2.4;

  static final Paint _ink = Paint()..color = AppColors.textStrong;
  static final Paint _accent = Paint()..color = AppColors.mealIconAccent;
  static final Paint _line = Paint()
    ..color = AppColors.textStrong
    ..style = PaintingStyle.stroke
    ..strokeWidth = _stroke
    ..strokeCap = StrokeCap.round;

  /// 달: (12,12) 반지름 9 원에서 오른쪽 위를 반원으로 도려낸 초승달.
  static final Path _moon = Path()
    ..moveTo(12, 3)
    // 현(12,3)–(21,12)의 절반(약 6.364)보다 조금 크게 둬 반원에 가깝게 판다.
    ..arcToPoint(
      const Offset(21, 12),
      radius: const Radius.circular(6.37),
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(12, 3),
      radius: const Radius.circular(9),
      largeArc: true,
    )
    ..close();

  /// 달 옆 네 갈래 별(도려낸 자리 안).
  static final Path _sparkle = Path()
    ..moveTo(18.5, 2.2)
    ..quadraticBezierTo(18.9, 4.6, 21.3, 5)
    ..quadraticBezierTo(18.9, 5.4, 18.5, 7.8)
    ..quadraticBezierTo(18.1, 5.4, 15.7, 5)
    ..quadraticBezierTo(18.1, 4.6, 18.5, 2.2)
    ..close();

  /// 쿠키: (12,12) 반지름 10 원에서 오른쪽 위를 두 번 베어 문 모양.
  static final Path _cookie = Path()
    ..moveTo(12, 2)
    ..arcToPoint(
      const Offset(22, 12),
      radius: const Radius.circular(10),
      largeArc: true,
      clockwise: false,
    )
    ..arcToPoint(const Offset(17, 7), radius: const Radius.circular(4))
    ..arcToPoint(const Offset(12, 2), radius: const Radius.circular(4))
    ..close();

  static const List<Offset> _cookieChips = [
    Offset(8.5, 8.5),
    Offset(16, 15.5),
    Offset(12, 12),
    Offset(11, 17),
    Offset(7, 14),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    switch (kind) {
      case MealIconKind.breakfast:
        canvas.drawArc(
          // 지평선 아래가 비어 아래로 쏠려 보이지 않게, 그림을 격자 가운데보다
          // 2 올려 둔다(빛살 끝 5 ~ 지평선 아래 19.7).
          Rect.fromCircle(center: const Offset(12, 17.5), radius: 7.5),
          math.pi,
          math.pi,
          true,
          _accent,
        );
        _lines(canvas, const [
          (Offset(2.5, 18.5), Offset(21.5, 18.5)),
          (Offset(12, 6.25), Offset(12, 8.25)),
          (Offset(5.46, 10.96), Offset(4.05, 9.55)),
          (Offset(18.54, 10.96), Offset(19.95, 9.55)),
        ]);
      case MealIconKind.lunch:
        canvas.drawCircle(const Offset(12, 12), 5, _accent);
        _lines(canvas, const [
          (Offset(12, 2.5), Offset(12, 4.5)),
          (Offset(12, 19.5), Offset(12, 21.5)),
          (Offset(2.5, 12), Offset(4.5, 12)),
          (Offset(19.5, 12), Offset(21.5, 12)),
          (Offset(6.7, 6.7), Offset(5.28, 5.28)),
          (Offset(17.3, 6.7), Offset(18.72, 5.28)),
          (Offset(6.7, 17.3), Offset(5.28, 18.72)),
          (Offset(17.3, 17.3), Offset(18.72, 18.72)),
        ]);
      case MealIconKind.dinner:
        canvas.drawPath(_moon, _ink);
        canvas.drawPath(_sparkle, _accent);
      case MealIconKind.snack:
        canvas.drawPath(_cookie, _accent);
        for (final chip in _cookieChips) {
          canvas.drawCircle(chip, 1.1, _ink);
        }
    }
    canvas.restore();
  }

  static void _lines(Canvas canvas, List<(Offset, Offset)> lines) {
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, _line);
    }
  }

  @override
  bool shouldRepaint(MealIconPainter oldDelegate) => oldDelegate.kind != kind;
}
