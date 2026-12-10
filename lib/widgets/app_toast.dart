import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../keyboard_actions_config.dart';
import '../theme/theme.dart';

/// 토스트 종류. 앞 아이콘만 다르다.
enum AppToastKind { info, success, error }

/// 화면 하단에 2초 동안 뜨는 알림. `showCenterToast`·`SnackBar` 를 대신한다.
///
/// ```dart
/// showAppToast(context, '추가 완료!', kind: AppToastKind.success);
/// ```
///
/// [extraBottomInset] 는 이 화면에만 있는 하단 버튼(고정 주요 버튼, 플로팅 버튼)을
/// 비키는 높이(버튼 높이 + 버튼 아래 여백)다. 토스트가 방금 누른 버튼을 가리지
/// 않게, 하단 고정 버튼이 있는 화면은 반드시 넘긴다. 화면 State 의 `context` 는
/// 그 화면이 build 하는 [AppToastScope] 보다 위에 있어 스코프를 읽을 수 없다.
///
/// 키보드가 올라와 있으면 기준선이 "키보드 + 완료 바" 위로 바뀌고, 그 위에
/// [extraBottomInsetWithKeyboard](기본값 [extraBottomInset])를 더한다. 버튼이
/// 키보드 위로 올라오지 않는 화면(`resizeToAvoidBottomInset: false`)은 0 을 넘긴다.
/// 두 값을 미리 받아 두는 것은, 토스트가 떠 있는 동안 키보드가 내려가도 맞는
/// 값을 고르기 위해서다.
void showAppToast(
  BuildContext context,
  String message, {
  AppToastKind kind = AppToastKind.info,
  double extraBottomInset = 0,
  double? extraBottomInsetWithKeyboard,
}) {
  AppToaster.of(
    context,
    extraBottomInset: extraBottomInset,
    extraBottomInsetWithKeyboard: extraBottomInsetWithKeyboard,
  ).show(message, kind: kind);
}

/// 토스트를 띄울 곳을 미리 잡아 둔 핸들.
///
/// `await` 뒤에는 `context` 가 사라질 수 있으므로, `ScaffoldMessenger.of(context)`
/// 를 미리 잡아 두던 곳은 이걸 미리 잡아 둔다.
///
/// ```dart
/// final toaster = AppToaster.of(context);
/// await something();
/// toaster.show('로그인되었어요.', kind: AppToastKind.success);
/// ```
class AppToaster {
  AppToaster._(
    this._overlay,
    this._scopeInset,
    this._extraInset,
    this._extraInsetWithKeyboard,
  );

  /// 앱 맨 위 오버레이에 띄운다. 대화창·바텀시트 안에서 불러도 그 위에 보이고,
  /// 화면이 닫혀도 사라지지 않게 하려는 것이다.
  /// [extraBottomInset]·[extraBottomInsetWithKeyboard] 는 [showAppToast] 와 같다.
  factory AppToaster.of(
    BuildContext context, {
    double extraBottomInset = 0,
    double? extraBottomInsetWithKeyboard,
  }) {
    return AppToaster._(
      Overlay.of(context, rootOverlay: true),
      AppToastScope.bottomInsetOf(context),
      extraBottomInset,
      extraBottomInsetWithKeyboard ?? extraBottomInset,
    );
  }

  final OverlayState _overlay;

  /// 메뉴바처럼 키보드가 올라오면 그 밑에 가려지는 높이. 키보드가 있으면 더하지 않는다.
  final double _scopeInset;
  final double _extraInset;
  final double _extraInsetWithKeyboard;

  /// 지금 떠 있는 토스트. 연속 조작 때 쌓이지 않게 앱 전체에서 하나만 둔다.
  static OverlayEntry? _current;

  /// 토스트가 보이는 전체 시간(나타남·사라짐 포함). 시안 권장 2초.
  static const Duration displayDuration = Duration(seconds: 2);

  void show(String message, {AppToastKind kind = AppToastKind.info}) {
    if (!_overlay.mounted) return;
    dismissCurrent();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastLayer(
        message: message,
        kind: kind,
        scopeInset: _scopeInset,
        extraInset: _extraInset,
        extraInsetWithKeyboard: _extraInsetWithKeyboard,
        onDone: () {
          if (identical(_current, entry)) _current = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _current = entry;
    _overlay.insert(entry);

    // 안드로이드는 liveRegion 으로 읽지만 iOS 는 liveRegion 을 읽지 않아 직접 알린다.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      SemanticsService.sendAnnouncement(
        View.of(_overlay.context),
        message,
        Directionality.of(_overlay.context),
      );
    }
  }

