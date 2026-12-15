import 'firestore_service.dart';

/// 닉네임 바꾸기: 화면에는 바로 보이고, 저장은 뒤에서 차례로 한다.
///
/// 서버 저장(`updateNickname`: 중복 확인 트랜잭션 + 인증 이름 갱신)은 따뜻한
/// 상태에서도 1~2초, 콜드 스타트면 몇 초가 걸린다. 사용자는 기다리지 않는다.
///
/// - [update] 를 부르면 [pending] 이 그 닉네임이 되고(화면이 바로 보인다), 저장은
///   앞 저장이 끝난 뒤에 시작한다. 그래서 저장 중에 다시 바꿔도 서버에 도착하는
///   순서가 요청 순서와 같아 마지막 요청이 최종값이 된다.
/// - 마지막 요청의 저장이 끝나면 [pending] 을 비운다. 성공이면 저장 함수가 이미
///   사용자 문서에 새 값을 넣었으므로 그대로이고, 실패면 화면이 저장된 값(원래
///   닉네임)으로 돌아가고 `onFailed` 를 부른다(토스트).
/// - 뒤에 요청이 더 있으면 앞 요청의 실패는 알리지 않는다. 화면은 이미 뒤 요청
///   값을 보이고 있고, 그 값이 곧 저장된다.
///
/// 보이는 값을 사용자 문서 캐시(`FirestoreService._userDoc`)에 먼저 넣지 않는
/// 것은, 실시간 리스너가 스냅샷마다 캐시를 통째로 바꾸므로 저장 도중 다른
/// 필드의 스냅샷이 오면 옛 닉네임으로 덮이기 때문이다.
class NicknameUpdater {
  NicknameUpdater({
    Future<void> Function(String nickname)? save,
    required this.onChanged,
  }) : _save = save ?? FirestoreService.updateNickname;

  final Future<void> Function(String nickname) _save;

  /// [pending] 이 바뀌었을 때(다시 그리기).
  final void Function() onChanged;

  String? _pending;
  int _latest = 0;
  Future<void> _tail = Future<void>.value();

  /// 저장을 기다리는 동안 화면에 보일 닉네임. 없으면 저장된 값을 보인다.
  String? get pending => _pending;

  /// [nickname] 으로 바꾼다. 돌려주는 Future 는 이 요청의 저장이 끝나면(성패와
  /// 상관없이) 끝난다. 실패는 던지지 않고 [onFailed] 로 알린다(이 요청이 마지막
  /// 요청일 때만).
  Future<void> update(
    String nickname, {
    void Function(Object error)? onFailed,
  }) {
    final id = ++_latest;
    _pending = nickname;
    onChanged();
    final run = _tail.then((_) async {
      Object? error;
      try {
        await _save(nickname);
      } catch (e) {
        error = e;
      }
      if (id != _latest) return;
      _pending = null;
      onChanged();
      if (error != null) onFailed?.call(error);
    });
    _tail = run;
    return run;
  }
}

/// 뒤에서 한 닉네임 저장이 실패했을 때의 토스트 문구.
String nicknameSaveFailedMessage(Object error) =>
    error is NicknameTakenException
    ? '이미 사용 중인 닉네임이에요. 다른 닉네임으로 바꿔주세요'
    : '닉네임을 바꾸지 못했어요. 잠시 후 다시 시도해주세요';
