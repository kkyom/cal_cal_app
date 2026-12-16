import 'dart:io';

import 'package:cal_cal_app/legal_document.dart';
import 'package:cal_cal_app/legal_document_screen.dart';
import 'package:cal_cal_app/service_consent.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 저장소의 원본 문서(앱에 묶는 파일과 같다).
String _source(LegalDocument document) =>
    File(document.assetPath).readAsStringSync();

/// 덩어리에 담긴 글자 전부(표시를 뗀 원문).
Iterable<String> _texts(LegalBlock block) => switch (block) {
  LegalHeading(:final text) => [text],
  LegalParagraph(:final text) => [text],
  LegalListItem(:final text, :final number) => [?number, text],
  LegalTable(:final headers, :final rows) => [
    ...headers,
    for (final row in rows) ...row,
  ],
}.map(legalPlainText);

void main() {
  group('parseLegalMarkdown', () {
    test('제목·문단·목록·표를 나눈다', () {
      final blocks = parseLegalMarkdown('''
# 문서

## 제1조 (목적)

첫 줄
이어진 줄

1. 하나
2. **둘**

* 점 하나
- 점 둘

| 가 | 나 | 다 |
|---|---|---|
| 1 | 2 | 3 |
| 4 | 5 |
''');
      expect(blocks[0], isA<LegalHeading>().having((b) => b.level, 'level', 1));
      expect(
        blocks[1],
        isA<LegalHeading>()
            .having((b) => b.level, 'level', 2)
            .having((b) => b.text, 'text', '제1조 (목적)'),
      );
      expect(
        blocks[2],
        isA<LegalParagraph>().having((b) => b.text, 'text', '첫 줄 이어진 줄'),
      );
      expect(
        blocks[3],
        isA<LegalListItem>()
            .having((b) => b.number, 'number', '1.')
            .having((b) => b.text, 'text', '하나'),
      );
      expect(
        blocks[4],
        isA<LegalListItem>().having((b) => b.text, 'text', '**둘**'),
      );
      expect(
        blocks[5],
        isA<LegalListItem>()
            .having((b) => b.number, 'number', isNull)
            .having((b) => b.text, 'text', '점 하나'),
      );
      expect(
        blocks[6],
        isA<LegalListItem>().having((b) => b.number, 'n', null),
      );
      final table = blocks[7] as LegalTable;
      expect(table.headers, ['가', '나', '다']);
      // 구분 줄은 빠지고, 모자란 칸은 빈 칸으로 채운다.
      expect(table.rows, [
        ['1', '2', '3'],
        ['4', '5', ''],
      ]);
      expect(blocks, hasLength(8));
    });

    test('굵게·코드는 표시만 떼고, 짝 없는 표시는 글자로 둔다', () {
      final spans = parseLegalInline('앞 **굵게** 가운데 `code` 뒤 ** 남음');
      expect(
        [for (final s in spans) (s.text, s.bold, s.code)],
        [
          ('앞 ', false, false),
          ('굵게', true, false),
          (' 가운데 ', false, false),
          ('code', false, true),
          (' 뒤 ** 남음', false, false),
        ],
      );
      expect(legalPlainText('**[설정 > 회원 탈퇴]** 를'), '[설정 > 회원 탈퇴] 를');
    });

    for (final document in LegalDocument.values) {
      test('${document.title}: 원문의 글자가 하나도 빠지지 않는다', () {
        final source = _source(document);
        final plain = parseLegalMarkdown(source).expand(_texts).join('\n');
        final words = source
            .replaceAll(
              RegExp(r'\*\*|`|^#+ |^\s*[*-] |\|', multiLine: true),
              ' ',
            )
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty && !RegExp(r'^-+$').hasMatch(w));
        for (final word in words) {
          expect(plain, contains(word), reason: word);
        }
      });
    }

    test('개인정보 처리방침의 표: 제3자 제공 4칸·위탁 3칸·국외 이전 7칸', () {
      final tables = parseLegalMarkdown(
        _source(LegalDocument.privacy),
      ).whereType<LegalTable>().toList();
      expect([for (final t in tables) t.headers.length], [4, 3, 7]);
      expect(tables[0].rows, hasLength(3));
      expect(tables[1].rows, hasLength(3));
      expect(tables[2].headers.first, '이전받는 자');
      expect(
        [for (final row in tables[2].rows) row.first],
        [
          'Google LLC (Google Firebase)',
          'Google LLC (Gemini API)',
          'Google LLC (Google AdMob)',
        ],
      );
    });
  });

  testWidgets('앱에 묶은 문서가 저장소 원본과 같다', (tester) async {
    for (final document in LegalDocument.values) {
      final bundled = await tester.runAsync(
        () => rootBundle.loadString(document.assetPath),
      );
      expect(bundled, _source(document));
    }
  });

  group('LegalDocumentScreen', () {
    Widget app(LegalDocument document, {double textScale = 1}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: LegalDocumentScreen(
        document: document,
        load: (_) async => _source(document),
      ),
    );

    for (final document in LegalDocument.values) {
      for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (390.0, 1.3)]) {
        testWidgets('${document.title}: $width폭·글자 $scale배에서 끝까지 넘치지 않는다', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width * 3, 2400);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(app(document, textScale: scale));
          await tester.pump();

          expect(find.text(document.title), findsOneWidget);
          final position = tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position;
          expect(position.maxScrollExtent, greaterThan(0));
          // 끝까지 한 화면씩 내리며 그린다(목록은 보이는 줄만 그린다).
          while (position.pixels < position.maxScrollExtent) {
            position.jumpTo(
              (position.pixels + position.viewportDimension / 2).clamp(
                0,
                position.maxScrollExtent,
              ),
            );
            await tester.pump();
            expect(tester.takeException(), isNull);
          }
        });
      }
    }

    testWidgets('문서 제목(#)은 화면 제목이 대신하고, 조 제목은 읽기 도구에 제목으로 알린다', (tester) async {
      await tester.pumpWidget(app(LegalDocument.terms));
      await tester.pump();
      expect(find.bySemanticsLabel('이용약관'), findsOneWidget);
      final heading = tester.getSemantics(find.bySemanticsLabel('제1조 (목적)'));
      expect(heading.flagsCollection.isHeader, isTrue);
      // 굵게 표시는 떼고 글자는 그대로다.
      expect(
        find.bySemanticsLabel(RegExp(r'운영자"\)가 제공하는 먹든말든: 칼로리 캘린더 모바일')),
        findsOneWidget,
      );
    });

    testWidgets('표는 줄마다 머리글과 값을 쌓아 보인다', (tester) async {
      await tester.pumpWidget(app(LegalDocument.privacy));
      await tester.pump();
      Finder text(String s) =>
          find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == s);
      final value = text('Google 계정 로그인 인증');
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      while (value.evaluate().isEmpty &&
          position.pixels < position.maxScrollExtent) {
        position.jumpTo(position.pixels + 200);
        await tester.pump();
      }
      final label = find
          .ancestor(of: value, matching: find.byType(Column))
          .first;
      expect(
        find.descendant(of: label, matching: text('제공 목적')),
        findsOneWidget,
      );
      final labelRect = tester.getRect(
        find.descendant(of: label, matching: text('제공 목적')),
      );
      expect(labelRect.bottom, lessThanOrEqualTo(tester.getRect(value).top));
      expect(labelRect.left, tester.getRect(value).left);
    });

    testWidgets('읽지 못하면 스피너 없이 한 줄로 알린다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LegalDocumentScreen(
            document: LegalDocument.terms,
            load: (_) async => throw Exception('없음'),
          ),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('문서를 불러오지 못했어요'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  testWidgets('서비스 이용 동의 창: 문서를 보고 뒤로 가면 창이 그대로 있다', (tester) async {
    bool? agreed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                agreed = await showServiceConsentDialog(context),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('개인정보 처리방침 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    expect(
      tester
          .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
          .document,
      LegalDocument.privacy,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(LegalDocumentScreen), findsNothing);
    expect(find.text('이용약관 보기'), findsOneWidget);
    expect(agreed, isNull, reason: '창은 닫히지 않았다');
  });
}
