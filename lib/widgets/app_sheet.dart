import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';

/// 바텀시트 머리: 손잡이(36×4) → 제목(굵은 20). 시트 면·모서리는 테마
/// (`bottomSheetTheme`)가 정하고, 좌우 여백은 시트가 준다.
class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({super.key, required this.title, this.onBack});

  final String title;

  /// 시트 안에서 앞 단계로 돌아가는 꺾쇠. null 이면 두지 않는다.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: AppSizes.sheetHandleWidth,
            height: AppSizes.sheetHandleHeight,
            decoration: BoxDecoration(
              color: AppColors.borderChip,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        // 뒤로 꺾쇠(탭 영역 48)가 있든 없든 제목이 같은 자리에 오도록 줄 높이를 고정한다.
        SizedBox(
          height: AppSizes.minTouch,
          child: Row(
          children: [
            if (onBack != null)
              // 꺾쇠 그림이 제목 왼쪽 선에 맞도록 탭 영역(48)의 남는 폭만큼 당긴다.
              Transform.translate(
                offset: const Offset(
                  -(AppSizes.minTouch - AppSizes.iconNav) / 2,
                  0,
                ),
                child: IconButton(
                  onPressed: onBack,
                  tooltip: '뒤로',
                  constraints: const BoxConstraints.tightFor(
                    width: AppSizes.minTouch,
                    height: AppSizes.minTouch,
                  ),
                  icon: const Icon(
                    LucideIcons.chevronLeft,
                    size: AppSizes.iconNav,
                    color: AppColors.textStrong,
                  ),
                ),
              ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.headline.copyWith(
                    color: AppColors.textStrong,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
          ),
        ),
      ],
    );
  }
}

/// 시트의 선택지 한 줄: 아이콘 타일 + 제목·설명 + 꺾쇠. Figma Sheet Option v2.
///
/// 식사 고르기 시트, 영양성분표·사진 출처 시트가 같이 쓴다.
class SheetOption extends StatelessWidget {
  const SheetOption({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: AppColors.bgFieldTint,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.sheetOptionMinHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Container(
                      width: AppSizes.minTouch,
                      height: AppSizes.minTouch,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.brandPrimaryTint,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        icon,
                        size: AppSizes.iconNav,
                        color: AppColors.brandPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(
                              color: AppColors.textStrong,
                              fontWeight: AppFontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xxs / 2),
                          Text(
                            subtitle,
                            style: AppTextStyles.small.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronRight,
                      size: AppSizes.iconMd,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
