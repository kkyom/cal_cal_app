import 'dart:typed_data';

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/record_share_image.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 기록 탭 공유 이미지: 담는 것, 크기, PNG 로 찍기.

/// 이미지 아래 이름 줄: 앱 이름 + 설명.
const _footer = '$appName $appTagline';

/// 2026년 8월(6주짜리 달). 1~[days]일을 달성·근접·기록만으로 돌려 가며 기록했다.
MonthRecordSummary _august(int days) => MonthRecordSummary.of(
  DateTime(2026, 8),
  markKindFor: (d) => d.day > days
      ? FlameMarkKind.empty
      : const [
          FlameMarkKind.big,
          FlameMarkKind.small,
          FlameMarkKind.ember,
        ][d.day % 3],
  today: DateTime(2026, 12, 14),
);

/// 화면보다 큰 이미지를 시트의 미리보기처럼 절반으로 줄여 띄운다.
Widget _app(
  MonthRecordSummary summary,
  RecordShareShape shape, {
  Key? boundaryKey,
  double textScale = 1,
}) {
  final size = shape.logicalSize;
  return MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale), boldText: true),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: size.width / 2,
          height: size.height / 2,
          child: FittedBox(
            child: RepaintBoundary(
              key: boundaryKey,
              child: RecordShareImage(summary: summary, shape: shape),
            ),
          ),
        ),
      ),
    ),
  );
}

/// PNG 머리(IHDR)에 적힌 가로·세로 픽셀 수.
Size _pngSize(Uint8List png) {
  final data = ByteData.sublistView(png);
  return Size(data.getUint32(16).toDouble(), data.getUint32(20).toDouble());
}

