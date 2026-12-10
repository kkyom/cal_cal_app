import 'package:cal_cal_app/analytics_service.dart';
import 'package:cal_cal_app/models.dart';
import 'package:flutter_test/flutter_test.dart';

FoodRecord _food(String name) =>
    FoodRecord(name: name, carb: 10, protein: 5, fat: 2);

void main() {
  group('countAddedByMethod', () {
    test('원래 있던 음식은 세지 않고, 새로 추가한 음식만 경로별로 센다', () {
      final existing = _food('밥');
      final searched = _food('닭가슴살');
      final manual = _food('직접 입력');
      final scanned1 = _food('단백질바');
      final scanned2 = _food('두유');
      final methods = Map<FoodRecord, String>.identity()
        ..[searched] = AnalyticsService.logMethodSearch
        ..[manual] = AnalyticsService.logMethodManual
        ..[scanned1] = AnalyticsService.logMethodLabelScan
        ..[scanned2] = AnalyticsService.logMethodLabelScan;

      final counts = countAddedByMethod(
        [existing, searched, manual, scanned1, scanned2],
        methods,
      );

      expect(counts, {
        AnalyticsService.logMethodSearch: 1,
        AnalyticsService.logMethodManual: 1,
        AnalyticsService.logMethodLabelScan: 2,
      });
    });

    test('추가했다가 지운 음식은 최종 목록에 없으니 세지 않는다', () {
      final kept = _food('사과');
      final removed = _food('바나나');
      final methods = Map<FoodRecord, String>.identity()
        ..[kept] = AnalyticsService.logMethodMyDiet
        ..[removed] = AnalyticsService.logMethodMyDiet;

      expect(countAddedByMethod([kept], methods), {
        AnalyticsService.logMethodMyDiet: 1,
      });
    });

    test('내용이 같은 음식을 두 번 추가하면 따로 센다(identity 기준)', () {
      final first = _food('계란');
      final second = _food('계란');
      final methods = Map<FoodRecord, String>.identity()
        ..[first] = AnalyticsService.logMethodSearch
        ..[second] = AnalyticsService.logMethodSearch;

      expect(countAddedByMethod([first, second], methods), {
        AnalyticsService.logMethodSearch: 2,
      });
    });

    test('추가한 음식이 없으면 빈 결과(이벤트를 보내지 않음)', () {
      expect(
        countAddedByMethod([_food('밥')], Map<FoodRecord, String>.identity()),
        isEmpty,
      );
    });
  });
}
