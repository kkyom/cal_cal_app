import 'package:cal_cal_app/keyboard_dismiss.dart';
import 'package:cal_cal_app/settings_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 닉네임 수정 창: 서버를 기다리지 않고 새 닉네임을 돌려주며 닫힌다. 앱과 같이
/// [KeyboardDismissWrapper] 를 깔아 둔다(버튼을 누르는 순간 키보드를 내리던
/// 쪽이 이것이다).

class _Harness {
  String? result;
  bool closed = false;
}

Future<_Harness> _open(
  WidgetTester tester, {
  bool available = true,
  String typed = '새 불꽃',
  bool waitForHint = true,
}) async {
  final h = _Harness();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => KeyboardDismissWrapper(child: child),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                h.result = await showDialog<String>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => NicknameEditDialog(
                    initialNickname: '불꽃',
                    checkAvailable: (_) async => available,
                  ),
                );
                h.closed = true;
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(EditableText), typed);
  if (waitForHint) {
    // 입력 중 중복 힌트(디바운스 400ms)가 끝나야 저장할 수 있다.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }
  return h;
}

bool _fieldFocused(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

Finder _button(String label) => find.ancestor(
  of: find.bySemanticsLabel(label),
  matching: find.byType(FilledButton),
);

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(_button(label)).onPressed != null;

void main() {
  testWidgets('저장 버튼: 누르는 순간 키보드만 내려가지 않고, 창과 함께 바로 닫히며 새 닉네임을 돌려준다', (
    tester,
  ) async {
    final h = await _open(tester);
    expect(_fieldFocused(tester), isTrue);

    final gesture = await tester.startGesture(tester.getCenter(_button('저장')));
    await tester.pump();
    expect(_fieldFocused(tester), isTrue, reason: '손가락이 닿아도 키보드가 남는다');
    expect(tester.testTextInput.isVisible, isTrue);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditDialog), findsNothing);
    expect(h.closed, isTrue);
    expect(h.result, '새 불꽃');
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets("'완료' 키: 저장 버튼처럼 바로 닫히며 새 닉네임을 돌려준다", (tester) async {
    final h = await _open(tester);

    // 키보드가 창보다 먼저 내려가지 않는다는 것은 저장할 수 없을 때 키보드가
    // 남는 아래 테스트가 보인다(여기서는 닫힘이 바로 일어나 둘을 가를 수 없다).
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditDialog), findsNothing);
    expect(h.result, '새 불꽃');
  });

  testWidgets('같은 닉네임이면 그냥 닫는다(null), 취소도 null', (tester) async {
    var h = await _open(tester, typed: ' 불꽃 ', waitForHint: false);
    await tester.pump();
    await tester.tap(_button('저장'));
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result, isNull);

    h = await _open(tester);
    await tester.tap(_button('취소'));
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });

  testWidgets('이미 쓰는 닉네임이라는 힌트가 오면 저장을 막고, 키보드가 남는다', (tester) async {
    final h = await _open(tester, available: false);
    expect(find.bySemanticsLabel('이미 사용 중인 닉네임이에요'), findsOneWidget);
    expect(_enabled(tester, '저장'), isFalse);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditDialog), findsOneWidget);
    expect(h.closed, isFalse);
    expect(_fieldFocused(tester), isTrue);
  });

  testWidgets('힌트를 확인하는 동안에는 저장을 막는다', (tester) async {
    final h = await _open(tester, waitForHint: false);
    await tester.pump();
    expect(_enabled(tester, '저장'), isFalse);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(h.closed, isFalse);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(_enabled(tester, '저장'), isTrue);
  });

  testWidgets('창 밖(덮개)을 누르면 키보드는 내려가고 창은 남는다', (tester) async {
    await _open(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    expect(_fieldFocused(tester), isFalse);
    expect(find.byType(NicknameEditDialog), findsOneWidget);
  });
}
