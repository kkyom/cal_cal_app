import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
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

  /// 기록 버튼 메뉴(`RecordMenu`)가 펼쳐져 있는지. 펼쳐지면 + 가 × 로 돌고
  /// 면이 흰색으로 바뀐다.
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

  /// 바 테두리 굵기.
  static const double _barBorder = 1;

  /// 선택 알약이 부풀 때 칸 밖으로 커지는 거리. 테두리 바로 안쪽까지다: 바와
  /// 같은 알약 모양이라 끝 칸에서 부풀면 테두리 안쪽 선과 겹쳐 맞는다.
  static const double _liftInset = _barPadding - _barBorder;

  /// 테스트가 선택 알약을 찾는 키.
  @visibleForTesting
  static const Key indicatorKey = ValueKey('app-tab-bar-indicator');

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
                _PressGrow(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.bgSurface,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.divider,
                        width: _barBorder,
                      ),
                      boxShadow: AppShadows.floatingBar,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(_barPadding),
                      child: SizedBox(
                        height: itemHeight,
                        child: _TabTrack(
                          items: items,
                          selectedIndex: selectedIndex,
                          onTap: onTap,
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

/// 누르는 동안 바 전체가 살짝([AppMotion.tabPressScale]) 커져 있는 껍데기.
///
/// 누른 칸 자리에는 물결·눌림 면을 그리지 않고 이것만으로 눌렸다는 것을
/// 보인다(Meta Muse 앱 참고, 2026-12-16 사용자 결정). 손가락이 닿으면 커지고,
/// 끌거나 길게 누르는 동안에도 그대로 있다가 마지막 손가락을 뗄 때 돌아온다.
/// 빨리 떼도 끝까지 커졌다가 돌아온다. 날것의 포인터만 보므로 칸 누르기·끌기·
/// 길게 누르기와 다투지 않는다. 동작 줄이기에서는 움직이지 않고 바로 그 크기다.
class _PressGrow extends StatefulWidget {
  const _PressGrow({required this.child});

  final Widget child;

  @override
  State<_PressGrow> createState() => _PressGrowState();
}

class _PressGrowState extends State<_PressGrow>
    with SingleTickerProviderStateMixin {
  /// 커진 정도(0~1).
  late final AnimationController _press;

  /// 바에 닿아 있는 손가락들.
  final Set<int> _pointers = {};

  /// 동작 줄이기. 손을 뗄 때 context 로 찾지 않도록 미리 받아 둔다.
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    _pointers.add(event.pointer);
    if (_reduceMotion) {
      _press.value = 1;
      return;
    }
    // 다 커지면 손이 이미 떨어졌는지 본다(빨리 뗀 누름).
    _press
        .animateTo(1, duration: AppMotion.tabPressIn, curve: AppMotion.settle)
        .whenComplete(_releaseIfUp);
  }

  void _up(PointerEvent event) {
    _pointers.remove(event.pointer);
    _releaseIfUp();
  }

  void _releaseIfUp() {
    if (!mounted || _pointers.isNotEmpty) return;
    if (_reduceMotion) {
      _press.value = 0;
      return;
    }
    // 커지는 중이면 다 커진 뒤에 돌아온다(그때 다시 불린다).
    if (_press.status == AnimationStatus.forward) return;
    _press.animateBack(
      0,
      duration: AppMotion.tabPressRelease,
      curve: AppMotion.settle,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, child) => Transform.scale(
          scale: 1 + (AppMotion.tabPressScale - 1) * _press.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// 칸들과 그 밑의 선택 알약(옅은 남색).
///
/// 알약은 칸에 붙어 있지 않고 스프링([AppMotion.tabIndicatorSpring])으로 칸
/// 사이를 옮겨 간다. 빠를수록 가로로 늘고 세로로 얇아지며 바 테두리 쪽으로
/// 부풀어(물방울), 출발과 멈춤에서는 빠르기가 0이라 저절로 칸 크기로 돌아온다.
/// 칸의 아이콘·글자 색은 알약이 걸친 만큼 회색에서 남색으로 옮겨 간다.
///
/// 알약은 손가락이 칸에 닿는 순간 그 칸으로 출발한다. 탭(화면)은 손을 뗄 때
/// 바뀐다. 아무 칸도 고르지 않고 끝난 누름(위로 밀어 취소 등)이면 지금 칸으로
/// 돌아온다.
///
/// 길게 누르거나 옆으로 끌면 알약이 부풀어 손가락을 따라오고, 밑의 칸이 조금
/// 커진다. 놓은 자리에서 가장 가까운 칸으로 가고, 그 칸이 지금 탭이 아니면
/// [onTap] 을 부른다(지금 탭이면 부르지 않아 맨 위로 올라가지 않는다).
///
/// 동작 줄이기에서는 알약이 바로 새 칸에 있고, 끌면 손가락을 바로 따라오되
/// 늘어나거나 부풀지 않는다. 햅틱은 없다.
class _TabTrack extends StatefulWidget {
  const _TabTrack({
    required this.items,
    required this.selectedIndex,
    required this.onTap,
  });

  final List<AppTabBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  @override
  State<_TabTrack> createState() => _TabTrackState();
}

class _TabTrackState extends State<_TabTrack> with TickerProviderStateMixin {
  /// 멈췄다고 보는 거리(칸, 0.16px쯤)와 빠르기(칸/초). 기본값(0.001칸/초)까지
  /// 기다리면 눈에 안 보이는 떨림에 0.2초를 더 쓴다.
  static const Tolerance _settled = Tolerance(distance: 0.002, velocity: 0.02);

  /// 알약 가운데 자리. 칸 번호 단위다(0 = 첫 칸 가운데).
  late double _x;

  /// 알약의 빠르기(칸/초). 늘어나고 부푸는 정도가 여기서 나온다.
  double _v = 0;

  /// 알약이 가는 자리(칸 번호 단위). 들고 있는 동안에는 손가락 자리다.
  late double _target;

  /// 길게 누르거나 끌어서 알약을 들고 있는지.
  bool _held = false;

  /// 칸에 닿아 있는 손가락. 첫 손가락만 본다.
  int? _pointer;

  /// 이번 누름이 칸을 골랐는지(눌렀다 떼기, 끌어 놓기). 고르지 않고 끝난
  /// 누름은 알약을 지금 칸으로 되돌린다.
  bool _committed = false;

  /// 스프링을 한 프레임씩 진행한다. 목표가 바뀌어도 다시 시작하지 않고 지금
  /// 자리·빠르기에서 이어 가야 끄는 동안 끊기지 않는다(새 스프링을 매번
  /// 시작하면 첫 프레임의 경과 시간이 0이라 손가락을 따라오지 못한다).
  /// (initState 에서 만든다: 동작 줄이기에서는 한 번도 쓰지 않아, 지연 생성이면
  /// dispose 안에서 처음 만들어지며 실패한다.)
  late final Ticker _spring;
  Duration _lastStep = Duration.zero;

  /// 들고 있을 때 부푼 정도(0~1).
  late final AnimationController _lift;
  late final Animation<double> _liftCurve;

  @override
  void initState() {
    super.initState();
    _x = _target = widget.selectedIndex.toDouble();
    _spring = createTicker(_step);
    _lift = AnimationController(vsync: this, duration: AppMotion.tabLift)
      ..addListener(_redraw);
    _liftCurve = CurvedAnimation(parent: _lift, curve: AppMotion.settle);
  }

  @override
  void didUpdateWidget(_TabTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 칸을 눌렀을 때뿐 아니라 셸이 탭을 바꿀 때(뒤로 가기·위젯·안내)도 옮겨 간다.
    if (!_held && widget.selectedIndex != oldWidget.selectedIndex) {
      _moveTo(widget.selectedIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _spring.dispose();
    _lift.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _moveTo(double target) {
    _target = target;
    if (_reduceMotion) {
      _spring.stop();
      _x = target;
      _v = 0;
      _redraw();
      return;
    }
    if (!_spring.isActive) {
      _lastStep = Duration.zero;
      _spring.start();
    }
  }

  void _step(Duration elapsed) {
    final dt = (elapsed - _lastStep).inMicroseconds /
        Duration.microsecondsPerSecond;
    _lastStep = elapsed;
    if (dt <= 0) return;
    final sim = SpringSimulation(
      AppMotion.tabIndicatorSpring,
      _x,
      _target,
      _v,
      tolerance: _settled,
    );
    final done = sim.isDone(dt);
    setState(() {
      _x = done ? _target : sim.x(dt);
      _v = done ? 0 : sim.dx(dt);
    });
    if (done) _spring.stop();
  }

  /// 손가락 가로 자리(칸 안 좌표)를 칸 번호 단위로. 첫 칸·끝 칸 가운데 밖으로는
  /// 나가지 않는다.
  double _indexAt(double dx) {
    final count = widget.items.length;
    final cell = context.size!.width / count;
    return (dx / cell - 0.5).clamp(0.0, count - 1.0);
  }

  /// 손가락이 닿는 순간 알약이 그 칸으로 출발한다. 칸 누르기·끌기·길게
  /// 누르기 인식과 다투지 않도록 날것의 포인터로 본다: 탭 인식은 경쟁자가
  /// 있으면 눌림(onTapDown)을 100ms 늦게 알리고, 탭은 손을 뗄 때 정해진다.
  void _touch(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _committed = false;
    final count = widget.items.length;
    final cell = (event.localPosition.dx / (context.size!.width / count))
        .floor()
        .clamp(0, count - 1);
    _moveTo(cell.toDouble());
  }

  void _untouch(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    // 뗌은 누름 인식보다 먼저 여기에 온다. 탭·끌어 놓기가 처리된 뒤에 보고,
    // 아무 칸도 고르지 않았으면 지금 칸으로 돌아온다.
    scheduleMicrotask(() {
      if (!mounted || _held || _committed || _pointer != null) return;
      _moveTo(widget.selectedIndex.toDouble());
    });
  }

  /// 칸 [index] 를 고른다. [notify] 면 [_TabTrack.onTap] 을 부른다.
  void _commit(int index, {required bool notify}) {
    _committed = true;
    _moveTo(index.toDouble());
    if (!notify) return;
    widget.onTap(index);
    if (index == widget.selectedIndex) return;
    // 셸이 그 칸으로 가지 않았으면(selectedIndex 그대로) 원래 칸으로 돌아온다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !_held &&
          _pointer == null &&
          _target != widget.selectedIndex) {
        _moveTo(widget.selectedIndex.toDouble());
      }
    });
  }

  void _hold(Offset position) {
    _held = true;
    if (!_reduceMotion) _lift.forward();
    _moveTo(_indexAt(position.dx));
  }

  void _follow(Offset position) {
    if (_held) _moveTo(_indexAt(position.dx));
  }

  void _release({required bool select}) {
    if (!_held) return;
    _held = false;
    _lift.reverse();
    final index = select ? _target.round() : widget.selectedIndex;
    // 지금 탭에 놓으면 부르지 않는다(맨 위로 올라가지 않는다).
    _commit(index, notify: index != widget.selectedIndex);
  }

  /// 칸 영역([size]) 안에서 알약이 차지하는 자리. [stretch] 는 빠르기에서 나온
  /// 늘어난 정도, [lift] 는 부푼 정도(0~1)다.
  Rect _indicatorRect(Size size, double stretch, double lift) {
    final cell = size.width / widget.items.length;
    final inflate = AppTabBar._liftInset * lift;
    final width = cell + inflate * 2 + cell * AppMotion.tabStretch * stretch;
    final height =
        (size.height + inflate * 2) * (1 - AppMotion.tabSquash * stretch);
    final centerX = (_x + 0.5) * cell;
    // 바 안쪽(테두리 안)에 가둔다. 끝 칸에서 넘쳐 나가면 벽에 눌린다.
    return Rect.fromLTRB(
      math.max(centerX - width / 2, -AppTabBar._liftInset),
      (size.height - height) / 2,
      math.min(centerX + width / 2, size.width + AppTabBar._liftInset),
      (size.height + height) / 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = _reduceMotion;
    final stretch = reduceMotion
        ? 0.0
        : 1 - math.exp(-_v.abs() / AppMotion.tabStretchSpeed);
    final hold = reduceMotion ? 0.0 : _liftCurve.value;
    final lift = math.max(hold, stretch);
    return Listener(
      onPointerDown: _touch,
      onPointerUp: _untouch,
      onPointerCancel: _untouch,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 칸마다 버튼으로 읽힌다. 끌기·길게 누르기는 읽기 도구에 내놓지 않는다.
        excludeFromSemantics: true,
        onLongPressStart: (details) => _hold(details.localPosition),
        onLongPressMoveUpdate: (details) => _follow(details.localPosition),
        onLongPressEnd: (_) => _release(select: true),
        onHorizontalDragStart: (details) => _hold(details.localPosition),
        onHorizontalDragUpdate: (details) => _follow(details.localPosition),
        onHorizontalDragEnd: (_) => _release(select: true),
        onHorizontalDragCancel: () => _release(select: false),
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned.fromRect(
                rect: _indicatorRect(constraints.biggest, stretch, lift),
                child: const DecoratedBox(
                  key: AppTabBar.indicatorKey,
                  decoration: ShapeDecoration(
                    color: AppColors.brandPrimaryTint,
                    shape: StadiumBorder(),
                  ),
                ),
              ),
              // 칸의 InkWell 이 붙을 Material. 물결은 그리지 않는다([_TabItem]).
              Material(
                type: MaterialType.transparency,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < widget.items.length; i++)
                      Expanded(
                        child: _TabItem(
                          item: widget.items[i],
                          selected: i == widget.selectedIndex,
                          emphasis: (1 - (_x - i).abs()).clamp(0.0, 1.0),
                          magnify: hold,
                          onTap: () => _commit(i, notify: true),
                        ),
                      ),
                  ],
                ),
              ),
            ],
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
    required this.emphasis,
    required this.magnify,
    required this.onTap,
  });

  final AppTabBarItem item;

  /// 지금 탭인지. 읽기 도구에 알리는 값이고, 색은 [emphasis] 가 정한다.
  final bool selected;

  /// 선택 알약이 이 칸에 걸친 정도(0~1). 색이 그만큼 남색으로 옮겨 가고, 절반을
  /// 넘으면 굵어진다.
  final double emphasis;

  /// 알약을 들고 있는 정도(0~1). 알약 밑 칸([emphasis])이 그만큼 커진다.
  final double magnify;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color =
        Color.lerp(AppColors.textSecondary, AppColors.brandPrimary, emphasis)!;
    final scale = 1 + (AppMotion.tabMagnify - 1) * magnify * emphasis;

    return MergeSemantics(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          // 누른 칸에는 물결·눌림 면을 그리지 않는다. 눌렸다는 것은 바 전체가
          // 커지는 것([_PressGrow])으로 보인다.
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Transform.scale(
            scale: scale,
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
                        fontWeight: emphasis >= 0.5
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

/// 바 위에 뜬 주황 원. 화면을 바꾸지 않고 기록 메뉴만 펼치고 접는다. 펼친 동안은
/// 선택지 알약과 같은 흰 면에 × 다.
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
          // 펼친 정도(0~1) 하나로 + 의 회전과 면 색을 함께 옮긴다. 도중에 다시
          // 눌러도 그 자리에서 거꾸로 간다. 동작 줄이기에서는 바로 바뀐다.
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: open ? 1 : 0),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppMotion.recordButtonTurn,
            curve: AppMotion.recordButtonTurnCurve,
            builder: (context, opened, icon) => DecoratedBox(
              decoration: BoxDecoration(
                color: Color.lerp(
                  AppColors.recordButton,
                  AppColors.recordButtonOpen,
                  opened,
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Color.lerp(
                    AppColors.recordButton,
                    AppColors.recordButtonOpenBorder,
                    opened,
                  )!,
                ),
                boxShadow: AppShadows.floatingButton,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  customBorder: const CircleBorder(),
                  // 물결·눌림 면을 그리지 않는다. 눌렸다는 것은 면 색으로 보인다.
                  // 외장 키보드 포커스만 테마 색(null)으로 남긴다.
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused) &&
                            !states.contains(WidgetState.pressed)
                        ? null
                        : Colors.transparent,
                  ),
                  child: SizedBox.square(
                    dimension: AppSizes.recordButton,
                    child: Transform.rotate(
                      angle: opened * AppMotion.recordButtonTurns * 2 * math.pi,
                      child: icon,
                    ),
                  ),
                ),
              ),
            ),
            child: const Icon(
              LucideIcons.plus,
              size: AppSizes.iconLg,
              color: AppColors.onRecordButton,
            ),
          ),
        ),
      ),
    );
  }
}
