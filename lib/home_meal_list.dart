import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kLongPressTimeout, kPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'models.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

// 홈 식단 기록 목록의 조각들(Figma 15절 A·E-A·P·M2·D).
//
// - [MealCard]: 식사 한 줄. 누르면 줄어들고, 메뉴가 있는 카드는 길게 누르면
//   햅틱과 함께 [MealCard.onLongPress] 를 부른다.
// - [MealAddButton]: 목록 끝 '간식 추가' 점선 칸.
// - [showMealMenu]: 누른 카드 바로 아래에 뜨는 '이름 바꾸기'·'삭제' 알약.
// - [ReorderSlotHaptics]: 순서 바꾸기에서 끄는 카드의 자리가 바뀔 때마다 햅틱.

/// 식사 카드 왼쪽 아이콘. 아침·점심·저녁은 시간대 그림, 추가한 식사(간식)는 쿠키.
IconData mealIconFor(MealEntry meal) {
  if (!meal.isFixed) return LucideIcons.cookie;
  return switch (meal.name) {
    '아침' => LucideIcons.sunrise,
    '점심' => LucideIcons.sun,
    '저녁' => LucideIcons.moon,
    _ => LucideIcons.utensils,
  };
}

/// 이름 아래 한 줄: 담은 음식 요약. 셋 이상이면 첫 음식 + "외 N개".
String mealFoodSummary(MealEntry meal) {
  final foods = meal.foods;
  return switch (foods.length) {
    0 => '아직 기록이 없어요',
    1 => foods[0].name,
    2 => '${foods[0].name}, ${foods[1].name}',
    _ => '${foods[0].name} 외 ${foods.length - 1}개',
  };
}

/// [word] 뒤에 목적격 조사(을/를)를 붙인다. 끝 글자가 한글·숫자가 아니면
/// 받침을 알 수 없어 "을(를)"로 둔다.
String withObjectParticle(String word) {
  final trimmed = word.trimRight();
  if (trimmed.isEmpty) return word;
  final last = trimmed.runes.last;
  bool? hasFinal;
  if (last >= 0xAC00 && last <= 0xD7A3) {
    hasFinal = (last - 0xAC00) % 28 != 0;
  } else if (last >= 0x30 && last <= 0x39) {
    // 영 일 이 삼 사 오 육 칠 팔 구: 받침이 있는 숫자.
    hasFinal = const [
      true, true, false, true, false, false, true, true, true, false, //
    ][last - 0x30];
  }
  return switch (hasFinal) {
    true => '$trimmed을',
    false => '$trimmed를',
    null => '$trimmed을(를)',
  };
}

/// 홈 식단 기록의 식사 한 줄(Figma 15절 A).
///
/// 흰 카드에 식사별 아이콘, 이름과 음식 요약, 먹은 kcal, 오른쪽 끝(꺾쇠 또는
/// 순서 바꾸기 손잡이)을 둔다. 누르는 동안 줄어들며 면이 [AppColors.bgPressed]
/// 로 바뀐다. 길게 누르기가 되는 카드([onLongPress])는 판정 시간 동안
/// [AppMotion.pressScale] 까지 천천히 줄고, 다 줄어드는 순간 햅틱과 함께 메뉴를
/// 연다(Figma 15절 P).
class MealCard extends StatefulWidget {
  const MealCard({
    super.key,
    required this.meal,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.lifted = false,
  });

  final MealEntry meal;

  /// 짧게 눌렀을 때(음식 검색 열기). [onLongPress] 와 함께 null 이면 누름
  /// 반응도 없다(순서 바꾸기 중).
  final VoidCallback? onTap;

  /// 길게 눌렀을 때. 카드의 화면 위치를 넘긴다(메뉴를 그 아래에 띄운다). null
  /// 이면 길게 눌러도 아무것도 없어, 누를 때 끝까지 줄지 않는다.
  final ValueChanged<Rect>? onLongPress;

  /// 오른쪽 끝. 비우면 꺾쇠, 순서 바꾸기 중에는 손잡이([MealDragHandle]).
  final Widget? trailing;

  /// 순서 바꾸기에서 끌려 떠 있는 카드. 남색 테두리를 두른다(Figma 15절 E-A).
  final bool lifted;

  @override
  State<MealCard> createState() => _MealCardState();
}

