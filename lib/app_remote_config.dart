import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// 강제 업데이트에 쓰는 Remote Config 키.
///
/// 콘솔에 값을 넣기 전에는 기본값이 빈 문자열이라 강제 업데이트가 꺼져 있다.
/// - `min_version_ios` / `min_version_android`: 이 버전보다 낮으면 앱을 막는다
///   (예: `1.1.1`). pubspec 의 `version:` 에서 `+` 앞부분과 비교한다.
/// - `store_url_ios` / `store_url_android`: 업데이트 버튼이 여는 스토어 주소.
/// - `force_update_message`: 안내 문구(선택). 비우면 기본 문구를 쓴다.
class ForceUpdateKeys {
  ForceUpdateKeys._();

  static const String minVersionIos = 'min_version_ios';
  static const String minVersionAndroid = 'min_version_android';
  static const String storeUrlIos = 'store_url_ios';
  static const String storeUrlAndroid = 'store_url_android';
  static const String message = 'force_update_message';
}

/// 그 밖의 Remote Config 키.
class AppConfigKeys {
  AppConfigKeys._();

  /// 기록 공유 이미지의 겨울 꾸밈(가랜드·카드 둘레 전구·눈, 고르기 칸 땡땡이)을
  /// 켠다. 12월에 콘솔에서 켜고 3월에 끈다. 값을 못 받은 기기에서 여름에 눈이
  /// 내리지 않게 앱 기본값은 꺼짐이다.
  static const String shareWinterDecor = 'share_winter_decor';

  /// 구독 화면의 출시 가격 안내(끝 날짜와 나중 가격, JSON 글자). 모양은
  /// `PaywallLaunchPrice`(`paywall_launch_price.dart`)에 적었다. 값을 못 받은
  /// 기기에서 지난 날짜의 안내가 뜨지 않게 앱 기본값은 빈 글자(안내 없음)다.
  static const String paywallLaunchPrice = 'paywall_launch_price';
}

/// 앱의 Remote Config 준비를 한 곳에서 한다. `setDefaults`는 부를 때마다 기본값
/// 묶음을 통째로 바꿔 끼우므로, 키를 쓰는 곳마다 따로 부르지 않고 [defaults]를
/// 여기서 한 번에 넣는다.
class AppRemoteConfig {
  AppRemoteConfig._();

  /// 콘솔에 값이 없거나 아직 받지 못했을 때 쓰는 값.
  @visibleForTesting
  static const Map<String, Object> defaults = {
    ForceUpdateKeys.minVersionIos: '',
    ForceUpdateKeys.minVersionAndroid: '',
    ForceUpdateKeys.storeUrlIos: '',
    ForceUpdateKeys.storeUrlAndroid: '',
    ForceUpdateKeys.message: '',
    AppConfigKeys.shareWinterDecor: false,
    AppConfigKeys.paywallLaunchPrice: '',
  };

  static Future<void>? _setup;

  /// 가져오기 설정과 기본값을 넣는다. 처음 한 번만 하고, 실패하면 다음에 다시
  /// 해 보도록 [resetSetup]을 부른다.
  static Future<void> ensureSetup(FirebaseRemoteConfig rc) {
    return _setup ??= () async {
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 5),
          minimumFetchInterval: kDebugMode
              ? Duration.zero
              : const Duration(minutes: 30),
        ),
      );
      await rc.setDefaults(defaults);
    }();
  }

  static void resetSetup() => _setup = null;
}

/// 공유 이미지 겨울 꾸밈을 켰는지([AppConfigKeys.shareWinterDecor]).
///
/// 네트워크를 기다리지 않고 기기에 받아 둔 값으로 바로 판단한다. 새 값은 강제
/// 업데이트 확인이 앱을 켤 때·앱으로 돌아올 때 받는다(최소 30분 간격). 읽지
/// 못하면 끈 것으로 본다.
Future<bool> readShareWinterDecor() async {
  if (kIsWeb) return false;
  try {
    final rc = FirebaseRemoteConfig.instance;
    try {
      await AppRemoteConfig.ensureSetup(rc);
      // 지난번에 받아 두고 아직 적용하지 않은 값이 있으면 적용한다(기기 안 작업).
      await rc.activate();
    } catch (e) {
      AppRemoteConfig.resetSetup();
      debugPrint('겨울 꾸밈: Remote Config 준비 실패(저장된 값 사용): $e');
    }
    return rc.getBool(AppConfigKeys.shareWinterDecor);
  } catch (e) {
    debugPrint('겨울 꾸밈: 읽기 실패(끔): $e');
    return false;
  }
}
