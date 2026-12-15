import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'keyboard_actions_config.dart';

/// 앱 전체에 적용되는 키보드 관련 UX 보조 위젯.
///
/// 입력 필드가 아닌 곳을 누르면(손가락이 닿는 순간) 포커스를 해제해 키보드를
/// 닫는다. 버튼도 예외가 아니다: 버튼을 누르면 버튼 동작보다 키보드가 먼저
/// 내려간다. 키보드를 남겨야 하는 곳은 [KeepKeyboardOnTap] 으로 감싼다.
/// [HitTestBehavior.opaque]는 TextField 탭과 경쟁해 입력이 안 되는 경우가 있어
/// 포인터 위치의 히트 테스트로 입력 위젯 여부를 판별한다.
class KeyboardDismissWrapper extends StatelessWidget {
  final Widget? child;

  const KeyboardDismissWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_keepsKeyboard(event.position)) return;
        // keyboard_actions 툴바(위/아래 화살표, 완료 버튼)를 탭한 경우 여기서
        // 바로 unfocus()하면 그 포커스 변경 알림을 keyboard_actions가 감지해
        // 오버레이(툴바)를 즉시 제거해버려, 버튼 자신의 onTap(다음/이전 필드로
        // 포커스 이동)이 실행되기도 전에 키보드만 사라지는 문제가 생긴다.
        // 키보드가 떠 있는 동안 키보드 바로 위 툴바 영역을 탭한 경우는
        // 무시해서 그 판단을 keyboard_actions 자신에게 맡긴다.
        if (_isOverKeyboardToolbar(context, event.position)) return;
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: child,
    );
  }

  /// 탭 지점이 키보드 위에 떠 있는 keyboard_actions 툴바 영역인지 확인한다.
  bool _isOverKeyboardToolbar(BuildContext context, Offset globalPosition) {
    final mediaQuery = MediaQuery.maybeOf(context);
    if (mediaQuery == null) return false;
    final keyboardHeight = mediaQuery.viewInsets.bottom;
    if (keyboardHeight <= 0) return false;
    final toolbarTop =
        mediaQuery.size.height - keyboardHeight - kKeyboardActionsBarHeight;
    return globalPosition.dy >= toolbarTop;
  }

  /// 탭 지점에 [EditableText](TextField)나 [KeepKeyboardOnTap] 이 있으면 true.
  bool _keepsKeyboard(Offset globalPosition) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      result,
      globalPosition,
      // 기본 뷰. 멀티 윈도우가 아니면 0.
      0,
    );
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderEditable || target is _RenderKeepKeyboard) {
        return true;
      }
      // 일부 플랫폼/버전에서 RenderEditable 상위 타입이 다를 수 있어
      // 런타임 타입 이름으로도 한 번 더 확인한다.
      final type = target.runtimeType.toString();
      if (type.contains('RenderEditable')) return true;
    }
    return false;
  }
}

/// 이 안을 눌러도 [KeyboardDismissWrapper] 가 키보드를 내리지 않는다.
///
/// 입력칸 하나와 저장 버튼이 있는 대화창(닉네임 수정)을 감싼다. 저장을 누르는
/// 순간 키보드가 먼저 내려가고 서버 응답 뒤에 창이 닫히면 두 번에 나눠
/// 사라져 어색하다. 감싸 두면 키보드와 창이 함께 남았다가 함께 사라지고,
/// 저장이 실패하면 키보드가 올라온 채 바로 고칠 수 있다.
class KeepKeyboardOnTap extends SingleChildRenderObjectWidget {
  const KeepKeyboardOnTap({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderKeepKeyboard();
}

/// [KeepKeyboardOnTap] 의 표시. 히트 테스트 경로에 이것이 있으면 키보드를
/// 남긴다. 그리기·배치는 자식 그대로다.
class _RenderKeepKeyboard extends RenderProxyBox {}