class _MealCardState extends State<MealCard>
    with SingleTickerProviderStateMixin {
  /// 누름이 정해진 순간(onTapDown, 닿은 뒤 [kPressTimeout])부터 길게 누르기
  /// 판정([kLongPressTimeout])까지. 이 동안 끝까지 줄어 메뉴가 뜨는 순간과 맞는다.
  static final Duration _hold = kLongPressTimeout - kPressTimeout;

  /// 0 = 그대로, 1 = 끝까지 눌림.
  late final AnimationController _press = AnimationController(vsync: this);

  /// 동작 줄이기 설정. 누름 취소(onTapCancel)는 카드가 트리에서 빠지는 중에도
  /// 올 수 있어, 그때 context 로 찾지 않도록 미리 받아 둔다.
  bool _reduceMotion = false;

  bool get _interactive => widget.onTap != null || widget.onLongPress != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(MealCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_interactive) _press.value = 0;
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  TickerFuture _animateTo(double target, Duration duration, Curve curve) {
    // 동작 줄이기: 움직이지 않고 바로 그 모양이 된다.
    if (_reduceMotion) {
      _press.value = target;
      return TickerFuture.complete();
    }
    return _press.animateTo(target, duration: duration, curve: curve);
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.onLongPress != null) {
      _animateTo(1, _hold, AppMotion.hold);
    } else {
      _animateTo(AppMotion.pressTap, AppMotion.pressIn, AppMotion.settle);
    }
  }

  void _onTapUp(TapUpDetails _) {
    // 빨리 떼도 눌렸다는 게 보이도록 짧은 누름 정도까지는 갔다가 돌아온다.
    if (_press.value < AppMotion.pressTap) {
      _animateTo(
        AppMotion.pressTap,
        AppMotion.pressIn,
        AppMotion.settle,
      ).whenCompleteOrCancel(_release);
    } else {
      _release();
    }
  }

  void _release() {
    if (!mounted) return;
    _animateTo(0, AppMotion.pressRelease, AppMotion.settle);
  }

  void _onLongPress() {
    // 길게 누르기가 되기 직전에 탭이 취소돼(onTapCancel) 이미 돌아오는 중이다.
    unawaited(HapticFeedback.mediumImpact());
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    widget.onLongPress?.call(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    final card = AnimatedBuilder(
      animation: _press,
      builder: (context, child) {
        final t = _press.value;
        return Transform.scale(
          scale: 1 - (1 - AppMotion.pressScale) * t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.lerp(AppColors.bgSurface, AppColors.bgPressed, t),
              borderRadius: radius,
            ),
            child: child,
          ),
        );
      },
      child: widget.lifted
          ? DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: AppColors.brandPrimary,
                  width: AppSizes.mealDragBorder,
                ),
              ),
              child: _content(),
            )
          : _content(),
    );
    return MergeSemantics(
      child: Semantics(
        button: _interactive,
        onLongPressHint: widget.onLongPress == null ? null : '메뉴 열기',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _interactive ? _onTapDown : null,
          onTapUp: _interactive ? _onTapUp : null,
          onTapCancel: _interactive ? _release : null,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress == null ? null : _onLongPress,
          child: card,
        ),
      ),
    );
  }

  Widget _content() {
    final meal = widget.meal;
    final empty = meal.foods.isEmpty;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.mealCardMinHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          // 손잡이는 48 누름 칸이 여백을 대신한다.
          widget.trailing == null ? AppSpacing.sm : AppSpacing.xxs,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: AppSizes.mealIconTile,
              height: AppSizes.mealIconTile,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.bgIconTile,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                mealIconFor(meal),
                size: AppSizes.iconSm,
                color: AppColors.textStrong,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    meal.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyStrong.copyWith(
                      color: AppColors.textStrong,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mealFoodSummary(meal),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.small.copyWith(
                      color: empty
                          ? AppColors.textMuted
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (!empty) ...[
              const SizedBox(width: AppSpacing.xs),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: meal.kcal.toStringAsFixed(0),
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.textStrong,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                    TextSpan(
                      text: ' kcal',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(width: AppSpacing.xxs),
            widget.trailing ??
                const Icon(
                  LucideIcons.chevronRight,
                  size: AppSizes.iconSm,
                  color: AppColors.textMuted,
                ),
          ],
        ),
      ),
    );
  }
}

