import 'dart:io';

import 'package:cal_cal_app/goal_date.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/keyboard_actions_config.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 목표 수정 화면의 한 줄 칸 배치(Figma 2.0 설정 5절 523:98, 2026-12-19).
/// 레이블이 칸 안에 있고, '저장'·'처음부터 다시 설정'은 화면 아래에 고정된다.
void main() {
  // 416*4 + 136*4 + 92*9 = 1664 + 544 + 828 = 3036
  const initial = GoalData(carb: 416, protein: 136, fat: 92);

  Widget app({
    DateTime? goalDate,
    bool showGoalDate = true,
    bool autoGoals = true,
    String? fontFamily,
  }) => MaterialApp(
    theme: fontFamily == null
        ? AppTheme.light()
        : AppTheme.light().copyWith(
            textTheme: AppTheme.light().textTheme.apply(fontFamily: fontFamily),
          ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(kMaxTextScaleFactor)),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamily: fontFamily),
        child: child!,
      ),
    ),
    home: GoalEditScreen(
      initial: initial,
      showGoalDate: showGoalDate,
      goalDate: goalDate,
      autoGoals: autoGoals,
    ),
  );

  void useMiniView(WidgetTester tester) {
    const ratio = 3.0;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = const Size(375, 812) * ratio;
    addTearDown(tester.view.reset);
  }

  Finder macroField(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(AppInlineTextField),
  );

  Finder macroInput(String label) =>
      find.descendant(of: macroField(label), matching: find.byType(TextField));

  testWidgets('목표일 줄: 이름 옆 작은 글자에 남은 날 수, 오른쪽에 날짜', (tester) async {
    useMiniView(tester);
    final goalDate = DateTime.now().add(const Duration(days: 70));
    await tester.pumpWidget(app(goalDate: goalDate));
    await tester.pumpAndSettle();

    expect(find.text('목표일'), findsOneWidget);
    expect(find.text(formatGoalDaysLeft(goalDate)), findsOneWidget);
    expect(formatGoalDaysLeft(goalDate), '70일 뒤');
    expect(find.text(formatGoalDate(goalDate)), findsOneWidget);
    // 예전 괄호 표기와 안내 문구·'저장 전'은 없다.
    expect(find.textContaining('('), findsNothing);
    expect(find.text('저장 전'), findsNothing);
    expect(find.textContaining('1g당'), findsNothing);
  });

  group('꼬리표', () {
    testWidgets('자동 목표는 자동 계산, 탄단지를 바꾸면 직접 입력, 되돌리면 다시 자동 계산', (tester) async {
      useMiniView(tester);
      await tester.pumpWidget(app(goalDate: DateTime.now()));
      await tester.pumpAndSettle();
      expect(find.text('자동 계산'), findsOneWidget);
      expect(find.text('직접 입력'), findsNothing);

      await tester.enterText(macroInput('단백질'), '150');
      await tester.pump();
      expect(find.text('직접 입력'), findsOneWidget);
      expect(find.text('자동 계산'), findsNothing);

      await tester.enterText(macroInput('단백질'), '136');
      await tester.pump();
      expect(find.text('자동 계산'), findsOneWidget);
    });

    testWidgets('직접 입력 목표는 처음부터 직접 입력', (tester) async {
      useMiniView(tester);
      await tester.pumpWidget(app(goalDate: DateTime.now(), autoGoals: false));
      await tester.pumpAndSettle();
      expect(find.text('직접 입력'), findsOneWidget);
      expect(find.text('자동 계산'), findsNothing);
    });

    testWidgets('목표일이 없는 화면(체중 유지)에서도 같은 기준으로 보인다', (tester) async {
      useMiniView(tester);
      await tester.pumpWidget(app(showGoalDate: false));
      await tester.pumpAndSettle();
      expect(find.byType(AppInlinePickerField), findsNothing);
      expect(find.text('자동 계산'), findsOneWidget);

      await tester.enterText(macroInput('지방'), '90');
      await tester.pump();
      expect(find.text('직접 입력'), findsOneWidget);
    });
  });

  testWidgets('g을 바꾸면 그 줄의 kcal과 합계가 바뀐다', (tester) async {
    useMiniView(tester);
    await tester.pumpWidget(app(goalDate: DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.text('1,664 kcal'), findsOneWidget);
    expect(find.text('544 kcal'), findsOneWidget);
    expect(find.text('828 kcal'), findsOneWidget);
    expect(find.text('3,036 kcal'), findsOneWidget);

    await tester.enterText(macroInput('탄수화물'), '300');
    await tester.pump();
    expect(find.text('1,200 kcal'), findsOneWidget);
    expect(find.text('1,664 kcal'), findsNothing);
    expect(find.text('2,572 kcal'), findsOneWidget); // 1200 + 544 + 828

    // 지방은 1g당 9kcal.
    await tester.enterText(macroInput('지방'), '50');
    await tester.pump();
    expect(find.text('450 kcal'), findsOneWidget);
    expect(find.text('2,194 kcal'), findsOneWidget); // 1200 + 544 + 450
  });

  Finder saveButton() => find.widgetWithText(FilledButton, '저장');
  Finder resetButton() => find.widgetWithText(TextButton, '처음부터 다시 설정');
  // 버튼 줄을 감싼 Visibility(키보드가 올라오면 숨긴다).
  bool actionsVisible(WidgetTester tester) => tester
      .widget<Visibility>(
        find
            .ancestor(of: saveButton(), matching: find.byType(Visibility))
            .first,
      )
      .visible;

  testWidgets('13 mini 폭, 글자 1.25배에서 저장과 처음부터 다시 설정이 화면 아래에 고정된다', (
    tester,
  ) async {
    useMiniView(tester);
    await tester.pumpWidget(
      app(goalDate: DateTime.now().add(const Duration(days: 70))),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final screen = tester.getRect(find.byType(Scaffold));
    final save = tester.getRect(saveButton());
    final reset = tester.getRect(resetButton());
    // 위에서부터 저장 → xs → 처음부터 다시 설정 → 아래 여백 sm(안전 영역이 없을 때).
    expect(reset.bottom, moreOrLessEquals(screen.bottom - AppSpacing.sm));
    expect(reset.top - save.bottom, moreOrLessEquals(AppSpacing.xs));
    expect(save.height, AppSizes.primaryButtonHeight);
    expect(reset.height, AppSizes.primaryButtonHeight);
    // 버튼처럼 보이게 옅은 브랜드 면이 있는 보조 버튼이다(글자만 두지 않는다).
    expect(
      tester.widget<TextButton>(resetButton()).style,
      same(AppButtonStyles.secondaryCta),
    );
  });

  testWidgets('내용이 화면보다 길면(SE 높이) 끝까지 내려도 버튼은 그 자리이고 마지막 칸은 그 위에서 끝난다', (
    tester,
  ) async {
    const ratio = 3.0;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = const Size(375, 667) * ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(goalDate: DateTime.now()));
    await tester.pumpAndSettle();

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.maxScrollExtent, greaterThan(0));
    final save = tester.getRect(saveButton());
    final reset = tester.getRect(resetButton());

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
    expect(tester.getRect(saveButton()), save);
    expect(tester.getRect(resetButton()), reset);
    expect(
      tester.getRect(macroField('지방')).bottom,
      lessThanOrEqualTo(save.top - AppSpacing.sm),
    );
  });

  testWidgets('안전 영역이 있으면 버튼 줄 아래 여백은 안전 영역만큼이다', (tester) async {
    useMiniView(tester);
    tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(app(goalDate: DateTime.now()));
    await tester.pumpAndSettle();

    final screen = tester.getRect(find.byType(Scaffold));
    expect(
      tester.getRect(resetButton()).bottom,
      moreOrLessEquals(screen.bottom - 34),
    );
  });

  testWidgets('키보드가 올라오면 버튼 줄은 키보드 밑에 남고 그리지도 읽히지도 않는다', (tester) async {
    final semantics = tester.ensureSemantics();
    useMiniView(tester);
    await tester.pumpWidget(app(goalDate: DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('저장'), findsOneWidget);
    final saveBefore = tester.getRect(saveButton());

    const keyboard = 291.0;
    await tester.tap(find.text('단백질'));
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(
      tester.getRect(saveButton()).top,
      greaterThanOrEqualTo(812 - keyboard),
    );
    expect(find.semantics.byLabel('저장'), findsNothing);
    expect(find.semantics.byLabel('처음부터 다시 설정'), findsNothing);
    // iOS 26 키보드는 반투명이라 밤색 버튼이 비치지 않게 그리지 않는다.
    expect(actionsVisible(tester), isFalse);

    // 키보드가 내려가면 다시 보이고 읽힌다.
    tester.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(tester.getRect(saveButton()), saveBefore);
    expect(find.semantics.byLabel('저장'), findsOneWidget);
    expect(actionsVisible(tester), isTrue);
    semantics.dispose();
  });

  testWidgets('칸을 누르면 키보드 위 완료 바가 덮는 만큼 본문을 줄여 그 칸이 바 위에 보인다', (tester) async {
    useMiniView(tester);
    await tester.pumpWidget(app(goalDate: DateTime.now()));
    await tester.pumpAndSettle();

    // 13 mini 숫자 키보드 높이쯤.
    const keyboard = 291.0;
    await tester.tap(find.text('지방'));
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    final visibleBottom = 812 - keyboard - kKeyboardActionsBarHeight;
    expect(
      tester.getRect(macroField('지방')).bottom,
      lessThanOrEqualTo(visibleBottom),
    );

    // 포커스를 놓으면 줄인 만큼을 되돌린다.
    tester.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final padding = tester.widget<AnimatedPadding>(
      find.descendant(
        of: find.byType(Scaffold),
        matching: find.byType(AnimatedPadding),
      ),
    );
    expect(padding.padding, EdgeInsets.zero);
  });

  testWidgets('칸 높이는 56이고, 칸 사이 16, 카드와 목표일 줄 사이 24다', (tester) async {
    useMiniView(tester);
    await tester.pumpWidget(app(goalDate: DateTime.now()));
    await tester.pumpAndSettle();

    final card = tester.getRect(find.text('하루 목표'));
    final carb = tester.getRect(macroField('탄수화물'));
    final protein = tester.getRect(macroField('단백질'));
    final date = tester.getRect(find.byType(AppInlinePickerField));
    expect(carb.height, AppSizes.inputHeight);
    expect(date.height, AppSizes.inputHeight);
    expect(protein.top - carb.bottom, AppSpacing.md);
    // 카드 아래 끝(글자 위치로는 못 재므로 카드 Container)과 목표일 줄 사이.
    final cardBox = tester.getRect(
      find
          .ancestor(of: find.text('하루 목표'), matching: find.byType(Container))
          .first,
    );
    expect(card.top, greaterThan(cardBox.top));
    expect(date.top - cardBox.bottom, AppSpacing.xl);
  });

  for (final showGoalDate in const [true, false]) {
    testWidgets('탄수화물 칸 오른쪽 윗선에 빼꼼 불꽃이, 머리가 위 줄에 닿지 않는다(목표일 $showGoalDate)', (
      tester,
    ) async {
      useMiniView(tester);
      await tester.pumpWidget(
        app(goalDate: DateTime.now(), showGoalDate: showGoalDate),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FlamePeek), findsOneWidget);
      final flame = tester.getRect(find.byType(FlamePeek));
      final carb = tester.getRect(macroField('탄수화물'));
      // 바닥이 탄수화물 칸 윗선에 닿고, 오른쪽 끝에서 sm 안쪽이다.
      expect(flame.bottom, moreOrLessEquals(carb.top));
      expect(flame.right, moreOrLessEquals(carb.right - AppSpacing.sm));
      // 머리 위로 xs 이상 비어 있다.
      final above = showGoalDate
          ? tester.getRect(find.byType(AppInlinePickerField)).bottom
          : tester
                .getRect(
                  find
                      .ancestor(
                        of: find.text('하루 목표'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .bottom;
      expect(flame.top - above, greaterThanOrEqualTo(AppSpacing.xs));
    });
  }

  testWidgets('읽기 도구는 탄단지 줄 하나를 이름·kcal·값·단위 한 덩어리로 읽는다', (tester) async {
    final semantics = tester.ensureSemantics();
    useMiniView(tester);
    final goalDate = DateTime.now().add(const Duration(days: 70));
    await tester.pumpWidget(app(goalDate: goalDate));
    await tester.pumpAndSettle();

    final carb = tester
        .getSemantics(find.byType(EditableText).first)
        .getSemanticsData();
    expect(carb.label, contains('탄수화물'));
    expect(carb.label, contains('1,664 kcal'));
    expect(carb.value, '416');
    expect(carb.hint, 'g');

    final date = tester
        .getSemantics(find.byType(AppInlinePickerField))
        .getSemanticsData();
    expect(date.label, '목표일');
    expect(date.value, '${formatGoalDate(goalDate)}, 70일 뒤');
    semantics.dispose();
  });

  // 테스트 기본 글꼴은 모든 글자가 1em 네모라 실제 폭과 다르다. 이 기기에 한글
  // 시스템 글꼴이 있으면 그것으로 잰다. 없으면(리눅스 CI 등) 건너뛴다.
  final korean = [
    '/System/Library/Fonts/AppleSDGothicNeo.ttc',
    '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
  ].map(File.new).where((f) => f.existsSync()).firstOrNull;
  testWidgets(
    '13 mini 폭, 글자 1.25배에서 네 자리 날 수·네 자리 kcal까지 이름과 값이 겹치거나 잘리지 않는다(한글 글꼴)',
    skip: korean == null,
    (tester) async {
      useMiniView(tester);
      final loader = FontLoader(
        'KoreanTest',
      )..addFont(Future.value(ByteData.sublistView(korean!.readAsBytesSync())));
      await loader.load();
      // 고르기 창의 끝(5년 뒤)에 가까운 날.
      final goalDate = DateTime.now().add(const Duration(days: 1800));
      await tester.pumpWidget(
        app(goalDate: goalDate, fontFamily: 'KoreanTest'),
      );
      await tester.pumpAndSettle();
      // 가장 긴 kcal(네 자리)과 g(네 자리)을 넣는다.
      await tester.enterText(macroInput('탄수화물'), '1250');
      await tester.pump();
      expect(tester.takeException(), isNull);

      void notCut(Finder f) => expect(
        tester.renderObject<RenderParagraph>(f).didExceedMaxLines,
        isFalse,
        reason: '$f',
      );
      notCut(find.text('목표일'));
      notCut(find.text(formatGoalDaysLeft(goalDate)));
      notCut(find.text(formatGoalDate(goalDate)));
      notCut(find.text('탄수화물'));
      notCut(find.text('5,000 kcal'));

      // 목표일 줄: 남은 날 수 글자와 날짜가 겹치지 않는다.
      final daysRect = tester.getRect(find.text(formatGoalDaysLeft(goalDate)));
      final dateRect = tester.getRect(find.text(formatGoalDate(goalDate)));
      expect(daysRect.right, lessThanOrEqualTo(dateRect.left));

      // 탄수화물 줄: kcal 글자 끝과 입력한 값이 겹치지 않는다.
      final metaRect = tester.getRect(find.text('5,000 kcal'));
      final valueRect = tester.getRect(
        find.descendant(
          of: macroInput('탄수화물'),
          matching: find.byType(EditableText),
        ),
      );
      final editable = tester
          .state<EditableTextState>(
            find.descendant(
              of: macroInput('탄수화물'),
              matching: find.byType(EditableText),
            ),
          )
          .renderEditable;
      final textWidth = editable.getMaxIntrinsicWidth(double.infinity);
      expect(textWidth, lessThanOrEqualTo(valueRect.width));
      expect(metaRect.right, lessThanOrEqualTo(valueRect.right - textWidth));
    },
  );
}
