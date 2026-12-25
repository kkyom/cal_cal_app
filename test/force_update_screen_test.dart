import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/force_update_gate.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 강제 업데이트 화면 맨 위 그림(Figma 27절 '불꽃이 가' 383:67)을 본다.

Widget _screen() => MaterialApp(
  theme: AppTheme.light(),
  home: const ForceUpdateScreen(
    info: ForceUpdateInfo(storeUrl: '', message: ''),
  ),
);

/// 그림 자리(폭 [AppSizes.forceUpdateArtWidth]인 상자). 아래끝이 바닥선이다.
final _art = find.byWidgetPredicate(
  (w) => w is SizedBox && w.width == AppSizes.forceUpdateArtWidth,
);

void main() {
  test('불꽃이 바닥은 몸통 아래끝, 기록 전은 베개 아래끝이다', () {
    expect(FlameMascot.floorY(FlameState.growing, 120), 116);
    expect(FlameMascot.floorY(FlameState.reached, 60), 58);
    expect(FlameMascot.floorY(FlameState.beforeRecord, 120), 119.4);
  });

  testWidgets('폰 둘레 불꽃이는 졸린·자라는·완성한 셋이고 크기 고정·밝은 바탕 그림이다', (tester) async {
    await tester.pumpWidget(_screen());

    final mascots = tester
        .widgetList<FlameMascot>(find.byType(FlameMascot))
        .toList();
    expect(mascots.map((m) => m.state), [
      FlameState.beforeRecord,
      FlameState.growing,
      FlameState.reached,
    ]);
    for (final m in mascots) {
      expect(m.fixedBodySize, isTrue, reason: '${m.state}');
      expect(m.onLightSurface, isTrue, reason: '${m.state}');
    }
  });

  testWidgets('불꽃이 셋(졸린 불꽃이는 베개)과 폰 그림이 같은 바닥에 서고 폰은 가운데다', (tester) async {
    await tester.pumpWidget(_screen());

    final art = tester.getRect(_art);
    final icon = tester.getRect(find.byIcon(Icons.system_update_rounded));
    // system_update_rounded 글리프는 24 칸에서 아래끝이 23 이다.
    expect(
      icon.top + AppSizes.forceUpdateIcon * 23 / 24,
      moreOrLessEquals(art.bottom),
    );
    for (final m in tester.widgetList<FlameMascot>(find.byType(FlameMascot))) {
      final box = tester.getRect(find.byWidget(m));
      expect(
        box.top + FlameMascot.floorY(m.state, m.height),
        moreOrLessEquals(art.bottom),
        reason: '${m.state}',
      );
    }
    expect(icon.center.dx, moreOrLessEquals(art.center.dx));
    expect(
      art.center.dx,
      moreOrLessEquals(
        tester.view.physicalSize.width / 2 / tester.view.devicePixelRatio,
      ),
    );
  });

  testWidgets('작은 폰(320 폭)에서도 넘치지 않고 불꽃이가 화면 안에 든다', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_screen());
    expect(tester.takeException(), isNull);
    for (final m in tester.widgetList<FlameMascot>(find.byType(FlameMascot))) {
      final box = tester.getRect(find.byWidget(m));
      expect(box.left, greaterThanOrEqualTo(0), reason: '${m.state}');
      expect(box.right, lessThanOrEqualTo(320), reason: '${m.state}');
    }
  });
}
