/// 구독 결제(App Store 자동 갱신 구독, StoreKit 2).
///
/// 상품 불러오기·구매·복원을 맡는다. 결제 결과는 서버(`verifyPurchase`)가 확인해
/// `subscriptions/{uid}`에 쓰고, 구독 여부는 늘 [isProUser]로 읽는다. 이 파일은
/// 구독 여부를 스스로 정하지 않는다.
///
/// iOS에서만 동작한다. 다른 플랫폼에서는 [SubscriptionPurchases.isSupported]가
/// false이고, 구매·복원은 [SubscriptionFailure.notSupported]로 바로 끝난다.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'firestore_service.dart';
import 'pro_access.dart';
import 'subscription_store.dart';

/// 월 구독 상품. 가격은 App Store Connect에서 정한다.
const String kProMonthlyProductId = 'com.kyom.calCalApp.pro_monthly';

/// 6개월 구독 상품. 두 상품은 같은 구독 그룹에 둔다.
const String kProSixMonthsProductId = 'com.kyom.calCalApp.pro_6months';

/// 구독 상품. 화면은 productId 글자 대신 이것을 쓴다. 순서는 페이월이 내세우는
/// 차례(6개월이 기본)다.
enum SubscriptionPlan {
  sixMonths(kProSixMonthsProductId, 6, 'six_months'),
  monthly(kProMonthlyProductId, 1, 'monthly');

  const SubscriptionPlan(this.productId, this.months, this.analyticsValue);

  final String productId;

  /// 한 번 결제로 이어지는 개월 수.
  final int months;

  /// Analytics `paywall_buy_tap`·`paywall_subscribed`의 `plan` 값.
  final String analyticsValue;

  /// 이 앱 상품이 아니면 null.
  static SubscriptionPlan? fromProductId(String productId) {
    for (final plan in values) {
      if (plan.productId == productId) return plan;
    }
    return null;
  }
}

/// 이 기기 Apple 계정 구독의 갱신 정보(StoreKit). 구독 화면이 다음 결제일, 실제로
/// 내는 가격, 예약해 둔 상품을 보이는 데 쓴다. 화면에 보이기만 하는 값이고, 구독 여부는
/// 서버 문서(`subscriptions/{uid}`)로 따진다.
@immutable
class SubscriptionRenewal {
  const SubscriptionRenewal({
    required this.willAutoRenew,
    this.periodEnd,
    this.nextPlan,
    this.plan,
    this.price,
    this.nextPrice,
    this.currencyCode,
  });

  /// 스토어 창구가 준 맵([PurchaseStore.renewalInfo])을 읽는다. 모르는 값은
  /// 없는 것으로 본다.
  factory SubscriptionRenewal.fromStore(Map<String, Object?> info) {
    final willAutoRenew = info['willAutoRenew'] == true;
    final millis = info['expiresAtMillis'];
    final next = info['nextProductId'];
    final product = info['productId'];
    final currency = info['currency'];
    final nextPlan = willAutoRenew && next is String
        ? SubscriptionPlan.fromProductId(next)
        : null;
    return SubscriptionRenewal(
      willAutoRenew: willAutoRenew,
      periodEnd: millis is int
          ? DateTime.fromMillisecondsSinceEpoch(millis)
          : null,
      nextPlan: nextPlan,
      plan: product is String ? SubscriptionPlan.fromProductId(product) : null,
      price: _positive(info['price']),
      nextPrice: nextPlan == null ? null : _positive(info['nextPrice']),
      currencyCode: currency is String ? currency : null,
    );
  }

  static double? _positive(Object? value) =>
      value is num && value > 0 ? value.toDouble() : null;

  /// 자동 갱신이 켜져 있는지. 꺼져 있으면 [periodEnd]에 구독이 끝난다.
  final bool willAutoRenew;

  /// 이번 기간이 끝나는 때. 자동 갱신이 켜져 있으면 다음 결제일이다.
  final DateTime? periodEnd;

  /// 다른 기간으로 바꾸기를 예약해 뒀으면, 다음 결제일부터 이어질 그 상품.
  /// 예약이 없거나(다음에도 지금 상품) 자동 갱신을 껐으면 null.
  final SubscriptionPlan? nextPlan;

  /// 지금 쓰는 상품. [price]가 어느 상품의 값인지 알린다. 모르면 null.
  final SubscriptionPlan? plan;

  /// [plan]에 실제로 내는 가격. 스토어 가격을 올려도 기존 구독자 가격을 유지하면
  /// [SubscriptionProduct.rawPrice](새로 살 때의 가격)와 다르다. 모르면 null.
  final double? price;

  /// [nextPlan]의 갱신 가격. 예약이 없거나 모르면 null.
  final double? nextPrice;

  /// [price]·[nextPrice]의 ISO 4217 통화 코드.
  final String? currencyCode;

  /// 이 구독자가 [product]에 내는(예약했으면 낼) 가격. 이 구독과 상관없는
  /// 상품이거나, 통화가 다르거나, 모르면 null.
  double? priceOf(SubscriptionProduct product) {
    if (currencyCode != product.currencyCode) return null;
    if (product.plan == plan) return price;
    if (product.plan == nextPlan) return nextPrice;
    return null;
  }
}

/// 스토어에서 불러온 상품 하나. 가격은 스토어가 현지화한 값이다.
@immutable
class SubscriptionProduct {
  const SubscriptionProduct({
    required this.plan,
    required this.priceLabel,
    required this.rawPrice,
    required this.currencyCode,
    this.currencySymbol = '',
  });

