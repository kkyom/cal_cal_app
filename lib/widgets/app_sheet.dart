import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';
import 'app_back_button.dart';

/// 시트 맨 위 손잡이 막대(36×4). [AppSheetHeader]가 맨 위에 두며, 제목 자리를 그림이
/// 차지해 머리를 못 쓰는 시트(도감 뱃지 시트)만 따로 쓴다.
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: AppSizes.sheetHandleWidth,
        height: AppSizes.sheetHandleHeight,
        decoration: BoxDecoration(
          color: AppColors.borderChip,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
    );
  }
}

/// 바텀시트 머리: 손잡이(36×4) → 제목(`headline` 굵게 `textStrong`). 시트 면·모서리는
/// 테마(`bottomSheetTheme`)가 정하고, 좌우 여백은 시트가 `AppSpacing.sheetHorizontal`
/// 로 준다(머리와 본문이 같은 값이어야 제목과 본문 왼쪽 끝이 맞는다).
///
/// 제목 줄은 최소 높이 `AppSizes.minTouch`(48)이고, 글자를 키워 제목이 길어지면 말줄임
/// 없이 줄바꿈한다. 뒤로 꺾쇠([onBack])나 오른쪽 버튼([trailing])이 있든 없든 제목이
/// 같은 높이에 오도록 한 줄일 때는 높이가 같다.
class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({
    super.key,
    required this.title,
    this.semanticsLabel,
    this.onBack,
    this.trailing,
    this.centered = false,
  }) : assert(
         !centered || (onBack == null && trailing == null),
         '가운데 정렬 제목에는 뒤로 꺾쇠·오른쪽 버튼을 함께 두지 않는다',
       );

  /// 화면에 그릴 제목. 낱말 가운데서 꺾이지 않게 `keepAll(...)`을 거친 글자도 받는다.
  final String title;

  /// 읽기 도구에 알릴 제목. `keepAll`을 거친 [title]이면 원문을 준다.
  final String? semanticsLabel;

  /// 시트 안에서 앞 단계로 돌아가는 꺾쇠. null 이면 두지 않는다.
  final VoidCallback? onBack;

  /// 제목 줄 오른쪽 끝에 두는 버튼(삭제·닫기). 탭 영역 48을 지켜 넘긴다.
  final Widget? trailing;

  /// 제목을 가운데에 둔다. 내용이 가운데 정렬인 시트(공유 미리보기·새 불꽃이)용이다.
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSheetHandle(),
        const SizedBox(height: AppSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              // 꺾쇠의 탭 영역(48)이 자리를 차지하면 제목이 멀어진다. 그래서 꺾쇠는
              // 제목 위에 겹쳐 놓고, 제목은 꺾쇠 그림 바로 옆(간격 xs)에서 시작한다.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: centered
                      ? Alignment.center
                      : Alignment.centerLeft,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        left: onBack == null
                            ? 0
                            : AppSizes.iconNav + AppSpacing.xs,
                      ),
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          semanticsLabel: semanticsLabel,
                          textAlign: centered
                              ? TextAlign.center
                              : TextAlign.start,
                          style: AppTextStyles.headline.copyWith(
                            color: AppColors.textStrong,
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
                        child: AppBackButton(onPressed: onBack),
                      ),
                  ],
                ),
              ),
            ),
            ?trailing,
          ],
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
