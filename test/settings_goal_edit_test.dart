import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 설정 > 목표 수정. 설정이 화면을 따로 열던 때에는 (1) 돌려받는 형이 어긋나
/// "저장"으로 닫히는 순간 형 오류가 났고 (2) 목표일 칸이 없어 홈에서 연 화면과
/// 달랐다. 지금은 홈에 시켜 홈 카드의 "목표 수정"과 같은 화면을 연다.
void main() {
  setUp(() {
    AuthService.debugIsGuest = true;
    FirestoreService.debugReset(
      userDoc: {
        'onboardingCompleted': true,
        'reminderPromptSeen': true,
        'homeGuideSeen': true,
      },
    );
  });

  tearDown(() {
    AuthService.debugIsGuest = null;
    FirestoreService.debugReset();
  });

  Future<void> openGoalEditFromSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MainTabShell(
          widgetActions: const Stream.empty(),
          takeInitialWidgetAction: () async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(AppTabBar), matching: find.text('설정')),
    );
    await tester.pumpAndSettle();
    final row = find.text(keepAll('목표 수정'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(GoalEditScreen), findsOneWidget);
  }

  testWidgets('홈에서 연 것과 같이 목표일 칸이 있다', (tester) async {
    await openGoalEditFromSettings(tester);

    final screen = tester.widget<GoalEditScreen>(find.byType(GoalEditScreen));
    expect(screen.showGoalDate, isTrue);
    expect(screen.recalculate, isNotNull);
    expect(find.text('목표일'), findsOneWidget);
  });

  testWidgets('탄단지를 바꾸고 저장하면 화면이 닫히고 직접 입력 목표로 저장된다', (tester) async {
    await openGoalEditFromSettings(tester);

    await tester.enterText(find.byType(TextField).at(2), '100');
    await tester.pump();
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(GoalEditScreen), findsNothing);
    expect(FirestoreService.loadFatGoal(), 100);
    expect(FirestoreService.loadGoalsSource(), GoalsSource.manual);

    // 홈 카드도 새 목표를 바로 쓴다(홈은 탭 뒤에 살아 있어 따로 다시 읽지 않는다).
    await tester.tap(
      find.descendant(of: find.byType(AppTabBar), matching: find.text('홈')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('100g'), findsWidgets);
  });

  testWidgets('바꾸지 않고 저장하면 닫히기만 하고 자동 목표가 그대로다', (tester) async {
    final before = FirestoreService.loadGoalsSource();
    await openGoalEditFromSettings(tester);

    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(GoalEditScreen), findsNothing);
    expect(FirestoreService.loadGoalsSource(), before);
  });
}
