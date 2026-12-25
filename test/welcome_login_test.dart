import 'dart:math' as math;

import 'package:cal_cal_app/app_identity.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/welcome_screen.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// 웰컴·로그인 화면과 로그인 버튼. 버튼을 누르지 않으면 Firebase 를 쓰지 않는다.

void _useView(
  WidgetTester tester, {
  double width = 360,
  double height = 780,
  double bottomPadding = 0,
}) {
  tester.view.physicalSize = Size(width * 3, height * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(bottom: bottomPadding * 3);
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

Color? _background(
  WidgetTester tester,
  Finder button,
  Set<WidgetState> states,
) {
  final widget = tester.widget<FilledButton>(
    find.descendant(of: button, matching: find.byType(FilledButton)),
  );
  return widget.style!.backgroundColor!.resolve(states);
}

/// [picture]를 앱 바탕 위에 그려 찍은 픽셀.
Future<Uint8List> _shot(WidgetTester tester, Widget picture) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ColoredBox(
        color: AppColors.bgApp,
        child: Stack(
          textDirection: TextDirection.ltr,
          children: [picture],
        ),
      ),
    ),
  );
  final bytes = await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData();
    image.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

void main() {
  group('로그인 버튼', () {
    Widget column({SocialLoginProvider? busy, bool locked = false}) => Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in SocialLoginProvider.values)
              SocialLoginButton(
                key: ValueKey(p),
                provider: p,
                busy: busy == p,
                onPressed: locked ? null : () {},
              ),
          ],
        ),
      ),
    );

    testWidgets('아이콘은 세 버튼 모두 같은 x, 글자는 버튼 가운데', (tester) async {
      _useView(tester);
      await tester.pumpWidget(_app(column()));

      final iconCenters = [
        tester.getCenter(find.byType(GoogleLogo)).dx,
        tester.getCenter(find.byIcon(Icons.apple)).dx,
        tester.getCenter(find.byIcon(Icons.chat_bubble_rounded)).dx,
      ];
      expect(iconCenters[1], moreOrLessEquals(iconCenters[0]));
      expect(iconCenters[2], moreOrLessEquals(iconCenters[0]));

      for (final (p, label) in [
        (SocialLoginProvider.google, 'Google로 로그인'),
        (SocialLoginProvider.apple, 'Apple로 로그인'),
        (SocialLoginProvider.kakao, '카카오로 로그인'),
      ]) {
        final button = tester.getRect(find.byKey(ValueKey(p)));
        expect(
          button.height,
          greaterThanOrEqualTo(AppSizes.primaryButtonHeight),
        );
        expect(
          tester.getCenter(find.text(label)).dx,
          moreOrLessEquals(button.center.dx),
        );
      }
    });

    testWidgets('처리 중인 버튼도 스피너 없이 글자 그대로, 다른 버튼은 눌리지 않아도 제 색', (
      tester,
    ) async {
      _useView(tester);
      await tester.pumpWidget(
        _app(column(busy: SocialLoginProvider.kakao, locked: true)),
      );

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(SocialLoginProvider.kakao)),
          matching: find.text('카카오로 로그인'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(SocialLoginProvider.kakao)),
          matching: find.byIcon(Icons.chat_bubble_rounded),
        ),
        findsOneWidget,
      );
      // 처리 중인 버튼은 눌리지 않는다.
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(const ValueKey(SocialLoginProvider.kakao)),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );

      const disabled = {WidgetState.disabled};
      expect(
        _background(
          tester,
          find.byKey(const ValueKey(SocialLoginProvider.kakao)),
          disabled,
        ),
        AppColors.kakaoYellow,
      );
      expect(
        _background(
          tester,
          find.byKey(const ValueKey(SocialLoginProvider.apple)),
          disabled,
        ),
        AppColors.appleBlack,
      );
      expect(
        _background(
          tester,
          find.byKey(const ValueKey(SocialLoginProvider.google)),
          disabled,
        ),
        AppColors.bgSurface,
      );
    });
  });

  group('웰컴 화면', () {
    testWidgets('로딩 화면 불꽃이 자리 계산이 실제 로딩 화면과 같다', (tester) async {
      for (final (h, bottom) in [(844.0, 34.0), (568.0, 0.0)]) {
        _useView(tester, height: h, bottomPadding: bottom);
        await tester.pumpWidget(_app(const AppLoadingScreen()));
        expect(
          tester.getRect(find.byType(FlameMascot)),
          AppLoadingScreen.mascotRectFor(Size(360, h)),
        );
      }
    });

    test('등장 시간표: 모두 welcomeIntro 안에 끝나고, 숟가락은 주인공이 다 온 뒤', () {
      const intro = AppMotion.welcomeIntro;
      bool within(Duration start, Duration length) => start + length <= intro;
      expect(within(Duration.zero, AppMotion.welcomeFlight), isTrue);
      expect(
        within(AppMotion.welcomeShopStart, AppMotion.welcomeShopFade),
        isTrue,
      );
      // 손님 넷 중 마지막(3번째 차례).
      expect(
        within(
          AppMotion.welcomeGuestsStart + AppMotion.welcomeGuestStagger * 3,
          AppMotion.welcomeGuestPop,
        ),
        isTrue,
      );
      expect(
        within(AppMotion.welcomeSpoonStart, AppMotion.welcomeSpoonPop),
        isTrue,
      );
      expect(
        within(AppMotion.welcomeHeroSettleStart, AppMotion.welcomeHeroSettle),
        isTrue,
      );
      expect(
        within(AppMotion.welcomeTextStart, AppMotion.welcomeTextFade),
        isTrue,
      );
      // 숟가락은 주인공이 다 날아온 뒤에 손에 들어오고, 받는 순간 눌림이 온다.
      expect(
        AppMotion.welcomeSpoonStart,
        greaterThanOrEqualTo(AppMotion.welcomeFlight),
      );
      expect(
        AppMotion.welcomeHeroSettleStart,
        greaterThan(AppMotion.welcomeSpoonStart),
      );
    });

    testWidgets('불꽃이 식당은 등장 연출 어느 순간에 멈춰도 그리다 깨지지 않는다', (tester) async {
      _useView(tester);
      final from = AppLoadingScreen.mascotRectFor(const Size(360, 780));
      // 0.45는 도둑·경찰이 옅게 나타나는 중, 0.5는 주인공이 막 도착한 순간이다.
      for (final t in [0.0, 0.3, 0.45, 0.5, 0.6, 1.0]) {
        for (final start in [from, null]) {
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: Center(
                  child: FlameDiner(
                    intro: AlwaysStoppedAnimation(t),
                    introFrom: start,
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('진행 0의 불꽃이 식당은 같은 자리 로딩 화면 불꽃이와 픽셀까지 같다', (tester) async {
      _useView(tester);
      final from = AppLoadingScreen.mascotRectFor(const Size(360, 780));

      // 웰컴 그림은 화면 위쪽 아무 데나 둔다. 출발 자리는 화면 좌표로 맞춘다.
      final diner = await _shot(
        tester,
        Positioned(
          left: 0,
          top: 120,
          width: 360,
          child: FlameDiner(
            intro: const AlwaysStoppedAnimation(0),
            introFrom: from,
          ),
        ),
      );
      final loading = await _shot(
        tester,
        Positioned.fromRect(
          rect: from,
          child: FlameMascot(
            state: AppLoadingScreen.mascotState,
            height: from.height,
            onLightSurface: true,
          ),
        ),
      );
      expect(diner.length, loading.length);
      var differ = 0;
      for (var i = 0; i < diner.length; i++) {
        if ((diner[i] - loading[i]).abs() > 8) differ++;
      }
      expect(differ, 0);
    });

    testWidgets('다 끝난 등장 연출은 정지 그림과 픽셀까지 같다', (tester) async {
      _useView(tester);
      Widget at(FlameDiner diner) =>
          Positioned(left: 0, top: 120, width: 360, child: diner);
      final ended = await _shot(
        tester,
        at(
          FlameDiner(
            intro: const AlwaysStoppedAnimation(1),
            introFrom: AppLoadingScreen.mascotRectFor(const Size(360, 780)),
          ),
        ),
      );
      final still = await _shot(tester, at(const FlameDiner()));
      expect(listEquals(ended, still), isTrue);
    });

    testWidgets('등장 연출은 welcomeIntro 동안 돌고 멈춘다', (tester) async {
      _useView(tester);
      await tester.pumpWidget(_app(const WelcomeScreen()));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(AppMotion.welcomeIntro ~/ 2);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(AppMotion.welcomeIntro);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('동작 줄이기면 연출 없이 다 모인 그림부터', (tester) async {
      _useView(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const WelcomeScreen(),
        ),
      );
      expect(tester.hasRunningAnimations, isFalse);
      // 글자가 처음부터 제자리에 다 보인다.
      final title = tester.widget<Opacity>(
        find.ancestor(of: find.text('먹든말든'), matching: find.byType(Opacity)),
      );
      expect(title.opacity, 1);
    });

    testWidgets('불꽃이 식당은 화면 폭(최대 420)에 시안 비율, 제목 바로 위', (tester) async {
      for (final width in [360.0, 430.0]) {
        _useView(tester, width: width, height: 844, bottomPadding: 34);
        await tester.pumpWidget(_app(const WelcomeScreen()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final diner = tester.getRect(find.byType(FlameDiner));
        final drawn = math.min(width, 420.0);
        expect(diner.width, moreOrLessEquals(drawn));
        expect(diner.left, moreOrLessEquals((width - drawn) / 2));
        expect(diner.height, moreOrLessEquals(drawn / FlameDiner.aspectRatio));
        expect(
          tester.getRect(find.text('먹든말든')).top,
          moreOrLessEquals(diner.bottom + AppSpacing.md),
        );
        // 그림·제목 위 빈칸이 버튼 앞 빈칸보다 넓다.
        final subtitle = tester.getRect(find.text(keepAll(appSubtitle)));
        final login = tester.getRect(
          find.widgetWithText(FilledButton, '로그인하기'),
        );
        expect(diner.top, greaterThan(login.top - subtitle.bottom));
        expect(find.byType(FlameMascot), findsNothing);
      }
    });

    testWidgets('작은 폰(320×568)에서도 스크롤 없이 다 들어간다', (tester) async {
      _useView(tester, width: 320, height: 568);
      await tester.pumpWidget(_app(const WelcomeScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final scroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scroll.position.maxScrollExtent, 0);
    });

    testWidgets('로그인하기는 채운 버튼 하나, 버튼은 홈 표시줄 위 16', (tester) async {
      _useView(tester, height: 844, bottomPadding: 34);
      await tester.pumpWidget(_app(const WelcomeScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(FilledButton), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.text('로그인하기'),
        ),
        findsOneWidget,
      );
      final later = tester.getRect(
        find.widgetWithText(TextButton, '로그인 없이 사용하기'),
      );
      expect(later.height, greaterThanOrEqualTo(AppSizes.primaryButtonHeight));
      expect(later.bottom, moreOrLessEquals(844 - 34 - AppSpacing.md));
    });

    testWidgets('로그인하기 면은 대시보드 카드 밤색, 꺼지면 다른 주요 버튼처럼 밤색 40%', (tester) async {
      Material face() => tester.widget<Material>(
        find
            .descendant(
              of: find.byType(FilledButton),
              matching: find.byType(Material),
            )
            .first,
      );

      await tester.pumpWidget(_app(const WelcomeScreen()));
      await tester.pumpAndSettle();
      expect(face().color, AppColors.flameNight);
      expect(face().textStyle?.color, AppColors.textOnDark);
      expect(face().textStyle?.fontWeight, AppFontWeight.bold);

      await tester.pumpWidget(
        _app(
          Scaffold(
            body: FilledButton(
              onPressed: null,
              style: AppButtonStyles.primaryCta,
              child: const Text('로그인하기'),
            ),
          ),
        ),
      );
      expect(face().color, AppColors.flameNight40);
    });

    for (final (w, h, scale) in [
      (320.0, 568.0, 1.0),
      (375.0, 667.0, 1.3),
      (375.0, 667.0, 2.0),
    ]) {
      testWidgets('$w×$h·글자 $scale배에서 넘치지 않는다', (tester) async {
        _useView(tester, width: w, height: h);
        await tester.pumpWidget(_app(const WelcomeScreen(), textScale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // 아래 칸이 모자라면 스크롤해 버튼까지 닿는다.
        await tester.scrollUntilVisible(
          find.text('로그인 없이 사용하기'),
          100,
          scrollable: find.byType(Scrollable),
        );
        expect(find.text('로그인 없이 사용하기').hitTestable(), findsOneWidget);
      });
    }
  });

  group('로그인 시트', () {
    Future<void> openSheet(WidgetTester tester, {double textScale = 1}) async {
      await tester.pumpWidget(
        _app(const WelcomeScreen(), textScale: textScale),
      );
      await tester.pumpAndSettle();
      final login = find.widgetWithText(FilledButton, '로그인하기');
      await tester.ensureVisible(login);
      await tester.tap(login);
      await tester.pumpAndSettle();
    }

    for (final (w, h, scale) in [
      (360.0, 740.0, 1.0),
      (360.0, 740.0, 1.3),
      (320.0, 568.0, 2.0),
    ]) {
      testWidgets('$w×$h·글자 $scale배: 웰컴 위 시트, 넘치지 않고 버튼 셋', (tester) async {
        _useView(tester, width: w, height: h);
        await openSheet(tester, textScale: scale);
        expect(tester.takeException(), isNull);

        final sheet = find.byType(BottomSheet);
        expect(sheet, findsOneWidget);
        // 화면을 넘기지 않는다: 웰컴은 그대로 아래에 있다.
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(
          find.descendant(of: sheet, matching: find.byType(SocialLoginButton)),
          findsNWidgets(3),
        );
        // 칸이 모자라면 시트 안에서 스크롤해 마지막 버튼까지 닿는다.
        final kakao = find.widgetWithText(SocialLoginButton, '카카오로 로그인');
        await tester.ensureVisible(kakao);
        await tester.pumpAndSettle();
        expect(kakao.hitTestable(), findsOneWidget);
      });
    }

    testWidgets('바깥을 누르면 닫히고 웰컴으로 돌아온다', (tester) async {
      _useView(tester);
      await openSheet(tester);
      expect(find.byType(BottomSheet), findsOneWidget);

      await tester.tapAt(const Offset(180, 40));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.widgetWithText(FilledButton, '로그인하기').hitTestable(),
        findsOneWidget,
      );
    });
  });
}
