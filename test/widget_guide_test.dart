import 'dart:async';

import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/calorie_dashboard.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/home_widget_service.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/notification_permission.dart';
import 'package:cal_cal_app/reminder_permission_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widget_guide.dart';
import 'package:cal_cal_app/widget_guide_art.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 위젯 안내(`docs/DESIGN_RULES.md` 11절 "권한·메뉴").

bool _show({
  bool seen = false,
  int recordedDays = 2,
  int? iosVersion = 18,
  bool? hasWidget = false,
  bool reminderPromptShownToday = false,
}) => shouldShowWidgetGuide(
  seen: seen,
  recordedDays: recordedDays,
  iosVersion: iosVersion,
  hasWidget: hasWidget,
  reminderPromptShownToday: reminderPromptShownToday,
);

void _useNarrowView(WidgetTester tester, {double width = 360}) {
  tester.view.physicalSize = Size(width * 3, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  group('띄우는 조건', () {
    test('이틀째 기록부터, 위젯이 없는 iOS 17 이상에서 띄운다', () {
      expect(_show(), isTrue);
      expect(_show(iosVersion: 17), isTrue);
      expect(_show(recordedDays: 1), isFalse);
      expect(_show(iosVersion: 16), isFalse);
      expect(_show(iosVersion: null), isFalse);
    });

    test('한 번 봤거나, 위젯이 있거나, 리마인더를 물은 날이면 띄우지 않는다', () {
      expect(_show(seen: true), isFalse);
      expect(_show(hasWidget: true), isFalse);
      expect(_show(reminderPromptShownToday: true), isFalse);
    });

    test('추가한 위젯을 못 읽었으면 띄우지 않는다', () {
      expect(_show(hasWidget: null), isFalse);
    });

    test('둘째 장은 iOS 버전의 홈 화면 편집 버튼을 따른다', () {
      expect(widgetGuideAddScene(17), WidgetGuideScene.plusButton);
      expect(widgetGuideAddScene(18), WidgetGuideScene.editMenu);
      expect(widgetGuideAddScene(26), WidgetGuideScene.editMenu);
      expect(widgetGuideAddScene(27), WidgetGuideScene.brushMenu);
      expect(widgetGuideAddScene(28), WidgetGuideScene.brushMenu);
    });

    test('앞날에 넣어둔 기록은 기록한 날로 세지 않는다', () {
      final now = DateTime(2026, 12, 29, 9);
      expect(
        recordedDayCountUntil([
          DateTime(2026, 12, 28),
          DateTime(2026, 12, 29),
          DateTime(2026, 12, 30),
        ], now),
        2,
      );
    });
  });

  group('안내 창', () {
    Future<List<String>> pump(
      WidgetTester tester, {
      int iosVersion = 18,
      double textScale = 1,
      double width = 360,
      bool reduceMotion = false,
    }) async {
      _useNarrowView(tester, width: width);
      final closed = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: WidgetGuideDialog(
              iosVersion: iosVersion,
              closeLabel: '나중에',
              onClose: () => closed.add('닫음'),
            ),
          ),
        ),
      );
      return closed;
    }

    Finder label(String text) => find.bySemanticsLabel(text);

    WidgetGuideScene scene(WidgetTester tester) =>
        tester.widget<WidgetGuideArt>(find.byType(WidgetGuideArt)).scene;

    testWidgets('버튼으로 네 장을 넘기고, 넘겨도 버튼 자리가 그대로다', (tester) async {
      final closed = await pump(tester);
      expect(scene(tester), WidgetGuideScene.widgets);
      expect(label('4장 중 1장'), findsOneWidget);
      expect(label('나중에'), findsOneWidget);
      final button = tester.getRect(find.byType(FilledButton).last);

      await tester.tap(label('방법 보기'));
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.editMenu);
      expect(label('빈 곳을 길게 눌러요'), findsOneWidget);
      // 다른 장의 글은 겹쳐 있어도 읽기 도구에 잡히지 않는다.
      expect(find.semantics.byLabel('빈 곳을 길게 눌러요'), findsOne);
      expect(find.semantics.byLabel('홈 화면에 불꽃이 두기'), findsNothing);
      expect(tester.getRect(find.byType(FilledButton).last), button);

      await tester.tap(label('이전'));
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.widgets);
      await tester.tap(label('방법 보기'));
      await tester.pumpAndSettle();
      await tester.tap(label('다음'));
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.gallery);
      expect(label('4장 중 3장'), findsOneWidget);
      expect(tester.getRect(find.byType(FilledButton).last), button);

      await tester.tap(label('다음'));
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.lockScreen);
      expect(label('4장 중 4장'), findsOneWidget);
      expect(label('잠금 화면에도 둘 수 있어요'), findsOneWidget);
      expect(
        label("길게 눌러 '사용자화'로 들어가요.\n'위젯 추가'에서 '먹든말든'을 찾아요."),
        findsOneWidget,
      );
      expect(tester.getRect(find.byType(FilledButton).last), button);
      expect(closed, isEmpty);

      await tester.tap(label('확인했어요'));
      expect(closed, ['닫음']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('그림이나 글을 밀어도 넘어간다', (tester) async {
      await pump(tester);
      await tester.fling(
        find.byType(WidgetGuideArt),
        const Offset(-200, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.editMenu);
      await tester.flingFrom(
        tester.getCenter(label('빈 곳을 길게 눌러요')),
        const Offset(-150, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.gallery);
    });

    testWidgets('"다음"을 빠르게 두 번 눌러도 마지막 장이 닫히지 않는다', (tester) async {
      final closed = await pump(tester);
      await tester.tap(label('방법 보기'));
      await tester.pumpAndSettle();
      await tester.tap(label('다음'));
      await tester.pumpAndSettle();
      final button = tester.getCenter(find.byType(FilledButton).last);
      await tester.tapAt(button);
      await tester.pump();
      // 그림이 절반을 넘어 버튼이 "확인했어요"로 바뀐 뒤, 아직 넘어가는 중이다.
      await tester.pump(const Duration(milliseconds: 200));
      expect(label('확인했어요'), findsOneWidget);
      await tester.tapAt(button);
      await tester.pumpAndSettle();
      expect(closed, isEmpty);
      expect(scene(tester), WidgetGuideScene.lockScreen);
    });

    testWidgets('iOS 17은 "편집" 대신 "+" 버튼을 알린다', (tester) async {
      await pump(tester, iosVersion: 17);
      await tester.tap(label('방법 보기'));
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.plusButton);
      expect(label("왼쪽 위에 '+' 버튼이 나타나요.\n그 버튼을 눌러주세요."), findsOneWidget);
    });

    testWidgets('iOS 27은 "편집" 대신 붓 버튼을 알린다', (tester) async {
      await pump(tester, iosVersion: 27);
      await tester.tap(label('방법 보기'));
      await tester.pumpAndSettle();
      expect(scene(tester), WidgetGuideScene.brushMenu);
      expect(label("왼쪽 위에 붓 버튼이 나타나요.\n눌러서 '위젯 추가'를 골라주세요."), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('동작 줄이기면 바로 넘어간다', (tester) async {
      await pump(tester, reduceMotion: true);
      await tester.tap(label('방법 보기'));
      await tester.pump();
      expect(scene(tester), WidgetGuideScene.editMenu);
    });

    testWidgets('동작 줄이기에서도 두 번 누른 "다음"이 마지막 장을 닫지 않는다', (tester) async {
      final closed = await pump(tester, reduceMotion: true);
      await tester.tap(label('방법 보기'));
      await tester.pump(AppMotion.dialogPage);
      await tester.tap(label('다음'));
      await tester.pump(AppMotion.dialogPage);
      final button = tester.getCenter(find.byType(FilledButton).last);
      await tester.tapAt(button);
      await tester.pump(const Duration(milliseconds: 100));
      expect(label('확인했어요'), findsOneWidget);
      await tester.tapAt(button);
      await tester.pump(AppMotion.dialogPage);
      expect(closed, isEmpty);

      // 잠깐 뒤에는 눌린다.
      await tester.tapAt(button);
      expect(closed, ['닫음']);
    });

    testWidgets('한 장의 버튼이라도 쌓이면 모든 장에서 쌓아 자리가 그대로다', (tester) async {
      await pump(tester, width: 320, textScale: 1.25);
      final buttons = find.byType(FilledButton);
      List<Rect> rects() => [
        for (var i = 0; i < 2; i++) tester.getRect(buttons.at(i)),
      ];
      final first = rects();
      expect(first[0].left, first[1].left);
      for (final next in ['방법 보기', '다음', '다음']) {
        await tester.tap(label(next));
        await tester.pumpAndSettle();
        expect(rects(), first);
      }
    });

    testWidgets('360폭·글자 2배에서도 넘치지 않는다', (tester) async {
      await pump(tester, textScale: 2);
      for (var i = 0; i < 4; i++) {
        expect(tester.takeException(), isNull);
        if (i < 3) {
          await tester.tap(label(i == 0 ? '방법 보기' : '다음'));
          await tester.pumpAndSettle();
        }
      }
      expect(scene(tester), WidgetGuideScene.lockScreen);
    });
  });

  group('실제 홈', () {
    const channel = MethodChannel('home_widget');
    late List<Map<String, Object>> installed;

    setUp(() {
      installed = [];
      AuthService.debugIsGuest = true;
      SharedPreferences.setMockInitialValues({});
      HomeWidgetService.debugIosMajorVersion = 18;
      NotificationPermission.debugState = NotificationPermissionState.notAsked;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async =>
                call.method == 'getInstalledWidgets' ? installed : null,
          );
    });
    tearDown(() {
      AuthService.debugIsGuest = null;
      HomeWidgetService.debugIosMajorVersion = null;
      NotificationPermission.debugState = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      FirestoreService.debugReset();
    });

    const food = FoodRecord(name: '김밥', carb: 60, protein: 10, fat: 8);

    void recordYesterday() {
      final now = DateTime.now();
      FirestoreService.saveMealsForDate(
        DateTime(now.year, now.month, now.day - 1),
        [
          MealEntry(name: '점심', foods: const [food]),
        ],
        goalKcal: 2000,
      );
    }

    Future<void> pumpHome(
      WidgetTester tester, {
      bool reminderSeen = true,
    }) async {
      FirestoreService.debugReset(
        userDoc: {
          'onboardingCompleted': true,
          'homeGuideSeen': true,
          'reminderPromptSeen': reminderSeen,
        },
      );
      _useNarrowView(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MainTabShell(
            widgetActions: const Stream.empty(),
            takeInitialWidgetAction: () async => null,
          ),
        ),
      );
      await tester.pump();
    }

    Finder barItem(String label) =>
        find.descendant(of: find.byType(AppTabBar), matching: find.text(label));

    Future<void> record(WidgetTester tester) async {
      final home =
          tester.state(find.byType(CalorieDashboardPage, skipOffstage: false))
              as HomeTabActions;
      unawaited(home.recordFood(food, method: 'test'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('점심'),
        ),
      );
      // 연출과 토스트가 끝날 때까지.
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    testWidgets('첫날에는 안 뜨고, 이틀째 기록하면 연출이 끝난 뒤 한 번만 뜬다', (tester) async {
      await pumpHome(tester);
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);

      recordYesterday();
      await record(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsOneWidget);
      expect(FirestoreService.loadWidgetGuideSeen(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('widgetGuide.seen'), isTrue);

      // 바깥을 눌러도 닫힌다.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(WidgetGuideDialog), findsNothing);
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('이 기기에서 봤으면 다른 계정에서도 안 뜬다', (tester) async {
      SharedPreferences.setMockInitialValues({'widgetGuide.seen': true});
      await pumpHome(tester);
      recordYesterday();
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
    });

    testWidgets('위젯을 이미 추가했으면 안 뜬다', (tester) async {
      installed = [
        {'family': 'systemSmall', 'kind': 'CalCalRemainingWidget'},
      ];
      await pumpHome(tester);
      recordYesterday();
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      expect(FirestoreService.loadWidgetGuideSeen(), isFalse);
    });

    testWidgets('리마인더를 물은 날에는 다음 기록에서도 안 뜬다', (tester) async {
      await pumpHome(tester, reminderSeen: false);
      recordYesterday();
      await record(tester);
      await settle(tester);
      expect(find.byType(ReminderPromptDialog), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('나중에'));
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      expect(FirestoreService.loadWidgetGuideSeen(), isFalse);
    });

    testWidgets('홈이 안 보이면 안 뜨고, 홈에서 기록할 때 뜬다', (tester) async {
      await pumpHome(tester);
      recordYesterday();
      await tester.tap(barItem('마이 식단'));
      await tester.pump();
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      expect(FirestoreService.loadWidgetGuideSeen(), isFalse);

      await tester.tap(barItem('홈'));
      await settle(tester);
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsOneWidget);
      // 열어 둔 채 끝내면 "이미 띄우는 중" 표시가 다음 테스트까지 남는다.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    });

    testWidgets('기록 메뉴가 펼쳐져 있으면 미루고, 접고 기록할 때 뜬다', (tester) async {
      await pumpHome(tester);
      recordYesterday();
      await record(tester);
      await tester.tap(find.bySemanticsLabel('기록 추가'));
      await settle(tester);
      expect(find.bySemanticsLabel('닫기'), findsWidgets);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      expect(FirestoreService.loadWidgetGuideSeen(), isFalse);

      await tester.tap(find.bySemanticsLabel('닫기').last);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsNothing);
      await record(tester);
      await settle(tester);
      expect(find.byType(WidgetGuideDialog), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    });

    testWidgets('설정의 "위젯 추가 방법"에서 다시 보고, 첫 장 버튼은 "닫기"다', (tester) async {
      await pumpHome(tester);
      await tester.tap(barItem('설정'));
      await tester.pumpAndSettle();
      final row = find.bySemanticsLabel(RegExp('위젯 추가 방법'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(WidgetGuideDialog), findsOneWidget);
      // 설정에서 봤어도 본 것이라 기록 뒤에 다시 띄우지 않는다.
      expect(FirestoreService.loadWidgetGuideSeen(), isTrue);
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(WidgetGuideDialog), findsNothing);
    });

    testWidgets('iOS 16이면 설정에 줄이 없다', (tester) async {
      HomeWidgetService.debugIosMajorVersion = 16;
      await pumpHome(tester);
      await tester.tap(barItem('설정'));
      await tester.pumpAndSettle();
      expect(find.text(keepAll('불꽃이 안내 다시 보기')), findsOneWidget);
      expect(find.text(keepAll('위젯 추가 방법')), findsNothing);
    });
  });
}
