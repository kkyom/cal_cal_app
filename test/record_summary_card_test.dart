import 'dart:io';

import 'package:cal_cal_app/flame_report.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_intake_average.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_summary_card.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
Widget _app(Widget card, double textScale, {String? fontFamily}) => MaterialApp(
  theme: fontFamily == null
      ? AppTheme.light()
      : AppTheme.light().copyWith(
          textTheme: AppTheme.light().textTheme.apply(fontFamily: fontFamily),
        ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: DefaultTextStyle.merge(
      style: TextStyle(fontFamily: fontFamily),
      child: child!,
    ),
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

/// 테스트 기본 글꼴은 모든 글자가 1em 네모라 실제 폭과 다르다. 이 기기에 한글
/// 시스템 글꼴(Apple SD Gothic Neo)이 있으면 그것으로 잰다. 없으면(리눅스 CI 등)
/// 그 테스트를 건너뛴다.
final _korean = [
  '/System/Library/Fonts/AppleSDGothicNeo.ttc',
  '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
].map(File.new).where((f) => f.existsSync()).firstOrNull;

Future<void> _loadKorean() => (FontLoader('KoreanTest')
      ..addFont(
        Future.value(ByteData.sublistView(_korean!.readAsBytesSync())),
      ))
    .load();

/// 화면에 놓인 글자(보이지 않게 자리만 잡은 것까지).
Iterable<String> _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => keepAllPlain(t.data ?? t.textSpan!.toPlainText()));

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
      expect(find.bySemanticsLabel('11월 기록, 내가 읽어봤어'), findsOneWidget);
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
          find.bySemanticsLabel(RegExp('읽어봤어|지켜보는')),
          findsNothing,
          reason: name,
        );
      }
      semantics.dispose();
    });
  });

  group('리포트와 이어진 달 요약 카드', () {
    final recorded = _summary(DateTime(2026, 11), 9);

    RecordSummaryCard card({String? bubble, VoidCallback? onTap}) =>
        RecordSummaryCard(
          summary: recorded,
          average: _average(recorded, 1840.4),
          today: _today,
          bubbleCopy: bubble,
          onTap: onTap,
        );

    testWidgets('누를 수 있으면 머리줄 오른쪽에 꺾쇠가 있고 누르면 연다', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      var opened = 0;
      await tester.pumpWidget(
        _app(card(bubble: '단백질 장작이 모자라', onTap: () => opened++), 1),
      );
      expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
      // 꺾쇠는 머리줄 오른쪽 끝, 제목과 같은 줄이다.
      final box = tester.getRect(find.byType(RecordSummaryCard));
      final chevron = tester.getRect(find.byIcon(LucideIcons.chevronRight));
      final title = tester.getRect(find.text('11월 리포트'));
      expect(chevron.right, moreOrLessEquals(box.right - AppSpacing.md));
      expect(chevron.center.dy, moreOrLessEquals(title.center.dy, epsilon: 2));
      // 말풍선은 넘긴 코칭 첫 줄이다.
      expect(find.bySemanticsLabel('단백질 장작이 모자라'), findsOneWidget);
      expect(find.bySemanticsLabel('11월 기록, 내가 읽어봤어'), findsNothing);
      await tester.tap(find.byType(RecordSummaryCard));
      expect(opened, 1);
      expect(
        tester.getSemantics(find.byType(RecordSummaryCard)),
        isSemantics(isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('빈 달은 onTap 이 있어도 누를 수 없고 꺾쇠가 없다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          RecordSummaryCard(
            summary: _summary(DateTime(2026, 9), 0),
            average: null,
            today: _today,
            onTap: () {},
          ),
          1,
        ),
      );
      expect(find.byType(InkWell), findsNothing);
      expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('글자 $scale배: 어느 코칭 문구여도, 누를 수 있어도 카드 높이가 같다', (
        tester,
      ) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(card(), scale));
        final expected = tester.getSize(find.byType(RecordSummaryCard)).height;
        for (final rule in FlameReportRule.values) {
          await tester.pumpWidget(
            _app(card(bubble: rule.bubble, onTap: () {}), scale),
          );
          expect(tester.takeException(), isNull, reason: rule.name);
          expect(
            tester.getSize(find.byType(RecordSummaryCard)).height,
            expected,
            reason: rule.name,
          );
        }
      });
    }

    test('말풍선 자리에는 모든 코칭 문구가 들어 있다', () {
      for (final rule in FlameReportRule.values) {
        expect(recordSummaryBubbleReserve, contains(rule.bubble));
      }
    });

    testWidgets(
      '폭 320 카드에서 코칭 문구는 모두 불꽃이 옆 한 줄에 들어간다(한글 글꼴)',
      skip: _korean == null,
      (tester) async {
        _useNarrowView(tester);
        await _loadKorean();
        for (final copy in recordSummaryBubbleReserve) {
          await tester.pumpWidget(
            _app(card(bubble: copy, onTap: () {}), 1, fontFamily: 'KoreanTest'),
          );
          expect(
            tester.getSize(find.byType(RecordSummaryCard)).width,
            320,
          );
          // 보이는 말풍선 글자(읽기 라벨이 붙은 것)가 한 줄이다. 줄 높이는 테마와
          // 합쳐져 약 20, 두 줄이면 약 40 이다.
          final label = find.byWidgetPredicate(
            (w) => w is Text && w.semanticsLabel == copy,
          );
          final lineHeight = AppFontSize.small * 1.5;
          expect(
            tester.getSize(label).height,
            lessThan(lineHeight * 1.5),
            reason: copy,
          );
        }
      },
    );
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
        '11월 기록, 내가 읽어봤어',
      );
      expect(
        recordSummaryBubbleCopy(_summary(month, 30), inMonth),
        '11월 기록, 내가 읽어봤어',
      );
    });

    test('지난달은 기록한 날이 적어도 지켜보는 중이라고 하지 않는다', () {
      final month = DateTime(2026, 11);
      final later = DateTime(2026, 12, 15);
      for (final days in [1, 6, 7]) {
        expect(
          recordSummaryBubbleCopy(_summary(month, days), later),
          '11월 기록, 내가 읽어봤어',
        );
      }
      // 해가 달라도 달 숫자만 같다고 이번 달로 보지 않는다.
      expect(
        recordSummaryBubbleCopy(_summary(month, 2), DateTime(2027, 11, 3)),
        '11월 기록, 내가 읽어봤어',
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

  group('잠긴 달 요약 카드(무료 사용자)', () {
    final recorded = _summary(DateTime(2026, 11), 9);

    RecordSummaryCard locked(DateTime month, int days, {VoidCallback? onTap}) {
      final summary = _summary(month, days);
      return RecordSummaryCard(
        summary: summary,
        average: days == 0 ? null : _average(summary, 1840.4),
        today: _today,
        // 잠긴 카드는 리포트 코칭 문구를 쓰지 않는다.
        bubbleCopy: '전보다 단백질 장작이 늘었어',
        locked: true,
        onTap: onTap,
      );
    }

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('360폭·글자 $scale배: 넘치지 않고 잠긴 카드끼리 높이가 같다', (tester) async {
        _useNarrowView(tester);
        final heights = <double>[];
        for (final card in [
          locked(DateTime(2026, 11), 9),
          locked(DateTime(2026, 12), 3),
          locked(DateTime(2026, 12), 0),
        ]) {
          await tester.pumpWidget(_app(card, scale));
          expect(tester.takeException(), isNull);
          heights.add(tester.getSize(find.byType(RecordSummaryCard)).height);
        }
        expect(heights.toSet(), hasLength(1));
      });
    }

    testWidgets('글자 1배에서는 구독자 카드와 높이가 같다(구독해도 아래 줄이 움직이지 않는다)', (
      tester,
    ) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          RecordSummaryCard(
            summary: recorded,
            average: _average(recorded, 1840.4),
            today: _today,
          ),
          1,
        ),
      );
      final pro = tester.getSize(find.byType(RecordSummaryCard)).height;
      await tester.pumpWidget(_app(locked(DateTime(2026, 11), 9), 1));
      expect(tester.getSize(find.byType(RecordSummaryCard)).height, pro);
    });

    testWidgets('숫자 대신 회색 막대를 두고, 값은 그리지도 읽히지도 않는다', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _app(locked(DateTime(2026, 11), 9, onTap: () => taps++), 1),
      );
      expect(find.text('11월 리포트'), findsOneWidget);
      expect(find.text('구독 전용'), findsOneWidget);
      expect(find.byIcon(LucideIcons.lock), findsOneWidget);
      expect(find.byIcon(LucideIcons.chevronRight), findsNothing);
      for (final text in _texts(tester)) {
        expect(text, isNot(contains('9일')));
        expect(text, isNot(contains('1,840')));
      }
      expect(find.bySemanticsLabel('기록한 날'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 평균'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('9일|1840')), findsNothing);
      // 말풍선은 구독자 카드와 같은 규칙이다(코칭 문구가 아니다).
      expect(find.bySemanticsLabel('11월 기록, 내가 읽어봤어'), findsOneWidget);
      expect(find.bySemanticsLabel('전보다 단백질 장작이 늘었어'), findsNothing);
      await tester.tap(find.byType(RecordSummaryCard));
      expect(taps, 1);
      semantics.dispose();
    });

    testWidgets('이번 달 7일 미만은 지켜보는 중, 빈 달은 구독자 빈 카드 문구이고 눌린다', (
      tester,
    ) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(locked(DateTime(2026, 12), 3), 1));
      expect(find.bySemanticsLabel('이번 달도 지켜보는 중이야'), findsOneWidget);

      var taps = 0;
      await tester.pumpWidget(
        _app(locked(DateTime(2026, 12), 0, onTap: () => taps++), 1),
      );
      expect(find.bySemanticsLabel('첫 기록을 남기면 여기에 모여요'), findsOneWidget);
      expect(find.text('구독 전용'), findsOneWidget);
      await tester.tap(find.byType(RecordSummaryCard));
      expect(taps, 1);
      semantics.dispose();
    });
  });

  group('이번 달 남은 날 안내(무료 사용자)', () {
    /// [recorded]에 든 날만 기록한 달을 [today]에 본다.
    MonthRecordSummary on(DateTime month, Set<int> recorded, DateTime today) =>
        MonthRecordSummary.of(
          month,
          markKindFor: (d) => recorded.contains(d.day)
              ? FlameMarkKind.ember
              : FlameMarkKind.empty,
          today: today,
        );

    int? left(Set<int> recorded, DateTime today, {DateTime? month}) =>
        recordSummaryDaysToPreview(on(month ?? today, recorded, today), today);

    RecordSummaryCard card(
      Set<int> recorded,
      DateTime today, {
      VoidCallback? onTap,
    }) {
      final summary = on(today, recorded, today);
      return RecordSummaryCard(
        summary: summary,
        average: _average(summary, 1840.4),
        today: today,
        locked: true,
        onTap: onTap,
      );
    }

    test('7일까지 남은 날 수를 센다. 첫 기록 전과 7일부터는 없다', () {
      final today = DateTime(2026, 12, 15);
      expect(left({}, today), isNull);
      for (var n = 1; n < recordSummaryReadDays; n++) {
        expect(
          left({for (var d = 1; d <= n; d++) d}, today),
          recordSummaryReadDays - n,
        );
      }
      expect(left({1, 2, 3, 4, 5, 6, 7}, today), isNull);
    });

    test('남은 날로 채울 수 있을 때만 센다. 오늘은 아직 기록하지 않았을 때만 넣는다', () {
      // 28일: 오늘을 넣으면 나흘(28~31일)이 남는다.
      expect(left({1, 2, 3}, DateTime(2026, 12, 28)), 4);
      expect(left({1, 2, 3}, DateTime(2026, 12, 29)), isNull);
      // 오늘을 이미 기록했으면 사흘(29~31일)이다.
      expect(left({1, 2, 28}, DateTime(2026, 12, 28)), isNull);
      expect(left({1, 2, 3, 28}, DateTime(2026, 12, 28)), 3);
      // 말일.
      expect(left({1, 2, 3, 4, 5, 6}, DateTime(2026, 12, 31)), 1);
      expect(left({1, 2, 3, 4, 5, 31}, DateTime(2026, 12, 31)), isNull);
      // 짧은 달과 윤년.
      expect(left({1, 2, 3}, DateTime(2027, 2, 25)), 4);
      expect(left({1, 2, 3}, DateTime(2027, 2, 26)), isNull);
      expect(left({1, 2, 3}, DateTime(2028, 2, 26)), 4);
    });

    test('끝난 달에는 없다(해가 바뀌어도, 같은 달 이름이어도)', () {
      final january = DateTime(2027, 1, 2);
      expect(left({1, 2, 3}, january, month: DateTime(2026, 12)), isNull);
      expect(left({1, 2, 3}, january, month: DateTime(2026)), isNull);
    });

    testWidgets('기록한 날과 남은 날이 보이고 읽힌다. 평균은 없고 누르면 연다', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _app(card({1, 7, 10}, _today, onTap: () => taps++), 1),
      );
      expect(find.text('구독 전용'), findsOneWidget);
      expect(find.bySemanticsLabel('이번 달도 지켜보는 중이야'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 3일'), findsOneWidget);
      expect(find.bySemanticsLabel('4일 더 기록하면 미리보기가 열려요'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('평균|1840|9999')), findsNothing);
      for (final text in _texts(tester)) {
        expect(text, isNot(contains('1,840')));
      }
      await tester.tap(find.byType(RecordSummaryCard));
      expect(taps, 1);
      semantics.dispose();
    });

    testWidgets('채울 수 없으면 안내 없이 기록한 날 수와 가린 평균만 둔다', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(card({1, 7, 10}, DateTime(2026, 12, 30)), 1),
      );
      expect(find.bySemanticsLabel('기록한 날 3일'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 평균'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('열려요|1840|9999')), findsNothing);
      semantics.dispose();
    });

    testWidgets(
      '폭 320·글자 1.25배에서도 안내가 줄지 않고 한 줄에 들어간다(한글 글꼴)',
      skip: _korean == null,
      (tester) async {
        tester.view.physicalSize = const Size(960, 2340);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await _loadKorean();
        await tester.pumpWidget(
          _app(
            card({1, 7, 10}, _today),
            kMaxTextScaleFactor,
            fontFamily: 'KoreanTest',
          ),
        );
        final line = find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.textSpan?.toPlainText() == recordSummaryRemainingCopy(4),
        );
        final slot = find.ancestor(of: line, matching: find.byType(FittedBox));
        // 줄였으면 글자의 원래 폭이 자리보다 넓다.
        expect(
          tester.getSize(line).width,
          lessThanOrEqualTo(tester.getSize(slot).width + 0.01),
        );
        expect(tester.getSize(slot).width, lessThanOrEqualTo(248));
      },
    );

    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 1.25, 1.3, 2.0]) {
        testWidgets('폭 $width·글자 $scale배: 넘치지 않고 다른 달과 카드 높이가 같다', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width * 3, 2340);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          final past = _summary(DateTime(2026, 11), 3);
          final heights = <double>[];
          for (final c in [
            card({1, 7, 10}, _today),
            card({1, 7, 10}, DateTime(2026, 12, 30)),
            card({}, _today),
            RecordSummaryCard(
              summary: past,
              average: _average(past, 1840.4),
              today: _today,
              locked: true,
            ),
          ]) {
            await tester.pumpWidget(_app(c, scale));
            expect(tester.takeException(), isNull);
            heights.add(tester.getSize(find.byType(RecordSummaryCard)).height);
          }
          expect(heights.toSet(), hasLength(1));
        });
      }
    }
  });

  group('미리보기 카드(무료 사용자)', () {
    final recorded = _summary(DateTime(2026, 11), 9);

    RecordSummaryCard card({bool preview = true, VoidCallback? onTap}) =>
        RecordSummaryCard(
          summary: recorded,
          average: _average(recorded, 1840.4),
          today: _today,
          bubbleCopy: '단백질 장작이 모자라',
          preview: preview,
          onTap: onTap ?? () {},
        );

    testWidgets('말풍선과 기록한 날은 보이고 평균만 그리지도 읽히지도 않는다', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(_app(card(onTap: () => taps++), 1));
      expect(find.text('미리보기'), findsOneWidget);
      expect(find.text('구독 전용'), findsNothing);
      expect(find.byIcon(LucideIcons.lock), findsNothing);
      expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
      expect(find.bySemanticsLabel('단백질 장작이 모자라'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 9일'), findsOneWidget);
      expect(find.bySemanticsLabel('기록한 날 평균'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('1840|9999')), findsNothing);
      for (final text in _texts(tester)) {
        expect(text, isNot(contains('1,840')));
        expect(text, isNot(contains('9,999')));
      }
      await tester.tap(find.byType(RecordSummaryCard));
      expect(taps, 1);
      semantics.dispose();
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('글자 $scale배: 넘치지 않는다. 1배에서는 구독자 카드와 높이가 같다', (tester) async {
        _useNarrowView(tester);
        await tester.pumpWidget(_app(card(), scale));
        expect(tester.takeException(), isNull);
        final height = tester.getSize(find.byType(RecordSummaryCard)).height;
        await tester.pumpWidget(_app(card(preview: false), scale));
        if (scale == 1) {
          expect(tester.getSize(find.byType(RecordSummaryCard)).height, height);
        }
      });
    }
  });
}
