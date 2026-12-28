import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/my_diet_card.dart';
import 'package:cal_cal_app/my_diet_category.dart';
import 'package:cal_cal_app/my_diet_category_bar.dart';
import 'package:cal_cal_app/my_diet_category_emoji.dart';
import 'package:cal_cal_app/my_diet_category_food_screen.dart';
import 'package:cal_cal_app/my_diet_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 마이 식단 카테고리(Figma 60절): 저장(별도 문서), 알약 줄, 만들기·이모지,
/// 음식 고르기, 카드에서 고르기, 순서 바꾸기, 카테고리를 보는 중의 추가.

FoodItem _food(String name, {String kcal = '77'}) => FoodItem.fromApiRow({
  'FOOD_CD': '',
  'FOOD_NM_KR': name,
  'AMT_NUM1': kcal,
  'AMT_NUM6': '20',
}, name);

/// 저장한 음식 셋: 바나나(b)·계란(e)·아몬드(a).
final List<MyDietItem> _foods = [
  MyDietItem(
    id: 'b',
    food: _food('바나나', kcal: '90'),
  ),
  MyDietItem(
    id: 'e',
    food: _food('계란', kcal: '80'),
  ),
  MyDietItem(
    id: 'a',
    food: _food('아몬드', kcal: '121'),
  ),
];

MyDietCategory _category(
  String id,
  String name, {
  String? emoji,
  List<String> itemIds = const [],
}) => MyDietCategory(id: id, name: name, emoji: emoji, itemIds: itemIds);

void _seed({
  List<MyDietCategory> categories = const [],
  List<MyDietItem>? foods,
}) => FirestoreService.debugReset(
  myDietDoc: {
    'items': [for (final e in foods ?? _foods) e.toMap()],
  },
  myDietCategoriesDoc: {
    'categories': [for (final e in categories) e.toMap()],
  },
);

final List<MyDietCategory> _two = [
  _category('snack', '간식', emoji: '🍩', itemIds: ['b', 'a']),
  _category('morning', '아침', itemIds: ['e']),
];

List<String> _names() => [
  for (final e in FirestoreService.loadMyDietCategories()) e.name,
];

Set<String> _itemsOf(String id) => FirestoreService.loadMyDietCategories()
    .firstWhere((e) => e.id == id)
    .itemIds
    .toSet();

Future<void> _pump(
  WidgetTester tester, {
  bool inTab = true,
  Size size = const Size(360, 780),
  double scale = 1,
  FoodSearchRequest? search,
}) async {
  tester.view.physicalSize = size * 3;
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
      home: MyDietScreen(onRecord: inTab ? (_) async {} : null, search: search),
    ),
  );
}

Finder _pill(String label) => find.descendant(
  of: find.byType(MyDietCategoryBar),
  matching: find.widgetWithText(TextButton, label),
);
Finder _menu(String label) => find.widgetWithText(MenuPill, label);
Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet).last, matching: f);
Finder get _folderButton => find.byTooltip('카테고리 만들기');

List<String> _cards(WidgetTester tester) => [
  for (final e in tester.widgetList<MyDietCard>(find.byType(MyDietCard)))
    e.item.food.name,
];

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _waitToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Future<void> _openCardMenu(WidgetTester tester, String name) => _tap(
  tester,
  find.descendant(
    of: find.widgetWithText(MyDietCard, name),
    matching: find.byIcon(LucideIcons.ellipsis),
  ),
);

