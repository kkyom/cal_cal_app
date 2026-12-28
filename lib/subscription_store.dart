/// 구독 결제가 기대는 바깥 두 곳, 스토어(StoreKit)와 서버 확인(`verifyPurchase`)을
/// 감싼 자리. `SubscriptionService`는 이 둘만 거쳐 바깥과 이야기하므로, 테스트는
/// 가짜를 끼워 구매·복원 흐름을 시험한다.
library;

import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'pro_access.dart';

/// 스토어 결제 창구. iOS에서는 [InAppPurchaseStore]가 StoreKit 2를 쓴다.
abstract interface class PurchaseStore {
  /// 구매·복원·갱신 결과. 결제 창을 닫은 뒤에도, 앱을 다시 켰을 때 끝내지 못한
  /// 거래도 여기로 온다.
  Stream<List<PurchaseDetails>> get purchaseStream;

  /// 이 기기에서 결제할 수 있는지(스크린 타임 제한 등이면 false).
  Future<bool> isAvailable();

  Future<ProductDetailsResponse> queryProductDetails(Set<String> productIds);

  /// 결제 창을 띄운다. 결과는 [purchaseStream]으로 온다. [appAccountToken]은
  /// 거래에 실려 서버가 어느 앱 계정의 구매인지 찾는 데 쓴다.
  Future<bool> buySubscription(
    ProductDetails product, {
    required String appAccountToken,
  });

  /// 거래를 끝낸다(StoreKit `Transaction.finish`). 끝내지 않은 거래는 앱을 켤
  /// 때마다 [purchaseStream]으로 다시 온다.
  Future<void> completePurchase(PurchaseDetails purchase);

  /// 이 Apple ID의 살아 있는 구독을 [purchaseStream]으로 다시 보낸다. 없으면
  /// 빈 목록이 한 번 온다(StoreKit 2).
  Future<void> restorePurchases();

  /// 이 기기 Apple 계정의 살아 있는 구독 갱신 정보. [productIds]는 같은 구독
  /// 묶음의 상품들이다. 구독이 없으면 null. 값은 `willAutoRenew`(bool),
  /// `expiresAtMillis`(int, 이번 기간이 끝나는 때), `nextProductId`(String, 다른
  /// 기간으로 바꾸기를 예약해 뒀을 때만), `productId`(String, 지금 상품),
  /// `price`(double, 지금 상품에 실제로 내는 가격), `nextPrice`(double, 예약한
  /// 상품의 갱신 가격), `currency`(String, 두 가격의 통화)이고, 모르는 값은 빠져
  /// 있다.
  Future<Map<String, Object?>?> renewalInfo(Set<String> productIds);
}

/// [InAppPurchase]를 그대로 쓰는 [PurchaseStore]. iOS에서만 만든다. 다른
/// 플랫폼에서 만들면 그 플랫폼의 결제 라이브러리가 깨어난다.
class InAppPurchaseStore implements PurchaseStore {
  InAppPurchaseStore([InAppPurchase? iap])
    : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _iap.purchaseStream;

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> productIds) =>
      _iap.queryProductDetails(productIds);

  // iOS의 자동 갱신 구독은 buyNonConsumable로 산다(in_app_purchase 안내).
  @override
  Future<bool> buySubscription(
    ProductDetails product, {
    required String appAccountToken,
  }) => _iap.buyNonConsumable(
    purchaseParam: PurchaseParam(
      productDetails: product,
      applicationUserName: appAccountToken,
    ),
  );

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);

  @override
  Future<void> restorePurchases() => _iap.restorePurchases();

  /// 결제 플러그인은 갱신 정보를 내주지 않아, 앱의 iOS 코드
  /// (`ios/Runner/AppDelegate.swift`)가 StoreKit 2의 구독 상태에서 읽어 준다.
  static const MethodChannel _channel = MethodChannel(
    'cal_cal_app/subscription',
  );

  @override
  Future<Map<String, Object?>?> renewalInfo(Set<String> productIds) => _channel
      .invokeMapMethod<String, Object?>('renewalInfo', productIds.toList());
}

/// 서버가 거래를 확인한 결과.
enum PurchaseVerification {
  /// 확인했고 구독이 살아 있다. `subscriptions/{uid}`가 갱신됐다.
  active,

  /// 확인했지만 만료·환불돼 구독이 아니다.
  inactive,

  /// 다른 앱 계정으로 산 구독이다(`verifyPurchase`의 permission-denied).
  otherAccount,

  /// 다시 해도 안 되는 거절(거래에 appAccountToken이 없음 등).
  rejected,

