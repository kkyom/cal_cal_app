import 'dart:ui' show Tristate;

import 'package:cal_cal_app/habit_reminder_sheet.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

HabitReminder _reminder({
  List<int> weekdays = const [1, 3, 5],
  int hour = 19,
  int minute = 0,
}) => HabitReminder(
  id: 1,
  name: '물 마시기',
  hour: hour,
  minute: minute,
  weekdays: weekdays,
  enabled: true,
);

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// 시트를 띄우고 닫힌 결과를 [results]에 담는 화면.
Widget _app(
  List<HabitReminderEditResult?> results, {
  HabitReminder? initial,
  double textScale = 1,
}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () async => results.add(
            await showHabitReminderSheet(context, initial: initial),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

FilledButton _saveButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, '저장'));

/// 확인 창 버튼(글자는 keepAll 이라 읽기 이름으로 찾는다).
Finder _dialogButton(String label) => find.ancestor(
  of: find.bySemanticsLabel(label),
  matching: find.byType(FilledButton),
);

/// 제목 줄의 삭제 휴지통.
Finder get _deleteButton => find.widgetWithIcon(IconButton, LucideIcons.trash2);

Finder _day(String label) => find.bySemanticsLabel('$label요일');

void main() {
  group('일정 글', () {
    test('요일은 일요일부터 늘어놓는다', () {
      expect(
        formatHabitSchedule(_reminder(weekdays: [3, 5, 7])),
        '일, 수, 금 오후 7:00',
      );
      expect(
        formatHabitSchedule(_reminder(weekdays: [6, 1, 7], hour: 9, minute: 5)),
        '일, 월, 토 오전 9:05',
      );
    });

    test('7일 다면 매일', () {
      expect(
        formatHabitSchedule(
          _reminder(weekdays: [1, 2, 3, 4, 5, 6, 7], hour: 9),
        ),
        '매일 오전 9:00',
      );
    });

    test('자정·정오는 12시로 쓴다', () {
      expect(formatReminderTime(0, 0), '오전 12:00');
      expect(formatReminderTime(12, 30), '오후 12:30');
    });
  });

  group('알림 시트', () {
    testWidgets('빈 상태에서는 저장이 꺼져 있고, 다 채우면 켜진다', (tester) async {
      _useNarrowView(tester);
      final results = <HabitReminderEditResult?>[];
      await tester.pumpWidget(_app(results));
      await _open(tester);

      expect(find.text('알림 추가'), findsOneWidget);
      expect(find.text('삭제'), findsNothing);
      expect(_saveButton(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '물 마시기');
      await tester.pump();
      expect(_saveButton(tester).onPressed, isNull);

      // 시간: 기본 9:00 그대로 확인.
      await tester.tap(find.text('알림 받을 시간'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      expect(find.text('오전 9:00'), findsOneWidget);
      expect(_saveButton(tester).onPressed, isNull);

      await tester.tap(_day('일'));
      await tester.pump();
      await tester.tap(_day('수'));
      await tester.pump();
      expect(_saveButton(tester).onPressed, isNotNull);

      await tester.ensureVisible(find.widgetWithText(FilledButton, '저장'));
      await tester.tap(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();
      final saved = results.single! as HabitReminderSaved;
      expect(saved.reminder.name, '물 마시기');
      expect(saved.reminder.hour, 9);
      expect(saved.reminder.weekdays, [3, 7]);
      expect(saved.reminder.enabled, isTrue);
    });

    testWidgets("'매일 받을래요'는 7칸을 다 고르고, 다시 누르면 다 푼다", (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app([]));
      await _open(tester);

      await tester.tap(_day('화'));
      await tester.pump();
      await tester.tap(find.text('매일 받을래요'));
      await tester.pump();
      for (final label in ['일', '월', '화', '수', '목', '금', '토']) {
        expect(
          tester.getSemantics(_day(label)).flagsCollection.isSelected,
          Tristate.isTrue,
          reason: label,
        );
      }

      await tester.tap(find.text('매일 받을래요'));
      await tester.pump();
      for (final label in ['일', '월', '화', '수', '목', '금', '토']) {
        expect(
          tester.getSemantics(_day(label)).flagsCollection.isSelected,
          Tristate.isFalse,
          reason: label,
        );
      }
    });

    testWidgets('수정: 값이 채워져 있고 삭제 → 확인 창 → 삭제 결과로 닫힌다', (tester) async {
      _useNarrowView(tester);
      final results = <HabitReminderEditResult?>[];
      await tester.pumpWidget(_app(results, initial: _reminder()));
      await _open(tester);

      expect(find.text('알림 설정'), findsOneWidget);
      expect(find.text('오후 7:00'), findsOneWidget);
      expect(_saveButton(tester).onPressed, isNotNull);
      // 탭 영역은 48이고, 휴지통 그림의 오른쪽 끝이 아래 저장 버튼과 맞는다.
      // 글자가 없으니 읽기 이름이 있어야 한다.
      expect(find.byTooltip('삭제'), findsOneWidget);
      final delete = tester.getSize(_deleteButton);
      expect(delete.width, greaterThanOrEqualTo(AppSizes.minTouch));
      expect(delete.height, greaterThanOrEqualTo(AppSizes.minTouch));
      final icon = tester.getRect(find.byIcon(LucideIcons.trash2));
      final save = tester.getRect(find.widgetWithText(FilledButton, '저장'));
      expect(icon.right, closeTo(save.right, 0.5));

      await tester.tap(_deleteButton);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('이 알림을 삭제할까요?'), findsOneWidget);
      await tester.tap(_dialogButton('삭제'));
      await tester.pumpAndSettle();

      expect(results.single, isA<HabitReminderDeleted>());
      expect(find.text('알림 설정'), findsNothing);
    });

    testWidgets('삭제 확인 창에서 취소하면 시트가 남는다', (tester) async {
      _useNarrowView(tester);
      final results = <HabitReminderEditResult?>[];
      await tester.pumpWidget(_app(results, initial: _reminder()));
      await _open(tester);

      await tester.tap(_deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(_dialogButton('취소'));
      await tester.pumpAndSettle();
      expect(find.text('알림 설정'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('360폭·글자 1.3배: 넘치지 않고 저장 버튼까지 스크롤로 닿는다', (tester) async {
      _useNarrowView(tester);
      final results = <HabitReminderEditResult?>[];
      await tester.pumpWidget(
        _app(results, initial: _reminder(), textScale: 1.3),
      );
      await _open(tester);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();
      expect(results.single, isA<HabitReminderSaved>());
    });
  });
}
