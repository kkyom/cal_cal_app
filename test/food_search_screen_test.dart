import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/direct_record_sheet.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/keyboard_actions_config.dart';
import 'package:cal_cal_app/keyboard_dismiss.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 음식 검색 화면의 나가기(왼쪽 스와이프·뒤로 가기), 기록 방법 알약, 검색 결과에
/// 따른 문의 아이콘, 직접 기록 시트의 입력 확인과 '마이 식단에도 저장' 스위치.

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
  FoodSearchRequest? search,
  bool dismissKeyboardOnTap = false,
}) async {
  _useNarrowView(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      // 앱처럼 입력칸 밖을 누르면 키보드를 내리는 감싸개(lib/main.dart).
      builder: dismissKeyboardOnTap
          ? (context, child) => KeyboardDismissWrapper(child: child)
          : null,
      home: const Scaffold(body: Text('홈')),
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<List<FoodRecord>>(
          builder: (_) =>
              FoodSearchScreen(
            mealName: '아침',
            initialFoods: initialFoods,
            search: search,
          ),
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

FoodItem _item(String name) => FoodItem.fromApiRow(
      {'FOOD_NM_KR': name, 'AMT_NUM1': '77', 'AMT_NUM6': '20'},
      name,
    );

/// 검색창에 쓰고 디바운스·검색이 끝날 때까지 흘린다.
Future<void> _typeQuery(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField).first, query);
  // 결과 칸이 그려지며 디바운스를 걸고, 그 시간이 지나야 검색한다.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
  await tester.pump();
}

const _feedbackTooltip = '검색 결과가 이상하면 알려주세요';

/// 카드 안 영양 줄에 가운데점이 남아 있으면 찾는다.
Finder _dotSeparated() => find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains(' · '),
    );

