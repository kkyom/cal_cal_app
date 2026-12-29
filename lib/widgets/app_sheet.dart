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
              // 꺾쇠 버튼(48×48)은 머리 범위 안 맨 왼쪽에 둔다. 머리 밖(시트 여백)으로
              // 내밀면 그 부분은 눌리지 않아 탭 영역이 48 아래로 줄어든다. 그래서
              // 꺾쇠 그림은 본문 왼쪽 선에서 12 안쪽에 오고, 제목은 버튼 오른쪽에서
              // 시작한다.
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
                        left: onBack == null ? 0 : AppSizes.minTouch,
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
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: AppSizes.minTouch,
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

/// 시트의 선택지 한 줄: 아이콘 + 제목·설명 + 꺾쇠. Figma Sheet Option v2.
///
/// 아이콘은 타일 없이 [AppSizes.sheetOptionIconCell] 칸 가운데에 둔다. 똑같은
/// 채운 타일이 줄마다 놓이면 무게만 차지하고, 줄을 가르는 그림은 그 안에서
/// 작아진다(2026-12-19 사용자 결정. 홈 식사 카드와 같은 판단이다).
///
/// 식사 고르기 시트, 영양성분표·사진 출처 시트가 같이 쓴다.
class SheetOption extends StatelessWidget {
  const SheetOption({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    required this.subtitle,
    this.infoSubtitle = false,
    required this.onTap,
  }) : assert(
         (icon == null) != (leading == null),
         'icon 과 leading 중 하나만 준다',
       );

  /// 선 아이콘(Lucide). [AppSizes.sheetOptionIcon] 크기, `brandPrimary` 색으로
  /// 그린다. 선 아이콘은 제목(잉크색)과 색이 달라야 그림과 글자가 갈린다.
  final IconData? icon;

  /// [icon] 대신 두는 직접 그린 그림(식사 고르기 시트의 `MealIcon`). 크기와 색은
  /// 넘기는 쪽이 정하고, 칸 가운데에 놓인다. 그림 안의 두 색이 글자와 가른다.
  final Widget? leading;

  final String title;
  final String subtitle;

  /// [subtitle]이 설명이 아니라 값("320 kcal")이면 true. 정보 글자라 bold 로 쓴다.
  final bool infoSubtitle;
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
                    SizedBox.square(
                      dimension: AppSizes.sheetOptionIconCell,
                      child: Center(
                        child:
                            leading ??
                            Icon(
                              icon,
                              size: AppSizes.sheetOptionIcon,
                              color: AppColors.brandPrimary,
                            ),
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
                              fontWeight: infoSubtitle
                                  ? AppFontWeight.bold
                                  : AppFontWeight.semibold,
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