  final SubscriptionPlan plan;

  /// 스토어가 현지화한 가격 글자. 예: `₩9,900`.
  final String priceLabel;

  /// 가격 숫자. 예: `9900.0`. 월 환산·절약률을 셈할 때 쓴다.
  final double rawPrice;

  /// ISO 4217 통화 코드. 예: `KRW`.
  final String currencyCode;

  /// 통화 기호. 예: `₩`. 스토어가 주지 않으면 빈 글자.
  final String currencySymbol;

  int get months => plan.months;

  /// 한 달로 나눈 가격 숫자. 글자로 바꾸는 일은 화면이 한다.
  double get rawPricePerMonth => rawPrice / months;

  @override
  bool operator ==(Object other) =>
      other is SubscriptionProduct &&
      other.plan == plan &&
      other.priceLabel == priceLabel &&
      other.rawPrice == rawPrice &&
      other.currencyCode == currencyCode &&
      other.currencySymbol == currencySymbol;

  @override
  int get hashCode =>
      Object.hash(plan, priceLabel, rawPrice, currencyCode, currencySymbol);

  @override
  String toString() => 'SubscriptionProduct(${plan.name}, $priceLabel)';
}

/// 구매·복원 중 무엇을 하고 있는지.
enum PurchaseFlowAction { purchase, restore }

/// 구매·복원 한 번의 진행 상태.
enum PurchaseFlowStatus {
  /// 아직 아무것도 하지 않았다.
  idle,

  /// 대기: 결제 창이나 서버 확인을 기다리는 중이다. 버튼은 `primaryCtaBusy`로
  /// 글자를 그대로 둔 채 기다린다.
  processing,

  /// 성공: 서버가 구독을 확인했다(구매·복원 모두). 구독 문서가 실시간으로 도착할
  /// 때까지 잠깐(최대 5초) 기다린 뒤 알리므로, 보통 이때 [isProUser]가 true다.
  success,

  /// 취소: 사용자가 결제 창을 닫았다.
  cancelled,

  /// 승인 대기: 자녀 구매 요청·추가 인증 등으로 결제가 미뤄졌다. 승인되면 앱이
  /// 알아서 서버 확인을 받는다.
  awaitingApproval,

  /// 복원할 구독 없음: 이 Apple ID에 살아 있는 구독이 없다.
  nothingToRestore,

  /// 바로 변경: 구독 중에 등급이 더 높은 상품(1개월 → 6개월)을 결제했다. 새
  /// 거래로 바로 결제되고, 쓰던 상품의 남은 기간은 Apple이 환불한다. 등급은 App
  /// Store Connect 구독 묶음에서 정한다(6개월이 1단계, 1개월이 2단계).
  changed,

  /// 변경 예약: 구독 중에 등급이 더 낮은 상품(6개월 → 1개월)을 골랐다. StoreKit이
  /// 새 거래를 만들지 않고, 다음 결제일부터 그 상품으로 바뀌도록 예약만 한다. 지금
  /// 구독은 그대로 이어진다.
  changeScheduled,

  /// 다른 계정의 구독: 이 Apple ID의 구독이 다른 앱 계정에 묶여 있다. 구매·복원
  /// 모두 이렇게 끝날 수 있다. 결제한 계정으로 로그인해야 쓸 수 있다.
  otherAccount,

  /// 실패: [PurchaseFlowState.failure]에 까닭이 있다.
  failed,
}

/// [PurchaseFlowStatus.failed]의 까닭.
enum SubscriptionFailure {
  /// iOS가 아니다.
  notSupported,

  /// 이 기기에서 결제할 수 없다(스크린 타임 제한, 스토어 연결 안 됨).
  storeUnavailable,

  /// 상품을 불러오지 못했다(App Store Connect 등록 전, 네트워크).
  productNotFound,

  /// 다른 구매·복원이 진행 중이다. 이때는 [SubscriptionPurchases.flow]를 바꾸지
  /// 않는다.
  busy,

  /// 결제 창을 띄우기 전 준비(계정 토큰 발급)에 실패했다. 결제되지 않았다.
  preparationFailed,

  /// 스토어가 오류를 냈다.
  storeError,

  /// 스토어가 결제를 받아 주지 않았는데, 이 Apple 계정이 이미 구독 중일 수 있다.
  /// 구독을 자동으로 다시 이어 보았지만([SubscriptionPurchases.buy]) 잇지 못했다.
  /// 화면은 구매 복원을 눌러 보라고 안내한다.
  maybeSubscribed,

  /// 결제·복원은 됐지만 서버 확인을 받지 못했다. 다음에 앱을 켜면 다시 확인한다.
  notConfirmed,

  /// 서버가 거래를 보고 구독으로 인정하지 않았다(만료·환불 등).
  rejected,
}

/// 구매·복원의 진행 상태와 결과. [SubscriptionPurchases.flow]로 듣거나 `buy`·
/// `restore`의 반환값으로 받는다.
@immutable
class PurchaseFlowState {
  const PurchaseFlowState(this.status, {this.action, this.plan, this.failure});

  static const PurchaseFlowState idle = PurchaseFlowState(
    PurchaseFlowStatus.idle,
  );

  final PurchaseFlowStatus status;

  /// 구매인지 복원인지. [idle]이면 null.
  final PurchaseFlowAction? action;

