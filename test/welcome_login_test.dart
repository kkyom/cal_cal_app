import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 로그인 버튼. 버튼을 누르지 않으면 Firebase 를 쓰지 않는다.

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

    testWidgets('처리 중인 버튼만 스피너, 다른 버튼은 눌리지 않아도 제 색', (tester) async {
      _useView(tester);
      await tester.pumpWidget(
        _app(column(busy: SocialLoginProvider.kakao, locked: true)),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(SocialLoginProvider.kakao)),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.text('카카오로 로그인'), findsNothing);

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
}
