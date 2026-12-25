import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'flame_mascot.dart';
import 'keep_all.dart';

/// 구독 화면(페이월)의 혜택 셋. 아이콘([PaywallBenefitIcon])과 혜택 줄이 같이 쓴다.
enum PaywallBenefit {
  /// 사진 인식 무제한: 카메라 + 주황 무한 배지.
  unlimitedScan,

  /// 불꽃이 리포트: 성적표 + 주황 막대 셋.
  flameReport,

  /// 공유 이미지 꾸미기: 팔레트 + 공유 바탕색 점.
  shareDecor,
}

/// 페이월 혜택 아이콘(Figma 32절 427:198). Lucide 선 아이콘이 아니라 식사 아이콘
/// (`MealIcon`)·불꽃이 카메라(`FlameCameraIcon`)와 같은 문법의 납작한 면
/// 그림이다: 잉크 면([AppColors.benefitIconInk]) + 주황 한 점
/// ([AppColors.benefitIconAccent]). 32 격자에 그리고 [size]에 맞춰 키운다.
///
/// [tile]은 아이콘이 놓인 타일 색이다. 무한 배지의 테두리를 이 색으로 그려 카메라와
/// 떼어 보이게 한다. 장식이라 읽기 도구에서 빠진다(혜택 글자가 읽힌다).
class PaywallBenefitIcon extends StatelessWidget {
  const PaywallBenefitIcon(
    this.benefit, {
    super.key,
    this.size = AppSizes.paywallBenefitIcon,
    this.tile = AppColors.bgIconTile,
  });

  final PaywallBenefit benefit;
  final double size;
  final Color tile;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: PaywallBenefitIconPainter(benefit, tile: tile),
      ),
    );
  }
}

/// [PaywallBenefitIcon]을 그린다. 좌표는 32 격자다.
class PaywallBenefitIconPainter extends CustomPainter {
  const PaywallBenefitIconPainter(this.benefit, {required this.tile});

  final PaywallBenefit benefit;
  final Color tile;

  static const double _grid = 32;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _grid, size.height / _grid);
    switch (benefit) {
      case PaywallBenefit.unlimitedScan:
        _paintUnlimitedScan(canvas);
      case PaywallBenefit.flameReport:
        _paintReport(canvas);
      case PaywallBenefit.shareDecor:
        _paintPalette(canvas);
    }
    canvas.restore();
  }

  static Paint _fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;

  /// 불꽃이 카메라(홈 배너와 같은 그림)를 폭 27로 왼쪽 아래에 두고, 오른쪽 위에
  /// 주황 배지 + 잉크 무한(∞)을 얹는다. 배지 둘레는 타일 색 테두리로 카메라와 뗀다.
  void _paintUnlimitedScan(Canvas canvas) {
    const cameraWidth = 27.0;
    final cameraHeight = cameraWidth / FlameCameraIcon.aspectRatio;
    canvas.save();
    canvas.translate(0, 30 - cameraHeight);
    const FlameCameraIconPainter().paint(
      canvas,
      Size(cameraWidth, cameraHeight),
    );
    canvas.restore();

    const badge = Offset(25, 7.5);
    canvas.drawCircle(badge, 7.5, _fill(tile));
    canvas.drawCircle(badge, 6, _fill(AppColors.benefitIconAccent));
    final infinity = Paint()
      ..color = AppColors.benefitIconInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..isAntiAlias = true;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(23.1, 7.5), width: 3.8, height: 3.2),
      infinity,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(26.9, 7.5), width: 3.8, height: 3.2),
      infinity,
    );
  }

  /// 잉크 성적표 + 흰 줄 둘 + 주황 막대 셋.
  void _paintReport(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromLTRBR(6, 2, 26, 30, const Radius.circular(4)),
      _fill(AppColors.benefitIconInk),
    );
    final line = Paint()
      ..color = AppColors.textOnDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(const Offset(10.5, 8), const Offset(21.5, 8), line);
    canvas.drawLine(const Offset(10.5, 12.5), const Offset(17, 12.5), line);
    final bar = _fill(AppColors.benefitIconAccent);
    const bottom = 26.0;
    for (final (x, h) in const [(10.0, 6.0), (14.5, 9.5), (19.0, 7.5)]) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          x,
          bottom - h,
          x + 3,
          bottom,
          const Radius.circular(1.2),
        ),
        bar,
      );
    }
  }

  /// 잉크 팔레트(엄지 구멍은 타일 색) + 주황·분홍·민트·하늘 점. 점 색은 공유
  /// 이미지 꾸미기의 바탕색이다.
  void _paintPalette(Canvas canvas) {
    canvas.drawCircle(
      const Offset(16, 15.5),
      13.5,
      _fill(AppColors.benefitIconInk),
    );
    // 아래 오른쪽 엄지 홈: 타일 색으로 파낸다.
    canvas.drawCircle(const Offset(22.5, 26), 4.6, _fill(tile));
    canvas.drawCircle(
      const Offset(17.5, 7.5),
      3,
      _fill(AppColors.benefitIconAccent),
    );
    canvas.drawCircle(const Offset(24.5, 13), 2.7, _fill(AppColors.sharePink));
    canvas.drawCircle(const Offset(9.5, 11), 2.7, _fill(AppColors.shareMint));
    canvas.drawCircle(const Offset(8.5, 18.5), 2.7, _fill(AppColors.shareSky));
  }

  @override
  bool shouldRepaint(PaywallBenefitIconPainter oldDelegate) =>
      oldDelegate.benefit != benefit || oldDelegate.tile != tile;
}

