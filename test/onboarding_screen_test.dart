import 'dart:async';

import 'package:cal_cal_app/onboarding_calc_flame.dart';
import 'package:cal_cal_app/onboarding_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 온보딩 신체 정보 "다음"·목표 점검 "완료" 버튼과 목표 점검 화면(2026-12-16).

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

  testWidgets('목표 점검: 칼로리 숫자를 크게, 탄수화물 카드에 돋보기 불꽃이, "완료"는 밤색', (tester) async {
    _useNarrowView(tester);
    final saving = Completer<void>();
    await _pumpBodyStep(tester, onFinished: (_) => saving.future);
    await _fillBody(tester);
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    expect(find.text('일일 목표 칼로리'), findsOneWidget);
    final kcal = tester.widget<Text>(
      find.descendant(
        of: find.byType(Row),
        matching: find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^\d+$').hasMatch(w.data ?? ''),
        ),
      ),
    );
    expect(kcal.style!.fontSize, AppFontSize.hero);

    // 돋보기 불꽃이는 탄수화물 카드 윗선 오른쪽 끝에 통째로 선다. 이 화면의
    // 불꽃이는 이것 하나다.
    final overlay = find.ancestor(
      of: find.text('탄수화물'),
      matching: find.byType(TopEdgeOverlay),
    );
    expect(overlay, findsOneWidget);
    expect(
      find.descendant(of: overlay, matching: find.byType(FlameMagnifier)),
      findsOneWidget,
    );
    expect(find.byType(FlameMagnifier), findsOneWidget);
    expect(find.byType(FlamePeek), findsNothing);
    expect(find.byType(FlameMascot), findsNothing);
    final magnifier = tester.widget<FlameMagnifier>(
      find.byType(FlameMagnifier),
    );
    expect(magnifier.onLightSurface, isTrue);
    expect(magnifier.height, AppSizes.reviewMagnifierHeight);
    final card = tester.getRect(
      find
          .ancestor(of: find.text('탄수화물'), matching: find.byType(Container))
          .first,
    );
    final flame = tester.getRect(find.byType(FlameMagnifier));
    expect(flame.bottom, moreOrLessEquals(card.top));
    expect(flame.center.dx, greaterThan(card.center.dx));

    expect(_button(tester, '완료').style, same(AppButtonStyles.primaryCtaNight));

    // 저장을 기다리는 동안 글자·색을 그대로 두고 스피너를 두지 않는다.
    await tester.tap(find.text('완료'));
    await tester.pump();
    final busy = _button(tester, '완료');
    expect(busy.onPressed, isNull);
    expect(busy.style, same(AppButtonStyles.primaryCtaNightBusy));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    saving.complete();
  });

  group('목표 계산 연출', () {
    final calc = find.text(keepAll(OnboardingCalcFlame.message));

    testWidgets('신체 정보 "다음": 1초 동안 계산 연출, 그동안 다시 눌러도 그대로', (
      tester,
    ) async {
      _useNarrowView(tester);
      await _pumpBodyStep(tester);
      await _fillBody(tester);
      await tester.tap(find.text('다음'));
      await tester.pump();
      // 연출 시간표는 연출이 처음 그려진 다음 프레임부터 잰다.
      await tester.pump();

      expect(calc, findsOneWidget);
      expect(find.byType(FlameMagnifier), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('일일 목표 칼로리'), findsNothing);
      // 누름은 막고 켜진 모양 그대로다.
      final busy = _button(tester, '다음');
      expect(busy.onPressed, isNull);
      expect(busy.style, same(AppButtonStyles.primaryCtaBusy));
      final back = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.arrow_back_ios_new_rounded),
      );
      expect(back.onPressed, isNull);

      const frame = Duration(milliseconds: 16);
      await tester.pump(AppMotion.goalCalc - frame);
      expect(calc, findsOneWidget);
      await tester.pump(frame * 2);
      await tester.pump();
      expect(calc, findsNothing);
      expect(find.text('일일 목표 칼로리'), findsOneWidget);
      expect(find.text('설정 4 / 4'), findsOneWidget);
    });

    testWidgets('고친 것 없이 돌아오면 건너뛰고, 고치면 다시 보인다', (tester) async {
      _useNarrowView(tester);
      await _pumpBodyStep(tester);
      await _fillBody(tester);
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();
      expect(find.text('일일 목표 칼로리'), findsOneWidget);

      // 뒤로 갔다가 그대로 '다음': 연출 없이 넘어간다.
      await tester.tap(find.byTooltip('이전'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('다음'));
      await tester.pump();
      expect(calc, findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('일일 목표 칼로리'), findsOneWidget);

      // 체중을 고치면 다시 보인다.
      await tester.tap(find.byTooltip('이전'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('현재 체중'), '72');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('다음'));
      await tester.pump();
      expect(calc, findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('일일 목표 칼로리'), findsOneWidget);
    });

    testWidgets('키보드가 열린 채 누르면 키보드가 내려간 뒤에 연출을 띄운다', (
      tester,
    ) async {
      _useNarrowView(tester);
      await _pumpBodyStep(tester);
      await _fillBody(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      await tester.tap(find.text('다음'));
      await tester.pump();

      // 키보드가 아직 있으면 덮지 않되, 버튼은 처리 중이고 입력칸은 눌리지 않는다.
      expect(calc, findsNothing);
      expect(_button(tester, '다음').style, same(AppButtonStyles.primaryCtaBusy));
      expect(
        tester
            .widgetList<AbsorbPointer>(find.byType(AbsorbPointer))
            .any((a) => a.absorbing),
        isTrue,
      );
      await tester.pump(AppMotion.goalCalc * 2);
      expect(find.text('일일 목표 칼로리'), findsNothing);

      // 키보드가 다 내려가면 그때부터 1초.
      tester.view.resetViewInsets();
      await tester.pump();
      await tester.pump();
      expect(calc, findsOneWidget);
      const frame = Duration(milliseconds: 16);
      await tester.pump(AppMotion.goalCalc - frame);
      expect(calc, findsOneWidget);
      await tester.pump(frame * 2);
      await tester.pump();
      expect(find.text('일일 목표 칼로리'), findsOneWidget);
    });

    testWidgets('동작 줄이기: 흔들지 않고 문구만 1초 보인 뒤 넘어간다', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      _useNarrowView(tester);
      await _pumpBodyStep(tester);
      await _fillBody(tester);
      await tester.tap(find.text('다음'));
      await tester.pump();
      await tester.pump();
      expect(calc, findsOneWidget);
      const frame = Duration(milliseconds: 16);
      await tester.pump(AppMotion.goalCalc ~/ 4);
      final sway = tester
          .widget<Transform>(find.byKey(OnboardingCalcFlame.swayKey))
          .transform;
      expect(sway.entry(1, 0), 0);
      await tester.pump(AppMotion.goalCalc - AppMotion.goalCalc ~/ 4 - frame);
      expect(calc, findsOneWidget);
      await tester.pump(frame * 2);
      await tester.pump();
      expect(calc, findsNothing);
      expect(find.text('일일 목표 칼로리'), findsOneWidget);
    });
  });
}
