import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_photo_analysis.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/my_diet_card.dart';
import 'package:cal_cal_app/my_diet_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 마이 식단 탭에서 음식 더하기: 빈 상태 '음식 추가', 제목 줄 '추가' 메뉴
/// ('음식 검색'·'직접 입력'), '마이 식단에 추가' 검색에서 바로 저장, 직접 입력
/// 저장과 '직접 입력' 꼬리표, 예전 데이터 읽기.

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);

Finder _pill(String label) => find.widgetWithText(MenuPill, label);

FoodItem _item(
  String name, {
  String kcal = '77',
  String code = '',
  String brand = '',
}) => FoodItem.fromApiRow({
  'FOOD_CD': code,
  'FOOD_NM_KR': name,
  'BRAND_DISPLAY': brand,
  'AMT_NUM1': kcal,
  'AMT_NUM6': '20',
}, name);

Map<String, dynamic> _doc(List<MyDietItem> items) => {
  'items': [for (final e in items) e.toMap()],
};

/// 탭으로 연 마이 식단. 식사에 기록한 것을 돌려준다(이 화면의 더하기는 식사에
/// 기록하지 않아야 한다).
Future<List<FoodRecord>> _pumpTab(
  WidgetTester tester, {
  FoodSearchRequest? search,
}) async {
  _useNarrowView(tester);
  final recorded = <FoodRecord>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: MyDietScreen(
        onRecord: (record) async => recorded.add(record),
        search: search,
      ),
    ),
  );
  return recorded;
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// 검색창에 쓰고 디바운스·검색이 끝날 때까지 흘린다.
Future<void> _typeQuery(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField).first, query);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
  await tester.pump();
}

/// 토스트가 사라질 때까지 흘려보낸다(남은 타이머가 없게).
Future<void> _waitToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

/// 시트 칸: 음식명 0, 기준량(먹은 양) 1, 탄수화물 2, 단백질 3, 지방 4.
Finder _field(int index) => _inSheet(find.byType(TextField)).at(index);

Future<void> _fill(
  WidgetTester tester, {
  String? name,
  required String amount,
  required String carb,
  required String protein,
  required String fat,
}) async {
  if (name != null) await tester.enterText(_field(0), name);
  await tester.enterText(_field(1), amount);
  await tester.enterText(_field(2), carb);
  await tester.enterText(_field(3), protein);
  await tester.enterText(_field(4), fat);
}