/// 페이월 머리 블록의 평면 불티(점과 별). 움직이지 않는다. 오른쪽 아래(불꽃이
/// 자리)를 기준으로 그려, 화면이 넓어지면 불꽃이와 함께 오른쪽으로 간다. 좌표는
/// 폭 190 · 높이 220 상자 기준이고 상자의 오른쪽 아래가 머리 블록 내용의 오른쪽
/// 아래(혜택 카드 윗선)다(Figma 32절 2차 안, 360폭에서 상자 왼쪽 위 = 170, 102).
class PaywallSparklesPainter extends CustomPainter {
  const PaywallSparklesPainter();

  static const Size _box = Size(190, 220);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width - _box.width, size.height - _box.height);
    final accent = Paint()..color = AppColors.paywallAccent;
    final dim = Paint()..color = AppColors.textOnDarkMuted;
    canvas.drawCircle(const Offset(13, 11), 3, accent);
    // 제목 '불꽃이가 찾은 리포트,'의 글자와 겹치지 않게 첫 줄 위로 비켜 둔다.
    canvas.drawCircle(const Offset(120, 26), 2, dim);
    canvas.drawCircle(const Offset(168.5, 32.5), 2.5, accent);
    canvas.drawCircle(const Offset(178.5, 112.5), 2.5, dim);
    canvas.drawCircle(const Offset(181, 201), 3, accent);
    canvas.drawCircle(const Offset(32, 138), 2, dim);
    paintStar(
      canvas,
      const Offset(143, 83),
      7,
      Paint()..color = AppColors.paywallSparkle,
    );
    canvas.restore();
  }

  /// 네 갈래 반짝임 별. [r]은 가운데에서 갈래 끝까지. 기능 설명 구역의 예시
  /// 그림도 같은 별을 쓴다.
  static void paintStar(Canvas canvas, Offset c, double r, Paint paint) {
    final waist = r * 0.28;
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2 - math.pi / 2;
      final tip = c + Offset(math.cos(a), math.sin(a)) * r;
      final side =
          c +
          Offset(math.cos(a + math.pi / 4), math.sin(a + math.pi / 4)) * waist;
      if (i == 0) {
        path.moveTo(tip.dx, tip.dy);
      } else {
        path.lineTo(tip.dx, tip.dy);
      }
      path.lineTo(side.dx, side.dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(PaywallSparklesPainter oldDelegate) => false;
}

/// 페이월 꼬리표(알약). 머리 블록 '먹든말든 구독', 상품 카드 '31% 아껴요'·'출시
/// 기념가', 기능 설명 구역 머리의 기능 이름.
class PaywallTag extends StatelessWidget {
  const PaywallTag(this.text, {super.key, required this.face, required this.ink});

  final String text;
  final Color face;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs / 2,
      ),
      decoration: BoxDecoration(
        color: face,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          color: ink,
          fontWeight: AppFontWeight.heavy,
        ),
      ),
    );
  }
}

/// 페이월 머리 블록의 어두운 말풍선: [AppColors.navyRaised] 알약 + 끝쪽(오른쪽)
/// 꼬리. 꼬리가 옆의 불꽃이를 가리킨다. 대시보드 말풍선(`FlameBubble`)은 꼬리가
/// 아래라 따로 둔다.
class PaywallBubble extends StatelessWidget {
  const PaywallBubble(this.text, {super.key});

  final String text;

  static const double _tail = 8;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PaywallBubblePainter(textDirection: Directionality.of(context)),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: _tail),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            keepAll(text),
            semanticsLabel: text,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textOnDark,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaywallBubblePainter extends CustomPainter {
  const _PaywallBubblePainter({required this.textDirection});

  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    const tail = PaywallBubble._tail;
    final paint = Paint()
      ..color = AppColors.navyRaised
      ..isAntiAlias = true;
    final rtl = textDirection == TextDirection.rtl;
    final body = rtl
        ? Rect.fromLTRB(tail, 0, size.width, size.height)
        : Rect.fromLTRB(0, 0, size.width - tail, size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(size.height / 2)),
      paint,
    );
    final midY = size.height / 2;
    final edge = rtl ? body.left : body.right;
    final tip = rtl ? 0.0 : size.width;
    final inset = rtl ? tail : -tail;
    canvas.drawPath(
      Path()
        ..moveTo(edge + inset, midY - 6)
        ..lineTo(tip, midY)
        ..lineTo(edge + inset, midY + 6)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_PaywallBubblePainter oldDelegate) =>
      oldDelegate.textDirection != textDirection;
}
