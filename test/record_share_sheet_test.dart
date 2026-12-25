import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cal_cal_app/flame_dex.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/record_share_scenes.dart';
import 'package:cal_cal_app/record_share_sheet.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_analytics.dart';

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
  RecordShareDecor? decor,
  Future<RecordShareDecor?> Function(BuildContext context)? onUnlock,
  MonthRecordSummary? summary,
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
                summary: summary ?? _summary,
                decor: decor,
                onUnlock: onUnlock,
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

RecordShareStyle _previewStyle(WidgetTester tester) =>
    tester.widget<RecordShareImage>(find.byType(RecordShareImage)).style;

Set<RecordShareArt> _previewArts(WidgetTester tester) =>
    tester.widget<RecordShareImage>(find.byType(RecordShareImage)).arts;

/// 바탕색 칸 색 원 안의 가랜드.
Finder get _garlandMarks => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is RecordShareGarlandSwatchPainter,
);

/// 겨울 파랑 칸 색 원 안의 눈사람.
Finder get _snowmanMark => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is RecordShareSnowmanSwatchPainter,
);

/// 새벽 보라 칸 색 원 안의 2027.
Finder get _newYearMark => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is RecordShareNewYearSwatchPainter,
);

/// 고르기 칸 불꽃이(미리보기 속 불꽃이는 뺀다).
Finder get _pickerFlames => find.byWidgetPredicate(
  (w) => w is FlameMascot && w.height == AppSizes.sharePickerMascotHeight,
);

/// 불꽃이 칸 줄의 스크롤 창(시트 내용을 감싼 스크롤 뷰보다 안쪽).
Finder get _flameWindow => find
    .ancestor(
      of: _flameCell(FlameState.growing),
      matching: find.byType(SingleChildScrollView),
    )
    .first;

/// 360폭에서 칸 줄 창의 높이: 전체 화면 미리보기와 같다.
const double _windowHeight = 320;

/// 바탕색 칸 줄의 스크롤 창.
Finder get _paletteWindow => find
    .ancestor(
      of: _paletteCell(RecordSharePalette.night),
      matching: find.byType(SingleChildScrollView),
    )
    .first;

/// 불꽃이 칸·바탕색 칸(읽기 라벨로 찾는다).
Finder _flameCell(FlameState state) =>
    find.bySemanticsLabel(FlameBadge.ofState(state).name);
Finder _costumeCell(FlameCostume c) => find.bySemanticsLabel(
  c == FlameCostume.plain
      ? recordSharePlainFlameName
      : FlameBadge.all.firstWhere((b) => b.costume == c).name,
);
Finder _paletteCell(RecordSharePalette p) =>
    find.bySemanticsLabel('${p.label} 바탕');

/// 바탕색 칸이 창 밖에 있거나 반쯤 잘려 있으면 끌어 올린 뒤 누른다.
Future<void> _tapPalette(WidgetTester tester, RecordSharePalette p) async {
  await tester.ensureVisible(_paletteCell(p));
  await tester.pump();
  await tester.tap(_paletteCell(p));
}

Future<bool> _send(
  Uint8List _, {
  required String fileName,
  Rect? origin,
}) async => true;

