import 'dart:io';

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// 360폭(가장 좁은 안드로이드 폭). 논리 크기 360×780.
void _useNarrowView(WidgetTester tester, {double bottomPadding = 0}) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  // 실기기처럼 padding 과 viewPadding 을 같이 둔다(Scaffold 의 FAB 는 viewPadding 을 본다).
  tester.view.padding = FakeViewPadding(bottom: bottomPadding * 3);
  tester.view.viewPadding = FakeViewPadding(bottom: bottomPadding * 3);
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

/// [onPressed] 로 받은 context 로 무언가를 띄우는 버튼 하나짜리 화면.
/// [toastInset] 이 있으면 메뉴바가 있는 셸처럼 [AppToastScope] 로 감싼다.
Widget _launcher(void Function(BuildContext) onPressed, {double? toastInset}) {
  final Widget body = Builder(
    builder: (context) => Center(
      child: TextButton(
        onPressed: () => onPressed(context),
        child: const Text('open'),
      ),
    ),
  );
  return Scaffold(
    body: toastInset == null
        ? body
        : AppToastScope(bottomInset: toastInset, child: body),
  );
}

Rect _toastRect(WidgetTester tester) =>
    tester.getRect(find.byType(AppToastBar));

void main() {
  tearDown(AppToaster.dismissCurrent);

  group('토스트', () {
    testWidgets('뜨고 2초 뒤 사라진다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(_launcher((c) => showAppToast(c, '추가 완료!'))),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      expect(find.text('추가 완료!'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1900));
      expect(find.text('추가 완료!'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('추가 완료!'), findsNothing);
    });

    testWidgets('새 토스트가 이전 것을 바로 대체한다', (tester) async {
      _useNarrowView(tester);
      var n = 0;
      await tester.pumpWidget(
        _app(_launcher((c) => showAppToast(c, '토스트 ${++n}'))),
      );
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('open'));
      await tester.pump();

      expect(find.text('토스트 1'), findsNothing);
      expect(find.text('토스트 2'), findsOneWidget);
      expect(find.byType(AppToastBar), findsOneWidget);

      // 두 번째 토스트는 자기 2초를 새로 센다.
      await tester.pump(const Duration(milliseconds: 1900));
      expect(find.text('토스트 2'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(AppToastBar), findsNothing);
    });

    testWidgets('하단 안전 영역 위 12에 뜨고, AppToastScope 만큼 더 띄운다',
        (tester) async {
      _useNarrowView(tester, bottomPadding: 34);
      await tester.pumpWidget(
        _app(_launcher((c) => showAppToast(c, '기본 위치'))),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      expect(_toastRect(tester).bottom, 780 - 34 - AppSpacing.sm);
      expect(_toastRect(tester).left, AppSpacing.screenHorizontal);
      expect(_toastRect(tester).right, 360 - AppSpacing.screenHorizontal);

      AppToaster.dismissCurrent();
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showAppToast(c, '메뉴바 위'),
            toastInset: 64,
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      // 시안: 메뉴바(64 + 안전 영역 34) 위 12.
      expect(_toastRect(tester).bottom, 780 - 34 - 64 - AppSpacing.sm);
    });

    testWidgets('extraBottomInset: 확장형 플로팅 버튼 위 12에 뜬다', (tester) async {
      _useNarrowView(tester, bottomPadding: 34);
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) {
              ctx = context;
              return Scaffold(
                floatingActionButton: FloatingActionButton.extended(
                  onPressed: () {},
                  label: const Text('사진으로 기록'),
                ),
                body: const SizedBox.expand(),
              );
            },
          ),
        ),
      );
      // 대시보드가 넘기는 값과 같다: 버튼 여백 16 + 확장형 버튼 높이 56.
      showAppToast(
        ctx,
        '버튼 위',
        extraBottomInset: kFloatingActionButtonMargin + 56,
      );
      await tester.pump();
      final fab = tester.getRect(find.byType(FloatingActionButton));
      expect(_toastRect(tester).bottom, fab.top - AppSpacing.sm);
    });

    testWidgets('키보드가 올라와 있으면 키보드와 완료 바 위에 뜬다', (tester) async {
      _useNarrowView(tester, bottomPadding: 34);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showAppToast(c, '키보드 위'),
            toastInset: 64,
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      // 300(키보드) + 45(keyboard_actions 완료 바) + 12.
      expect(_toastRect(tester).bottom, 780 - 300 - 45 - AppSpacing.sm);
    });

    testWidgets('키보드가 있어도 extraBottomInset 을 더하고, 키보드용 값을 따로 줄 수 있다',
        (tester) async {
      _useNarrowView(tester, bottomPadding: 34);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pumpWidget(
        _app(
          _launcher((c) => showAppToast(c, '버튼 위', extraBottomInset: 60)),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      // 키보드 위로 올라온 버튼(60)까지 비킨다.
      expect(_toastRect(tester).bottom, 780 - 300 - 45 - 60 - AppSpacing.sm);

      AppToaster.dismissCurrent();
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showAppToast(
              c,
              '버튼이 키보드에 가려진 화면',
              extraBottomInset: 72,
              extraBottomInsetWithKeyboard: 0,
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      expect(_toastRect(tester).bottom, 780 - 300 - 45 - AppSpacing.sm);
    });

    testWidgets('떠 있는 동안 키보드가 내려가면 버튼 위 자리에서 멈춘다', (tester) async {
      _useNarrowView(tester, bottomPadding: 34);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showAppToast(
              c,
              '음식 추가 완료!',
              extraBottomInset: 72,
              extraBottomInsetWithKeyboard: 0,
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      expect(_toastRect(tester).bottom, 780 - 300 - 45 - AppSpacing.sm);

      // 내려가는 도중: 키보드 기준 자리가 버튼 위 자리보다 낮으면 버튼 위에 선다.
      const resting = 780 - 34 - 72 - AppSpacing.sm;
      tester.view.viewInsets = const FakeViewPadding(bottom: 20 * 3);
      await tester.pump();
      expect(_toastRect(tester).bottom, resting);

      tester.view.resetViewInsets();
      await tester.pump();
      expect(_toastRect(tester).bottom, resting);
    });

    testWidgets('토스트가 덮은 자리도 밑의 화면을 누를 수 있다', (tester) async {
      _useNarrowView(tester);
      var taps = 0;
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Builder(
              builder: (context) {
                ctx = context;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.expand(),
                );
              },
            ),
          ),
        ),
      );
      showAppToast(ctx, '눌러도 지나간다');
      await tester.pump();
      await tester.tapAt(_toastRect(tester).center);
      expect(taps, 1);
    });

    testWidgets('화면 낭독기가 문구를 한 번 읽는다(liveRegion)', (tester) async {
      _useNarrowView(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(_launcher((c) => showAppToast(c, '저장했어요'))),
      );
      await tester.tap(find.text('open'));
      await tester.pump();

      expect(find.bySemanticsLabel('저장했어요'), findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel('저장했어요'));
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      semantics.dispose();
    });

    testWidgets('종류별 아이콘과 360폭 긴 문구', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Column(
              children: [
                AppToastBar(message: '기본'),
                AppToastBar(message: '성공', kind: AppToastKind.success),
                AppToastBar(
                  message: '알림 권한이 꺼져 있어요. 기기 설정에서 알림을 허용해 주세요.',
                  kind: AppToastKind.error,
                ),
              ],
            ),
          ),
          textScale: 1.5,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.check_circle)).color,
        AppColors.onInverseSuccess,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.error)).color,
        AppColors.onInverseDanger,
      );
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
    });
  });

  group('확인 창', () {
    Future<bool?> open(
      WidgetTester tester, {
      String confirmLabel = '삭제',
      bool destructive = false,
      bool barrierDismissible = true,
      double textScale = 1,
    }) async {
      bool? result;
      await tester.pumpWidget(
        _app(
          _launcher((c) async {
            result = await showConfirmDialog(
              c,
              title: '식사 삭제',
              message: "'간식 1'과 그 안의 음식 기록을 삭제할까요? 삭제하면 되돌릴 수 없어요.",
              confirmLabel: confirmLabel,
              destructive: destructive,
              barrierDismissible: barrierDismissible,
            );
          }),
          textScale: textScale,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    // 버튼 문구는 keepAll 로 바뀌므로 버튼 타입으로 찾는다.
    Finder button(String label) => find.ancestor(
          of: find.bySemanticsLabel(label),
          matching: find.byType(FilledButton),
        );

    Color? fillOf(WidgetTester tester, String label) => tester
        .widget<Material>(
          find.descendant(of: button(label), matching: find.byType(Material)),
        )
        .color;

    testWidgets('취소는 false, 동작 버튼은 true', (tester) async {
      _useNarrowView(tester);
      bool? result;
      await tester.pumpWidget(
        _app(
          _launcher((c) async {
            result = await showConfirmDialog(
              c,
              title: '로그아웃',
              message: '로그아웃 하시겠어요?',
              confirmLabel: '로그아웃',
            );
          }),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(button('취소'));
      await tester.pumpAndSettle();
      expect(result, isFalse);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(button('로그아웃'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('바깥을 누르면 false', (tester) async {
      _useNarrowView(tester);
      bool? result;
      await tester.pumpWidget(
        _app(
          _launcher((c) async {
            result = await showConfirmDialog(
              c,
              title: '로그아웃',
              confirmLabel: '로그아웃',
            );
          }),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      expect(result, isFalse);
    });

    testWidgets('barrierDismissible: false 면 바깥을 눌러도 닫히지 않는다',
        (tester) async {
      _useNarrowView(tester);
      await open(tester, barrierDismissible: false);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget);
    });

    testWidgets('파괴적 동작은 빨강 면, 일반 동작은 밤색 면, 취소는 중립 면',
        (tester) async {
      _useNarrowView(tester);
      await open(tester, destructive: true);
      expect(fillOf(tester, '삭제'), AppColors.dangerFill);
      expect(fillOf(tester, '취소'), AppColors.bgNeutralButton);
      await tester.tap(button('취소'));
      await tester.pumpAndSettle();

      await open(tester, confirmLabel: '다시 설정');
      expect(fillOf(tester, '다시 설정'), AppColors.flameNight);
    });

    testWidgets('360폭: 짧은 문구는 나란히, 버튼은 48 이상, 취소가 왼쪽',
        (tester) async {
      _useNarrowView(tester);
      await open(tester, confirmLabel: '다시 설정');
      expect(tester.takeException(), isNull);
      final cancel = tester.getRect(button('취소'));
      final confirm = tester.getRect(button('다시 설정'));
      expect(cancel.top, confirm.top);
      expect(cancel.left, lessThan(confirm.left));
      for (final r in [cancel, confirm]) {
        expect(r.height, greaterThanOrEqualTo(AppSizes.minTouch));
        expect(r.width, greaterThanOrEqualTo(AppSizes.minTouch));
      }
    });

    testWidgets('360폭: 긴 문구는 세로로 쌓고 동작 버튼이 위', (tester) async {
      _useNarrowView(tester);
      await open(tester, confirmLabel: '기존 계정으로 로그인', textScale: 1.3);
      expect(tester.takeException(), isNull);
      final cancel = tester.getRect(button('취소'));
      final confirm = tester.getRect(button('기존 계정으로 로그인'));
      expect(confirm.bottom, lessThanOrEqualTo(cancel.top));
      expect(confirm.width, cancel.width);
      expect(cancel.height, greaterThanOrEqualTo(AppSizes.minTouch));
    });

    testWidgets('360폭·글자 2배에서도 넘치지 않는다', (tester) async {
      _useNarrowView(tester);
      await open(tester, confirmLabel: '동의하고 계속하기', textScale: 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppDialog: 본문에 입력창, 버튼 하나', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showDialog<void>(
              context: c,
              builder: (ctx) => AppDialog(
                title: '이름 변경',
                content: const AppTextField(hint: '식사 이름', maxLength: 10),
                actions: [
                  AppDialogAction(
                    label: '확인',
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AppTextField), findsOneWidget);
      expect(
        tester.getSize(button('확인')).height,
        greaterThanOrEqualTo(AppSizes.minTouch),
      );
    });
  });

  group('입력창', () {
    Future<void> pumpField(WidgetTester tester, Widget field) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
              child: field,
            ),
          ),
        ),
      );
    }

    BoxDecoration borderOf(WidgetTester tester, {int index = 0}) {
      final container = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(AppTextField),
              matching: find.byType(Container),
            ),
          )
          .where((c) => c.foregroundDecoration != null)
          .elementAt(index);
      return container.foregroundDecoration! as BoxDecoration;
    }

    Color? labelColor(WidgetTester tester, String label) =>
        tester.widget<Text>(find.text(label)).style?.color;

    testWidgets('빈 칸에도 단위가 보이고 칸 높이는 56', (tester) async {
      await pumpField(
        tester,
        const AppTextField(label: '현재 체중', suffix: 'kg', hint: '0'),
      );
      expect(find.text('kg'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      final box = find.ancestor(
        of: find.byType(TextField),
        matching: find.byType(GestureDetector),
      );
      expect(
        tester.getSize(box.first).height,
        greaterThanOrEqualTo(AppSizes.inputHeight),
      );
      expect(labelColor(tester, '현재 체중'), AppColors.textPrimary);
      expect((borderOf(tester).border! as Border).top.width, 1);
    });

    testWidgets('오류: 빨강 2px 테두리·빨강 레이블·안내 문구', (tester) async {
      await pumpField(
        tester,
        const AppTextField(
          label: '키',
          suffix: 'cm',
          errorText: '올바른 키를 다시 입력해주세요',
        ),
      );
      final side = (borderOf(tester).border! as Border).top;
      expect(side.color, AppColors.textDanger);
      expect(side.width, 2);
      expect(labelColor(tester, '키'), AppColors.textDanger);
      expect(find.bySemanticsLabel(RegExp('올바른 키를 다시 입력해주세요')),
          findsWidgets);
      expect(find.byIcon(Icons.error), findsOneWidget);
    });

    testWidgets('포커스: 받은 FocusNode 를 그대로 쓰고 네이비 2px', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await pumpField(
        tester,
        AppTextField(label: '단백질', suffix: 'g', focusNode: node),
      );
      // keyboard_actions 는 이 노드로 필드를 찾으므로 같은 노드여야 한다.
      expect(tester.widget<TextField>(find.byType(TextField)).focusNode, node);

      node.requestFocus();
      await tester.pump();
      expect(labelColor(tester, '단백질'), AppColors.brandPrimary);
      final side = (borderOf(tester).border! as Border).top;
      expect(side.color, AppColors.brandPrimary);
      expect(side.width, 2);

      node.unfocus();
      await tester.pump();
      expect(labelColor(tester, '단백질'), AppColors.textPrimary);
    });

    testWidgets('단위를 눌러도 입력이 시작된다', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await pumpField(
        tester,
        AppTextField(label: '나이', suffix: '세', focusNode: node),
      );
      await tester.tap(find.text('세'));
      await tester.pump();
      expect(node.hasFocus, isTrue);
    });

    testWidgets('반폭 두 칸: 한쪽에 오류가 떠도 다른 칸이 움직이지 않는다',
        (tester) async {
      Widget row({String? error}) => AppTextFieldRow(
            children: [
              const AppTextField(label: '나이', suffix: '세'),
              AppTextField(label: '키', suffix: 'cm', errorText: error),
            ],
          );
      await pumpField(tester, row());
      final before = tester.getRect(find.byType(TextField).first);

      await pumpField(tester, row(error: '올바른 키를 다시 입력해주세요'));
      expect(tester.takeException(), isNull);
      final after = tester.getRect(find.byType(TextField).first);
      final other = tester.getRect(find.byType(TextField).last);
      expect(after, before);
      expect(other.top, after.top);
    });

    testWidgets('360폭 반폭 칸의 오류 문구는 띄어쓰기에서만 줄바꿈한다',
        (tester) async {
      const message = '올바른 체중을 다시 입력해주세요';
      await pumpField(
        tester,
        const AppTextFieldRow(
          children: [
            AppTextField(label: '현재 체중', suffix: 'kg', errorText: message),
            AppTextField(label: '목표 체중', suffix: 'kg'),
          ],
        ),
      );
      expect(tester.takeException(), isNull);

      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(keepAll(message)),
          matching: find.byType(RichText),
        ),
      );
      // 렌더된 문단과 같은 글자·폭으로 다시 배치해 줄 시작 위치를 얻는다.
      final painter = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
      )..layout(maxWidth: paragraph.size.width);
      addTearDown(painter.dispose);
      final text = paragraph.text.toPlainText();
      final lineStarts = <int>{};
      for (var i = 0; i < text.length; i++) {
        lineStarts.add(painter.getLineBoundary(TextPosition(offset: i)).start);
      }
      expect(lineStarts.length, greaterThan(1), reason: '좁은 칸에서 여러 줄이어야 한다');
      for (final start in lineStarts.where((s) => s > 0)) {
        expect(text[start - 1], ' ', reason: '줄이 단어 중간에서 시작했다: $start');
      }
    });

    testWidgets('helperText 는 회색 안내, 오류가 있으면 오류가 대신한다', (tester) async {
      await pumpField(
        tester,
        const AppTextFieldRow(
          children: [
            AppTextField(label: '지방', suffix: 'g'),
            AppTextField(
              label: '열량',
              suffix: 'kcal',
              helperText: '비우면 자동 계산',
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      // 낭독용 문구는 입력 칸 노드에 합쳐지므로 화면 글자로 찾는다.
      final helper = find.text(keepAll('비우면 자동 계산'));
      expect(helper, findsOneWidget);
      expect(
        tester.widget<Text>(helper).style?.color,
        AppColors.textTertiary,
      );

      await pumpField(
        tester,
        const AppTextField(
          label: '열량',
          helperText: '비우면 자동 계산',
          errorText: '0 이상의 숫자로 입력해 주세요',
        ),
      );
      expect(find.text(keepAll('비우면 자동 계산')), findsNothing);
      expect(find.byIcon(Icons.error), findsOneWidget);
    });

    testWidgets('레이블 줄의 앞 장식과 오른쪽 보조 문구', (tester) async {
      await pumpField(
        tester,
        const AppTextField(
          label: '탄수화물',
          labelLeading: SizedBox(width: 8, height: 8),
          labelTrailing: '1g당 4 kcal',
          suffix: 'g',
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('1g당 4 kcal'), findsOneWidget);
    });

    testWidgets('화면 낭독기: 레이블·값·오류를 한 칸으로 읽는다', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpField(
        tester,
        const AppTextField(
          label: '키',
          suffix: 'cm',
          errorText: '올바른 키를 다시 입력해주세요',
        ),
      );
      // MergeSemantics 로 합쳐진 노드 하나에 레이블·단위·오류가 모두 들어간다.
      final data = tester.getSemantics(find.byType(TextField)).getSemanticsData();
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.label, contains('키'));
      expect(data.label, contains('cm'));
      expect(data.label, contains('올바른 키를 다시 입력해주세요'));
      semantics.dispose();
    });
  });

  group('앱 시작 로딩 화면', () {
    double opacityOf(WidgetTester tester) =>
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    // 바뀌는 중에는 앞뒤 문구가 함께 있으므로, 다 바뀐 뒤에 부른다.
    String shownCopy(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(AnimatedSwitcher),
            matching: find.byType(Text),
          ),
        )
        .data!;

    testWidgets('문구는 1초 안에는 안 보이고, 넘으면 보인다', (tester) async {
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      expect(opacityOf(tester), 0);
      await tester.pump(const Duration(milliseconds: 900));
      expect(opacityOf(tester), 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacityOf(tester), 1);
      expect(shownCopy(tester), isIn(AppLoadingScreen.copies));
    });

    testWidgets('기다림이 길어지면 문구를 돌려 쓴다', (tester) async {
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      await tester.pump(AppLoadingScreen.revealDelay);
      final first = shownCopy(tester);
      final seen = <String>{first};
      for (var i = 0; i < AppLoadingScreen.copies.length; i++) {
        await tester.pump(AppLoadingScreen.copyInterval);
        // 바뀜이 끝나 앞 문구가 빠질 때까지. 바뀜(0.2초)은 다음 문구까지의
        // 2.5초보다 훨씬 짧아 그사이 문구가 또 넘어가지 않는다.
        await tester.pumpAndSettle();
        seen.add(shownCopy(tester));
      }
      // 모든 문구를 한 번씩 거쳐 처음 문구로 돌아온다.
      expect(seen, AppLoadingScreen.copies.toSet());
      expect(shownCopy(tester), first);
      // 기다림이 끝나면 문구 타이머도 멈춘다(남은 타이머가 있으면 테스트가 실패한다).
      await tester.pumpWidget(_app(const SizedBox()));
    });

    // iOS 런치 화면이 같은 크기의 불꽃이 그림을 화면 한가운데 둔다. 여기서
    // 자리나 크기가 달라지면 런치 화면에서 넘어올 때 불꽃이가 튄다.
    testWidgets('불꽃이 몸통은 처음부터 화면 한가운데, 런치 화면과 같은 크기', (tester) async {
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      final mascot = find.byType(FlameMascot);
      final screen = tester.getSize(find.byType(Scaffold));
      // 상자는 몸통이 가운데 오도록 올라가 있다.
      final box = tester.getCenter(mascot);
      expect(box.dx, screen.width / 2);
      expect(
        box.dy + AppLoadingScreen.mascotLift,
        closeTo(screen.height / 2, 0.01),
      );
      expect(
        tester.getSize(mascot),
        const Size(
          AppSizes.launchMascotHeight * FlameMascot.aspectRatio,
          AppSizes.launchMascotHeight,
        ),
      );
      // 불꽃이는 문구처럼 서서히 나타나지 않는다(투명도 조절 밖에 있다).
      expect(
        find.ancestor(of: mascot, matching: find.byType(AnimatedOpacity)),
        findsNothing,
      );
      final widget = tester.widget<FlameMascot>(mascot);
      expect(widget.state, AppLoadingScreen.mascotState);
      // 밝은 바탕용으로 그린다(런치 화면 그림과 같은 설정).
      expect(widget.onLightSurface, isTrue);
    });

    // 런치 화면 그림도 같은 거리만큼 올라가 있어야 넘어갈 때 불꽃이가 튀지 않는다.
    test('런치 화면 그림은 로딩 화면 불꽃이와 같은 거리만큼 올라가 있다', () {
      final storyboard = File(
        'ios/Runner/Base.lproj/LaunchScreen.storyboard',
      ).readAsStringSync();
      final centerY = RegExp(
        r'<constraint firstItem="YRO-k0-Ey4" firstAttribute="centerY"[^>]*>',
      ).firstMatch(storyboard)![0]!;
      final constant = double.parse(
        RegExp(r'constant="([-0-9.]+)"').firstMatch(centerY)?[1] ?? '0',
      );
      expect(constant, closeTo(-AppLoadingScreen.mascotLift, 0.01));
    });

    testWidgets('문구가 나타나도, 글자를 키워도 불꽃이는 움직이지 않는다', (tester) async {
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      final before = tester.getRect(find.byType(FlameMascot));
      await tester.pump(AppLoadingScreen.revealDelay);
      await tester.pump(AppLoadingScreen.fadeDuration);
      expect(tester.getRect(find.byType(FlameMascot)), before);

      await tester.pumpWidget(_app(const SizedBox()));
      await tester.pumpWidget(_app(const AppLoadingScreen(), textScale: 2));
      expect(tester.getRect(find.byType(FlameMascot)), before);
    });

    testWidgets('다음 게이트가 넘겨받아도 1초를 처음부터 다시 세지 않는다',
        (tester) async {
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      await tester.pump(const Duration(milliseconds: 600));
      // 다른 자리의 새 로딩 화면(게이트가 바뀐 것과 같다).
      await tester.pumpWidget(
        _app(
          const KeyedSubtree(key: ValueKey('next'), child: AppLoadingScreen()),
        ),
      );
      expect(opacityOf(tester), 0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(opacityOf(tester), 1);
    });

    testWidgets('기다림이 끝난 뒤 다시 뜨면 처음부터 센다', (tester) async {
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      await tester.pump(AppLoadingScreen.revealDelay);
      expect(opacityOf(tester), 1);
      await tester.pumpWidget(_app(const SizedBox()));
      await tester.pumpWidget(_app(const AppLoadingScreen()));
      expect(opacityOf(tester), 0);
    });
  });

  group('비활성 버튼', () {
    // 대화창 버튼 문구는 keepAll 로 바뀌므로 읽기 레이블로 찾는다.
    Material materialOf(WidgetTester tester, String label) =>
        tester.widget<Material>(
          find
              .descendant(
                of: find.ancestor(
                  of: find.bySemanticsLabel(label),
                  matching: find.byType(FilledButton),
                ),
                matching: find.byType(Material),
              )
              .first,
        );

    testWidgets('아직 못 누르는 주요 버튼은 밤색 40% 면 + 흰 글자', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Column(
              children: [
                FilledButton(
                  onPressed: null,
                  style: AppButtonStyles.primaryCta,
                  child: const Text('다음'),
                ),
                const FilledButton(onPressed: null, child: Text('보내기')),
              ],
            ),
          ),
        ),
      );
      for (final label in ['다음', '보내기']) {
        final m = materialOf(tester, label);
        expect(m.color, AppColors.flameNight40, reason: label);
        expect(m.textStyle?.color, AppColors.textOnDark, reason: label);
      }
    });

    testWidgets('스타일 없는 채운 버튼도 켜지면 밤색 면 + 흰 글자', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: FilledButton(onPressed: () {}, child: const Text('보내기')),
          ),
        ),
      );
      final m = materialOf(tester, '보내기');
      expect(m.color, AppColors.flameNight);
      expect(m.textStyle?.color, AppColors.textOnDark);
    });

    testWidgets('처리 중인 주요 버튼은 눌리지 않아도 색을 유지한다', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: FilledButton(
              onPressed: null,
              style: AppButtonStyles.primaryCtaBusy,
              child: const Text('완료'),
            ),
          ),
        ),
      );
      expect(materialOf(tester, '완료').color, AppColors.flameNight);
    });

    testWidgets('대화창: 주 동작 비활성은 밤색 40%, 취소는 중립 면', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showDialog<void>(
              context: c,
              builder: (_) => AppDialog(
                title: '이름 변경',
                actions: [
                  AppDialogAction(
                    label: '취소',
                    variant: AppDialogActionVariant.neutral,
                    onPressed: () {},
                  ),
                  const AppDialogAction(label: '저장', onPressed: null),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(materialOf(tester, '저장').color, AppColors.flameNight40);
      expect(materialOf(tester, '취소').color, AppColors.bgNeutralButton);
    });

    testWidgets('대화창: 처리 중 버튼은 글자·색 그대로이고 눌러도 부르지 않는다', (tester) async {
      _useNarrowView(tester);
      var taps = 0;
      await tester.pumpWidget(
        _app(
          _launcher(
            (c) => showDialog<void>(
              context: c,
              builder: (_) => AppDialog(
                title: '닉네임 수정',
                actions: [
                  AppDialogAction(
                    label: '취소',
                    variant: AppDialogActionVariant.neutral,
                    busy: true,
                    onPressed: () => taps++,
                  ),
                  AppDialogAction(
                    label: '저장',
                    busy: true,
                    onPressed: () => taps++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(materialOf(tester, '저장').color, AppColors.flameNight);
      expect(materialOf(tester, '취소').color, AppColors.bgNeutralButton);
      expect(find.bySemanticsLabel('저장'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.bySemanticsLabel('저장'));
      await tester.tap(find.bySemanticsLabel('취소'));
      await tester.pump();
      expect(taps, 0);
    });

    testWidgets('입력창: 빈 helperText 는 결과 줄 한 줄 자리를 미리 잡는다', (tester) async {
      _useNarrowView(tester);
      Future<double> heightWith({String? helper, String? error}) async {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Center(
                child: AppTextField(
                  key: const ValueKey('field'),
                  helperText: helper,
                  errorText: error,
                ),
              ),
            ),
            textScale: 1.3,
          ),
        );
        return tester.getSize(find.byKey(const ValueKey('field'))).height;
      }

      final blank = await heightWith(helper: '');
      expect(await heightWith(helper: '사용할 수 있는 닉네임이에요'), blank);
      expect(await heightWith(error: '이미 사용 중인 닉네임이에요'), blank);
      expect(await heightWith(), lessThan(blank));
    });
  });

  test('keepAll 은 띄어쓰기만 남기고 단어 안을 붙인다', () {
    expect(keepAll('다시 입력'), '다\u2060시 입\u2060력');
    expect(keepAll('kg'), 'k\u2060g');
    expect(keepAll(''), '');
    expect(keepAll('없어요.\n정말'), '없\u2060어\u2060요\u2060.\n정\u2060말');
  });
}
