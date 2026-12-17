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
  /// 다른 기간으로 바꾸기를 예약해 뒀으면, 다음 결제일부터 이어질 그 상품 ID.
  /// 예약이 없거나(다음에도 지금 상품) 구독이 없거나 자동 갱신을 껐으면 nil.
  ///
  /// 지금 상품은 서버 문서가 아니라 StoreKit 값과 견준다. 갱신으로 상품이 막 바뀐
  /// 뒤 서버 문서가 늦어도, 이미 쓰는 상품을 예약으로 잘못 알리지 않는다.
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
        // 가족 공유로 받은 구독은 다른 사람의 갱신 설정이라 건너뛴다.
        let transaction: StoreKit.Transaction
        switch status.transaction {
        case .verified(let value): transaction = value
        case .unverified(let value, _): transaction = value
        }
        guard transaction.ownershipType == .purchased else { continue }
        let info: Product.SubscriptionInfo.RenewalInfo
        switch status.renewalInfo {
        case .verified(let value): info = value
        case .unverified(let value, _): info = value
        }
        guard info.willAutoRenew, let next = info.autoRenewPreference,
          next != info.currentProductID
        else { return nil }
        return next
      }
    }
    return nil
  }
}
