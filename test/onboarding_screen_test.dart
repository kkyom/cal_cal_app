import 'dart:async';
import 'dart:io';

import 'package:cal_cal_app/onboarding_calc_flame.dart';
import 'package:cal_cal_app/onboarding_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      AppColors.flameNight,
    );
  });

  testWidgets('신체 정보: 만 14세 미만이면 나이 칸에 알리고 "다음"이 꺼져 있다', (tester) async {
    final tooYoung = keepAll('만 14세부터 이용할 수 있어요');
    _useNarrowView(tester);
    await _pumpBodyStep(tester);
    await _fillBody(tester);

    await tester.enterText(_field('나이'), '13');
    await tester.pumpAndSettle();
    expect(find.text(tooYoung), findsOneWidget);
    expect(_button(tester, '다음').onPressed, isNull);

    await tester.enterText(_field('나이'), '14');
    await tester.pumpAndSettle();
    expect(find.text(tooYoung), findsNothing);
    expect(_button(tester, '다음').onPressed, isNotNull);
  });

  testWidgets('신체 정보: 나이 한 자리는 치는 동안 알리지 않고, 칸을 벗어나면 알린다', (tester) async {
    final tooYoung = keepAll('만 14세부터 이용할 수 있어요');
    _useNarrowView(tester);
    await _pumpBodyStep(tester);
    await _fillBody(tester);

    await tester.enterText(_field('나이'), '3');
    await tester.pumpAndSettle();
    expect(find.text(tooYoung), findsNothing);
    expect(_button(tester, '다음').onPressed, isNull);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text(tooYoung), findsOneWidget);

    await tester.enterText(_field('나이'), '0');
    await tester.pumpAndSettle();
    expect(find.text(keepAll('올바른 나이를 다시 입력해주세요')), findsOneWidget);
    expect(find.text(tooYoung), findsNothing);
  });

  testWidgets('목표 점검: 칼로리 숫자를 크게, 탄수화물 카드에 빼꼼 불꽃이, "완료"는 밤색', (tester) async {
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
          (w) => w is Text && RegExp(r"^\d{1,3}(,\d{3})*$").hasMatch(w.data ?? ''),
        ),
      ),
    );
    expect(kcal.style!.fontSize, AppFontSize.hero);

    // 빼꼼 불꽃이는 탄수화물 카드 윗선 오른쪽 끝에 하나만 걸린다.
    final overlay = find.ancestor(
      of: find.text('탄수화물'),
      matching: find.byType(TopEdgeOverlay),
    );
    expect(overlay, findsOneWidget);
    expect(
      find.descendant(of: overlay, matching: find.byType(FlamePeek)),
      findsOneWidget,
    );
    expect(find.byType(FlamePeek), findsOneWidget);
    final card = tester.getRect(
      find
          .ancestor(of: find.text('탄수화물'), matching: find.byType(Container))
          .first,
    );
    final peek = tester.getRect(find.byType(FlamePeek));
    expect(peek.bottom, moreOrLessEquals(card.top));
    expect(peek.center.dx, greaterThan(card.center.dx));

    expect(_button(tester, '완료').style, same(AppButtonStyles.primaryCta));

    // 저장을 기다리는 동안 글자·색을 그대로 두고 스피너를 두지 않는다.
    await tester.tap(find.text('완료'));
    await tester.pump();
    final busy = _button(tester, '완료');
    expect(busy.onPressed, isNull);
    expect(busy.style, same(AppButtonStyles.primaryCtaBusy));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    saving.complete();
  });

  testWidgets('목표 점검: 목표일은 목표 수정과 같은 한 줄 칸이고, 누르면 날짜 창이 열린다', (tester) async {
    _useNarrowView(tester);
    await _pumpBodyStep(tester);
    await _fillBody(tester);
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    final field = find.byType(AppInlinePickerField);
    expect(field, findsOneWidget);
    final picker = tester.widget<AppInlinePickerField>(field);
    expect(picker.label, '목표일');
    // 날짜(2027.03.01)는 오른쪽 값, 남은 날 수(70일 뒤)는 이름 옆 작은 글자.
    expect(picker.value, matches(RegExp(r'^\d{4}\.\d{2}\.\d{2}$')));
    expect(picker.meta, matches(RegExp(r'^\d+일 뒤$')));
    expect(tester.getSize(field).height, AppSizes.inputHeight);
    expect(find.text('기간 변경'), findsNothing);
    expect(find.textContaining('소요'), findsNothing);

    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.text('목표일 바꾸기'), findsOneWidget);
  });

  // 시스템 글꼴이 있으면 그것으로 잰다. 없으면(리눅스 CI 등) 건너뛴다.
  final korean = [
    '/System/Library/Fonts/AppleSDGothicNeo.ttc',
    '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
  ].map(File.new).where((f) => f.existsSync()).firstOrNull;
  testWidgets(
    '목표 점검: 아이폰 17 Pro에서 탄단지 비율 카드까지 "완료" 위에 다 보인다(한글 글꼴)',
    skip: korean == null,
    (tester) async {
      // 402×874, 위 안전 영역 62, 아래 34.
      const ratio = 3.0;
      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = const Size(402, 874) * ratio;
      tester.view.padding = const FakeViewPadding(
        top: 62 * ratio,
        bottom: 34 * ratio,
      );
      addTearDown(tester.view.reset);
      final loader = FontLoader(
        'KoreanTest',
      )..addFont(Future.value(ByteData.sublistView(korean!.readAsBytesSync())));
      await loader.load();

      final theme = AppTheme.light();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'KoreanTest'),
          ),
          builder: (context, child) => DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'KoreanTest'),
            child: child!,
          ),
          home: const OnboardingScreen(),
        ),
      );
      await tester.tap(find.text('다이어트'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('보통'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      await _fillBody(tester);
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();

      // 단백질 상한에 걸려 설명이 두 줄인, 카드가 가장 높은 경우다.
      const capped = '단백질은 체중 1kg당 2.2g을 넘지 않도록';
      final note = find.byWidgetPredicate(
        (w) => w is Text && keepAllPlain(w.data ?? '').startsWith(capped),
      );
      expect(note, findsOneWidget);
      final card = tester.getRect(
        find.ancestor(of: note, matching: find.byType(Container)).first,
      );
      final done = tester.getRect(find.widgetWithText(FilledButton, '완료'));
      expect(card.bottom, lessThanOrEqualTo(done.top));
    },
  );

  group('목표 계산 연출', () {
    final calc = find.text(keepAll(OnboardingCalcFlame.message));

    testWidgets('신체 정보 "다음": 1.5초 동안 계산 연출, 그동안 다시 눌러도 그대로', (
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

      // 키보드가 다 내려가면 그때부터 1.5초.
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

    testWidgets('동작 줄이기: 흔들지 않고 문구만 1.5초 보인 뒤 넘어간다', (tester) async {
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
