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
          // 꺾쇠의 탭 영역(48)이 자리를 차지하면 제목이 멀어진다. 그래서 꺾쇠는
          // 제목 위에 겹쳐 놓고, 제목은 꺾쇠 그림 바로 옆(간격 xs)에서 시작한다.
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  left: onBack == null ? 0 : AppSizes.iconNav + AppSpacing.xs,
                ),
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
              if (onBack != null)
                // 꺾쇠 그림이 시트 왼쪽 선에 맞도록 탭 영역의 남는 폭만큼 당긴다.
                Positioned(
                  left: -(AppSizes.minTouch - AppSizes.iconNav) / 2,
                  top: 0,
                  bottom: 0,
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
                      // 채운 남색 타일 + 흰 아이콘. 옅은 면 위 옅은 타일보다 눈에
                      // 잘 띈다(2026-12-16 사용자 결정, Figma 22절 C).
                      decoration: BoxDecoration(
                        color: AppColors.brandPrimary,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        icon,
                        size: AppSizes.iconNav,
                        color: AppColors.textOnDark,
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
