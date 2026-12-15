import 'package:cal_cal_app/pro_access.dart';
import 'package:flutter_test/flutter_test.dart';

/// 구독 여부 진입점과 디버그 빌드 전용 덮어쓰기.

void main() {
  test('디버그 덮어쓰기가 켜지면 구독한 것으로 본다(테스트는 디버그 빌드다)', () {
    addTearDown(() => debugProOverride.value = false);
    // 구독 문서가 비어 있으면 구독하지 않은 것이다.
    expect(isProUser(), isFalse);

    var notified = 0;
    void listener() => notified++;
    debugProOverride.addListener(listener);
    addTearDown(() => debugProOverride.removeListener(listener));

    debugProOverride.value = true;
    expect(isProUser(), isTrue);
    expect(notified, 1, reason: '기록 탭 빌더가 듣고 다시 그린다');

    debugProOverride.value = false;
    expect(isProUser(), isFalse);
  });
}
