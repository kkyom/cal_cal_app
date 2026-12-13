import 'dart:convert';
import 'dart:io';

import 'package:cal_cal_app/app_identity.dart';
import 'package:flutter_test/flutter_test.dart';

/// 홈 화면 라벨은 플랫폼 설정 파일에 따로 적혀 있어 Dart 상수와 어긋나기 쉽다.
/// `flutter test`는 패키지 루트에서 돌므로 설정 파일을 상대 경로로 읽는다.
void main() {
  test('iOS 홈 화면 라벨이 appName 과 같다', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final match = RegExp(
      r'<key>CFBundleDisplayName</key>\s*<string>([^<]*)</string>',
    ).firstMatch(plist);
    expect(match?.group(1), appName);
  });

  test('Android 앱 라벨이 appName 과 같다', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final match = RegExp(r'android:label="([^"]*)"').firstMatch(manifest);
    expect(match?.group(1), appName);
  });

  test('웹 manifest 이름이 appName·appTagline 과 같다', () {
    final manifest =
        jsonDecode(File('web/manifest.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(manifest['short_name'], appName);
    expect(manifest['name'], '$appName: $appTagline');
  });
}
