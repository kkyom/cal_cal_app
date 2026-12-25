import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';

/// 홈 대시보드 카드 아래에 잠깐 뜨는 안내 배너의 틀(월초 리포트·사진으로 기록·백업
/// 안내). 왼쪽 그림, 가운데 글, 오른쪽 닫기이고 전체를 누를 수 있다.
///
/// 흰 면에 옅은 테두리를 둘러, 테두리 없는 식사 카드(내 기록)와 가른다. 면을 색으로
/// 칠하면 눌린 카드처럼 보여 쓰지 않는다.
class HomeNoticeBanner extends StatelessWidget {
  const HomeNoticeBanner({
    super.key,
    required this.leading,
    required this.onTap,
    required this.onDismiss,
    required this.child,
    this.gap = AppSpacing.sm,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.xs,
      AppSpacing.md,
    ),
  });

  final Widget leading;

  /// 그림과 글 사이.
  final double gap;
  final EdgeInsets padding;
  final VoidCallback onTap;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: const BorderSide(color: AppColors.borderHomeNotice),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: Row(
            children: [
              leading,
              SizedBox(width: gap),
              Expanded(child: child),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(LucideIcons.x, size: AppSizes.iconSm),
                color: AppColors.textSecondary,
                tooltip: '배너 닫기',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