void main() {
  group('키보드가 올라올 때', () {
    testWidgets('검색 전 안내와 기록 완료 버튼이 움직이지 않는다', (tester) async {
      const homeIndicator = FakeViewPadding(bottom: 34 * 3);
      // reset 은 _useNarrowView 가 건다.
      tester.view.viewPadding = homeIndicator;
      tester.view.padding = homeIndicator;
      await _pushSearch(tester);

      final hint = find.text(keepAll('찾고 있는 음식명을 검색해보세요'));
      final button = find.widgetWithText(FilledButton, '기록 완료');
      final hintBefore = tester.getRect(hint);
      final buttonBefore = tester.getRect(button);

      await tester.tap(find.byType(TextField));
      // 키보드가 올라오는 동안 엔진은 아래 안전 영역(padding)을 키보드 높이만큼
      // 줄이고, viewPadding 은 그대로 둔다.
      for (final keyboard in [10.0, 34.0, 336.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
        tester.view.padding = FakeViewPadding(
          bottom: keyboard < 34 ? (34 - keyboard) * 3 : 0,
        );
        await tester.pump();
        expect(tester.getRect(hint), hintBefore, reason: '키보드 $keyboard');
        expect(tester.getRect(button), buttonBefore, reason: '키보드 $keyboard');
      }
    });
  });

  group('음식 카드 영양 줄', () {
    testWidgets('검색 결과: kcal 은 기준량 줄에 오르고 탄단지 줄은 점 없이 caption 이다',
        (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: [_item('바나나')], error: null),
      );
      await _typeQuery(tester, '바나나');

      final kcal = find.text('77 kcal');
      final carb = find.text('탄 20g', findRichText: true);
      expect(kcal, findsOneWidget);
      expect(carb, findsOneWidget);
      expect(tester.getRect(kcal).bottom,
          lessThanOrEqualTo(tester.getRect(carb).top));
      expect(
        tester.widget<RichText>(carb).text.style?.fontSize,
        AppFontSize.caption,
      );
      expect(tester.widget<Text>(kcal).style?.fontSize, AppFontSize.small);
      expect(_dotSeparated(), findsNothing);
    });

    FoodItem popularItem(String name) => FoodItem.fromApiRow({
          'FOOD_NM_KR': name,
          'AMT_NUM1': '77',
          'AMT_NUM6': '20',
          'RECORD_BADGE': '많이 기록한 음식',
        }, name);

    testWidgets('검색 결과: 서버가 뱃지를 보낸 음식에만 이름 오른쪽에 꼬리표가 '
        '붙고, 담으면 담은 음식 카드에는 없다', (tester) async {
      final popular = popularItem('바나나');
      await _pushSearch(
        tester,
        search: (q) async => (items: [popular, _item('바나나칩')], error: null),
      );
      await _typeQuery(tester, '바나나');

      expect(find.byType(FoodRecordBadge), findsOneWidget);
      final badge = tester.getRect(find.byType(FoodRecordBadge));
      final name = tester.getRect(
        find.descendant(of: find.byType(Wrap), matching: find.text('바나나')),
      );
      expect(badge.left, closeTo(name.right + AppSpacing.xs, 0.5));
      expect(badge.center.dy, closeTo(name.center.dy, 0.5));

      await tester.tap(find.byTooltip('바로 추가').first);
      await tester.pumpAndSettle();
      expect(find.text('바나나'), findsOneWidget);
      expect(find.byType(FoodRecordBadge), findsNothing);
    });

    testWidgets('검색 결과: 이름이 길면 뱃지는 이름과 기준량 줄 사이로 내려간다', (tester) async {
      const longName = '전주식 콩나물 돌솥비빔밥 곱빼기';
      await _pushSearch(
        tester,
        search: (q) async => (items: [popularItem(longName)], error: null),
      );
      await _typeQuery(tester, '비빔밥');

      final badge = tester.getRect(find.byType(FoodRecordBadge));
      final name = tester.getRect(find.text(longName));
      expect(badge.left, name.left);
      expect(badge.top, greaterThanOrEqualTo(name.bottom));
      expect(
        badge.bottom,
        lessThanOrEqualTo(tester.getRect(find.text('77 kcal')).top),
      );
    });

    testWidgets('담은 음식: 이름이 같은 다른 회사 상품은 이름 바로 위 브랜드로 '
        '가려지고, 브랜드가 없으면 줄이 없다', (tester) async {
      FoodRecord riceCake(String code, String brand) => FoodItem.fromApiRow({
            'FOOD_CD': code,
            'FOOD_NM_KR': '가래떡',
            'BRAND_DISPLAY': brand,
            'AMT_NUM1': '213',
            'AMT_NUM6': '48.8',
          }, '가래떡').toRecord(100);
      await _pushSearch(
        tester,
        initialFoods: [
          riceCake('P1', '춘희네쑥개떡'),
          riceCake('P2', '경기떡집'),
          _egg,
        ],
      );

      expect(find.text('가래떡'), findsNWidgets(2));
      expect(find.text('계란'), findsOneWidget);
      expect(find.byType(FoodBrandLine), findsNWidgets(2));
      for (final (index, brand) in ['춘희네쑥개떡', '경기떡집'].indexed) {
        expect(
          tester.getRect(find.text(brand)).bottom,
          closeTo(tester.getRect(find.text('가래떡').at(index)).top, 0.5),
        );
      }
    });

    testWidgets('담은 음식: 1개 무게를 아는 원재료는 개수와 그램을 함께 보인다', (tester) async {
      FoodRecord record(
        String code,
        String name,
        double amount, {
        String? weight,
        String? unit,
      }) => FoodItem.fromApiRow({
            'FOOD_CD': code,
            'FOOD_NM_KR': name,
            'SERVING_SIZE': '100g',
            'AMT_NUM1': '97',
            'Z10500': ?weight,
            'UNIT_NAME': ?unit,
          }, name).toRecord(amount);
      await _pushSearch(
        tester,
        initialFoods: [
          record('R1', '계란', 110, weight: '55g', unit: '개'),
          record('R2', '두부', 150, weight: '300g', unit: '모'),
          record('R3', '소고기', 100),
          record('P1', '신라면', 130, weight: '130g'),
        ],
      );

      for (final label in ['2개(110g)', '0.5모(150g)', '100g', '130g']) {
        expect(find.text(label, skipOffstage: false), findsOneWidget);
      }
    });

    testWidgets('담은 음식: 담은 양 옆에 kcal, 양을 모르면 kcal 만 둔다', (tester) async {
      const weighed = FoodRecord(
        name: '현미밥',
        carb: 70,
        protein: 7,
        fat: 1,
        sourceFoodItemJson: {'servingUnit': 'g'},
        sourceLoggedAmount: 210,
      );
      await _pushSearch(tester, initialFoods: const [weighed, _egg]);

      final amount = find.text('210g');
      final weighedKcal = find.text('${weighed.kcal.toStringAsFixed(0)} kcal');
      expect(amount, findsOneWidget);
      expect(weighedKcal, findsWidgets);
      expect(tester.getRect(weighedKcal.first).top,
          tester.getRect(amount).top);
      // 양을 모르는 계란은 kcal 만: 앞에 빈 간격이 생기지 않는다.
      final eggKcal = find.text('${_egg.kcal.toStringAsFixed(0)} kcal');
      final eggName = find.text('계란');
      expect(tester.getRect(eggKcal.last).left, tester.getRect(eggName).left);
      expect(_dotSeparated(), findsNothing);
    });
  });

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
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    Future<void> openSheet(WidgetTester tester) async {
      await _pushSearch(tester);
      await tester.tap(find.text('직접 기록'));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester) async {
      await tester.ensureVisible(_inSheet(find.text('기록에 추가하기')));
      await tester.tap(_inSheet(find.text('기록에 추가하기')));
      await tester.pump();
    }

    /// 음식명 0, 먹은 양 1, 탄수화물 2, 단백질 3, 지방 4, (펼치면) 식이섬유 5.
    Finder field(int index) => _inSheet(find.byType(TextField)).at(index);

    bool hasFocus(WidgetTester tester, int index) =>
        tester.widget<TextField>(field(index)).focusNode!.hasFocus;

    Future<void> openFiber(WidgetTester tester) async {
      await tester.ensureVisible(_inSheet(find.text('식이섬유')));
      await tester.tap(_inSheet(find.text('식이섬유')));
      await tester.pumpAndSettle();
    }

    testWidgets('빈 채로 누르면 무엇이 빠졌는지 알리고, 고치면 문구를 지운다', (tester) async {
      await openSheet(tester);
      await submit(tester);
      expect(find.text(keepAll('음식명을 입력해주세요')), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);

      await tester.enterText(field(0), '닭가슴살');
      await tester.pump();
      expect(find.text(keepAll('음식명을 입력해주세요')), findsNothing);

      await submit(tester);
      expect(find.text(keepAll('먹은 양을 숫자로 입력해주세요')), findsOneWidget);
    });

    testWidgets('탄단지가 모두 0이거나 식이섬유가 탄수화물보다 많으면 알린다', (tester) async {
      await openSheet(tester);
      await tester.enterText(field(0), '닭가슴살');
      await tester.enterText(field(1), '100');
      await submit(tester);
      expect(
        find.text(keepAll('탄수화물·단백질·지방 중 하나는 입력해주세요')),
        findsOneWidget,
      );

      await tester.enterText(field(2), '3');
      await openFiber(tester);
      await tester.enterText(field(5), '5');
      await submit(tester);
      expect(
        find.text(keepAll('식이섬유는 탄수화물보다 많을 수 없어요')),
        findsOneWidget,
      );
      expect(hasFocus(tester, 5), isTrue);
    });

    testWidgets('식이섬유 칸은 접혀 있다가 누르면 펼쳐지고 그 칸으로 옮긴다', (tester) async {
      await openSheet(tester);
      expect(_inSheet(find.text('식이섬유 (선택)')), findsNothing);
      expect(_inSheet(find.byType(TextField)), findsNWidgets(5));

      await openFiber(tester);
      expect(_inSheet(find.text('식이섬유 (선택)')), findsOneWidget);
      expect(_inSheet(find.byType(TextField)), findsNWidgets(6));
      expect(hasFocus(tester, 5), isTrue);
      // 한 번 펼치면 다시 접지 않는다(펼치는 버튼이 없어진다).
      expect(_inSheet(find.text('식이섬유')), findsNothing);
    });

    testWidgets('칸 안 안내 글자 없이 레이블만 두고, 먹은 양은 "먹은 양"이다', (tester) async {
      await openSheet(tester);
      expect(_inSheet(find.text('먹은 양')), findsOneWidget);
      expect(_inSheet(find.text('먹은양')), findsNothing);
      for (final f in tester.widgetList<TextField>(
        _inSheet(find.byType(TextField)),
      )) {
        expect(f.decoration?.hintText, isNull);
      }
    });

    testWidgets('탄단지를 쓸 때마다 칼로리를 다시 셈한다', (tester) async {
      await openSheet(tester);
      expect(_inSheet(find.text('0 kcal')), findsOneWidget);

      await tester.enterText(field(2), '12');
      await tester.pump();
      expect(_inSheet(find.text('48 kcal')), findsOneWidget);

      await tester.enterText(field(3), '30');
      await tester.enterText(field(4), '8');
      await tester.pump();
      // 12×4 + 30×4 + 8×9
      expect(_inSheet(find.text('240 kcal')), findsOneWidget);

      // 식이섬유는 순탄수화물에서 빠진다(기록의 kcal 과 같은 식).
      await openFiber(tester);
      await tester.enterText(field(5), '2');
      await tester.pump();
      expect(_inSheet(find.text('232 kcal')), findsOneWidget);
    });

    testWidgets('먹은 양이 비면 "먹은 양을" 짚는다', (tester) async {
      await openSheet(tester);
      await tester.enterText(field(0), '닭가슴살');
      await submit(tester);
      expect(find.text(keepAll('먹은 양을 숫자로 입력해주세요')), findsOneWidget);
      expect(hasFocus(tester, 1), isTrue);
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

    Future<void> fillChicken(WidgetTester tester) async {
      await tester.enterText(field(0), '닭가슴살');
      await tester.enterText(field(1), '150');
      await tester.enterText(field(2), '2');
      await tester.enterText(field(3), '33');
      await tester.enterText(field(4), '3');
    }

    Finder saveSwitch() => _inSheet(find.byType(AppSwitch));

    testWidgets('"마이 식단에도 저장"은 버튼 위에 꺼진 채로 있고, 끈 채 담으면 '
        '마이 식단은 그대로다', (tester) async {
      await openSheet(tester);
      expect(_inSheet(find.text(keepAll('마이 식단에도 저장'))), findsOneWidget);
      expect(tester.widget<AppSwitch>(saveSwitch()).value, isFalse);
      expect(
        tester.getTopLeft(saveSwitch()).dy,
        lessThan(tester.getTopLeft(_inSheet(find.text('기록에 추가하기'))).dy),
      );

      await fillChicken(tester);
      await submit(tester);
      // 시트가 닫힐 만큼만 진행한다(pumpAndSettle 은 토스트 2초까지 다 돌린다).
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('닭가슴살'), findsOneWidget);
      expect(FirestoreService.loadMyDiet(), isEmpty);
      expect(find.text('음식을 추가했어요'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('켜고 담으면 식사에 담기면서 마이 식단에도 직접 입력으로 저장되고, '
        '토스트는 한 번만 뜬다', (tester) async {
      await openSheet(tester);
      await fillChicken(tester);
      // 글자를 눌러도 켜진다.
      await tester.ensureVisible(_inSheet(find.text(keepAll('마이 식단에도 저장'))));
      await tester.tap(_inSheet(find.text(keepAll('마이 식단에도 저장'))));
      await tester.pump();
      expect(tester.widget<AppSwitch>(saveSwitch()).value, isTrue);

      await submit(tester);
      await tester.pump(const Duration(milliseconds: 400));

      // 식사에 담겼다.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('닭가슴살'), findsOneWidget);
      // 마이 식단에는 먹은 양이 기준량인 직접 입력 음식으로 들어갔다.
      final saved = FirestoreService.loadMyDiet().single;
      expect(saved.isManual, isTrue);
      expect(saved.food.name, '닭가슴살');
      expect(saved.food.servingAmount, 150);
      expect(saved.food.protein, 33);
      // 담은 목록의 별도 저장됨으로 바뀐다.
      expect(find.byTooltip('마이 식단에서 삭제'), findsOneWidget);
      // 토스트는 한 번(담았다는 토스트는 따로 띄우지 않는다).
      expect(find.text('마이 식단에도 저장했어요'), findsOneWidget);
      expect(find.text('음식을 추가했어요'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('360×640·글자 $scale배: 키보드가 올라와도 버튼이 키보드 위에 '
          '보이고, 시트는 상태 표시줄 아래에서 멈춘다', (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = const FakeViewPadding(top: 24 * 3);
        tester.view.viewPadding = const FakeViewPadding(top: 24 * 3);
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
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showDirectRecordSheet(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await tester.tap(field(0));
        const keyboard = 300.0;
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
        await tester.pumpAndSettle();

        final barTop = 640 - keyboard - kKeyboardActionsBarHeight;
        final button = find.ancestor(
          of: _inSheet(find.text('기록에 추가하기')),
          matching: find.byType(FilledButton),
        );
        expect(tester.getRect(button).bottom, lessThanOrEqualTo(barTop));
        expect(tester.getTopLeft(find.byType(BottomSheet)).dy, 24);
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
      });
    }
  });

  group('기록 방법 알약', () {
    testWidgets('마이 식단 · 사진으로 기록 · 직접 기록 셋이다', (tester) async {
      await _pushSearch(tester);
      expect(find.widgetWithText(TextButton, '마이 식단'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '사진으로 기록'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '직접 기록'), findsOneWidget);
      expect(find.text('이미지로 기록'), findsNothing);
    });
  });

  group('담은 음식의 별', () {
    setUp(() {
      FirestoreService.debugReset();
      AuthService.debugIsGuest = false;
    });
    tearDown(() {
      FirestoreService.debugReset();
      AuthService.debugIsGuest = null;
    });

    testWidgets('계란 2개를 담고 눌러도 마이 식단에는 1개(55g)로 저장하고, '
        '담은 양은 그대로다', (tester) async {
      final eggs = FoodItem.fromApiRow(const {
        'FOOD_CD': 'R1',
        'FOOD_NM_KR': '계란',
        'SERVING_SIZE': '100g',
        'AMT_NUM1': '140',
        'Z10500': '55g',
        'UNIT_NAME': '개',
      }, '계란').toRecord(110);
      await _pushSearch(tester, initialFoods: [eggs]);

      await tester.tap(find.byTooltip('마이 식단에 저장'));
      await tester.pump();

      final saved = FirestoreService.loadMyDiet().single;
      expect(saved.food.servingLabel, '1개(55g)');
      expect(saved.food.kcal, closeTo(77, 0.001));
      expect(find.text('2개(110g)'), findsOneWidget);
      expect(find.byTooltip('마이 식단에서 삭제'), findsOneWidget);
      // 토스트 타이머를 흘려보낸다.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('게스트 (Figma 28절)', () {
    setUp(() {
      FirestoreService.debugReset();
      AuthService.debugIsGuest = true;
    });
    tearDown(() {
      FirestoreService.debugReset();
      AuthService.debugIsGuest = null;
    });

    testWidgets('검색 결과의 별을 눌러도 저장하지 않고 마이 식단 로그인 시트를 '
        '띄운다. 닫으면 빈 별 그대로다', (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: [_item('바나나')], error: null),
      );
      await _typeQuery(tester, '바나나');
      await tester.tap(find.byTooltip('마이 식단에 저장'));
      await tester.pumpAndSettle();

      expect(find.text(keepAll('로그인하고 마이\u00A0식단 쓰기')), findsOneWidget);
      expect(FirestoreService.loadMyDiet(), isEmpty);

      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byTooltip('마이 식단에 저장'), findsOneWidget);
      expect(FirestoreService.loadMyDiet(), isEmpty);
    });

    testWidgets('직접 기록 시트에 "마이 식단에도 저장"을 두지 않는다', (tester) async {
      await _pushSearch(tester);
      await tester.tap(find.text('직접 기록'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text(keepAll('마이 식단에도 저장')), findsNothing);
      expect(find.byType(AppSwitch), findsNothing);
      expect(find.text('기록에 추가하기'), findsOneWidget);
    });
  });

  group('검색 결과 문의 아이콘', () {
    testWidgets('결과가 떠 있을 때만 보이고, 검색어를 지우면 숨는다', (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: [_item('바나나')], error: null),
      );
      expect(find.byTooltip(_feedbackTooltip), findsNothing);

      await _typeQuery(tester, '바나나');
      expect(find.text('바나나'), findsWidgets);
      expect(find.byTooltip(_feedbackTooltip), findsOneWidget);

      await tester.tap(find.byTooltip('검색어 지우기'));
      await tester.pump();
      expect(find.byTooltip(_feedbackTooltip), findsNothing);
    });

    testWidgets('왼쪽 뒤로 아이콘과 같은 간격이고, 나타나도 제목이 밀리지 않는다', (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: [_item('바나나')], error: null),
      );
      final screen = tester.getRect(find.byType(FoodSearchScreen));
      final title = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('아침'),
      );
      expect(tester.getCenter(title).dx, screen.center.dx);

      await _typeQuery(tester, '바나나');
      final icon =
          tester.getRect(find.byIcon(LucideIcons.messageCircleQuestion));
      final back = tester.getRect(find.byIcon(LucideIcons.chevronLeft));
      expect(screen.right - icon.right, 16);
      expect(back.left - screen.left, 16);
      expect(tester.getCenter(title).dx, screen.center.dx);
      expect(
        tester
            .getSize(
              find.widgetWithIcon(
                IconButton,
                LucideIcons.messageCircleQuestion,
              ),
            )
            .width,
        AppSizes.minTouch,
      );
    });

    testWidgets('검색어를 지우면 키보드가 내려가 있었어도 검색창에 커서를 준다', (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: [_item('바나나')], error: null),
      );
      await _typeQuery(tester, '바나나');

      // '검색' 키나 결과 끌기로 키보드를 내린 상태.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.focusNode!.hasFocus, isFalse);

      await tester.tap(find.byTooltip('검색어 지우기'));
      await tester.pump();
      expect(field.controller!.text, isEmpty);
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets('키보드가 올라와 있으면 지우는 동안 한 번도 내려가지 않는다', (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: [_item('바나나')], error: null),
        dismissKeyboardOnTap: true,
      );
      await tester.showKeyboard(find.byType(TextField).first);
      await _typeQuery(tester, '바나나');

      final field = tester.widget<TextField>(find.byType(TextField).first);
      final changes = <bool>[];
      field.focusNode!.addListener(() => changes.add(field.focusNode!.hasFocus));

      // 손가락이 닿는 순간(누름)에 키보드를 내리는 감싸개가 있어도 그대로다.
      await tester.tap(find.byTooltip('검색어 지우기'));
      await tester.pump();
      expect(field.controller!.text, isEmpty);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(changes, isEmpty);
    });

    testWidgets('결과가 없으면 아이콘 대신 "없다고 알려주기"로 문의를 연다', (tester) async {
      await _pushSearch(
        tester,
        search: (q) async => (items: const <FoodItem>[], error: null),
      );
      await _typeQuery(tester, '곤약젤리밥');

      expect(find.byTooltip(_feedbackTooltip), findsNothing);
      expect(find.text(keepAll('검색 결과가 없어요')), findsOneWidget);

      await tester.tap(find.text('찾는 음식이 없다고 알려주기'));
      await tester.pumpAndSettle();
      expect(find.text('검색 결과가 이상한가요?'), findsOneWidget);
      // '찾는 음식이 없어요'가 골라진 채로 열려 바로 보낼 수 있다.
      final send = tester.widget<FilledButton>(
        find.ancestor(of: find.text('보내기'), matching: find.byType(FilledButton)),
      );
      expect(send.onPressed, isNotNull);
    });
  });
}
