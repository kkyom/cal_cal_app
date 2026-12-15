import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'menu_pill.dart';

/// [showAnchoredMenu] 의 알약 묶음을 누른 자리의 어느 끝에 맞출지.
enum AnchoredMenuAlign {
  /// 누른 자리의 왼쪽 끝(홈 식사 메뉴).
  start,

  /// 누른 자리의 오른쪽 끝(마이 식단 제목 줄 '추가', 카드 '⋯').
  end,

  /// 누른 자리의 가운데(마이 식단 빈 상태의 '음식 추가').
  center,
}

/// [showAnchoredMenu] 의 선택지 한 줄. 고르면 [value] 로 닫힌다.
class AnchoredMenuItem<T> {
  const AnchoredMenuItem({
    required this.icon,
    required this.label,
    required this.value,
    this.tone = MenuPillTone.normal,
  });

  final IconData icon;
  final String label;
  final T value;
  final MenuPillTone tone;
}

/// 밝은 덮개([AppColors.scrimMenu]) 위, 누른 자리([anchor], 전역 좌표) 바로
/// 아래(자리가 모자라면 바로 위)에 [MenuPill] 묶음을 띄운다. 누른 것
/// ([anchorChild])은 덮개 위 그 자리에 그대로 그려 무엇을 눌렀는지 보이게 한다.
/// 버튼을 넘겨도 되며(켜진 색 그대로 보이게 `onPressed`는 null 이 아닌 것으로),
/// 덮개 위에서는 눌리지 않고 그 자리를 누르면 메뉴가 닫힌다.
///
/// 덮개·누른 것·뒤로 가기는 null. 알약은 그림자 없이 1px 선만 둔다(디자인 규칙
/// 0절 5: 그림자는 기록 메뉴의 알약만). 덮개는 [AppMotion.mealMenu] 동안 옅어지며
/// 깔리고, 알약 묶음은 맞춘 쪽 위 모서리에서 [AppMotion.mealMenuFromScale] 부터
/// 커지며 나타난다. 동작 줄이기에서는 바로 최종 값이다.
///
/// 대화창 경로(`RawDialogRoute`)라 홈에서 떴다 닫혀도 말풍선 문구를 넘기지
/// 않는다.
Future<T?> showAnchoredMenu<T>(
  BuildContext context, {
  required Rect anchor,
  required Widget anchorChild,
  required List<AnchoredMenuItem<T>> items,
  AnchoredMenuAlign align = AnchoredMenuAlign.start,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: AppColors.scrimMenu,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.mealMenu,
    // 덮개만 옅어지며 깔리고, 누른 것은 처음부터 그 자리에 있다. 알약은 페이지가
    // 직접 나타나게 한다.
    transitionBuilder: (context, animation, secondaryAnimation, child) => child,
    pageBuilder: (context, animation, _) => _AnchoredMenuPage<T>(
      anchor: anchor,
      anchorChild: anchorChild,
      items: items,
      align: align,
      animation: animation,
    ),
  );
}

class _AnchoredMenuPage<T> extends StatelessWidget {
  const _AnchoredMenuPage({
    required this.anchor,
    required this.anchorChild,
    required this.items,
    required this.align,
    required this.animation,
  });

  final Rect anchor;
  final Widget anchorChild;
  final List<AnchoredMenuItem<T>> items;
  final AnchoredMenuAlign align;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final shown = CurvedAnimation(parent: animation, curve: AppMotion.settle);
    final (scaleFrom, crossAxis) = switch (align) {
      AnchoredMenuAlign.start => (Alignment.topLeft, CrossAxisAlignment.start),
      AnchoredMenuAlign.end => (Alignment.topRight, CrossAxisAlignment.end),
      AnchoredMenuAlign.center => (
        Alignment.topCenter,
        CrossAxisAlignment.center,
      ),
    };
    // 대화창 경로에는 Material 이 없어, 감싸지 않으면 누른 것의 글자가 기본 글자
    // 모양(노란 두 줄 밑줄)으로 그려진다.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: anchor,
            // 누른 것이 버튼이어도 그 자리를 누르면 메뉴만 닫는다(버튼 동작을
            // 다시 하지 않는다).
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(context),
                child: IgnorePointer(child: anchorChild),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _BesideAnchorLayout(
                anchor: anchor,
                padding: MediaQuery.paddingOf(context),
                align: align,
              ),
              child: FadeTransition(
                opacity: shown,
                child: ScaleTransition(
                  alignment: scaleFrom,
                  scale: Tween<double>(
                    begin: AppMotion.mealMenuFromScale,
                    end: 1,
                  ).animate(shown),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: crossAxis,
                    children: [
                      for (final (i, item) in items.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpacing.xs),
                        MenuPill(
                          icon: item.icon,
                          label: item.label,
                          tone: item.tone,
                          onTap: () => Navigator.pop(context, item.value),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 알약 묶음을 누른 자리 바로 아래(모자라면 바로 위)에 [align] 쪽 끝을 맞춰
/// 놓는다. 화면 좌우 여백([AppSpacing.screenHorizontal]) 밖으로는 나가지 않는다.
class _BesideAnchorLayout extends SingleChildLayoutDelegate {
  const _BesideAnchorLayout({
    required this.anchor,
    required this.padding,
    required this.align,
  });

  final Rect anchor;
  final EdgeInsets padding;
  final AnchoredMenuAlign align;

  static const double _margin = AppSpacing.screenHorizontal;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = switch (align) {
      AnchoredMenuAlign.start => constraints.maxWidth - anchor.left - _margin,
      AnchoredMenuAlign.end => anchor.right - _margin,
      AnchoredMenuAlign.center => constraints.maxWidth - _margin * 2,
    };
    return BoxConstraints.loose(
      Size(math.max(0, maxWidth), constraints.maxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final below = anchor.bottom + AppSpacing.xs;
    final fitsBelow =
        below + childSize.height <=
        size.height - padding.bottom - AppSpacing.xs;
    final y = fitsBelow
        ? below
        : math.max(
            padding.top + AppSpacing.xs,
            anchor.top - AppSpacing.xs - childSize.height,
          );
    final x = switch (align) {
      AnchoredMenuAlign.start => anchor.left,
      AnchoredMenuAlign.end => anchor.right - childSize.width,
      AnchoredMenuAlign.center => math.min(
        math.max(_margin, anchor.center.dx - childSize.width / 2),
        math.max(_margin, size.width - _margin - childSize.width),
      ),
    };
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BesideAnchorLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      padding != oldDelegate.padding ||
      align != oldDelegate.align;
}
