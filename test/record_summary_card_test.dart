import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_summary_card.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 기록 탭 달 요약 카드(구독 전용).

final _today = DateTime(2026, 12, 15);

/// 1일부터 [days]일까지 기록한 달.
MonthRecordSummary _summary(DateTime month, int days) => MonthRecordSummary.of(
  month,
  markKindFor: (d) => d.day <= days ? FlameMarkKind.big : FlameMarkKind.empty,
  today: _today,
);

MonthIntakeAverage? _average(MonthRecordSummary summary, double kcal) =>
    MonthIntakeAverage.of(
      summary,
      intakeFor: (_) => DayIntake(kcal: kcal, carb: 0, protein: 0, fat: 0),
    );

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// 기록 탭과 같은 폭(360 - 좌우 20)에 카드 하나를 둔다.
Widget _app(Widget card, double textScale) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(
    body: ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenHorizontal,
      ),
      children: [card],
    ),
  ),
);

/// 화면에 놓인 글자(보이지 않게 자리만 잡은 것까지).
Iterable<String> _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => (t.data ?? t.textSpan!.toPlainText()).replaceAll('⁠', ''));

void main() {
  group('달 요약 카드', () {
    final recorded = _summary(DateTime(2026, 11), 9);
    final cards = <String, RecordSummaryCard>{
      '기록 있는 달': RecordSummaryCard(
        summary: recorded,
        average: _average(recorded, 1840.4),
        today: _today,
      ),
      '기록 있는 달(7일 미만)': RecordSummaryCard(
        summary: _summary(DateTime(2026, 10), 3),
        average: _average(_summary(DateTime(2026, 10), 3), 2100),
        today: _today,
      ),
      '이번 달, 기록 없음': RecordSummaryCard(
        summary: _summary(DateTime(2026, 12), 0),
        average: null,
        today: _today,
      ),
      '지난달, 기록 없음': RecordSummaryCard(
        summary: _summary(DateTime(2026, 9), 0),
        average: null,
        today: _today,
      ),
      '앞날의 달': RecordSummaryCard(
        summary: _summary(DateTime(2027, 1), 0),
        average: null,
        today: _today,
      ),
    };

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('360폭·글자 $scale배: 넘치지 않고 빈 달도 높이가 같다', (tester) async {
        _useNarrowView(tester);
        final heights = <String, double>{};
        for (final MapEntry(key: name, value: card) in cards.entries) {
          await tester.pumpWidget(_app(card, scale));
          expect(tester.takeException(), isNull, reason: name);
          heights[name] = tester.getSize(find.byType(RecordSummaryCard)).height;
          // 기록 없는 날을 숫자로 드러내지 않는다: "0일", 분모(/31), 퍼센트.
          for (final text in _texts(tester)) {
            expect(text, isNot(matches(RegExp(r'(^|[^0-9])0일'))), reason: name);
            expect(text.contains('/'), isFalse, reason: '$name: $text');
            expect(text.contains('%'), isFalse, reason: '$name: $text');
          }
          // 리포트 화면이 아직 없어 누를 수 없고 꺾쇠도 없다.
          expect(find.byType(InkWell), findsNothing, reason: name);
          expect(find.byType(Icon), findsNothing, reason: name);
          // 빈 달 문구는 본문 자리 안에 다 들어간다.
          final box = tester.getRect(find.byType(RecordSummaryCard));
          for (final line in [
            '첫 기록을 남기면 여기에 모여요',
            '이 달은 모인 기록이 없어요',
            '아직 오지 않은 달이에요',
          ]) {
            final found = find.text(keepAll(line));
            if (found.evaluate().isEmpty) continue;
            final rect = tester.getRect(found);
            expect(rect.top, greaterThan(box.top), reason: name);
            expect(rect.bottom, lessThan(box.bottom), reason: name);
            expect(rect.left, greaterThanOrEqualTo(box.left), reason: name);
            expect(rect.right, lessThanOrEqualTo(box.right), reason: name);
          }
        }
        final expected = heights['기록 있는 달']!;
        for (final MapEntry(key: name, value: h) in heights.entries) {
          expect(h, expected, reason: '$name 높이');
        }
      });
    }

    testWidgets('기록 있는 달: 머리줄·불꽃이 한마디·기록한 날·평균 kcal', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(cards['기록 있는 달']!, 1));
      expect(find.text('11월 리포트'), findsOneWidget);
      expect(find.text('9일'), findsOneWidget);
      // 반올림한 정수에 천 단위 쉼표.
      expect(find.text('1,840 kcal'), findsOneWidget);
      expect(find.bySemanticsLabel('11월 기록, 내가 읽어 봤어'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 9일'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 평균 1840 킬로칼로리'), findsOneWidget);
      // 말풍선 크기를 잡는 문구는 읽히지 않는다.
      expect(find.bySemanticsLabel('이번 달도 지켜보는 중이야'), findsNothing);
      // 값 숫자와 단위는 반반 두 칸에 나뉘어 놓인다.
      final card = tester.getRect(find.byType(RecordSummaryCard));
      expect(
        tester.getRect(find.text('1,840 kcal')).left,
        greaterThan(card.center.dx),
      );
      expect(tester.getRect(find.text('9일')).right, lessThan(card.center.dx));
      semantics.dispose();
    });

    testWidgets('빈 달: 머리줄은 그대로, 본문은 문구 한 줄만 보이고 읽힌다', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      final cases = {
        '이번 달, 기록 없음': ('12월 리포트', '첫 기록을 남기면 여기에 모여요'),
        '지난달, 기록 없음': ('9월 리포트', '이 달은 모인 기록이 없어요'),
        '앞날의 달': ('1월 리포트', '아직 오지 않은 달이에요'),
      };
      for (final MapEntry(key: name, value: (header, line)) in cases.entries) {
        await tester.pumpWidget(_app(cards[name]!, 1));
        expect(find.text(header), findsOneWidget, reason: name);
        expect(find.bySemanticsLabel(line), findsOneWidget, reason: name);
        // 자리만 잡은 본문(불꽃이·숫자)은 읽기 도구에 나오지 않는다.
        expect(
          find.bySemanticsLabel(RegExp('기록한 날')),
          findsNothing,
          reason: name,
        );
        expect(
          find.bySemanticsLabel(RegExp('읽어 봤어|지켜보는')),
          findsNothing,
          reason: name,
        );
      }
      semantics.dispose();
    });
  });

  group('달 요약 카드 문구', () {
    test('이번 달은 기록한 날 7일 미만이면 지켜보는 중, 7일부터 그 달을 읽어 봤다', () {
      final month = DateTime(2026, 11);
      final inMonth = DateTime(2026, 11, 30);
      expect(
        recordSummaryBubbleCopy(_summary(month, 1), inMonth),
        '이번 달도 지켜보는 중이야',
      );
      expect(
        recordSummaryBubbleCopy(_summary(month, 6), inMonth),
        '이번 달도 지켜보는 중이야',
      );
      expect(
        recordSummaryBubbleCopy(_summary(month, 7), inMonth),
        '11월 기록, 내가 읽어 봤어',
      );
      expect(
        recordSummaryBubbleCopy(_summary(month, 30), inMonth),
        '11월 기록, 내가 읽어 봤어',
      );
    });

    test('지난달은 기록한 날이 적어도 지켜보는 중이라고 하지 않는다', () {
      final month = DateTime(2026, 11);
      final later = DateTime(2026, 12, 15);
      for (final days in [1, 6, 7]) {
        expect(
          recordSummaryBubbleCopy(_summary(month, days), later),
          '11월 기록, 내가 읽어 봤어',
        );
      }
      // 해가 달라도 달 숫자만 같다고 이번 달로 보지 않는다.
      expect(
        recordSummaryBubbleCopy(_summary(month, 2), DateTime(2027, 11, 3)),
        '11월 기록, 내가 읽어 봤어',
      );
    });

    test('공유 이미지 말풍선과 같은 문구를 쓰지 않고 숫자 일수를 넣지 않는다', () {
      for (final days in [1, 6, 7, 20, 30]) {
        final summary = _summary(DateTime(2026, 11), days);
        final copy = recordSummaryBubbleCopy(summary, DateTime(2026, 11, 30));
        expect(copy, isNot(recordShareBubbleCopy(summary)));
        expect(copy.contains('$days일'), isFalse, reason: copy);
      }
    });

    test('빈 달 문구는 이번 달·지난달·앞날의 달을 가른다', () {
      expect(
        recordSummaryEmptyCopy(DateTime(2026, 12), _today),
        '첫 기록을 남기면 여기에 모여요',
      );
      expect(
        recordSummaryEmptyCopy(DateTime(2026, 11), _today),
        '이 달은 모인 기록이 없어요',
      );
      expect(
        recordSummaryEmptyCopy(DateTime(2025, 12), _today),
        '이 달은 모인 기록이 없어요',
      );
      expect(
        recordSummaryEmptyCopy(DateTime(2027, 1), _today),
        '아직 오지 않은 달이에요',
      );
    });
  });
}
