import 'dart:async';

import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:flutter_test/flutter_test.dart';

/// 남은 사진 인식 횟수: 구독 여부는 횟수 문서의 tier가 아니라 구독 문서로 정한다.

void main() {
  group('NutritionScanQuotaStatus.fromDoc', () {
    test('구독 중이면 오늘 다 썼어도 무제한', () {
      final status = NutritionScanQuotaStatus.fromDoc({
        'scanDate': todayInSeoul(),
        'scanCount': kFreeDailyScanLimit,
      }, isSubscribed: true);
      expect(status.isSubscribed, isTrue);
      expect(status.isExhausted, isFalse);
      expect(scanQuotaLabel(status), '사진 인식 무제한 이용 중');
    });

    test('예전 문서의 tier가 subscribed여도 구독 문서가 아니면 무료 횟수로 센다', () {
      final status = NutritionScanQuotaStatus.fromDoc({
        'tier': 'subscribed',
        'scanDate': todayInSeoul(),
        'scanCount': kFreeDailyScanLimit,
      }, isSubscribed: false);
      expect(status.isSubscribed, isFalse);
      expect(status.isExhausted, isTrue);
    });

    test('문서가 없으면 무료 횟수가 모두 남아 있다', () {
      final status = NutritionScanQuotaStatus.fromDoc(
        null,
        isSubscribed: false,
      );
      expect(status.remaining, kFreeDailyScanLimit);
      expect(
        scanQuotaLabel(status),
        '오늘 남은 무료 인식 $kFreeDailyScanLimit/$kFreeDailyScanLimit회',
      );
    });

    test('다른 날짜의 횟수는 세지 않는다', () {
      final status = NutritionScanQuotaStatus.fromDoc({
        'scanDate': '2000-01-01',
        'scanCount': kFreeDailyScanLimit,
      }, isSubscribed: false);
      expect(status.remaining, kFreeDailyScanLimit);
    });
  });

  group('quotaStatusWithSubscription', () {
    late StreamController<Map<String, dynamic>?> quotaDocs;
    late StreamController<void> changes;
    var subscribed = false;

    setUp(() {
      quotaDocs = StreamController<Map<String, dynamic>?>();
      changes = StreamController<void>.broadcast();
      subscribed = false;
    });

    tearDown(() async {
      await quotaDocs.close();
      await changes.close();
    });

    test('화면을 연 채 구독하면 횟수 문서가 그대로여도 무제한으로 바뀐다', () async {
      final seen = <NutritionScanQuotaStatus>[];
      final sub = quotaStatusWithSubscription(
        quotaDocs.stream,
        changes.stream,
        () => subscribed,
      ).listen(seen.add);
      addTearDown(sub.cancel);

      quotaDocs.add({'scanDate': todayInSeoul(), 'scanCount': 5});
      await pumpEventQueue();
      expect(seen.single.isExhausted, isTrue);

      subscribed = true;
      changes.add(null);
      await pumpEventQueue();
      expect(seen.last.isSubscribed, isTrue);
      expect(seen.last.isExhausted, isFalse);
    });

    test('횟수 문서를 받기 전에는 알리지 않고, 같은 값은 거듭 알리지 않는다', () async {
      final seen = <NutritionScanQuotaStatus>[];
      final sub = quotaStatusWithSubscription(
        quotaDocs.stream,
        changes.stream,
        () => subscribed,
      ).listen(seen.add);
      addTearDown(sub.cancel);

      changes.add(null);
      await pumpEventQueue();
      expect(seen, isEmpty);

      quotaDocs.add({'scanDate': todayInSeoul(), 'scanCount': 2});
      changes.add(null); // 식사 기록이 바뀌어도 같은 이벤트가 온다.
      changes.add(null);
      await pumpEventQueue();
      expect(seen, [
        const NutritionScanQuotaStatus(
          isSubscribed: false,
          remaining: kFreeDailyScanLimit - 2,
        ),
      ]);
    });

    test('횟수 문서 오류는 그대로 넘긴다', () async {
      final errors = <Object>[];
      final sub = quotaStatusWithSubscription(
        quotaDocs.stream,
        changes.stream,
        () => subscribed,
      ).listen((_) {}, onError: errors.add);
      addTearDown(sub.cancel);

      quotaDocs.addError(StateError('permission-denied'));
      await pumpEventQueue();
      expect(errors.single, isA<StateError>());
    });
  });
}
