import 'dart:async';

import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/guest_upgrade.dart';
import 'package:cal_cal_app/legal_document.dart';
import 'package:cal_cal_app/legal_document_screen.dart';
import 'package:cal_cal_app/main.dart';
import 'package:cal_cal_app/paywall_features.dart';
import 'package:cal_cal_app/paywall_launch_price.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/subscription_service.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_analytics.dart';

/// 구독 화면(페이월). 결제는 가짜 [SubscriptionPurchases]로 바꿔 본다.

const _six = SubscriptionProduct(
  plan: SubscriptionPlan.sixMonths,
  priceLabel: '₩9,900',
  rawPrice: 9900,
  currencyCode: 'KRW',
  currencySymbol: '₩',
);
const _monthly = SubscriptionProduct(
  plan: SubscriptionPlan.monthly,
  priceLabel: '₩2,400',
  rawPrice: 2400,
  currencyCode: 'KRW',
  currencySymbol: '₩',
);
const _both = {
  SubscriptionPlan.sixMonths: _six,
  SubscriptionPlan.monthly: _monthly,
};

PurchaseFlowState _purchase(
  PurchaseFlowStatus status, {
  SubscriptionFailure? failure,
}) => PurchaseFlowState(
  status,
  action: PurchaseFlowAction.purchase,
  plan: SubscriptionPlan.sixMonths,
  failure: failure,
);

PurchaseFlowState _restore(
  PurchaseFlowStatus status, {
  SubscriptionFailure? failure,
}) => PurchaseFlowState(
  status,
  action: PurchaseFlowAction.restore,
  failure: failure,
);

class _FakePurchases implements SubscriptionPurchases {
  _FakePurchases({this.products = _both});

  Map<SubscriptionPlan, SubscriptionProduct> products;

  /// 주면 상품 불러오기가 이것을 기다린다.
  Completer<Map<SubscriptionPlan, SubscriptionProduct>>? productsGate;

  /// 주면 구매·복원 결과가 이것을 기다린다(그동안 flow 는 처리 중).
  Completer<PurchaseFlowState>? resultGate;

  /// 다음 구매·복원 결과.
  PurchaseFlowState nextResult = _purchase(PurchaseFlowStatus.cancelled);

  /// 구독 갱신 정보([loadRenewal]).
  SubscriptionRenewal? renewal;
  int renewalLoads = 0;

  /// 주면 갱신 정보 읽기가 이것을 기다린다.
  Completer<SubscriptionRenewal?>? renewalGate;

  @override
  Future<SubscriptionRenewal?> loadRenewal() {
    renewalLoads++;
    return renewalGate?.future ?? Future.value(renewal);
  }

  int loads = 0;
  final List<SubscriptionPlan> buys = [];
  int restores = 0;

  @override
  bool get isSupported => true;

  @override
  final ValueNotifier<PurchaseFlowState> flow = ValueNotifier(
    PurchaseFlowState.idle,
  );

  @override
  Future<Map<SubscriptionPlan, SubscriptionProduct>> loadProducts() {
    loads++;
    return productsGate?.future ?? Future.value(products);
  }

  @override
  Future<PurchaseFlowState> buy(SubscriptionPlan plan) {
    buys.add(plan);
    return _run(
      PurchaseFlowState(
        PurchaseFlowStatus.processing,
        action: PurchaseFlowAction.purchase,
        plan: plan,
      ),
    );
  }

  @override
  Future<PurchaseFlowState> restore() {
    restores++;
    return _run(
      const PurchaseFlowState(
        PurchaseFlowStatus.processing,
        action: PurchaseFlowAction.restore,
      ),
    );
  }

  Future<PurchaseFlowState> _run(PurchaseFlowState processing) async {
    flow.value = processing;
    final result = await (resultGate?.future ?? Future.value(nextResult));
    flow.value = result;
    return result;
  }
}

/// 페이월을 연 화면이 돌려받은 값.
class _Host {
  bool? result;
  bool closed = false;
}

void _usePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

Future<_Host> _open(
  WidgetTester tester,
  _FakePurchases purchases, {
  bool guest = false,
  bool Function()? isGuest,
  Future<GuestUpgradeResult> Function(BuildContext context)? login,
  bool Function()? isSubscribed,
  bool settle = true,
  TransitionBuilder? builder,
  PaywallLaunchPrice? launch,
  PaywallFrom from = PaywallFrom.settings,
}) async {
  _usePhoneView(tester);
  final host = _Host();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: builder,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                host.result = await openPaywall(
                  context,
                  from: from,
                  screen: (from) => PaywallScreen(
                    from: from,
                    purchases: purchases,
                    isGuest: isGuest ?? () => guest,
                    login: login,
                    isSubscribed: isSubscribed,
                    winterDecor: () async => false,
                    launchPrice: () async => launch,
                  ),
                );
                host.closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  return host;
}

/// keepAll 로 줄바꿈 자리를 바꾼 글자는 읽기 라벨로 찾는다.
/// 자동 갱신이 켜져 있고 다음 결제일부터 [plan]이 이어지는 갱신 정보(결제일 모름).
SubscriptionRenewal _renewsTo(SubscriptionPlan plan) =>
    SubscriptionRenewal(willAutoRenew: true, nextPlan: plan);

Finder _label(String text) =>
    find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == text);

/// 상품 카드를 누른다. 아래 고정 바에 가려 있으면 보이게 올린 뒤 누른다.
Future<void> _tapPlan(WidgetTester tester, String name) async {
  final card = find.bySemanticsLabel(RegExp('^$name, '));
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  await tester.tap(card);
  await tester.pumpAndSettle();
}

FilledButton _cta(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton));

TextButton _restoreButton(WidgetTester tester) => tester.widget<TextButton>(
  find.ancestor(
    of: find.text(kPaywallRestoreLabel),
    matching: find.byType(TextButton),
  ),
);

Finder _toast(String message) =>
    find.descendant(of: find.byType(AppToastBar), matching: find.text(message));

/// [screen]의 왼쪽 끝 세로줄에서 [top]~[bottom] 사이에 나온 색(RGBA)들.
Future<Set<int>> _leftEdgeColors(
  WidgetTester tester,
  GlobalKey screen,
  double top,
  double bottom,
) async {
  const ratio = 3.0;
  final colors = await tester.runAsync(() async {
    final boundary =
        screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: ratio);
    final bytes = (await image.toByteData())!;
    final found = <int>{
      for (var y = (top * ratio).ceil(); y < (bottom * ratio).floor(); y++)
        bytes.getUint32((y * image.width + 6) * 4),
    };
    image.dispose();
    return found;
  });
  return colors!;
}

/// [_leftEdgeColors]와 견줄 수 있게 ARGB 를 RGBA 순서로 바꾼다.
int _rgba(Color color) {
  final argb = color.toARGB32();
  return ((argb & 0xFFFFFF) << 8) | (argb >>> 24);
}

