import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../flame_status.dart';
import '../theme/theme.dart';
import 'flame_mascot.dart';
import 'keep_all.dart';

/// 말풍선과 불꽃이를 짚는 곳의 어디에 둘지.
enum HomeGuidePlacement {
  /// 짚는 곳 아래에 말풍선과 불꽃이를 나란히 둔다(자리가 없으면 위).
  below,

  /// 짚는 곳 왼쪽에 불꽃이가 서고 말풍선은 그 위에 둔다(화면 오른쪽 아래 버튼).
  beside,
}

/// 불꽃이 안내의 한 단계: 화면의 한 곳만 뚫어 보이고 말풍선으로 설명한다.
class HomeGuideStep {
  const HomeGuideStep({
    required this.target,
    required this.text,
    required this.holePadding,
    this.holeRadius,
    this.placement = HomeGuidePlacement.below,
  });

  /// 짚을 위젯에 단 키. 구멍 자리는 이 위젯의 실제 자리에서 읽는다.
  final GlobalKey target;

  /// 말풍선 문구. 짧은 두 문장은 문장 사이에 `\n`을 둔다.
  final String text;

  /// 구멍이 짚는 위젯보다 사방으로 얼마나 큰지.
  final double holePadding;

  /// 구멍 모서리. 비우면 알약·원(짧은 변의 절반)이다.
  final double? holeRadius;

  final HomeGuidePlacement placement;
}

/// 불꽃이 안내: 화면 전체를 덮고 [step]이 짚는 곳만 뚫어 보인다.
///
/// 셸이 화면 맨 위 층에 둔다(하단 메뉴바까지 덮는다). 구멍 자리는 좌표를 적어
/// 두지 않고 [HomeGuideStep.target] 위젯의 자리를 프레임마다 다시 읽으므로, 화면
/// 크기·글자 크기·안전 영역이 달라도 맞는다. 단계가 바뀌면 구멍이 다음 자리로
/// 옮겨 간다.
///
/// 말풍선에 버튼은 없다. 화면 어디를 눌러도(말풍선·뚫린 곳 포함) [onNext],
/// 마지막 단계([last])에서는 [onClose]이고, 그때마다 약한 햅틱(`lightImpact`)을
/// 한 번 낸다. 뚫린 곳의 버튼(목표·기록)도 누름을 받지 못해 동작하지 않는다.
class HomeGuideOverlay extends StatefulWidget {
  const HomeGuideOverlay({
    super.key,
    required this.step,
    required this.last,
    required this.onNext,
    required this.onClose,
  });

  final HomeGuideStep step;

  /// 마지막 단계인지. 누르면 [onNext] 대신 [onClose]다.
  final bool last;

  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  State<HomeGuideOverlay> createState() => _HomeGuideOverlayState();
}

class _HomeGuideOverlayState extends State<HomeGuideOverlay> {
  /// 짚는 위젯의 자리(이 덮개 기준). 첫 프레임 뒤에 읽는다.
  Rect? _target;

  void _measure() {
    if (!mounted) return;
    final own = context.findRenderObject();
    final target = widget.step.target.currentContext?.findRenderObject();
    Rect? rect;
    if (own is RenderBox &&
        target is RenderBox &&
        target.attached &&
        target.hasSize) {
      rect = target.localToGlobal(Offset.zero, ancestor: own) & target.size;
    }
    if (rect != _target) setState(() => _target = rect);
  }

  /// 한 단계를 넘긴다(마지막이면 끝낸다). 약한 햅틱 한 번과 함께라, 세 단계를
  /// 끝까지 보면 세 번 울린다. 뒤로 가기는 셸이 바로 끝내고 울리지 않는다.
  void _advance() {
    unawaited(HapticFeedback.lightImpact());
    (widget.last ? widget.onClose : widget.onNext)();
  }

  RRect? get _hole {
    final target = _target;
    if (target == null) return null;
    final rect = target.inflate(widget.step.holePadding);
    final radius = widget.step.holeRadius ?? rect.shortestSide / 2;
    return RRect.fromRectAndRadius(rect, Radius.circular(radius));
  }

