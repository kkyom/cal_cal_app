import 'dart:async';

import 'package:cal_cal_app/food_detail_screen.dart';
import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_photo_analysis_screen.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/nutrition_label_scan_screen.dart';
import 'package:cal_cal_app/support_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 뒤로 아이콘 통일: 테마 `actionIconTheme`(기본 뒤로 버튼)와 `AppBackButton`이 앱 전체에서
/// Lucide 꺾쇠 하나를 쓰고, 누르면 화면이 닫힌다.

const Size _logical = Size(360, 780);

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = _logical * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// [open]을 누르면 [onOpen]을 부르는 화면 하나를 올린다.
Future<void> _pumpLauncher(
  WidgetTester tester,
  Future<void> Function(BuildContext context) onOpen, {
  double textScale = 1,
}) async {
  _useNarrowView(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => onOpen(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 화면을 push 하고 첫 프레임이 뜰 때까지 기다린다(분석 중 화면처럼 끝나지 않는
/// 움직임이 있어도 `pumpAndSettle`로 걸리지 않게 시간만 흘린다).
Future<void> _pushScreen(WidgetTester tester, Widget screen) async {
  await _pumpLauncher(
    tester,
    (c) => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => screen)),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// 지금 화면에 뒤로 아이콘이 하나이고, 누르면 그 화면이 닫히는지 본다.
Future<void> _expectBackCloses(WidgetTester tester, Type screen) async {
  expect(find.byType(screen), findsOneWidget);
  expect(find.byIcon(LucideIcons.chevronLeft), findsOneWidget);
  expect(find.byIcon(Icons.arrow_back), findsNothing);
  expect(find.byIcon(Icons.arrow_back_ios), findsNothing);
  expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
  await tester.tap(find.byIcon(LucideIcons.chevronLeft));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.byType(screen), findsNothing);
}

FoodItem _food() => FoodItem.fromApiRow({
  'FOOD_NM_KR': '현미밥',
  'AMT_NUM1': '210',
  'AMT_NUM3': '300',
  'AMT_NUM4': '6',
  'AMT_NUM5': '3',
  'AMT_NUM6': '60',
  'NUTRI_AMOUNT_SERVING': '210',
}, '현미밥');

void main() {
  group('뒤로 아이콘', () {
    testWidgets('테마는 두 앱 테마를 같은 값으로 본다(리빌드마다 테마 전환 애니메이션을 돌리지 않는다)', (
      tester,
    ) async {
      expect(AppTheme.light(), AppTheme.light());
    });

    testWidgets('leading 을 지정하지 않은 AppBar 도 Lucide 꺾쇠 하나이고 누르면 닫힌다', (
      tester,
    ) async {
      await _pushScreen(
        tester,
        Scaffold(appBar: AppBar(title: const Text('아무 화면'))),
      );
      expect(find.text('아무 화면'), findsOneWidget);
      expect(find.byIcon(LucideIcons.chevronLeft), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
      await tester.tap(find.byIcon(LucideIcons.chevronLeft));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('아무 화면'), findsNothing);
    });

    testWidgets('AppBackButton: 크기·색·탭 영역·이름이 정해져 있고 onPressed 를 따른다', (
      tester,
    ) async {
      var pressed = 0;
      _useNarrowView(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(child: AppBackButton(onPressed: () => pressed++)),
          ),
        ),
      );
      final icon = tester.widget<Icon>(find.byIcon(LucideIcons.chevronLeft));
      expect(icon.size, AppSizes.iconNav);
      final button = tester.widget<IconButton>(find.byType(IconButton));
      expect(button.color, AppColors.textPrimary);
      expect(button.tooltip, '뒤로');
      final hit = tester.getSize(find.byType(IconButton));
      expect(hit.width, greaterThanOrEqualTo(AppSizes.minTouch));
      expect(hit.height, greaterThanOrEqualTo(AppSizes.minTouch));
      // 읽기 도구에는 툴팁('뒤로')이 버튼 이름으로 읽힌다.
      final semantics = tester.getSemantics(find.byType(IconButton));
      expect(semantics.tooltip, '뒤로');
      expect(semantics.flagsCollection.isButton, isTrue);
      await tester.tap(find.byType(IconButton));
      expect(pressed, 1);
    });

    testWidgets('음식 상세', (tester) async {
      await _pushScreen(tester, FoodDetailScreen(food: _food()));
      await _expectBackCloses(tester, FoodDetailScreen);
    });

    testWidgets('음식 분석', (tester) async {
      await _pushScreen(
        tester,
        FoodPhotoAnalysisScreen(
          initialSource: ImageSource.camera,
          addToPendingList: true,
          // 사진을 고르는 동안 멈춰 있게 둔다(끝나지 않는 Future).
          pickImage: (_) => Completer<XFile?>().future,
          quotaStream: () => null,
        ),
      );
      await _expectBackCloses(tester, FoodPhotoAnalysisScreen);
    });

    testWidgets('AppBar leading 의 AppBackButton 은 기본 뒤로 버튼과 같은 48×48이다', (
      tester,
    ) async {
      await _pushScreen(
        tester,
        Scaffold(appBar: AppBar(title: const Text('기본'))),
      );
      final basic = tester.getRect(find.byType(IconButton));
      expect(basic.size, const Size.square(AppSizes.minTouch));
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await _pushScreen(
        tester,
        Scaffold(
          appBar: AppBar(
            leading: AppBackButton(onPressed: () {}),
            title: const Text('직접'),
          ),
        ),
      );
      final custom = tester.getRect(find.byType(IconButton));
      // AppBar leading 칸(56)을 다 채워 커지지 않는다. 그림 자리도 같다.
      expect(custom.size, basic.size);
      expect(custom.center, basic.center);
    });

    testWidgets('영양성분표 분석', (tester) async {
      await _pushScreen(
        tester,
        NutritionLabelScanScreen(
          // 사진을 고르는 동안 멈춰 있게 둔다(끝나지 않는 Future).
          pickImage: (_) => Completer<XFile?>().future,
          quotaStream: () => null,
        ),
      );
      await _expectBackCloses(tester, NutritionLabelScanScreen);
    });

    testWidgets('음식 검색: 고른 것이 없으면 바로 닫힌다', (tester) async {
      await _pushScreen(
        tester,
        FoodSearchScreen(
          mealName: '아침',
          search: (q) async => (items: <FoodItem>[], error: null),
        ),
      );
      await _expectBackCloses(tester, FoodSearchScreen);
    });

    testWidgets('마이 식단에 추가', (tester) async {
      await _pushScreen(
        tester,
        MyDietSearchScreen(
          search: (q) async => (items: <FoodItem>[], error: null),
        ),
      );
      await _expectBackCloses(tester, MyDietSearchScreen);
    });

    testWidgets('설정 하위 화면(문의 및 피드백)은 기본 뒤로 버튼이 같은 그림이다', (tester) async {
      await _pushScreen(tester, const SupportScreen());
      await _expectBackCloses(tester, SupportScreen);
    });
  });
}
