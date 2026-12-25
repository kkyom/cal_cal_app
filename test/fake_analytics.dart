import 'package:cal_cal_app/analytics_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

/// 보낸 이벤트를 모으는 가짜 Analytics. [install]로 끼우면 테스트가 끝날 때 빠진다.
class FakeAnalytics extends Fake implements FirebaseAnalytics {
  FakeAnalytics._();

  static FakeAnalytics install() {
    final fake = FakeAnalytics._();
    AnalyticsService.debugAnalyticsOverride = fake;
    addTearDown(() => AnalyticsService.debugAnalyticsOverride = null);
    return fake;
  }

  /// 보낸 차례대로의 `[이름, 값]`. 레코드는 안쪽 맵을 같은 값으로 비교하지 못해
  /// 리스트로 둔다.
  final List<List<Object>> events = [];

  /// 이름이 [name]인 이벤트의 값들.
  List<Map<String, Object>> named(String name) => [
    for (final event in events)
      if (event.first == name) event.last as Map<String, Object>,
  ];

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {
    events.add([name, parameters ?? const <String, Object>{}]);
  }
}