  /// 네트워크·서버 사정으로 확인하지 못했다. 거래를 끝내지 않고 두면 다음에
  /// 앱을 켤 때 다시 확인한다.
  retryLater;

  /// 서버가 이 거래를 본 것인지. 본 거래는 끝내고([PurchaseStore.completePurchase]),
  /// 못 본 거래는 다음 실행 때 다시 확인하도록 남겨 둔다.
  bool get isSettled => this != retryLater;
}

/// 거래 하나를 서버에 확인받는 자리.
abstract interface class PurchaseVerifier {
  Future<PurchaseVerification> verify(String transactionId);
}

/// Cloud Function `verifyPurchase`로 확인한다. 서버가 App Store Server API로
/// 거래를 다시 받아 서명을 검증하고, appAccountToken이 호출한 계정 것일 때만
/// `subscriptions/{uid}`를 쓴다.
class CloudPurchaseVerifier implements PurchaseVerifier {
  const CloudPurchaseVerifier();

  @override
  Future<PurchaseVerification> verify(String transactionId) async {
    try {
      final result =
          await FirebaseFunctions.instanceFor(region: 'asia-northeast3')
              .httpsCallable('verifyPurchase')
              .call<Map<String, dynamic>>({'transactionId': transactionId});
      return result.data['isPro'] == true
          ? PurchaseVerification.active
          : PurchaseVerification.inactive;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('구독 확인 실패(${e.code}): ${e.message}');
      return verificationFromErrorCode(e.code);
    } catch (e) {
      debugPrint('구독 확인 실패: $e');
      return PurchaseVerification.retryLater;
    }
  }
}

/// `verifyPurchase` 오류 코드를 확인 결과로 옮긴다. 서버가 거래를 보고 거절한
/// 코드만 끝난 것으로 보고, 나머지(네트워크·배포 전 not-found·internal 등)는
/// 다시 확인한다.
@visibleForTesting
PurchaseVerification verificationFromErrorCode(String code) => switch (code) {
  'permission-denied' => PurchaseVerification.otherAccount,
  'failed-precondition' || 'invalid-argument' => PurchaseVerification.rejected,
  _ => PurchaseVerification.retryLater,
};

/// 디버그 빌드에서 `--dart-define=FAKE_PURCHASE_VERIFY=true`로 켜는 가짜 확인.
///
/// 서버 함수를 배포하기 전, Xcode StoreKit 설정 파일(.storekit)로 시뮬레이터에서
/// 구매·복원 흐름을 끝까지 시험하려고 둔다. 늘 구독이 살아 있다고 답하고, 구독
/// 전용 화면이 열리도록 [debugProOverride]를 켠다. 릴리즈 빌드에서는 쓰지 않는다
/// (`SubscriptionService.serverSideFor`가 디버그 빌드일 때만 고른다). 계정 토큰도
/// 서버에서 받지 않도록 [debugFakeAppAccountToken]과 늘 함께 쓴다.
class DebugFakePurchaseVerifier implements PurchaseVerifier {
  const DebugFakePurchaseVerifier();

  @override
  Future<PurchaseVerification> verify(String transactionId) async {
    debugPrint('(디버그) 가짜 구독 확인: $transactionId');
    debugProOverride.value = true;
    return PurchaseVerification.active;
  }
}

/// [DebugFakePurchaseVerifier]와 함께 쓰는 가짜 계정 토큰. 기기에서 만든 UUID다.
///
/// 진짜 토큰은 서버 함수(`getOrCreateAppAccountToken`)가 발급한다. 그 함수를
/// 배포하기 전에는 처음 사는 계정이 결제 창도 못 보고 준비 실패로 끝나므로,
/// 가짜 확인을 켰을 때는 서버에 묻지 않는다. 가짜 확인은 토큰을 보지 않아 부를
/// 때마다 새로 만들어도 된다.
Future<String> debugFakeAppAccountToken() async {
  final token = randomUuidV4(Random.secure());
  debugPrint('(디버그) 가짜 계정 토큰: $token');
  return token;
}

/// 무작위 UUID(RFC 4122 4판)를 소문자 `8-4-4-4-12` 꼴로 만든다. StoreKit은 UUID
/// 꼴이 아닌 appAccountToken을 오류 없이 버리고 거래에 싣지 않는다.
@visibleForTesting
String randomUuidV4(Random random) {
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // 판 번호 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // 변형 10xx
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
  return [
    hex.sublist(0, 4),
    hex.sublist(4, 6),
    hex.sublist(6, 8),
    hex.sublist(8, 10),
    hex.sublist(10),
  ].map((part) => part.join()).join('-');
}
