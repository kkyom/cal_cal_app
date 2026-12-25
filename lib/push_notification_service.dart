import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'app_identity.dart';
import 'firestore_service.dart';
import 'notification_permission.dart';
import 'notification_service.dart';

/// FCM 기반 서버 푸시("식사 기록 리마인더")를 위한 토큰 등록·수신 처리.
/// 실제로 그 끼니를 기록했는지 확인하는 로직은 서버(Cloud Functions 예약 함수)에
/// 있고, 클라이언트는 토큰을 등록해두고 도착한 메시지를 표시하기만 한다.
class PushNotificationService {
  PushNotificationService._();

  static bool _initialized = false;
  static String? _lastToken;

  /// 앱 시작 시 1회 호출. 포그라운드 수신 시 로컬 알림으로 즉시 표시하고,
  /// 토큰이 갱신되면(로그인 상태일 때) 자동으로 다시 저장한다.
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    FirebaseMessaging.onMessage.listen((message) {
      final notification = message.notification;
      if (notification == null) return;
      NotificationService.showNow(
        title: notification.title ?? appName,
        body: notification.body ?? '',
      );
    });

    FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      _lastToken = token;
      if (FirestoreService.isReady) {
        FirestoreService.addFcmToken(token);
      }
    });
  }

  /// 알림 권한이 이미 있을 때만 이 기기 토큰을 등록한다. 권한 창은 띄우지
  /// 않는다. 앱 시작 재등록처럼 사용자가 아무것도 고르지 않은 경로에서 쓴다.
  static Future<bool> registerIfPermitted({
    bool Function()? stillWanted,
  }) async {
    final permission = await NotificationPermission.check();
    if (permission != NotificationPermissionState.granted) {
      if (kDebugMode) {
        debugPrint('알림 권한이 없어 토큰을 등록하지 않음: $permission');
      }
      return false;
    }
    return register(stillWanted: stillWanted);
  }

  /// 토큰을 발급받아 Firestore에 저장한다. 권한은 부르는 쪽이 먼저 받아 둔다
  /// ([NotificationPermission]). 저장하지 못하면 false.
  ///
  /// [stillWanted]를 주면 토큰을 저장하기 직전에 다시 묻고, false 면 저장하지
  /// 않는다. 기다리지 않고 뒤에서 부르는 곳(앱 시작 재등록)에서, APNs 토큰을
  /// 기다리는 몇 초 사이 사용자가 리마인더를 끄거나 계정을 바꾼 경우를 거른다.
  static Future<bool> register({bool Function()? stillWanted}) async {
    // iOS는 권한 허용 직후 APNS 토큰이 OS로부터 비동기로 전달되는데, 그 전에
    // getToken()을 호출하면 apns-token-not-set 예외가 난다. 짧게 재시도하며 기다린다.
    if (!kIsWeb && Platform.isIOS) {
      String? apnsToken = await FirebaseMessaging.instance.getAPNSToken();
      var attempts = 0;
      while (apnsToken == null && attempts < 10) {
        await Future.delayed(const Duration(milliseconds: 500));
        apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        attempts += 1;
      }
      if (apnsToken == null) {
        if (kDebugMode) {
          debugPrint('APNS 토큰을 받지 못해 FCM 토큰 등록을 포기함');
        }
        return false;
      }
    }
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return false;
    _lastToken = token;
    if (stillWanted != null && !stillWanted()) return false;
    FirestoreService.addFcmToken(token);
    return true;
  }

  /// 이 기기의 토큰을 서버 목록에서 지운다(리마인더를 끌 때).
  static Future<void> unregister() async {
    final token =
        _lastToken ?? await FirebaseMessaging.instance.getToken();
    if (token != null) {
      FirestoreService.removeFcmToken(token);
    }
  }
}
