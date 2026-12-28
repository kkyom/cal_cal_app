import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';
import 'keep_all.dart';

/// 설정 화면의 흰 카드 묶음. 행([SettingsRow]) 사이에 1px [AppColors.divider]
/// 선을 둔다. 선은 행 제목 글자 시작에 맞춰 들여 넣고 오른쪽은 카드 끝까지
/// 긋는다(아이콘 줄을 가르지 않아 한 묶음으로 읽힌다).
///
/// 카드 모서리 밖으로 누름 물결이 새지 않게 모서리를 잘라 그린다. 그림자는
/// 없다(바탕 [AppColors.bgApp] 위 [AppColors.bgSurface] 명도 차이로 가른다).
///
/// ```dart
/// SettingsGroup(children: [
///   SettingsRow(icon: LucideIcons.target, title: '목표 설정', onTap: ...),
///   SettingsRow(icon: LucideIcons.bell, title: '알림 설정', onTap: ...),
/// ])
/// ```
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  /// 구분선 왼쪽 들여쓰기: 행 왼쪽 여백 + 아이콘 + 아이콘과 제목 사이.
  static const double dividerIndent =
      SettingsRow.leftPadding + AppSizes.iconMd + SettingsRow.iconGap;

  /// 설정 화면들(설정 첫 화면·앱 정보·문의)의 목록 여백. 셸 안에서는 아래에
  /// 메뉴바 + 기록 버튼 높이가, 탭 위로 띄운 화면에서는 홈 표시줄 높이가
  /// 더해진다(`ListView`에 `padding`을 직접 주면 저절로 더해지지 않는다).
  static EdgeInsets listPadding(BuildContext context) => EdgeInsets.fromLTRB(
    AppSpacing.screenHorizontal,
    AppSpacing.xxs,
    AppSpacing.screenHorizontal,
    AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
  );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SettingsDivider(),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// [SettingsGroup] 행 사이의 1px 선. 묶음이 그린다(직접 쓰지 않는다).
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: SettingsGroup.dividerIndent),
      child: SizedBox(height: 1, child: ColoredBox(color: AppColors.divider)),
    );
  }
}

/// 설정 묶음의 한 행: 왼쪽 아이콘, 제목(과 부제), 오른쪽 값 글자와 꺾쇠.
///
/// - 최소 높이 [AppSizes.settingsRowMinHeight](56). 글자를 키우면 행이 늘어나고
///   제목·부제는 줄을 바꾼다(말줄임하지 않는다).
/// - [onTap]이 null이면 누를 수 없고 꺾쇠도 그리지 않는다(값만 보이는 행).
/// - [showChevron]을 끄면 누를 수 있어도 꺾쇠를 두지 않는다. 다른 화면으로
///   가지 않고 그 자리에서 동작하는 행(불꽃이 안내 다시 보기)에 쓴다.
/// - [value]는 오른쪽 값 글자(앱 정보의 버전 등).
///
/// [SettingsGroup] 안에 둔다(누름 물결을 묶음 카드가 그린다).
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.infoSubtitle = false,
    this.value,
    this.onTap,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// [subtitle]이 설명이 아니라 지금 상태나 담긴 내용("내 알림 2개")이면 true.
  /// 정보 글자라 semibold 로 쓴다. 설명이면 medium 이다.
  final bool infoSubtitle;
  final String? value;
  final VoidCallback? onTap;
  final bool showChevron;

  /// 행 왼쪽 여백 / 오른쪽 여백 / 아이콘과 제목 사이.
  static const double leftPadding = AppSpacing.md;
  static const double rightPadding = AppSpacing.sm;
  static const double iconGap = AppSpacing.sm;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final value = this.value;
    final chevron = showChevron && onTap != null;
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.settingsRowMinHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              leftPadding,
              AppSpacing.sm,
              rightPadding,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: AppSizes.iconMd,
                  color: AppColors.brandPrimary,
                ),
                const SizedBox(width: iconGap),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        keepAll(title),
                        semanticsLabel: title,
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textStrong,
                          fontWeight: AppFontWeight.bold,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          keepAll(subtitle),
                          semanticsLabel: subtitle,
                          style: AppTextStyles.small.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: infoSubtitle
                                ? AppFontWeight.semibold
                                : AppFontWeight.medium,
                            height: AppLineHeight.normal,
                          ),
                        ),
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  // 값은 폭을 나눠 갖지 않는다. Flexible 로 두면 제목(Expanded)과
                  // 남은 폭을 반씩 나눠, 값이 짧아도 제목이 절반 폭에서 줄을 바꾸고
                  // 값이 행 가운데쯤에 붙는다.
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSizes.settingsRowValueMaxWidth,
                    ),
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: AppFontWeight.semibold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                if (chevron) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  const Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconSm,
                    color: AppColors.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
