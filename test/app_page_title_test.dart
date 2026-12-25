import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 탭 제목 줄: 제목은 오른쪽 동작이 있어도 화면 가운데이고, 탭 위로 연 화면의
/// AppBar 제목과 같은 높이에 온다.

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  double width = 393,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

/// 탭 화면처럼 본문 첫 줄에 놓는다.
Widget _tab({Widget? trailing}) => Scaffold(
  body: ListView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenHorizontal,
      AppSpacing.xxs,
      AppSpacing.screenHorizontal,
      0,
    ),
    children: [AppPageTitle('마이 식단', trailing: trailing)],
  ),
);

/// 마이 식단 '추가'와 같은 크기의 글자 버튼.
Widget _addButton() => TextButton.icon(
  onPressed: () {},
  style: TextButton.styleFrom(
    minimumSize: const Size.square(AppSizes.minTouch),
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    textStyle: AppTextStyles.small,
  ),
  icon: const Icon(LucideIcons.plus, size: AppSizes.iconSm),
  label: const Text('추가'),
);

void main() {
  final title = find.text('마이 식단');
  final button = find.byWidgetPredicate((w) => w is TextButton);

  testWidgets('제목은 오른쪽 동작이 있든 없든 화면 가운데다', (tester) async {
    await _pump(tester, _tab());
    final alone = tester.getRect(title);
    expect(alone.center.dx, closeTo(393 / 2, 0.5));
    expect(tester.getSize(find.byType(AppPageTitle)).height, AppSizes.minTouch);

    await _pump(tester, _tab(trailing: _addButton()));
    expect(tester.getRect(title), alone);
    // 동작의 오른쪽 끝은 본문 여백에 맞는다.
    expect(
      tester.getRect(button).right,
      closeTo(393 - AppSpacing.screenHorizontal, 0.5),
    );
  });

  testWidgets('탭 위로 연 화면의 AppBar 제목과 같은 높이에 온다', (tester) async {
    await _pump(tester, _tab());
    final tabTitle = tester.getCenter(title);
    await _pump(
      tester,
      Scaffold(
        appBar: AppBar(centerTitle: true, title: const Text('마이 식단')),
      ),
    );
    final barTitle = tester.getCenter(title);
    expect(tabTitle.dx, closeTo(barTitle.dx, 0.5));
    expect(tabTitle.dy, closeTo(barTitle.dy, 0.5));
  });

  testWidgets('320폭·글자 상한 배율에서 제목과 동작이 겹치지 않는다', (tester) async {
    await _pump(
      tester,
      _tab(trailing: _addButton()),
      width: 320,
      textScale: kMaxTextScaleFactor,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(title).right,
      lessThanOrEqualTo(tester.getRect(button).left),
    );
  });
}
