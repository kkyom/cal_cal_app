import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 레이블이 칸 안에 있는 한 줄 칸(`AppInlineTextField`, `AppInlinePickerField`).
void main() {
  Widget host(Widget child) => MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(20), child: child),
    ),
  );

  BoxDecoration border(WidgetTester tester) {
    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(AppInlineTextField),
            matching: find.byType(Container),
          )
          .first,
    );
    return box.foregroundDecoration! as BoxDecoration;
  }

  testWidgets('받은 FocusNode 를 그대로 쓰고, 이름을 눌러도 입력에 포커스가 간다', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      host(
        AppInlineTextField(
          label: '단백질',
          meta: '544 kcal',
          suffix: 'g',
          focusNode: node,
        ),
      ),
    );
    expect(node.hasFocus, isFalse);
    expect((border(tester).border! as Border).top.width, 1);

    await tester.tap(find.text('단백질'));
    await tester.pump();
    expect(node.hasFocus, isTrue);
    final focused = border(tester).border! as Border;
    expect(focused.top.width, 2);
    expect(focused.top.color, AppColors.brandPrimary);

    // 단위를 눌러도 같다.
    node.unfocus();
    await tester.pump();
    await tester.tap(find.text('g'));
    await tester.pump();
    expect(node.hasFocus, isTrue);
  });

  testWidgets('오류가 있으면 빨강 2px 테두리와 칸 아래 오류 문구', (tester) async {
    await tester.pumpWidget(
      host(
        const AppInlineTextField(
          label: '지방',
          suffix: 'g',
          errorText: '숫자를 입력해주세요',
        ),
      ),
    );
    final b = border(tester).border! as Border;
    expect(b.top.width, 2);
    expect(b.top.color, AppColors.textDanger);
    expect(find.text(keepAll('숫자를 입력해주세요')), findsOneWidget);
  });

  testWidgets('고르기 칸은 줄 어디를 눌러도 onTap, 값이 없으면 자리표시', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        AppInlinePickerField(
          label: '목표일',
          placeholder: '정해주세요',
          onTap: () => taps++,
        ),
      ),
    );
    expect(find.text('정해주세요'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AppInlinePickerField)).height,
      AppSizes.inputHeight,
    );
    await tester.tap(find.text('목표일'));
    await tester.tap(find.text('정해주세요'));
    expect(taps, 2);
  });
}
