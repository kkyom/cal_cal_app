import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/pro_access.dart';
import 'package:cal_cal_app/subscription_service.dart';
import 'package:cal_cal_app/subscription_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// 구독 결제 흐름: 가짜 스토어·가짜 서버 확인을 끼워 구매·복원·실패·취소와
/// iOS가 아닐 때를 시험한다.

ProductDetails _product(SubscriptionPlan plan, String price, double raw) =>
    ProductDetails(
      id: plan.productId,
      title: plan.name,
      description: '',
      price: price,
      rawPrice: raw,
      currencyCode: 'KRW',
      currencySymbol: '₩',
    );

final _sixMonths = _product(SubscriptionPlan.sixMonths, '₩9,900', 9900);
final _monthly = _product(SubscriptionPlan.monthly, '₩2,400', 2400);

PurchaseDetails _purchase(
  SubscriptionPlan plan,
  PurchaseStatus status, {
  String? id,
  String date = '1000',
  String json = '',
}) => PurchaseDetails(
  purchaseID: id,
  productID: plan.productId,
  verificationData: PurchaseVerificationData(
    localVerificationData: json,
    serverVerificationData: '',
    source: 'app_store',
  ),
  transactionDate: date,
  status: status,
)..pendingCompletePurchase = status == PurchaseStatus.purchased;

class _FakeStore implements PurchaseStore {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();

  bool available = true;
  List<ProductDetails> products = [_sixMonths, _monthly];

  /// 결제 창이 열렸을 때 스토어가 보낼 거래. null이면 아무것도 보내지 않는다.
  List<PurchaseDetails> Function(ProductDetails product)? onBuy;
  Object? buyError;

  /// 복원을 부르면 보낼 목록. null이면 아무것도 보내지 않는다.
  List<PurchaseDetails>? restoreResponse;

  final boughtTokens = <String>[];
  final completed = <PurchaseDetails>[];
  var restoreCalls = 0;

  void emit(List<PurchaseDetails> batch) => _controller.add(batch);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> productIds,
  ) async {
    final found = products.where((p) => productIds.contains(p.id)).toList();
    return ProductDetailsResponse(
      productDetails: found,
      notFoundIDs: productIds
          .where((id) => !found.any((p) => p.id == id))
          .toList(),
    );
  }

  @override
  Future<bool> buySubscription(
    ProductDetails product, {
    required String appAccountToken,
  }) async {
    boughtTokens.add(appAccountToken);
    final error = buyError;
    if (error != null) throw error;
    final batch = onBuy?.call(product);
    if (batch != null) emit(batch);
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase);
  }

  @override
  Future<void> restorePurchases() async {
    restoreCalls++;
    final response = restoreResponse;
    if (response != null) emit(response);
  }

  /// 구독 갱신 정보. 읽다 실패하는 경우는 [renewalError].
  Map<String, Object?>? renewal;
  Object? renewalError;
  final renewalQueries = <Set<String>>[];

  @override
  Future<Map<String, Object?>?> renewalInfo(Set<String> productIds) async {
    renewalQueries.add(productIds);
    final error = renewalError;
    if (error != null) throw error;
    return renewal;
  }
}

class _FakeVerifier implements PurchaseVerifier {
  final results = <String, PurchaseVerification>{};
  final calls = <String>[];

  /// 거래 번호별로 확인을 붙잡아 두는 문. 열 때까지 답하지 않는다.
  final gates = <String, Completer<void>>{};

  @override
  Future<PurchaseVerification> verify(String transactionId) async {
    calls.add(transactionId);
    await gates[transactionId]?.future;
    return results[transactionId] ?? PurchaseVerification.active;
  }
}

