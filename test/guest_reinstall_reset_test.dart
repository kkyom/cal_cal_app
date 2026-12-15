import 'package:cal_cal_app/guest_reinstall_reset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shouldDiscardRestoredGuest', () {
    test('다시 깐 기기에서 되살아난 게스트(표시·캐시 없음)는 버린다', () {
      expect(
        shouldDiscardRestoredGuest(
          markerSeen: false,
          isAnonymous: true,
          hasLocalUserDoc: false,
        ),
        isTrue,
      );
    });

    test('예전 버전에서 업데이트한 게스트(표시 없음, 캐시 있음)는 그대로 둔다', () {
      expect(
        shouldDiscardRestoredGuest(
          markerSeen: false,
          isAnonymous: true,
          hasLocalUserDoc: true,
        ),
        isFalse,
      );
    });

    test('표시가 있는 기기의 게스트는 캐시와 상관없이 그대로 둔다', () {
      for (final cached in [true, false]) {
        expect(
          shouldDiscardRestoredGuest(
            markerSeen: true,
            isAnonymous: true,
            hasLocalUserDoc: cached,
          ),
          isFalse,
        );
      }
    });

    test('로그인 회원은 다시 깔아도 그대로 둔다', () {
      expect(
        shouldDiscardRestoredGuest(
          markerSeen: false,
          isAnonymous: false,
          hasLocalUserDoc: false,
        ),
        isFalse,
      );
    });
  });
}
