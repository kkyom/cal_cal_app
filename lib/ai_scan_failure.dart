import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';

/// 성분표 인식·사진 AI 호출이 실패한 까닭.
///
/// 화면 문구와 Analytics `ai_scan_failed`의 `reason`을 같은 기준으로 고른다.
/// 무료 한도 초과는 실패가 아니라 따로 다룬다.
enum AiScanFailure {
  /// 서버가 요청을 들이지 않았다(`unauthenticated`). 두 함수는 App Check를
  /// 강제하고 게스트도 익명 로그인 상태라, 거의 App Check 거부다. 같은
  /// 기기에서 다시 시도해도 대개 풀리지 않는다.
  appCheck('app_check'),

  /// 단말 연결이 끊기거나 응답 시간을 넘겼다. 다시 시도하면 풀릴 수 있다.
  network('network'),

  /// 서버가 요청을 받고 실패했다(Gemini 오류, 결과 해석 실패 등).
  server('server'),

  /// 그 밖의 실패(응답 형식 오류, 빈 이미지 등).
  unknown('unknown');

  const AiScanFailure(this.analyticsValue);

  /// Analytics `ai_scan_failed`의 `reason` 값.
  final String analyticsValue;

  static AiScanFailure of(Object error) {
    if (error is FirebaseFunctionsException) {
      return switch (error.code) {
        'unauthenticated' => appCheck,
        'unavailable' || 'deadline-exceeded' => network,
        _ => server,
      };
    }
    if (error is SocketException) return network;
    return unknown;
  }
}