void main() {
  late _FakeStore store;
  late _FakeVerifier verifier;
  late int proWaits;
  late SubscriptionService service;

  SubscriptionService create({
    bool isSupported = true,
    Future<String> Function()? token,
    bool Function()? isProActive,
    Duration purchaseTimeout = const Duration(minutes: 2),
    Duration restoreTimeout = const Duration(seconds: 10),
  }) => SubscriptionService(
    isSupported: isSupported,
    createStore: () => store,
    verifier: verifier,
    appAccountToken: token ?? () async => 'token-1',
    awaitProActive: () async => proWaits++,
    isProActive: isProActive,
    purchaseResultTimeout: purchaseTimeout,
    restoreResultTimeout: restoreTimeout,
  );

  /// 테스트 안에서 서비스를 바꿔 끼운다. 앞 서비스가 같은 스토어를 계속 듣지
  /// 않게 멈춘다.
  void replaceService(SubscriptionService next) {
    service.stop();
    service = next..start();
  }

  setUp(() {
    store = _FakeStore();
    verifier = _FakeVerifier();
    proWaits = 0;
    service = create()..start();
  });

  tearDown(() => service.stop());

  group('상품 불러오기', () {
    test('두 상품의 현지화 가격과 숫자 가격을 준다', () async {
      final products = await service.loadProducts();
      expect(products.keys, unorderedEquals(SubscriptionPlan.values));
      final six = products[SubscriptionPlan.sixMonths]!;
      expect(six.priceLabel, '₩9,900');
      expect(six.rawPrice, 9900);
      expect(six.currencyCode, 'KRW');
      expect(six.currencySymbol, '₩');
      expect(six.months, 6);
      expect(six.rawPricePerMonth, 1650);
      expect(products[SubscriptionPlan.monthly]!.priceLabel, '₩2,400');
    });

    test('스토어에 없는 상품은 맵에 없다', () async {
      store.products = [_monthly];
      final products = await service.loadProducts();
      expect(products[SubscriptionPlan.sixMonths], isNull);
      expect(products[SubscriptionPlan.monthly], isNotNull);
    });

    test('이 기기에서 결제할 수 없으면 빈 맵', () async {
      store.available = false;
      expect(await service.loadProducts(), isEmpty);
    });
  });

  group('구매', () {
    test('결제하고 서버가 확인하면 성공하고 거래를 끝낸다', () async {
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      final seen = <PurchaseFlowStatus>[];
      service.flow.addListener(() => seen.add(service.flow.value.status));

      final result = await service.buy(SubscriptionPlan.sixMonths);

      expect(
        result,
        const PurchaseFlowState(
          PurchaseFlowStatus.success,
          action: PurchaseFlowAction.purchase,
          plan: SubscriptionPlan.sixMonths,
        ),
      );
      expect(seen, [PurchaseFlowStatus.processing, PurchaseFlowStatus.success]);
      expect(service.flow.value, result);
      expect(store.boughtTokens, ['token-1'], reason: '계정 토큰을 실어 보낸다');
      expect(verifier.calls, ['7']);
      expect(store.completed.single.purchaseID, '7');
      expect(proWaits, 1, reason: '구독 문서가 올 때까지 기다린 뒤 알린다');
    });

    group('구독 중에 다른 기간 상품으로 바꾸기', () {
      // 등급이 더 높은 상품이면 새 거래가 오고, 아니면 결제 창이 닫힌 뒤 지금 구독의
      // 거래가 돌아온다.
      Future<PurchaseFlowState> changeToSixMonths(
        List<PurchaseDetails> afterSheet,
      ) async {
        final result = service.buy(SubscriptionPlan.sixMonths);
        await pumpEventQueue();
        expect(store.boughtTokens, hasLength(1), reason: '결제 창이 닫혔다');
        store.emit(afterSheet);
        return result;
      }

      test('새 상품의 거래가 오면 바로 변경으로 끝난다', () async {
        replaceService(create(isProActive: () => true));
        final result = await changeToSixMonths([
          _purchase(
            SubscriptionPlan.sixMonths,
            PurchaseStatus.purchased,
            id: '20',
          ),
        ]);

        expect(
          result,
          const PurchaseFlowState(
            PurchaseFlowStatus.changed,
            action: PurchaseFlowAction.purchase,
            plan: SubscriptionPlan.sixMonths,
          ),
        );
        expect(service.flow.value, result);
        expect(store.completed.single.purchaseID, '20');
      });

      test('바로 바뀌며 끝난 옛 거래가 먼저 와도 새 거래로 끝난다', () async {
        replaceService(create(isProActive: () => true));
        final result = service.buy(SubscriptionPlan.sixMonths);
        await pumpEventQueue();
        store.emit([
          _purchase(
            SubscriptionPlan.monthly,
            PurchaseStatus.purchased,
            id: '21',
            json: '{"productId":"$kProMonthlyProductId","isUpgraded":true}',
          ),
        ]);
        await pumpEventQueue();
        expect(service.flow.value.isBusy, isTrue, reason: '예약으로 끝내지 않는다');
        expect(store.completed.single.purchaseID, '21');

        store.emit([
          _purchase(
            SubscriptionPlan.sixMonths,
            PurchaseStatus.purchased,
            id: '22',
          ),
        ]);
        expect((await result).status, PurchaseFlowStatus.changed);
      });

      test('바로 변경을 서버가 확인하지 못하면 확인 지연으로 끝난다', () async {
        replaceService(create(isProActive: () => true));
        verifier.results['23'] = PurchaseVerification.retryLater;
        final result = await changeToSixMonths([
          _purchase(
            SubscriptionPlan.sixMonths,
            PurchaseStatus.purchased,
            id: '23',
          ),
        ]);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.notConfirmed);
      });

      test('확인이 늦어진 바로 변경을 다시 누르면 새 결제 없이 변경으로 끝난다', () async {
        replaceService(create(isProActive: () => true));
        verifier.results['24'] = PurchaseVerification.retryLater;
        final first = await changeToSixMonths([
          _purchase(
            SubscriptionPlan.sixMonths,
            PurchaseStatus.purchased,
            id: '24',
          ),
        ]);
        expect(first.failure, SubscriptionFailure.notConfirmed);

        verifier.results['24'] = PurchaseVerification.active;
        final second = await service.buy(SubscriptionPlan.sixMonths);
        expect(second.status, PurchaseFlowStatus.changed);
        expect(store.boughtTokens, hasLength(1));
      });

      test('지금 구독의 거래가 돌아오고 살아 있으면 변경 예약으로 끝난다', () async {
        final result = await changeToSixMonths([
          _purchase(
            SubscriptionPlan.monthly,
            PurchaseStatus.purchased,
            id: '11',
          ),
        ]);

        expect(
          result,
          const PurchaseFlowState(
            PurchaseFlowStatus.changeScheduled,
            action: PurchaseFlowAction.purchase,
            plan: SubscriptionPlan.sixMonths,
          ),
        );
        expect(service.flow.value, result);
        expect(verifier.calls, ['11']);
        expect(store.completed.single.purchaseID, '11');
        expect(proWaits, 1);
      });

      test('그 구독이 다른 앱 계정 것이면 다른 계정으로 끝난다', () async {
        verifier.results['12'] = PurchaseVerification.otherAccount;
        final result = await changeToSixMonths([
          _purchase(
            SubscriptionPlan.monthly,
            PurchaseStatus.purchased,
            id: '12',
          ),
        ]);
        expect(result.status, PurchaseFlowStatus.otherAccount);
        expect(proWaits, 0);
      });

      test('서버 확인을 못 받으면 확인 지연으로 끝난다', () async {
        verifier.results['13'] = PurchaseVerification.retryLater;
        final result = await changeToSixMonths([
          _purchase(
            SubscriptionPlan.monthly,
            PurchaseStatus.purchased,
            id: '13',
          ),
        ]);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.notConfirmed);
      });

      test('결제 창이 떠 있는 동안 온 다른 상품 거래는 변경 결과로 보지 않는다', () async {
        // 창이 닫히기 전에 갱신 거래가 따로 도착하고, 사용자는 창을 닫는다.
        store.onBuy = (_) => [
          _purchase(
            SubscriptionPlan.monthly,
            PurchaseStatus.purchased,
            id: '14',
          ),
        ];
        final result = service.buy(SubscriptionPlan.sixMonths);
        await pumpEventQueue();
        expect(verifier.calls, ['14'], reason: '갱신 거래는 평소대로 확인한다');
        expect(service.flow.value.isBusy, isTrue, reason: '아직 결과를 기다린다');

        store.emit([
          _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.canceled),
        ]);
        expect((await result).status, PurchaseFlowStatus.cancelled);
      });

      test('결제 창을 닫으면 취소로 끝난다', () async {
        final result = await changeToSixMonths([
          _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.canceled),
        ]);
        expect(result.status, PurchaseFlowStatus.cancelled);
        expect(verifier.calls, isEmpty);
      });

      test('승인 대기면 승인 대기로 끝난다', () async {
        final result = await changeToSixMonths([
          _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.pending),
        ]);
        expect(result.status, PurchaseFlowStatus.awaitingApproval);
      });

      test('시간을 넘긴 뒤 늦게 온 거래는 확인만 하고 결과를 바꾸지 않는다', () async {
        replaceService(
          create(purchaseTimeout: const Duration(milliseconds: 50)),
        );
        final result = await changeToSixMonths(const []);
        expect(result.failure, SubscriptionFailure.notConfirmed);

        store.emit([
          _purchase(
            SubscriptionPlan.monthly,
            PurchaseStatus.purchased,
            id: '16',
          ),
        ]);
        await pumpEventQueue();
        expect(verifier.calls, ['16']);
        expect(service.flow.value, result);
      });

      test('이 앱 상품이 아닌 거래는 변경 결과로 보지 않는다', () async {
        final other = PurchaseDetails(
          purchaseID: '15',
          productID: 'com.example.other',
          verificationData: PurchaseVerificationData(
            localVerificationData: '',
            serverVerificationData: '',
            source: 'app_store',
          ),
          transactionDate: '1000',
          status: PurchaseStatus.purchased,
        );
        replaceService(
          create(purchaseTimeout: const Duration(milliseconds: 50)),
        );
        final result = await changeToSixMonths([other]);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.notConfirmed);
      });
    });

    test('상품을 미리 불러오지 않았어도 살 수 있다', () async {
      store.onBuy = (_) => [
        _purchase(SubscriptionPlan.monthly, PurchaseStatus.purchased, id: '8'),
      ];
      final result = await service.buy(SubscriptionPlan.monthly);
      expect(result.status, PurchaseFlowStatus.success);
      expect(result.plan, SubscriptionPlan.monthly);
    });

    test('결제 창을 닫으면 취소, 서버에 묻지 않는다', () async {
      store.onBuy = (_) => [
        _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.canceled),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.status, PurchaseFlowStatus.cancelled);
      expect(result.isBusy, isFalse);
      expect(verifier.calls, isEmpty);
    });

    test('승인 대기면 바로 알리고, 승인되면 따로 서버 확인을 받는다', () async {
      store.onBuy = (_) => [
        _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.pending),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.status, PurchaseFlowStatus.awaitingApproval);
      expect(verifier.calls, isEmpty);

      store.emit([
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '9',
        ),
      ]);
      await pumpEventQueue();
      expect(verifier.calls, ['9']);
      expect(store.completed.single.purchaseID, '9');
      expect(
        service.flow.value.status,
        PurchaseFlowStatus.awaitingApproval,
        reason: '화면 밖에서 끝난 거래는 흐름 상태를 바꾸지 않는다',
      );
    });

    test('스토어 오류 거래면 실패(storeError)', () async {
      store.onBuy = (_) => [
        _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.error),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.status, PurchaseFlowStatus.failed);
      expect(result.failure, SubscriptionFailure.storeError);
    });

    group('결제 창이 스토어 오류로 끝나면 구독을 한 번 되살려 본다', () {
      // 플러그인이 StoreKitError.unknown을 옮긴 모양. Apple 계정이 이미 구독
      // 중이라 '이미 구독 중' 창이 뜬 뒤 온다.
      final alreadySubscribed = PlatformException(
        code: 'unknown',
        message: 'StoreKitError',
        details: 'Stacktrace: ...',
      );
      final network = PlatformException(
        code: 'networkError(Error Domain=NSURLErrorDomain Code=-1009)',
        message: 'StoreKitError',
      );

      PurchaseDetails restored(String id, {SubscriptionPlan? plan}) =>
          _purchase(
            plan ?? SubscriptionPlan.sixMonths,
            PurchaseStatus.restored,
            id: id,
          );

      test('살아 있는 구독이 있으면 복원 성공으로 끝난다', () async {
        store.buyError = alreadySubscribed;
        store.restoreResponse = [restored('31')];
        final states = <PurchaseFlowState>[];
        service.flow.addListener(() => states.add(service.flow.value));

        final result = await service.buy(SubscriptionPlan.sixMonths);

        expect(result.status, PurchaseFlowStatus.success);
        expect(result.action, PurchaseFlowAction.restore);
        expect(store.restoreCalls, 1);
        expect(verifier.calls, ['31']);
        expect(proWaits, 1);
        expect(service.flow.value, result);
        expect(states.map((s) => s.status), [
          PurchaseFlowStatus.processing,
          PurchaseFlowStatus.success,
        ], reason: '되살리는 동안 실패를 잠깐 보이지 않는다');
      });

      test('고른 상품과 다른 기간의 구독이어도 되살린다', () async {
        store.buyError = alreadySubscribed;
        store.restoreResponse = [
          restored('32', plan: SubscriptionPlan.monthly),
        ];
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.success);
        expect(result.action, PurchaseFlowAction.restore);
      });

      test('오류 모양이 달라도(네트워크 등) 구독이 있으면 되살린다', () async {
        store.buyError = network;
        store.restoreResponse = [restored('33')];
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.success);
        expect(result.action, PurchaseFlowAction.restore);
      });

      test('다른 앱 계정의 구독이면 otherAccount', () async {
        store.buyError = alreadySubscribed;
        store.restoreResponse = [restored('34')];
        verifier.results['34'] = PurchaseVerification.otherAccount;
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.otherAccount);
        expect(result.action, PurchaseFlowAction.purchase);
        expect(result.plan, SubscriptionPlan.sixMonths);
      });

      test('구독을 찾았지만 서버 확인을 못 받으면 구매 복원을 안내하는 실패', () async {
        store.buyError = network;
        store.restoreResponse = [restored('35')];
        verifier.results['35'] = PurchaseVerification.retryLater;
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.maybeSubscribed);
        expect(result.action, PurchaseFlowAction.purchase);
        expect(service.flow.value.isBusy, isFalse);
      });

      test('스토어 복원까지 오류를 내면 구매 복원을 안내하는 실패', () async {
        store = _ThrowingRestoreStore()..buyError = network;
        replaceService(create());
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.failure, SubscriptionFailure.maybeSubscribed);
      });

      test("구독이 없어도 오류가 '이미 구독 중'일 때의 모양이면 구매 복원을 안내하는 실패", () async {
        store.buyError = alreadySubscribed;
        store.restoreResponse = [];
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.maybeSubscribed);
        expect(verifier.calls, isEmpty);
      });

      test('구독이 없고 다른 오류면 여느 실패(storeError) 그대로다', () async {
        for (final error in [
          network,
          PlatformException(code: 'storekit2_purchase_failed'),
          PlatformException(code: 'unknown', message: 'PurchaseError'),
          StateError('채널 오류'),
        ]) {
          store.buyError = error;
          store.restoreResponse = [];
          final result = await service.buy(SubscriptionPlan.sixMonths);
          expect(result.status, PurchaseFlowStatus.failed, reason: '$error');
          expect(
            result.failure,
            SubscriptionFailure.storeError,
            reason: '$error',
          );
          expect(result.action, PurchaseFlowAction.purchase);
          expect(service.flow.value.isBusy, isFalse);
        }
      });

      test('만료된 구독만 있으면 여느 실패(storeError) 그대로다', () async {
        store.buyError = network;
        store.restoreResponse = [restored('36')];
        verifier.results['36'] = PurchaseVerification.inactive;
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.failure, SubscriptionFailure.storeError);
      });

      test('서버가 거절한 구독이면 여느 실패(storeError) 그대로다', () async {
        store.buyError = alreadySubscribed;
        store.restoreResponse = [restored('39')];
        verifier.results['39'] = PurchaseVerification.rejected;
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.storeError);
      });

      test('되살리는 사이 로그아웃해도 구매가 끝나고 처리 안 된 오류가 남지 않는다', () async {
        final blocking = _BlockingRestoreStore()..buyError = network;
        store = blocking;
        replaceService(create());

        final pending = service.buy(SubscriptionPlan.sixMonths);
        await pumpEventQueue();
        expect(blocking.restoreCalls, 1);
        expect(service.flow.value.isBusy, isTrue);
        service.stop();
        blocking.release.complete();

        final result = await pending;
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.action, PurchaseFlowAction.purchase);
        expect(service.flow.value.isBusy, isFalse);
      });

      test('앱이 이미 구독 중으로 알면(상품 바꾸기 실패) 되살리지 않는다', () async {
        replaceService(create(isProActive: () => true));
        store.buyError = alreadySubscribed;
        store.restoreResponse = [restored('37')];
        final result = await service.buy(SubscriptionPlan.monthly);
        expect(result.status, PurchaseFlowStatus.failed);
        expect(result.failure, SubscriptionFailure.storeError);
        expect(store.restoreCalls, 0);
        expect(verifier.calls, isEmpty);
      });

      test('끝나지 않은 앞선 결제로 거절된 것은 되살리지 않는다', () async {
        store.buyError = PlatformException(
          code: 'storekit_duplicate_product_object',
        );
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.failure, SubscriptionFailure.notConfirmed);
        expect(store.restoreCalls, 0);
      });

      test('되살린 뒤 다시 살 수 있다(기다리던 구매가 남지 않는다)', () async {
        store.buyError = network;
        store.restoreResponse = [];
        await service.buy(SubscriptionPlan.sixMonths);

        store.buyError = null;
        store.onBuy = (_) => [
          _purchase(
            SubscriptionPlan.sixMonths,
            PurchaseStatus.purchased,
            id: '38',
          ),
        ];
        final result = await service.buy(SubscriptionPlan.sixMonths);
        expect(result.status, PurchaseFlowStatus.success);
        expect(result.action, PurchaseFlowAction.purchase);
      });
    });

    test('계정 토큰을 받지 못하면 결제 창을 띄우지 않는다', () async {
      replaceService(create(token: () async => throw StateError('offline')));
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.failure, SubscriptionFailure.preparationFailed);
      expect(store.boughtTokens, isEmpty);
    });

    test('서버 확인을 못 받으면 실패(notConfirmed)하고 거래를 끝내지 않는다', () async {
      verifier.results['7'] = PurchaseVerification.retryLater;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.failure, SubscriptionFailure.notConfirmed);
      expect(store.completed, isEmpty, reason: '다음 실행 때 다시 확인한다');
      expect(proWaits, 0);
    });

    test('다른 계정에 묶인 구독이면 otherAccount로 알리고 거래는 끝낸다', () async {
      verifier.results['7'] = PurchaseVerification.otherAccount;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.status, PurchaseFlowStatus.otherAccount);
      expect(store.completed, hasLength(1));
    });

    test('서버가 구독으로 인정하지 않으면 실패(rejected)', () async {
      verifier.results['7'] = PurchaseVerification.inactive;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.failure, SubscriptionFailure.rejected);
    });

    test('상품이 스토어에 없으면 실패(productNotFound)', () async {
      store.products = [_monthly];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.failure, SubscriptionFailure.productNotFound);
      expect(store.boughtTokens, isEmpty);
    });

    test('이 기기에서 결제할 수 없으면 실패(storeUnavailable)', () async {
      store.available = false;
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.failure, SubscriptionFailure.storeUnavailable);
    });

    test('진행 중에 또 누르면 busy를 돌려주고 흐름 상태는 그대로다', () async {
      final first = service.buy(SubscriptionPlan.sixMonths); // 결과가 오지 않는다.
      await pumpEventQueue();
      expect(service.flow.value.isBusy, isTrue);

      final second = await service.restore();
      expect(second.failure, SubscriptionFailure.busy);
      expect(service.flow.value.isBusy, isTrue);

      store.emit([
        _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.canceled),
      ]);
      expect((await first).status, PurchaseFlowStatus.cancelled);
    });

    test('시간을 넘긴 구매의 늦은 결과가 다음 구매를 끝내지 않는다', () async {
      replaceService(
        create(purchaseTimeout: const Duration(milliseconds: 200)),
      );
      final gate = Completer<void>();
      verifier.gates['7'] = gate;
      verifier.results['7'] = PurchaseVerification.retryLater;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      final first = await service.buy(SubscriptionPlan.sixMonths);
      expect(first.failure, SubscriptionFailure.notConfirmed, reason: '시간 초과');

      store.onBuy = (_) => [
        _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.canceled),
      ];
      final second = service.buy(SubscriptionPlan.sixMonths);
      await pumpEventQueue();
      gate.complete(); // 첫 구매의 서버 확인이 이제야 끝난다.

      expect(
        (await second).status,
        PurchaseFlowStatus.cancelled,
        reason: '두 번째 구매는 자기 결제 창 결과로 끝난다',
      );
    });

    test('확인 못 받은 결제는 다음 구매 때 다시 확인하고, 됐으면 결제 창 없이 성공', () async {
      verifier.results['7'] = PurchaseVerification.retryLater;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      expect(
        (await service.buy(SubscriptionPlan.sixMonths)).failure,
        SubscriptionFailure.notConfirmed,
      );

      verifier.results['7'] = PurchaseVerification.active;
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.status, PurchaseFlowStatus.success);
      expect(store.boughtTokens, hasLength(1), reason: '결제 창을 다시 열지 않는다');
      expect(store.completed.single.purchaseID, '7');
    });

    test('남겨 둔 결제를 아직도 확인 못 하면 결제 창 없이 notConfirmed', () async {
      verifier.results['7'] = PurchaseVerification.retryLater;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      await service.buy(SubscriptionPlan.sixMonths);

      final again = await service.buy(SubscriptionPlan.sixMonths);
      expect(again.failure, SubscriptionFailure.notConfirmed);
      expect(store.boughtTokens, hasLength(1));
      expect(store.completed, isEmpty);
    });

    test('남겨 둔 결제가 만료로 확인되면 끝내고 새로 산다', () async {
      verifier.results['7'] = PurchaseVerification.retryLater;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];
      await service.buy(SubscriptionPlan.sixMonths);

      verifier.results['7'] = PurchaseVerification.inactive;
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '8',
        ),
      ];
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.status, PurchaseFlowStatus.success);
      expect(store.boughtTokens, hasLength(2));
      expect(store.completed.map((p) => p.purchaseID), ['7', '8']);
    });

    test('끝나지 않은 앞선 결제로 결제 창이 거절되면 notConfirmed', () async {
      store.buyError = PlatformException(
        code: 'storekit_duplicate_product_object',
      );
      final result = await service.buy(SubscriptionPlan.sixMonths);
      expect(result.failure, SubscriptionFailure.notConfirmed);
    });

    test('로그아웃하면 기다리던 구매를 실패로 끝낸다', () async {
      final pending = service.buy(SubscriptionPlan.sixMonths);
      await pumpEventQueue();
      service.stop();
      final result = await pending;
      expect(result.failure, SubscriptionFailure.notConfirmed);
      expect(service.flow.value.isBusy, isFalse);
    });
  });

  group('갱신 정보', () {
    final end = DateTime(2027, 1, 31, 3, 1, 55);

    test('자동 갱신 여부와 다음 결제일, 예약한 상품을 읽는다', () async {
      store.renewal = {
        'willAutoRenew': true,
        'expiresAtMillis': end.millisecondsSinceEpoch,
        'nextProductId': kProSixMonthsProductId,
      };
      final renewal = await service.loadRenewal();
      expect(renewal!.willAutoRenew, isTrue);
      expect(renewal.periodEnd, end);
      expect(renewal.nextPlan, SubscriptionPlan.sixMonths);
      expect(store.renewalQueries.single, {
        kProSixMonthsProductId,
        kProMonthlyProductId,
      });
    });

    test('예약이 없으면 다음 상품은 null', () async {
      store.renewal = {
        'willAutoRenew': true,
        'expiresAtMillis': end.millisecondsSinceEpoch,
      };
      final renewal = await service.loadRenewal();
      expect(renewal!.willAutoRenew, isTrue);
      expect(renewal.nextPlan, isNull);
    });

    test('실제로 내는 가격과 예약한 상품의 갱신 가격을 상품에 맞춰 읽는다', () async {
      SubscriptionProduct product(
        SubscriptionPlan plan, {
        String currency = 'KRW',
      }) => SubscriptionProduct(
        plan: plan,
        priceLabel: '',
        rawPrice: 9900,
        currencyCode: currency,
      );
      const monthly = SubscriptionPlan.monthly;
      const six = SubscriptionPlan.sixMonths;

      store.renewal = {
        'willAutoRenew': true,
        'productId': kProMonthlyProductId,
        'price': 2900.0,
        'currency': 'KRW',
      };
      var renewal = (await service.loadRenewal())!;
      expect(renewal.priceOf(product(monthly)), 2900);
      expect(renewal.priceOf(product(six)), isNull);
      expect(renewal.priceOf(product(monthly, currency: 'USD')), isNull);

      store.renewal = {
        ...store.renewal!,
        'nextProductId': kProSixMonthsProductId,
        'nextPrice': 11900,
      };
      renewal = (await service.loadRenewal())!;
      expect(renewal.priceOf(product(monthly)), 2900);
      expect(renewal.priceOf(product(six)), 11900);

      // 통화를 모르거나 값이 0 이하면 가격을 모르는 것으로 본다.
      store.renewal = {
        'willAutoRenew': true,
        'productId': kProMonthlyProductId,
        'price': 0,
        'currency': 'KRW',
      };
      renewal = (await service.loadRenewal())!;
      expect(renewal.priceOf(product(monthly)), isNull);
    });

    test('자동 갱신을 껐으면 예약한 상품이 있어도 보지 않는다', () async {
      store.renewal = {
        'willAutoRenew': false,
        'expiresAtMillis': end.millisecondsSinceEpoch,
        'nextProductId': kProSixMonthsProductId,
      };
      final renewal = await service.loadRenewal();
      expect(renewal!.willAutoRenew, isFalse);
      expect(renewal.periodEnd, end);
      expect(renewal.nextPlan, isNull);
    });

    test('이 앱 상품이 아니거나 모르는 값이면 없는 것으로 본다', () async {
      store.renewal = {
        'willAutoRenew': true,
        'expiresAtMillis': '2027-01-31',
        'nextProductId': 'com.example.other',
      };
      final renewal = await service.loadRenewal();
      expect(renewal!.periodEnd, isNull);
      expect(renewal.nextPlan, isNull);
    });

    test('구독이 없으면 null', () async {
      expect(await service.loadRenewal(), isNull);
    });

    test('읽다 실패해도 null (오래된 기기 코드, 채널 없음)', () async {
      store.renewalError = MissingPluginException();
      expect(await service.loadRenewal(), isNull);
    });

    test('iOS가 아니면 스토어에 묻지 않는다', () async {
      replaceService(create(isSupported: false));
      store.renewal = {'willAutoRenew': true};
      expect(await service.loadRenewal(), isNull);
      expect(store.renewalQueries, isEmpty);
    });
  });

  group('복원', () {
    test('살아 있는 구독을 서버가 확인하면 성공', () async {
      store.restoreResponse = [
        _purchase(SubscriptionPlan.sixMonths, PurchaseStatus.restored, id: '5'),
      ];
      final result = await service.restore();
      expect(
        result,
        const PurchaseFlowState(
          PurchaseFlowStatus.success,
          action: PurchaseFlowAction.restore,
        ),
      );
      expect(verifier.calls, ['5']);
      expect(proWaits, 1);
    });

    test('복원할 구독이 없으면 nothingToRestore, 서버에 묻지 않는다', () async {
      store.restoreResponse = const [];
      final result = await service.restore();
      expect(result.status, PurchaseFlowStatus.nothingToRestore);
      expect(verifier.calls, isEmpty);
    });

    test('스토어가 아무것도 보내지 않으면 기다리다 nothingToRestore', () async {
      replaceService(create(restoreTimeout: const Duration(milliseconds: 20)));
      final result = await service.restore();
      expect(store.restoreCalls, 1);
      expect(result.status, PurchaseFlowStatus.nothingToRestore);
    });

    test('다른 계정에 묶인 구독이면 실패와 구분해 otherAccount', () async {
      verifier.results['5'] = PurchaseVerification.otherAccount;
      store.restoreResponse = [
        _purchase(SubscriptionPlan.monthly, PurchaseStatus.restored, id: '5'),
      ];
      final result = await service.restore();
      expect(result.status, PurchaseFlowStatus.otherAccount);
      expect(result.failure, isNull);
    });

    test('만료된 구독만 있으면 nothingToRestore', () async {
      verifier.results['5'] = PurchaseVerification.inactive;
      store.restoreResponse = [
        _purchase(SubscriptionPlan.monthly, PurchaseStatus.restored, id: '5'),
      ];
      final result = await service.restore();
      expect(result.status, PurchaseFlowStatus.nothingToRestore);
    });

    test('서버 확인을 못 받으면 실패(notConfirmed)', () async {
      verifier.results['5'] = PurchaseVerification.retryLater;
      store.restoreResponse = [
        _purchase(SubscriptionPlan.monthly, PurchaseStatus.restored, id: '5'),
      ];
      final result = await service.restore();
      expect(result.failure, SubscriptionFailure.notConfirmed);
    });

    test('최근 거래부터 확인하고, 살아 있는 하나를 찾으면 멈춘다', () async {
      store.restoreResponse = [
        _purchase(
          SubscriptionPlan.monthly,
          PurchaseStatus.restored,
          id: 'old',
          date: '1000',
        ),
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.restored,
          id: 'new',
          date: '2000',
        ),
      ];
      final result = await service.restore();
      expect(result.status, PurchaseFlowStatus.success);
      expect(verifier.calls, ['new']);
    });

    test('확인 못 받은 결제가 이제 확인되면 그것으로 복원이 끝난다', () async {
      verifier.results['7'] = PurchaseVerification.retryLater;
      store.onBuy = (_) => [
        _purchase(SubscriptionPlan.monthly, PurchaseStatus.purchased, id: '7'),
      ];
      await service.buy(SubscriptionPlan.monthly);

      verifier.results['7'] = PurchaseVerification.active;
      final result = await service.restore();
      expect(result.status, PurchaseFlowStatus.success);
      expect(store.restoreCalls, 0);
      expect(store.completed.single.purchaseID, '7');
    });

    test('스토어를 기다리는 사이 로그아웃해도 처리 안 된 오류가 남지 않는다', () async {
      final blocking = _BlockingRestoreStore();
      store = blocking;
      replaceService(create());

      final pending = service.restore();
      await pumpEventQueue();
      service.stop();
      blocking.release.complete();

      final result = await pending;
      expect(result.failure, SubscriptionFailure.storeError);
      expect(service.flow.value.isBusy, isFalse);
    });

    test('스토어 복원이 오류를 내면 실패(storeError)', () async {
      final failing = _ThrowingRestoreStore();
      store = failing;
      replaceService(create());
      final result = await service.restore();
      expect(result.failure, SubscriptionFailure.storeError);
      expect(service.flow.value.isBusy, isFalse);
    });
  });

  test('결제 창 밖에서 온 갱신 거래도 서버 확인을 받고 끝낸다', () async {
    store.emit([
      _purchase(SubscriptionPlan.monthly, PurchaseStatus.purchased, id: '11'),
    ]);
    await pumpEventQueue();
    expect(verifier.calls, ['11']);
    expect(store.completed.single.purchaseID, '11');
    expect(service.flow.value, PurchaseFlowState.idle);
  });

  group('iOS가 아닐 때', () {
    setUp(() {
      replaceService(
        SubscriptionService(
          isSupported: false,
          createStore: () => throw StateError('스토어를 만들면 안 된다'),
          verifier: verifier,
          appAccountToken: () async => 'token-1',
          awaitProActive: () async {},
        ),
      );
    });

    test('상품은 빈 맵, 구매·복원은 notSupported로 바로 끝난다', () async {
      expect(service.isSupported, isFalse);
      expect(await service.loadProducts(), isEmpty);

      final bought = await service.buy(SubscriptionPlan.sixMonths);
      expect(bought.status, PurchaseFlowStatus.failed);
      expect(bought.failure, SubscriptionFailure.notSupported);

      final restored = await service.restore();
      expect(restored.failure, SubscriptionFailure.notSupported);
      expect(verifier.calls, isEmpty);
    });

    test('앱의 instance는 테스트 플랫폼(Android)에서 결제를 쓰지 않는다', () {
      expect(SubscriptionService.instance.isSupported, isFalse);
    });
  });

  group('가짜 확인(FAKE_PURCHASE_VERIFY)', () {
    // StoreKit(`UUID(uuidString:)`)이 받는 꼴. 판 번호 4, 변형 8·9·a·b.
    final uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    tearDown(() => debugProOverride.value = false);

    test('디버그 빌드에서 켰을 때만 확인과 계정 토큰이 함께 가짜다', () {
      final fake = SubscriptionService.serverSideFor(
        debugBuild: true,
        fakeRequested: true,
      );
      expect(fake.verifier, isA<DebugFakePurchaseVerifier>());
      expect(fake.appAccountToken, debugFakeAppAccountToken);

      for (final (debugBuild, fakeRequested) in [
        (true, false),
        (false, true),
        (false, false),
      ]) {
        final real = SubscriptionService.serverSideFor(
          debugBuild: debugBuild,
          fakeRequested: fakeRequested,
        );
        final reason = 'debugBuild: $debugBuild, fakeRequested: $fakeRequested';
        expect(real.verifier, isA<CloudPurchaseVerifier>(), reason: reason);
        expect(
          real.appAccountToken,
          FirestoreService.ensureAppAccountToken,
          reason: reason,
        );
      }
    });

    test('가짜 계정 토큰은 StoreKit이 받는 UUID 꼴이다', () async {
      final tokens = {
        for (var i = 0; i < 50; i++) await debugFakeAppAccountToken(),
      };
      expect(tokens, hasLength(50), reason: '부를 때마다 새로 만든다');
      expect(tokens, everyElement(matches(uuidV4)));

      // 난수가 한쪽 끝으로 쏠려도 판 번호·변형 자리는 그대로다.
      expect(
        randomUuidV4(_ConstantRandom(0)),
        '00000000-0000-4000-8000-000000000000',
      );
      expect(
        randomUuidV4(_ConstantRandom(255)),
        'ffffffff-ffff-4fff-bfff-ffffffffffff',
      );
    });

    test('서버 없이 결제 창을 띄우고 성공까지 간다', () async {
      final server = SubscriptionService.serverSideFor(
        debugBuild: true,
        fakeRequested: true,
      );
      replaceService(
        SubscriptionService(
          isSupported: true,
          createStore: () => store,
          verifier: server.verifier,
          appAccountToken: server.appAccountToken,
          awaitProActive: () async => proWaits++,
        ),
      );
      store.onBuy = (_) => [
        _purchase(
          SubscriptionPlan.sixMonths,
          PurchaseStatus.purchased,
          id: '7',
        ),
      ];

      final result = await service.buy(SubscriptionPlan.sixMonths);

      expect(result.status, PurchaseFlowStatus.success);
      expect(store.boughtTokens.single, matches(uuidV4));
      expect(store.completed.single.purchaseID, '7');
      expect(debugProOverride.value, isTrue);
    });
  });

  test('verifyPurchase 오류 코드: 서버가 본 거절만 끝난 것으로 본다', () {
    expect(
      verificationFromErrorCode('permission-denied'),
      PurchaseVerification.otherAccount,
    );
    expect(
      verificationFromErrorCode('failed-precondition'),
      PurchaseVerification.rejected,
    );
    expect(
      verificationFromErrorCode('invalid-argument'),
      PurchaseVerification.rejected,
    );
    for (final code in ['not-found', 'internal', 'unavailable', 'unknown']) {
      expect(
        verificationFromErrorCode(code),
        PurchaseVerification.retryLater,
        reason: code,
      );
    }
  });

  test('productId는 상수 한 곳에서 온다', () {
    expect(
      SubscriptionPlan.sixMonths.productId,
      'com.kyom.calCalApp.pro_6months',
    );
    expect(
      SubscriptionPlan.monthly.productId,
      'com.kyom.calCalApp.pro_monthly',
    );
    expect(
      SubscriptionPlan.fromProductId(kProSixMonthsProductId),
      SubscriptionPlan.sixMonths,
    );
    expect(SubscriptionPlan.fromProductId('other'), isNull);
  });

  test('시뮬레이터 시험용 .storekit의 상품이 SubscriptionPlan과 같다', () {
    final config =
        jsonDecode(
              File('ios/StoreKit/Subscriptions.storekit').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final groups = config['subscriptionGroups'] as List<dynamic>;
    expect(groups, hasLength(1), reason: '두 상품은 같은 구독 그룹에 둔다');
    final periods = {
      for (final sub in (groups.single as Map)['subscriptions'] as List)
        (sub as Map)['productID']: sub['recurringSubscriptionPeriod'],
    };
    expect(periods, {
      for (final plan in SubscriptionPlan.values)
        plan.productId: 'P${plan.months}M',
    });
  });
}

/// 늘 같은 값만 내는 난수. UUID의 고정 자리(판 번호·변형)를 시험한다.
class _ConstantRandom implements Random {
  _ConstantRandom(this.value);

  final int value;

  @override
  int nextInt(int max) => value;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

/// 복원을 부르면 [release]가 열릴 때까지 돌아오지 않는 스토어.
class _BlockingRestoreStore extends _FakeStore {
  final release = Completer<void>();

  @override
  Future<void> restorePurchases() async {
    restoreCalls++;
    await release.future;
  }
}

class _ThrowingRestoreStore extends _FakeStore {
  @override
  Future<void> restorePurchases() async =>
      throw PlatformException(code: 'storekit2_restore_failed');
}
