import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 앱에 넣은 글꼴의 라이선스를 오픈소스 라이선스 화면(설정 > 앱 정보)에 싣는다.
/// 주아의 라이선스(SIL OFL 1.1)는 글꼴을 넣은 앱에 저작권 줄과 라이선스 글을 함께
/// 넣도록 정한다. 앱을 켤 때 한 번만 부른다.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Jua',
    ], await rootBundle.loadString('assets/fonts/Jua-OFL.txt'));
  });
}
