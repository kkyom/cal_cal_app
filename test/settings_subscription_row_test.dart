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

import 'fake_analytics.dart';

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
    expect(_text('구독하기'), findsNothing);
    expect(_text('알림'), findsOneWidget);
  });

  testWidgets('무료: 알림 카드 아래에 혜택 요약 줄이 있고 누르면 구독 화면을 연다', (tester) async {
    final analytics = FakeAnalytics.install();
    debugPaywallAvailableOverride = true;
    await _pumpSettings(tester);

    expect(_text('구독하기'), findsOneWidget);
    expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsOneWidget);
    expect(_text('구독 중'), findsNothing);
    // 알림 카드 바로 아래 단독 카드다.
    final notification = tester.getRect(
      find.ancestor(of: _text('알림'), matching: find.byType(SettingsGroup)),
    );
    final subscription = tester.getRect(
      find.ancestor(of: _text('구독하기'), matching: find.byType(SettingsGroup)),
    );
    expect(
      subscription.top,
      moreOrLessEquals(notification.bottom + AppSpacing.sm),
    );

    await tester.tap(_text('구독하기'));
    await tester.pumpAndSettle();
    expect(find.byType(PaywallScreen), findsOneWidget);
    expect(analytics.named('paywall_opened'), [
      {'from': 'settings'},
    ]);
    expect(find.text('로그인하고 구독하기'), findsOneWidget);
  });

  testWidgets('구독 중: 이름은 "내 구독"으로 바뀌고 혜택 요약 옆 오른쪽에 "구독 중"을 더한다', (tester) async {
    debugPaywallAvailableOverride = true;
    debugProOverride.value = true;
    // 상품을 알든 모르든(손으로 켠 문서 등) 같은 글자다. 기간·날짜는 적지 않는다.
    for (final productId in [kProSixMonthsProductId, kProMonthlyProductId, null]) {
      if (productId == null) {
        FirestoreService.debugReset();
      } else {
        FirestoreService.debugReset(subscriptionDoc: {'productId': productId});
      }
      await _pumpSettings(tester);
      expect(_text('내 구독'), findsOneWidget, reason: '$productId');
      expect(_text('구독하기'), findsNothing, reason: '$productId');
      expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsOneWidget);
      expect(find.text('구독 중'), findsOneWidget, reason: '$productId');
      expect(find.textContaining('개월 구독 중'), findsNothing);
      // 값은 줄 오른쪽에 붙는다.
      expect(
        tester.getRect(find.text('구독 중')).left,
        greaterThan(tester.getRect(_text('내 구독')).right),
      );
    }
  });

  testWidgets('구독 중: 누르면 App Store 로 보내지 않고 구독 화면에서 혜택을 다시 보인다', (
    tester,
  ) async {
    debugPaywallAvailableOverride = true;
    debugProOverride.value = true;
    FirestoreService.debugReset(
      subscriptionDoc: {'productId': kProSixMonthsProductId},
    );
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _pumpSettings(tester);

    await tester.tap(_text('내 구독'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.byType(PaywallScreen), findsOneWidget);
    expect(find.text(kPaywallSubscribedLabel), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('구독 상태 디버그 스위치를 켜고 끄면 줄이 바로 바뀐다', (tester) async {
    debugPaywallAvailableOverride = true;
    await _pumpSettings(tester);
    expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsOneWidget);
    expect(find.text('구독 중'), findsNothing);
    debugProOverride.value = true;
    await tester.pump();
    expect(find.text('구독 중'), findsOneWidget);
    expect(_text('사진 무제한 · 리포트 · 꾸미기'), findsOneWidget);
  });
}
