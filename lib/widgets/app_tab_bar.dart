import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';

/// [AppTabBar] 의 칸 하나.
class AppTabBarItem {
  const AppTabBarItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

/// 하단 메뉴바: 내용 위에 뜬 흰 알약 바와, 그 위 오른쪽의 주황 기록 버튼.
///
/// 셸은 `Scaffold(extendBody: true, bottomNavigationBar: AppTabBar(...))` 로 둔다.
/// 본문이 바 밑까지 이어지고, 이 위젯 높이(기록 버튼 포함)가 본문의 아래 안전
/// 영역(`MediaQuery.padding.bottom`)이 된다. 탭 화면은 스크롤 아래 여백에 그 값을
/// 더해 마지막 줄을 기록 버튼 위로 올릴 수 있게 한다.
///
/// 바와 버튼 밖의 빈 자리는 누름을 받지 않고 밑의 내용으로 넘긴다.
///
/// 높이는 [heightFor] 하나로 정한다. 셸은 기록 버튼 몫을 뺀 값
/// (`showRecordButton: false`)을 `AppToastScope.bottomInset` 에 넘겨, 토스트가
/// 모든 탭에서 바 바로 위 12 에 뜨게 한다.
///
/// 기록 버튼은 [showRecordButton] 이 false 인 탭(설정)에서 숨는다. 숨겨도 버튼
/// 자리는 비워 둔 채 이 위젯 높이를 바꾸지 않는다: 높이가 바뀌면 [IndexedStack]
/// 에 남은 모든 탭의 아래 여백이 함께 바뀌어, 끝까지 내려 둔 탭의 스크롤이
/// 줄어든 끝으로 당겨졌다가 돌아와서 [recordButtonSpace] 만큼 어긋난다. 버튼을
/// 숨기는 탭만 아래 여백에서 [recordButtonSpace] 를 뺀다(셸이 한다).
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onTap,
    required this.onRecord,
    required this.recordLabel,
    this.recordOpen = false,
    this.showRecordButton = true,
    this.recordButtonKey,
  });

  final List<AppTabBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  /// 기록 버튼(+)을 눌렀을 때.
  final VoidCallback onRecord;

  /// 기록 버튼의 이름. 글자 없이 + 만 보이므로 읽기 도구와 길게 누름 안내에 쓴다.
  /// 메뉴가 펼쳐져 있으면 셸이 "닫기"를 넘긴다.
  final String recordLabel;

  /// 기록 버튼 메뉴(`RecordMenu`)가 펼쳐져 있는지. 펼쳐지면 + 가 × 로 돈다.
  final bool recordOpen;

  /// 기록 버튼을 보일지. false 면 버튼이 줄며 사라지고(동작 줄이기에서는 바로)
  /// 누름·읽기 도구에서 빠진다. 버튼 자리는 그대로 비워 둔다.
  final bool showRecordButton;

  /// 기록 버튼 자리에 다는 키. 불꽃이 안내가 버튼 자리를 읽는다. 크기가 변하는
  /// 버튼이 아니라 늘 같은 크기의 자리에 달아, 나타나는 도중에도 자리가 같다.
  final Key? recordButtonKey;

  static const TextStyle _labelStyle = TextStyle(
    fontSize: AppFontSize.caption,
    height: AppLineHeight.normal,
  );

  /// 아이콘과 레이블 사이. 간격 토큰(4 배수)보다 좁아 여기에 둔다.
  static const double _iconLabelGap = 2;

  /// 바 안쪽 여백(선택 알약과 바 테두리 사이).
  static const double _barPadding = AppSpacing.xxs;

  /// 기록 버튼과 바 사이.
  static const double _recordGap = AppSpacing.sm;

  /// 안전 영역이 없을 때 바 아래 여백.
  static const double _bottomGap = AppSpacing.xs;

  /// 홈 막대 같은 아래 안전 영역이 있을 때, 바가 그 영역 안으로 내려앉는 깊이.
  /// 안전 영역(아이폰 34)을 다 비우면 바 밑이 떠 보여, 홈 막대(아래에서 약 13)
  /// 위까지만 비운다.
  static const double _safeAreaOverlap = AppSpacing.sm;

  /// 화면 아래 끝에서 바 밑까지. 안전 영역이 있으면 그 안으로 [_safeAreaOverlap]
  /// 만큼 내려가고, 없으면 [_bottomGap] 만 둔다.
  static double _bottomPaddingFor(double safeBottom) =>
      math.max(safeBottom - _safeAreaOverlap, _bottomGap);

  /// 태블릿에서 바가 본문(ResponsiveContent 기본 560)보다 넓어지지 않게 한다.
  static const double _maxWidth = 560;

  static double _itemHeightFor(TextScaler textScaler) {
    final labelHeight =
        textScaler.scale(AppFontSize.caption) * AppLineHeight.normal;
    final content = AppSpacing.xxs +
        AppSizes.iconNav +
        _iconLabelGap +
        labelHeight +
        AppSpacing.xxs;
    return math.max(AppSizes.tabBarItemMinHeight, content);
  }

  /// 기록 버튼 몫: 버튼 + 바와의 사이. 버튼을 숨기는 탭은 아래 여백에서 이만큼
  /// 뺀다.
  static const double recordButtonSpace = AppSizes.recordButton + _recordGap;

  /// 전체 높이에서 아래 안전 영역([safeBottom])을 뺀 값: 기록 버튼 + 사이 + 바
  /// + 바 아래 여백 - 안전 영역. 글자를 키우면 레이블 줄 높이만큼 늘어나므로,
  /// 화면 상태(글자 배율·안전 영역)만으로 계산해 토스트 위치와 어긋나지 않게 한다.
  ///
  /// [showRecordButton] 이 false 면 보이는 높이(바까지)로, [recordButtonSpace]
  /// 를 뺀다. 이 위젯이 차지하는 높이는 버튼을 숨겨도 기본값 그대로다.
  static double heightFor(
    TextScaler textScaler, {
    required double safeBottom,
    bool showRecordButton = true,
  }) =>
      (showRecordButton ? recordButtonSpace : 0) +
      _barPadding * 2 +
      _itemHeightFor(textScaler) +
      _bottomPaddingFor(safeBottom) -
      safeBottom;

  @override
  Widget build(BuildContext context) {
    final itemHeight = _itemHeightFor(MediaQuery.textScalerOf(context));
    final recordMotion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.recordMenu;
    // 아래 안전 영역은 SafeArea 로 통째 비우지 않고 [_bottomPaddingFor] 로 줄여
    // 비운다. 좌우 안전 영역(가로 화면의 노치)은 그대로 비킨다.
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          _bottomPaddingFor(MediaQuery.paddingOf(context).bottom),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  // 버튼 자리. 버튼을 숨겨도 남아 바 높이가 탭마다 같다.
                  child: SizedBox.square(
                    key: recordButtonKey,
                    dimension: AppSizes.recordButton,
                    // 사라지는 동안에도 누름·읽기 도구에서 바로 뺀다.
                    child: IgnorePointer(
                      ignoring: !showRecordButton,
                      child: ExcludeSemantics(
                        excluding: !showRecordButton,
                        child: AnimatedSwitcher(
                          duration: recordMotion,
                          switchInCurve: AppMotion.settle,
                          switchOutCurve: AppMotion.settle,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: AppMotion.recordButtonHiddenScale,
                                end: 1,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                          child: showRecordButton
                              ? _RecordButton(
                                  label: recordLabel,
                                  open: recordOpen,
                                  onTap: onRecord,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: _recordGap),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.bgSurface,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: AppColors.divider),
                    boxShadow: AppShadows.floatingBar,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: const EdgeInsets.all(_barPadding),
                      child: SizedBox(
                        height: itemHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < items.length; i++)
                              Expanded(
                                child: _TabItem(
                                  item: items[i],
                                  selected: i == selectedIndex,
                                  onTap: () => onTap(i),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
    final Color color =
        selected ? AppColors.brandPrimary : AppColors.textSecondary;

    return MergeSemantics(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          // 선택한 칸은 옅은 남색 알약이 아이콘과 글자를 함께 감싼다.
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? AppColors.brandPrimaryTint : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, size: AppSizes.iconNav, color: color),
                const SizedBox(height: AppTabBar._iconLabelGap),
                // 칸 폭(360폭에서 80)보다 레이블이 길어지면(글자 확대) 한 줄을
                // 유지한 채 칸에 맞춰 줄인다.
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.label,
                      maxLines: 1,
                      style: AppTabBar._labelStyle.copyWith(
                        color: color,
                        fontWeight: selected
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
      ),
    );
  }
}

/// 바 위에 뜬 주황 원. 화면을 바꾸지 않고 기록 메뉴만 펼치고 접는다.
class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.label,
    required this.open,
    required this.onTap,
  });

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.recordButton,
              shape: BoxShape.circle,
              boxShadow: AppShadows.floatingButton,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: SizedBox.square(
                  dimension: AppSizes.recordButton,
                  // 펼치면 + 가 45도 돌아 × 가 된다. 동작 줄이기에서는 바로 바뀐다.
                  child: AnimatedRotation(
                    turns: open ? 0.125 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : AppMotion.recordMenu,
                    curve: AppMotion.settle,
                    child: const Icon(
                      LucideIcons.plus,
                      size: AppSizes.iconLg,
                      color: AppColors.onRecordButton,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