/// 순서 바꾸기 중 식사 카드 오른쪽 끝의 손잡이 그림(48 누름 칸).
/// 끌기는 카드 전체를 감싼 `ReorderableDragStartListener` 가 받는다.
class MealDragHandle extends StatelessWidget {
  const MealDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: AppSizes.minTouch,
      child: Center(
        child: Icon(
          LucideIcons.gripVertical,
          size: AppSizes.iconMd,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}

/// 식사 목록 끝 '간식 추가' 점선 칸(Figma 15절 A).
class MealAddButton extends StatelessWidget {
  const MealAddButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return CustomPaint(
      foregroundPainter: const _DashedBorderPainter(),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.mealAddSlotHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    LucideIcons.plus,
                    size: AppSizes.iconSm,
                    color: AppColors.brandPrimary,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Flexible(
                    child: Text(
                      '간식 추가',
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.brandPrimary,
                      ),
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

/// 둥근 사각형 점선 테두리. 선은 칸 안쪽에 그린다.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppSizes.mealAddSlotBorder;
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2),
      const Radius.circular(AppRadius.lg - width / 2),
    );
    final paint = Paint()
      ..color = AppColors.brandPrimary45
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = math.min(start + AppSizes.mealAddSlotDash, metric.length);
        canvas.drawPath(metric.extractPath(start, end), paint);
        start = end + AppSizes.mealAddSlotDashGap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}

/// 식사 메뉴에서 고른 것.
enum MealMenuAction { rename, delete }

/// 길게 누른 식사 카드 바로 아래에 '이름 바꾸기'·'삭제' 알약을 띄운다(Figma
/// 15절 M2). 나머지 화면은 밝은 덮개([AppColors.scrimMenu])로 가리고, 누른
/// 카드([anchor] 자리)는 덮개 위에 그대로 둔다. 아래에 자리가 모자라면 카드
/// 위에 띄운다. 덮개·카드를 누르거나 뒤로 가면 null.
///
/// 대화창 경로(`RawDialogRoute`)라 닫혀도 말풍선 문구를 넘기지 않는다.
Future<MealMenuAction?> showMealMenu(
  BuildContext context, {
  required Rect anchor,
  required MealEntry meal,
}) {
  return showGeneralDialog<MealMenuAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: AppColors.scrimMenu,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.mealMenu,
    // 덮개만 옅어지며 깔리고, 카드는 처음부터 그 자리에 있다. 알약은 페이지가 직접
    // 나타나게 한다.
    transitionBuilder: (context, animation, secondaryAnimation, child) => child,
    pageBuilder: (context, animation, _) =>
        _MealMenuPage(anchor: anchor, meal: meal, animation: animation),
  );
}

class _MealMenuPage extends StatelessWidget {
  const _MealMenuPage({
    required this.anchor,
    required this.meal,
    required this.animation,
  });