  /// 떠 있는 토스트를 바로 걷는다. 화면을 떠날 때 남은 토스트를 치울 때도 쓴다.
  static void dismissCurrent() {
    final previous = _current;
    _current = null;
    if (previous != null && previous.mounted) previous.remove();
  }
}

/// 이 아래 화면에서 뜨는 토스트를 바닥에서 [bottomInset] 만큼 더 띄운다.
///
/// 하단 메뉴바가 생기면 메뉴바가 있는 셸의 본문을 이것으로 감싸고 메뉴바 높이
/// (안전 영역 제외)를 넘긴다. 메뉴바가 없는 화면(셸 밖으로 push 한 화면)은 감싸지
/// 않으므로 안전 영역 바로 위에 뜬다.
class AppToastScope extends InheritedWidget {
  const AppToastScope({
    super.key,
    required this.bottomInset,
    required super.child,
  });

  final double bottomInset;

  // 토스트는 버튼 콜백에서 띄우므로 의존성을 걸지 않고 값만 읽는다.
  static double bottomInsetOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppToastScope>()?.bottomInset ?? 0;

  @override
  bool updateShouldNotify(AppToastScope oldWidget) =>
      bottomInset != oldWidget.bottomInset;
}

class _ToastLayer extends StatefulWidget {
  const _ToastLayer({
    required this.message,
    required this.kind,
    required this.scopeInset,
    required this.extraInset,
    required this.extraInsetWithKeyboard,
    required this.onDone,
  });

  final String message;
  final AppToastKind kind;
  final double scopeInset;
  final double extraInset;
  final double extraInsetWithKeyboard;
  final VoidCallback onDone;

  @override
  State<_ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends State<_ToastLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    // 타이머 대신 애니메이션 하나로 수명을 잰다. 위젯이 사라지면 함께 정리된다.
    _controller = AnimationController(
      vsync: this,
      duration: AppToaster.displayDuration,
    );
    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 8,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 80),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 12,
      ),
    ]).animate(_controller);
    _controller.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // 키보드가 올라오면 메뉴바(스코프)는 키보드 밑에 가려지므로 키보드 기준으로
    // 띄운다. keyboard_actions 의 "완료" 바가 키보드 위에 한 겹 더 뜨는 화면이
    // 많아 그 높이도 비켜 준다(바가 없는 화면에서는 조금 더 높이 뜰 뿐이다).
    // 매 build 마다 다시 계산해, 토스트가 떠 있는 동안 키보드가 내려가도 따라
    // 내려오다가 키보드가 없을 때 자리(하단 버튼 위)에서 멈추게 한다.
    final restingBottom = media.padding.bottom +
        widget.scopeInset +
        widget.extraInset +
        AppSpacing.sm;
    final bottom = keyboard > 0
        ? math.max(
            restingBottom,
            keyboard +
                kKeyboardActionsBarHeight +
                widget.extraInsetWithKeyboard +
                AppSpacing.sm,
          )
        : restingBottom;

    return Positioned(
      left: AppSpacing.screenHorizontal,
      right: AppSpacing.screenHorizontal,
      bottom: bottom,
      // 토스트가 떠 있어도 밑의 버튼·목록을 그대로 누를 수 있어야 한다.
      child: IgnorePointer(
        child: Center(
          child: ConstrainedBox(
            // 태블릿에서 본문(ResponsiveContent 기본 560)보다 넓어지지 않게 한다.
            constraints: const BoxConstraints(maxWidth: 560),
            child: FadeTransition(
              opacity: _opacity,
              // 나타나는 첫 프레임(불투명도 0)부터 낭독 대상이어야 바로 읽힌다.
              alwaysIncludeSemantics: true,
              child: Semantics(
                container: true,
                liveRegion: true,
                child: AppToastBar(message: widget.message, kind: widget.kind),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 토스트 막대 모양만. 오버레이 없이 미리보기·테스트에 쓴다.
class AppToastBar extends StatelessWidget {
  const AppToastBar({
    super.key,
    required this.message,
    this.kind = AppToastKind.info,
  });

  final String message;
  final AppToastKind kind;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (kind) {
      AppToastKind.info => (Icons.info_outline, AppColors.textOnDark),
      AppToastKind.success => (Icons.check_circle, AppColors.onInverseSuccess),
      AppToastKind.error => (Icons.error, AppColors.onInverseDanger),
    };
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: AppSizes.toastMinHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.bgInverse,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: AppSizes.iconMd, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textOnDark,
                  fontWeight: AppFontWeight.semibold,
                  height: AppLineHeight.relaxed,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