Future<void> _submitMyDiet(WidgetTester tester) async {
  final button = _inSheet(find.text('마이 식단에 저장'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
}

/// 탭 빈 상태의 제목(게스트 화면과 같은 문구).
const String _emptyHeadline = '자주 먹는 음식을 모아두고 바로\u00A0기록해요';

void main() {
  setUp(FirestoreService.debugReset);
  tearDown(FirestoreService.debugReset);

  group('빈 상태', () {
    testWidgets('쓰임새와 "음식 추가"를 두고 제목 줄 "추가"는 숨긴다. 누르면 그 아래 '
        '가운데에 "음식 검색"·"직접 입력"이 뜬다', (tester) async {
      await _pumpTab(tester);
      expect(find.text(keepAll(_emptyHeadline)), findsOneWidget);
      expect(find.text(keepAll('식사를 기록할 때 별을 눌러도\u00A0저장돼요')), findsOneWidget);
      expect(find.byIcon(Icons.star_border), findsNothing);
      expect(find.text('추가'), findsNothing);
      final button = find.widgetWithText(FilledButton, '음식 추가');
      expect(button, findsOneWidget);
      final buttonRect = tester.getRect(button);

      await _tapAndSettle(tester, button);
      expect(_pill('음식 검색'), findsOneWidget);
      expect(_pill('직접 입력'), findsOneWidget);
      final first = tester.getRect(_pill('음식 검색'));
      expect(first.top, greaterThan(buttonRect.bottom));
      expect(first.center.dx, closeTo(buttonRect.center.dx, 0.5));
      expect(tester.takeException(), isNull);
    });
  });

  group('제목 줄 "추가"', () {
    testWidgets('저장한 음식이 있으면 보이고, 메뉴를 바로 아래 오른쪽 끝에 맞춰 '
        '띄운다. "추가" 자리를 다시 누르면 메뉴만 닫힌다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: '1', food: _item('닭가슴살'))]),
      );
      await _pumpTab(tester);
      expect(find.text(keepAll(_emptyHeadline)), findsNothing);
      final add = find.widgetWithText(TextButton, '추가');
      expect(add, findsOneWidget);
      final addRect = tester.getRect(add);
      expect(addRect.height, greaterThanOrEqualTo(AppSizes.minTouch));
      // 읽기 도구에는 빈 상태 버튼과 같은 이름으로 읽힌다.
      expect(find.bySemanticsLabel('음식 추가'), findsOneWidget);

      await _tapAndSettle(tester, add);
      final pill = tester.getRect(_pill('음식 검색'));
      expect(pill.top, greaterThan(addRect.bottom));
      expect(pill.right, closeTo(addRect.right, 0.5));

      await tester.tapAt(addRect.center);
      await tester.pumpAndSettle();
      expect(_pill('음식 검색'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(MyDietSearchScreen), findsNothing);
    });

    testWidgets('작은 알약이고 오른쪽 끝이 카드와 맞는다. 메뉴를 열어도 크기와 '
        '자리가 그대로다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: '1', food: _item('닭가슴살'))]),
      );
      await _pumpTab(tester);
      final add = find.widgetWithText(TextButton, '추가');
      // 탭 영역(48)이 아니라 색이 칠해진 면.
      Rect face(Finder button) => tester.getRect(
        find.descendant(of: button, matching: find.byType(Material)),
      );
      final before = face(add);
      expect(before.height, AppSizes.pillSmallHeight);
      final card = tester.getRect(
        find
            .ancestor(of: find.text('닭가슴살'), matching: find.byType(Material))
            .first,
      );
      expect(before.right, closeTo(card.right, 0.5));

      await _tapAndSettle(tester, add);
      // 아래 화면의 버튼과 덮개 위에 다시 그린 버튼.
      expect(add, findsNWidgets(2));
      expect(face(add.last), rectMoreOrLessEquals(before, epsilon: 0.5));
    });

    testWidgets('검색 화면에서 push 한 마이 식단에는 "추가"가 없다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: '1', food: _item('닭가슴살'))]),
      );
      _useNarrowView(tester);
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: const MyDietScreen()),
      );
      expect(find.text('닭가슴살'), findsOneWidget);
      expect(find.text('추가'), findsNothing);
      expect(find.byType(AppPageTitle), findsNothing);
    });
  });

  group('음식 검색', () {
    testWidgets('결과를 누르면 상세 없이 바로 저장해 "저장됨"으로 바뀌고, 다시 '
        '누르면 저장을 취소한다. 이미 저장한 음식은 처음부터 "저장됨"이다. 식사에는 '
        '기록하지 않는다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          MyDietItem(
            id: '1',
            food: _item('닭가슴살 샐러드', kcal: '245'),
          ),
        ]),
      );
      final recorded = await _pumpTab(
        tester,
        search: (q) async => (
          items: [
            _item('닭가슴살'),
            _item('닭가슴살 샐러드', kcal: '245'),
          ],
          error: null,
        ),
      );
      await _tapAndSettle(tester, find.widgetWithText(TextButton, '추가'));
      await _tapAndSettle(tester, _pill('음식 검색'));
      expect(find.byType(MyDietSearchScreen), findsOneWidget);
      expect(find.text('마이 식단에 추가'), findsOneWidget);
      // 고르고 들어왔으니 검색창에 바로 쓸 수 있다.
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );

      await _typeQuery(tester, '닭가슴살');
      Finder inResults(Finder f) =>
          find.descendant(of: find.byType(ListView), matching: f);
      expect(inResults(find.text('저장됨')), findsOneWidget);
      expect(inResults(find.byIcon(LucideIcons.plus)), findsOneWidget);

      await tester.tap(inResults(find.text('닭가슴살')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(FoodDetailScreen), findsNothing);
      expect(inResults(find.text('저장됨')), findsNWidgets(2));
      expect(find.text('마이 식단에 저장했어요'), findsOneWidget);
      final saved = FirestoreService.loadMyDiet();
      expect(saved.map((e) => e.food.name), ['닭가슴살 샐러드', '닭가슴살']);
      expect(saved.last.isManual, isFalse);

      await _waitToast(tester);
      // 읽기 도구에는 '저장됨' 카드도 버튼이고, 누르면 취소된다고 알린다.
      expect(
        tester.getSemantics(inResults(find.text('닭가슴살'))),
        isSemantics(isButton: true, hint: '누르면 저장을 취소해요'),
      );

      // '저장됨'을 다시 누르면 저장을 취소한다(식사 검색의 별과 같은 문구).
      await tester.tap(inResults(find.text('닭가슴살')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('마이 식단에서 삭제했어요'), findsOneWidget);
      expect(FirestoreService.loadMyDiet().map((e) => e.food.name), [
        '닭가슴살 샐러드',
      ]);
      expect(inResults(find.text('저장됨')), findsOneWidget);
      expect(inResults(find.byIcon(LucideIcons.plus)), findsOneWidget);
      await _waitToast(tester);

      // 처음부터 '저장됨'이던 음식도 같다. 한 번 더 누르면 다시 저장한다.
      await tester.tap(inResults(find.text('닭가슴살 샐러드')));
      await tester.pump();
      expect(FirestoreService.loadMyDiet(), isEmpty);
      await tester.tap(inResults(find.text('닭가슴살 샐러드')));
      await tester.tap(inResults(find.text('닭가슴살')));
      await tester.pump();
      expect(FirestoreService.loadMyDiet(), hasLength(2));
      await _waitToast(tester);

      // 돌아가면 탭 목록에 보이고, 식사에는 아무것도 기록하지 않았다.
      await _tapAndSettle(tester, find.byTooltip('Back'));
      expect(find.byType(MyDietSearchScreen), findsNothing);
      expect(find.text('닭가슴살'), findsOneWidget);
      expect(recorded, isEmpty);
    });

    testWidgets('결과가 없으면 검색어를 넣어 알리고, "직접 입력"은 검색어를 음식명에 '
        '채운 시트를 연다', (tester) async {
      final recorded = await _pumpTab(
        tester,
        search: (q) async => (items: const <FoodItem>[], error: null),
      );
      await _tapAndSettle(tester, find.widgetWithText(FilledButton, '음식 추가'));
      await _tapAndSettle(tester, _pill('음식 검색'));
      await _typeQuery(tester, '엄마표 된장찌개');
      expect(find.text(keepAll("'엄마표 된장찌개' 검색 결과가 없어요")), findsOneWidget);

      await _tapAndSettle(tester, find.widgetWithText(FilledButton, '직접 입력'));
      expect(_inSheet(find.text('직접 입력')), findsOneWidget);
      expect(tester.widget<TextField>(_field(0)).controller!.text, '엄마표 된장찌개');
      expect(_inSheet(find.text('기준량')), findsOneWidget);
      expect(_inSheet(find.text('먹은 양')), findsNothing);
      // 주 버튼이고, '마이 식단에도 저장' 스위치는 없다.
      final submit = find.ancestor(
        of: _inSheet(find.text('마이 식단에 저장')),
        matching: find.byType(FilledButton),
      );
      expect(
        tester.widget<FilledButton>(submit).style,
        same(AppButtonStyles.primaryCta),
      );
      expect(_inSheet(find.byType(AppSwitch)), findsNothing);

      await _fill(tester, amount: '300', carb: '14', protein: '13', fat: '8');
      await _submitMyDiet(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('마이 식단에 저장했어요'), findsOneWidget);
      final saved = FirestoreService.loadMyDiet().single;
      expect(saved.food.name, '엄마표 된장찌개');
      expect(saved.food.servingAmount, 300);
      expect(saved.isManual, isTrue);
      expect(recorded, isEmpty);
      await _waitToast(tester);
    });
  });

  group('직접 입력', () {
    Future<void> openManual(WidgetTester tester, String menuButton) async {
      await _tapAndSettle(tester, find.text(menuButton));
      await _tapAndSettle(tester, _pill('직접 입력'));
    }

    testWidgets('저장하면 목록에 "직접 입력" 꼬리표가 붙는다. 기준량이 비거나 같은 '
        '음식이 이미 있으면 시트에서 막는다', (tester) async {
      final recorded = await _pumpTab(tester);
      await openManual(tester, '음식 추가');
      expect(_inSheet(find.text('직접 입력')), findsOneWidget);

      await tester.enterText(_field(0), '회사 앞 포케');
      await _submitMyDiet(tester);
      expect(find.text(keepAll('기준량을 숫자로 입력해주세요')), findsOneWidget);

      await _fill(tester, amount: '350', carb: '52', protein: '28', fat: '14');
      await _submitMyDiet(tester);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('회사 앞 포케'), findsOneWidget);
      expect(find.text('직접 입력'), findsOneWidget);
      expect(recorded, isEmpty);
      await _waitToast(tester);

      await openManual(tester, '추가');
      await _fill(
        tester,
        name: '회사 앞 포케',
        amount: '350',
        carb: '52',
        protein: '28',
        fat: '14',
      );
      await _submitMyDiet(tester);
      expect(find.text(keepAll('마이 식단에 같은 음식이 이미 있어요')), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(FirestoreService.loadMyDiet(), hasLength(1));
    });

    testWidgets('들어온 길이 없는 예전 항목은 꼬리표 없이 보인다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: {
          'items': [
            {'id': '1', 'food': _item('그릭요거트').toJson()},
            {'id': '2', 'food': _item('엄마표 된장찌개').toJson(), 'source': 'manual'},
          ],
        },
      );
      await _pumpTab(tester);
      expect(find.text('그릭요거트'), findsOneWidget);
      expect(find.text('엄마표 된장찌개'), findsOneWidget);
      expect(find.text('직접 입력'), findsOneWidget);
      final tagY = tester.getCenter(find.text('직접 입력')).dy;
      expect(tagY, closeTo(tester.getCenter(find.text('엄마표 된장찌개')).dy, 1));
    });
  });

  group('카드 브랜드 줄 (Figma 45절 가)', () {
    testWidgets('이름이 같은 다른 회사 상품은 이름 바로 위 브랜드로 가려진다. '
        '브랜드가 없는 음식과 직접 입력한 음식에는 줄이 없다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          MyDietItem(
            id: 'a',
            food: _item('가래떡', code: 'P1', brand: '춘희네쑥개떡'),
          ),
          MyDietItem(
            id: 'b',
            food: _item('가래떡', code: 'P2', brand: '경기떡집'),
          ),
          MyDietItem(id: 'c', food: _item('삶은 달걀')),
          MyDietItem(
            id: 'd',
            food: _item('엄마표 된장찌개'),
            source: MyDietSource.manual,
          ),
        ]),
      );
      await _pumpTab(tester);

      expect(find.text('가래떡'), findsNWidgets(2));
      expect(find.byType(FoodBrandLine), findsNWidgets(2));
      for (final (index, brand) in ['춘희네쑥개떡', '경기떡집'].indexed) {
        final brandRect = tester.getRect(find.text(brand));
        final nameRect = tester.getRect(find.text('가래떡').at(index));
        expect(brandRect.left, nameRect.left);
        expect(brandRect.bottom, closeTo(nameRect.top, 0.5));
      }
      // kcal 이 탄단지보다 먼저 보이게 탄단지 줄만 한 단계 작다(45절 가-2).
      for (final line in tester.widgetList<FoodServingKcalLine>(
        find.byType(FoodServingKcalLine),
      )) {
        expect(line.style, AppTextStyles.small);
      }
      for (final line in tester.widgetList<FoodMacroLine>(
        find.byType(FoodMacroLine),
      )) {
        expect(line.style, AppTextStyles.caption);
      }
    });

    testWidgets('긴 브랜드는 한 줄에서 말줄임한다', (tester) async {
      const long = 'FAGE GREECE DAIRY INDUSTRY SINGLE MEMBER S.A.';
      FirestoreService.debugReset(
        myDietDoc: _doc([
          MyDietItem(id: 'a', food: _item('그릭 요거트', brand: long)),
          MyDietItem(id: 'b', food: _item('그릭요거트', brand: '파인드')),
        ]),
      );
      await _pumpTab(tester);
      expect(
        tester.getSize(find.text(long)).height,
        tester.getSize(find.text('파인드')).height,
      );
      expect(
        tester.renderObject<RenderParagraph>(find.text(long)).didExceedMaxLines,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('상세에서 "이 양을 마이 식단에 저장"', () {
    final egg = FoodItem.fromApiRow(const {
      'FOOD_CD': 'R1',
      'FOOD_NM_KR': '계란',
      'SERVING_SIZE': '100g',
      'AMT_NUM1': '140',
      'Z10500': '55g',
      'UNIT_NAME': '개',
    }, '계란');

    for (final source in MyDietSource.values) {
      testWidgets('기준량만 바뀌고 들어온 길(${source.name})과 id는 그대로다. 식사에는 '
          '담지 않는다', (tester) async {
        FirestoreService.debugReset(
          myDietDoc: _doc([MyDietItem(id: 'e', food: egg, source: source)]),
        );
        final recorded = await _pumpTab(tester);
        await _tapAndSettle(tester, find.text('계란'));
        await _tapAndSettle(tester, find.byTooltip('늘리기'));
        await _tapAndSettle(tester, find.text('이 양을 마이 식단에 저장'));

        final saved = FirestoreService.loadMyDiet().single;
        expect(saved.id, 'e');
        expect(saved.source, source);
        expect(saved.food.servingAmount, 110);
        expect(saved.food.foodCode, 'R1');
        expect(saved.food.kcal, closeTo(154, 0.001));
        expect(recorded, isEmpty);

        await _waitToast(tester);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('110g'), findsOneWidget);
        expect(find.text('154 kcal'), findsOneWidget);
      });
    }

    testWidgets('상세를 연 사이 다른 기기에서 고친 이름과 영양은 남기고 양만 바꾼다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: 'e', food: egg)]),
      );
      await _pumpTab(tester);
      await _tapAndSettle(tester, find.text('계란'));
      await _tapAndSettle(tester, find.byTooltip('늘리기'));
      FirestoreService.updateMyDietItem(
        'e',
        egg.withEdits(
          FoodRecord(
            name: '아침 계란',
            carb: 0,
            protein: 0,
            fat: 0,
            kcalOverride: egg.kcalFor(60),
            sourceLoggedAmount: 60,
          ),
        ),
      );
      await _tapAndSettle(tester, find.text('이 양을 마이 식단에 저장'));

      final saved = FirestoreService.loadMyDiet().single.food;
      expect(saved.name, '아침 계란');
      expect(saved.foodCode, isEmpty);
      expect(saved.servingAmount, 110);
      await _waitToast(tester);
    });

    testWidgets('상세를 연 사이 지워졌으면 다시 만들지 않는다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: 'e', food: egg)]),
      );
      await _pumpTab(tester);
      await _tapAndSettle(tester, find.text('계란'));
      await _tapAndSettle(tester, find.byTooltip('늘리기'));
      FirestoreService.removeFromMyDietById('e');
      await _tapAndSettle(tester, find.text('이 양을 마이 식단에 저장'));

      expect(FirestoreService.loadMyDiet(), isEmpty);
      await _waitToast(tester);
    });

    testWidgets('고쳤다가 처음 양으로 되돌리면 "1개(55g)"로 돌아온다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: 'e', food: egg)]),
      );
      await _pumpTab(tester);
      await _tapAndSettle(tester, find.text('계란'));
      await _tapAndSettle(tester, find.byTooltip('늘리기'));
      await _tapAndSettle(tester, find.text('이 양을 마이 식단에 저장'));
      expect(find.text('110g 기준'), findsNWidgets(2));
      await _waitToast(tester);

      await tester.enterText(find.byType(TextField), '55');
      await tester.pump();
      await _tapAndSettle(tester, find.text('이 양을 마이 식단에 저장'));
      expect(find.text('1개(55g)'), findsOneWidget);
      expect(
        FirestoreService.loadMyDiet().single.food.servingLabel,
        '1개(55g)',
      );
      await _waitToast(tester);
    });

    testWidgets('저장하지 않고 담으면 이번 식사에만 고친 양이 들어간다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: 'e', food: egg)]),
      );
      final recorded = await _pumpTab(tester);
      await _tapAndSettle(tester, find.text('계란'));
      await _tapAndSettle(tester, find.byTooltip('늘리기'));
      await _tapAndSettle(tester, find.text('기록에 추가하기'));

      expect(recorded.single.sourceLoggedAmount, 110);
      expect(FirestoreService.loadMyDiet().single.food.servingAmount, 55);
    });
  });

  group('카드 "⋯" 메뉴', () {
    MyDietItem manualPoke() => MyDietItem(
      id: 'poke',
      food: FoodItem.fromFoodRecordAtLoggedAmount(
        const FoodRecord(
          name: '회사 앞 포케',
          carb: 52,
          protein: 28,
          fat: 14,
          fiber: 2,
          sourceLoggedAmount: 350,
        ),
      ),
      source: MyDietSource.manual,
    );

    Finder card(String name) => find
        .ancestor(of: find.text(name), matching: find.byType(Material))
        .first;

    Finder more(String name) =>
        find.descendant(of: card(name), matching: find.byTooltip('수정·카테고리·삭제'));

    testWidgets('"⋯"와 길게 누르기가 같은 메뉴를 카드 바로 아래 오른쪽 끝에 맞춰 '
        '띄운다. 카드는 흰 면, 바탕은 다른 탭과 같은 bgApp 이다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          MyDietItem(
            id: '1',
            food: _item('닭가슴살 샐러드', kcal: '245'),
          ),
          manualPoke(),
        ]),
      );
      await _pumpTab(tester);
      expect(find.byIcon(Icons.star), findsNothing);
      expect(
        tester.widget<Material>(card('닭가슴살 샐러드')).color,
        AppColors.bgSurface,
      );
      expect(
        Theme.of(
          tester.element(find.byType(MyDietScreen)),
        ).scaffoldBackgroundColor,
        AppColors.bgApp,
      );
      // 보이는 버튼은 40이어도 누름 칸은 48이다.
      expect(
        tester
            .getSize(
              find.ancestor(
                of: more('닭가슴살 샐러드'),
                matching: find.byType(IconButton),
              ),
            )
            .height,
        greaterThanOrEqualTo(AppSizes.minTouch),
      );
      // 기준량 옆 kcal, 탄단지는 가운데점 없이 따로 놓인다.
      expect(find.text('100g'), findsOneWidget);
      expect(find.text('245 kcal'), findsOneWidget);
      expect(find.text('350g'), findsOneWidget);
      expect(find.text('438 kcal'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);

      final cardRect = tester.getRect(card('닭가슴살 샐러드'));
      await _tapAndSettle(tester, more('닭가슴살 샐러드'));
      final edit = tester.getRect(_pill('수정'));
      expect(_pill('삭제'), findsOneWidget);
      expect(edit.top, greaterThan(cardRect.bottom));
      expect(edit.right, closeTo(cardRect.right, 0.5));
      await tester.tapAt(const Offset(10, 600));
      await tester.pumpAndSettle();
      expect(_pill('수정'), findsNothing);

      await tester.longPress(find.text('회사 앞 포케'));
      await tester.pumpAndSettle();
      expect(_pill('수정'), findsOneWidget);
      expect(
        tester.getRect(_pill('수정')).right,
        closeTo(tester.getRect(card('회사 앞 포케')).right, 0.5),
      );
    });

    testWidgets('아래에 자리가 없으면 카드 바로 위에 띄운다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          for (var i = 0; i < 8; i++)
            MyDietItem(
              id: '$i',
              food: _item('음식 $i', kcal: '${100 + i}'),
            ),
        ]),
      );
      await _pumpTab(tester);
      // 화면 아래 끝에 붙여 메뉴가 들어갈 자리를 없앤다.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      final cardRect = tester.getRect(card('음식 7'));
      await _tapAndSettle(tester, more('음식 7'));
      expect(tester.getRect(_pill('삭제')).bottom, lessThan(cardRect.top));
    });

    testWidgets('삭제는 확인 창을 거친다. 취소하면 그대로, 삭제하면 지우고 '
        '"{이름}을 삭제했어요"', (tester) async {
      FirestoreService.debugReset(myDietDoc: _doc([manualPoke()]));
      await _pumpTab(tester);
      Future<void> askDelete() async {
        await _tapAndSettle(tester, more('회사 앞 포케'));
        await _tapAndSettle(tester, _pill('삭제'));
      }

      await askDelete();
      expect(find.text(keepAll('회사 앞 포케를 삭제할까요?')), findsOneWidget);
      expect(find.text(keepAll('기록한 식단은 그대로 남아요.')), findsOneWidget);
      await _tapAndSettle(tester, find.text(keepAll('취소')));
      expect(FirestoreService.loadMyDiet(), hasLength(1));
      expect(find.text('회사 앞 포케'), findsOneWidget);

      await askDelete();
      await tester.tap(find.text(keepAll('삭제')).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(FirestoreService.loadMyDiet(), isEmpty);
      expect(find.text('회사 앞 포케를 삭제했어요'), findsOneWidget);
      expect(find.text(keepAll(_emptyHeadline)), findsOneWidget);
      await _waitToast(tester);
    });

    testWidgets('직접 입력한 음식 수정: 모든 칸을 채워 열고(식이섬유가 있으면 '
        '펼쳐서) 고친 값으로 바꾼다', (tester) async {
      FirestoreService.debugReset(myDietDoc: _doc([manualPoke()]));
      await _pumpTab(tester);
      await _tapAndSettle(tester, more('회사 앞 포케'));
      await _tapAndSettle(tester, _pill('수정'));

      expect(_inSheet(find.text('음식 수정')), findsOneWidget);
      String text(int i) =>
          tester.widget<TextField>(_field(i)).controller!.text;
      expect(
        [for (var i = 0; i < 6; i++) text(i)],
        ['회사 앞 포케', '350', '52', '28', '14', '2'],
      );
      expect(_inSheet(find.text('식이섬유 (선택)')), findsOneWidget);
      final submit = find.ancestor(
        of: _inSheet(find.text('저장')),
        matching: find.byType(FilledButton),
      );
      expect(
        tester.widget<FilledButton>(submit).style,
        same(AppButtonStyles.primaryCta),
      );

      await tester.enterText(_field(3), '30');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('수정했어요'), findsOneWidget);
      final saved = FirestoreService.loadMyDiet().single;
      expect(saved.id, 'poke');
      expect(saved.isManual, isTrue);
      expect(saved.food.protein, closeTo(30, 1e-9));
      expect(saved.food.fiber, closeTo(2, 1e-9));
      expect(saved.food.servingAmount, 350);
      await _waitToast(tester);
    });

    for (final inTab in [true, false]) {
      testWidgets('검색한 음식(식품코드 있음)의 메뉴에는 "수정"이 없다'
          '(${inTab ? '탭' : '식사 기록 중'})', (tester) async {
        FirestoreService.debugReset(
          myDietDoc: _doc([
            MyDietItem(
              id: 's',
              food: _item('닭가슴살', code: 'P1'),
            ),
            manualPoke(),
          ]),
        );
        if (inTab) {
          await _pumpTab(tester);
        } else {
          _useNarrowView(tester);
          await tester.pumpWidget(
            MaterialApp(theme: AppTheme.light(), home: const MyDietScreen()),
          );
        }
        final category = inTab ? '카테고리·' : '';
        expect(find.byTooltip('$category삭제'), findsOneWidget);
        expect(find.byTooltip('수정·$category삭제'), findsOneWidget);

        await _tapAndSettle(tester, find.byTooltip('$category삭제'));
        expect(_pill('수정'), findsNothing);
        expect(_pill('카테고리'), inTab ? findsOneWidget : findsNothing);
        expect(_pill('삭제'), findsOneWidget);
      });
    }

    /// 별로 저장한 사진 분석 음식. 칼로리(600)가 탄단지로 셈한 값(584)과 다르다.
    MyDietItem photo() => MyDietItem(
      id: 'p',
      food: const FoodPhotoItem(
        name: '비빔밥',
        portion: '1그릇',
        grams: 300,
        kcal: 600,
        carb: 90,
        protein: 20,
        fat: 16,
      ).toFoodItem(),
    );

    Future<FoodItem> editPhoto(
      WidgetTester tester,
      Future<void> Function() edit,
    ) async {
      FirestoreService.debugReset(myDietDoc: _doc([photo()]));
      await _pumpTab(tester);
      await _tapAndSettle(tester, more('비빔밥'));
      await _tapAndSettle(tester, _pill('수정'));
      expect(_inSheet(find.byType(TextField)), findsNWidgets(5));
      expect(_inSheet(find.text('600 kcal')), findsOneWidget);
      await edit();
      await tester.pump();
      final submit = _inSheet(find.text('저장'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);
      await _waitToast(tester);
      final saved = FirestoreService.loadMyDiet().single;
      expect(saved.id, 'p');
      expect(saved.isManual, isFalse);
      return saved.food;
    }

    testWidgets('사진으로 분석한 음식의 이름 옆에 "사진 분석"을 붙인다. 표시가 없는 예전 '
        '음식에는 없다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          photo(),
          manualPoke(),
          MyDietItem(id: 'old', food: _item('예전 음식')),
        ]),
      );
      await _pumpTab(tester);
      Finder tag(String name, String label) =>
          find.descendant(of: card(name), matching: find.text(label));
      expect(tag('비빔밥', '사진 분석'), findsOneWidget);
      expect(tag('회사 앞 포케', '직접 입력'), findsOneWidget);
      expect(find.byType(GreyTag), findsNWidgets(2));
    });

    testWidgets('사진으로 분석한 음식은 이름만 고치면 칼로리와 영양이 그대로다', (tester) async {
      final food = await editPhoto(tester, () async {
        await tester.enterText(_field(0), '회사 비빔밥');
      });
      expect(food.name, '회사 비빔밥');
      expect(food.kcal, 600);
      expect(food.hasSameNutrition(photo().food), isTrue);
    });

    testWidgets('숫자가 그대로면(식이섬유 "0"을 지움, "90.0") 칼로리를 다시 셈하지 않는다', (
      tester,
    ) async {
      final food = await editPhoto(tester, () async {
        await _tapAndSettle(tester, _inSheet(find.text('식이섬유')));
        await tester.enterText(_field(5), '');
        await tester.enterText(_field(2), '90.0');
        await tester.pump();
        expect(_inSheet(find.text('600 kcal')), findsOneWidget);
      });
      expect(food.kcal, 600);
      expect(food.carb, 90);
    });

    testWidgets('사진으로 분석한 음식의 탄단지를 고치면 칼로리를 다시 셈한다', (tester) async {
      final food = await editPhoto(tester, () async {
        await tester.enterText(_field(3), '30');
        await tester.pump();
        expect(_inSheet(find.text('624 kcal')), findsOneWidget);
      });
      expect(food.protein, 30);
      expect(food.carb, 90);
      expect(food.kcal, 624);
      expect(food.servingAmount, 300);
    });

    testWidgets('기준량만 고치면 탄단지와 칼로리는 적힌 값 그대로다', (tester) async {
      final food = await editPhoto(tester, () async {
        await tester.enterText(_field(1), '400');
      });
      expect(food.servingAmount, 400);
      expect(food.carb, 90);
      expect(food.kcal, 600);
      expect(food.kcalPerUnit, closeTo(1.5, 1e-9));
    });

    testWidgets('칸에 반올림해 보인 영양도 이름만 고치면 원래 값이 남는다', (tester) async {
      final yogurt = FoodItem.fromApiRow(const {
        'FOOD_NM_KR': '요거트',
        'SERVING_SIZE': '100g',
        'Z10500': '85g',
        'AMT_NUM1': '61.37',
        'AMT_NUM3': '3.4567',
        'AMT_NUM6': '4.7891',
      }, '요거트');
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: 'y', food: yogurt)]),
      );
      await _pumpTab(tester);
      await _tapAndSettle(tester, more('요거트'));
      await _tapAndSettle(tester, _pill('수정'));
      await tester.enterText(_field(0), '아침 요거트');
      await tester.tap(_inSheet(find.text('저장')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final saved = FirestoreService.loadMyDiet().single.food;
      expect(saved.name, '아침 요거트');
      expect(saved.carb, yogurt.carb);
      expect(saved.proteinPerUnit, yogurt.proteinPerUnit);
      expect(saved.kcal, yogurt.kcal);
      await _waitToast(tester);
    });

    testWidgets('탄단지가 모두 0인 음식도 이름만 고칠 수 있다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          MyDietItem(
            id: 'z',
            food: FoodItem.fromApiRow(const {
              'FOOD_NM_KR': '제로콜라',
              'SERVING_SIZE': '100ml',
              'Z10500': '355ml',
              'AMT_NUM1': '0',
            }, '제로콜라'),
          ),
        ]),
      );
      await _pumpTab(tester);
      await _tapAndSettle(tester, more('제로콜라'));
      await _tapAndSettle(tester, _pill('수정'));
      // 양 칸은 그 음식의 단위로 보인다.
      expect(_inSheet(find.text('ml')), findsOneWidget);
      await tester.enterText(_field(0), '점심 콜라');
      await tester.enterText(_field(2), '');
      await tester.tap(_inSheet(find.text('저장')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final saved = FirestoreService.loadMyDiet().single.food;
      expect(saved.name, '점심 콜라');
      expect(saved.servingLabel, '355ml');
      await _waitToast(tester);
    });

    testWidgets('고친 결과가 다른 항목과 같은 음식이 되면 시트에서 막는다', (tester) async {
      FirestoreService.debugReset(
        myDietDoc: _doc([
          MyDietItem(id: 'a', food: _item('현미밥')),
          MyDietItem(id: 'b', food: _item('잡곡밥')),
        ]),
      );
      await _pumpTab(tester);
      await _tapAndSettle(tester, more('잡곡밥'));
      await _tapAndSettle(tester, _pill('수정'));

      // 1g당 영양이 같은 '현미밥'으로 이름을 바꾸면 같은 음식이 둘이 된다.
      await tester.enterText(_field(0), '현미밥');
      await tester.tap(_inSheet(find.text('저장')));
      await tester.pump();
      expect(find.text(keepAll('마이 식단에 같은 음식이 이미 있어요')), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(FirestoreService.loadMyDiet().map((e) => e.food.name), [
        '현미밥',
        '잡곡밥',
      ]);

      // 원래 이름으로 두면 자기 자신이라 막지 않는다.
      await tester.enterText(_field(0), '잡곡밥');
      await tester.tap(_inSheet(find.text('저장')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);
      await _waitToast(tester);
    });
  });

  group('게스트 (Figma 28절)', () {
    setUp(() => AuthService.debugIsGuest = true);
    tearDown(() => AuthService.debugIsGuest = null);

    const headline = '자주 먹는 음식을 모아두고 바로\u00A0기록해요';
    const message = '로그인하면 마이\u00A0식단을 쓸 수 있어요';
    const sheetTitle = '로그인하고 마이\u00A0식단 쓰기';
    const sheetMessage =
        '자주 먹는 음식을 저장해두고 한 번에 기록할 수 있어요. '
        '지금까지 쌓은 기록도 그대로 이어져요.';
    final login = find.widgetWithText(FilledButton, '로그인하기');

    testWidgets('탭: 목록 대신 "예시" 카드 3장과 문구, "로그인하기"를 보인다. '
        '예시는 누를 수 없고 읽기 도구도 건너뛴다', (tester) async {
      // 게스트가 전에 저장해 둔 음식은 따로 다루지 않는다(보이지 않는다).
      FirestoreService.debugReset(
        myDietDoc: _doc([MyDietItem(id: '1', food: _item('바나나'))]),
      );
      final semantics = tester.ensureSemantics();
      final recorded = await _pumpTab(tester);

      expect(find.byType(AppPageTitle), findsOneWidget);
      expect(find.text('바나나'), findsNothing);
      expect(find.text('추가'), findsNothing);
      expect(find.byTooltip('수정·카테고리·삭제'), findsNothing);
      expect(find.text('예시'), findsOneWidget);
      for (final name in ['닭가슴살 샐러드', '그릭요거트', '삶은 계란']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(find.text('1팩(210g)'), findsOneWidget);
      expect(find.text('245 kcal'), findsOneWidget);
      // 예시 카드 오른쪽 끝마다 채운 별(저장한 음식처럼 보이게).
      final stars = find.byIcon(Icons.star_rounded);
      expect(stars, findsNWidgets(3));
      expect(tester.widget<Icon>(stars.first).color, AppColors.accentStar);
      final firstCard = find.ancestor(
        of: find.text('닭가슴살 샐러드'),
        matching: find.byType(Material),
      );
      expect(
        tester.getTopRight(firstCard.first).dx -
            tester.getTopRight(stars.first).dx,
        AppSpacing.md,
      );
      // 셋째 카드 밑 가운데에 세로 '⋮'(점 셋)를 두어 목록이 이어진다는 것을
      // 보인다.
      final dots = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle &&
            (w.decoration as BoxDecoration).color == AppColors.textMuted,
      );
      expect(dots, findsNWidgets(3));
      expect(tester.getSize(dots.first), const Size.square(AppSizes.moreDot));
      expect(
        tester.getTopLeft(dots.at(1)).dy - tester.getBottomLeft(dots.first).dy,
        AppSizes.moreDotGap,
      );
      expect(
        tester.getTopLeft(dots.first).dy,
        greaterThan(tester.getCenter(find.text('삶은 계란')).dy),
      );
      expect(
        tester.getBottomLeft(dots.last).dy,
        lessThan(tester.getTopLeft(find.text(keepAll(headline))).dy),
      );
      expect(
        tester.getCenter(dots.first).dx,
        closeTo(tester.getCenter(login).dx, 0.5),
      );
      expect(find.text(keepAll(headline)), findsOneWidget);
      expect(find.text(keepAll(message)), findsOneWidget);
      expect(login, findsOneWidget);
      expect(tester.getSize(login).height, AppSizes.primaryButtonHeight);
      expect(
        tester.widget<FilledButton>(login).style,
        same(AppButtonStyles.primaryCta),
      );

      // 예시 카드는 눌리지 않는다(상세로 가지 않는다).
      await tester.tap(find.text('그릭요거트'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(FoodDetailScreen), findsNothing);
      expect(recorded, isEmpty);
      // 읽기 도구는 예시를 건너뛰고 문구 두 줄(한 덩이로 읽힌다)과 버튼을 읽는다.
      expect(find.bySemanticsLabel(RegExp('그릭요거트')), findsNothing);
      expect(find.bySemanticsLabel('예시'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^$headline')), findsOneWidget);
      expect(find.bySemanticsLabel('로그인하기'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('"로그인하기"는 마이 식단 문구의 로그인 시트를 띄우고, 닫은 뒤 '
        '게스트가 아니면(계정을 이었으면) 그 자리에서 마이 식단이 된다', (tester) async {
      await _pumpTab(tester);
      await _tapAndSettle(tester, login);
      expect(find.text(keepAll(sheetTitle)), findsOneWidget);
      expect(find.text(keepAll(sheetMessage)), findsOneWidget);
      expect(find.byType(SocialLoginButton), findsNWidgets(3));

      // 계정 창에서 이은 것으로 치고 시트를 닫는다.
      AuthService.debugIsGuest = false;
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text(keepAll(_emptyHeadline)), findsOneWidget);
      expect(find.text('예시'), findsNothing);
    });

    testWidgets('검색 화면에서 push 한 마이 식단도 같은 잠금 화면이다(앱바 뒤로 '
        '가기, 제목 줄 없음)', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: const MyDietScreen()),
      );
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byType(AppPageTitle), findsNothing);
      expect(find.text('예시'), findsOneWidget);
      expect(login, findsOneWidget);
    });

    testWidgets('제목 문구는 "바로 기록해요"를 함께 다음 줄로 보낸다("기록해요"만 '
        '줄 끝에 남지 않는다)', (tester) async {
      // 테스트 글꼴은 글자마다 폭이 같다. 이 폭(본문 350)에서 묶지 않으면 첫 줄에
      // "…모아두고 바로"까지 들어가고 "기록해요"만 다음 줄로 넘어간다.
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MyDietScreen(onRecord: (_) async {}),
        ),
      );
      final text = keepAll(headline);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      );
      double lineOf(String char) => paragraph
          .getOffsetForCaret(
            TextPosition(offset: text.indexOf(char)),
            Rect.zero,
          )
          .dy;
      expect(lineOf('바'), greaterThan(lineOf('모')));
      expect(lineOf('기'), lineOf('바'));
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('360×640·글자 $scale배: 잘리지 않고 "로그인하기"까지 '
          '스크롤된다', (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: MyDietScreen(onRecord: (_) async {}),
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(login);
        await tester.pumpAndSettle();
        expect(tester.getRect(login).bottom, lessThanOrEqualTo(640));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('빈 화면 · 큰 글자', () {
    // 셸처럼 아래에 메뉴바와 기록 버튼 자리를 둔다. 본문이 스크롤이라 넘쳐도
    // 예외가 나지 않으므로 자리로 확인한다.
    const bottomInset = 160.0;

    Future<void> pumpEmpty(
      WidgetTester tester,
      double scale, {
      required bool inTab,
    }) async {
      tester.view.physicalSize = const Size(960, 1704);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              padding: const EdgeInsets.only(top: 20, bottom: bottomInset),
            ),
            child: child!,
          ),
          home: MyDietScreen(onRecord: inTab ? (_) async {} : null),
        ),
      );
    }

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('320×568·글자 $scale배: 탭은 "음식 추가"까지 보이고 메뉴가 '
          '열린다', (tester) async {
        await pumpEmpty(tester, scale, inTab: true);
        final button = find.widgetWithText(FilledButton, '음식 추가');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(button).bottom,
          lessThanOrEqualTo(568 - bottomInset),
        );
        await _tapAndSettle(tester, button);
        expect(_pill('음식 검색'), findsOneWidget);
        expect(_pill('직접 입력'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('320×568·글자 $scale배: 검색에서 연 화면은 두 줄이 화면 안에 '
          '다 보인다', (tester) async {
        await pumpEmpty(tester, scale, inTab: false);
        final headline = find.text(keepAll('아직 저장한 음식이 없어요'));
        final message = find.text(
          keepAll('검색 결과에서 별을 누르면 여기에\u00A0모여요'),
        );
        expect(
          tester.getRect(headline).top,
          greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
        );
        expect(tester.getRect(message).bottom, lessThanOrEqualTo(568));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('360×640·큰 글자', () {
    Future<void> pumpSmall(
      WidgetTester tester,
      double scale, {
      FoodSearchRequest? search,
    }) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: MyDietScreen(onRecord: (_) async {}, search: search),
        ),
      );
    }

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('글자 $scale배: 빈 상태·목록·검색·결과 없음이 잘리지 않는다', (tester) async {
        await pumpSmall(
          tester,
          scale,
          search: (q) async => q == '없음'
              ? (items: const <FoodItem>[], error: null)
              : (
                  items: [_item('아주 긴 이름의 닭가슴살 훈제 슬라이스 오리지널'), _item('그릭요거트')],
                  error: null,
                ),
        );
        expect(find.text('음식 추가'), findsOneWidget);
        expect(tester.takeException(), isNull);

        FirestoreService.addToMyDiet(
          _item('회사 앞 포케 연어 아보카도 큰 사이즈'),
          source: MyDietSource.manual,
        );
        FirestoreService.addToMyDiet(
          _item('그릭요거트', brand: '아주 긴 이름의 유제품 회사 주식회사'),
        );
        await _tapAndSettle(tester, find.text('음식 추가'));
        await _tapAndSettle(tester, _pill('음식 검색'));
        expect(tester.takeException(), isNull);

        await _typeQuery(tester, '닭가슴살');
        expect(find.text('저장됨'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await _typeQuery(tester, '없음');
        expect(find.widgetWithText(FilledButton, '직접 입력'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await _tapAndSettle(tester, find.byTooltip('Back'));
        expect(find.text('직접 입력'), findsOneWidget);
        expect(find.widgetWithText(TextButton, '추가'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