  final Rect anchor;
  final MealEntry meal;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final shown = CurvedAnimation(parent: animation, curve: AppMotion.settle);
    // 대화창 경로에는 Material 이 없어, 감싸지 않으면 카드 글자가 기본 글자
    // 모양(노란 두 줄 밑줄)으로 그려진다.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: anchor,
            child: ExcludeSemantics(
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: MealCard(meal: meal),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _BesideAnchorLayout(
                anchor: anchor,
                padding: MediaQuery.paddingOf(context),
              ),
              child: FadeTransition(
                opacity: shown,
                child: ScaleTransition(
                  alignment: Alignment.topLeft,
                  scale: Tween<double>(
                    begin: AppMotion.mealMenuFromScale,
                    end: 1,
                  ).animate(shown),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MenuPill(
                        icon: LucideIcons.pencil,
                        label: '이름 바꾸기',
                        onTap: () =>
                            Navigator.pop(context, MealMenuAction.rename),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      MenuPill(
                        icon: LucideIcons.trash2,
                        label: '삭제',
                        tone: MenuPillTone.danger,
                        onTap: () =>
                            Navigator.pop(context, MealMenuAction.delete),
                      ),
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

/// 알약 묶음을 카드 바로 아래(모자라면 바로 위)에 카드 왼쪽 끝을 맞춰 놓는다.
class _BesideAnchorLayout extends SingleChildLayoutDelegate {
  const _BesideAnchorLayout({required this.anchor, required this.padding});

  final Rect anchor;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(anchor.width, constraints.maxHeight));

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
    return Offset(anchor.left, y);
  }

  @override
  bool shouldRelayout(_BesideAnchorLayout oldDelegate) =>
      anchor != oldDelegate.anchor || padding != oldDelegate.padding;
}

/// 끌기 중 놓일 자리(끌기 전 목록 기준 끼울 칸, `SliverReorderableList` 의
/// insert index)를 계산한다.
///
/// 프레임워크(`SliverReorderableListState._dragUpdateItems`, Flutter 3.44)의 세로·
/// 정방향 판정을 그대로 옮겼다. 끄는 카드의 위 끝이 다른 카드의 위쪽 절반에
/// 들어오면 그 앞으로, 아래 끝이 아래쪽 절반에 들어오면 그 뒤로 간다. [items] 는
/// 끌기 시작한 순간의 항목 자리(목록 순서), 다른 항목은 지금 [insertIndex] 에 맞게
/// 비켜 있다고 보고 잰다. [proxyTop] 은 끄는 카드의 지금 위 끝이다.
int reorderInsertIndex({
  required List<Rect> items,
  required int dragIndex,
  required int insertIndex,
  required double proxyTop,
}) {
  final gap = items[dragIndex].height;
  final proxyEnd = proxyTop + gap;
  var next = insertIndex;
  for (var i = 0; i < items.length; i++) {
    final double shift;
    if (insertIndex < dragIndex && i < dragIndex && i >= insertIndex) {
      shift = gap;
    } else if (insertIndex > dragIndex && i > dragIndex && i < insertIndex) {
      shift = -gap;
    } else {
      shift = 0;
    }
    final start = items[i].top + shift;
    final end = start + items[i].height;
    final middle = start + items[i].height / 2;
    if (i == dragIndex) {
      if (middle <= proxyEnd && proxyEnd <= end) next = dragIndex;
    } else if (start <= proxyTop && proxyTop <= middle) {
      next = i;
      break;
    } else if (middle <= proxyEnd && proxyEnd <= end) {
      next = i + 1;
      break;
    } else if (end < proxyTop && next < i + 1) {
      next = i + 1;
    } else if (proxyEnd < start && next > i) {
      next = i;
    }
  }
  return next;
}

/// 순서 바꾸기에서 끄는 카드가 다른 자리로 옮겨 갈 때마다 햅틱 '톡'
/// (`selectionClick`)을 낸다(Figma 15절 E-A).
///
/// 프레임워크는 놓일 자리가 바뀌는 순간을 알려 주지 않는다(`_insertIndex` 가
/// 비공개). 그래서 목록을 감싼 `Listener` 가 손가락 위치를 넘기고, 끌기 시작할
/// 때 잰 항목 자리로 같은 판정([reorderInsertIndex])을 따라 한다.
class ReorderSlotHaptics {
  ReorderSlotHaptics({VoidCallback? onSlotChanged})
    : _onSlotChanged = onSlotChanged ?? _click;

  static void _click() => unawaited(HapticFeedback.selectionClick());

  final VoidCallback _onSlotChanged;

  Offset? _down;
  List<Rect>? _items;
  int _drag = 0;
  int _insert = 0;

  /// 손가락이 닿은 곳에서 끄는 카드 위 끝까지의 거리.
  double _grab = 0;

  /// 손가락이 닿을 때. 끌기는 닿은 뒤 조금 움직여야 시작하므로 미리 받아 둔다.
  void pointerDown(Offset position) => _down = position;

  /// 끌기를 시작할 때(`onReorderStart`). [items] 는 그 순간의 항목 자리(화면
  /// 좌표, 목록 순서). 못 쟀으면 null 이고 이번 끌기에는 햅틱을 내지 않는다.
  void start(int index, List<Rect>? items) {
    final down = _down;
    if (items == null || down == null || index >= items.length) {
      _items = null;
      return;
    }
    _items = items;
    _drag = index;
    _insert = index;
    _grab = down.dy - items[index].top;
  }

  void pointerMove(Offset position) {
    final items = _items;
    if (items == null) return;
    final next = reorderInsertIndex(
      items: items,
      dragIndex: _drag,
      insertIndex: _insert,
      proxyTop: position.dy - _grab,
    );
    // 제자리를 가리키는 값은 둘(끄는 칸과 그 다음 칸)이라, 보이는 자리로 견준다.
    if (_slot(next) != _slot(_insert)) _onSlotChanged();
    _insert = next;
  }

  /// 끌기를 놓거나 취소할 때(`onReorderEnd`).
  void end() => _items = null;

  int _slot(int insert) => insert > _drag ? insert - 1 : insert;
}
