import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';

/// 목록 끝에 두는 점선 추가 칸: 둥근 사각형 점선(`brandPrimary45`) 안 가운데에
/// + 와 [label]. 홈 식사 목록의 '간식 추가'(`MealAddButton`), 알림 설정의
/// '알림 추가'가 쓴다(Figma 15절 A).
///
/// 높이 [AppSizes.mealAddSlotHeight](56) 이상이고 글자를 키우면 늘어난다.
class DashedAddSlot extends StatelessWidget {
  const DashedAddSlot({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return CustomPaint(
      foregroundPainter: const _DashedBorderPainter(),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.mealAddSlotHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    LucideIcons.plus,
                    size: AppSizes.iconSm,
                    color: AppColors.brandPrimary,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Flexible(
                    child: Text(
                      label,
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.brandPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 둥근 사각형 점선 테두리. 선은 칸 안쪽에 그린다.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppSizes.mealAddSlotBorder;
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2),
      const Radius.circular(AppRadius.lg - width / 2),
    );
    final paint = Paint()
      ..color = AppColors.brandPrimary45
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = math.min(start + AppSizes.mealAddSlotDash, metric.length);
        canvas.drawPath(metric.extractPath(start, end), paint);
        start = end + AppSizes.mealAddSlotDashGap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