  /// 구매일 때 고른 상품. 복원이면 null.
  final SubscriptionPlan? plan;

  /// [PurchaseFlowStatus.failed]일 때만 있다.
  final SubscriptionFailure? failure;

  /// 처리 중이라 버튼을 `primaryCtaBusy`로 둘 때.
  bool get isBusy => status == PurchaseFlowStatus.processing;

  @override
  bool operator ==(Object other) =>
      other is PurchaseFlowState &&
      other.status == status &&
      other.action == action &&
      other.plan == plan &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(status, action, plan, failure);

  @override
  String toString() =>
      'PurchaseFlowState(${status.name}, action: ${action?.name}, '
      'plan: ${plan?.name}, failure: ${failure?.name})';
}

/// 페이월이 기대는 구독 결제 기능. 앱은 [SubscriptionService.instance]를 쓰고,
/// 위젯 테스트는 이것을 구현한 가짜를 끼운다.
abstract interface class SubscriptionPurchases {
  /// 이 플랫폼에서 결제할 수 있는지(iOS만 true). false면 진입점을 숨긴다.
  bool get isSupported;

  /// 지금 진행 상태. 마지막 결과가 다음 구매·복원 전까지 남아 있다.
  ValueListenable<PurchaseFlowState> get flow;

  /// 두 상품을 스토어에서 불러온다. 못 받은 상품은 맵에 없다(스토어 연결 안 됨,
  /// App Store Connect 등록 전, iOS가 아님 등이면 빈 맵).
  Future<Map<SubscriptionPlan, SubscriptionProduct>> loadProducts();

  /// [plan]을 산다. 결제 창을 닫고 서버 확인까지 끝나면 결과를 돌려준다.
  ///
  /// 스토어가 결제를 받아 주지 않으면 이 Apple 계정의 구독을 한 번 자동으로
  /// 되살려 본다(앱은 모르지만 Apple 계정은 이미 구독 중인 경우: 재설치, 다른
  /// 기기). 되살렸으면 결과는 복원 성공([PurchaseFlowAction.restore]의
  /// [PurchaseFlowStatus.success])이다.
  Future<PurchaseFlowState> buy(SubscriptionPlan plan);

  /// 이 Apple ID의 구독을 되살린다. 결제한 앱 계정으로 로그인해 있어야 한다
  /// (다른 계정이면 [PurchaseFlowStatus.otherAccount]).
  Future<PurchaseFlowState> restore();

  /// 구독의 갱신 정보(다음 결제일, 자동 갱신 여부, 예약해 둔 상품). 구독이
  /// 없거나 읽지 못하면 null. 기기의 Apple 계정 기준이다.
  Future<SubscriptionRenewal?> loadRenewal();
}

/// [SubscriptionPurchases]의 실제 구현. StoreKit 2 거래를 받아 서버 확인을 거친다.
///
/// 서버가 확인한 거래만 끝낸다([PurchaseStore.completePurchase]). 네트워크 등으로
/// 확인하지 못한 거래는 끝내지 않고 두어, 다음에 앱을 켤 때 StoreKit이 다시 보내면
/// 그때 다시 확인한다.
class SubscriptionService implements SubscriptionPurchases {
  /// 테스트는 가짜 스토어·확인을 끼워 만든다. 앱은 [instance]를 쓴다.
  @visibleForTesting
  SubscriptionService({
    required this.isSupported,
    required PurchaseStore Function() createStore,
    required PurchaseVerifier verifier,
    required Future<String> Function() appAccountToken,
    required Future<void> Function() awaitProActive,
    bool Function()? isProActive,
    this.purchaseResultTimeout = const Duration(minutes: 2),
    this.restoreResultTimeout = const Duration(seconds: 10),
  }) : _createStore = createStore,
       _verifier = verifier,
       _appAccountToken = appAccountToken,
       _awaitProActive = awaitProActive,
       _isProActive = isProActive ?? _neverPro;

  static bool _neverPro() => false;

  static SubscriptionService? _instance;

  /// 앱 전체가 함께 쓰는 하나. 처음 부를 때 만든다. iOS가 아니면 스토어를 만들지
  /// 않는다.
  static SubscriptionService get instance => _instance ??= _createInstance();

  static SubscriptionService _createInstance() {
    final server = serverSideFor(
      debugBuild: kDebugMode,
      fakeRequested: _fakeVerifyRequested,
    );
    return SubscriptionService(
      isSupported: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
      createStore: InAppPurchaseStore.new,
      verifier: server.verifier,
      appAccountToken: server.appAccountToken,
      awaitProActive: _awaitProFromFirestore,
      isProActive: isProUser,
    );
  }

  /// `--dart-define=FAKE_PURCHASE_VERIFY=true`. 디버그 빌드에서만 본다
  /// ([serverSideFor]).
  static const bool _fakeVerifyRequested = bool.fromEnvironment(
    'FAKE_PURCHASE_VERIFY',
  );

  /// 서버에 기대는 두 자리(거래 확인, 계정 토큰)를 한 쌍으로 고른다. 디버그
  /// 빌드에서 가짜 확인을 켰을 때만 둘 다 가짜고, 그 밖에는 둘 다 서버다. 하나만
  /// 가짜면 서버 함수를 배포하기 전에는 결제 창을 띄우기 전에 막힌다.
  @visibleForTesting
  static ({
    PurchaseVerifier verifier,
    Future<String> Function() appAccountToken,
  })
  serverSideFor({required bool debugBuild, required bool fakeRequested}) =>
      debugBuild && fakeRequested
      ? (
          verifier: const DebugFakePurchaseVerifier(),
          appAccountToken: debugFakeAppAccountToken,
        )
      : (
          verifier: const CloudPurchaseVerifier(),
          appAccountToken: FirestoreService.ensureAppAccountToken,
        );

