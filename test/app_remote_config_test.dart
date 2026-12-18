import 'package:cal_cal_app/app_remote_config.dart';
import 'package:cal_cal_app/paywall_launch_price.dart';
import 'package:flutter_test/flutter_test.dart';

/// Remote Config 기본값, 겨울 꾸밈·출시 가격 안내 읽기.

void main() {
  test('기본값 묶음 하나에 강제 업데이트 키(빈 값), 겨울 꾸밈(꺼짐), 출시 가격 안내(없음)가 모두 있다', () {
    // setDefaults 는 묶음을 통째로 바꿔 끼우므로 키가 하나라도 빠지면 안 된다.
    expect(AppRemoteConfig.defaults, {
      ForceUpdateKeys.minVersionIos: '',
      ForceUpdateKeys.minVersionAndroid: '',
      ForceUpdateKeys.storeUrlIos: '',
      ForceUpdateKeys.storeUrlAndroid: '',
      ForceUpdateKeys.message: '',
      AppConfigKeys.shareWinterDecor: false,
      AppConfigKeys.paywallLaunchPrice: '',
    });
    expect(AppConfigKeys.shareWinterDecor, 'share_winter_decor');
    expect(AppConfigKeys.paywallLaunchPrice, 'paywall_launch_price');
  });

  test('겨울 꾸밈을 읽지 못하면(Firebase 없음) 오류 없이 끈다', () async {
    expect(await readShareWinterDecor(), isFalse);
  });

  test('출시 가격 안내를 읽지 못하면(Firebase 없음) 오류 없이 안내가 없다', () async {
    expect(await readPaywallLaunchPrice(), isNull);
  });
}