void main() {
  setUp(FirestoreService.debugReset);
  tearDown(FirestoreService.debugReset);

  group('저장', () {
    test('이모지가 없거나 모르는 모양이어도 읽고, 이모지는 있을 때만 쓴다', () {
      FirestoreService.debugReset(
        myDietCategoriesDoc: {
          'categories': [
            {'id': 1, 'name': '간식', 'emoji': ''},
            '이상한 값',
          ],
        },
      );
      final only = FirestoreService.loadMyDietCategories().single;
      expect(only.id, '1');
      expect(only.emoji, isNull);
      expect(only.itemIds, isEmpty);
      expect(only.toMap().containsKey('emoji'), isFalse);
    });

    test('15개까지만 만든다', () {
      _seed(
        categories: [
          for (var i = 0; i < maxMyDietCategories; i++) _category('$i', 'c$i'),
        ],
      );
      expect(FirestoreService.addMyDietCategory(name: '하나 더'), isNull);
      expect(FirestoreService.loadMyDietCategories(), hasLength(15));
    });

    test('마이 식단에 아직 없는 id 는 음식을 다시 골라도 지우지 않는다', () {
      _seed(
        categories: [
          _category('snack', '간식', itemIds: ['late', 'b']),
        ],
      );
      final done = FirestoreService.setMyDietCategoryItems(
        'snack',
        shown: {'b', 'e', 'a'},
        chosen: {'e'},
      );
      expect(done, isTrue);
      expect(_itemsOf('snack'), {'late', 'e'});
    });

    test('음식을 마이 식단에서 지우면 카테고리에서도 빠지고, 카테고리를 지우면 '
        '음식은 남는다', () {
      _seed(categories: _two);
      FirestoreService.removeFromMyDietById('b');
      expect(_itemsOf('snack'), {'a'});
      FirestoreService.removeFromMyDietMatching(_food('아몬드', kcal: '121'));
      expect(_itemsOf('snack'), isEmpty);
      FirestoreService.removeMyDietCategory('morning');
      expect(FirestoreService.loadMyDiet().map((e) => e.id), ['e']);
      expect(_names(), ['간식']);
    });

    test('순서를 바꿀 때 모르는(다른 기기에서 만든) 카테고리는 맨 뒤에 남긴다', () {
      _seed(categories: [..._two, _category('new', '점심')]);
      FirestoreService.reorderMyDietCategories(['morning', 'snack']);
      expect(_names(), ['아침', '간식', '점심']);
    });

    test('이름은 전체·같은 이름을 막고, 고치는 중인 자기 이름은 된다', () {
      expect(myDietCategoryNameError('전체', _two), isNotNull);
      expect(myDietCategoryNameError('간식', _two), isNotNull);
      expect(myDietCategoryNameError('간식', _two, exceptId: 'snack'), isNull);
      expect(myDietCategoryNameError('점심', _two), isNull);
    });
  });

  group('알약 줄', () {
    testWidgets('저장한 음식이 없으면 줄이 없다(카테고리는 남는다)', (tester) async {
      _seed(categories: _two, foods: []);
      await _pump(tester);
      expect(find.byType(MyDietCategoryBar), findsNothing);
      expect(find.text('음식 추가'), findsOneWidget);
    });

    testWidgets('카테고리가 없으면 "전체" 옆에 "카테고리 만들기"가 있다', (tester) async {
      _seed();
      await _pump(tester);
      expect(_pill('전체'), findsOneWidget);
      expect(_pill('카테고리 만들기'), findsOneWidget);
      expect(_folderButton, findsNothing);
    });

    testWidgets('누르면 그 카테고리 음식만 마이 식단 순서로 보인다. 탭 영역은 '
        '48, 폴더 버튼은 오른쪽 끝에 붙는다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      expect(_cards(tester), ['바나나', '계란', '아몬드']);
      expect(tester.getSize(_pill('간식')).height, AppSizes.minTouch);
      final folder = find.widgetWithIcon(IconButton, LucideIcons.folderPlus);
      expect(tester.getSize(folder), const Size.square(AppSizes.minTouch));
      expect(
        tester.getRect(_folderButton).right,
        360 - AppSpacing.screenHorizontal,
        reason: '보이는 원(40)의 오른쪽 끝이 카드와 맞는다',
      );
      await _tap(tester, _pill('간식'));
      expect(_cards(tester), ['바나나', '아몬드']);
      expect(
        tester.getSemantics(_pill('간식')),
        isSemantics(isSelected: true, isButton: true),
      );
      await _tap(tester, _pill('전체'));
      expect(_cards(tester), hasLength(3));
    });

    testWidgets('목록을 내려도 줄은 위에 남고, 카테고리를 바꾸면 줄은 그 자리에서 '
        '목록만 처음으로 간다', (tester) async {
      final many = [
        for (var i = 0; i < 20; i++)
          MyDietItem(
            id: '$i',
            food: _food('음식$i', kcal: '${100 + i}'),
          ),
      ];
      _seed(
        foods: many,
        categories: [
          _category('all', '모두', itemIds: [for (final e in many) e.id]),
        ],
      );
      await _pump(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(_pill('전체')).dy, 0);
      expect(find.text('음식0'), findsNothing);
      await _tap(tester, _pill('모두'));
      expect(tester.getTopLeft(_pill('전체')).dy, 0);
      expect(
        tester.getTopLeft(find.widgetWithText(MyDietCard, '음식0')).dy,
        AppSizes.minTouch + AppSpacing.xs,
      );
    });

    testWidgets('내린 채로 음식이 적거나 없는 카테고리를 골라도 줄은 그 자리다', (tester) async {
      _seed(
        foods: [
          for (var i = 0; i < 20; i++)
            MyDietItem(
              id: '$i',
              food: _food('음식$i', kcal: '${100 + i}'),
            ),
        ],
        categories: [
          _category('one', '하나', itemIds: ['3']),
          _category('none', '없음'),
        ],
      );
      await _pump(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      for (final name in ['하나', '없음']) {
        await _tap(tester, _pill(name));
        expect(tester.getTopLeft(_pill('전체')).dy, 0, reason: name);
      }
    });

    testWidgets('카테고리를 보다가 마지막 음식을 지우면 "전체"로 돌아가, 다시 넣는 '
        '음식이 보이지 않는 카테고리에 담기지 않는다', (tester) async {
      _seed(foods: [_foods.first], categories: _two);
      await _pump(tester);
      await _tap(tester, _pill('간식'));
      await _openCardMenu(tester, '바나나');
      await _tap(tester, _menu('삭제'));
      await _tap(tester, find.text(keepAll('삭제')));
      await _waitToast(tester);
      await _tap(tester, find.widgetWithText(FilledButton, '음식 추가'));
      expect(_menu('음식 검색'), findsOneWidget);
      expect(_menu('저장한 음식 고르기'), findsNothing);
    });

    testWidgets('가려진 알약을 고르면 이 줄만 밀려 다 보인다', (tester) async {
      _seed(
        categories: [for (var i = 0; i < 15; i++) _category('$i', '카테고리 이름$i')],
      );
      await _pump(tester);
      await tester.drag(_pill('카테고리 이름0'), const Offset(-150, 0));
      await tester.pumpAndSettle();
      final target = _pill('카테고리 이름1');
      await tester.tapAt(tester.getTopLeft(target) + const Offset(20, 24));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(target).right,
        lessThanOrEqualTo(tester.getRect(_folderButton).left),
      );
      expect(tester.getRect(target).left, greaterThanOrEqualTo(0));
      expect(find.text('마이 식단'), findsOneWidget);
    });

    testWidgets('15개면 폴더 버튼은 시트 대신 토스트를 띄운다', (tester) async {
      _seed(categories: [for (var i = 0; i < 15; i++) _category('$i', 'c$i')]);
      await _pump(tester);
      await tester.tap(_folderButton);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(myDietCategoryLimitMessage), findsOneWidget);
      expect(myDietCategoryLimitMessage, contains('15개'));
      expect(find.byType(BottomSheet), findsNothing);
      await _waitToast(tester);
    });

    testWidgets('검색에서 push 한 화면: 거르기만 한다. 카테고리가 없으면 줄도 '
        '없다', (tester) async {
      _seed(categories: [..._two, _category('empty', '점심')]);
      await _pump(tester, inTab: false);
      expect(_folderButton, findsNothing);
      await _tap(tester, _pill('간식'));
      expect(_cards(tester), ['바나나', '아몬드']);
      expect(find.byIcon(LucideIcons.chevronDown), findsNothing);
      await _tap(tester, _pill('간식'));
      expect(find.byType(MenuPill), findsNothing);
      await _openCardMenu(tester, '바나나');
      expect(_menu('수정'), findsOneWidget);
      expect(_menu('카테고리'), findsNothing);
      await tester.tapAt(const Offset(5, 700));
      await tester.pumpAndSettle();
      await _tap(tester, _pill('점심'));
      expect(find.text(keepAll('아직 담은 음식이 없어요')), findsOneWidget);
      expect(find.text('음식 고르기'), findsNothing);

      _seed();
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, inTab: false);
      expect(find.byType(MyDietCategoryBar), findsNothing);
    });
  });

  group('만들기', () {
    testWidgets('이모지를 고르고 와도 이름이 남고, 만들면 바로 담을 음식을 고른다', (tester) async {
      _seed();
      await _pump(tester);
      await _tap(tester, _pill('카테고리 만들기'));
      final submit = _inSheet(find.widgetWithText(FilledButton, '만들기'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue);
      await tester.enterText(find.byType(TextField), '  간식 ');
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);

      await _tap(tester, _inSheet(find.bySemanticsLabel('이모지 고르기')));
      expect(find.text('끼니'), findsOneWidget);
      expect(find.text('빼기'), findsNothing);
      await _tap(tester, _inSheet(find.text('🍩')));
      expect(find.text('끼니'), findsNothing);
      expect(find.text('  간식 '), findsOneWidget);
      expect(_inSheet(find.text('🍩')), findsOneWidget);

      await _tap(tester, submit);
      expect(find.byType(MyDietCategoryFoodScreen), findsOneWidget);
      expect(find.text('간식에 담을 음식'), findsOneWidget);
      final add = find.widgetWithText(FilledButton, '0개 담기');
      expect(tester.widget<FilledButton>(add).onPressed, isNull);
      await _tap(tester, find.text('바나나'));
      await _tap(tester, find.text('아몬드'));
      await _tap(tester, find.widgetWithText(FilledButton, '2개 담기'));

      expect(_cards(tester), ['바나나', '아몬드']);
      final saved = FirestoreService.loadMyDietCategories().single;
      expect((saved.name, saved.emoji), ('간식', '🍩'));
      expect(saved.itemIds.toSet(), {'b', 'a'});
      expect(_folderButton, findsOneWidget);
    });

    testWidgets('고른 이모지는 "빼기"로 뺀다. 시스템 뒤로 가기는 이모지 단계만 '
        '닫는다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _tap(tester, _pill('간식'));
      await _tap(tester, _pill('간식'));
      await _tap(tester, _menu('수정'));
      expect(_inSheet(find.text('카테고리 수정')), findsOneWidget);
      await _tap(tester, _inSheet(find.bySemanticsLabel('이모지 고르기')));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_inSheet(find.text('카테고리 수정')), findsOneWidget);
      await _tap(tester, _inSheet(find.bySemanticsLabel('이모지 고르기')));
      await _tap(tester, _inSheet(find.text('빼기')));
      await _tap(tester, _inSheet(find.widgetWithText(FilledButton, '저장')));
      final edited = FirestoreService.loadMyDietCategories().first;
      expect((edited.name, edited.emoji), ('간식', null));
      expect(edited.itemIds.toSet(), {'b', 'a'});
      await _waitToast(tester);
    });

    testWidgets('같은 이름은 버튼 위 문구로 막고, 고쳐 쓰면 문구가 사라진다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _tap(tester, _folderButton);
      await tester.enterText(find.byType(TextField), '아침');
      await tester.pump();
      await _tap(tester, _inSheet(find.widgetWithText(FilledButton, '만들기')));
      final error = find.text(keepAll('같은 이름의 카테고리가 이미 있어요'));
      expect(error, findsOneWidget);
      expect(_names(), ['간식', '아침']);
      await tester.enterText(find.byType(TextField), '아침밥');
      await tester.pump();
      expect(error, findsNothing);
    });

    test('이모지는 여섯씩 여섯 묶음이고 겹치지 않는다', () {
      final all = [for (final (_, e) in myDietEmojiGroups) ...e];
      expect(myDietEmojiGroups, hasLength(6));
      expect(all, hasLength(36));
      expect(all.toSet(), hasLength(36));
    });
  });

  group('고른 알약의 메뉴', () {
    testWidgets('다시 누르거나 길게 누르면 알약 아래에 뜬다. 삭제하면 음식은 '
        '남고 "전체"로 간다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _tap(tester, _pill('간식'));
      await tester.longPress(_pill('간식'));
      await tester.pumpAndSettle();
      expect(_menu('음식 고르기'), findsOneWidget);
      expect(_menu('순서 바꾸기'), findsOneWidget);
      expect(
        tester.getRect(_menu('음식 고르기')).left,
        closeTo(tester.getRect(_pill('간식')).left, 0.5),
      );
      await _tap(tester, _menu('삭제'));
      expect(find.text(keepAll('간식을 삭제할까요?')), findsOneWidget);
      await _tap(tester, find.text(keepAll('삭제')));
      expect(_names(), ['아침']);
      expect(_cards(tester), hasLength(3));
      await _waitToast(tester);

      await _tap(tester, _pill('아침'));
      await _tap(tester, _pill('아침'));
      expect(_menu('삭제'), findsOneWidget);
      expect(_menu('순서 바꾸기'), findsNothing, reason: '하나뿐이면 바꿀 순서가 없다');
    });

    testWidgets('화면 오른쪽에 있는 알약의 메뉴는 오른쪽 끝에 맞춰 글자가 잘리지 '
        '않는다', (tester) async {
      _seed(
        categories: [for (var i = 0; i < 6; i++) _category('$i', '카테고리$i')],
      );
      await _pump(tester);
      await tester.drag(_pill('카테고리0'), const Offset(-900, 0));
      await tester.pumpAndSettle();
      await _tap(tester, _pill('카테고리5'));
      await _tap(tester, _pill('카테고리5'));
      final menu = tester.getRect(_menu('순서 바꾸기'));
      expect(menu.right, closeTo(tester.getRect(_pill('카테고리5')).right, 0.5));
      final text = tester.renderObject<RenderBox>(find.text('순서 바꾸기')).size;
      expect(text.width, greaterThan(16 * 4));
    });

    testWidgets('음식 고르기: 담은 음식이 체크된 채 열리고, 뒤로 가면 그대로, '
        '"저장"하면 바뀐다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _tap(tester, _pill('간식'));
      for (final save in [false, true]) {
        await _tap(tester, _pill('간식'));
        await _tap(tester, _menu('음식 고르기'));
        final checks = tester
            .widgetList<AppCheckCircle>(find.byType(AppCheckCircle))
            .map((e) => e.checked);
        expect(checks, [true, false, true]);
        await _tap(tester, find.text('바나나'));
        await _tap(
          tester,
          save
              ? find.widgetWithText(FilledButton, '저장')
              : find.byTooltip('Back'),
        );
        expect(_itemsOf('snack'), save ? {'a'} : {'b', 'a'});
      }
    });

    testWidgets('음식 고르기를 연 사이 다른 기기에서 담은 음식은 저장해도 남는다', (tester) async {
      _seed(
        foods: _foods.sublist(0, 2),
        categories: [
          _category('snack', '간식', itemIds: ['b']),
        ],
      );
      await _pump(tester);
      await _tap(tester, _pill('간식'));
      await _tap(tester, _pill('간식'));
      await _tap(tester, _menu('음식 고르기'));
      _seed(categories: _two); // 아몬드(a)를 저장하고 간식에 담았다.
      await _tap(tester, find.widgetWithText(FilledButton, '저장'));
      expect(_itemsOf('snack'), {'b', 'a'});
    });

    testWidgets('순서 바꾸기: 손잡이를 끌어 놓으면 바로 저장하고, 줄을 끌면 '
        '바뀌지 않는다', (tester) async {
      _seed(categories: [..._two, _category('lunch', '점심')]);
      await _pump(tester);
      await _tap(tester, _pill('간식'));
      await _tap(tester, _pill('간식'));
      await _tap(tester, _menu('순서 바꾸기'));
      expect(_inSheet(find.text('전체')), findsNothing);

      Future<void> drag(Offset from) async {
        final g = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 8; i++) {
          await g.moveBy(const Offset(0, 10));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        await tester.pumpAndSettle();
      }

      await drag(
        tester.getCenter(_inSheet(find.byIcon(LucideIcons.gripVertical)).first),
      );
      expect(_names(), ['아침', '간식', '점심']);
      expect(find.byType(BottomSheet), findsOneWidget);
      await _tap(tester, _inSheet(find.text('완료')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.getRect(_pill('아침')).left,
        lessThan(tester.getRect(_pill('간식')).left),
      );

      await _tap(tester, _pill('간식'));
      await _tap(tester, _menu('순서 바꾸기'));
      await drag(tester.getCenter(_inSheet(find.text('아침'))));
      expect(_names(), ['아침', '간식', '점심']);
    });
  });

  group('카드에서 고르기', () {
    testWidgets('"저장"을 눌러야 바뀐다. 새로 만든 카테고리에는 바로 담긴다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _openCardMenu(tester, '바나나');
      await _tap(tester, _menu('카테고리'));
      expect(find.text(keepAll('바나나를 담을 카테고리를 골라요')), findsOneWidget);
      await _tap(tester, _inSheet(find.text('아침')));
      expect(_itemsOf('morning'), {'e'});

      await _tap(tester, _inSheet(find.text('새 카테고리 만들기')));
      await tester.enterText(find.byType(TextField), '운동 뒤');
      await tester.pump();
      await _tap(tester, find.widgetWithText(FilledButton, '만들기'));
      expect(_inSheet(find.text('운동 뒤')), findsOneWidget);
      expect(
        tester
            .widgetList<AppCheckCircle>(find.byType(AppCheckCircle))
            .map((e) => e.checked),
        [true, true, true],
      );
      await _tap(tester, _inSheet(find.text('간식')));
      await _tap(tester, _inSheet(find.widgetWithText(FilledButton, '저장')));
      expect(_itemsOf('snack'), {'a'});
      expect(_itemsOf('morning'), {'e', 'b'});
      expect(FirestoreService.loadMyDietCategories().last.itemIds, ['b']);
      await _waitToast(tester);
    });

    testWidgets('시트를 연 사이 다른 기기에서 만들어 담은 카테고리는 저장해도 '
        '그대로다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _openCardMenu(tester, '바나나');
      await _tap(tester, _menu('카테고리'));
      _seed(
        categories: [
          ..._two,
          _category('new', '점심', itemIds: ['b']),
        ],
      );
      await _tap(tester, _inSheet(find.text('아침')));
      await _tap(tester, _inSheet(find.widgetWithText(FilledButton, '저장')));
      expect(_itemsOf('new'), {'b'});
      expect(_itemsOf('morning'), {'e', 'b'});
      expect(_itemsOf('snack'), {'b', 'a'});
      await _waitToast(tester);
    });

    testWidgets('카테고리가 하나도 없으면 만들기부터 열고, 만들면 그 음식이 담겨 '
        '있다', (tester) async {
      _seed();
      await _pump(tester);
      await _openCardMenu(tester, '계란');
      await _tap(tester, _menu('카테고리'));
      expect(_inSheet(find.text('카테고리 만들기')), findsOneWidget);
      await tester.enterText(find.byType(TextField), '아침');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '만들기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('아침에 담았어요'), findsOneWidget);
      expect(find.byType(MyDietCategoryFoodScreen), findsNothing);
      expect(FirestoreService.loadMyDietCategories().single.itemIds, ['e']);
      await _waitToast(tester);
    });
  });

  group('카테고리를 보는 중의 추가', () {
    testWidgets('검색: 저장했지만 담지 않은 음식은 "+", 누르면 카테고리에만 담고, '
        '다시 누르면 마이 식단에는 남긴다. 새 음식은 둘 다에 넣는다', (tester) async {
      _seed(categories: _two);
      await _pump(
        tester,
        search: (_) async => (
          items: [
            _food('계란', kcal: '80'),
            _food('고구마', kcal: '130'),
          ],
          error: null,
        ),
      );
      await _tap(tester, _pill('간식'));
      await _tap(tester, find.widgetWithText(TextButton, '추가'));
      expect(_menu('저장한 음식 고르기'), findsOneWidget);
      await _tap(tester, _menu('음식 검색'));
      expect(find.text('간식에 추가'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '음식');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump();
      expect(find.text('담김'), findsNothing);

      Future<void> tapResult(String name) async {
        await tester.tap(
          find.descendant(of: find.byType(ListView), matching: find.text(name)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }

      await tapResult('계란');
      expect(find.text('담김'), findsOneWidget);
      expect(find.text('간식에 담았어요'), findsOneWidget);
      expect(_itemsOf('snack'), {'b', 'a', 'e'});
      expect(FirestoreService.loadMyDiet(), hasLength(3));
      await tapResult('계란');
      expect(_itemsOf('snack'), {'b', 'a'});
      expect(FirestoreService.loadMyDiet(), hasLength(3));
      await tapResult('고구마');
      expect(FirestoreService.loadMyDiet(), hasLength(4));
      expect(
        _itemsOf('snack'),
        contains(FirestoreService.loadMyDiet().last.id),
      );
      await _waitToast(tester);
      await _tap(tester, find.byTooltip('Back'));
      expect(_cards(tester), ['바나나', '아몬드', '고구마']);
    });

    testWidgets('"전체"에서는 "저장한 음식 고르기"가 없다', (tester) async {
      _seed(categories: _two);
      await _pump(tester);
      await _tap(tester, find.widgetWithText(TextButton, '추가'));
      expect(_menu('직접 입력'), findsOneWidget);
      expect(_menu('저장한 음식 고르기'), findsNothing);
    });

    testWidgets('빈 카테고리의 "음식 고르기"는 고르는 화면을 연다', (tester) async {
      _seed(categories: [_category('x', '점심')]);
      await _pump(tester);
      await _tap(tester, _pill('점심'));
      expect(find.text(keepAll('아직 담은 음식이 없어요')), findsOneWidget);
      await _tap(tester, find.widgetWithText(FilledButton, '음식 고르기'));
      expect(find.byType(MyDietCategoryFoodScreen), findsOneWidget);
    });
  });

  group('작은 화면·큰 글자', () {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 1.25),
      (const Size(360, 640), 1.25),
    ]) {
      testWidgets('${size.width.round()}×${size.height.round()}·글자 $scale배: '
          '넘치거나 잘리지 않는다', (tester) async {
        _seed(
          categories: [
            for (var i = 0; i < 14; i++)
              _category('$i', '일곱글자이름$i', emoji: i.isEven ? '🍩' : null),
          ],
        );
        await _pump(tester, size: size, scale: scale);
        await _openCardMenu(tester, '바나나');
        await _tap(tester, _menu('카테고리'));
        expect(tester.takeException(), isNull);
        await _tap(tester, _inSheet(find.widgetWithText(FilledButton, '저장')));
        await _waitToast(tester);

        await _tap(tester, _folderButton);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
        await tester.pumpAndSettle();
        expect(
          tester
              .getRect(_inSheet(find.widgetWithText(FilledButton, '만들기')))
              .bottom,
          lessThanOrEqualTo(size.height - 260),
        );
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await _tap(tester, _inSheet(find.bySemanticsLabel('이모지 고르기')));
        expect(tester.takeException(), isNull);
        // 이모지 단계에서 바깥을 누르면 이름 단계로 돌아가고(적던 이름이 남는다),
        // 한 번 더 눌러야 닫힌다.
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(_inSheet(find.text('이름')), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);

        await _tap(tester, _pill('일곱글자이름0'));
        expect(find.text(keepAll('아직 담은 음식이 없어요')), findsOneWidget);
        await _tap(tester, _pill('일곱글자이름0'));
        await _tap(tester, _menu('순서 바꾸기'));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
