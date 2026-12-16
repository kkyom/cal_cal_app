import 'package:cal_cal_app/firestore_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('mealsNeedFullSync', () {
    final now = DateTime(2026, 12, 16, 9);

    test('이 기기에서 전체를 읽은 적이 없으면 전체를 읽는다', () {
      expect(mealsNeedFullSync(lastFullSyncAt: null, now: now), isTrue);
    });

    test('간격 안이면 캐시를 쓴다', () {
      final last = now.subtract(
        kMealsFullSyncInterval - const Duration(minutes: 1),
      );
      expect(mealsNeedFullSync(lastFullSyncAt: last, now: now), isFalse);
    });

    test('간격이 지나면 전체를 다시 읽는다', () {
      final last = now.subtract(kMealsFullSyncInterval);
      expect(mealsNeedFullSync(lastFullSyncAt: last, now: now), isTrue);
    });

    test('기기 시계가 앞으로 돌아갔으면 전체를 다시 읽는다', () {
      final last = now.add(const Duration(hours: 1));
      expect(mealsNeedFullSync(lastFullSyncAt: last, now: now), isTrue);
    });
  });

  group('mealsWatchFrom', () {
    Timestamp at(DateTime d) => Timestamp.fromDate(d);

    test('가장 늦은 저장 시각에서 여유만큼 앞부터 본다', () {
      final early = DateTime(2026, 12, 10, 8);
      final late = DateTime(2026, 12, 15, 21, 30);
      final from = mealsWatchFrom([
        {kMealUpdatedAtField: at(early)},
        {kMealUpdatedAtField: at(late)},
      ]);
      expect(from.toDate(), late.subtract(kMealsWatchMargin));
    });

    test('저장 시각이 없는 옛 기록과 아직 정해지지 않은 기록은 건너뛴다', () {
      final late = DateTime(2026, 12, 15, 21, 30);
      final from = mealsWatchFrom([
        {'entries': <Object>[]},
        {kMealUpdatedAtField: null},
        {kMealUpdatedAtField: at(late)},
      ]);
      expect(from.toDate(), late.subtract(kMealsWatchMargin));
    });

    test('저장 시각이 남은 기록이 없으면 처음부터 본다', () {
      final from = mealsWatchFrom([
        {'entries': <Object>[]},
      ]);
      expect(from.millisecondsSinceEpoch, 0);
      expect(mealsWatchFrom(const []).millisecondsSinceEpoch, 0);
    });
  });
}
