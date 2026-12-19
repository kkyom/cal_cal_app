import 'dart:math' as math;

import 'package:cal_cal_app/onboarding_calc_flame.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 온보딩 목표 계산 연출: 돋보기 불꽃이 흔들기 + 문구 한 줄, 1.5초 뒤 끝남.

/// 끝나는 때를 볼 때 두는 여유(한 프레임).
const Duration _frame = Duration(milliseconds: 16);

Future<int Function()> _pump(WidgetTester tester) async {
  var done = 0;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Center(child: OnboardingCalcFlame(onDone: () => done++)),
      ),
    ),
  );
  // 시간표는 처음 그린 다음 프레임부터 잰다.
  await tester.pump();
  return () => done;
}

/// 흔들리는 불꽃이가 지금 기운 각도(도). 오른쪽으로 돌면 양수.
double _swayDegrees(WidgetTester tester) {
  final m = tester
      .widget<Transform>(find.byKey(OnboardingCalcFlame.swayKey))
      .transform;
  return math.atan2(m.entry(1, 0), m.entry(0, 0)) * 180 / math.pi;
}

void main() {
  testWidgets('돋보기 불꽃이(밝은 바탕)와 문구 한 줄, 스피너 없음', (tester) async {
    await _pump(tester);
    final flame = tester.widget<FlameMagnifier>(find.byType(FlameMagnifier));
    expect(flame.height, AppSizes.goalCalcMascotHeight);
    expect(flame.onLightSurface, isTrue);
    expect(find.text(keepAll(OnboardingCalcFlame.message)), findsOneWidget);
    expect(find.byType(ProgressIndicator), findsNothing);
  });

  testWidgets('몸통 바닥 가운데를 축으로 ±7°를 1초에 한 번 왕복하고 똑바로 선 채 끝난다', (tester) async {
    await _pump(tester);
    expect(_swayDegrees(tester), closeTo(0, 0.01));
    final sway = tester.widget<Transform>(
      find.byKey(OnboardingCalcFlame.swayKey),
    );
    expect(sway.alignment, FlameMagnifier.bodyBottomAlignment);

    final quarter = AppMotion.goalCalcSway ~/ 4;
    await tester.pump(quarter);
    expect(_swayDegrees(tester), closeTo(AppMotion.scanSwayDegrees, 0.01));
    await tester.pump(quarter * 2);
    expect(_swayDegrees(tester), closeTo(-AppMotion.scanSwayDegrees, 0.01));
    await tester.pump(AppMotion.goalCalc - quarter * 3);
    expect(_swayDegrees(tester), closeTo(0, 0.01));
  });

  testWidgets('1.5초가 지나면 onDone을 한 번 부른다', (tester) async {
    final done = await _pump(tester);
    await tester.pump(AppMotion.goalCalc - _frame);
    expect(done(), 0);
    await tester.pump(_frame * 2);
    expect(done(), 1);
    await tester.pump(AppMotion.goalCalc);
    expect(done(), 1);
  });

  testWidgets('동작 줄이기면 흔들지 않고, 문구는 같은 1.5초 동안 보인다', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final done = await _pump(tester);
    final quarter = AppMotion.goalCalcSway ~/ 4;
    for (var i = 0; i < 3; i++) {
      await tester.pump(quarter);
      expect(_swayDegrees(tester), 0);
    }
    expect(done(), 0);
    await tester.pump(AppMotion.goalCalc - quarter * 3 + _frame);
    expect(done(), 1);
  });

  testWidgets('문구는 읽기 도구가 읽고 불꽃이는 읽지 않는다', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel(OnboardingCalcFlame.message)),
      matchesSemantics(label: OnboardingCalcFlame.message, isLiveRegion: true),
    );
    expect(
      find.descendant(
        of: find.byType(FlameMagnifier),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });
}
