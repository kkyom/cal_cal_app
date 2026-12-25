import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'menu_pill.dart';

/// [RecordMenu] 의 선택지 하나.
class RecordMenuItem {
  const RecordMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = AppColors.brandPrimary,
    this.iconFace = AppColors.brandPrimaryTint,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// 원 아이콘의 아이콘색·면색. 선택지마다 다르다(`AppColors.recordMenu*`).
  final Color iconColor;
  final Color iconFace;
}

/// 기록 버튼(+)을 누르면 버튼 위로 펼쳐지는 선택지.
///
/// 셸이 본문 위에 겹쳐 둔다(`Stack` 의 본문 다음 자식). 열리면 옅은 덮개가 내용을
/// 가리고, 선택지가 기록 버튼 바로 위부터 차례로 올라온다. 하단 메뉴바와 기록
/// 버튼은 덮개 위에 그대로 남는다. 덮개를 누르면 [onDismiss] 로 닫는다.
///
/// 기록 버튼 위에 놓이도록 아래 안전 영역만큼 띄운다. 셸 본문에서는 그 값이
/// 하단 메뉴바와 기록 버튼의 높이다(`AppTabBar`).
class RecordMenu extends StatefulWidget {
  const RecordMenu({
    super.key,
    required this.open,
    required this.items,
    required this.onDismiss,
    this.notices = const [],
  });

  final bool open;

  /// 위에서 아래 순서. 마지막 것이 기록 버튼에 가장 가깝다.
  final List<RecordMenuItem> items;

  final VoidCallback onDismiss;

  /// 선택지 위에 두는 안내 줄(기록될 날짜, 남은 사진 인식 횟수). [RecordMenuNotice].
  final List<Widget> notices;

  @override
  State<RecordMenu> createState() => _RecordMenuState();
}

class _RecordMenuState extends State<RecordMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.recordMenu,
    value: widget.open ? 1 : 0,
  );

  @override
  void didUpdateWidget(RecordMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    // 동작 줄이기가 켜져 있으면 움직이지 않고 바로 펼치거나 접는다.
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 아래에서 [fromBottom] 번째(0 = 기록 버튼에 가장 가까운 것)가 얼마나
  /// 나타났는지(0~1). 가까운 것부터 조금씩 먼저 출발한다.
  double _entrance(int fromBottom, int count) {
    final start = count <= 1
        ? 0.0
        : AppMotion.recordMenuStagger * fromBottom / (count - 1);
    final end = start + (1 - AppMotion.recordMenuStagger);
    return Interval(start, end, curve: AppMotion.settle)
        .transform(_controller.value);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (_controller.isDismissed) return const SizedBox.shrink();

        // 안내 줄 묶음이 맨 위 한 줄, 그 아래로 선택지. 안내가 비어도(오늘 기록,
        // 횟수 조회 전) 간격이 남지 않게 안내 줄은 자기 아래 여백을 직접 갖는다.
        final count = widget.items.length + 1;
        return Stack(
          children: [
            Positioned.fill(
              // 덮개 밑의 탭 내용은 읽기 도구에서도 가린다.
              child: BlockSemantics(
                child: Semantics(
                  button: true,
                  label: '닫기',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDismiss,
                    child: Opacity(
                      opacity: AppMotion.settle.transform(_controller.value),
                      child: const ColoredBox(color: AppColors.scrimMenu),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      // 하단 메뉴바와 같은 폭 안에서 오른쪽 끝(기록 버튼 위)에 맞춘다.
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Align(
                        alignment: Alignment.bottomRight,
                        // 작은 폰에서 글자를 아주 키우면 안내 줄과 선택지가 화면 높이를 넘는다.
                        // 그때만 메뉴 전체를 비율대로 줄여 맞춘다(들어가면 그대로).
                        child: _ScaleDownToFit(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              _Rising(
                                shown: _entrance(count - 1, count),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: widget.notices,
                                ),
                              ),
                              for (var i = 0; i < widget.items.length; i++) ...[
                                if (i > 0) const SizedBox(height: AppSpacing.sm),
                                _Rising(
                                  shown: _entrance(
                                    widget.items.length - 1 - i,
                                    count,
                                  ),
                                  child: MenuPill(
                                    icon: widget.items[i].icon,
                                    label: widget.items[i].label,
                                    onTap: widget.items[i].onTap,
                                    iconColor: widget.items[i].iconColor,
                                    iconFace: widget.items[i].iconFace,
                                    floating: true,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 아래에서 조금 올라오며 나타난다. [shown] 은 0(안 보임)~1(제자리).
class _Rising extends StatelessWidget {
  const _Rising({required this.shown, required this.child});

  final double shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset(0, (1 - shown) * AppMotion.recordMenuRise),
        child: child,
      ),
    );
  }
}

/// 선택지 위의 안내 한 줄(작은 흰 알약). 덮개 밑으로 내용이 옅게 비쳐서, 글자만
/// 두면 겹쳐 읽기 어렵다. 글자는 선택지 이름과 같은 진한 색이고, [strong] 이면
/// 남색 더 굵은 글자(기록될 날짜처럼 꼭 봐야 하는 것)라 두 줄이 갈린다.
class RecordMenuNotice extends StatelessWidget {
  const RecordMenuNotice(this.text, {super.key, this.strong = false});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // 아래 여백은 다음 줄(안내나 첫 선택지)과의 간격이다.
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: AppColors.divider),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          child: Text(
            text,
            style: AppTextStyles.small.copyWith(
              color: strong ? AppColors.brandPrimary : AppColors.textStrong,
              fontWeight:
                  strong ? AppFontWeight.heavy : AppFontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

/// 자리가 모자랄 때만 [child] 전체를 비율대로 줄인다. 들어가면 크기·자리 그대로다.
///
/// 스크롤로 감싸지 않는 것은 스크롤 뷰가 바깥을 잘라, 평소에도 알약의 그림자와
/// 아래에서 올라오는 움직임이 잘리기 때문이다. [FittedBox]는 자식에게 폭 제한을
/// 주지 않아 [MenuPill]의 글자(`Flexible`)가 깨지므로, 쓸 수 있는 폭은 그대로 준다.
class _ScaleDownToFit extends StatelessWidget {
  const _ScaleDownToFit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth),
          child: child,
        ),
      ),
    );
  }
}