  @override
  Widget build(BuildContext context) {
    // 화면 크기·글자 크기가 바뀌면 다시 그려지고, 그때마다 자리를 다시 읽는다.
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    final step = widget.step;
    final hole = _hole;
    final target = _target;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.guide;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: AppMotion.fadeIn,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: '불꽃이 안내',
          onTapHint: widget.last ? '닫기' : '다음',
          // 화면 전체(뚫린 곳·말풍선 포함)가 누름 하나만 받는다. 밑의 버튼에는
          // 누름이 내려가지 않는다.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _advance,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 밑의 화면은 읽기 도구에서도 가린다.
                BlockSemantics(
                  child: hole == null
                      ? const ColoredBox(color: AppColors.scrimGuide)
                      : TweenAnimationBuilder<RRect>(
                          tween: _RRectTween(begin: hole, end: hole),
                          duration: duration,
                          curve: AppMotion.travel,
                          builder: (context, value, _) => CustomPaint(
                            painter: ScrimHolePainter(value),
                            size: Size.infinite,
                          ),
                        ),
                ),
                if (hole != null && target != null)
                  AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: AppMotion.fadeIn,
                    switchOutCurve: AppMotion.fadeOut,
                    child: CustomSingleChildLayout(
                      key: ValueKey(step.text),
                      delegate: _GuideLayout(
                        hole: hole.outerRect,
                        target: target,
                        placement: step.placement,
                        safe: MediaQuery.paddingOf(context),
                      ),
                      child: _GuideBody(
                        text: step.text,
                        placement: step.placement,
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

class _RRectTween extends Tween<RRect> {
  _RRectTween({required RRect super.begin, required RRect super.end});

  @override
  RRect lerp(double t) => RRect.lerp(begin, end, t)!;
}

/// 구멍 하나를 뺀 덮개. 테스트가 구멍 자리를 읽을 수 있게 공개한다.
class ScrimHolePainter extends CustomPainter {
  const ScrimHolePainter(this.hole);

  final RRect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(hole),
    );
    canvas.drawPath(path, Paint()..color = AppColors.scrimGuide);
  }

  @override
  bool shouldRepaint(ScrimHolePainter oldDelegate) => oldDelegate.hole != hole;
}

/// 말풍선 + 불꽃이 묶음을 구멍 옆에 놓는다.
class _GuideLayout extends SingleChildLayoutDelegate {
  const _GuideLayout({
    required this.hole,
    required this.target,
    required this.placement,
    required this.safe,
  });

  final Rect hole;
  final Rect target;
  final HomeGuidePlacement placement;
  final EdgeInsets safe;

  /// 구멍과 묶음 사이.
  static const double _gap = AppSpacing.sm;

  /// 묶음과 화면 가장자리 사이의 하한.
  static const double _edge = AppSpacing.md;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(constraints.maxWidth - _edge * 2, constraints.maxHeight),
      );

  double _clampX(double x, Size size, Size child) {
    final max = size.width - _edge - child.width;
    return max < _edge ? _edge : x.clamp(_edge, max);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    switch (placement) {
      case HomeGuidePlacement.below:
        // 화면 본문의 오른쪽 여백에 맞춘다.
        final x = _clampX(
          size.width - AppSpacing.screenHorizontal - childSize.width,
          size,
          childSize,
        );
        final below = hole.bottom + _gap;
        final fits =
            below + childSize.height <= size.height - safe.bottom - _edge;
        return Offset(x, fits ? below : hole.top - _gap - childSize.height);
      case HomeGuidePlacement.beside:
        // 불꽃이(묶음 가운데 아래)가 구멍 바로 왼쪽에 서고, 발이 짚는 것의
        // 아랫변에 맞는다.
        const mascotWidth =
            AppSizes.guideMascotHeight * FlameMascot.aspectRatio;
        final mascotCenter = hole.left - AppSpacing.xxs - mascotWidth / 2;
        return Offset(
          _clampX(mascotCenter - childSize.width / 2, size, childSize),
          target.bottom - childSize.height,
        );
    }
  }

  @override
  bool shouldRelayout(_GuideLayout oldDelegate) =>
      oldDelegate.hole != hole ||
      oldDelegate.target != target ||
      oldDelegate.placement != placement ||
      oldDelegate.safe != safe;
}

class _GuideBody extends StatelessWidget {
  const _GuideBody({required this.text, required this.placement});

  final String text;
  final HomeGuidePlacement placement;

  /// 옆으로 난 꼬리가 불꽃이 얼굴 높이에 오도록 바닥에서 띄우는 값.
  static const double _sideTailLift = 22;

  @override
  Widget build(BuildContext context) {
    final bubble = _GuideBubble(text: text);
    const mascot = FlameMascot(
      state: FlameState.growing,
      height: AppSizes.guideMascotHeight,
    );
    switch (placement) {
      case HomeGuidePlacement.below:
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(child: bubble),
            const Padding(
              padding: EdgeInsets.only(bottom: _sideTailLift),
              child: CustomPaint(
                painter: _TailPainter(pointsDown: false),
                size: Size(AppSizes.bubbleTailHeight, AppSizes.bubbleTailWidth),
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            mascot,
          ],
        );
      case HomeGuidePlacement.beside:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            bubble,
            const CustomPaint(
              painter: _TailPainter(pointsDown: true),
              size: Size(AppSizes.bubbleTailWidth, AppSizes.bubbleTailHeight),
            ),
            mascot,
          ],
        );
    }
  }
}

/// 흰 말풍선: 문구만 있다. 넘기기는 화면 어디를 눌러도 된다.
class _GuideBubble extends StatelessWidget {
  const _GuideBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Semantics(
          liveRegion: true,
          child: Text(
            keepAll(text),
            semanticsLabel: text,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.bold,
              height: AppLineHeight.normal,
            ),
          ),
        ),
      ),
    );
  }
}

/// 말풍선에서 불꽃이 쪽으로 난 세모 꼬리.
class _TailPainter extends CustomPainter {
  const _TailPainter({required this.pointsDown});

  /// true면 아래로, false면 오른쪽으로 난다.
  final bool pointsDown;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (pointsDown) {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height);
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, size.height / 2)
        ..lineTo(0, size.height);
    }
    canvas.drawPath(path..close(), Paint()..color = AppColors.bgSurface);
  }

  @override
  bool shouldRepaint(_TailPainter oldDelegate) =>
      oldDelegate.pointsDown != pointsDown;
}
