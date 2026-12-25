import 'dart:async';

import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/notice.dart';
import 'package:cal_cal_app/notice_screen.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_analytics.dart';

/// 공지사항 화면(Figma 36절 C): 피드, 더 보기·접기, 새 글 점, 빈 상태·오류.

const String _longBody =
    '홈 식단 기록의 아침, 점심, 저녁, 간식 아이콘을 더 크고 또렷하게 바꿨어요. '
    '사진으로 기록 배너의 카메라도 함께 커졌어요. 앱을 최신 버전으로 업데이트하면 '
    '바로 볼 수 있어요. 바뀐 모양이 어색하면 설정의 문의하기로 알려주세요.';

final Notice _long = Notice(
  id: 'long',
  title: '식사 아이콘이 새로워졌어요',
  body: _longBody,
  publishedAt: DateTime(2026, 12, 19),
  linkLabel: '업데이트하러 가기',
  link: NoticeLink.parse('https://example.com/update'),
);

final Notice _short = Notice(
  id: 'short',
  title: '이용약관이 바뀌어요',
  body: '새 약관이 적용돼요.',
  publishedAt: DateTime(2026, 12, 12),
  linkLabel: '약관 보기',
  link: NoticeLink.parse('app:terms'),
);

Future<void> _pump(
  WidgetTester tester, {
  required Future<List<Notice>> Function() load,
  DateTime? lastSeen,
  List<List<Notice>>? seen,
  List<NoticeLink>? opened,
  double width = 360,
  double textScale = 1,
  bool boldText = false,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(
          textScaler: TextScaler.linear(textScale),
          boldText: boldText,
        ),
        child: child!,
      ),
      home: NoticeScreen(
        load: load,
        lastSeenAt: () async => lastSeen,
        markSeen: (notices) async => seen?.add(notices),
        openLink: (link) => opened?.add(link),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 화면에 그려진 본문 글자(줄바꿈 묶음 문자를 걷어 낸 것).
String _bodyText(WidgetTester tester, String startsWith) {
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final plain = keepAllPlain(
      text.data ?? text.textSpan?.toPlainText() ?? '',
    );
    if (plain.startsWith(startsWith)) return plain;
  }
  fail('"$startsWith"로 시작하는 글이 없다');
}

void main() {
  testWidgets('구독 화면 링크로 열면 notice 로 센다', (tester) async {
    final analytics = FakeAnalytics.install();
    final notice = Notice(
      id: 'paywall',
      title: '구독을 시작했어요',
      body: '짧은 글',
      publishedAt: DateTime(2026, 12, 19),
      linkLabel: '구독 살펴보기',
      link: const NoticeAppLink(NoticeAppTarget.paywall),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NoticeScreen(
          load: () async => [notice],
          lastSeenAt: () async => null,
          markSeen: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('구독 살펴보기'));
    await tester.pumpAndSettle();

    expect(find.byType(PaywallScreen), findsOneWidget);
    expect(analytics.named('paywall_opened'), [
      {'from': 'notice'},
    ]);
  });

  testWidgets('글마다 이름·날짜·제목을 보이고, 연 글은 읽음으로 남긴다', (tester) async {
    final seen = <List<Notice>>[];
    await _pump(tester, load: () async => [_long, _short], seen: seen);

    expect(find.text('공지사항'), findsOneWidget);
    expect(find.text('먹든말든'), findsNWidgets(2));
    expect(find.text('2026.12.19'), findsOneWidget);
    expect(find.text('2026.12.12'), findsOneWidget);
    expect(find.text(keepAll('식사 아이콘이 새로워졌어요')), findsOneWidget);
    // 프로필 그림: 원 크기는 그대로, 불꽃이는 시안(36절) 크기로 원에 가득.
    expect(find.byType(FlameMascot), findsNWidgets(2));
    final mascot = find.byType(FlameMascot).first;
    expect(tester.getSize(mascot).height, AppSizes.noticeAvatarMascot);
    // 몸통이 상자 바닥에 붙어 있으니 상자를 올려 몸통 가운데를 원 가운데에 둔다.
    final circle = find
        .ancestor(of: mascot, matching: find.byType(Container))
        .first;
    expect(tester.getSize(circle), const Size.square(AppSizes.noticeAvatar));
    expect(
      tester.getCenter(mascot).dy,
      moreOrLessEquals(
        tester.getCenter(circle).dy -
            FlameMascot.bodyCenterOffset(
              FlameState.growing,
              AppSizes.noticeAvatarMascot,
            ),
      ),
    );
    expect(seen.single, [_long, _short]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('긴 글은 세 줄 뒤 더 보기로 접고, 누르면 펼치고, 다시 누르면 접는다', (tester) async {
    await _pump(tester, load: () async => [_long, _short]);

    final collapsed = _bodyText(tester, '홈 식단');
    expect(collapsed, endsWith('… 더 보기'));
    expect(collapsed.length, lessThan(_longBody.length));
    expect(find.text('접기'), findsNothing);
    // 접힌 긴 글의 글자 버튼은 펼쳐야 보인다. 짧은 글은 바로 보인다.
    expect(find.text('업데이트하러 가기'), findsNothing);
    expect(find.text('약관 보기'), findsOneWidget);

    await tester.tap(find.text(keepAll('식사 아이콘이 새로워졌어요')));
    await tester.pumpAndSettle();
    expect(_bodyText(tester, '홈 식단'), keepAllPlain(keepAll(_longBody)));
    expect(find.text('접기'), findsOneWidget);
    expect(find.text('업데이트하러 가기'), findsOneWidget);

    await tester.tap(find.text(keepAll('식사 아이콘이 새로워졌어요')));
    await tester.pumpAndSettle();
    expect(_bodyText(tester, '홈 식단'), endsWith('… 더 보기'));
    expect(find.text('접기'), findsNothing);
  });

  testWidgets('접힌 본문은 폭과 글자 크기가 달라도 세 줄을 넘지 않는다', (tester) async {
    for (final (width, scale, bold) in [
      (320.0, 1.0, false),
      (360.0, 1.3, false),
      (430.0, 2.0, false),
      (320.0, 1.0, true),
      (360.0, 1.3, true),
    ]) {
      await _pump(
        tester,
        load: () async => [_long],
        width: width,
        textScale: scale,
        boldText: bold,
      );
      final rich = tester.widget<Text>(
        find.byWidgetPredicate(
          (w) => w is Text && w.textSpan != null && w.semanticsLabel == _longBody,
        ),
      );
      final box = tester.renderObject<RenderBox>(find.byWidget(rich));
      final lineHeight =
          AppFontSize.small * AppLineHeight.relaxed * scale;
      expect(
        box.size.height,
        lessThanOrEqualTo(lineHeight * NoticePost.collapsedLines + 1),
        reason: '폭 $width, 글자 $scale배, 굵게 $bold',
      );
      expect(tester.takeException(), isNull, reason: '폭 $width, 글자 $scale배, 굵게 $bold');
    }
  });

  testWidgets('짧은 글은 더 보기 없이 다 보이고 눌러도 그대로다', (tester) async {
    await _pump(tester, load: () async => [_short]);
    expect(_bodyText(tester, '새 약관'), '새 약관이 적용돼요.');
    await tester.tap(find.text(keepAll('이용약관이 바뀌어요')));
    await tester.pumpAndSettle();
    expect(find.text('접기'), findsNothing);
  });

  testWidgets('글자 버튼을 누르면 글이 접히지 않고 링크만 연다', (tester) async {
    final opened = <NoticeLink>[];
    await _pump(tester, load: () async => [_long], opened: opened);
    await tester.tap(find.text(keepAll('식사 아이콘이 새로워졌어요')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('업데이트하러 가기'));
    await tester.pumpAndSettle();
    expect(opened.single, isA<NoticeWebLink>());
    expect(find.text('접기'), findsOneWidget);
  });

  testWidgets('마지막으로 본 뒤에 올라온 글에만 새 글 점이 붙는다', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      load: () async => [_long, _short],
      lastSeen: DateTime(2026, 12, 15),
    );
    // 긴 글은 누르는 칸 하나로 묶여 읽히므로 이름 안에 '새 글'이 들어 있는지 본다.
    expect(find.bySemanticsLabel(RegExp('새 글')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('글이 없으면 빈 상태 문구를 보인다', (tester) async {
    final seen = <List<Notice>>[];
    await _pump(tester, load: () async => [], seen: seen);
    expect(find.text(keepAll('아직 공지가 없어요')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('불러오지 못하면 알리고, 다시 시도하면 글을 보인다', (tester) async {
    var fail = true;
    final seen = <List<Notice>>[];
    await _pump(
      tester,
      load: () async => fail ? throw StateError('offline') : [_short],
      seen: seen,
    );
    expect(find.text(keepAll('공지를 불러오지 못했어요')), findsOneWidget);
    expect(seen, isEmpty);

    fail = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text(keepAll('이용약관이 바뀌어요')), findsOneWidget);
    expect(seen, hasLength(1));
  });

  testWidgets('불러오는 동안은 스피너 없이 틀만 보인다', (tester) async {
    final gate = Completer<List<Notice>>();
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: NoticeScreen(
          load: () => gate.future,
          lastSeenAt: () async => null,
          markSeen: (_) async {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(FlameMascot), findsNothing);
    gate.complete([_short]);
    await tester.pumpAndSettle();
    expect(find.byType(FlameMascot), findsOneWidget);
  });
}