void main() {
  tearDown(() {
    debugPaywallAvailableOverride = null;
    debugPaywallNow = null;
  });

  group('페이월 글자 계산', () {
    test('원화 가격은 "9,900원", 다른 통화는 스토어 글자 그대로다', () {
      expect(paywallPriceText(_six), '9,900원');
      expect(paywallPerMonthText(_six), '월 1,650원');
      const usd = SubscriptionProduct(
        plan: SubscriptionPlan.sixMonths,
        priceLabel: r'$9.99',
        rawPrice: 9.99,
        currencyCode: 'USD',
        currencySymbol: r'$',
      );
      expect(paywallPriceText(usd), r'$9.99');
      expect(paywallPerMonthText(usd), r'월 $1.67');
    });

    test('6개월이 매달 결제보다 싼 만큼을 내림한 % 로, 통화가 다르거나 안 싸면 null', () {
      expect(paywallSavingsPercent(_six, _monthly), 31);
      const usdMonthly = SubscriptionProduct(
        plan: SubscriptionPlan.monthly,
        priceLabel: r'$1.99',
        rawPrice: 1.99,
        currencyCode: 'USD',
      );
      expect(paywallSavingsPercent(_six, usdMonthly), isNull);
      const same = SubscriptionProduct(
        plan: SubscriptionPlan.sixMonths,
        priceLabel: '₩14,400',
        rawPrice: 14400,
        currencyCode: 'KRW',
      );
      expect(paywallSavingsPercent(same, _monthly), isNull);
    });

    test('요약 줄은 청구 주기와 금액, 해지 안내다', () {
      expect(paywallPlanSummary(_six), '6개월마다 9,900원 · 언제든 해지할 수 있어요');
      expect(paywallPlanSummary(_monthly), '매달 2,400원 · 언제든 해지할 수 있어요');
    });

    test('혜택 설명의 무료 횟수는 무료 한도 상수를 따른다', () {
      expect(
        paywallBenefitCopy(PaywallBenefit.unlimitedScan).description,
        '하루 3회 제한 없이 마음껏 찍어요',
      );
      expect(
        paywallBenefitCopy(PaywallBenefit.shareDecor).description,
        '모은 불꽃이와 배경을 골라요',
      );
    });

    test('결과 토스트: 취소·처리 중·다른 진행 중은 띄우지 않는다', () {
      expect(paywallResultToast(PurchaseFlowState.idle), isNull);
      expect(
        paywallResultToast(_purchase(PurchaseFlowStatus.processing)),
        isNull,
      );
      expect(
        paywallResultToast(_purchase(PurchaseFlowStatus.cancelled)),
        isNull,
      );
      expect(
        paywallResultToast(
          _purchase(
            PurchaseFlowStatus.failed,
            failure: SubscriptionFailure.busy,
          ),
        ),
        isNull,
      );
    });

    test('결과 토스트: 상태마다 문구와 종류가 정해져 있다', () {
      final cases = {
        _purchase(PurchaseFlowStatus.success): (
          message: '구독을 시작했어요',
          kind: AppToastKind.success,
        ),
        _restore(PurchaseFlowStatus.success): (
          message: '구독을 다시 연결했어요',
          kind: AppToastKind.success,
        ),
        _purchase(PurchaseFlowStatus.awaitingApproval): (
          message: '결제 승인을 기다리고 있어요',
          kind: AppToastKind.info,
        ),
        _restore(PurchaseFlowStatus.nothingToRestore): (
          message: '이 계정으로 결제한 구독이 없어요',
          kind: AppToastKind.info,
        ),
        _restore(PurchaseFlowStatus.otherAccount): (
          message: '다른 계정에 연결된 구독이에요. 결제한 계정으로 로그인해주세요',
          kind: AppToastKind.info,
        ),
        _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.notConfirmed,
        ): (
          message: '결제 확인이 늦어지고 있어요. 앱을 다시 열면 자동으로 반영돼요',
          kind: AppToastKind.info,
        ),
        _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.storeError,
        ): (
          message: '결제를 마치지 못했어요. 잠시 후 다시 시도해주세요',
          kind: AppToastKind.error,
        ),
        _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.maybeSubscribed,
        ): (
          message: kPaywallMaybeSubscribedMessage,
          kind: AppToastKind.error,
        ),
        _restore(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.storeUnavailable,
        ): (
          message: '구매 복원을 마치지 못했어요. 잠시 후 다시 시도해주세요',
          kind: AppToastKind.error,
        ),
      };
      cases.forEach((state, expected) {
        expect(paywallResultToast(state), expected, reason: '$state');
      });
    });

    test('이미 구독 중일 수 있는 실패는 구매 복원 버튼의 글자를 그대로 짚는다', () {
      expect(kPaywallMaybeSubscribedMessage, contains(kPaywallRestoreLabel));
      expect(kPaywallMaybeSubscribedMessage, isNot(contains('다시 시도')));
    });

    test('결제는 됐을 수 있는 실패(notConfirmed)는 다시 결제하라고 하지 않는다', () {
      final toast = paywallResultToast(
        _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.notConfirmed,
        ),
      )!;
      expect(toast.message, isNot(contains('다시 시도')));
      expect(toast.message, isNot(contains('결제해')));
    });
  });

  group('페이월 화면', () {
    for (final (from, title) in [
      (PaywallFrom.settings, '사진은 무제한, 내 기록을 리포트로'),
      (PaywallFrom.report, '불꽃이가 쓴 리포트, 마저 볼까요?'),
    ]) {
      testWidgets('리포트 미리보기에서 열었는지(${from.name})에 따라 제목은 "$title"', (tester) async {
        final semantics = tester.ensureSemantics();
        await _open(tester, _FakePurchases(), from: from);
        expect(find.bySemanticsLabel(title), findsOneWidget);
        // 제목 말고는 같다.
        expect(_label('사진 인식 무제한'), findsOneWidget);
        expect(find.text('9,900원'), findsOneWidget);
        expect(find.text('구독하기'), findsOneWidget);
        semantics.dispose();
      });
    }

    testWidgets('상품 둘을 받으면 6개월을 고른 채 가격·꼬리표·요약을 보인다', (tester) async {
      await _open(tester, _FakePurchases());

      expect(_label('사진 인식 무제한'), findsOneWidget);
      expect(_label('불꽃이 리포트'), findsOneWidget);
      expect(_label('공유 이미지 꾸미기'), findsOneWidget);
      expect(find.text('9,900원'), findsOneWidget);
      expect(find.text('2,400원'), findsOneWidget);
      expect(find.text('월 1,650원'), findsOneWidget);
      expect(find.text('매달 결제'), findsOneWidget);
      expect(find.text('31% 아껴요'), findsOneWidget);
      // 끝나는 날짜가 없는 할인 표현이라 뺐다(2026-12-19).
      expect(find.text('출시 기념가'), findsNothing);
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^6개월, 9,900원'))),
        isSemantics(
          isChecked: true,
          hasCheckedState: true,
          isInMutuallyExclusiveGroup: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^1개월, 2,400원'))),
        isSemantics(
          isChecked: false,
          hasCheckedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      expect(_cta(tester).onPressed, isNotNull);
      expect(find.text('구독하기'), findsOneWidget);
    });

    testWidgets('월을 고르면 요약이 바뀌고 그 상품을 산다. 취소하면 화면에 남는다', (tester) async {
      final purchases = _FakePurchases();
      final host = await _open(tester, purchases);

      await tester.ensureVisible(find.text('1개월'));
      await tester.tap(find.text('1개월'));
      await tester.pump();
      expect(_label('매달 2,400원 · 언제든 해지할 수 있어요'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^1개월, 2,400원'))),
        isSemantics(isChecked: true),
      );

      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();
      expect(purchases.buys, [SubscriptionPlan.monthly]);
      expect(host.closed, isFalse);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.byType(AppToastBar), findsNothing);
    });

    testWidgets('가격을 불러오는 동안은 회색 막대만 두고 구독하기를 누를 수 없다', (tester) async {
      final gate = Completer<Map<SubscriptionPlan, SubscriptionProduct>>();
      final purchases = _FakePurchases()..productsGate = gate;
      await _open(tester, purchases, settle: false);

      expect(find.text('6개월'), findsOneWidget);
      expect(find.text('1개월'), findsOneWidget);
      expect(find.text('9,900원'), findsNothing);
      expect(find.text('31% 아껴요'), findsNothing);
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsNothing);
      expect(_cta(tester).onPressed, isNull);

      gate.complete(_both);
      await tester.pumpAndSettle();
      expect(find.text('9,900원'), findsOneWidget);
      expect(_cta(tester).onPressed, isNotNull);
    });

    testWidgets('가격을 못 불러오면 안내와 다시 시도를 보이고, 다시 시도하면 다시 불러온다', (tester) async {
      final purchases = _FakePurchases(products: const {});
      await _open(tester, purchases);

      expect(find.text('가격을 불러오지 못했어요'), findsOneWidget);
      expect(_label('인터넷 연결을 확인하고 다시 시도해주세요'), findsOneWidget);
      expect(find.text('6개월'), findsNothing);
      expect(_cta(tester).onPressed, isNull);

      purchases.products = _both;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(purchases.loads, 2);
      expect(find.text('가격을 불러오지 못했어요'), findsNothing);
      expect(find.text('9,900원'), findsOneWidget);
    });

    testWidgets('한 상품만 받으면 그 상품만 보이고 그 상품을 고른다', (tester) async {
      final purchases = _FakePurchases(
        products: const {SubscriptionPlan.monthly: _monthly},
      );
      await _open(tester, purchases);

      expect(find.text('6개월'), findsNothing);
      expect(find.text('31% 아껴요'), findsNothing);
      expect(_label('매달 2,400원 · 언제든 해지할 수 있어요'), findsOneWidget);
      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();
      expect(purchases.buys, [SubscriptionPlan.monthly]);
    });

    testWidgets('처리 중에는 버튼 글자·색을 그대로 두고 누름만 막는다', (tester) async {
      final gate = Completer<PurchaseFlowState>();
      final purchases = _FakePurchases()..resultGate = gate;
      await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      final cta = _cta(tester);
      expect(cta.onPressed, isNull);
      expect(cta.style, same(AppButtonStyles.primaryCtaFlameBusy));
      expect(find.text('구독하기'), findsOneWidget);
      expect(_restoreButton(tester).onPressed, isNull);

      // 처리 중에는 상품을 바꿀 수 없다.
      await tester.ensureVisible(find.text('1개월'));
      await tester.tap(find.text('1개월'));
      await tester.pump();
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsOneWidget);

      gate.complete(_purchase(PurchaseFlowStatus.cancelled));
      await tester.pumpAndSettle();
      expect(_cta(tester).onPressed, isNotNull);
      expect(_cta(tester).style, same(AppButtonStyles.primaryCtaFlame));
    });

    testWidgets('구독하면 true 를 돌려주며 닫고, 연 쪽 화면에 시작 토스트를 띄운다', (tester) async {
      final purchases = _FakePurchases()
        ..nextResult = _purchase(PurchaseFlowStatus.success);
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      await tester.pump();
      expect(host.result, isTrue);
      expect(_toast('구독을 시작했어요'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsNothing);
    });

    testWidgets('구매 복원 버튼은 흰 글씨로 "이미 구독했어요"라고 쓰고 읽기 도구에는 구매 복원도 알린다', (
      tester,
    ) async {
      await _open(tester, _FakePurchases());

      final button = _restoreButton(tester);
      expect(button.onPressed, isNotNull);
      expect(
        button.style?.foregroundColor?.resolve(<WidgetState>{}),
        AppColors.textOnDark,
      );
      // 처리 중(누름이 막힌 상태)에도 글자색이 옅어지지 않는다.
      expect(
        button.style?.foregroundColor?.resolve({WidgetState.disabled}),
        AppColors.textOnDark,
      );
      expect(find.text('구매 복원'), findsNothing);
      expect(_label(kPaywallRestoreSemantics), findsOneWidget);
      expect(kPaywallRestoreSemantics, contains('구매 복원'));
    });

    testWidgets('구매 복원에 성공하면 다시 연결했다고 알리고 닫는다', (tester) async {
      final purchases = _FakePurchases()
        ..nextResult = _restore(PurchaseFlowStatus.success);
      final host = await _open(tester, purchases);

      await tester.tap(find.text(kPaywallRestoreLabel));
      await tester.pump();
      await tester.pump();
      expect(purchases.restores, 1);
      expect(purchases.buys, isEmpty);
      expect(host.result, isTrue);
      expect(_toast('구독을 다시 연결했어요'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('결제에 실패하면 화면에 남아 실패 토스트를 띄운다', (tester) async {
      final purchases = _FakePurchases()
        ..nextResult = _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.storeError,
        );
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      await tester.pump();
      expect(_toast('결제를 마치지 못했어요. 잠시 후 다시 시도해주세요'), findsOneWidget);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(host.closed, isFalse);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('구독하기가 자동 복원으로 끝나면 다시 연결했다고 알리고 닫는다', (tester) async {
      // 서비스는 결제가 스토어 오류로 끝나면 구독을 되살려 보고, 되살렸으면 복원
      // 성공을 돌려준다.
      final purchases = _FakePurchases()
        ..nextResult = _restore(PurchaseFlowStatus.success);
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      await tester.pump();
      expect(purchases.buys, hasLength(1));
      expect(purchases.restores, 0);
      expect(host.result, isTrue);
      expect(_toast('구독을 다시 연결했어요'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsNothing);
    });

    testWidgets('이미 구독 중일 수 있는 실패면 화면에 남아 구매 복원을 안내하고, 그 버튼이 그대로 있다', (
      tester,
    ) async {
      final purchases = _FakePurchases()
        ..nextResult = _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.maybeSubscribed,
        );
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      await tester.pump();
      expect(_toast(kPaywallMaybeSubscribedMessage), findsOneWidget);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(host.closed, isFalse);
      expect(find.text(kPaywallRestoreLabel), findsOneWidget);
      expect(_restoreButton(tester).onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('복원할 구독이 없으면 알리고 화면에 남는다', (tester) async {
      final purchases = _FakePurchases()
        ..nextResult = _restore(PurchaseFlowStatus.nothingToRestore);
      await _open(tester, purchases);

      await tester.tap(find.text(kPaywallRestoreLabel));
      await tester.pump();
      await tester.pump();
      expect(_toast('이 계정으로 결제한 구독이 없어요'), findsOneWidget);
      expect(find.byType(PaywallScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('게스트는 결제하지 않고 로그인부터 한다', (tester) async {
      final purchases = _FakePurchases();
      var logins = 0;
      await _open(
        tester,
        purchases,
        guest: true,
        login: (_) async {
          logins++;
          return GuestUpgradeResult.canceled;
        },
      );

      expect(find.text('로그인하고 구독하기'), findsOneWidget);
      expect(_label('구독은 로그인한 계정에 연결돼요'), findsOneWidget);
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsNothing);

      await tester.tap(find.text('로그인하고 구독하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kPaywallRestoreLabel));
      await tester.pumpAndSettle();
      expect(logins, 2);
      expect(purchases.buys, isEmpty);
      expect(purchases.restores, 0);
    });

    testWidgets('게스트도 가격을 못 불러왔으면 로그인부터 할 수 있다', (tester) async {
      var logins = 0;
      await _open(
        tester,
        _FakePurchases(products: const {}),
        guest: true,
        login: (_) async {
          logins++;
          return GuestUpgradeResult.canceled;
        },
      );
      expect(_cta(tester).onPressed, isNotNull);
      await tester.tap(find.text('로그인하고 구독하기'));
      await tester.pumpAndSettle();
      expect(logins, 1);
    });

    testWidgets('자동 갱신 고지는 문장마다 줄을 나눠 보인다', (tester) async {
      await _open(tester, _FakePurchases());

      expect(paywallRenewalNoticeItems, hasLength(4));
      for (final item in paywallRenewalNoticeItems) {
        expect(_label(item), findsOneWidget);
      }
      expect(paywallRenewalNotice, paywallRenewalNoticeItems.join(' '));
      expect(paywallRenewalNotice, contains('24시간 전까지 해지하지 않으면'));
      expect(paywallRenewalNotice, contains('iPhone 설정 > 내 이름 > 구독'));
    });

    testWidgets('고지는 어색하게 갈리는 자리를 줄바꿈 없는 공백으로 묶는다', (tester) async {
      await _open(tester, _FakePurchases());

      // keepAll 이 낱말 안 글자 사이에 U+2060 을 넣으므로 묶은 자리의 앞뒤 글자로 본다.
      String shown(int i) =>
          tester.widget<Text>(_label(paywallRenewalNoticeItems[i])).data!;
      expect(shown(0), contains('은\u00A0기'));
      expect(shown(1), contains('기\u00A0전'));
      expect(shown(1), contains('e\u00A0계'));
      expect(shown(1), contains('로\u00A0청'));
      // '>'는 줄 첫머리에 오지 않게 앞 말에 붙인다.
      expect(shown(2), contains('\u00A0>'));
      expect(shown(2), isNot(contains(' >')));
      expect(shown(3), contains('서\u00A0할'));
    });

    for (final (label, document) in [
      ('이용약관', LegalDocument.terms),
      ('개인정보 처리방침', LegalDocument.privacy),
    ]) {
      testWidgets('$label 링크는 앱 안 문서를 연다', (tester) async {
        await _open(tester, _FakePurchases());
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
              .document,
          document,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsOneWidget);
      });
    }

    // 연 화면은 진입점들(설정·기록 탭 등)처럼 AppBar 가 없다. 앱이 실제로 쓰는
    // builder(MyApp.appBuilder)로 본다.
    testWidgets('떠 있는 동안 상태바 글자는 밝고, 닫으면 앱 기본값(어두운 글자)으로 돌아온다', (
      tester,
    ) async {
      await _open(tester, _FakePurchases(), builder: MyApp.appBuilder);
      expect(SystemChrome.latestStyle, SystemUiOverlayStyle.light);

      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsNothing);
      expect(SystemChrome.latestStyle, MyApp.defaultSystemUiStyle);
      expect(
        SystemChrome.latestStyle?.statusBarBrightness,
        Brightness.light,
        reason: 'iOS: 밝은 바탕이라 어두운 글자',
      );
    });

    testWidgets('구독하고 닫혀도 상태바 글자가 앱 기본값으로 돌아온다', (tester) async {
      final purchases = _FakePurchases()
        ..nextResult = _purchase(PurchaseFlowStatus.success);
      await _open(tester, purchases, builder: MyApp.appBuilder);

      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.byType(PaywallScreen), findsNothing);
      expect(SystemChrome.latestStyle, MyApp.defaultSystemUiStyle);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('닫기를 누르면 false 로 닫는다', (tester) async {
      final host = await _open(tester, _FakePurchases());
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(host.result, isFalse);
      expect(find.byType(PaywallScreen), findsNothing);
    });

    testWidgets('처리 중에는 닫기·뒤로 가기로 닫히지 않는다', (tester) async {
      final gate = Completer<PurchaseFlowState>();
      final purchases = _FakePurchases()..resultGate = gate;
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      final close = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('닫기'),
          matching: find.byType(IconButton),
        ),
      );
      expect(close.onPressed, isNull);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(await navigator.maybePop(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(host.closed, isFalse);

      gate.complete(_purchase(PurchaseFlowStatus.cancelled));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(host.result, isFalse);
    });

    testWidgets('처리 중에 약관을 열어 둬도 성공하면 약관과 함께 닫힌다', (tester) async {
      final gate = Completer<PurchaseFlowState>();
      final purchases = _FakePurchases()..resultGate = gate;
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      await tester.ensureVisible(find.text('이용약관'));
      await tester.tap(find.text('이용약관'));
      await tester.pumpAndSettle();
      expect(find.byType(LegalDocumentScreen), findsOneWidget);

      gate.complete(_purchase(PurchaseFlowStatus.success));
      await tester.pump();
      await tester.pump();
      expect(host.result, isTrue);
      expect(_toast('구독을 시작했어요'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(LegalDocumentScreen), findsNothing);
      expect(find.byType(PaywallScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('열기 전에 시작된 처리가 끝나도 결과를 받아 닫는다', (tester) async {
      final purchases = _FakePurchases();
      purchases.flow.value = const PurchaseFlowState(
        PurchaseFlowStatus.processing,
        action: PurchaseFlowAction.restore,
      );
      final host = await _open(tester, purchases);
      expect(_cta(tester).onPressed, isNull);

      purchases.flow.value = _restore(PurchaseFlowStatus.success);
      await tester.pump();
      await tester.pump();
      expect(host.result, isTrue);
      expect(_toast('구독을 다시 연결했어요'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsNothing);
    });

    testWidgets('게스트가 로그인하면 화면에 남아 버튼이 구독하기로 바뀐다', (tester) async {
      final purchases = _FakePurchases();
      var guest = true;
      await _open(
        tester,
        purchases,
        isGuest: () => guest,
        login: (_) async {
          guest = false;
          return GuestUpgradeResult.linked;
        },
      );

      await tester.tap(find.text('로그인하고 구독하기'));
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.text('구독하기'), findsOneWidget);
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsOneWidget);
      expect(purchases.buys, isEmpty);

      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();
      expect(purchases.buys, [SubscriptionPlan.sixMonths]);
    });

    testWidgets('게스트가 이미 가입한 계정으로 넘어가면 새 홈이 구독 화면을 다시 열게 부탁을 남긴다', (
      tester,
    ) async {
      addTearDown(() => PaywallReopen.take());
      await _open(
        tester,
        _FakePurchases(),
        guest: true,
        // 실제 흐름처럼 쌓인 화면(구독 화면 포함)을 모두 걷고 끝난다.
        login: (context) async {
          Navigator.of(context).popUntil((route) => route.isFirst);
          return GuestUpgradeResult.switched;
        },
      );

      await tester.tap(find.text('로그인하고 구독하기'));
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsNothing);
      final asked = PaywallReopen.take();
      expect(asked, isNotNull);
      expect(await asked, isTrue);
      // 꺼내면 지워진다. 다음 셸이 또 열지 않는다.
      expect(PaywallReopen.take(), isNull);
    });

    test('부탁을 건 계정의 셸은 꺼내지 못하고, 다른 계정의 셸이 꺼낸다', () async {
      addTearDown(() => PaywallReopen.take());
      PaywallReopen.begin(fromUid: 'guest')(true);
      expect(PaywallReopen.take(uid: 'guest'), isNull);
      final asked = PaywallReopen.take(uid: 'member');
      expect(await asked, isTrue);
      expect(PaywallReopen.take(uid: 'member'), isNull);
    });

    test('거둔 부탁은 다음 부탁의 계정 기억을 남기지 않는다', () async {
      addTearDown(() => PaywallReopen.take());
      PaywallReopen.begin(fromUid: 'guest')(false);
      PaywallReopen.begin()(true);
      expect(await PaywallReopen.take(uid: 'guest'), isTrue);
    });

    testWidgets('부탁은 로그인 전에 걸리고, 로그인이 끝나야 답이 채워진다', (tester) async {
      addTearDown(() => PaywallReopen.take());
      final login = Completer<GuestUpgradeResult>();
      await _open(
        tester,
        _FakePurchases(),
        guest: true,
        login: (_) => login.future,
      );

      await tester.tap(find.text('로그인하고 구독하기'));
      await tester.pump();
      // 새 셸이 로그인이 끝나기 전에 먼저 떠서 꺼내 간 경우.
      final asked = PaywallReopen.take();
      expect(asked, isNotNull);
      bool? answer;
      unawaited(asked!.then((value) => answer = value));
      await tester.pump();
      expect(answer, isNull);

      login.complete(GuestUpgradeResult.switched);
      await tester.pumpAndSettle();
      expect(answer, isTrue);
    });

    for (final result in [
      GuestUpgradeResult.linked,
      GuestUpgradeResult.canceled,
      GuestUpgradeResult.failed,
    ]) {
      testWidgets('계정이 바뀌지 않으면(${result.name}) 부탁을 거둔다', (tester) async {
        addTearDown(() => PaywallReopen.take());
        await _open(
          tester,
          _FakePurchases(),
          guest: true,
          login: (_) async => result,
        );

        await tester.tap(find.text('로그인하고 구독하기'));
        await tester.pumpAndSettle();
        expect(PaywallReopen.take(), isNull);
        expect(find.byType(PaywallScreen), findsOneWidget);
      });
    }

    testWidgets('6개월만 받으면 아껴요 꼬리표 없이 6개월을 고른다', (tester) async {
      final purchases = _FakePurchases(
        products: const {SubscriptionPlan.sixMonths: _six},
      );
      await _open(tester, purchases);

      expect(find.text('1개월'), findsNothing);
      expect(find.textContaining('아껴요'), findsNothing);
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsOneWidget);
      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();
      expect(purchases.buys, [SubscriptionPlan.sixMonths]);
    });

    for (final (name, result, message) in [
      (
        '승인 대기',
        _purchase(PurchaseFlowStatus.awaitingApproval),
        '결제 승인을 기다리고 있어요',
      ),
      (
        '다른 계정',
        _restore(PurchaseFlowStatus.otherAccount),
        '다른 계정에 연결된 구독이에요. 결제한 계정으로 로그인해주세요',
      ),
      (
        '확인 지연',
        _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.notConfirmed,
        ),
        '결제 확인이 늦어지고 있어요. 앱을 다시 열면 자동으로 반영돼요',
      ),
    ]) {
      testWidgets('$name 결과는 화면에 남아 알린다', (tester) async {
        final purchases = _FakePurchases()..nextResult = result;
        final host = await _open(tester, purchases);

        final restore = result.action == PurchaseFlowAction.restore;
        await tester.tap(find.text(restore ? kPaywallRestoreLabel : '구독하기'));
        await tester.pump();
        await tester.pump();
        expect(_toast(message), findsOneWidget);
        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(host.closed, isFalse);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      });
    }

    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final guest in [true, false]) {
          final who = guest ? '게스트' : '로그인';
          testWidgets('$width폭·글자 $scale배·$who 화면에서도 넘치지 않는다', (tester) async {
            tester.view.physicalSize = Size(width * 3, 2340);
            tester.view.devicePixelRatio = 3;
            addTearDown(tester.view.reset);
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.light(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: PaywallScreen(
                  from: PaywallFrom.settings,
                  purchases: _FakePurchases(),
                  isGuest: () => guest,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text(guest ? '로그인하고 구독하기' : '구독하기'), findsOneWidget);
          });
        }
      }
    }

    testWidgets('글자를 키워 한 줄에 안 들어가면 가격을 상품 이름 아래로 내린다', (tester) async {
      Future<void> pumpAt(double width, double scale) async {
        tester.view.physicalSize = Size(width * 3, 2340);
        tester.view.devicePixelRatio = 3;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: PaywallScreen(
              from: PaywallFrom.settings,
              purchases: _FakePurchases(),
              isGuest: () => false,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      addTearDown(tester.view.reset);
      // 테스트 글꼴은 글자마다 1em 네모라 실제보다 넓다. 한 줄 배치는 넓은 폭에서 본다.
      await pumpAt(440, 1.0);
      final name = tester.getRect(find.text('6개월'));
      final price = tester.getRect(find.text('9,900원'));
      expect(price.left, greaterThan(name.right));

      await pumpAt(320, 2.0);
      final bigName = tester.getRect(find.text('6개월'));
      final bigPrice = tester.getRect(find.text('9,900원'));
      expect(bigPrice.top, greaterThanOrEqualTo(bigName.bottom));
      expect(bigName.height, lessThan(bigName.width));
    });
  });

  group('상품 카드를 한 화면에 담기', () {
    /// 높이 [height]인 화면에 띄우고, 1개월 카드 끝과 아래 고정 바 위쪽을 잰다.
    Future<({double cardBottom, double barTop})> measure(
      WidgetTester tester,
      double height, {
      PaywallLaunchPrice? launch,
    }) async {
      tester.view.physicalSize = Size(402 * 3, height * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
      tester.view.viewPadding = const FakeViewPadding(
        top: 62 * 3,
        bottom: 34 * 3,
      );
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: PaywallScreen(
            from: PaywallFrom.settings,
            key: ValueKey(height),
            purchases: _FakePurchases(),
            isGuest: () => false,
            launchPrice: () async => launch,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(
        find.bySemanticsLabel(RegExp('^1개월, 2,400원')),
      );
      final bar = tester.getRect(
        find
            .ancestor(
              of: find.byType(FilledButton),
              matching: find.byType(SafeArea),
            )
            .first,
      );
      return (cardBottom: card.bottom, barTop: bar.top);
    }

    /// 넉넉한 화면에서 잰, 좁히지 않은 카드 끝과 아래 바 높이.
    Future<({double natural, double bar})> baseline(
      WidgetTester tester, {
      PaywallLaunchPrice? launch,
    }) async {
      const tall = 2000.0;
      final m = await measure(tester, tall, launch: launch);
      return (natural: m.cardBottom, bar: tall - m.barTop);
    }

    testWidgets('넉넉한 화면에서는 간격을 좁히지 않는다', (tester) async {
      final base = await baseline(tester);
      final m = await measure(tester, base.natural + base.bar + 40);
      expect(m.cardBottom, closeTo(base.natural, 0.5));
    });

    for (final over in [1.0, 20.0, 32.0]) {
      testWidgets('카드가 $over만큼 걸리면 그만큼 좁혀 바 위에 sm을 남긴다', (tester) async {
        expect(paywallMaxTighten(), 32);
        final base = await baseline(tester);
        // 좁히지 않으면 카드 끝 + sm 이 바 위쪽을 over 만큼 넘는 높이.
        final height = base.natural + AppSpacing.sm + base.bar - over;
        final m = await measure(tester, height);
        expect(m.cardBottom, closeTo(m.barTop - AppSpacing.sm, 0.5));
        expect(tester.takeException(), isNull);
      });
    }

    for (final over in [1.0, 20.0]) {
      testWidgets('출시 가격 안내가 보이면 최대 20까지, $over 걸린 만큼 좁힌다', (tester) async {
        expect(paywallMaxTighten(launchPrice: true), 20);
        final launch = PaywallLaunchPrice(
          lastDay: DateTime.utc(2099, 1, 31),
          laterPrices: const {
            SubscriptionPlan.sixMonths: 14900,
            SubscriptionPlan.monthly: 3900,
          },
        );
        final base = await baseline(tester, launch: launch);
        final height = base.natural + AppSpacing.sm + base.bar - over;
        final m = await measure(tester, height, launch: launch);
        expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);
        expect(m.cardBottom, closeTo(m.barTop - AppSpacing.sm, 0.5));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('떠 있는 동안 화면 높이가 바뀌면 다시 맞춘다', (tester) async {
      final base = await baseline(tester);
      // 같은 화면(같은 key)을 넉넉한 높이로 띄웠다가, 카드가 20 걸리는 높이로 줄인다.
      final roomy = base.natural + base.bar + 40;
      Future<void> pump() => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: PaywallScreen(
            from: PaywallFrom.settings,
            purchases: _FakePurchases(),
            isGuest: () => false,
          ),
        ),
      );
      tester.view.physicalSize = Size(402 * 3, roomy * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
      addTearDown(tester.view.reset);
      await pump();
      await tester.pumpAndSettle();
      final card = find.bySemanticsLabel(RegExp('^1개월, 2,400원'));
      final before = tester.getRect(card).bottom;

      final tight = base.natural + AppSpacing.sm + base.bar - 20;
      tester.view.physicalSize = Size(402 * 3, tight * 3);
      await tester.pumpAndSettle();

      final barTop = tester
          .getRect(
            find
                .ancestor(
                  of: find.byType(FilledButton),
                  matching: find.byType(SafeArea),
                )
                .first,
          )
          .top;
      expect(tester.getRect(card).bottom, closeTo(before - 20, 0.5));
      expect(tester.getRect(card).bottom, closeTo(barTop - AppSpacing.sm, 0.5));
    });

    testWidgets('다 좁혀도 안 들어가는 화면은 시안 간격 그대로 둔다', (tester) async {
      final base = await baseline(tester);
      final height = base.natural + AppSpacing.sm + base.bar - 60;
      final m = await measure(tester, height);
      expect(m.cardBottom, closeTo(base.natural, 0.5));
      expect(m.cardBottom, greaterThan(m.barTop));
    });
  });

  group('출시 가격 안내', () {
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    PaywallLaunchPrice launchOf({
      DateTime? lastDay,
      int six = 14900,
      int monthly = 3900,
    }) => PaywallLaunchPrice(
      lastDay: lastDay ?? DateTime.utc(2099, 1, 31),
      laterPrices: {
        SubscriptionPlan.sixMonths: six,
        SubscriptionPlan.monthly: monthly,
      },
    );

    const sentence = '1월 31일까지 구독하면 이 가격 그대로';
    const renewalLine =
        '1월 31일까지 구독하면 구독을 유지하는 동안 지금 가격으로 갱신돼요. '
        '구독이 끝나고 60일이 지나 다시 구독하면 그때의 가격이 적용돼요.';

    void expectNoNotice() {
      expect(find.text(kPaywallLaunchPriceTag), findsNothing);
      expect(_label(sentence), findsNothing);
      expect(find.textContaining('2월부터'), findsNothing);
      expect(_label(renewalLine), findsNothing);
    }

    /// 혜택 카드의 첫 줄·둘째 줄과 카드 자체.
    ({Rect card, Rect first, Rect second}) benefitRects(WidgetTester tester) {
      final first = find
          .ancestor(of: _label('사진 인식 무제한'), matching: find.byType(Row))
          .first;
      final second = find
          .ancestor(of: _label('불꽃이 리포트'), matching: find.byType(Row))
          .first;
      final card = find
          .ancestor(of: first, matching: find.byType(Container))
          .first;
      return (
        card: tester.getRect(card),
        first: tester.getRect(first),
        second: tester.getRect(second),
      );
    }

    /// 간격을 좁히지 않는 넉넉한 화면에 띄운다.
    Future<void> pumpTall(
      WidgetTester tester, {
      PaywallLaunchPrice? launch,
      double width = 393,
      double scale = 1,
    }) async {
      tester.view.physicalSize = Size(width * 3, 2000 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: PaywallScreen(
            from: PaywallFrom.settings,
            purchases: _FakePurchases(),
            isGuest: () => false,
            winterDecor: () async => false,
            launchPrice: () async => launch,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('값이 없으면 안내가 없고 고지는 원래 네 줄이다', (tester) async {
      await _open(tester, _FakePurchases());

      expectNoNotice();
      for (final item in paywallRenewalNoticeItems) {
        expect(_label(item), findsOneWidget);
      }
    });

    testWidgets('기간 안이면 상품 카드 위에 안내 한 줄, 가격 아래에 나중 가격을 보인다', (tester) async {
      await _open(tester, _FakePurchases(), launch: launchOf());

      final tag = find.widgetWithText(PaywallTag, kPaywallLaunchPriceTag);
      expect(tag, findsOneWidget);
      // 꼬리표는 월 상품에 붙던 꼬리표와 같은 남색이다(주황 아님).
      final tagWidget = tester.widget<PaywallTag>(tag);
      expect(tagWidget.face, AppColors.brandPrimaryTint);
      expect(tagWidget.ink, AppColors.brandPrimary);
      expect(find.text('출시 기념가'), findsNothing);

      final notice = tester.getRect(_label(sentence));
      final six = tester.getRect(
        find.bySemanticsLabel(RegExp('^6개월, 9,900원')),
      );
      expect(notice.top, greaterThan(benefitRects(tester).card.bottom));
      expect(notice.bottom, lessThan(six.top));

      // 나중 가격은 가격 아래, 오른쪽 끝을 맞춘다. 앱 하한 13 글자다.
      for (final (price, later) in [
        ('9,900원', '2월부터 14,900원'),
        ('2,400원', '2월부터 3,900원'),
      ]) {
        final priceRect = tester.getRect(find.text(price));
        final laterRect = tester.getRect(find.text(later));
        expect(laterRect.top, greaterThanOrEqualTo(priceRect.bottom));
        expect(laterRect.right, closeTo(priceRect.right, 0.5));
        expect(
          tester.widget<Text>(find.text(later)).style?.fontSize,
          AppFontSize.caption,
        );
      }

      // 읽기 도구는 가격 바로 뒤에 나중 가격을 읽는다.
      expect(
        find.bySemanticsLabel('6개월, 9,900원, 2월부터 14,900원, 월 1,650원, 31% 아껴요'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('1개월, 2,400원, 2월부터 3,900원, 매달 결제'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('$kPaywallLaunchPriceTag\n$sentence'),
        findsOneWidget,
      );

      // 고지에는 갱신 문장 바로 뒤에 출시 가격 문장이 더해진다.
      final renewal = tester.getRect(_label(renewalLine));
      expect(
        renewal.top,
        greaterThan(tester.getRect(_label(paywallRenewalNoticeItems[0])).top),
      );
      expect(
        renewal.top,
        lessThan(tester.getRect(_label(paywallRenewalNoticeItems[1])).top),
      );
    });

    testWidgets('안내가 보이는 동안만 혜택 카드 여백을 줄인다', (tester) async {
      await pumpTall(tester);
      final plain = benefitRects(tester);
      expect(plain.first.top - plain.card.top, AppSpacing.md);
      expect(plain.second.top - plain.first.bottom, AppSpacing.md);

      await pumpTall(tester, launch: launchOf());
      final compact = benefitRects(tester);
      expect(compact.first.top - compact.card.top, 14);
      expect(compact.second.top - compact.first.bottom, AppSpacing.xs);
    });

    testWidgets('기간이 지났으면 안내·나중 가격·고지 문장·줄인 여백이 모두 없다', (tester) async {
      await _open(
        tester,
        _FakePurchases(),
        launch: launchOf(lastDay: DateTime.utc(2020, 1, 31)),
      );

      expectNoNotice();
      final rects = benefitRects(tester);
      expect(
        rects.second.top - rects.first.bottom,
        greaterThan(AppSpacing.xs),
      );
    });

    testWidgets('띄워 둔 채 한국 시간 2월 1일 0시가 되면 사라진다', (tester) async {
      // 한국 시간 1월 31일 밤 11시.
      var now = DateTime.utc(2027, 1, 31, 14);
      debugPaywallNow = () => now;
      await _open(
        tester,
        _FakePurchases(),
        launch: launchOf(lastDay: DateTime.utc(2027, 1, 31)),
      );
      expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);
      expect(find.text('2월부터 14,900원'), findsOneWidget);

      now = DateTime.utc(2027, 1, 31, 15);
      await tester.pump(const Duration(hours: 1));
      await tester.pumpAndSettle();
      expectNoNotice();
    });

    testWidgets('띄워 둔 채 잠갔다가 2월 1일에 앱으로 돌아오면 사라진다', (tester) async {
      var now = DateTime.utc(2027, 1, 31, 14, 30);
      debugPaywallNow = () => now;
      await _open(
        tester,
        _FakePurchases(),
        launch: launchOf(lastDay: DateTime.utc(2027, 1, 31)),
      );
      expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);

      // 잠긴 동안 타이머가 돌지 못했다(시간을 흘리지 않고 시각만 옮긴다).
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      now = DateTime.utc(2027, 1, 31, 23);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expectNoNotice();
    });

    testWidgets('타이머가 조금 일찍 돌아도 끝나는 순간에 다시 따져 사라진다', (tester) async {
      var now = DateTime.utc(2027, 1, 31, 14);
      debugPaywallNow = () => now;
      await _open(
        tester,
        _FakePurchases(),
        launch: launchOf(lastDay: DateTime.utc(2027, 1, 31)),
      );

      // 한 시간 타이머가 돌 때 시계는 아직 1초 전이다.
      now = DateTime.utc(2027, 1, 31, 14, 59, 59);
      await tester.pump(const Duration(hours: 1));
      expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);

      now = DateTime.utc(2027, 1, 31, 15);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expectNoNotice();
    });

    testWidgets('나중 가격이 지금 가격보다 높지 않으면 그 카드의 나중 가격 줄만 숨긴다', (tester) async {
      await _open(tester, _FakePurchases(), launch: launchOf(six: 9900));

      expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);
      expect(find.text('2월부터 9,900원'), findsNothing);
      expect(find.text('2월부터 3,900원'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^6개월, 9,900원, 월 ')), findsOneWidget);
    });

    group('구독 중인 사용자', () {
      const keepLine =
          '구독을 유지하는 동안 지금 가격으로 갱신돼요. '
          '구독이 끝나고 60일이 지나 다시 구독하면 그때의 가격이 적용돼요.';
      final past = launchOf(lastDay: DateTime.utc(2020, 1, 31));

      SubscriptionProduct won(SubscriptionPlan plan, double price) =>
          SubscriptionProduct(
            plan: plan,
            priceLabel: '₩$price',
            rawPrice: price,
            currencyCode: 'KRW',
            currencySymbol: '₩',
          );
      Map<SubscriptionPlan, SubscriptionProduct> store(
        double six,
        double monthly,
      ) => {
        SubscriptionPlan.sixMonths: won(SubscriptionPlan.sixMonths, six),
        SubscriptionPlan.monthly: won(SubscriptionPlan.monthly, monthly),
      };

      SubscriptionRenewal renews(
        SubscriptionPlan plan,
        double? price, {
        SubscriptionPlan? next,
        double? nextPrice,
        bool auto = true,
        String currency = 'KRW',
      }) => SubscriptionRenewal(
        willAutoRenew: auto,
        periodEnd: DateTime(2099, 2, 15),
        plan: plan,
        price: price,
        nextPlan: next,
        nextPrice: nextPrice,
        currencyCode: currency,
      );

      Future<void> openAs(
        WidgetTester tester,
        SubscriptionPlan plan,
        _FakePurchases purchases,
        PaywallLaunchPrice? launch,
      ) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': plan.productId},
        );
        await _open(
          tester,
          purchases,
          isSubscribed: () => true,
          launch: launch,
        );
      }

      void expectKeeps() {
        expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);
        expect(_label(PaywallLaunchPrice.keepSentence), findsOneWidget);
        expect(_label(keepLine), findsOneWidget);
        // 새로 살 사람에게 하는 말은 없다.
        expect(_label(sentence), findsNothing);
        expect(_label(renewalLine), findsNothing);
        expect(find.textContaining('2월부터'), findsNothing);
      }

      void expectNoKeeps() {
        expectNoNotice();
        expect(_label(PaywallLaunchPrice.keepSentence), findsNothing);
        expect(_label(keepLine), findsNothing);
      }

      testWidgets('1월: 유지하면 그대로라고 알리고 나중 가격 줄은 없다', (tester) async {
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(11900, 2900))
            ..renewal = renews(SubscriptionPlan.monthly, 2900),
          launchOf(),
        );

        expectKeeps();
        expect(
          find.bySemanticsLabel('6개월, 11,900원, 월 1,983원, 31% 아껴요'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('1개월, 2,900원, 매달 결제, 이용 중'),
          findsOneWidget,
        );
      });

      testWidgets('2월 뒤 1개월: 실제 갱신 가격을 보이고 할인율도 그 가격과 견준다', (tester) async {
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(14900, 3900))
            ..renewal = renews(SubscriptionPlan.monthly, 2900),
          past,
        );

        expectKeeps();
        expect(
          find.bySemanticsLabel('6개월, 14,900원, 월 2,483원, 14% 아껴요'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('1개월, 2,900원, 매달 결제, 이용 중'),
          findsOneWidget,
        );
        expect(find.text('3,900원'), findsNothing);
      });

      testWidgets('2월 뒤 6개월: 쓰는 상품만 실제 갱신 가격이다', (tester) async {
        await openAs(
          tester,
          SubscriptionPlan.sixMonths,
          _FakePurchases(products: store(14900, 3900))
            ..renewal = renews(SubscriptionPlan.sixMonths, 11900),
          past,
        );

        expectKeeps();
        expect(
          find.bySemanticsLabel('6개월, 11,900원, 월 1,983원, 이용 중'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('1개월, 3,900원, 매달 결제'), findsOneWidget);
      });

      testWidgets('2월 뒤 새 가격으로 산 사람에게는 안내가 없다', (tester) async {
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(14900, 3900))
            ..renewal = renews(SubscriptionPlan.monthly, 3900),
          past,
        );
        expectNoKeeps();
      });

      testWidgets('자동 갱신을 꺼도 기간이 남아 있으면 안내한다', (tester) async {
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(14900, 3900))
            ..renewal = renews(SubscriptionPlan.monthly, 2900, auto: false),
          past,
        );
        expectKeeps();
        expect(_label('2월 15일까지 이용할 수 있어요'), findsOneWidget);
      });

      testWidgets('바꾸기를 예약했으면 안내가 없고, 예약한 상품은 그 갱신 가격이다', (tester) async {
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(14900, 3900))
            ..renewal = renews(
              SubscriptionPlan.monthly,
              2900,
              next: SubscriptionPlan.sixMonths,
              nextPrice: 11900,
            ),
          past,
        );

        expectNoKeeps();
        expect(find.text('2,900원'), findsOneWidget);
        expect(find.text('11,900원'), findsOneWidget);
        await _tapPlan(tester, '6개월');
        expect(_label('2월 15일부터 6개월 구독으로 바뀌어요'), findsOneWidget);
      });

      testWidgets('내는 가격을 모르면 끝 날짜까지만 안내한다', (tester) async {
        for (final renewal in [
          null,
          renews(SubscriptionPlan.monthly, null),
          renews(SubscriptionPlan.monthly, 2.99, currency: 'USD'),
        ]) {
          await openAs(
            tester,
            SubscriptionPlan.monthly,
            _FakePurchases(products: store(11900, 2900))..renewal = renewal,
            launchOf(),
          );
          expectKeeps();
          expect(find.text('2,900원'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());

          await openAs(
            tester,
            SubscriptionPlan.monthly,
            _FakePurchases(products: store(14900, 3900))..renewal = renewal,
            past,
          );
          expectNoKeeps();
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('Remote Config 값이나 쓰는 상품을 모르면 안내가 없다', (tester) async {
        final purchases = _FakePurchases(products: store(11900, 2900))
          ..renewal = renews(SubscriptionPlan.monthly, 2900);
        await openAs(tester, SubscriptionPlan.monthly, purchases, null);
        expectNoKeeps();
        await tester.pumpWidget(const SizedBox());

        FirestoreService.debugReset();
        await _open(
          tester,
          purchases,
          isSubscribed: () => true,
          launch: launchOf(),
        );
        expectNoKeeps();
      });

      testWidgets('실제로 내는 가격을 읽을 때까지 스토어 가격을 먼저 그리지 않는다', (tester) async {
        final gate = Completer<SubscriptionRenewal?>();
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(14900, 3900))..renewalGate = gate,
          past,
        );
        expect(find.textContaining('00원'), findsNothing);
        expectNoKeeps();

        gate.complete(renews(SubscriptionPlan.monthly, 2900));
        await tester.pumpAndSettle();
        expect(find.text('2,900원'), findsOneWidget);
        expectKeeps();
      });

      testWidgets('답이 없으면 잠시 뒤 스토어 가격으로 그리고, 늦게 온 답을 반영한다', (tester) async {
        final gate = Completer<SubscriptionRenewal?>();
        await openAs(
          tester,
          SubscriptionPlan.monthly,
          _FakePurchases(products: store(14900, 3900))..renewalGate = gate,
          past,
        );
        expect(find.text('3,900원'), findsNothing);

        await tester.pump(kPaywallRenewalWait);
        await tester.pumpAndSettle();
        expect(find.text('3,900원'), findsOneWidget);
        await _tapPlan(tester, '6개월');
        expect(
          find.text(paywallChangeLabel(SubscriptionPlan.sixMonths)),
          findsOneWidget,
        );

        gate.complete(renews(SubscriptionPlan.monthly, 2900));
        await tester.pumpAndSettle();
        expect(find.text('2,900원'), findsOneWidget);
        expectKeeps();
      });

      testWidgets('연 뒤에 구독이 켜져도 가격과 안내가 사라지지 않고 문장만 바뀐다', (tester) async {
        var subscribed = false;
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProMonthlyProductId},
        );
        final gate = Completer<SubscriptionRenewal?>();
        await _open(
          tester,
          _FakePurchases(products: store(11900, 2900))..renewalGate = gate,
          isSubscribed: () => subscribed,
          launch: launchOf(),
        );
        expect(_label(sentence), findsOneWidget);

        subscribed = true;
        await tester.tap(find.text('구독하기'));
        await tester.pumpAndSettle();
        expectKeeps();
        expect(find.text('2,900원'), findsOneWidget);

        gate.complete(renews(SubscriptionPlan.monthly, 2900));
        await tester.pumpAndSettle();
        expectKeeps();
      });
    });

    testWidgets('통화가 원화가 아니면 안내 전체를 숨긴다', (tester) async {
      const usd = {
        SubscriptionPlan.sixMonths: SubscriptionProduct(
          plan: SubscriptionPlan.sixMonths,
          priceLabel: r'$9.99',
          rawPrice: 9.99,
          currencyCode: 'USD',
          currencySymbol: r'$',
        ),
        SubscriptionPlan.monthly: SubscriptionProduct(
          plan: SubscriptionPlan.monthly,
          priceLabel: r'$2.99',
          rawPrice: 2.99,
          currencyCode: 'USD',
          currencySymbol: r'$',
        ),
      };
      await _open(tester, _FakePurchases(products: usd), launch: launchOf());

      expect(find.text(r'$9.99'), findsOneWidget);
      expectNoNotice();
    });

    testWidgets('가격을 받기 전에는 안내가 없고, 받으면 보인다', (tester) async {
      final purchases = _FakePurchases()
        ..productsGate = Completer<Map<SubscriptionPlan, SubscriptionProduct>>();
      await _open(tester, purchases, settle: false, launch: launchOf());
      expectNoNotice();

      purchases.productsGate!.complete(_both);
      await tester.pumpAndSettle();
      expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);
      expect(find.text('2월부터 14,900원'), findsOneWidget);
    });

    for (final width in [320.0, 360.0]) {
      for (final scale in [1.3, 2.0]) {
        testWidgets('$width폭·글자 $scale배에서도 넘치지 않는다', (tester) async {
          await pumpTall(
            tester,
            launch: launchOf(),
            width: width,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.text(kPaywallLaunchPriceTag), findsOneWidget);
          expect(find.text('2월부터 14,900원'), findsOneWidget);
        });
      }
    }
  });

  group('구독 중인 사용자', () {
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    testWidgets('혜택과 상품은 그대로 보이고, 버튼은 눌리지 않는 "구독 중이에요"다', (tester) async {
      final purchases = _FakePurchases();
      await _open(tester, purchases, isSubscribed: () => true);

      expect(_label('사진 인식 무제한'), findsOneWidget);
      expect(find.text('9,900원'), findsOneWidget);
      expect(find.text('2,400원'), findsOneWidget);
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(find.text('구독하기'), findsNothing);
      expect(_cta(tester).onPressed, isNull);
      // 고른 상품 요약을 보이지 않는다. 해지 경로는 아래 자동 갱신 고지가 알린다.
      expect(_label('6개월마다 9,900원 · 언제든 해지할 수 있어요'), findsNothing);
      expect(_label(paywallRenewalNoticeItems[2]), findsOneWidget);
      expect(purchases.buys, isEmpty);
    });

    testWidgets('구매 복원이 없고, 닫기로 닫으면 토스트 없이 false 다', (tester) async {
      final purchases = _FakePurchases();
      final host = await _open(tester, purchases, isSubscribed: () => true);

      expect(find.text(kPaywallRestoreLabel), findsNothing);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(host.result, isFalse);
      expect(purchases.restores, 0);
      expect(find.byType(AppToastBar), findsNothing);
    });

    for (final (
          productId,
          name,
          other,
          otherPlan,
          label,
          summary,
          status,
          toast,
        )
        in [
      (
        kProSixMonthsProductId,
        '6개월',
        '1개월',
        SubscriptionPlan.monthly,
        '1개월 구독으로 바꾸기',
        '다음 결제일부터 1개월 구독으로 바뀌어요',
        PurchaseFlowStatus.changeScheduled,
        '1개월 구독으로 바꿨어요. 다음 결제일부터 적용돼요',
      ),
      (
        kProMonthlyProductId,
        '1개월',
        '6개월',
        SubscriptionPlan.sixMonths,
        '6개월 구독으로 바꾸기',
        '오늘 9,900원이 결제되고 6개월마다 갱신돼요\n1개월 구독의 남은 기간은 Apple이 환불해요',
        PurchaseFlowStatus.changed,
        '6개월 구독으로 바꿨어요',
      ),
    ]) {
      testWidgets('쓰는 상품($name)이 골라져 있고 "이용 중"이 붙으며 버튼은 눌리지 않는다', (
        tester,
      ) async {
        FirestoreService.debugReset(subscriptionDoc: {'productId': productId});
        final purchases = _FakePurchases();
        await _open(tester, purchases, isSubscribed: () => true);

        expect(find.text(kPaywallCurrentPlanTag), findsOneWidget);
        expect(
          tester.getSemantics(
            find.bySemanticsLabel(RegExp('^$name, .*이용 중')),
          ),
          isSemantics(
            isChecked: true,
            hasCheckedState: true,
            hasTapAction: true,
          ),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel(RegExp('^$other, '))),
          isSemantics(
            isChecked: false,
            hasCheckedState: true,
            hasTapAction: true,
          ),
        );
        expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
        expect(_cta(tester).onPressed, isNull);
      });

      testWidgets('다른 상품($other)을 고르면 버튼이 "$label"가 되고, 누르면 그 상품을 결제한다', (
        tester,
      ) async {
        FirestoreService.debugReset(subscriptionDoc: {'productId': productId});
        final purchases = _FakePurchases()
          ..renewal = const SubscriptionRenewal(willAutoRenew: true)
          ..nextResult = PurchaseFlowState(
            status,
            action: PurchaseFlowAction.purchase,
            plan: otherPlan,
          );
        final host = await _open(tester, purchases, isSubscribed: () => true);

        await _tapPlan(tester, other);

        // 고른 모양은 옮겨 가지만 '이용 중'은 쓰는 상품에 남는다.
        expect(
          tester.getSemantics(find.bySemanticsLabel(RegExp('^$other, '))),
          isSemantics(isChecked: true, hasCheckedState: true),
        );
        expect(
          tester.getSemantics(
            find.bySemanticsLabel(RegExp('^$name, .*이용 중')),
          ),
          isSemantics(isChecked: false, hasCheckedState: true),
        );
        expect(find.text(label), findsOneWidget);
        expect(find.text(kPaywallSubscribedLabel), findsNothing);
        expect(_label(summary), findsOneWidget);
        expect(find.text(kPaywallRestoreLabel), findsNothing);

        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump();

        expect(purchases.buys, [otherPlan]);
        expect(host.result, isTrue, reason: '바꾸면 닫는다');
        expect(_toast(toast), findsOneWidget);
        await tester.pumpAndSettle();
      });

      testWidgets('$other을 골랐다가 쓰는 상품($name)을 다시 고르면 "구독 중이에요"로 돌아온다', (
        tester,
      ) async {
        FirestoreService.debugReset(subscriptionDoc: {'productId': productId});
        final purchases = _FakePurchases();
        await _open(tester, purchases, isSubscribed: () => true);

        await _tapPlan(tester, other);
        await _tapPlan(tester, name);

        expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
        expect(_cta(tester).onPressed, isNull);
        expect(purchases.buys, isEmpty);
      });
    }

    testWidgets('이 기기의 Apple 계정에 구독이 없으면 환불을 약속하지 않는다', (tester) async {
      // 다른 Apple 계정으로 산 구독이면 바뀌는 것이 아니라 따로 결제된다.
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      await _open(tester, _FakePurchases(), isSubscribed: () => true);

      await _tapPlan(tester, '6개월');
      expect(_label('오늘 9,900원이 결제되고 6개월마다 갱신돼요'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('환불')), findsNothing);
    });

    testWidgets('바로 바뀐 구독 문서가 먼저 도착해도 닫히는 동안 모양이 그대로다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      final gate = Completer<PurchaseFlowState>();
      final purchases = _FakePurchases()
        ..renewal = const SubscriptionRenewal(willAutoRenew: true)
        ..resultGate = gate;
      final host = await _open(tester, purchases, isSubscribed: () => true);
      await _tapPlan(tester, '6개월');
      await tester.tap(find.text('6개월 구독으로 바꾸기'));
      await tester.pump();

      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProSixMonthsProductId},
      );
      gate.complete(
        const PurchaseFlowState(
          PurchaseFlowStatus.changed,
          action: PurchaseFlowAction.purchase,
          plan: SubscriptionPlan.sixMonths,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(host.result, isTrue);
      expect(find.text('6개월 구독으로 바꾸기'), findsOneWidget);
      expect(find.text(kPaywallSubscribedLabel), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('^1개월, .*이용 중')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('바꾸기를 예약해 뒀으면 그 상품에 "다음 결제일부터"가 붙고, 골라도 다시 걸지 않는다', (
      tester,
    ) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      final purchases = _FakePurchases()
        ..renewal = _renewsTo(SubscriptionPlan.sixMonths);
      await _open(tester, purchases, isSubscribed: () => true);

      // 쓰는 상품은 그대로 1개월이고 골라져 있다.
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp('^1개월, .*이용 중')),
        ),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
      expect(
        find.bySemanticsLabel(RegExp('^6개월, .*$kPaywallScheduledPlanTag')),
        findsOneWidget,
      );
      expect(find.text('31% 아껴요'), findsNothing);
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);

      await _tapPlan(tester, '6개월');
      expect(find.text(kPaywallScheduledLabel), findsOneWidget);
      expect(find.text('6개월 구독으로 바꾸기'), findsNothing);
      // 이미 예약했으니 '오늘 결제'가 아니라 바뀌는 때를 알린다.
      expect(_label('다음 결제일부터 6개월 구독으로 바뀌어요'), findsOneWidget);
      expect(_cta(tester).onPressed, isNull);
      expect(purchases.buys, isEmpty);

      // 쓰는 상품으로 돌아가도 결제를 걸지 않는다(예약은 iPhone 설정에서 되돌린다).
      await _tapPlan(tester, '1개월');
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(find.text(kPaywallScheduledLabel), findsNothing);
      expect(_cta(tester).onPressed, isNull);
      expect(purchases.buys, isEmpty);
    });

    testWidgets('연 뒤에 구독이 켜지면 그때 예약한 상품을 읽어 꼬리표를 붙인다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      var subscribed = false;
      final purchases = _FakePurchases()
        ..renewal = _renewsTo(SubscriptionPlan.sixMonths);
      await _open(tester, purchases, isSubscribed: () => subscribed);
      expect(purchases.renewalLoads, 0);
      expect(find.text(kPaywallScheduledPlanTag), findsNothing);

      subscribed = true;
      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();

      expect(purchases.renewalLoads, 1);
      expect(
        find.bySemanticsLabel(RegExp('^6개월, .*$kPaywallScheduledPlanTag')),
        findsOneWidget,
      );
      expect(purchases.buys, isEmpty);
    });

    testWidgets('예약이 없으면(다음에도 지금 상품) 꼬리표를 붙이지 않는다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      final purchases = _FakePurchases()
        ..renewal = _renewsTo(SubscriptionPlan.monthly);
      await _open(tester, purchases, isSubscribed: () => true);

      expect(purchases.renewalLoads, 1);
      expect(find.text(kPaywallScheduledPlanTag), findsNothing);
      expect(find.text('31% 아껴요'), findsOneWidget);
    });

    testWidgets('구독 중이 아니면 다음 갱신 상품을 묻지 않는다', (tester) async {
      final purchases = _FakePurchases()
        ..renewal = _renewsTo(SubscriptionPlan.sixMonths);
      await _open(tester, purchases);

      expect(purchases.renewalLoads, 0);
      expect(find.text(kPaywallScheduledPlanTag), findsNothing);
    });

    group('다음 결제일 줄', () {
      final end = DateTime(2099, 1, 31, 3, 1, 55);

      testWidgets('자동 갱신이 켜져 있으면 버튼 위에 "1월 31일에 갱신 예정"을 보인다', (
        tester,
      ) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProMonthlyProductId},
        );
        final purchases = _FakePurchases()
          ..renewal = SubscriptionRenewal(willAutoRenew: true, periodEnd: end);
        await _open(tester, purchases, isSubscribed: () => true);

        // 버튼 위 줄은 이 한 줄뿐이다(해지 경로는 아래 자동 갱신 고지에 있다).
        final notice = _label('1월 31일에 갱신 예정');
        expect(notice, findsOneWidget);
        expect(
          tester.getBottomLeft(notice).dy,
          lessThan(tester.getTopLeft(find.text(kPaywallSubscribedLabel)).dy),
        );
        expect(_label('구독 해지는 iPhone 설정 > 내 이름 > 구독에서 할 수 있어요'), findsNothing);
      });

      testWidgets('자동 갱신을 껐으면 "1월 31일까지 이용할 수 있어요"', (tester) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProMonthlyProductId},
        );
        final purchases = _FakePurchases()
          ..renewal = SubscriptionRenewal(willAutoRenew: false, periodEnd: end);
        await _open(tester, purchases, isSubscribed: () => true);

        expect(_label('1월 31일까지 이용할 수 있어요'), findsOneWidget);
        expect(_label('1월 31일에 갱신 예정'), findsNothing);
      });

      testWidgets('이 기기에 갱신 정보가 없으면 서버 만료일로 "까지"만 알린다', (tester) async {
        FirestoreService.debugReset(
          subscriptionDoc: {
            'isPro': true,
            'expiresAt': Timestamp.fromDate(end),
          },
        );
        await _open(tester, _FakePurchases(), isSubscribed: () => true);

        expect(_label('1월 31일까지 이용할 수 있어요'), findsOneWidget);
      });

      testWidgets('갱신 정보를 다 읽기 전에는 날짜를 그리지 않고 자리만 잡아 둔다', (
        tester,
      ) async {
        FirestoreService.debugReset(
          subscriptionDoc: {
            'productId': kProMonthlyProductId,
            'expiresAt': Timestamp.fromDate(end),
          },
        );
        final gate = Completer<SubscriptionRenewal?>();
        final purchases = _FakePurchases()..renewalGate = gate;
        await _open(tester, purchases, isSubscribed: () => true);
        expect(find.bySemanticsLabel(RegExp('1월 31일')), findsNothing);
        // 줄 자리는 미리 잡혀 있어, 날짜가 들어와도 바 높이가 그대로다.
        final cta = find.text(kPaywallSubscribedLabel);
        final before = tester.getTopLeft(cta).dy;

        gate.complete(SubscriptionRenewal(willAutoRenew: true, periodEnd: end));
        await tester.pumpAndSettle();
        expect(_label('1월 31일에 갱신 예정'), findsOneWidget);
        expect(tester.getTopLeft(cta).dy, before);
        expect(_label('1월 31일까지 이용할 수 있어요'), findsNothing);
      });

      testWidgets('1개월로 바꾸면 날짜 줄 대신 그날부터 바뀐다고 알린다', (
        tester,
      ) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProSixMonthsProductId},
        );
        final purchases = _FakePurchases()
          ..renewal = SubscriptionRenewal(willAutoRenew: true, periodEnd: end);
        await _open(tester, purchases, isSubscribed: () => true);

        await _tapPlan(tester, '1개월');
        expect(_label('1월 31일에 갱신 예정'), findsNothing);
        // 바뀌는 날을 알아 '다음 결제일' 대신 그 날짜를 쓴다.
        expect(_label('1월 31일부터 1개월 구독으로 바뀌어요'), findsOneWidget);

        await _tapPlan(tester, '6개월');
        expect(_label('1월 31일에 갱신 예정'), findsOneWidget);
      });

      // 상품 카드 끝이 바에 걸릴락 말락 하는 높이들. 바가 한 줄 높아져도 위쪽 간격을
      // 다시 좁히지 않는다.
      for (final height in [852.0, 888.0, 904.0, 928.0]) {
        testWidgets('6개월로 바꾸면 오늘 결제와 환불을 알리고, 카드는 움직이지 않는다($height)', (
          tester,
        ) async {
          FirestoreService.debugReset(
            subscriptionDoc: {'productId': kProMonthlyProductId},
          );
          final purchases = _FakePurchases()
            ..renewal = SubscriptionRenewal(
              willAutoRenew: true,
              periodEnd: end,
            );
          await _open(tester, purchases, isSubscribed: () => true);
          tester.view.physicalSize = Size(1170, height * 3);
          await tester.pumpAndSettle();
          final card = find.bySemanticsLabel(RegExp('^6개월, '));
          final before = tester.getTopLeft(card).dy;
          final cta = tester.getBottomLeft(find.byType(FilledButton)).dy;

          await tester.tap(card);
          await tester.pumpAndSettle();
          expect(
            _label('오늘 9,900원이 결제되고 6개월마다 갱신돼요\n1개월 구독의 남은 기간은 Apple이 환불해요'),
            findsOneWidget,
          );
          expect(tester.getTopLeft(card).dy, before);
          expect(tester.getBottomLeft(find.byType(FilledButton)).dy, cta);
        });
      }

      test('이미 지난 날짜면 줄이 없다(결제 재시도 중 등)', () {
        expect(
          paywallNextBillingNotice(
            renewal: SubscriptionRenewal(willAutoRenew: true, periodEnd: end),
            serverExpiresAt: null,
            now: end.add(const Duration(minutes: 1)),
          ),
          isNull,
        );
      });

      test('기기 갱신 정보의 날짜가 서버 만료일보다 앞선다', () {
        expect(
          paywallNextBillingNotice(
            renewal: SubscriptionRenewal(willAutoRenew: true, periodEnd: end),
            serverExpiresAt: DateTime(2027, 7, 31),
            now: DateTime(2026, 12, 18),
          ),
          '1월 31일에 갱신 예정',
        );
      });

      test('나중에 바뀌는 안내는 날짜를 알면 그날부터, 모르면 다음 결제일부터', () {
        expect(
          paywallChangeLaterSummary(SubscriptionPlan.monthly, from: end),
          '1월 31일부터 1개월 구독으로 바뀌어요',
        );
        expect(
          paywallChangeLaterSummary(SubscriptionPlan.monthly),
          '다음 결제일부터 1개월 구독으로 바뀌어요',
        );
      });

      test('6개월로만 바로 결제된다(App Store Connect 등급과 같다)', () {
        expect(paywallChangesNow(SubscriptionPlan.sixMonths), isTrue);
        expect(paywallChangesNow(SubscriptionPlan.monthly), isFalse);
      });

      testWidgets('날짜를 모르면 줄이 없다', (tester) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProMonthlyProductId},
        );
        final purchases = _FakePurchases()
          ..renewal = const SubscriptionRenewal(willAutoRenew: true);
        await _open(tester, purchases, isSubscribed: () => true);

        expect(find.bySemanticsLabel(RegExp('갱신 예정|까지 이용')), findsNothing);
        expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      });
    });

    testWidgets('게스트는 바꾸기도 결제하지 않고 로그인부터 한다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      var logins = 0;
      final purchases = _FakePurchases();
      await _open(
        tester,
        purchases,
        guest: true,
        login: (_) async {
          logins++;
          return GuestUpgradeResult.failed;
        },
        isSubscribed: () => true,
      );

      await _tapPlan(tester, '6개월');
      await tester.tap(find.text('6개월 구독으로 바꾸기'));
      await tester.pumpAndSettle();

      expect(logins, 1);
      expect(purchases.buys, isEmpty);
    });

    testWidgets('구독을 모르던 사용자의 결제가 변경 예약으로 끝나도 닫고 그 토스트를 띄운다', (tester) async {
      // 앱은 무료로 알았지만 Apple 계정에는 1개월 구독이 살아 있던 경우.
      final purchases = _FakePurchases()
        ..nextResult = const PurchaseFlowState(
          PurchaseFlowStatus.changeScheduled,
          action: PurchaseFlowAction.purchase,
          plan: SubscriptionPlan.sixMonths,
        );
      final host = await _open(tester, purchases);

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      await tester.pump();

      expect(host.result, isTrue);
      expect(_toast('6개월 구독으로 바꿨어요. 다음 결제일부터 적용돼요'), findsOneWidget);
      expect(_toast('구독을 시작했어요'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('연 뒤에 구독이 켜지면, 첫 누름에 쓰는 상품이 골라진다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      var subscribed = false;
      final purchases = _FakePurchases();
      await _open(tester, purchases, isSubscribed: () => subscribed);
      // 무료일 때는 6개월이 골라져 있다.
      subscribed = true;
      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();

      expect(purchases.buys, isEmpty);
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp('^1개월, .*이용 중')),
        ),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
      expect(_cta(tester).onPressed, isNull);
    });

    testWidgets('바꾸기가 취소되면 화면에 남고 토스트가 없다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      final purchases = _FakePurchases();
      final host = await _open(tester, purchases, isSubscribed: () => true);

      await _tapPlan(tester, '6개월');
      await tester.tap(find.text('6개월 구독으로 바꾸기'));
      await tester.pumpAndSettle();

      expect(purchases.buys, [SubscriptionPlan.sixMonths]);
      expect(host.closed, isFalse);
      expect(find.byType(AppToastBar), findsNothing);
      expect(find.text('6개월 구독으로 바꾸기'), findsOneWidget);
    });

    testWidgets('게스트여도 구독 중이면 로그인으로 보내지 않고 "구독 중이에요"다', (tester) async {
      var logins = 0;
      await _open(
        tester,
        _FakePurchases(),
        guest: true,
        login: (_) async {
          logins++;
          return GuestUpgradeResult.linked;
        },
        isSubscribed: () => true,
      );

      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(find.text('로그인하고 구독하기'), findsNothing);
      expect(find.text(kPaywallRestoreLabel), findsNothing);
      expect(_cta(tester).onPressed, isNull);
      expect(logins, 0);
    });

    testWidgets('가격을 불러오는 동안에도 쓰는 상품을 고른 모양으로 둔다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProMonthlyProductId},
      );
      final gate = Completer<Map<SubscriptionPlan, SubscriptionProduct>>();
      final purchases = _FakePurchases()..productsGate = gate;
      await _open(tester, purchases, settle: false, isSubscribed: () => true);

      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^1개월'))),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^6개월'))),
        isSemantics(isChecked: false, hasCheckedState: true),
      );
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(_cta(tester).onPressed, isNull);

      gate.complete(_both);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^1개월, .*이용 중'))),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
    });

    testWidgets('가격을 못 불러와도 아래 바는 "구독 중이에요"다', (tester) async {
      await _open(
        tester,
        _FakePurchases(products: const {}),
        isSubscribed: () => true,
      );

      expect(find.text('가격을 불러오지 못했어요'), findsOneWidget);
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(_cta(tester).onPressed, isNull);
    });

    testWidgets('받은 상품이 하나뿐이고 쓰는 상품이 아니면 고른 카드 없이 열린다', (tester) async {
      FirestoreService.debugReset(
        subscriptionDoc: {'productId': kProSixMonthsProductId},
      );
      await _open(
        tester,
        _FakePurchases(products: const {SubscriptionPlan.monthly: _monthly}),
        isSubscribed: () => true,
      );

      // 쓰는 상품(6개월)을 못 받았다. 받은 상품을 고른 채로 열지 않는다(열자마자
      // 바꾸기 버튼이 켜지지 않게).
      expect(find.text('6개월'), findsNothing);
      expect(find.text(kPaywallCurrentPlanTag), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^1개월, '))),
        isSemantics(isChecked: false, hasCheckedState: true),
      );
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(_cta(tester).onPressed, isNull);

      await _tapPlan(tester, '1개월');
      expect(find.text('1개월 구독으로 바꾸기'), findsOneWidget);
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('320폭·글자 $scale배에서도 넘치지 않는다', (tester) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProSixMonthsProductId},
        );
        tester.view.physicalSize = const Size(320 * 3, 2340);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: PaywallScreen(
              from: PaywallFrom.settings,
              // 결제일 줄까지 그려 아래 고정 바가 가장 높을 때를 본다.
              purchases: _FakePurchases()
                ..renewal = SubscriptionRenewal(
                  willAutoRenew: true,
                  periodEnd: DateTime(2099, 12, 31),
                ),
              isGuest: () => false,
              isSubscribed: () => true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
        expect(find.text(kPaywallCurrentPlanTag), findsOneWidget);
        expect(_label('12월 31일에 갱신 예정'), findsOneWidget);
      });
    }

    testWidgets('연 뒤에 구독이 켜지면, 구독하기를 눌러도 결제하지 않고 "구독 중이에요"로 바뀐다', (
      tester,
    ) async {
      var subscribed = false;
      final purchases = _FakePurchases();
      await _open(tester, purchases, isSubscribed: () => subscribed);
      expect(find.text('구독하기'), findsOneWidget);

      // 승인 대기가 풀리는 등, 화면이 떠 있는 동안 구독이 켜졌다.
      subscribed = true;
      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();

      expect(purchases.buys, isEmpty);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
      expect(find.text(kPaywallRestoreLabel), findsNothing);
      expect(_cta(tester).onPressed, isNull);
    });

    testWidgets('결제에 성공해 닫히는 동안에는 "구독 중이에요"로 바뀌지 않는다', (tester) async {
      var subscribed = false;
      final gate = Completer<PurchaseFlowState>();
      final purchases = _FakePurchases()..resultGate = gate;
      final host = await _open(
        tester,
        purchases,
        isSubscribed: () => subscribed,
      );

      await tester.tap(find.text('구독하기'));
      await tester.pump();
      // 구독 문서가 먼저 도착하고, 그 뒤에 결과가 온다.
      subscribed = true;
      gate.complete(_purchase(PurchaseFlowStatus.success));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 닫히는 중: 화면은 아직 보이지만 모양은 열 때 그대로다.
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.text(kPaywallSubscribedLabel), findsNothing);
      expect(find.text('구독하기'), findsOneWidget);
      expect(find.text(kPaywallRestoreLabel), findsOneWidget);
      expect(find.text(kPaywallCurrentPlanTag), findsNothing);

      await tester.pumpAndSettle();
      expect(host.result, isTrue);
    });

    testWidgets('상품을 모르는 구독이면 어느 카드도 고른 모양이 아니다', (tester) async {
      await _open(tester, _FakePurchases(), isSubscribed: () => true);

      expect(find.text(kPaywallCurrentPlanTag), findsNothing);
      for (final name in ['6개월', '1개월']) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(RegExp('^$name, '))),
          isSemantics(isChecked: false, hasCheckedState: true),
        );
      }
    });
  });

  group('기능 설명 구역', () {
    /// 폭 [width]·글자 [scale]배 화면에 구독 화면만 띄운다.
    Future<void> pumpAt(
      WidgetTester tester, {
      double width = 360,
      double height = 780,
      double scale = 1,
      bool winterDecor = false,
    }) async {
      tester.view.physicalSize = Size(width * 3, height * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: PaywallScreen(
            from: PaywallFrom.settings,
            purchases: _FakePurchases(),
            isGuest: () => false,
            winterDecor: () async => winterDecor,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder samples() => find.descendant(
      of: find.byType(PaywallShareSamples),
      matching: find.byType(RecordShareImage),
    );

    testWidgets('상품 카드 아래로 리포트 → 공유 꾸미기 → 고지 → 약관 링크 순서다', (tester) async {
      await pumpAt(tester);

      final plan = tester.getRect(
        find.bySemanticsLabel(RegExp('^1개월, 2,400원')),
      );
      final report = tester.getRect(find.byType(PaywallReportFeature));
      final share = tester.getRect(find.byType(PaywallShareFeature));
      final notice = tester.getRect(_label(paywallRenewalNoticeItems.first));
      final lastNotice = tester.getRect(
        _label(paywallRenewalNoticeItems.last),
      );
      final terms = tester.getRect(
        find.ancestor(
          of: find.text('이용약관'),
          matching: find.byType(TextButton),
        ),
      );

      // 상품 카드 아래 40, 리포트 블록과 밤색 띠 사이 40.
      expect(report.top, closeTo(plan.bottom + 40, 0.5));
      expect(share.top, closeTo(report.bottom + 40, 0.5));
      expect(notice.top, closeTo(share.bottom + AppSpacing.xl, 0.5));
      expect(terms.top, closeTo(lastNotice.bottom + AppSpacing.xs, 0.5));
      // 고지·링크 뒤에는 끝 여백뿐이다.
      final content = tester.getRect(
        find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Column),
            )
            .first,
      );
      expect(content.bottom, closeTo(terms.bottom + AppSpacing.xl, 0.5));
    });

    testWidgets('리포트 블록은 화면 좌우 여백 안에, 공유 꾸미기 띠는 화면 폭을 다 채운다', (tester) async {
      await pumpAt(tester);

      final share = tester.getRect(find.byType(PaywallShareFeature));
      expect(share.left, 0);
      expect(share.right, 360);
      final strip = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(PaywallShareFeature),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(strip.color, AppColors.flameNight);

      final example = tester.getRect(
        find.bySemanticsLabel(kPaywallReportExampleLabel),
      );
      expect(example.left, AppSpacing.screenHorizontal);
      expect(example.right, 360 - AppSpacing.screenHorizontal);
    });

    testWidgets('첫 화면에서는 상품 카드가 버튼 위에 다 보이고 기능 설명은 내려야 보인다', (tester) async {
      Rect planRect() =>
          tester.getRect(find.bySemanticsLabel(RegExp('^1개월, 2,400원')));
      Rect barRect() => tester.getRect(
        find
            .ancestor(
              of: find.byType(FilledButton),
              matching: find.byType(SafeArea),
            )
            .first,
      );
      // 테스트 글꼴은 실제보다 넓어, 넉넉한 화면에서 카드 끝과 바 높이를 잰 뒤
      // 카드가 20 걸리는 높이로 다시 띄운다.
      const tall = 2000.0;
      await pumpAt(tester, height: tall);
      final natural = planRect().bottom;
      final barHeight = tall - barRect().top;
      await pumpAt(
        tester,
        height: natural + AppSpacing.sm + barHeight - 20,
      );

      final plan = planRect();
      final bar = barRect();
      // 아래에 구역이 붙어도 걸린 만큼 좁혀 카드 끝과 바 사이에 sm 을 남긴다.
      expect(plan.bottom, closeTo(bar.top - AppSpacing.sm, 0.5));
      // 예시 그림과 고지는 아래 고정 바보다 아래(화면 밖)에서 시작한다.
      expect(
        tester.getRect(find.bySemanticsLabel(kPaywallReportExampleLabel)).top,
        greaterThan(bar.top),
      );
      expect(
        tester.getRect(_label(paywallRenewalNoticeItems.first)).top,
        greaterThan(bar.top),
      );
    });

    testWidgets('내려도 위 고정 바와 아래 고정 바는 그 자리에 있다', (tester) async {
      await _open(tester, _FakePurchases());
      final close = tester.getRect(find.byTooltip('닫기'));
      final cta = tester.getRect(find.byType(FilledButton));

      await tester.ensureVisible(find.text('이용약관'));
      await tester.pumpAndSettle();

      expect(tester.getRect(find.byTooltip('닫기')), close);
      expect(tester.getRect(find.byType(FilledButton)), cta);
      expect(find.text(kPaywallRestoreLabel), findsOneWidget);
      expect(find.text('구독하기'), findsOneWidget);
    });

    testWidgets('맨 위에서 아무리 당겨도 머리 블록 위는 밤색으로 채워진다', (tester) async {
      final screen = GlobalKey();
      await _open(
        tester,
        _FakePurchases(),
        builder: (context, child) =>
            RepaintBoundary(key: screen, child: child),
      );
      final scroll = find.byType(SingleChildScrollView);
      final viewport = tester.getRect(scroll);
      final content = find
          .descendant(of: scroll, matching: find.byType(Column))
          .first;
      expect(tester.getRect(content).top, viewport.top);

      final gesture = await tester.startGesture(viewport.topCenter);
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(0, 100));
        await tester.pump();
      }
      // 예전에 깔아 둔 밤색 면 높이(138)보다 더 내려온 상태다.
      final pulled = tester.getRect(content).top;
      expect(pulled - viewport.top, greaterThan(138));

      // 드러난 자리를 위 고정 바 끝부터 머리 블록 첫머리까지 실제 색으로 본다.
      expect(
        await _leftEdgeColors(tester, screen, viewport.top, pulled + 2),
        {_rgba(AppColors.flameNight)},
      );

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(content).top, viewport.top);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('열리는 중처럼 픽셀 사이에 놓여도 밤색 면 이음매에 밝은 줄이 없다', (tester) async {
      final screen = GlobalKey();
      final shift = ValueNotifier<double>(0);
      addTearDown(shift.dispose);
      await _open(
        tester,
        _FakePurchases(),
        builder: (context, child) => RepaintBoundary(
          key: screen,
          child: ValueListenableBuilder(
            valueListenable: shift,
            builder: (context, dy, _) =>
                Transform.translate(offset: Offset(0, dy), child: child),
          ),
        ),
      );
      // 한 픽셀은 1/3 이다. 이음매가 픽셀의 여러 자리에 걸리게 조금씩 옮긴다.
      for (final dy in [100.0, 100.05, 100.1, 100.17, 100.25, 100.3]) {
        shift.value = dy;
        await tester.pump();
        final bar = tester.getRect(find.byTooltip('닫기'));
        final icon = tester.getRect(find.byType(PaywallBenefitIcon).first);
        // 위 고정 바에서 혜택 카드 뒤 밤색 띠까지, 이음매 둘을 지난다.
        expect(
          await _leftEdgeColors(tester, screen, bar.top, icon.top - 16),
          {_rgba(AppColors.flameNight)},
          reason: '$dy 내려온 자리',
        );
      }
    });

    testWidgets('카메라 든 불꽃이는 화면 오른쪽 끝에서 xxs 안쪽에 있다', (tester) async {
      await _open(tester, _FakePurchases());
      final mascot = find.byWidgetPredicate(
        (w) => w is FlameMascot && w.prop == FlameMascotProp.cameraOnDark,
      );
      final width = tester.getSize(find.byType(PaywallScreen)).width;
      expect(
        tester.getRect(mascot).right,
        closeTo(width - AppSpacing.xxs, 0.01),
      );
    });

    testWidgets('말풍선 꼬리 끝은 불꽃이 몸통 바로 앞(sm)에 있다', (tester) async {
      final screen = GlobalKey();
      await _open(
        tester,
        _FakePurchases(),
        builder: (context, child) =>
            RepaintBoundary(key: screen, child: child),
      );
      final bubble = tester.getRect(find.byType(PaywallBubble));

      // 꼬리 높이에서 오른쪽으로 가며 처음 만나는 몸통 색까지를 잰다.
      final body = await tester.runAsync(() async {
        final boundary =
            screen.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = (await image.toByteData())!;
        final y = bubble.center.dy.round();
        var x = bubble.right.ceil();
        while (x < image.width &&
            bytes.getUint32((y * image.width + x) * 4) !=
                _rgba(AppColors.flameBody)) {
          x++;
        }
        image.dispose();
        return x;
      });
      expect(body! - bubble.right, closeTo(AppSpacing.sm, 1.5));
    });

    testWidgets('머리는 꼬리표·제목·부제이고, 꼬리표는 혜택 이름과 같은 말이다', (tester) async {
      await pumpAt(tester);

      for (final benefit in [
        PaywallBenefit.flameReport,
        PaywallBenefit.shareDecor,
      ]) {
        final name = paywallBenefitCopy(benefit).title;
        final tag = find.widgetWithText(PaywallTag, name);
        expect(tag, findsOneWidget);
        expect(tester.widget<PaywallTag>(tag).face, AppColors.paywallAccent);
      }
      expect(
        find.bySemanticsLabel('한 달 식단, 불꽃이가 읽어줘요'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('내 기록을 내 취향대로 꾸며요'), findsOneWidget);
      // 두 제목은 읽기 도구에 제목으로 알린다.
      for (final title in ['한 달 식단, 불꽃이가 읽어줘요', '내 기록을 내 취향대로 꾸며요']) {
        final node = tester.getSemantics(find.bySemanticsLabel(title));
        expect(node.flagsCollection.isHeader, isTrue, reason: title);
      }
      expect(_label(kPaywallReportSubtitle), findsOneWidget);
      expect(_label(kPaywallShareSubtitle), findsOneWidget);
    });

    testWidgets('상품을 골라도 두 블록을 다시 만들지 않는다', (tester) async {
      await pumpAt(tester);
      final report = tester.widget(find.byType(PaywallReportFeature));
      final share = tester.widget(find.byType(PaywallShareFeature));

      await _tapPlan(tester, '1개월');
      await _tapPlan(tester, '6개월');

      // 같은 위젯을 넘겨야 예시 그림(공유 이미지 셋 등)을 다시 빌드하지 않는다.
      expect(tester.widget(find.byType(PaywallReportFeature)), same(report));
      expect(tester.widget(find.byType(PaywallShareFeature)), same(share));
    });

    testWidgets('겨울 꾸밈이 켜지면 공유 블록을 새로 만들어 넘긴다', (tester) async {
      await pumpAt(tester, winterDecor: true);

      final share = tester.widget<PaywallShareFeature>(
        find.byType(PaywallShareFeature),
      );
      expect(share.winter, isTrue);
    });

    testWidgets('예시 그림은 따로 칠하는 층이다', (tester) async {
      await pumpAt(tester);

      for (final label in [
        kPaywallReportExampleLabel,
        kPaywallShareSamplesLabel,
        kPaywallPickerExampleLabel,
      ]) {
        expect(
          find.descendant(
            of: find.bySemanticsLabel(label),
            matching: find.byType(RepaintBoundary),
          ),
          findsWidgets,
          reason: label,
        );
      }
    });

    testWidgets("공유 꾸미기 제목은 '내 취향'만 주황이고 나머지는 흰색이다", (tester) async {
      await pumpAt(tester);

      final title = tester.widget<RichText>(
        find.descendant(
          of: find.bySemanticsLabel('내 기록을 내 취향대로 꾸며요'),
          matching: find.byType(RichText),
        ),
      );
      final root = (title.text as TextSpan).children!.single as TextSpan;
      expect(root.style?.color, AppColors.textOnDark);
      expect(root.style?.fontSize, AppFontSize.paywallFeatureTitle);
      expect(root.style?.fontWeight, AppFontWeight.heavy);
      final accented = [
        for (final span in root.children!.cast<TextSpan>())
          if (span.style?.color == AppColors.paywallAccent)
            keepAllPlain(span.text!),
      ];
      expect(accented, [kPaywallShareTitleAccent]);
      for (final span in root.children!.cast<TextSpan>()) {
        if (span.style?.color != AppColors.paywallAccent) {
          expect(span.style?.color, isNull, reason: '바탕 글자색(흰색)을 그대로 쓴다');
        }
      }
    });

    test("새 문구에 'AI'와 가운데점이 없다", () {
      for (final copy in [
        kPaywallReportTitle,
        kPaywallReportSubtitle,
        kPaywallShareTitleLead,
        kPaywallShareTitleAccent,
        kPaywallShareTitleTail,
        kPaywallShareSubtitle,
        kPaywallPickerFlameLabel,
        kPaywallPickerPaletteLabel,
        kPaywallReportExampleLabel,
        kPaywallShareSamplesLabel,
        kPaywallPickerExampleLabel,
      ]) {
        expect(copy, isNot(contains('AI')));
        expect(copy, isNot(contains('·')));
      }
    });

    testWidgets('리포트 예시는 한마디·하루 평균·탄단지 비율·시상대 1~3등을 보인다', (tester) async {
      await pumpAt(tester);

      final example = find.bySemanticsLabel(kPaywallReportExampleLabel);
      Finder inExample(String text) =>
          find.descendant(of: example, matching: find.text(text));
      for (final text in [
        '불꽃이 한마디',
        '하루 평균',
        '1,920',
        '탄단지 비율',
        '탄 49%',
        '단 19%',
        '지 32%',
        '자주 먹는 음식',
        '1',
        '2',
        '3',
        '6번',
      ]) {
        expect(inExample(text), findsOneWidget, reason: text);
      }
      expect(inExample('5번'), findsNWidgets(2));
      // 카드 네 장의 제목은 크기가 같고, 밤색 카드만 흰 글자다.
      for (final (title, color) in [
        ('불꽃이 한마디', AppColors.textOnDark),
        ('하루 평균', AppColors.textStrong),
        ('탄단지 비율', AppColors.textStrong),
        ('자주 먹는 음식', AppColors.textStrong),
      ]) {
        final style = tester.widget<Text>(inExample(title)).style!;
        expect(style.fontSize, AppFontSize.title, reason: title);
        expect(style.color, color, reason: title);
      }
      // 시상대 불꽃이 셋 + 한마디 불꽃이. 새 그림 없이 있는 불꽃이만 쓴다.
      final flames = tester.widgetList<FlameMascot>(
        find.descendant(of: example, matching: find.byType(FlameMascot)),
      );
      expect(flames, hasLength(4));
      expect(flames.map((f) => f.state).toSet(), {FlameState.growing});
      // 높은 단일수록 불꽃이가 크다.
      expect(
        flames.map((f) => f.height).toSet(),
        containsAll([
          AppSizes.paywallPodiumMascotFirst,
          AppSizes.paywallPodiumMascotSecond,
          AppSizes.paywallPodiumMascotThird,
        ]),
      );
    });

    testWidgets('시상대는 왼쪽부터 2등·1등·3등이고 1등 단이 가장 높다', (tester) async {
      await pumpAt(tester);

      final example = find.bySemanticsLabel(kPaywallReportExampleLabel);
      Rect rank(String n) => tester.getRect(
        find.descendant(of: example, matching: find.text(n)),
      );
      expect(rank('2').center.dx, lessThan(rank('1').center.dx));
      expect(rank('1').center.dx, lessThan(rank('3').center.dx));
      expect(rank('1').top, lessThan(rank('2').top));
      expect(rank('2').top, lessThan(rank('3').top));
    });

    testWidgets('공유 이미지 셋은 실제 공유 이미지이고 분홍이 맨 위에 겹친다', (tester) async {
      await pumpAt(tester);

      final images = tester.widgetList<RecordShareImage>(samples()).toList();
      expect(images.map((i) => i.style.palette), [
        RecordSharePalette.mint,
        RecordSharePalette.winterBurgundy,
        RecordSharePalette.pink,
      ]);
      expect(images.map((i) => i.shape).toSet(), {RecordShareShape.story});
      // 같은 가짜 한 달을 담는다: 기록한 날 24일(달성 14, 근접 6, 기록만 4).
      final summary = images.first.summary;
      expect(images.map((i) => i.summary).toSet(), {summary});
      expect(summary.recordedDays, 24);
      expect(summary.achievedDays, 14);
      expect(summary.nearDays, 6);
      expect(summary.recordedOnlyDays, 4);
      expect(recordShareBubbleCopy(summary), '8월도 잘 탔다!');

      // 가운데 분홍은 바로 서고 양옆은 서로 반대로 기운다. getRect 는 왼쪽 위와
      // 오른쪽 아래 모서리를 옮겨 재므로, 시계 반대로 기운 민트는 바로 선 것보다
      // 넓고 낮게, 시계 방향으로 기운 버건디는 좁고 높게 나온다.
      final mint = tester.getRect(samples().at(0));
      final burgundy = tester.getRect(samples().at(1));
      final pink = tester.getRect(samples().at(2));
      const upright = 360 / 640;
      expect(pink.width / pink.height, closeTo(upright, 0.001));
      expect(mint.width / mint.height, greaterThan(upright + 0.05));
      expect(burgundy.width / burgundy.height, lessThan(upright - 0.05));
      expect(mint.center.dx, lessThan(pink.left));
      expect(burgundy.center.dx, greaterThan(pink.right));
      // 가운데가 양옆보다 크다(0.44배와 0.36배).
      expect(
        pink.width,
        closeTo(360 * AppSizes.paywallShareSampleScale, 0.5),
      );
      expect(pink.height, greaterThan(mint.height));
    });

    testWidgets('겨울 꾸밈은 켜져 있을 때만 예시에 그린다', (tester) async {
      await pumpAt(tester);
      expect(
        tester.widgetList<RecordShareImage>(samples()).map((i) => i.arts),
        everyElement(isEmpty),
      );

      await pumpAt(tester, winterDecor: true);
      expect(
        tester.widgetList<RecordShareImage>(samples()).map((i) => i.arts),
        everyElement({RecordShareArt.winter}),
      );
    });

    testWidgets('고르기 칸 예시는 불꽃이 여섯(넷 모음)과 배경색 여섯이다', (tester) async {
      await pumpAt(tester);

      final example = find.bySemanticsLabel(kPaywallPickerExampleLabel);
      expect(
        find.descendant(
          of: example,
          matching: find.text(kPaywallPickerFlameLabel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: example,
          matching: find.text(kPaywallPickerPaletteLabel),
        ),
        findsOneWidget,
      );
      final flames = tester
          .widgetList<FlameMascot>(
            find.descendant(of: example, matching: find.byType(FlameMascot)),
          )
          .toList();
      expect(flames.map((f) => f.state), [
        FlameState.beforeRecord,
        FlameState.started,
        FlameState.growing,
        FlameState.reached,
        FlameState.over,
        FlameState.missedYesterday,
      ]);
      expect(flames.every((f) => f.fixedBodySize), isTrue);
      // 못 모은 둘은 밝은 원에 옅게 그린다.
      expect(flames.map((f) => f.onLightSurface), [
        false,
        false,
        false,
        false,
        true,
        true,
      ]);
      expect(
        find.descendant(of: example, matching: find.byType(Opacity)),
        findsNWidgets(2),
      );
      // 고른 테는 불꽃이 하나, 배경색 하나.
      final rings = tester
          .widgetList<Container>(
            find.descendant(of: example, matching: find.byType(Container)),
          )
          .where((c) => c.foregroundDecoration != null);
      expect(rings, hasLength(2));
      // 바탕색 원은 맛보기 여섯이다.
      final swatches = [
        for (final c in tester.widgetList<Container>(
          find.descendant(of: example, matching: find.byType(Container)),
        ))
          if (c.constraints?.maxWidth == AppSizes.sharePickerSwatch)
            (c.decoration! as BoxDecoration).color,
      ];
      expect(swatches, [
        for (final p in RecordSharePalette.samples) p.background,
      ]);
    });

    testWidgets('예시 그림은 누를 수 없고 읽기 도구에는 그림 하나로 읽힌다', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAt(tester);

      for (final label in [
        kPaywallReportExampleLabel,
        kPaywallShareSamplesLabel,
        kPaywallPickerExampleLabel,
      ]) {
        final node = tester.getSemantics(find.bySemanticsLabel(label));
        expect(node.label, label);
        expect(node.flagsCollection.isImage, isTrue, reason: label);
        expect(node.childrenCount, 0, reason: '안의 글자는 따로 읽히지 않는다');
      }
      for (final type in [
        PaywallReportFeature,
        PaywallShareFeature,
      ]) {
        expect(
          find.descendant(of: find.byType(type), matching: find.byType(InkWell)),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(type),
            matching: find.byType(GestureDetector),
          ),
          findsNothing,
        );
      }
      handle.dispose();
    });

    testWidgets('그라데이션·그림자 없이 평면이다', (tester) async {
      await pumpAt(tester, winterDecor: true);

      for (final type in [PaywallReportFeature, PaywallShareFeature]) {
        final boxes = [
          ...tester
              .widgetList<Container>(
                find.descendant(
                  of: find.byType(type),
                  matching: find.byType(Container),
                ),
              )
              .map((c) => c.decoration),
          ...tester
              .widgetList<DecoratedBox>(
                find.descendant(
                  of: find.byType(type),
                  matching: find.byType(DecoratedBox),
                ),
              )
              .map((d) => d.decoration),
        ].whereType<BoxDecoration>();
        expect(boxes, isNotEmpty);
        for (final box in boxes) {
          expect(box.gradient, isNull);
          expect(box.boxShadow, isNull);
        }
        expect(
          find.descendant(
            of: find.byType(type),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
      }
    });

    testWidgets('예시 그림 안 글자는 기기 글자 크기를 따르지 않고, 머리 글자는 따른다', (tester) async {
      Size sizeOf(String text) => tester.getSize(
        find.descendant(
          of: find.bySemanticsLabel(kPaywallReportExampleLabel),
          matching: find.text(text),
        ),
      );
      await pumpAt(tester, width: 400);
      final card = sizeOf('불꽃이 한마디');
      final subtitle = tester.getSize(_label(kPaywallReportSubtitle));

      await pumpAt(tester, width: 400, scale: 2);
      expect(sizeOf('불꽃이 한마디'), card);
      expect(
        tester.getSize(_label(kPaywallReportSubtitle)).height,
        greaterThan(subtitle.height),
      );
    });

    testWidgets('한마디 예시의 말풍선은 불꽃이 오른손에 겹치지 않는다', (tester) async {
      await pumpAt(tester);
      final bubble = find.widgetWithText(LightBubble, keepAll('단백질 장작이 모자라'));
      final mascot = find.descendant(
        of: find.ancestor(of: bubble, matching: find.byType(Row)).first,
        matching: find.byType(FlameMascot),
      );
      final box = tester.getRect(mascot);
      // 자라는 중 그림의 두 손 끝(136×120 위젯 상자에서 x 21·115).
      final leftHand = box.left + box.width * 21 / 136;
      final rightHand = box.left + box.width * 115 / 136;
      final title = find.descendant(
        of: find.bySemanticsLabel(kPaywallReportExampleLabel),
        matching: find.text('불꽃이 한마디'),
      );
      expect(leftHand, closeTo(tester.getRect(title).left, 0.5));
      expect(
        tester.getRect(bubble).left - rightHand,
        closeTo(AppSpacing.xxs, 0.5),
      );
    });

    testWidgets('기준 폭보다 좁은 화면에서는 예시 그림을 통째로 줄인다', (tester) async {
      Finder example() => find.bySemanticsLabel(kPaywallReportExampleLabel);
      Finder coach() =>
          find.descendant(of: example(), matching: find.text('불꽃이 한마디'));

      await pumpAt(tester);
      final full = tester.getRect(example());
      final fullTitle = tester.getRect(coach());
      expect(full.width, AppSizes.paywallExampleWidth);

      await pumpAt(tester, width: 320);
      final narrow = tester.getRect(example());
      expect(narrow.left, AppSpacing.screenHorizontal);
      expect(narrow.right, 320 - AppSpacing.screenHorizontal);
      // 같은 그림을 280/320 로 줄였다: 높이도 글자도 같은 비율로 준다.
      const ratio = 280 / 320;
      expect(narrow.height, closeTo(full.height * ratio, 0.5));
      expect(tester.getRect(coach()).height, closeTo(fullTitle.height * ratio, 0.5));
      // 겹친 공유 이미지 상자도 화면 여백 안으로 준다.
      final box = tester.getRect(find.byType(PaywallShareSamples));
      expect(box.left, AppSpacing.screenHorizontal);
      expect(box.right, 320 - AppSpacing.screenHorizontal);
      expect(tester.getRect(samples().at(2)).left, greaterThan(box.left));
    });

    for (final width in [320.0, 360.0, 430.0, 834.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final winter in [false, true]) {
          final decor = winter ? '겨울 꾸밈 켬' : '겨울 꾸밈 끔';
          testWidgets('$width폭·글자 $scale배·$decor 화면을 끝까지 내려도 넘치지 않는다', (
            tester,
          ) async {
            await pumpAt(
              tester,
              width: width,
              scale: scale,
              winterDecor: winter,
            );
            expect(tester.takeException(), isNull);

            await tester.ensureVisible(find.text('개인정보 처리방침'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            // 예시 그림은 화면 폭 안에 있다.
            for (final label in [
              kPaywallReportExampleLabel,
              kPaywallPickerExampleLabel,
            ]) {
              final rect = tester.getRect(find.bySemanticsLabel(label));
              expect(rect.left, greaterThanOrEqualTo(0), reason: label);
              expect(rect.right, lessThanOrEqualTo(width), reason: label);
            }
            // 머리 글자는 화면 좌우 여백을 넘지 않는다.
            for (final subtitle in [
              kPaywallReportSubtitle,
              kPaywallShareSubtitle,
            ]) {
              final rect = tester.getRect(_label(subtitle));
              expect(rect.left, AppSpacing.screenHorizontal, reason: subtitle);
              expect(
                rect.right,
                lessThanOrEqualTo(width - AppSpacing.screenHorizontal),
                reason: subtitle,
              );
            }
          });
        }
      }
    }
  });

  group('분석 이벤트', () {
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    test('from·plan 값은 보고서에 쌓이는 이름이라 바꾸지 않는다', () {
      expect(
        [for (final from in PaywallFrom.values) from.analyticsValue],
        [
          'settings',
          'summary_card',
          'share_decor',
          'notice',
          'report',
          'scan_limit',
          'login_return',
        ],
      );
      expect(SubscriptionPlan.sixMonths.analyticsValue, 'six_months');
      expect(SubscriptionPlan.monthly.analyticsValue, 'monthly');
    });

    for (final from in PaywallFrom.values) {
      testWidgets('${from.analyticsValue}: 열림·누름·구독에 연 자리가 그대로 실린다', (
        tester,
      ) async {
        final analytics = FakeAnalytics.install();
        final purchases = _FakePurchases()
          ..nextResult = _purchase(PurchaseFlowStatus.success);
        await _open(tester, purchases, from: from);
        expect(analytics.events, [
          ['paywall_opened', {'from': from.analyticsValue}],
        ]);

        await tester.tap(find.text('구독하기'));
        await tester.pumpAndSettle();
        final values = {'from': from.analyticsValue, 'plan': 'six_months'};
        expect(analytics.events.skip(1), [
          ['paywall_buy_tap', values],
          ['paywall_subscribed', values],
        ]);
      });
    }

    testWidgets('고른 상품이 plan 에 실린다', (tester) async {
      final analytics = FakeAnalytics.install();
      final purchases = _FakePurchases()
        ..nextResult = const PurchaseFlowState(
          PurchaseFlowStatus.success,
          action: PurchaseFlowAction.purchase,
          plan: SubscriptionPlan.monthly,
        );
      await _open(tester, purchases);
      await _tapPlan(tester, '1개월');
      await tester.tap(find.text('구독하기'));
      await tester.pumpAndSettle();

      expect(analytics.named('paywall_buy_tap').single['plan'], 'monthly');
      expect(analytics.named('paywall_subscribed').single['plan'], 'monthly');
    });

    testWidgets('게스트의 누름도 센다. 로그인으로 넘어갈 뿐 구독은 아니다', (tester) async {
      final analytics = FakeAnalytics.install();
      await _open(
        tester,
        _FakePurchases(),
        guest: true,
        login: (_) async => GuestUpgradeResult.canceled,
      );
      await tester.tap(find.text('로그인하고 구독하기'));
      await tester.pumpAndSettle();

      expect(analytics.named('paywall_buy_tap'), hasLength(1));
      expect(analytics.named('paywall_subscribed'), isEmpty);
    });

    // 구독 중에 상품을 바꾸다 예약이 아니라 새 거래로 끝나도 새 구독이 아니다.
    for (final status in [
      PurchaseFlowStatus.changed,
      PurchaseFlowStatus.changeScheduled,
      PurchaseFlowStatus.success,
    ]) {
      testWidgets('구독 중이면 열림도, 상품 바꾸기(${status.name})도 보내지 않는다', (
        tester,
      ) async {
        FirestoreService.debugReset(
          subscriptionDoc: {'productId': kProSixMonthsProductId},
        );
        final analytics = FakeAnalytics.install();
        final purchases = _FakePurchases()
          ..nextResult = PurchaseFlowState(
            status,
            action: PurchaseFlowAction.purchase,
            plan: SubscriptionPlan.monthly,
          );
        await _open(tester, purchases, isSubscribed: () => true);
        await _tapPlan(tester, '1개월');
        await tester.tap(find.text('1개월 구독으로 바꾸기'));
        await tester.pumpAndSettle();

        expect(purchases.buys, [SubscriptionPlan.monthly]);
        expect(analytics.events, isEmpty);
      });
    }

    testWidgets('구매 복원은 누름도 구독도 아니다', (tester) async {
      final analytics = FakeAnalytics.install();
      final purchases = _FakePurchases()
        ..nextResult = _restore(PurchaseFlowStatus.success);
      final host = await _open(tester, purchases);
      await tester.tap(find.text(kPaywallRestoreLabel));
      await tester.pumpAndSettle();

      expect(host.result, isTrue);
      expect(analytics.events.map((e) => e.first), ['paywall_opened']);
    });

    for (final (name, result, count) in [
      ('구매', _purchase(PurchaseFlowStatus.success), 1),
      ('복원', _restore(PurchaseFlowStatus.success), 0),
    ]) {
      testWidgets('열기 전에 시작된 $name 처리가 끝나면 구독을 $count번 센다', (tester) async {
        final analytics = FakeAnalytics.install();
        final purchases = _FakePurchases();
        purchases.flow.value = _purchase(PurchaseFlowStatus.processing);
        final host = await _open(tester, purchases);
        purchases.flow.value = result;
        await tester.pumpAndSettle();

        expect(host.result, isTrue);
        expect(analytics.named('paywall_buy_tap'), isEmpty);
        expect(analytics.named('paywall_subscribed'), hasLength(count));
      });
    }

    for (final (name, result) in [
      ('자동 복원', _restore(PurchaseFlowStatus.success)),
      ('바로 변경', _purchase(PurchaseFlowStatus.changed)),
      ('변경 예약', _purchase(PurchaseFlowStatus.changeScheduled)),
      ('취소', _purchase(PurchaseFlowStatus.cancelled)),
      ('승인 대기', _purchase(PurchaseFlowStatus.awaitingApproval)),
      ('다른 계정', _purchase(PurchaseFlowStatus.otherAccount)),
      (
        '실패',
        _purchase(
          PurchaseFlowStatus.failed,
          failure: SubscriptionFailure.storeError,
        ),
      ),
    ]) {
      testWidgets('구독하기가 $name(으)로 끝나면 누름만 세고 구독은 세지 않는다', (tester) async {
        final analytics = FakeAnalytics.install();
        await _open(tester, _FakePurchases()..nextResult = result);
        await tester.tap(find.text('구독하기'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();

        expect(analytics.named('paywall_buy_tap'), hasLength(1));
        expect(analytics.named('paywall_subscribed'), isEmpty);
      });
    }
  });

  group('진입 도우미', () {
    testWidgets('구독을 열 수 없는 기기면 시트에 구독하기를 넘기지 않는다', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox();
            },
          ),
        ),
      );
      debugPaywallAvailableOverride = false;
      expect(paywallAvailable(), isFalse);
      expect(paywallFromSheet(ctx), isNull);
      debugPaywallAvailableOverride = true;
      expect(paywallAvailable(), isTrue);
      expect(paywallFromSheet(ctx), isNotNull);
    });

    testWidgets('시트의 구독하기는 시트를 닫고 페이월을 연다', (tester) async {
      final analytics = FakeAnalytics.install();
      debugPaywallAvailableOverride = true;
      _usePhoneView(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (sheetContext) => TextButton(
                      onPressed: () => paywallFromSheet(context)!(sheetContext),
                      child: const Text('시트 구독하기'),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('시트 구독하기'));
      await tester.pumpAndSettle();
      expect(find.text('시트 구독하기'), findsNothing);
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(analytics.named('paywall_opened'), [
        {'from': 'scan_limit'},
      ]);
    });
  });
}
