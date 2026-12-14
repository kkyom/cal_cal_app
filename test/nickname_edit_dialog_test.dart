import 'dart:async';

import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/keyboard_dismiss.dart';
import 'package:cal_cal_app/settings_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 닉네임 수정 창: 저장을 기다리는 동안 키보드(입력칸 포커스)가 남는지.
/// 앱과 같이 [KeyboardDismissWrapper] 를 깔아 둔다(버튼을 누르는 순간 키보드를
/// 내리던 쪽이 이것이다).

class _Harness {
  final saves = <String>[];
  Completer<void> pending = Completer<void>();
  bool? result;
}

Future<_Harness> _open(WidgetTester tester) async {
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
                h.result = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => NicknameEditDialog(
                    initialNickname: '불꽃',
                    save: (nickname) {
                      h.saves.add(nickname);
                      return h.pending.future;
                    },
                    checkAvailable: (_) async => true,
                  ),
                );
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
  await tester.enterText(find.byType(EditableText), '새 불꽃');
  // 입력 중 중복 힌트(디바운스 400ms)가 끝나야 저장할 수 있다.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
  return h;
}

bool _fieldFocused(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

Finder _saveButton() => find.ancestor(
  of: find.bySemanticsLabel('저장'),
  matching: find.byType(FilledButton),
);

void main() {
  testWidgets('저장 버튼: 기다리는 동안 키보드와 창이 남고, 성공하면 함께 닫힌다', (tester) async {
    final h = await _open(tester);
    expect(_fieldFocused(tester), isTrue);

    await tester.tap(_saveButton());
    await tester.pump();
    expect(h.saves, ['새 불꽃']);
    expect(_fieldFocused(tester), isTrue, reason: '누르는 순간 키보드를 내리지 않는다');
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.byType(NicknameEditDialog), findsOneWidget);

    h.pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditDialog), findsNothing);
    expect(h.result, isTrue);
  });

  testWidgets("'완료' 키: 포커스를 놓지 않고 저장한다", (tester) async {
    final h = await _open(tester);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(h.saves, ['새 불꽃']);
    expect(_fieldFocused(tester), isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    h.pending.complete();
    await tester.pumpAndSettle();
    expect(h.result, isTrue);
  });

  testWidgets('중복이면 키보드가 올라온 채 오류 문구를 보인다', (tester) async {
    final h = await _open(tester);
    await tester.tap(_saveButton());
    await tester.pump();

    h.pending.completeError(const NicknameTakenException());
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditDialog), findsOneWidget);
    expect(find.bySemanticsLabel('이미 사용 중인 닉네임이에요'), findsOneWidget);
    expect(_fieldFocused(tester), isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('저장 실패도 키보드를 남기고, 고쳐서 다시 저장할 수 있다', (tester) async {
    final h = await _open(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    h.pending.completeError(Exception('오프라인'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('닉네임을 바꾸지 못했어요')), findsOneWidget);
    expect(_fieldFocused(tester), isTrue);

    h.pending = Completer<void>();
    await tester.tap(_saveButton());
    await tester.pump();
    expect(h.saves, ['새 불꽃', '새 불꽃']);
    expect(_fieldFocused(tester), isTrue);
    h.pending.complete();
    await tester.pumpAndSettle();
    expect(h.result, isTrue);
  });

  testWidgets('창 밖(덮개)을 누르면 키보드는 내려가고 창은 남는다', (tester) async {
    await _open(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    expect(_fieldFocused(tester), isFalse);
    expect(find.byType(NicknameEditDialog), findsOneWidget);
  });
}
