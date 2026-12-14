import 'dart:io';

import 'package:cal_cal_app/ai_scan_failure.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';

FirebaseFunctionsException _functionsError(String code) =>
    FirebaseFunctionsException(message: code, code: code);

void main() {
  group('AiScanFailure.of', () {
    test('unauthenticated 는 App Check 거부로 본다', () {
      expect(
        AiScanFailure.of(_functionsError('unauthenticated')),
        AiScanFailure.appCheck,
      );
    });

    test('연결 끊김·시간 초과는 네트워크 실패다', () {
      expect(
        AiScanFailure.of(_functionsError('unavailable')),
        AiScanFailure.network,
      );
      expect(
        AiScanFailure.of(_functionsError('deadline-exceeded')),
        AiScanFailure.network,
      );
      expect(
        AiScanFailure.of(const SocketException('offline')),
        AiScanFailure.network,
      );
    });

    test('그 밖의 서버 오류는 서버 실패다', () {
      expect(
        AiScanFailure.of(_functionsError('internal')),
        AiScanFailure.server,
      );
    });

    test('Functions 밖의 예외는 알 수 없는 실패다', () {
      expect(AiScanFailure.of(StateError('형식 오류')), AiScanFailure.unknown);
    });
  });
}
