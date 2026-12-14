import 'package:cal_cal_app/home_meal_list.dart';
import 'package:cal_cal_app/models.dart';
import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 홈 식단 기록 목록(Figma 15절): 요약 문구, 조사, 길게 누르기, 메뉴, 순서 햅틱.

FoodRecord _food(String name) =>
    FoodRecord(name: name, carb: 10, protein: 5, fat: 2);

MealEntry _meal(
  String name, {
  bool isFixed = false,
  List<String> foods = const [],
}) => MealEntry(
  name: name,
  isFixed: isFixed,
  foods: [for (final f in foods) _food(f)],
);

/// 햅틱 호출(`HapticFeedback.vibrate`의 종류)을 모은다.
List<String> _recordHaptics(WidgetTester tester) {
  final log = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      log.add(call.arguments as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return log;
}

const _medium = 'HapticFeedbackType.mediumImpact';

/// 높이 80인 항목 넷(위 끝 0, 80, 160, 240).
final _rows = [for (var i = 0; i < 4; i++) Rect.fromLTWH(0, i * 80.0, 300, 80)];

void main() {
  group('mealFoodSummary', () {
    test('음식 수에 따라 줄인다', () {
      expect(mealFoodSummary(_meal('아침')), '아직 기록이 없어요');
      expect(mealFoodSummary(_meal('아침', foods: ['현미밥'])), '현미밥');
      expect(mealFoodSummary(_meal('아침', foods: ['현미밥', '계란'])), '현미밥, 계란');
      expect(
        mealFoodSummary(_meal('아침', foods: ['현미밥', '계란', '김치'])),
        '현미밥 외 2개',
      );
    });
  });

  group('withObjectParticle', () {
    test('끝 글자 받침으로 을/를을 고른다', () {
      expect(withObjectParticle('야식'), '야식을');
      expect(withObjectParticle('샐러드'), '샐러드를');
    });

    test('숫자는 읽는 소리의 받침을 따른다', () {
      expect(withObjectParticle('간식 1'), '간식 1을');
      expect(withObjectParticle('간식 2'), '간식 2를');
      expect(withObjectParticle('간식 10'), '간식 10을');
    });

    test('받침을 알 수 없으면 을(를)', () {
      expect(withObjectParticle('Snack'), 'Snack을(를)');
    });
  });

  group('reorderInsertIndex', () {
    test('끄는 카드가 다음 카드의 아래쪽 절반에 닿으면 그 뒤로 간다', () {
      // 80 + 41: 아래 끝(201)이 셋째 카드 가운데(200)를 넘었다.
      expect(
        reorderInsertIndex(
          items: _rows,
          dragIndex: 1,
          insertIndex: 1,
          proxyTop: 121,
        ),
        3,
      );
      // 80 + 39: 아직 가운데 앞이라 제자리.
      expect(
        reorderInsertIndex(
          items: _rows,
          dragIndex: 1,
          insertIndex: 1,
          proxyTop: 119,
        ),
        1,
      );
    });

    test('위로 끌어 앞 카드의 위쪽 절반에 들어가면 그 앞으로 간다', () {
      expect(
        reorderInsertIndex(
          items: _rows,
          dragIndex: 2,
          insertIndex: 2,
          proxyTop: 100,
        ),
        1,
      );
    });
  });

  group('ReorderSlotHaptics', () {
    test('보이는 자리가 바뀔 때만 한 번씩 부른다', () {
      var clicks = 0;
      final haptics = ReorderSlotHaptics(onSlotChanged: () => clicks++)
        ..pointerDown(const Offset(10, 100))
        ..start(1, _rows);

      haptics.pointerMove(const Offset(10, 141)); // 셋째 자리 뒤로
      expect(clicks, 1);
      haptics.pointerMove(const Offset(10, 100)); // 제자리로 돌아옴
      expect(clicks, 2);
      // 제자리를 가리키는 값(2 → 1)만 바뀌어 보이는 자리는 그대로다.
      haptics.pointerMove(const Offset(10, 95));
      expect(clicks, 2);

      haptics
        ..end()
        ..pointerMove(const Offset(10, 141));
      expect(clicks, 2);
    });

    test('항목 자리를 못 쟀으면 내지 않는다', () {
      var clicks = 0;
      ReorderSlotHaptics(onSlotChanged: () => clicks++)
        ..pointerDown(const Offset(10, 100))
        ..start(1, null)
        ..pointerMove(const Offset(10, 141));
      expect(clicks, 0);
    });
  });

  group('MealCard', () {
    Future<void> pumpCard(WidgetTester tester, Widget card) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(padding: const EdgeInsets.all(16), child: card),
            ),
          ),
        );

    testWidgets('짧게 누르면 onTap, 햅틱 없음', (tester) async {
      final haptics = _recordHaptics(tester);
      var taps = 0;
      await pumpCard(
        tester,
        MealCard(meal: _meal('아침', isFixed: true), onTap: () => taps++),
      );
      await tester.tap(find.byType(MealCard));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(haptics, isEmpty);
    });

    testWidgets('길게 누르면 햅틱과 함께 카드 자리를 넘긴다', (tester) async {
      final haptics = _recordHaptics(tester);
      Rect? anchor;
      await pumpCard(
        tester,
        MealCard(
          meal: _meal('간식 1', foods: ['바나나']),
          onTap: () {},
          onLongPress: (rect) => anchor = rect,
        ),
      );
      await tester.longPress(find.byType(MealCard));
      await tester.pumpAndSettle();
      expect(haptics, [_medium]);
      expect(anchor, tester.getRect(find.byType(MealCard)));
    });

    testWidgets('누르고 있는 동안 줄어든다', (tester) async {
      await pumpCard(
        tester,
        MealCard(meal: _meal('간식 1'), onTap: () {}, onLongPress: (_) {}),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(MealCard)),
      );
      await tester.pump(kPressTimeout);
      await tester.pump(const Duration(milliseconds: 300));
      final scale = tester
          .widget<Transform>(
            find.descendant(
              of: find.byType(MealCard),
              matching: find.byType(Transform),
            ),
          )
          .transform
          .entry(0, 0);
      expect(scale, lessThan(1));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('누르는 중에 카드가 빠져도 오류가 없다', (tester) async {
      await pumpCard(
        tester,
        MealCard(meal: _meal('간식 1'), onTap: () {}, onLongPress: (_) {}),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(MealCard)),
      );
      await tester.pump(kPressTimeout);
      await pumpCard(tester, const SizedBox());
      expect(tester.takeException(), isNull);
      await gesture.up();
    });
  });

  group('showMealMenu', () {
    /// 빈 화면에 메뉴를 띄우고, 닫힐 때 고른 것을 주는 Future 를 돌려준다.
    Future<Future<MealMenuAction?>> openMenu(
      WidgetTester tester, {
      Rect anchor = const Rect.fromLTWH(16, 100, 300, 72),
    }) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      final result = showMealMenu(context, anchor: anchor, meal: _meal('간식 1'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('고른 것을 돌려준다', (tester) async {
      for (final (label, action) in [
        ('이름 바꾸기', MealMenuAction.rename),
        ('삭제', MealMenuAction.delete),
      ]) {
        final result = await openMenu(tester);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(await result, action);
      }
    });

    testWidgets('알약은 카드 바로 아래, 덮개를 누르면 null', (tester) async {
      final result = await openMenu(tester);
      expect(tester.getTopLeft(find.text('이름 바꾸기')).dy, greaterThan(172));
      await tester.tapAt(const Offset(8, 590));
      await tester.pumpAndSettle();
      expect(find.text('이름 바꾸기'), findsNothing);
      expect(await result, isNull);
    });

    testWidgets('메뉴 위 카드 글자에 기본 밑줄이 없다', (tester) async {
      await openMenu(tester);
      final name = tester.widget<RichText>(
        find.descendant(
          of: find.byType(MealCard),
          matching: find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText() == '간식 1',
          ),
        ),
      );
      expect(name.text.style?.decoration, isNot(TextDecoration.underline));
    });

    testWidgets('아래에 자리가 모자라면 카드 위에 띄운다', (tester) async {
      await openMenu(tester, anchor: const Rect.fromLTWH(16, 500, 300, 72));
      expect(tester.getBottomLeft(find.text('삭제')).dy, lessThan(500));
    });
  });
}
