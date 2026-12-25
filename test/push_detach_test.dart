import 'dart:async';

import 'package:cal_cal_app/push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 로그아웃할 때 이 기기를 옛 계정에서 떼는 순서와 실패 처리.
void main() {
  test('계정에서 토큰을 빼고 토큰도 버린다', () async {
    final calls = <String>[];
    await detachPushDevice(
      readToken: () async => 't',
      removeFromAccount: (token) async => calls.add('빼기 $token'),
      deleteToken: () async => calls.add('버리기'),
    );
    expect(calls, ['빼기 t', '버리기']);
  });

  test('토큰을 못 읽거나 빼기가 실패해도 토큰은 버린다', () async {
    var deleted = 0;
    await detachPushDevice(
      readToken: () async => throw StateError('APNs 없음'),
      removeFromAccount: (_) async => fail('토큰이 없으면 부르지 않는다'),
      deleteToken: () async => deleted++,
    );
    await detachPushDevice(
      readToken: () async => 't',
      removeFromAccount: (_) async => throw StateError('권한 없음'),
      deleteToken: () async => deleted++,
    );
    expect(deleted, 2);
  });

  testWidgets('오프라인으로 끝나지 않아도 로그아웃을 붙잡지 않는다', (tester) async {
    var done = false;
    unawaited(
      detachPushDevice(
        readToken: () async => 't',
        removeFromAccount: (_) => Completer<void>().future,
        deleteToken: () => Completer<void>().future,
      ).then((_) => done = true),
    );
    await tester.pump(const Duration(milliseconds: 1900));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, isTrue);
  });
}
