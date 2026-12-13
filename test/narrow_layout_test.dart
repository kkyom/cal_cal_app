import 'package:cal_cal_app/app_date_picker.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 360폭(가장 좁은 안드로이드 폭)으로 화면 크기를 맞춘다.
void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('날짜 선택 대화창이 360폭에서 넘치지 않고 버튼이 44 이상이다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showAppDatePicker(
                  context: context,
                  initialDate: DateTime(2026, 12, 11),
                  firstDate: DateTime(2024),
                  lastDate: DateTime(2027, 12, 31),
                  helpText: '날짜 선택',
                  helpSubtitle: '변경한 날짜에 맞게 칼로리가 조정돼요',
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

    expect(find.text('날짜 선택'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 툴팁은 보이는 버튼(40)만 감싸므로 탭 영역은 IconButton 전체로 잰다.
    final close = tester.getSize(
      find.ancestor(
        of: find.byTooltip('닫기'),
        matching: find.byType(IconButton),
      ),
    );
    expect(close.width, greaterThanOrEqualTo(AppSizes.minTouchCompact));
    expect(close.height, greaterThanOrEqualTo(AppSizes.minTouchCompact));
  });
}
