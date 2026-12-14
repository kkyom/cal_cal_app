import 'dart:async';
import 'dart:typed_data';

import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_share_sheet.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 공유 이미지 미리보기 시트. 실제 찍기·OS 공유 창은 주입한 함수로 바꿔 본다.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

final MonthRecordSummary _summary = MonthRecordSummary.of(
  DateTime(2026, 8),
  markKindFor: (d) => d.day <= 14 ? FlameMarkKind.big : FlameMarkKind.empty,
  today: DateTime(2026, 12, 14),
);

final Uint8List _fakePng = Uint8List.fromList([1, 2, 3]);

Future<void> _open(
  WidgetTester tester, {
  required RecordShareSender send,
  RecordShareCapture? capture,
  double textScale = 1,
}) async {
  _useNarrowView(tester);
  await tester.pumpWidget(
    MaterialApp(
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
              onPressed: () => showRecordShareSheet(
                context,
                summary: _summary,
                send: send,
                capture: capture ?? (_) async => _fakePng,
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
}

RecordShareShape _previewShape(WidgetTester tester) =>
    tester.widget<RecordShareImage>(find.byType(RecordShareImage)).shape;

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('360폭·글자 $scale배: 제목·미리보기·고르기 칸·버튼이 넘치지 않는다', (tester) async {
      await _open(
        tester,
        send: (_, {required fileName, origin}) async => true,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('나의 8월 기록'), findsOneWidget);
      expect(find.text('전체 화면'), findsOneWidget);
      expect(find.text('카드'), findsOneWidget);
      // 어디에 올리라고 정해 주는 쓰임새 이름은 두지 않는다.
      expect(find.textContaining('스토리'), findsNothing);
      expect(find.textContaining('게시물'), findsNothing);
      expect(find.text('이미지 공유하기'), findsOneWidget);
      // 비율 숫자와 안내 줄은 두지 않는다.
      expect(find.textContaining('9:16'), findsNothing);
      expect(find.textContaining('4:5'), findsNothing);
      expect(find.textContaining('담기지 않아요'), findsNothing);
      // 한 시트에 채운 버튼은 하나.
      expect(find.byType(FilledButton), findsOneWidget);
      // 처음은 전체 화면이고, 미리보기는 절반으로 줄여 보인다.
      expect(_previewShape(tester), RecordShareShape.story);
      expect(
        tester.getSize(find.byType(RecordShareImage)),
        RecordShareShape.story.logicalSize,
      );
      for (final label in ['전체 화면', '카드']) {
        final option = tester.getSize(
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        );
        expect(option.height, greaterThanOrEqualTo(AppSizes.minTouchCompact));
      }
    });
  }

  testWidgets('모양을 고르면 미리보기가 바뀌고 시트 높이는 그대로다', (tester) async {
    await _open(tester, send: (_, {required fileName, origin}) async => true);
    final buttonTop = tester.getTopLeft(find.byType(FilledButton)).dy;
    final titleTop = tester.getTopLeft(find.text('나의 8월 기록')).dy;

    await tester.tap(find.text('카드'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_previewShape(tester), RecordShareShape.post);
    expect(tester.getTopLeft(find.byType(FilledButton)).dy, buttonTop);
    expect(tester.getTopLeft(find.text('나의 8월 기록')).dy, titleTop);

    await tester.tap(find.text('전체 화면'));
    await tester.pumpAndSettle();
    expect(_previewShape(tester), RecordShareShape.story);
  });

  testWidgets('공유하면 고른 모양의 미리보기를 찍어 넘기고 시트를 닫는다', (tester) async {
    Uint8List? sent;
    String? sentName;
    Rect? sentOrigin;
    RecordShareShape? capturedShape;
    await _open(
      tester,
      capture: (key) async {
        capturedShape =
            (find
                        .descendant(
                          of: find.byKey(key),
                          matching: find.byType(RecordShareImage),
                        )
                        .evaluate()
                        .single
                        .widget
                    as RecordShareImage)
                .shape;
        return _fakePng;
      },
      send: (png, {required fileName, origin}) async {
        sent = png;
        sentName = fileName;
        sentOrigin = origin;
        return true;
      },
    );
    await tester.tap(find.text('카드'));
    await tester.pumpAndSettle();
    final button = tester.getRect(find.byType(FilledButton));
    await tester.tap(find.text('이미지 공유하기'));
    await tester.pumpAndSettle();

    expect(capturedShape, RecordShareShape.post);
    expect(sent, _fakePng);
    expect(sentName, 'meokdeunmaldeun-2026-08.png');
    // iPad 에서 공유 창이 붙을 자리로 버튼 위치를 넘긴다.
    expect(sentOrigin, button);
    expect(find.text('나의 8월 기록'), findsNothing);
    expect(find.byType(AppToastBar), findsNothing);
  });

  testWidgets('공유 창을 그냥 닫으면 시트는 남고 다시 누를 수 있다', (tester) async {
    var calls = 0;
    await _open(
      tester,
      send: (_, {required fileName, origin}) async {
        calls++;
        return false;
      },
    );
    await tester.tap(find.text('이미지 공유하기'));
    await tester.pumpAndSettle();
    expect(find.text('나의 8월 기록'), findsOneWidget);
    expect(find.byType(AppToastBar), findsNothing);

    await tester.tap(find.text('이미지 공유하기'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('만드는 동안에는 버튼 모양 그대로 다시 눌리지 않는다(스피너 없음)', (tester) async {
    final gate = Completer<bool>();
    var calls = 0;
    await _open(
      tester,
      send: (_, {required fileName, origin}) {
        calls++;
        return gate.future;
      },
    );
    await tester.tap(find.text('이미지 공유하기'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('이미지 공유하기'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    // 눌림만 막고 면 색은 그대로다(옅어지지 않는다).
    expect(button.style, same(AppButtonStyles.primaryCtaBusy));
    await tester.tap(find.text('이미지 공유하기'));
    await tester.pump();
    // 처리 중에는 모양도 바꾸지 못한다(찍는 것과 보이는 것이 달라지지 않게).
    await tester.tap(find.text('카드'));
    await tester.pump();
    expect(_previewShape(tester), RecordShareShape.story);
    expect(calls, 1);

    gate.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('이미지 공유하기'), findsOneWidget);
  });

  testWidgets('실패하면 시트를 남기고 버튼 위에 오류 토스트를 띄운다', (tester) async {
    await _open(
      tester,
      capture: (_) async => throw StateError('그려지지 않음'),
      send: (_, {required fileName, origin}) async => true,
    );
    await tester.tap(find.text('이미지 공유하기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('나의 8월 기록'), findsOneWidget);
    expect(find.text('이미지 공유하기'), findsOneWidget);
    final toast = find.byType(AppToastBar);
    expect(toast, findsOneWidget);
    expect(find.textContaining('이미지를 공유하지 못했어요'), findsOneWidget);
    // 방금 누른 버튼을 가리지 않는다.
    expect(
      tester.getRect(toast).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(FilledButton)).top),
    );
    // 토스트가 사라질 때까지 기다려 남은 타이머를 정리한다.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('읽기 도구: 제목은 머리말, 미리보기는 설명 하나, 고르기 칸은 선택 상태를 알린다', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester, send: (_, {required fileName, origin}) async => true);
    expect(
      tester.getSemantics(find.text('나의 8월 기록')),
      matchesSemantics(label: '나의 8월 기록', isHeader: true),
    );
    expect(
      find.bySemanticsLabel('2026년 8월 기록 이미지, 기록한 날 14일, 달성 14일'),
      findsOneWidget,
    );
    final story = tester.getSemantics(
      find.ancestor(of: find.text('전체 화면'), matching: find.byType(InkWell)),
    );
    expect(story.label, '전체 화면');
    expect(story.flagsCollection.isSelected.toBoolOrNull(), isTrue);
    handle.dispose();
  });
}
