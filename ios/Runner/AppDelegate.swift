import Flutter
import StoreKit
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications: 포그라운드에서도 알림을 받을 수 있도록 delegate 등록
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerSubscriptionChannel(messenger: engineBridge.applicationRegistrar.messenger())
  }

  /// 구독 화면이 "다음 결제일부터 바뀌는 상품"을 보이려고 쓰는 채널
  /// (`lib/subscription_store.dart`의 `renewalProductId`). 결제 플러그인은 StoreKit 2의
  /// 갱신 정보를 내주지 않는다.
  private func registerSubscriptionChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "cal_cal_app/subscription", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "renewalProductId" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let productIds = call.arguments as? [String] ?? []
      Task { @MainActor in
        result(await SubscriptionRenewal.nextProductId(among: productIds))
      }
    }
  }
}

enum SubscriptionRenewal {
  /// 지금 구독이 다음 결제일에 이어질 상품 ID. 다른 기간으로 바꾸기를 예약했으면 그
  /// 상품이다. 구독이 없거나 자동 갱신을 껐으면 nil.
  ///
  /// [productIds]는 같은 구독 묶음의 상품들이다. 상태는 묶음 하나에 하나라 어느
  /// 상품으로 물어도 같다. 화면에 보이기만 하는 값이라 서명 확인에 실패한 정보도
  /// 그대로 읽는다(구독 여부는 서버가 따로 확인한다).
  static func nextProductId(among productIds: [String]) async -> String? {
    guard let products = try? await Product.products(for: productIds) else { return nil }
    for product in products {
      guard let statuses = try? await product.subscription?.status else { continue }
      for status in statuses {
        switch status.state {
        case .subscribed, .inGracePeriod, .inBillingRetryPeriod:
          break
        default:
          continue
        }
        let info: Product.SubscriptionInfo.RenewalInfo
        switch status.renewalInfo {
        case .verified(let value): info = value
        case .unverified(let value, _): info = value
        }
        return info.willAutoRenew ? info.autoRenewPreference : nil
      }
    }
    return nil
  }
}