void main() {
  for (final shape in RecordShareShape.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('${shape.label}: 6주짜리 달도 넘치지 않고 크기가 고정이다(글자 $scale배)', (
        tester,
      ) async {
        await tester.pumpWidget(_app(_august(31), shape, textScale: scale));
        expect(tester.takeException(), isNull);
        // 기기 글자 크기와 무관하게 논리 크기가 같다.
        expect(
          tester.getSize(find.byType(RecordShareImage)),
          shape.logicalSize,
        );
        // 글자가 두 배로 커졌다면 한 줄 높이가 글자 크기의 두 배를 넘는다.
        expect(
          tester.getSize(find.text(_footer, findRichText: true)).height,
          lessThan(AppFontSize.small * 2),
        );
      });
    }
  }

  testWidgets('스토리용: 달·기록한 날·종류별 일수·불꽃이 말풍선·앱 이름을 담는다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    expect(find.text('2026년 8월'), findsOneWidget);
    expect(find.text('기록한 날 31일', findRichText: true), findsOneWidget);
    // 3으로 나눈 나머지 0(달성) 10일, 1(근접) 11일, 2(기록만) 10일.
    expect(find.text('달성 10', findRichText: true), findsOneWidget);
    expect(find.text('근접 11', findRichText: true), findsOneWidget);
    expect(find.text('기록만 10', findRichText: true), findsOneWidget);
    expect(find.text('8월도 잘 탔다!'), findsOneWidget);
    expect(find.text(_footer, findRichText: true), findsOneWidget);
    expect(find.byType(FlameMascot), findsOneWidget);
    // 요일 줄은 일요일부터.
    expect(
      tester.getRect(find.text('일')).left,
      lessThan(tester.getRect(find.text('월')).left),
    );
    // 날짜 31칸 + 범례 3칸.
    expect(find.byType(FlameMark), findsNWidgets(31 + 3));
  });

  testWidgets('기록 없는 날은 표시도 숫자도 드러내지 않는다', (tester) async {
    await tester.pumpWidget(_app(_august(3), RecordShareShape.story));
    // 기록한 3일 + 범례(하루라도 있는 종류만).
    expect(find.byType(FlameMark), findsNWidgets(3 + 3));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is FlameMark &&
            (w.kind == FlameMarkKind.empty || w.kind == FlameMarkKind.blank),
      ),
      findsNothing,
    );
    expect(find.textContaining('기록 없', findRichText: true), findsNothing);
    expect(find.textContaining('/31', findRichText: true), findsNothing);
    expect(find.textContaining('%', findRichText: true), findsNothing);
    expect(find.textContaining('kcal', findRichText: true), findsNothing);
    // 적은 달은 다짐하는 문구.
    expect(find.text('이제 진짜 불 붙인다'), findsOneWidget);
  });

  testWidgets('범례는 하루도 없는 종류를 뺀다', (tester) async {
    final summary = MonthRecordSummary.of(
      DateTime(2026, 8),
      markKindFor: (d) => d.day <= 9 ? FlameMarkKind.big : FlameMarkKind.empty,
      today: DateTime(2026, 12, 14),
    );
    await tester.pumpWidget(_app(summary, RecordShareShape.story));
    expect(find.text('달성 9', findRichText: true), findsOneWidget);
    expect(find.textContaining('근접', findRichText: true), findsNothing);
    expect(find.textContaining('기록만', findRichText: true), findsNothing);
  });

  testWidgets('게시물용: 불꽃이는 카드 머리로 들어가고 말풍선은 뺀다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.post));
    expect(tester.takeException(), isNull);
    expect(find.byType(FlameMascot), findsOneWidget);
    expect(find.text('8월도 잘 탔다!'), findsNothing);
    expect(find.text('2026년 8월'), findsOneWidget);
    expect(find.text('기록한 날 31일', findRichText: true), findsOneWidget);
    expect(find.text(_footer, findRichText: true), findsOneWidget);
  });

  testWidgets('스토리용: 내용이 위아래 안전 영역 안에 든다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    final image = tester.getRect(find.byType(RecordShareImage));
    // 화면에는 절반으로 줄어 있다.
    const inset = AppSizes.shareStorySafeInset / 2;
    final mascot = tester.getRect(find.byType(FlameMascot));
    final name = tester.getRect(find.text(_footer, findRichText: true));
    expect(mascot.top, greaterThanOrEqualTo(image.top + inset - 0.01));
    expect(name.bottom, lessThanOrEqualTo(image.bottom - inset + 0.01));
  });

  testWidgets('스토리용: 말풍선은 불꽃이 얼굴(눈높이) 옆에 온다', (tester) async {
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    final mascot = tester.getRect(find.byType(FlameMascot));
    final bubble = tester.getRect(find.text('8월도 잘 탔다!'));
    // growing 불꽃이의 눈은 그림 상자(136×120)에서 y 88.21 이다.
    final eyeY = mascot.top + mascot.height * 88.21 / 120;
    expect(bubble.center.dy, moreOrLessEquals(eyeY, epsilon: 0.5));
    // 상자 가운데(머리 위 불길)보다 아래다.
    expect(bubble.center.dy, greaterThan(mascot.center.dy));
    expect(bubble.left, greaterThan(mascot.right));
  });

  testWidgets('읽기 도구에는 이미지 속 글자를 낱낱이 읽히지 않는다', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_august(31), RecordShareShape.story));
    expect(find.bySemanticsLabel(RegExp('8월')), findsNothing);
    handle.dispose();
  });

  for (final (shape, pixels) in [
    (RecordShareShape.story, const Size(1080, 1920)),
    (RecordShareShape.post, const Size(1080, 1350)),
  ]) {
    testWidgets('${shape.label}: 줄여 보이고 있어도 ${pixels.width.toInt()}×'
        '${pixels.height.toInt()} PNG 로 찍힌다', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(_app(_august(31), shape, boundaryKey: key));
      final png = await tester.runAsync(() => captureRecordShareImage(key));
      expect(png, isNotNull);
      // PNG 서명.
      expect(png!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(_pngSize(png), pixels);
    });
  }

  testWidgets('그려지지 않은 자리를 찍으려 하면 오류를 낸다', (tester) async {
    await tester.pumpWidget(const SizedBox());
    await expectLater(captureRecordShareImage(GlobalKey()), throwsStateError);
  });
}
