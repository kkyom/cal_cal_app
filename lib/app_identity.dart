/// 사용자에게 보이는 앱 이름. 화면·알림·문의 메일은 이 상수만 쓴다.
///
/// 홈 화면 라벨은 플랫폼 설정 파일에 따로 적는다(iOS `ios/Runner/Info.plist`의
/// `CFBundleDisplayName`, Android `AndroidManifest.xml`의 `android:label`,
/// 웹 `web/manifest.json`). 값이 어긋나면 `test/app_identity_test.dart`가 잡는다.
///
/// 이름 뒤 조사는 받침 있는 말 기준으로 붙여 쓴다(`'$appName을'`, `'$appName은'`).
/// 받침 없는 이름으로 바꾸면 쓰는 곳의 조사도 함께 고친다.
///
/// 번들 ID, App Group, `calcal://` 링크, 위젯 kind 같은 내부 식별자는 이름과
/// 관계없이 그대로 둔다. 바꾸면 이미 설치된 앱과 위젯이 끊긴다.
const String appName = '먹든말든';

/// 이름 아래에 붙는 설명. App Store 이름은 `'$appName: $appTagline'`이다.
const String appTagline = '칼로리 캘린더';

/// App Store 부제. 웰컴 화면에서 이름 아래 한 줄로도 쓴다.
const String appSubtitle = '불꽃이가 지켜보는 식단 기록';
