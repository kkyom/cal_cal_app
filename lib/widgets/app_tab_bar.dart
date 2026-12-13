import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// [AppTabBar] 의 칸 하나.
class AppTabBarItem {
  const AppTabBarItem({
    required this.icon,
    required this.label,
    this.isAction = false,
  });

  final IconData icon;
  final String label;

  /// 화면을 바꾸지 않고 동작만 하는 칸(가운데 "기록"). 늘 채운 남색 알약으로
  /// 그리고, 선택된 칸이 되지 않는다.
  final bool isAction;
}

/// 하단 메뉴바. 평면(그림자 없이 위쪽 1px 구분선), 아래 안전 영역은 바가 채운다.
///
/// 높이는 [heightFor] 하나로 정한다. 셸은 같은 값을 `AppToastScope.bottomInset`
/// 에 넘겨 토스트가 바 위 12 에 뜨게 한다.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onTap,
  });

  final List<AppTabBarItem> items;

  /// 선택된 칸. 동작 칸([AppTabBarItem.isAction])의 번호를 넘겨도 선택으로 그리지 않는다.
  final int selectedIndex;
  final ValueChanged<int> onTap;

  static const TextStyle _labelStyle = TextStyle(
    fontSize: AppFontSize.caption,
    height: AppLineHeight.normal,
  );

  /// 안전 영역을 뺀 바 높이(윗선 1px 포함). 글자를 키우면 레이블 줄 높이만큼
  /// 늘어나므로, 화면 상태(글자 배율)만으로 계산해 토스트 위치와 어긋나지 않게 한다.
  static double heightFor(TextScaler textScaler) {
    final labelHeight =
        textScaler.scale(AppFontSize.caption) * AppLineHeight.normal;
    final content = AppSpacing.xxs +
        AppSizes.tabIndicatorHeight +
        AppSpacing.xxs +
        labelHeight +
        AppSpacing.xxs;
    return _dividerWidth + math.max(AppSizes.tabBarItemMinHeight, content);
  }

  static const double _dividerWidth = 1;

  @override
  Widget build(BuildContext context) {
    final itemHeight =
        heightFor(MediaQuery.textScalerOf(context)) - _dividerWidth;
    return Material(
      color: AppColors.bgSurface,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.divider, width: _dividerWidth),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: SizedBox(
              height: itemHeight,
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _TabItem(
                        item: items[i],
                        selected: !items[i].isAction && i == selectedIndex,
                        onTap: () => onTap(i),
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

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AppTabBarItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool action = item.isAction;
    final Color pillColor = action
        ? AppColors.brandPrimary
        : selected
            ? AppColors.brandPrimaryTint
            : Colors.transparent;
    final Color iconColor = action
        ? AppColors.textOnDark
        : selected
            ? AppColors.brandPrimary
            : AppColors.textSecondary;
    final bool strong = action || selected;

    return MergeSemantics(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: AppSizes.tabIndicatorWidth,
                height: AppSizes.tabIndicatorHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Icon(item.icon, size: AppSizes.iconNav, color: iconColor),
              ),
              const SizedBox(height: AppSpacing.xxs),
              // 칸 폭(360폭에서 약 69)보다 레이블이 길어지면(글자 확대) 한 줄을
              // 유지한 채 칸에 맞춰 줄인다.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    style: AppTabBar._labelStyle.copyWith(
                      color: strong
                          ? AppColors.brandPrimary
                          : AppColors.textSecondary,
                      fontWeight: strong
                          ? AppFontWeight.bold
                          : AppFontWeight.regular,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
