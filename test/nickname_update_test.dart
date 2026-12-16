import 'dart:async';

import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/nickname_update.dart';
import 'package:flutter_test/flutter_test.dart';

/// 설정 계정 카드의 닉네임: 바로 보이고, 저장은 뒤에서 차례로 한다.
/// 저장 함수는 가짜로 바꿔 넣는다. [stored] 는 서버(사용자 문서)에 저장된 값,
/// [shown] 은 계정 카드에 보이는 값(설정 화면과 같이 `pending ?? 저장된 값`).
class _Fake {
  _Fake() {
    updater = NicknameUpdater(save: _save, onChanged: () => redraws++);
  }

  late final NicknameUpdater updater;
  String stored = '불꽃';
  int redraws = 0;
  final calls = <String>[];
  final pending = <Completer<void>>[];
  final failures = <Object>[];

  String get shown => updater.pending ?? stored;

  Future<void> _save(String nickname) async {
    calls.add(nickname);
    final done = Completer<void>();
    pending.add(done);
    await done.future;
    stored = nickname;
  }

  Future<void> update(String nickname) =>
      updater.update(nickname, onFailed: failures.add);
}

void main() {
  test('바꾸는 즉시 새 닉네임이 보이고, 저장이 끝나도 그대로다', () async {
    final f = _Fake();
    final done = f.update('새 불꽃');
    expect(f.shown, '새 불꽃');
    expect(f.redraws, 1);
    await pumpEventQueue();
    expect(f.calls, ['새 불꽃']);

    f.pending.single.complete();
    await done;
    expect(f.updater.pending, isNull);
    expect(f.shown, '새 불꽃');
    expect(f.failures, isEmpty);
  });

  for (final (error, message) in [
    (const NicknameTakenException(), '이미 사용 중인 닉네임이에요. 다른 닉네임으로 바꿔주세요'),
    (Exception('오프라인'), '닉네임을 바꾸지 못했어요. 잠시 후 다시 시도해주세요'),
  ]) {
    test('저장 실패(${error.runtimeType}): 원래 닉네임으로 돌아가고 알린다', () async {
      final f = _Fake();
      final done = f.update('새 불꽃');
      await pumpEventQueue();
      expect(f.shown, '새 불꽃');

      f.pending.single.completeError(error);
      await done;
      expect(f.shown, '불꽃');
      expect(f.failures, [error]);
      expect(nicknameSaveFailedMessage(f.failures.single), message);
    });
  }

  test('저장 중에 다시 바꾸면 앞 저장이 끝난 뒤에 저장하고, 마지막 값이 남는다', () async {
    final f = _Fake();
    final first = f.update('둘째');
    final second = f.update('셋째');
    expect(f.shown, '셋째');
    await pumpEventQueue();
    // 뒤 저장은 앞 저장이 끝날 때까지 시작하지 않는다.
    expect(f.calls, ['둘째']);

    f.pending[0].complete();
    await first;
    // 앞 저장이 끝나도 화면은 뒤 요청 값 그대로다.
    expect(f.shown, '셋째');
    await pumpEventQueue();
    expect(f.calls, ['둘째', '셋째']);

    f.pending[1].complete();
    await second;
    expect(f.stored, '셋째');
    expect(f.shown, '셋째');
    expect(f.failures, isEmpty);
  });

  test('앞 저장이 실패해도 뒤 요청이 있으면 알리지 않고 뒤 값을 저장한다', () async {
    final f = _Fake();
    final first = f.update('둘째');
    final second = f.update('셋째');
    await pumpEventQueue();
    f.pending[0].completeError(const NicknameTakenException());
    await first;
    expect(f.shown, '셋째');
    expect(f.failures, isEmpty);

    await pumpEventQueue();
    f.pending[1].complete();
    await second;
    expect(f.shown, '셋째');
    expect(f.failures, isEmpty);
  });

  test('마지막 저장이 실패하면 앞에서 저장된 값으로 돌아간다', () async {
    final f = _Fake();
    final first = f.update('둘째');
    final second = f.update('셋째');
    await pumpEventQueue();
    f.pending[0].complete();
    await first;
    await pumpEventQueue();
    f.pending[1].completeError(Exception('오프라인'));
    await second;
    expect(f.shown, '둘째');
    expect(f.failures, hasLength(1));
  });
}