  @override
  final bool isSupported;

  /// 결제 창을 닫은 뒤 결과(와 서버 확인)를 기다리는 시간. 넘기면
  /// [SubscriptionFailure.notConfirmed]로 끝낸다.
  final Duration purchaseResultTimeout;

  /// 복원을 부른 뒤 스토어가 복원 목록을 보내기를 기다리는 시간. 넘기면 복원할
  /// 것이 없다고 본다.
  final Duration restoreResultTimeout;

  final PurchaseStore Function() _createStore;
  final PurchaseVerifier _verifier;
  final Future<String> Function() _appAccountToken;
  final Future<void> Function() _awaitProActive;

  /// 앱이 지금 구독 중으로 알고 있는지. 구독 중인 사용자의 상품 바꾸기가 실패했을
  /// 때는 구독을 되살려 보지 않는다(되살릴 것이 없고, 실패가 성공으로 읽힌다).
  final bool Function() _isProActive;

  late final PurchaseStore _store = _createStore();

  final ValueNotifier<PurchaseFlowState> _flow = ValueNotifier(
    PurchaseFlowState.idle,
  );

  @override
  ValueListenable<PurchaseFlowState> get flow => _flow;

  final Map<SubscriptionPlan, ProductDetails> _details = {};
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  /// 스트림으로 온 거래를 한 묶음씩 차례로 처리한다.
  Future<void> _queue = Future<void>.value();

  _PendingPurchase? _pendingPurchase;
  Completer<List<PurchaseDetails>>? _pendingRestore;

  /// 서버 확인을 못 받아 끝내지 않고 남겨 둔 결제(거래 번호 → 거래). StoreKit은
  /// 같은 상품에 끝나지 않은 거래가 있으면 새 결제 창을 열지 않으므로, 구매·복원
  /// 전에 이것부터 다시 확인해 끝낸다. 로그아웃해도 비우지 않는다(서버가 다른
  /// 계정의 결제라고 답하면 그때 끝낸다).
  final Map<String, PurchaseDetails> _unconfirmed = {};

