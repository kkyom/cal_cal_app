import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 음식 검색 화면의 나가기(왼쪽 스와이프·뒤로 가기)와 직접 기록 시트의 입력 확인.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

const _rice = FoodRecord(name: '밥', carb: 65, protein: 5, fat: 1);
const _egg = FoodRecord(name: '계란', carb: 1, protein: 6, fat: 5);

/// 홈 역할의 빈 화면 위에 검색 화면을 올린다(첫 화면은 나갈 곳이 없어 스와이프를
/// 볼 수 없다).
Future<void> _pushSearch(
  WidgetTester tester, {
  List<FoodRecord> initialFoods = const [],
}) async {
  _useNarrowView(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: Text('홈')),
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<List<FoodRecord>>(
          builder: (_) =>
              FoodSearchScreen(mealName: '아침', initialFoods: initialFoods),
        ),
      );
  await tester.pumpAndSettle();
}

/// iOS 의 왼쪽 끝 스와이프는 경로가 "나가도 된다"고 답할 때만 시작된다.
RoutePopDisposition _popDisposition(WidgetTester tester) =>
    ModalRoute.of(tester.element(find.byType(FoodSearchScreen)))!
        .popDisposition;

Future<void> _systemBack(WidgetTester tester) async {
  await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);

void main() {
  group('나가기', () {
    testWidgets('바뀐 게 없으면 스와이프로 나갈 수 있고 확인 없이 닫힌다', (tester) async {
      await _pushSearch(tester);
      expect(_popDisposition(tester), RoutePopDisposition.pop);

      await _systemBack(tester);
      expect(find.byType(FoodSearchScreen), findsNothing);
      expect(find.text('홈'), findsOneWidget);
    });

    testWidgets('담아 둔 음식이 그대로면 스와이프로 나갈 수 있다', (tester) async {
      await _pushSearch(tester, initialFoods: const [_rice, _egg]);
      expect(_popDisposition(tester), RoutePopDisposition.pop);
    });

    testWidgets('바꾼 게 있으면 스와이프를 막고, 뒤로 가기는 확인 창을 띄운다', (tester) async {
      await _pushSearch(tester, initialFoods: const [_rice, _egg]);
      await tester.tap(find.byTooltip('삭제').first);
      await tester.pumpAndSettle();
      expect(_popDisposition(tester), RoutePopDisposition.doNotPop);

      await _systemBack(tester);
      expect(find.text(keepAll('저장하지 않고 나갈까요?')), findsOneWidget);
      expect(find.byType(FoodSearchScreen), findsOneWidget);
    });
  });

  group('직접 기록', () {
    Future<void> openSheet(WidgetTester tester) async {
      await _pushSearch(tester);
      await tester.tap(find.text('직접 기록'));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester) async {
      await tester.ensureVisible(_inSheet(find.text('기록 완료')));
      await tester.tap(_inSheet(find.text('기록 완료')));
      await tester.pump();
    }

    Finder field(int index) => _inSheet(find.byType(TextField)).at(index);

    testWidgets('빈 채로 누르면 무엇이 빠졌는지 알리고, 고치면 문구를 지운다', (tester) async {
      await openSheet(tester);
      await submit(tester);
      expect(find.text(keepAll('음식명을 입력해 주세요')), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);

      await tester.enterText(field(0), '닭가슴살');
      await tester.pump();
      expect(find.text(keepAll('음식명을 입력해 주세요')), findsNothing);

      await submit(tester);
      expect(find.text(keepAll('먹은 양을 숫자로 입력해 주세요')), findsOneWidget);
    });

    testWidgets('탄단지가 모두 0이거나 식이섬유가 탄수화물보다 많으면 알린다', (tester) async {
      await openSheet(tester);
      await tester.enterText(field(0), '닭가슴살');
      await tester.enterText(field(1), '100');
      await submit(tester);
      expect(
        find.text(keepAll('탄수화물·단백질·지방 중 하나는 입력해 주세요')),
        findsOneWidget,
      );

      await tester.enterText(field(2), '3');
      await tester.enterText(field(5), '5');
      await submit(tester);
      expect(
        find.text(keepAll('식이섬유는 탄수화물보다 많을 수 없어요')),
        findsOneWidget,
      );
    });

    testWidgets('입력이 맞으면 시트를 닫고 음식을 담는다', (tester) async {
      await openSheet(tester);
      await tester.enterText(field(0), '닭가슴살');
      await tester.enterText(field(1), '100');
      await tester.enterText(field(3), '23');
      await submit(tester);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('닭가슴살'), findsOneWidget);
      // 토스트가 사라질 때까지 흘려보낸다(남은 타이머가 없게).
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });
}
