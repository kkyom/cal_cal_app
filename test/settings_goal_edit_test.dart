import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/settings_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 설정 > 목표 수정. 화면이 돌려주는 형과 여는 쪽의 형이 어긋나면 "저장"으로
/// 닫히는 순간 형 오류가 나서 저장도 안 되고 화면도 닫히지 않는다.
void main() {
  setUp(() {
    AuthService.debugIsGuest = true;
    FirestoreService.debugReset();
  });

  tearDown(() {
    AuthService.debugIsGuest = null;
    FirestoreService.debugReset();
  });

  Future<void> openGoalEdit(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SettingsScreen(key: UniqueKey()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(keepAll('목표 수정')));
    await tester.tap(find.text(keepAll('목표 수정')));
    await tester.pumpAndSettle();
    expect(find.byType(GoalEditScreen), findsOneWidget);
  }

  testWidgets('탄단지를 바꾸고 저장하면 화면이 닫히고 직접 입력 목표로 저장된다', (tester) async {
    await openGoalEdit(tester);

    await tester.enterText(find.byType(TextField).at(2), '100');
    await tester.pump();
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(GoalEditScreen), findsNothing);
    expect(FirestoreService.loadFatGoal(), 100);
    expect(FirestoreService.loadGoalsSource(), GoalsSource.manual);
  });

  testWidgets('바꾸지 않고 저장하면 닫히기만 하고 자동 목표가 그대로다', (tester) async {
    final before = FirestoreService.loadGoalsSource();
    await openGoalEdit(tester);

    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(GoalEditScreen), findsNothing);
    expect(FirestoreService.loadGoalsSource(), before);
  });
}
