import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/onboarding_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 토스트가 방금 누른 하단 고정 버튼을 가리지 않고 그 위 12에 뜨는지 360폭에서 본다.

/// 360×780, 하단 안전 영역 34(홈 인디케이터가 있는 기기).
void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

void _openKeyboard(WidgetTester tester) {
  tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
}

Widget _app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);

Rect _toastRect(WidgetTester tester) =>
    tester.getRect(find.byType(AppToastBar));

/// 하단 고정 버튼. 화면들이 아직 쓰는 옛 버튼 종류를 이름으로 적지 않으려고
/// 공통 부모 형식으로 찾는다.
Finder _elevated(String label) => find.ancestor(
      of: find.text(label),
      matching: find.bySubtype<ButtonStyleButton>(),
    );

Finder _onboardingField(String label) => find.descendant(
      of: find.widgetWithText(AppTextField, label),
      matching: find.byType(TextField),
    );

/// 저장이 실패하는 온보딩을 마지막 단계("완료" 버튼)까지 진행한다.
/// 신체 정보 단계의 오류 토스트는 값이 틀리면 버튼이 꺼져 있어 누를 수 없으므로,
/// 버튼으로 띄울 수 있는 저장 실패 토스트로 위치를 본다.
Future<void> _pumpOnboardingAtLastStep(WidgetTester tester) async {
  await tester.pumpWidget(
    _app(
      OnboardingScreen(
        onFinished: (_) async => throw Exception('네트워크 없음'),
      ),
    ),
  );
  await tester.tap(find.text('다이어트'));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
  await tester.tap(find.text('보통'));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();

  await tester.tap(find.text('여성'));
  await tester.enterText(_onboardingField('나이'), '30');
  await tester.enterText(_onboardingField('키'), '165');
  await tester.enterText(_onboardingField('현재 체중'), '70');
  await tester.enterText(_onboardingField('목표 체중'), '60');
  await tester.pump();
  await tester.tap(_elevated('다음'));
  await tester.pumpAndSettle();
  expect(_elevated('완료'), findsOneWidget);
}

Future<void> _tapAndShowToast(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pump();
  await tester.pump();
  expect(find.byType(AppToastBar), findsOneWidget);
}

void main() {
  tearDown(AppToaster.dismissCurrent);

  group('온보딩 "다음/완료" 버튼', () {
    testWidgets('키보드 없음: 토스트가 버튼 위 12에 뜬다', (tester) async {
      _useNarrowView(tester);
      await _pumpOnboardingAtLastStep(tester);

      await _tapAndShowToast(tester, _elevated('완료'));
      final button = tester.getRect(_elevated('완료'));
      expect(button.height, AppSizes.primaryButtonHeight);
      expect(_toastRect(tester).bottom, lessThanOrEqualTo(button.top));
      expect(_toastRect(tester).bottom, button.top - AppSpacing.sm);
    });

    testWidgets('키보드 있음: 키보드 위로 올라온 버튼 위 12에 뜬다', (tester) async {
      _useNarrowView(tester);
      await _pumpOnboardingAtLastStep(tester);
      _openKeyboard(tester);
      await tester.pumpAndSettle();

      await _tapAndShowToast(tester, _elevated('완료'));
      final button = tester.getRect(_elevated('완료'));
      // 버튼은 키보드(300)와 완료 바(45) 위에 있다.
      expect(button.bottom, lessThanOrEqualTo(780 - 300 - 45));
      expect(_toastRect(tester).bottom, lessThanOrEqualTo(button.top));
      expect(_toastRect(tester).bottom, button.top - AppSpacing.sm);
      expect(tester.takeException(), isNull);
    });
  });

  group('음식 상세 "기록에 추가하기" 버튼', () {
    FoodItem food() => FoodItem.fromJson({
          'name': '현미밥',
          'rawServingSize': '210g',
          'servingAmount': 210,
          'servingUnit': 'g',
          'kcal': 300,
          'carb': 65,
          'protein': 6,
          'fat': 2,
          'fiber': 3,
          'kcalPerUnit': 300 / 210,
          'carbPerUnit': 65 / 210,
          'proteinPerUnit': 6 / 210,
          'fatPerUnit': 2 / 210,
          'fiberPerUnit': 3 / 210,
        });

    testWidgets('키보드 없음: 섭취량 0 토스트가 버튼 위 12에 뜬다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(FoodDetailScreen(food: food())));
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await _tapAndShowToast(tester, _elevated('기록에 추가하기'));
      final button = tester.getRect(_elevated('기록에 추가하기'));
      expect(button.height, AppSizes.primaryButtonHeight);
      expect(_toastRect(tester).bottom, button.top - AppSpacing.sm);
    });

    testWidgets('키보드 있음: 버튼이 키보드에 가려지므로 키보드 위 12에 뜬다',
        (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(FoodDetailScreen(food: food())));
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      // 이 화면은 키보드만큼 줄어들지 않아 버튼이 키보드 밑에 남는다.
      final buttonBefore = tester.getRect(_elevated('기록에 추가하기'));
      _openKeyboard(tester);
      await tester.pump();
      expect(tester.getRect(_elevated('기록에 추가하기')), buttonBefore);

      await _tapAndShowToast(tester, _elevated('기록에 추가하기'));
      // 버튼 높이만큼 허공에 뜨지 않고 키보드·완료 바 바로 위에 붙는다.
      expect(_toastRect(tester).bottom, 780 - 300 - 45 - AppSpacing.sm);
    });
  });

  group('음식 검색 "기록 완료" 버튼', () {
    testWidgets('직접 기록으로 추가하면 "음식을 추가했어요"가 버튼 위 12에 뜬다',
        (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(const FoodSearchScreen(mealName: '아침')));
      expect(_elevated('기록 완료'), findsOneWidget);

      await tester.tap(find.text('직접 기록'));
      await tester.pumpAndSettle();
      final sheetFields = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      // 음식명, 먹은 양, 탄수화물, 단백질, 지방 순(식이섬유는 접혀 있다).
      const values = ['현미밥', '210', '65', '6', '2'];
      for (var i = 0; i < values.length; i++) {
        await tester.enterText(sheetFields.at(i), values[i]);
      }
      await tester.pump();
      final submit = find.descendant(
        of: find.byType(BottomSheet),
        matching: _elevated('기록에 추가하기'),
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      // 시트가 닫힐 만큼만 진행한다(pumpAndSettle 은 토스트 2초까지 다 돌린다).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('음식을 추가했어요'), findsOneWidget);
      final button = tester.getRect(_elevated('기록 완료'));
      expect(button.height, AppSizes.primaryButtonHeight);
      expect(_toastRect(tester).bottom, button.top - AppSpacing.sm);
      expect(tester.takeException(), isNull);
    });
  });
}