void main() {
  for (final (name, sent) in [('내보내면', true), ('공유 창을 닫으면', false)]) {
    testWidgets('$name image_shared 를 ${sent ? '한 번 보낸다' : '보내지 않는다'}', (
      tester,
    ) async {
      final analytics = FakeAnalytics.install();
      await _open(tester, send: (png, {required fileName, origin}) async => sent);
      await tester.tap(find.text('이미지 공유하기'));
      await tester.pumpAndSettle();

      expect(analytics.events, [
        if (sent) ['image_shared', {'content': 'month_card'}],
      ]);
    });
  }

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

  group('꾸미기(구독자)', () {
    /// 기본은 졸린·완성한 불꽃이만 모았다(자라는 중은 모으지 않았어도 고를 수
    /// 있다).
    RecordShareDecor decor({
      RecordShareStyle initial = RecordShareStyle.standard,
      ValueChanged<RecordShareStyle>? onChanged,
      Set<RecordShareArt> arts = const {},
      Set<FlameState> collected = const {
        FlameState.beforeRecord,
        FlameState.reached,
      },
      Set<FlameCostume> costumes = const {},
    }) => RecordShareDecor(
      collected: collected,
      costumes: costumes,
      initial: initial,
      onChanged: onChanged,
      arts: arts,
    );

    testWidgets('꾸미기를 주지 않으면(무료) 고르기 칸이 없고 기본 그림이다', (tester) async {
      await _open(tester, send: _send);
      expect(_pickerFlames, findsNothing);
      expect(_previewStyle(tester), RecordShareStyle.standard);
      expect(_previewArts(tester), isEmpty);
    });

    testWidgets('계절 그림을 켜면 미리보기에 넘기고 초록·버건디 칸에 가랜드, 파랑 칸에 눈사람을 그린다', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      const arts = {RecordShareArt.winter, RecordShareArt.snowDay};
      await _open(
        tester,
        send: _send,
        decor: decor(arts: arts),
      );
      expect(tester.takeException(), isNull);
      expect(_previewArts(tester), arts);
      expect(_garlandMarks, findsNWidgets(2));
      // 열매 색은 바탕을 따른다.
      expect(
        [
          for (final w in tester.widgetList<CustomPaint>(_garlandMarks))
            (w.painter! as RecordShareGarlandSwatchPainter).colors,
        ],
        [
          RecordSharePalette.winterGreen.winter,
          RecordSharePalette.winterBurgundy.winter,
        ],
      );
      expect(_snowmanMark, findsOneWidget);
      expect(_newYearMark, findsNothing);
      for (final (p, mark) in [
        (RecordSharePalette.winterGreen, _garlandMarks.at(0)),
        (RecordSharePalette.winterBurgundy, _garlandMarks.at(1)),
        (RecordSharePalette.winterBlue, _snowmanMark),
      ]) {
        final cell = tester.getRect(_paletteCell(p));
        final rect = tester.getRect(mark);
        // 표시는 그 칸 색 원(지름 36) 자리에 꼭 맞는다.
        expect(rect.center, cell.center, reason: p.label);
        expect(
          rect.size,
          const Size.square(AppSizes.sharePickerFlameDisc),
          reason: p.label,
        );
      }

      // 바탕색을 바꿔도 꾸밈 켬은 그대로 넘긴다.
      await _tapPalette(tester, RecordSharePalette.winterBurgundy);
      await tester.pumpAndSettle();
      expect(_previewStyle(tester).palette, RecordSharePalette.winterBurgundy);
      expect(_previewArts(tester), arts);
      handle.dispose();
    });

    testWidgets('계절 그림을 끄면 표시 없이 무늬 없는 색 원이고 미리보기에도 끈다', (tester) async {
      await _open(tester, send: _send, decor: decor());
      expect(_garlandMarks, findsNothing);
      expect(_snowmanMark, findsNothing);
      expect(_newYearMark, findsNothing);
      expect(_previewArts(tester), isEmpty);
    });

    testWidgets('새벽 보라 칸의 2027은 켜져 있고 2026년 12월이나 2027년 달을 공유할 때만 '
        '찍는다', (tester) async {
      const arts = {RecordShareArt.newYear2027};
      await _open(
        tester,
        send: _send,
        decor: decor(arts: arts),
      );
      expect(_newYearMark, findsNothing);

      for (final month in [DateTime(2026, 12), DateTime(2027)]) {
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await _open(
          tester,
          send: _send,
          decor: decor(arts: arts),
          summary: MonthRecordSummary.of(
            month,
            markKindFor: (_) => FlameMarkKind.big,
            today: DateTime(2027, 2),
          ),
        );
        expect(_newYearMark, findsOneWidget, reason: '$month');
        expect(_garlandMarks, findsNothing, reason: '$month');
      }
    });

    testWidgets('고른 바탕색이 창 밖에 있으면 처음부터 보이게 스크롤해 둔다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        send: _send,
        decor: decor(
          initial: const RecordShareStyle(palette: RecordSharePalette.sky),
        ),
      );
      final window = tester.getRect(_paletteWindow);
      final sky = tester.getRect(_paletteCell(RecordSharePalette.sky));
      expect(sky.bottom, lessThanOrEqualTo(window.bottom + 0.01));
      expect(
        tester.getRect(_paletteCell(RecordSharePalette.night)).bottom,
        lessThanOrEqualTo(window.top + 0.01),
      );
      handle.dispose();
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배: 미리보기 왼쪽에 불꽃이 칸 줄(5.5칸 창), 오른쪽에 '
          '바탕색 칸 줄(5.5칸 창)이 넘치지 않게 선다', (tester) async {
        final handle = tester.ensureSemantics();
        await _open(
          tester,
          send: _send,
          decor: decor(collected: FlameState.values.toSet()),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        // 기본 불꽃이 + 오늘의 불꽃이 여섯.
        expect(_pickerFlames, findsNWidgets(7));

        final sheet = tester.getRect(find.byType(BottomSheet));
        final preview = tester.getRect(find.byType(RecordShareImage));
        // 미리보기는 그대로 절반 크기로 가운데에 있다(Figma 291:908, x 90).
        expect(preview.width, AppSizes.shareImageWidth / 2);
        expect(preview.center.dx, moreOrLessEquals(sheet.center.dx));
        // 칸 줄 창은 미리보기와 위아래 끝이 같다.
        final window = tester.getRect(_flameWindow);
        expect(window.height, _windowHeight);
        expect(window.top, moreOrLessEquals(preview.top));
        expect(window.bottom, moreOrLessEquals(preview.bottom));
        for (final state in FlameState.values) {
          final cell = tester.getRect(_flameCell(state));
          expect(cell.size, const Size.square(48), reason: state.name);
          // 칸 줄은 남은 자리 가운데(Figma: 시트 왼쪽에서 57).
          expect(cell.center.dx, moreOrLessEquals(sheet.left + 57));
          expect(cell.right, lessThanOrEqualTo(preview.left));
        }
        // 다섯 칸이 창에 다 들고 여섯째 칸은 반쯤 잘려 아래에 더 있음을 알린다.
        final last = tester.getRect(_flameCell(FlameState.over));
        expect(last.top, lessThan(window.bottom));
        expect(last.bottom, greaterThan(window.bottom));
        expect(
          tester.getRect(_flameCell(FlameState.reached)).bottom,
          lessThanOrEqualTo(window.bottom + 0.01),
        );
        for (final p in RecordSharePalette.values) {
          final cell = tester.getRect(_paletteCell(p));
          expect(cell.size, const Size.square(48), reason: p.label);
          expect(cell.center.dx, moreOrLessEquals(sheet.right - 57));
          expect(cell.left, greaterThanOrEqualTo(preview.right));
        }
        // 바탕색 칸 줄도 같은 창이라 여섯째 칸이 반쯤 잘려 보인다.
        final paletteWindow = tester.getRect(_paletteWindow);
        expect(paletteWindow.height, _windowHeight);
        expect(
          paletteWindow.center.dy,
          moreOrLessEquals(preview.center.dy, epsilon: 0.01),
        );
        expect(
          tester.getRect(_paletteCell(RecordSharePalette.pink)).center.dy,
          moreOrLessEquals(paletteWindow.bottom, epsilon: 0.01),
        );
        // 불꽃이 칸은 자라는 중, 기본 불꽃이, 나머지는 도감 순서(하루가 흘러가는
        // 순서)로 놓인다.
        final tops = [
          tester.getRect(_flameCell(FlameState.growing)).top,
          tester.getRect(_costumeCell(FlameCostume.plain)).top,
          for (final b in FlameBadge.all)
            if (b.group == FlameBadgeGroup.today &&
                b.state != FlameState.growing)
              tester.getRect(_flameCell(b.state!)).top,
        ];
        expect(tops, [...tops]..sort());
        handle.dispose();
      });
    }

    for (final (name, size, scale) in [
      ('17 Pro', const Size(402, 874), 222 / 360),
      // 화면이 낮으면 폭이 남아도 높이의 46%까지만, 그래도 0.5보다 줄이지 않는다.
      ('17 Pro Max', const Size(440, 956), 956 * 0.46 / 640),
      ('SE', const Size(375, 667), 0.5),
    ]) {
      testWidgets('$name: 미리보기를 남는 폭만큼 키우고 칸도 같이 키워 양쪽 다 5.5칸이 보인다', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _open(
          tester,
          send: _send,
          decor: decor(
            collected: FlameState.values.toSet(),
            costumes: FlameCostume.values.toSet(),
          ),
        );
        tester.view.physicalSize = size * 3;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final sheet = tester.getRect(find.byType(BottomSheet));
        final preview = tester.getRect(find.byType(RecordShareImage));
        expect(preview.width, moreOrLessEquals(360 * scale, epsilon: 0.01));
        expect(preview.center.dx, moreOrLessEquals(sheet.center.dx));
        // 시트가 화면 위로 넘치지 않고 공유 버튼까지 한 화면에 든다.
        expect(sheet.top, greaterThan(0));
        expect(
          tester.getRect(find.byType(FilledButton)).bottom,
          lessThan(size.height),
        );
        final cellScale = math.min(
          scale / 0.5,
          AppSizes.sharePickerMaxCellScale,
        );
        for (final (window, cell, sixth) in [
          (
            _flameWindow,
            _flameCell(FlameState.growing),
            _flameCell(FlameState.over),
          ),
          (
            _paletteWindow,
            _paletteCell(RecordSharePalette.night),
            _paletteCell(RecordSharePalette.pink),
          ),
        ]) {
          final rect = tester.getRect(window);
          // 창의 위아래 끝이 미리보기와 같고, 여섯째 칸이 그 아래 끝에서 반 잘린다.
          expect(rect.top, moreOrLessEquals(preview.top, epsilon: 0.01));
          expect(rect.bottom, moreOrLessEquals(preview.bottom, epsilon: 0.01));
          expect(
            tester.getRect(sixth).center.dy,
            moreOrLessEquals(preview.bottom, epsilon: 0.01),
          );
          expect(
            tester.getRect(cell).width,
            moreOrLessEquals(48 * cellScale, epsilon: 0.01),
          );
        }
        // 키운 칸이 미리보기나 시트 가장자리에 닿지 않는다.
        expect(
          tester.getRect(_flameCell(FlameState.growing)).right,
          lessThan(preview.left),
        );
        expect(
          tester.getRect(_flameCell(FlameState.growing)).left,
          greaterThan(sheet.left),
        );

        // 모양을 바꿔도 시트 높이는 그대로다.
        await tester.tap(find.text('카드'));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(BottomSheet)), sheet);
        handle.dispose();
      });
    }

    testWidgets('화면을 돌려 칸 크기가 바뀌어도 고른 칸이 창 안에 보인다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        send: _send,
        decor: decor(
          initial: const RecordShareStyle(palette: RecordSharePalette.sky),
        ),
      );
      for (final size in [const Size(402, 874), const Size(874, 402)]) {
        tester.view.physicalSize = size * 3;
        await tester.pumpAndSettle();
        final window = tester.getRect(_paletteWindow);
        final sky = tester.getRect(_paletteCell(RecordSharePalette.sky));
        expect(sky.top, greaterThanOrEqualTo(window.top - 0.01));
        expect(sky.bottom, lessThanOrEqualTo(window.bottom + 0.01));
      }
      handle.dispose();
    });

    testWidgets('320폭: 미리보기를 줄여 양옆 칸 자리를 지킨다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester, send: _send, decor: decor());
      tester.view.physicalSize = const Size(960, 2340);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final preview = tester.getRect(find.byType(RecordShareImage));
      expect(preview.width, lessThan(AppSizes.shareImageWidth / 2));
      expect(
        tester.getRect(_flameCell(FlameState.growing)).right,
        lessThanOrEqualTo(preview.left + 0.01),
      );
      expect(
        tester.getRect(_paletteCell(RecordSharePalette.night)).left,
        greaterThanOrEqualTo(preview.right - 0.01),
      );
      handle.dispose();
    });

    testWidgets('넓은 시트(iPad 560): 칸 줄이 멀리 벌어지지 않고 미리보기 곁에 붙는다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        send: _send,
        decor: decor(collected: FlameState.values.toSet()),
      );
      tester.view.physicalSize = const Size(2048, 2732);
      tester.view.devicePixelRatio = 2;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // BottomSheet 자체는 화면 폭이고, 폭 제한은 그 안 내용에 걸린다.
      // 시트 내용을 감싼 스크롤 뷰(불꽃이 칸 줄의 스크롤 뷰는 그 안에 있다).
      final content = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      expect(tester.getRect(content).width, 560);
      final preview = tester.getRect(find.byType(RecordShareImage));
      // 폭이 많이 남아도 상한까지만 키운다.
      expect(
        preview.width,
        moreOrLessEquals(
          AppSizes.shareImageWidth * AppSizes.sharePreviewMaxScale,
        ),
      );
      // 360폭과 같은 자리: 미리보기 가장자리에서 옆 자리 폭의 절반(33).
      const half = AppSizes.sharePickerSideWidth / 2;
      // 칸은 옆 자리를 넘지 않는 상한까지만 키운다.
      expect(
        tester.getRect(_flameCell(FlameState.growing)).width,
        moreOrLessEquals(48 * AppSizes.sharePickerMaxCellScale, epsilon: 0.01),
      );
      for (final state in FlameState.values) {
        expect(
          tester.getRect(_flameCell(state)).center.dx,
          moreOrLessEquals(preview.left - half),
          reason: state.name,
        );
      }
      for (final p in RecordSharePalette.values) {
        expect(
          tester.getRect(_paletteCell(p)).center.dx,
          moreOrLessEquals(preview.right + half),
          reason: p.label,
        );
      }
      handle.dispose();
    });

    testWidgets('모은 불꽃이와 바탕색을 누르면 미리보기가 바뀌고 바뀐 꾸밈을 알린다', (tester) async {
      final handle = tester.ensureSemantics();
      final changes = <RecordShareStyle>[];
      await _open(
        tester,
        send: _send,
        decor: decor(onChanged: changes.add),
      );
      expect(_previewStyle(tester), RecordShareStyle.standard);

      await tester.tap(_flameCell(FlameState.reached));
      await tester.pumpAndSettle();
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      const picked = RecordShareStyle(
        palette: RecordSharePalette.pink,
        flame: FlameState.reached,
      );
      expect(_previewStyle(tester), picked);
      expect(changes, [
        const RecordShareStyle(flame: FlameState.reached),
        picked,
      ]);

      // 이미 고른 칸을 다시 눌러도 알리지 않는다.
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      expect(changes, hasLength(2));
      handle.dispose();
    });

    testWidgets('처음 열면 맨 위 칸 자라는 중이 골라져 있고, 바로 아래 기본 불꽃이도 늘 '
        '고를 수 있다', (tester) async {
      final handle = tester.ensureSemantics();
      final changes = <RecordShareStyle>[];
      await _open(
        tester,
        send: _send,
        decor: decor(
          collected: FlameState.values.toSet(),
          onChanged: changes.add,
        ),
      );
      final plain = _costumeCell(FlameCostume.plain);
      expect(_previewStyle(tester), RecordShareStyle.standard);
      final growing = _flameCell(FlameState.growing);
      expect(
        tester.getRect(growing).top,
        moreOrLessEquals(tester.getRect(_flameWindow).top),
      );
      expect(
        tester.getSemantics(growing).flagsCollection.isSelected.toBoolOrNull(),
        isTrue,
      );
      expect(
        tester.getRect(plain).top,
        greaterThan(tester.getRect(growing).bottom),
      );

      await tester.tap(plain);
      await tester.pumpAndSettle();
      const picked = RecordShareStyle(costume: FlameCostume.plain);
      expect(_previewStyle(tester), picked);
      expect(changes, [picked]);
      expect(
        tester.getSemantics(plain).flagsCollection.isSelected.toBoolOrNull(),
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('기억해 둔 기본 불꽃이는 도감을 읽기 전이어도 그대로 연다', (tester) async {
      const plain = RecordShareStyle(
        palette: RecordSharePalette.mint,
        costume: FlameCostume.plain,
      );
      await _open(
        tester,
        send: _send,
        decor: decor(collected: const {}, initial: plain),
      );
      expect(_previewStyle(tester), plain);
    });

    testWidgets('모은 불꽃이만 칸으로 놓고(기본·자라는 중은 늘 있다) 못 모은 칸은 없다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester, send: _send, decor: decor());
      expect(_pickerFlames, findsNWidgets(4));
      for (final state in [FlameState.started, FlameState.over]) {
        expect(_flameCell(state), findsNothing, reason: state.name);
      }
      expect(_flameCell(FlameState.missedYesterday), findsNothing);

      // 자라는 중, 기본 불꽃이 다음에 도감 순서(졸린 → 완성한)로 위에서 아래로,
      // 5.5칸이 창에 딱 들 만큼 벌려 놓인다.
      final cells = [
        tester.getRect(_flameCell(FlameState.growing)),
        tester.getRect(_costumeCell(FlameCostume.plain)),
        for (final state in [FlameState.beforeRecord, FlameState.reached])
          tester.getRect(_flameCell(state)),
      ];
      for (var i = 1; i < cells.length; i++) {
        expect(
          cells[i].top - cells[i - 1].bottom,
          moreOrLessEquals((_windowHeight - 48 * 5.5) / 5),
        );
      }

      // 옅게 그린 칸이 없고, 모두 밤색 원 위의 크기 고정 그림이다. 얼굴 선은
      // 화면 최소 굵기 없이 시안 비율로 긋는다(작은 칸에서 얼굴이 진해지지 않게).
      expect(
        find.ancestor(of: _pickerFlames.first, matching: find.byType(Opacity)),
        findsNothing,
      );
      for (final mascot in tester.widgetList<FlameMascot>(_pickerFlames)) {
        expect(mascot.fixedBodySize, isTrue);
        expect(mascot.proportionalLines, isTrue);
        expect(mascot.onLightSurface, isFalse);
      }
      handle.dispose();
    });

    testWidgets('모은 비밀의 불꽃이는 오늘의 불꽃이 뒤에 차림 그대로 놓이고, 누르면 '
        '미리보기가 그 차림으로 바뀌고 차림을 기억한다', (tester) async {
      final handle = tester.ensureSemantics();
      final changes = <RecordShareStyle>[];
      await _open(
        tester,
        send: _send,
        decor: decor(
          costumes: const {FlameCostume.santa},
          onChanged: changes.add,
        ),
      );
      expect(_costumeCell(FlameCostume.santa), findsOneWidget);
      expect(_costumeCell(FlameCostume.snow), findsNothing);
      expect(
        tester.getRect(_costumeCell(FlameCostume.santa)).top,
        greaterThan(tester.getRect(_flameCell(FlameState.reached)).bottom),
      );
      // 칸에는 밤색 원 위 차림 그대로(밝은 바탕 가장자리 없이) 그린다.
      final mascot = tester.widget<FlameMascot>(
        find.byWidgetPredicate(
          (w) =>
              w is FlameMascot &&
              w.costume == FlameCostume.santa &&
              w.height == AppSizes.sharePickerMascotHeight,
        ),
      );
      expect(mascot.onLightSurface, isFalse);
      expect(mascot.proportionalLines, isTrue);

      await tester.tap(_costumeCell(FlameCostume.santa));
      await tester.pumpAndSettle();
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      const santa = RecordShareStyle(
        palette: RecordSharePalette.pink,
        costume: FlameCostume.santa,
      );
      expect(_previewStyle(tester), santa);
      expect(changes, [
        const RecordShareStyle(costume: FlameCostume.santa),
        santa,
      ]);
      expect(
        tester
            .getSemantics(_costumeCell(FlameCostume.santa))
            .flagsCollection
            .isSelected
            .toBoolOrNull(),
        isTrue,
      );

      // 상태 불꽃이를 고르면 차림을 벗는다.
      await tester.tap(_flameCell(FlameState.reached));
      await tester.pumpAndSettle();
      expect(
        _previewStyle(tester),
        const RecordShareStyle(
          palette: RecordSharePalette.pink,
          flame: FlameState.reached,
        ),
      );
      handle.dispose();
    });

    testWidgets('칸 줄이 창보다 길면 위아래로 스크롤되고, 열 때 고른 칸이 창 안에 보인다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        send: _send,
        decor: decor(
          collected: FlameState.values.toSet(),
          costumes: FlameCostume.values.toSet(),
          initial: const RecordShareStyle(costume: FlameCostume.snow),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_pickerFlames, findsNWidgets(9));
      final window = tester.getRect(_flameWindow);
      expect(window.height, _windowHeight);
      // 맨 아래 눈 맞은 불꽃이까지 스크롤해 두어 창 안에 보인다.
      final snow = tester.getRect(_costumeCell(FlameCostume.snow));
      expect(snow.top, greaterThanOrEqualTo(window.top - 0.01));
      expect(snow.bottom, lessThanOrEqualTo(window.bottom + 0.01));
      expect(
        tester.getRect(_flameCell(FlameState.growing)).top,
        lessThan(window.top),
      );

      // 끌어 내리면 맨 위 칸이 창 안으로 돌아온다.
      await tester.drag(_flameWindow, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(_flameCell(FlameState.growing)).top,
        moreOrLessEquals(window.top),
      );
      handle.dispose();
    });

    testWidgets('열 때 가운데쯤 칸을 골라 두었으면 그 칸이 창 가운데 온다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        send: _send,
        decor: decor(
          collected: FlameState.values.toSet(),
          costumes: FlameCostume.values.toSet(),
          initial: const RecordShareStyle(flame: FlameState.over),
        ),
      );
      final window = tester.getRect(_flameWindow);
      expect(
        tester.getRect(_flameCell(FlameState.over)).center.dy,
        moreOrLessEquals(window.center.dy),
      );
      handle.dispose();
    });

    testWidgets('기억해 둔 차림을 못 모았으면 자라는 중으로 연다', (tester) async {
      await _open(
        tester,
        send: _send,
        decor: decor(
          initial: const RecordShareStyle(
            palette: RecordSharePalette.sky,
            costume: FlameCostume.snow,
          ),
        ),
      );
      expect(
        _previewStyle(tester),
        const RecordShareStyle(palette: RecordSharePalette.sky),
      );
    });

    testWidgets('기억해 둔 꾸밈으로 열고, 그 불꽃이를 못 모았으면 불꽃이만 자라는 중으로 연다', (tester) async {
      await _open(
        tester,
        send: _send,
        decor: decor(
          initial: const RecordShareStyle(
            palette: RecordSharePalette.sky,
            flame: FlameState.reached,
          ),
        ),
      );
      expect(
        _previewStyle(tester),
        const RecordShareStyle(
          palette: RecordSharePalette.sky,
          flame: FlameState.reached,
        ),
      );
      Navigator.of(tester.element(find.byType(RecordShareImage))).pop();
      await tester.pumpAndSettle();

      await _open(
        tester,
        send: _send,
        decor: decor(
          initial: const RecordShareStyle(
            palette: RecordSharePalette.mint,
            flame: FlameState.missedYesterday,
          ),
        ),
      );
      expect(
        _previewStyle(tester),
        const RecordShareStyle(palette: RecordSharePalette.mint),
      );
    });

    testWidgets('기억해 둔 불꽃이를 못 고르는 채로 열어도(도감을 읽기 전 등) 바탕색만 바꾸면 '
        '기억해 둔 불꽃이를 지우지 않는다', (tester) async {
      final handle = tester.ensureSemantics();
      final changes = <RecordShareStyle>[];
      await _open(
        tester,
        send: _send,
        decor: decor(
          initial: const RecordShareStyle(
            palette: RecordSharePalette.mint,
            flame: FlameState.missedYesterday,
          ),
          onChanged: changes.add,
        ),
      );
      await _tapPalette(tester, RecordSharePalette.sky);
      await tester.pumpAndSettle();
      expect(
        _previewStyle(tester),
        const RecordShareStyle(palette: RecordSharePalette.sky),
      );
      expect(
        changes.last,
        const RecordShareStyle(
          palette: RecordSharePalette.sky,
          flame: FlameState.missedYesterday,
        ),
      );

      // 불꽃이를 직접 고르면 그때부터 고른 불꽃이를 기억한다(자라는 중 포함).
      await tester.tap(_flameCell(FlameState.reached));
      await tester.pumpAndSettle();
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      await tester.tap(_flameCell(FlameState.growing));
      await tester.pumpAndSettle();
      expect(changes, [
        const RecordShareStyle(
          palette: RecordSharePalette.sky,
          flame: FlameState.missedYesterday,
        ),
        const RecordShareStyle(
          palette: RecordSharePalette.sky,
          flame: FlameState.reached,
        ),
        const RecordShareStyle(
          palette: RecordSharePalette.pink,
          flame: FlameState.reached,
        ),
        const RecordShareStyle(palette: RecordSharePalette.pink),
      ]);
      handle.dispose();
    });

    testWidgets('공유하면 고른 꾸밈 그대로 찍고, 만드는 동안은 칸을 바꿀 수 없다', (tester) async {
      final handle = tester.ensureSemantics();
      final gate = Completer<bool>();
      RecordShareStyle? captured;
      await _open(
        tester,
        decor: decor(),
        capture: (key) async {
          captured = tester
              .widget<RecordShareImage>(
                find.descendant(
                  of: find.byKey(key),
                  matching: find.byType(RecordShareImage),
                ),
              )
              .style;
          return _fakePng;
        },
        send: (_, {required fileName, origin}) => gate.future,
      );
      await _tapPalette(tester, RecordSharePalette.winterGreen);
      await tester.pumpAndSettle();
      await tester.tap(find.text('이미지 공유하기'));
      await tester.pump();
      await tester.pump();
      expect(
        captured,
        const RecordShareStyle(palette: RecordSharePalette.winterGreen),
      );

      await _tapPalette(tester, RecordSharePalette.mint);
      await tester.tap(_flameCell(FlameState.reached));
      await tester.pump();
      expect(
        _previewStyle(tester),
        const RecordShareStyle(palette: RecordSharePalette.winterGreen),
      );
      // 읽기 도구에도 지금은 누를 수 없다고 알린다.
      bool? enabled(Finder cell) =>
          tester.getSemantics(cell).flagsCollection.isEnabled.toBoolOrNull();
      expect(enabled(_paletteCell(RecordSharePalette.mint)), isFalse);
      expect(enabled(_flameCell(FlameState.reached)), isFalse);

      gate.complete(false);
      await tester.pumpAndSettle();
      expect(enabled(_paletteCell(RecordSharePalette.mint)), isTrue);
      expect(enabled(_flameCell(FlameState.reached)), isTrue);
      handle.dispose();
    });

    testWidgets('읽기 도구: 불꽃이 칸은 도감 이름, 바탕색 칸은 색 이름으로 읽히고 고른 칸을 '
        '알린다', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester, send: _send, decor: decor());
      final growing = tester.getSemantics(_flameCell(FlameState.growing));
      expect(growing.flagsCollection.isButton, isTrue);
      expect(growing.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(growing.flagsCollection.isEnabled.toBoolOrNull(), isTrue);
      expect(growing.hint, isEmpty);
      final reached = tester.getSemantics(_flameCell(FlameState.reached));
      expect(reached.flagsCollection.isEnabled.toBoolOrNull(), isTrue);
      expect(reached.flagsCollection.isSelected.toBoolOrNull(), isFalse);
      final night = tester.getSemantics(_paletteCell(RecordSharePalette.night));
      expect(night.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(night.flagsCollection.isEnabled.toBoolOrNull(), isTrue);
      expect(
        tester
            .getSemantics(_paletteCell(RecordSharePalette.winterBurgundy))
            .flagsCollection
            .isSelected
            .toBoolOrNull(),
        isFalse,
      );
      handle.dispose();
    });
  });

  group('loadRecordShareDecor', () {
    /// 완성한 불꽃이와 산타 불꽃이만 모은 도감.
    final dex = FlameDexSnapshot(
      entries: [
        for (final b in FlameBadge.all)
          FlameDexEntry(
            badge: b,
            progress: 1,
            earnedOn:
                b.state == FlameState.reached || b.secret == FlameSecret.santa
                ? DateTime(2026, 8, 1)
                : null,
          ),
      ],
      recordedDays: 3,
    );

    test('도감 장부에서 모은 불꽃이와 이 계정에 기억해 둔 꾸밈으로 열고, 바꾸면 '
        '그 계정에 기억한다', () async {
      SharedPreferences.setMockInitialValues({
        recordShareStylePrefKey('u1'): 'pink,reached',
      });
      final decor = await loadRecordShareDecor(dex: dex, uid: 'u1');
      expect(decor.collected, {FlameState.reached});
      expect(decor.costumes, {FlameCostume.santa});
      expect(
        decor.initial,
        const RecordShareStyle(
          palette: RecordSharePalette.pink,
          flame: FlameState.reached,
        ),
      );

      const next = RecordShareStyle(palette: RecordSharePalette.sky);
      decor.onChanged!(next);
      await Future<void>.delayed(Duration.zero);
      expect(await loadRecordShareStyle('u1'), next);
      expect(await loadRecordShareStyle('u2'), RecordShareStyle.standard);
    });

    test('도감이 아직 없으면 모은 불꽃이가 없고, 로그인 전이면 기본 꾸밈으로 열고 '
        '기억하지 않는다', () async {
      SharedPreferences.setMockInitialValues({
        recordShareStylePrefKey('u1'): 'pink,reached',
      });
      final noDex = await loadRecordShareDecor(dex: null, uid: 'u1');
      expect(noDex.collected, isEmpty);
      expect(noDex.costumes, isEmpty);
      expect(noDex.initial.palette, RecordSharePalette.pink);

      final guest = await loadRecordShareDecor(dex: dex, uid: null);
      expect(guest.initial, RecordShareStyle.standard);
      expect(guest.onChanged, isNull);
    });

    test('계절 그림은 기기에 받아 둔 Remote Config 값을 따르고, 읽지 못하면 끈다', () async {
      SharedPreferences.setMockInitialValues({});
      for (final on in [
        {RecordShareArt.snowDay, RecordShareArt.newYear2027},
        <RecordShareArt>{},
      ]) {
        final decor = await loadRecordShareDecor(
          dex: dex,
          uid: 'u1',
          readArts: () async => on,
        );
        expect(decor.arts, on);
      }
      // 기본 읽기: 테스트에는 Firebase 가 없어 읽지 못하므로 끈다.
      expect((await loadRecordShareDecor(dex: dex, uid: 'u1')).arts, isEmpty);
    });
  });

  group('무료 사용자 미리 꾸며보기', () {
    Finder copy(String text) =>
        find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == text);
    bool watermark(WidgetTester tester) => tester
        .widget<RecordShareImage>(find.byType(RecordShareImage))
        .watermark;
    const free = RecordShareDecor(collected: {FlameState.reached});

    /// 기본 그림이면 무료로 공유하고, 꾸며본 모습이면 구독을 권하는지.
    void expectLocked(WidgetTester tester, {required bool locked}) {
      expect(watermark(tester), locked);
      expect(
        copy(recordShareSubscribeCopy),
        locked ? findsOneWidget : findsNothing,
      );
      expect(copy(recordShareTryCopy), locked ? findsNothing : findsOneWidget);
      expect(
        find.text(recordShareSubscribeLabel),
        locked ? findsOneWidget : findsNothing,
      );
      expect(find.text('이미지 공유하기'), locked ? findsNothing : findsOneWidget);
    }

    testWidgets('구독을 열 수 없는 기기에는 칸도 안내도 워터마크도 없다', (tester) async {
      await _open(tester, send: _send);
      expect(_pickerFlames, findsNothing);
      expect(copy(recordShareTryCopy), findsNothing);
      expect(watermark(tester), isFalse);
      expect(find.text('이미지 공유하기'), findsOneWidget);
    });

    testWidgets('구독자에게는 안내도 워터마크도 없다', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, send: _send, decor: free);
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      expect(watermark(tester), isFalse);
      expect(copy(recordShareTryCopy), findsNothing);
      expect(copy(recordShareSubscribeCopy), findsNothing);
      expect(find.text('이미지 공유하기'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('색이나 불꽃이를 바꾸면 바로 입혀지고 잠기며, 기본으로 돌리면 풀린다', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(
        tester,
        send: _send,
        decor: free,
        onUnlock: (_) async => null,
      );
      expect(tester.takeException(), isNull);
      expectLocked(tester, locked: false);
      // 못 모은 불꽃이는 보이지 않는다(기본 + 자라는 중 + 모은 하나).
      expect(_pickerFlames, findsNWidgets(3));
      final sheet = tester.getRect(find.byType(BottomSheet));

      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      expect(_previewStyle(tester).palette, RecordSharePalette.pink);
      expectLocked(tester, locked: true);
      // 안내 문구가 바뀌어도 시트는 그대로 있다.
      expect(tester.getRect(find.byType(BottomSheet)), sheet);

      await _tapPalette(tester, RecordSharePalette.night);
      await tester.pumpAndSettle();
      expectLocked(tester, locked: false);

      await tester.tap(_flameCell(FlameState.reached));
      await tester.pumpAndSettle();
      expect(_previewStyle(tester).flame, FlameState.reached);
      expectLocked(tester, locked: true);

      // 밤 바탕의 기본 불꽃이도 무료다. 색까지 바꾸면 잠긴다.
      await tester.tap(_costumeCell(FlameCostume.plain));
      await tester.pumpAndSettle();
      expect(_previewStyle(tester).costume, FlameCostume.plain);
      expectLocked(tester, locked: false);
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      expectLocked(tester, locked: true);
      semantics.dispose();
    });

    testWidgets('기본 그림은 무료로 공유하고, 꾸민 이미지는 찍지 않고 구독 화면을 부른다', (tester) async {
      final semantics = tester.ensureSemantics();
      var captures = 0;
      var unlocks = 0;
      await _open(
        tester,
        // 공유 창을 그냥 닫아 시트를 남긴다.
        send: (_, {required fileName, origin}) async => false,
        capture: (_) async {
          captures++;
          return _fakePng;
        },
        decor: free,
        onUnlock: (_) async {
          unlocks++;
          return null;
        },
      );
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect((captures, unlocks), (1, 0));

      await _tapPalette(tester, RecordSharePalette.mint);
      await tester.pumpAndSettle();
      await tester.tap(find.text(recordShareSubscribeLabel));
      await tester.pumpAndSettle();
      expect((captures, unlocks), (1, 1));
      // 구독하지 않고 돌아오면 꾸며본 모습 그대로 잠겨 있다.
      expect(_previewStyle(tester).palette, RecordSharePalette.mint);
      expectLocked(tester, locked: true);
      semantics.dispose();
    });

    testWidgets('기본 불꽃이로 꾸미고 구독해도 그대로 남고 기억한다', (tester) async {
      final semantics = tester.ensureSemantics();
      final saved = <RecordShareStyle>[];
      await _open(
        tester,
        send: _send,
        decor: free,
        onUnlock: (_) async =>
            RecordShareDecor(collected: const {}, onChanged: saved.add),
      );
      await tester.tap(_costumeCell(FlameCostume.plain));
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      await tester.tap(find.text(recordShareSubscribeLabel));
      await tester.pumpAndSettle();
      const picked = RecordShareStyle(
        palette: RecordSharePalette.pink,
        costume: FlameCostume.plain,
      );
      expect(_previewStyle(tester), picked);
      expect(saved, [picked]);
      expect(watermark(tester), isFalse);
      semantics.dispose();
    });

    testWidgets('구독하고 돌아오면 고른 꾸밈 그대로 기억하고 공유할 수 있다', (tester) async {
      final semantics = tester.ensureSemantics();
      final unlock = Completer<RecordShareDecor?>();
      final saved = <RecordShareStyle>[];
      var calls = 0;
      var captures = 0;
      await _open(
        tester,
        send: _send,
        capture: (_) async {
          captures++;
          return _fakePng;
        },
        decor: free,
        onUnlock: (_) {
          calls++;
          return unlock.future;
        },
      );
      await tester.tap(_flameCell(FlameState.reached));
      await _tapPalette(tester, RecordSharePalette.pink);
      await tester.pumpAndSettle();
      await tester.tap(find.text(recordShareSubscribeLabel));
      await tester.pump();
      // 구독 화면이 열려 있는 동안 다시 눌러도 한 번만 부른다.
      await tester.tap(find.text(recordShareSubscribeLabel));
      await tester.pump();
      expect(calls, 1);

      unlock.complete(
        RecordShareDecor(
          collected: const {FlameState.reached},
          // 예전에 구독했을 때 기억한 꾸밈보다 방금 고른 것이 먼저다.
          initial: const RecordShareStyle(palette: RecordSharePalette.mint),
          onChanged: saved.add,
        ),
      );
      await tester.pumpAndSettle();
      const picked = RecordShareStyle(
        flame: FlameState.reached,
        palette: RecordSharePalette.pink,
      );
      expect(_previewStyle(tester), picked);
      expect(saved, [picked]);
      expect(watermark(tester), isFalse);
      expect(copy(recordShareTryCopy), findsNothing);
      expect(copy(recordShareSubscribeCopy), findsNothing);

      await tester.tap(find.text('이미지 공유하기'));
      await tester.pumpAndSettle();
      expect(captures, 1);
      expect(find.byType(BottomSheet), findsNothing);
      semantics.dispose();
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배에서도 안내와 버튼이 넘치지 않는다', (tester) async {
        final semantics = tester.ensureSemantics();
        await _open(
          tester,
          send: _send,
          textScale: scale,
          decor: free,
          onUnlock: (_) async => null,
        );
        await tester.tap(_flameCell(FlameState.reached));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(copy(recordShareSubscribeCopy)).bottom,
          lessThan(tester.getRect(find.text('전체 화면')).top),
        );
        semantics.dispose();
      });
    }
  });
}
