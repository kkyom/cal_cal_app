import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_identity.dart';
import 'widgets/widgets.dart';

/// 이 기기의 알림 권한 상태. 권한은 계정이 아니라 기기에 붙는다.
enum NotificationPermissionState {
  /// 알림을 보낼 수 있다(iOS 임시 허용 포함).
  granted,

  /// 아직 OS 권한 창을 띄운 적이 없다.
  notAsked,

  /// 거부했다. iOS 는 다시 물을 수 없고, Android 13 이상은 한 번 더 물을 수
  /// 있는 경우도 여기에 든다.
  denied,
}

NotificationPermissionState notificationPermissionStateFrom(
  AuthorizationStatus status,
) =>
    switch (status) {
      AuthorizationStatus.authorized ||
      AuthorizationStatus.provisional =>
        NotificationPermissionState.granted,
      AuthorizationStatus.notDetermined => NotificationPermissionState.notAsked,
      AuthorizationStatus.denied ||
      AuthorizationStatus.deniedPermanently =>
        NotificationPermissionState.denied,
    };

/// 알림 권한을 확인·요청하는 유일한 곳. 하루 기록 리마인더(FCM)와 습관
/// 알림(로컬 예약)이 같은 권한을 쓰므로 둘 다 여기를 거친다.
///
/// 언제 묻는지는 `docs/DESIGN_RULES.md` 11절 "권한·메뉴"가 정한다. OS 권한 창
/// ([request])은 사용자가 알림을 받겠다고 고른 직후에만 띄우고, 앱을 켤 때처럼
/// 사용자가 아무것도 고르지 않은 경로에서는 [check]만 쓴다.
class NotificationPermission {
  NotificationPermission._();

  static const MethodChannel _settingsChannel =
      MethodChannel('cal_cal_app/system_settings');

  /// 테스트에서 [check]가 답할 기기 권한 상태. null 이면 실제 기기 상태를 읽는다.
  @visibleForTesting
  static NotificationPermissionState? debugState;

  /// 지금 상태만 읽는다. 권한 창을 띄우지 않는다.
  static Future<NotificationPermissionState> check() async {
    final debug = debugState;
    if (debug != null) return debug;
    final settings =
        await FirebaseMessaging.instance.getNotificationSettings();
    return notificationPermissionStateFrom(settings.authorizationStatus);
  }

  /// OS 권한 창을 띄운다. 이미 정해진 기기에서는 창 없이 바로 답한다.
  /// Android 는 FCM 플러그인으로 물어야 "물어봤음"이 기록돼 다음 [check]가
  /// 아직 안 물어봄과 거부를 가린다.
  static Future<bool> request() async {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return notificationPermissionStateFrom(settings.authorizationStatus) ==
        NotificationPermissionState.granted;
  }

  /// 기기 설정의 이 앱 알림 화면을 연다(iOS 는 이 앱 설정 화면). 열었으면 true.
  static Future<bool> openSettings() async {
    try {
      if (Platform.isIOS) return await launchUrl(Uri.parse('app-settings:'));
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
      return true;
    } catch (e) {
      debugPrint('기기 알림 설정을 열지 못함: $e');
      return false;
    }
  }

  /// 기기 설정을 열고, 사용자가 앱으로 돌아오면 권한을 다시 읽는다. 허용됐으면
  /// true. 설정을 열지 못했으면 기다리지 않고 false.
  static Future<bool> openSettingsAndRecheck() async {
    // 뒤로 가는 순간을 놓치지 않게 설정을 열기 전에 듣기 시작한다.
    final watcher = AppReturnWatcher();
    try {
      if (!await openSettings()) return false;
      await watcher.returned;
    } finally {
      watcher.dispose();
    }
    return await check() == NotificationPermissionState.granted;
  }

  /// 사용자가 직접 알림을 켤 때(설정의 하루 기록 리마인더, 습관 알림).
  /// 직접 켠 것이라 앱 안 안내 없이 바로 권한을 묻는다. 허용되면 true.
  ///
  /// 처음 묻는 기기에서 거절하면 방금 고른 것이라 짧게 알리기만 하고, 전에
  /// 거부한 기기면 기기 설정으로 가는 안내 창을 띄운다. 설정에서 허용하고
  /// 돌아오면 그대로 true 라 다시 누르지 않아도 켜진다.
  static Future<bool> ensureForUserAction(BuildContext context) async {
    final toaster = AppToaster.of(context);
    final before = await check();
    if (before == NotificationPermissionState.granted) return true;
    if (await request()) return true;
    if (before == NotificationPermissionState.notAsked) {
      toaster.show('알림을 허용하지 않아서 켜지 않았어요');
      return false;
    }
    if (!context.mounted) return false;
    return showNotificationSettingsGuide(context);
  }
}

/// 앱이 실제로 뒤로 갔다가(hide) 다시 앞으로 오면(resume) [returned]가 끝난다.
/// 다른 앱(기기 설정)을 열기 전의 짧은 비활성→활성 깜빡임은 돌아온 것으로 보지
/// 않는다. 다 쓰면 [dispose].
class AppReturnWatcher {
  AppReturnWatcher() {
    _listener = AppLifecycleListener(
      onHide: () => _left = true,
      onResume: () {
        if (_left && !_back.isCompleted) _back.complete();
      },
    );
  }

  final Completer<void> _back = Completer<void>();
  late final AppLifecycleListener _listener;
  bool _left = false;

  Future<void> get returned => _back.future;

  void dispose() => _listener.dispose();
}

/// 알림이 기기 설정에서 꺼져 있을 때, 기기 설정으로 보내는 안내 창.
/// "설정 열기"로 갔다가 허용하고 돌아오면 true, 취소했거나 허용하지 않고
/// 돌아오면 false.
Future<bool> showNotificationSettingsGuide(BuildContext context) async {
  final open = await showConfirmDialog(
    context,
    title: '알림이 꺼져 있어요',
    message: '기기 설정에서 $appName 알림을 허용하면 받을 수 있어요.',
    confirmLabel: '설정 열기',
  );
  if (!open) return false;
  return NotificationPermission.openSettingsAndRecheck();
}