  /// 구매 결과 듣기를 시작한다. 로그인(Firestore 준비) 직후 부른다. 결제 창을 닫은
  /// 뒤 오는 결과, 승인된 대기 구매, 갱신, 앞서 끝내지 못한 거래도 서버 확인을
  /// 거친다.
  void start() {
    if (!isSupported) return;
    unawaited(_purchaseSub?.cancel());
    _purchaseSub = _store.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) => debugPrint('구독: 구매 결과 스트림 오류: $e'),
    );
  }

  /// 로그아웃·탈퇴 때 부른다. 진행 중이던 구매·복원은 실패로 끝낸다.
  void stop() {
    unawaited(_purchaseSub?.cancel());
    _purchaseSub = null;
    _resolvePurchase(
      _pendingPurchase,
      PurchaseFlowStatus.failed,
      SubscriptionFailure.notConfirmed,
    );
    final restore = _pendingRestore;
    _pendingRestore = null;
    if (restore != null && !restore.isCompleted) {
      restore.completeError(StateError('구독: 복원 중 로그아웃'));
    }
  }

  @override
  Future<SubscriptionRenewal?> loadRenewal() async {
    if (!isSupported) return null;
    try {
      final info = await _store.renewalInfo({
        for (final plan in SubscriptionPlan.values) plan.productId,
      });
      return info == null ? null : SubscriptionRenewal.fromStore(info);
    } catch (e) {
      debugPrint('구독: 갱신 정보를 읽지 못함: $e');
      return null;
    }
  }

  @override
  Future<Map<SubscriptionPlan, SubscriptionProduct>> loadProducts() async {
    if (!isSupported) return const {};
    try {
      if (!await _store.isAvailable()) return const {};
      return await _queryProducts();
    } catch (e) {
      debugPrint('구독: 상품을 불러오지 못함: $e');
      return const {};
    }
  }

  Future<Map<SubscriptionPlan, SubscriptionProduct>> _queryProducts() async {
    final response = await _store.queryProductDetails({
      for (final plan in SubscriptionPlan.values) plan.productId,
    });
    if (response.error != null) {
      debugPrint('구독: 상품 조회 오류: ${response.error}');
    }
    if (response.notFoundIDs.isNotEmpty) {
      debugPrint('구독: 스토어에 없는 상품: ${response.notFoundIDs}');
    }
    final products = <SubscriptionPlan, SubscriptionProduct>{};
    for (final details in response.productDetails) {
      final plan = SubscriptionPlan.fromProductId(details.id);
      if (plan == null) continue;
      _details[plan] = details;
      products[plan] = SubscriptionProduct(
        plan: plan,
        priceLabel: details.price,
        rawPrice: details.rawPrice,
        currencyCode: details.currencyCode,
        currencySymbol: details.currencySymbol,
      );
    }
    return Map.unmodifiable(products);
  }

  @override
  Future<PurchaseFlowState> buy(SubscriptionPlan plan) async {
    PurchaseFlowState failedWith(SubscriptionFailure failure) =>
        PurchaseFlowState(
          PurchaseFlowStatus.failed,
          action: PurchaseFlowAction.purchase,
          plan: plan,
          failure: failure,
        );

    if (!isSupported) {
      return _settle(failedWith(SubscriptionFailure.notSupported));
    }
    if (_flow.value.isBusy) return failedWith(SubscriptionFailure.busy);
    _flow.value = PurchaseFlowState(
      PurchaseFlowStatus.processing,
      action: PurchaseFlowAction.purchase,
      plan: plan,
    );
    _ensureListening();

    // 앞선 결제를 다시 확인하면 구독 문서가 바뀔 수 있어 그 전에 읽어 둔다.
    final replacing = _isProActive();

    // 이 상품의 앞선 결제를 서버 확인 없이 남겨 두었으면 새 결제 창 대신 그것을
    // 다시 확인한다. 만료·거절로 끝난 결제였으면 새로 산다.
    final earlier = (await _retryUnconfirmed())[plan.productId];
    if (earlier != null &&
        earlier != PurchaseVerification.inactive &&
        earlier != PurchaseVerification.rejected) {
      if (earlier == PurchaseVerification.active) await _awaitProActive();
      final (status, failure) = _purchaseResultOf(
        earlier,
        replacing: replacing,
      );
      return _settle(
        PurchaseFlowState(
          status,
          action: PurchaseFlowAction.purchase,
          plan: plan,
          failure: failure,
        ),
      );
    }

    var product = _details[plan];
    if (product == null) {
      if (!await _isStoreAvailable()) {
        return _settle(failedWith(SubscriptionFailure.storeUnavailable));
      }
      try {
        await _queryProducts();
      } catch (e) {
        debugPrint('구독: 상품을 불러오지 못함: $e');
      }
      product = _details[plan];
      if (product == null) {
        return _settle(failedWith(SubscriptionFailure.productNotFound));
      }
    }

    final String token;
    try {
      token = await _appAccountToken();
    } catch (e) {
      debugPrint('구독: 계정 토큰을 받지 못함: $e');
      return _settle(failedWith(SubscriptionFailure.preparationFailed));
    }

    final pending = _PendingPurchase(plan, replacing: replacing);
    _pendingPurchase = pending;
    try {
      final started = await _store.buySubscription(
        product,
        appAccountToken: token,
      );
      if (!started) {
        _resolvePurchase(
          pending,
          PurchaseFlowStatus.failed,
          SubscriptionFailure.storeError,
        );
      }
      // 결제 창이 닫혔다. 이 뒤에 오는 거래가 이 결제의 결과다([_onPurchases]).
      pending.sheetClosed = true;
    } catch (e) {
      debugPrint('구독: 결제 창을 띄우지 못함: $e');
      if (!_isUnfinishedTransactionError(e)) {
        if (identical(_pendingPurchase, pending)) _pendingPurchase = null;
        return _settle(await _reconnectAfterStoreError(plan, e));
      }
      // 앞선 결제가 끝나지 않은 채 남아 있으면 StoreKit이 결제 창을 거절한다. 그
      // 결제는 다음 실행 때 다시 확인되므로 '확인 못 함'으로 알린다.
      _resolvePurchase(
        pending,
        PurchaseFlowStatus.failed,
        SubscriptionFailure.notConfirmed,
      );
    }

    final result = await pending.completer.future.timeout(
      purchaseResultTimeout,
      onTimeout: () {
        if (identical(_pendingPurchase, pending)) _pendingPurchase = null;
        return failedWith(SubscriptionFailure.notConfirmed);
      },
    );
    return _settle(result);
  }

  @override
  Future<PurchaseFlowState> restore() async {
    PurchaseFlowState restoreState(
      PurchaseFlowStatus status, [
      SubscriptionFailure? failure,
    ]) => PurchaseFlowState(
      status,
      action: PurchaseFlowAction.restore,
      failure: failure,
    );

    if (!isSupported) {
      return _settle(
        restoreState(
          PurchaseFlowStatus.failed,
          SubscriptionFailure.notSupported,
        ),
      );
    }
    if (_flow.value.isBusy) {
      return restoreState(PurchaseFlowStatus.failed, SubscriptionFailure.busy);
    }
    _flow.value = restoreState(PurchaseFlowStatus.processing);
    _ensureListening();

    // 앞서 확인 못 한 결제가 이제 확인되면 그것으로 복원이 끝난다.
    final retried = await _retryUnconfirmed();
    if (retried.containsValue(PurchaseVerification.active)) {
      await _awaitProActive();
      return _settle(restoreState(PurchaseFlowStatus.success));
    }

    return _settle(await _restoreFromStore());
  }

  /// 스토어가 결제를 받아 주지 않았을 때([error]) 이 Apple 계정의 구독을 한 번
  /// 되살려 본다.
  ///
  /// Apple 계정은 이미 구독 중인데 앱이 모르면(재설치, 다른 기기, 다른 앱 계정으로
  /// 로그인) StoreKit은 '이미 구독 중' 창을 띄운 뒤 결제를 오류로 끝낸다. 그 오류는
  /// `StoreKitError.unknown`이라 다른 실패와 확실히 가를 수 없어, 묻지 않고
  /// 되살려 본다. 복원은 기기에 있는 구독 목록만 읽어 창을 띄우지 않는다.
  ///
  /// - 되살렸으면 복원 성공.
  /// - 다른 앱 계정의 구독이면 [PurchaseFlowStatus.otherAccount].
  /// - 구독을 찾았지만 서버 확인을 못 받았거나 복원이 실패하면
  ///   [SubscriptionFailure.maybeSubscribed].
  /// - 구독이 없거나 서버가 거절했으면 여느 실패([SubscriptionFailure.storeError])다. 다만 오류가
  ///   '이미 구독 중'일 때의 그 모양이면 [SubscriptionFailure.maybeSubscribed].
  Future<PurchaseFlowState> _reconnectAfterStoreError(
    SubscriptionPlan plan,
    Object error,
  ) async {
    PurchaseFlowState purchaseState(
      PurchaseFlowStatus status, [
      SubscriptionFailure? failure,
    ]) => PurchaseFlowState(
      status,
      action: PurchaseFlowAction.purchase,
      plan: plan,
      failure: failure,
    );

    if (_isProActive()) {
      return purchaseState(
        PurchaseFlowStatus.failed,
        SubscriptionFailure.storeError,
      );
    }
    final restored = await _restoreFromStore();
    debugPrint('구독: 결제 실패 뒤 자동 복원: $restored');
    return switch (restored.status) {
      PurchaseFlowStatus.success => restored,
      PurchaseFlowStatus.otherAccount => purchaseState(
        PurchaseFlowStatus.otherAccount,
      ),
      PurchaseFlowStatus.nothingToRestore => purchaseState(
        PurchaseFlowStatus.failed,
        _isUnexplainedStoreError(error)
            ? SubscriptionFailure.maybeSubscribed
            : SubscriptionFailure.storeError,
      ),
      // 서버가 거절한 구독은 구매 복원을 눌러도 똑같이 거절된다.
      _ when restored.failure == SubscriptionFailure.rejected => purchaseState(
        PurchaseFlowStatus.failed,
        SubscriptionFailure.storeError,
      ),
      _ => purchaseState(
        PurchaseFlowStatus.failed,
        SubscriptionFailure.maybeSubscribed,
      ),
    };
  }

  /// 스토어에 이 Apple 계정의 구독을 다시 보내 달라고 해 서버 확인을 받는다.
  /// 결과만 돌려주고 [flow]는 바꾸지 않는다.
  Future<PurchaseFlowState> _restoreFromStore() async {
    PurchaseFlowState restoreState(
      PurchaseFlowStatus status, [
      SubscriptionFailure? failure,
    ]) => PurchaseFlowState(
      status,
      action: PurchaseFlowAction.restore,
      failure: failure,
    );

    final collector = Completer<List<PurchaseDetails>>();
    // 스토어를 기다리는 사이 로그아웃(stop)으로 오류가 나도 처리되지 않은 오류로
    // 남지 않게 한다. 오류는 아래 await에서 그대로 받는다.
    collector.future.ignore();
    _pendingRestore = collector;
    final List<PurchaseDetails> restored;
    try {
      await _store.restorePurchases();
      restored = await collector.future.timeout(
        restoreResultTimeout,
        onTimeout: () => const [],
      );
    } catch (e) {
      debugPrint('구독: 복원 실패: $e');
      return restoreState(
        PurchaseFlowStatus.failed,
        SubscriptionFailure.storeError,
      );
    } finally {
      if (identical(_pendingRestore, collector)) _pendingRestore = null;
    }

    // 이 앱 상품만, 최근 거래부터 확인한다. 하나라도 살아 있으면 성공이다.
    final ours =
        restored
            .where((p) => SubscriptionPlan.fromProductId(p.productID) != null)
            .toList()
          ..sort(
            (a, b) => _transactionMillis(b).compareTo(_transactionMillis(a)),
          );
    if (ours.isEmpty) {
      return restoreState(PurchaseFlowStatus.nothingToRestore);
    }

    var sawOtherAccount = false;
    var sawRetryLater = false;
    var sawRejected = false;
    for (final purchase in ours) {
      final verification = await _verify(purchase);
      await _settleTransaction(purchase, verification);
      switch (verification) {
        case PurchaseVerification.active:
          await _awaitProActive();
          return restoreState(PurchaseFlowStatus.success);
        case PurchaseVerification.otherAccount:
          sawOtherAccount = true;
        case PurchaseVerification.retryLater:
          sawRetryLater = true;
        case PurchaseVerification.rejected:
          sawRejected = true;
        case PurchaseVerification.inactive:
          break;
      }
    }
    if (sawOtherAccount) {
      return restoreState(PurchaseFlowStatus.otherAccount);
    }
    if (sawRetryLater) {
      return restoreState(
        PurchaseFlowStatus.failed,
        SubscriptionFailure.notConfirmed,
      );
    }
    if (sawRejected) {
      return restoreState(
        PurchaseFlowStatus.failed,
        SubscriptionFailure.rejected,
      );
    }
    return restoreState(PurchaseFlowStatus.nothingToRestore);
  }

  PurchaseFlowState _settle(PurchaseFlowState state) {
    _flow.value = state;
    return state;
  }

  /// [start] 전에 구매·복원을 부르면 결과를 못 받으니 여기서도 듣기 시작한다.
  void _ensureListening() {
    if (_purchaseSub == null) start();
  }

  Future<bool> _isStoreAvailable() async {
    try {
      return await _store.isAvailable();
    } catch (e) {
      debugPrint('구독: 스토어 상태를 읽지 못함: $e');
      return false;
    }
  }

  void _onPurchases(List<PurchaseDetails> batch) {
    // 복원 응답(빈 목록 포함)은 줄을 서지 않고 바로 넘긴다. 앞선 거래의 서버 확인이
    // 길어져도 복원이 시간 초과로 '없음'이 되지 않게 한다.
    final restore = _pendingRestore;
    if (restore != null &&
        batch.every((p) => p.status == PurchaseStatus.restored)) {
      _pendingRestore = null;
      if (!restore.isCompleted) restore.complete(batch);
      return;
    }
    // 결제 창이 닫힌 뒤에 도착한 거래만 '상품 변경'의 결과로 본다. 창이 떠 있는
    // 동안 따로 도착한 갱신 거래를 변경 결과로 잘못 읽지 않게, 처리 차례가 아니라
    // 도착한 때를 기준으로 삼는다.
    final pending = _pendingPurchase;
    final changeFor = pending != null && pending.sheetClosed ? pending : null;
    _queue = _queue.then((_) => _handleBatch(batch, changeFor: changeFor));
  }

  Future<void> _handleBatch(
    List<PurchaseDetails> batch, {
    _PendingPurchase? changeFor,
  }) async {
    for (final purchase in batch) {
      try {
        await _handlePurchase(purchase, changeFor: changeFor);
      } catch (e) {
        debugPrint('구독: 거래 처리 실패(${purchase.productID}): $e');
      }
    }
  }

  /// [changeFor]는 결제 창이 닫힌 뒤에 이 거래가 도착했을 때의 그 구매다.
  Future<void> _handlePurchase(
    PurchaseDetails purchase, {
    _PendingPurchase? changeFor,
  }) async {
    final pending = _pendingPurchase;
    final isPendingPlan =
        pending != null && pending.plan.productId == purchase.productID;
    switch (purchase.status) {
      case PurchaseStatus.pending:
        if (isPendingPlan) {
          _resolvePurchase(pending, PurchaseFlowStatus.awaitingApproval);
        }
      case PurchaseStatus.canceled:
        if (isPendingPlan) {
          _resolvePurchase(pending, PurchaseFlowStatus.cancelled);
        }
        await _finishIfNeeded(purchase);
      case PurchaseStatus.error:
        debugPrint('구독: 스토어 오류: ${purchase.error}');
        if (isPendingPlan) {
          _resolvePurchase(
            pending,
            PurchaseFlowStatus.failed,
            SubscriptionFailure.storeError,
          );
        }
        await _finishIfNeeded(purchase);
      case PurchaseStatus.purchased || PurchaseStatus.restored:
        // 결제 창 밖에서 온 거래(승인된 대기 구매, 갱신, 끝내지 못한 옛 거래)도
        // 서버에 확인받아 구독 문서를 맞춘다.
        final verification = await _verify(purchase);
        await _settleTransaction(purchase, verification);
        if (isPendingPlan && purchase.status == PurchaseStatus.purchased) {
          if (verification == PurchaseVerification.active) {
            await _awaitProActive();
          }
          final (status, failure) = _purchaseResultOf(
            verification,
            replacing: pending.replacing,
          );
          // 처음 잡은 그 구매만 끝낸다. 확인이 길어져 시간을 넘긴 사이 시작된 다음
          // 구매를 이 결과로 끝내지 않는다.
          _resolvePurchase(pending, status, failure);
        } else if (changeFor != null &&
            purchase.status == PurchaseStatus.purchased &&
            purchase.productID != changeFor.plan.productId &&
            SubscriptionPlan.fromProductId(purchase.productID) != null &&
            !_isUpgradedAway(purchase)) {
          // 구독 중에 등급이 낮거나 같은 다른 기간 상품을 고르면 StoreKit은 새 거래
          // 대신 지금 구독의 거래를 돌려준다. 그 구독이 살아 있으면 변경이 예약된
          // 것이다. 바로 바뀌며 끝난 옛 거래는 따로 올 수 있어 결과로 보지 않는다.
          debugPrint(
            '구독: 상품 변경 결과(${purchase.productID} → '
            '${changeFor.plan.productId}): $verification',
          );
          if (verification == PurchaseVerification.active) {
            await _awaitProActive();
            _resolvePurchase(changeFor, PurchaseFlowStatus.changeScheduled);
          } else {
            final (status, failure) = _purchaseResultOf(
              verification,
              replacing: true,
            );
            _resolvePurchase(changeFor, status, failure);
          }
        }
    }
  }

  /// 고른 상품의 거래를 서버가 본 결과. 구독 중에 산 것이면([replacing]) 새
  /// 구독이 아니라 상품이 바로 바뀐 것이다.
  static (PurchaseFlowStatus, SubscriptionFailure?) _purchaseResultOf(
    PurchaseVerification verification, {
    required bool replacing,
  }) => switch (verification) {
    PurchaseVerification.active => (
      replacing ? PurchaseFlowStatus.changed : PurchaseFlowStatus.success,
      null,
    ),
    PurchaseVerification.otherAccount => (
      PurchaseFlowStatus.otherAccount,
      null,
    ),
    PurchaseVerification.retryLater => (
      PurchaseFlowStatus.failed,
      SubscriptionFailure.notConfirmed,
    ),
    PurchaseVerification.inactive || PurchaseVerification.rejected => (
      PurchaseFlowStatus.failed,
      SubscriptionFailure.rejected,
    ),
  };

  /// 기다리던 구매 [pending]을 [status]로 끝낸다. 이미 끝났으면(시간 초과 포함)
  /// 아무것도 하지 않는다.
  void _resolvePurchase(
    _PendingPurchase? pending,
    PurchaseFlowStatus status, [
    SubscriptionFailure? failure,
  ]) {
    if (pending == null || pending.completer.isCompleted) return;
    if (identical(_pendingPurchase, pending)) _pendingPurchase = null;
    pending.completer.complete(
      PurchaseFlowState(
        status,
        action: PurchaseFlowAction.purchase,
        plan: pending.plan,
        failure: failure,
      ),
    );
  }

  Future<PurchaseVerification> _verify(PurchaseDetails purchase) {
    final transactionId = purchase.purchaseID;
    if (transactionId == null || transactionId.isEmpty) {
      debugPrint('구독: 거래 번호가 없어 확인을 미룸(${purchase.productID})');
      return Future.value(PurchaseVerification.retryLater);
    }
    return _verifier.verify(transactionId).then((verification) {
      // 가짜 확인은 구독 문서를 남기지 않는다. 구독 화면이 쓰는 상품을 알 수 있게
      // 여기서 적어 둔다(디버그 빌드 전용).
      if (kDebugMode &&
          _verifier is DebugFakePurchaseVerifier &&
          verification == PurchaseVerification.active) {
        debugProProductId.value = purchase.productID;
      }
      return verification;
    });
  }

  /// 서버가 본 거래는 끝내고, 확인을 못 받은 결제는 다시 확인하려고 남겨 둔다.
  Future<void> _settleTransaction(
    PurchaseDetails purchase,
    PurchaseVerification verification,
  ) async {
    final transactionId = purchase.purchaseID;
    if (verification.isSettled) {
      if (transactionId != null) _unconfirmed.remove(transactionId);
      await _finishIfNeeded(purchase);
    } else if (transactionId != null && purchase.pendingCompletePurchase) {
      _unconfirmed[transactionId] = purchase;
    }
  }

  /// 남겨 둔 결제를 다시 확인한다. 상품별 결과를 돌려준다(같은 상품에 여럿이면
  /// 살아 있는 쪽).
  Future<Map<String, PurchaseVerification>> _retryUnconfirmed() async {
    final results = <String, PurchaseVerification>{};
    for (final purchase in List.of(_unconfirmed.values)) {
      final verification = await _verify(purchase);
      await _settleTransaction(purchase, verification);
      if (results[purchase.productID] != PurchaseVerification.active) {
        results[purchase.productID] = verification;
      }
    }
    return results;
  }

  /// 결제 플러그인은 StoreKit이 던진 오류를 `code` = 오류 이름, `message` = 오류
  /// 종류로 옮긴다. `StoreKitError.unknown`은 '이미 구독 중' 창을 닫았을 때 오는
  /// 모양이다(2026-12-17 Xcode 가짜 결제에서 확인. 네트워크 오류는
  /// `networkError(...)`처럼 이름이 다르다). 다른 까닭으로도 올 수 있다.
  static bool _isUnexplainedStoreError(Object error) =>
      error is PlatformException &&
      error.code == 'unknown' &&
      error.message == 'StoreKitError';

  static bool _isUnfinishedTransactionError(Object error) =>
      error is PlatformException &&
      error.code == 'storekit_duplicate_product_object';

  Future<void> _finishIfNeeded(PurchaseDetails purchase) async {
    if (!purchase.pendingCompletePurchase) return;
    try {
      await _store.completePurchase(purchase);
    } catch (e) {
      debugPrint('구독: 거래를 끝내지 못함(${purchase.productID}): $e');
    }
  }

  /// 더 높은 등급 상품으로 바뀌며 끝난 옛 거래인지(StoreKit `isUpgraded`). 결제
  /// 플러그인은 거래 원문(JSON)을 `localVerificationData`에 담아 준다.
  static bool _isUpgradedAway(PurchaseDetails purchase) {
    try {
      final json = jsonDecode(purchase.verificationData.localVerificationData);
      return json is Map && json['isUpgraded'] == true;
    } on FormatException {
      return false;
    }
  }

  static int _transactionMillis(PurchaseDetails purchase) =>
      int.tryParse(purchase.transactionDate ?? '') ?? 0;

  /// 서버가 구독을 확인한 뒤, 구독 문서가 실시간 리스너로 도착해 [isProUser]가
  /// 켜질 때까지 잠깐 기다린다. 늦어도 성공으로 둔다(서버는 이미 확인했다).
  static Future<void> _awaitProFromFirestore() async {
    if (isProUser()) return;
    final arrived = Completer<void>();
    final sub = FirestoreService.changes.listen((_) {
      if (isProUser() && !arrived.isCompleted) arrived.complete();
    });
    try {
      await arrived.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      debugPrint('구독: 서버 확인 뒤 구독 문서가 늦게 옴');
    } finally {
      await sub.cancel();
    }
  }
}

/// 결제 창을 띄우고 결과를 기다리는 구매 하나.
class _PendingPurchase {
  _PendingPurchase(this.plan, {required this.replacing});

  final SubscriptionPlan plan;

  /// 구독 중에 시작한 결제인지. 새 거래로 끝나면 새 구독이 아니라 상품 변경이다.
  final bool replacing;
  final Completer<PurchaseFlowState> completer = Completer<PurchaseFlowState>();

  /// 결제 창이 닫혔는지(스토어의 결제 호출이 돌아왔는지).
  bool sheetClosed = false;
}
