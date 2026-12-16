import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/pro_access.dart';
import 'package:cal_cal_app/settings_screen.dart';
import 'package:cal_cal_app/subscription_service.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 설정의 구독 줄(Figma 33절 나·다). 테스트에는 Firebase 가 없어 게스트로 띄운다
/// (로그인 계정 카드는 Firebase 사용자를 읽는다). 게스트도 같은 줄이다.

/// 설정 줄 글자는 낱말 가운데서 줄을 바꾸지 않게 바꿔 둔 글자다.
Finder _text(String text) => find.text(keepAll(text));

void _usePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _pumpSettings(WidgetTester tester) async {
  _usePhoneView(tester);
  await tester.pumpWidget(
    // 상태를 새로 만들어 바꿔 끼운 구독 문서를 다시 읽게 한다.
    MaterialApp(
      theme: AppTheme.light(),
      home: SettingsScreen(key: UniqueKey()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    AuthService.debugIsGuest = true;
    FirestoreService.debugReset();
  });

  tearDown(() {
    AuthService.debugIsGuest = null;
    debugPaywallAvailableOverride = null;
    debugProOverride.value = false;
    FirestoreService.debugReset();
  });

  testWidgets('구독을 열 수 없는 기기(Android)에는 구독 줄이 없다', (tester) async {
    debugPaywallAvailableOverride = false;
    await _pumpSettings(tester);
    expect(_text('먹든말든 구독'), findsNothing);
    expect(_text('알림'), findsOneWidget);
  });

  testWidgets('무료: 알림 카드 아래에 혜택 요약 줄이 있고 누르면 구독 화면을 연다', (tester) async {
    debugPaywallAvailableOverride = true;
    await _pumpSettings(tester);

    expect(_text('먹든말든 구독'), findsOneWidget);
    expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsOneWidget);
    // 알림 카드 바로 아래 단독 카드다.
    final notification = tester.getRect(
      find.ancestor(of: _text('알림'), matching: find.byType(SettingsGroup)),
    );
    final subscription = tester.getRect(
      find.ancestor(of: _text('먹든말든 구독'), matching: find.byType(SettingsGroup)),
    );
    expect(
      subscription.top,
      moreOrLessEquals(notification.bottom + AppSpacing.sm),
    );

    await tester.tap(_text('먹든말든 구독'));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallScreen), findsOneWidget);
  });

  testWidgets('구독 중: 상품 기간을 보이고 날짜는 적지 않는다', (tester) async {
    debugPaywallAvailableOverride = true;
    debugProOverride.value = true;
    final cases = {
      kProSixMonthsProductId: '6개월 구독 중',
      kProMonthlyProductId: '1개월 구독 중',
    };
    for (final MapEntry(key: productId, value: label) in cases.entries) {
      FirestoreService.debugReset(subscriptionDoc: {'productId': productId});
      await _pumpSettings(tester);
      expect(_text('먹든말든 구독'), findsOneWidget, reason: productId);
      expect(_text(label), findsOneWidget, reason: productId);
      expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsNothing);
    }
    // 상품을 모르는 구독(손으로 켠 문서 등)은 기간 없이 적는다.
    FirestoreService.debugReset();
    await _pumpSettings(tester);
    expect(_text('구독 중'), findsOneWidget);
  });

  testWidgets('구독 중: 누르면 구독 화면 대신 App Store 구독 관리를 열고, 못 열면 경로를 알린다', (
    tester,
  ) async {
    debugPaywallAvailableOverride = true;
    debugProOverride.value = true;
    FirestoreService.debugReset(
      subscriptionDoc: {'productId': kProSixMonthsProductId},
    );
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    var result = true;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'launch') return null;
      opened.add((call.arguments as Map)['url'] as String);
      return result;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _pumpSettings(tester);

    await tester.tap(_text('6개월 구독 중'));
    await tester.pumpAndSettle();
    expect(opened, [kManageSubscriptionsUrl]);
    expect(find.byType(PaywallScreen), findsNothing);
    expect(find.byType(AppToastBar), findsNothing);

    result = false;
    await tester.tap(_text('6개월 구독 중'));
    await tester.pump();
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(AppToastBar),
        matching: find.text('iPhone 설정 > 내 이름 > 구독에서 관리할 수 있어요'),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('구독 상태 디버그 스위치를 켜고 끄면 줄이 바로 바뀐다', (tester) async {
    debugPaywallAvailableOverride = true;
    await _pumpSettings(tester);
    expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsOneWidget);
    debugProOverride.value = true;
    await tester.pump();
    expect(_text('구독 중'), findsOneWidget);
  });
}
