import 'package:cal_cal_app/habit_reminder_sheet.dart';
import 'package:cal_cal_app/onboarding_screen.dart';
import 'package:cal_cal_app/service_consent.dart';
import 'package:cal_cal_app/support_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 공용 컴포넌트로 옮긴 화면 중 Firebase 없이 띄울 수 있는 것을 360폭에서 확인한다.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    );

Widget _launcher(Future<void> Function(BuildContext) onPressed) => Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => onPressed(context),
            child: const Text('open'),
          ),
        ),
      ),
    );

Finder _field(String label) => find.descendant(
      of: find.widgetWithText(AppTextField, label),
      matching: find.byType(TextField),
    );

Finder _button(String label) => find.ancestor(
      of: find.bySemanticsLabel(label),
      matching: find.byType(FilledButton),
    );

void main() {
  tearDown(AppToaster.dismissCurrent);

  testWidgets('온보딩 신체 정보: 360폭·글자 1.3배, 입력칸은 한 줄에 하나씩 같은 폭',
      (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(_app(const OnboardingScreen(), textScale: 1.3));

    await tester.tap(find.text('다이어트'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('보통'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.byType(AppTextField), findsNWidgets(4));
    expect(find.text('세'), findsOneWidget);
    expect(find.text('cm'), findsOneWidget);
    expect(find.text('kg'), findsNWidgets(2));

    // 위에서 아래로 한 칸씩, 모두 같은 왼쪽·같은 폭. 안쪽 TextField 폭은 단위
    // 글자("세"/"cm") 너비만큼 달라지므로 칸 전체(AppTextField)로 잰다.
    final labels = ['나이', '키', '현재 체중', '목표 체중'];
    final rects = [
      for (final l in labels)
        tester.getRect(find.widgetWithText(AppTextField, l)),
    ];
    for (var i = 1; i < rects.length; i++) {
      expect(rects[i].top, greaterThan(rects[i - 1].bottom), reason: labels[i]);
      expect(rects[i].left, rects[0].left, reason: labels[i]);
      expect(rects[i].width, rects[0].width, reason: labels[i]);
    }

    await tester.enterText(_field('나이'), '30');
    await tester.enterText(_field('키'), '999');
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel(RegExp('올바른 키를 다시 입력해 주세요')),
      findsWidgets,
    );
    // 키 칸의 오류 문구는 위 칸을 움직이지 않는다.
    expect(
      tester.getRect(find.widgetWithText(AppTextField, '나이')).top,
      rects[0].top,
    );
  });

  testWidgets('습관 알림 시트: 360폭에서 이름 칸이 넘치지 않는다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(_launcher((c) => showHabitReminderSheet(c)), textScale: 1.3),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppTextField, '알림 이름'), findsOneWidget);
    await tester.enterText(_field('알림 이름'), '물 마시기 알림 이름 열다섯');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('습관 알림 시트: 시간 칸이 이름 칸과 같은 바탕·테두리·모서리·높이', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(_app(_launcher((c) => showHabitReminderSheet(c))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final nameBox = find
        .ancestor(of: _field('알림 이름'), matching: find.byType(Container))
        .first;
    final timeBox = find.ancestor(
      of: find.text('알림 받을 시간'),
      matching: find.byType(Material),
    ).first;
    expect(find.text('시간'), findsOneWidget);

    final nameRect = tester.getRect(nameBox);
    final timeRect = tester.getRect(timeBox);
    expect(timeRect.height, nameRect.height);
    expect(timeRect.height, AppSizes.inputHeight);
    expect(timeRect.left, nameRect.left);
    expect(timeRect.right, nameRect.right);

    final nameDeco =
        tester.widget<Container>(nameBox).decoration! as BoxDecoration;
    final nameBorder = (tester.widget<Container>(nameBox).foregroundDecoration!
            as BoxDecoration)
        .border! as Border;
    final material = tester.widget<Material>(timeBox);
    final shape = material.shape! as RoundedRectangleBorder;
    expect(material.color, nameDeco.color);
    expect(shape.borderRadius, nameDeco.borderRadius);
    expect(shape.side.color, nameBorder.top.color);
    expect(shape.side.width, nameBorder.top.width);

    // 레이블은 이름 칸 레이블과 같은 글자 모양이다.
    final nameLabel = tester.widget<Text>(find.text('알림 이름'));
    final timeLabel = tester.widget<Text>(find.text('시간'));
    expect(timeLabel.style, nameLabel.style);

    // 누르면 기존처럼 시간 선택 창이 시트 위에 뜬다.
    await tester.tap(timeBox);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('문의 안내 창: 닫기 왼쪽·주소 복사 오른쪽, 복사하면 토스트', (tester) async {
    _useNarrowView(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(_app(_launcher(showSupportFallbackDialog)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final close = tester.getRect(_button('닫기'));
    final copy = tester.getRect(_button('주소 복사'));
    expect(close.left, lessThan(copy.left));
    expect(close.height, greaterThanOrEqualTo(AppSizes.minTouch));

    await tester.tap(_button('주소 복사'));
    // pumpAndSettle 은 토스트 2초까지 다 돌리므로 대화창이 닫힐 만큼만 진행한다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AppDialog), findsNothing);
    expect(find.text('이메일 주소를 복사했어요'), findsOneWidget);
  });

  testWidgets('서비스 동의 창: 360폭·글자 2배에서 넘치지 않고 취소는 false',
      (tester) async {
    _useNarrowView(tester);
    bool? agreed;
    await tester.pumpWidget(
      _app(
        _launcher((c) async => agreed = await showServiceConsentDialog(c)),
        textScale: 2,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('이용약관 보기'), findsOneWidget);

    // 긴 동작 문구는 세로로 쌓이고 동작 버튼이 위로 온다.
    final confirm = tester.getRect(_button('동의하고 계속하기'));
    // 동작 버튼 면은 웰컴 "로그인하기"와 같은 밤색이다.
    final confirmFace = tester.widget<Material>(
      find
          .descendant(
            of: _button('동의하고 계속하기'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(confirmFace.color, AppColors.flameNight);
    expect(confirmFace.textStyle?.color, AppColors.textOnDark);
    final cancel = tester.getRect(_button('취소'));
    expect(confirm.bottom, lessThanOrEqualTo(cancel.top));

    // 바깥을 눌러도 닫히지 않는다(기존 동작 유지).
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsOneWidget);

    await tester.tap(_button('취소'));
    await tester.pumpAndSettle();
    expect(agreed, isFalse);
  });
}
