import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/home_widget_service.dart';
import 'package:cal_cal_app/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HomeWidgetSnapshot.fromMeals', () {
    // 목표: 탄 250g·단 120g·지 60g → 250*4 + 120*4 + 60*9 = 2020kcal
    const carbGoal = 250.0;
    const proteinGoal = 120.0;
    const fatGoal = 60.0;

    HomeWidgetSnapshot snapshot(List<MealEntry> meals) =>
        HomeWidgetSnapshot.fromMeals(
          date: DateTime(2026, 12, 11, 21, 30),
          meals: meals,
          carbGoal: carbGoal,
          proteinGoal: proteinGoal,
          fatGoal: fatGoal,
        );

    test('기록이 없으면 목표 전체가 남은 칼로리다', () {
      final s = snapshot([MealEntry(name: '아침', isFixed: true)]);
      expect(s.dateKey, '2026-12-11');
      expect(s.goalKcal, 2020);
      expect(s.intakeKcal, 0);
      expect(s.remainKcal, 2020);
      expect(s.overKcal, 0);
    });

    test('여러 끼니의 탄단지를 합쳐 대시보드와 같은 방식으로 kcal 을 계산한다', () {
      final s = snapshot([
        MealEntry(
          name: '아침',
          foods: const [FoodRecord(name: '밥', carb: 65, protein: 6, fat: 1)],
        ),
        MealEntry(
          name: '점심',
          foods: const [
            FoodRecord(name: '닭가슴살', carb: 0, protein: 23, fat: 2),
          ],
        ),
      ]);
      // (65*4) + (29*4) + (3*9) = 260 + 116 + 27 = 403
      expect(s.carb, 65);
      expect(s.protein, 29);
      expect(s.fat, 3);
      expect(s.intakeKcal, 403);
      expect(s.remainKcal, 2020 - 403);
    });

    test('대시보드 카드처럼 음식별 kcal 합을 쓴다(kcalOverride·식이섬유 반영)', () {
      final s = snapshot([
        MealEntry(
          name: '간식',
          foods: const [
            // 검색·사진 기록: 저장된 열량 그대로.
            FoodRecord(
              name: '열량만 있는 음식',
              carb: 10,
              protein: 0,
              fat: 0,
              kcalOverride: 999,
            ),
            // 직접 기록: 식이섬유를 뺀 탄수화물로 (10 - 5) * 4 = 20.
            FoodRecord(name: '채소', carb: 10, protein: 0, fat: 0, fiber: 5),
          ],
        ),
      ]);
      expect(s.carb, 20);
      expect(s.intakeKcal, 1019);
      expect(s.remainKcal, 2020 - 1019);
    });

    test('목표를 넘으면 남은 칼로리는 0, 초과분을 따로 넘긴다', () {
      final s = snapshot([
        MealEntry(
          name: '저녁',
          foods: const [FoodRecord(name: '뷔페', carb: 400, protein: 100, fat: 50)],
        ),
      ]);
      // 1600 + 400 + 450 = 2450
      expect(s.intakeKcal, 2450);
      expect(s.remainKcal, 0);
      expect(s.overKcal, 430);
    });

    test('음식이 없는 끼니만 있으면 기록 전이고, 한마디는 그 상태의 후보 1이다', () {
      final s = snapshot([MealEntry(name: '아침', isFixed: true)]);
      expect(s.hasRecord, isFalse);
      expect(s.flameState, FlameState.beforeRecord);
      expect(s.flameLine, flameBubbleCopies[FlameState.beforeRecord]!.first);
    });

    test('불꽃이 상태는 숫자와 같은 음식별 kcal 합으로 고른다', () {
      // 탄단지 환산은 40kcal 이지만 kcalOverride 합 999kcal 이 숫자이자
      // 판정 기준이다. 목표 2020 의 40%(808) 이상이라 "자라는 중"이다.
      final s = snapshot([
        MealEntry(
          name: '간식',
          foods: const [
            FoodRecord(
              name: '열량만 있는 음식',
              carb: 10,
              protein: 0,
              fat: 0,
              kcalOverride: 999,
            ),
          ],
        ),
      ]);
      expect(s.intakeKcal, 999);
      expect(s.hasRecord, isTrue);
      expect(s.flameState, FlameState.growing);
    });

    test('목표 +100 을 넘으면 넘음 상태다', () {
      final s = snapshot([
        MealEntry(
          name: '저녁',
          foods: const [FoodRecord(name: '뷔페', carb: 400, protein: 100, fat: 50)],
        ),
      ]);
      expect(s.flameState, FlameState.over);
      expect(s.flameLine, flameBubbleCopies[FlameState.over]!.first);
    });

    test('위젯 데이터 키·값이 Swift 쪽에서 읽는 형태로 들어간다', () {
      final data = snapshot(const []).toWidgetData();
      expect(data[HomeWidgetKeys.signedIn], true);
      expect(data[HomeWidgetKeys.dateKey], '2026-12-11');
      expect(data[HomeWidgetKeys.goalKcal], isA<int>());
      expect(data[HomeWidgetKeys.remainKcal], isA<int>());
      expect(data[HomeWidgetKeys.carbGoal], isA<double>());
      expect(data[HomeWidgetKeys.hasRecord], false);
      // Swift `FlameMood(rawValue:)` 가 읽는 이름.
      expect(data[HomeWidgetKeys.flameState], 'beforeRecord');
      expect(data[HomeWidgetKeys.flameLine], isA<String>());
    });
  });

  group('HomeWidgetService.actionFromUri', () {
    test('사진 링크는 사진 AI 기록을 연다', () {
      expect(
        HomeWidgetService.actionFromUri(Uri.parse('calcal://photo?homeWidget')),
        HomeWidgetAction.openPhoto,
      );
    });

    test('그 밖의 위젯 링크는 오늘 화면을 연다', () {
      expect(
        HomeWidgetService.actionFromUri(Uri.parse('calcal://today?homeWidget')),
        HomeWidgetAction.openToday,
      );
    });

    test('homeWidget 쿼리가 없거나 링크가 없으면 위젯 탭이 아니다', () {
      expect(
        HomeWidgetService.actionFromUri(Uri.parse('calcal://photo')),
        isNull,
      );
      expect(HomeWidgetService.actionFromUri(null), isNull);
    });
  });
}
