import 'package:cal_cal_app/onboarding_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 온보딩 신체 정보 "다음" 버튼(2026-12-16).

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(AppTextField, label),
  matching: find.byType(TextField),
);

FilledButton _button(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

Future<void> _pumpBodyStep(
  WidgetTester tester, {
  Future<void> Function(OnboardingResult)? onFinished,
}) async {
  await tester.pumpWidget(_app(OnboardingScreen(onFinished: onFinished)));
  await tester.tap(find.text('다이어트'));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
  await tester.tap(find.text('보통'));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

Future<void> _fillBody(WidgetTester tester) async {
  await tester.tap(find.text('여성'));
  await tester.enterText(_field('나이'), '30');
  await tester.enterText(_field('키'), '165');
  await tester.enterText(_field('현재 체중'), '70');
  await tester.enterText(_field('목표 체중'), '60');
  // 포커스가 남으면 키보드 완료 바가 하단 버튼을 덮는다.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  tearDown(AppToaster.dismissCurrent);

  testWidgets('신체 정보: 안내 문구가 없고, "다음"은 다 입력하기 전까지 흰 면으로 꺼져 있다', (tester) async {
    _useNarrowView(tester);
    await _pumpBodyStep(tester);

    expect(find.textContaining('다음에서 목표를 확인'), findsNothing);

    var next = _button(tester, '다음');
    expect(next.onPressed, isNull);
    expect(next.style, same(AppButtonStyles.primaryCtaQuietDisabled));
    const off = {WidgetState.disabled};
    expect(next.style!.backgroundColor!.resolve(off), AppColors.bgSurface);
    expect(next.style!.foregroundColor!.resolve(off), AppColors.textMuted);

    await _fillBody(tester);
    next = _button(tester, '다음');
    expect(next.onPressed, isNotNull);
    expect(
      next.style!.backgroundColor!.resolve(<WidgetState>{}),
      AppColors.brandPrimary,
    );
  });
}
