import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// 이 기기에 앱이 설치돼 한 번이라도 켜졌다는 표시. 앱을 지우면 같이 지워진다.
const String installMarkerKey = 'installMarkerSeen';

/// 앱을 지웠다 다시 깐 기기에서 되살아난 게스트를 버릴지 정한다.
///
/// iOS는 Firebase 로그인 정보를 키체인에 두어 앱을 지워도 남는다. 그래서 다시
/// 깔면 예전 게스트로 로그인된 채 열린다. 게스트 기록은 앱을 지우면 사라지는
/// 것으로 정했다(이용약관 제4조 3항 "전환하지 않은 채 앱을 삭제하면 그동안의
/// 기록에 다시 접근할 수 없습니다").
///
/// - [markerSeen]: 이 기기 표시가 있다 → 예전부터 이 설치본을 쓰던 중이다.
/// - [hasLocalUserDoc]: Firestore 로컬 캐시에 그 게스트의 사용자 문서가 있다.
///   표시는 이 버전부터 쓰므로 표시만 보면 예전 버전에서 업데이트한 게스트까지
///   새 설치로 잘못 본다. 업데이트는 앱 데이터(캐시)가 남고 다시 설치는
///   지워지므로 캐시로 둘을 가른다.
/// - 로그인 회원은 다시 설치해도 그대로 둔다(기록이 계정에 있어 잃을 게 없다).
@visibleForTesting
bool shouldDiscardRestoredGuest({
  required bool markerSeen,
  required bool isAnonymous,
  required bool hasLocalUserDoc,
}) => !markerSeen && isAnonymous && !hasLocalUserDoc;

/// 앱 시작 때(로그인 화면을 고르기 전) 한 번 부른다. 새 설치에서 되살아난
/// 게스트는 서버 기록까지 지우고 로그아웃해 웰컴 화면부터 시작하게 한다.
/// 이미 표시가 있는 기기(거의 모든 실행)는 기기 저장소를 한 번 읽고 끝난다.
Future<void> discardGuestRestoredAfterReinstall() async {
  final SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (e) {
    debugPrint('재설치 확인: 기기 저장소를 읽지 못해 건너뜀: $e');
    return;
  }
  if (prefs.getBool(installMarkerKey) ?? false) return;

  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null &&
        shouldDiscardRestoredGuest(
          markerSeen: false,
          isAnonymous: user.isAnonymous,
          hasLocalUserDoc: await _hasLocalUserDoc(user.uid),
        )) {
      debugPrint('재설치 확인: 되살아난 게스트(${user.uid})를 지움');
      await AuthService.discardRestoredGuest();
    }
  } catch (e) {
    debugPrint('재설치 확인 실패: $e');
  }
  // 표시는 판단이 끝난 뒤에 남긴다. 확인 도중 앱이 꺼지면 다음 실행에서 다시
  // 판단하는데, 그때도 캐시가 비어 있으면 같은 결론이다.
  try {
    await prefs.setBool(installMarkerKey, true);
  } catch (e) {
    debugPrint('재설치 확인: 표시를 남기지 못함: $e');
  }
}

/// 서버에 묻지 않고 로컬 캐시에서만 사용자 문서를 찾는다. 캐시에 없으면 throw 된다.
Future<bool> _hasLocalUserDoc(String uid) async {
  try {
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get(const GetOptions(source: Source.cache));
    return snap.exists;
  } catch (_) {
    return false;
  }
}
