import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' hide User;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'analytics_service.dart';
import 'firestore_service.dart';
import 'push_notification_service.dart';
import 'subscription_service.dart';

/// 게스트(익명) 계정을 소셜 계정에 연결하려 했으나, 이미 그 소셜 계정으로
/// 가입한 이력이 있어 연결할 수 없을 때 던져진다. [credential]로 기존 계정에
/// 로그인할 수 있다([AuthService.signInWithExistingCredential]). 그 계정이 비어
/// 있을 때만 게스트 기록이 옮겨지고, 기록이 있으면 기존 기록을 쓴다.
class GuestUpgradeConflictException implements Exception {
  final AuthCredential credential;

  GuestUpgradeConflictException(this.credential);
}

/// Google / Apple / Kakao 로그인을 Firebase Auth 세션으로 통합하는 서비스.
///
/// * Google, Apple은 Firebase Auth가 기본 지원하는 제공업체를 그대로 사용한다.
/// * Kakao는 Firebase Auth 기본 제공업체가 아니므로, Kakao 액세스 토큰을
///   Cloud Functions(`kakaoSignIn`)로 보내 서버에서 검증 후 발급받은
///   Firebase 커스텀 토큰으로 로그인한다.
class AuthService {
  AuthService._();

  /// Google Cloud Console에서 발급받은 "웹 클라이언트 ID"(OAuth 2.0 클라이언트 ID,
  /// 유형: 웹 애플리케이션). Firebase 콘솔에서 Google 로그인을 켜면 자동 생성되는
  /// 웹 클라이언트 ID를 그대로 넣으면 된다. (Android/iOS 네이티브 클라이언트 ID가 아님)
  static const String _googleServerClientId = '187584528817-4ldaevp02a8lbbkogct7rtabnpq9rat2.apps.googleusercontent.com';

  static bool _googleInitialized = false;

  static FirebaseAuth get _auth => FirebaseAuth.instance;

  /// 로그인 상태 변경 스트림. `AuthGate`에서 이 스트림을 구독해 화면을 전환한다.
  static Stream<User?> get authStateChanges => _auth.authStateChanges();

  static User? get currentUser => _auth.currentUser;

  /// 테스트에서 [isGuest]가 답할 값. null 이면 실제 로그인 상태를 읽는다.
  @visibleForTesting
  static bool? debugIsGuest;

  /// 현재 세션이 게스트(익명 로그인)인지 여부.
  static bool get isGuest {
    final debug = debugIsGuest;
    if (debug != null) return debug;
    // Firebase 를 띄우기 전(위젯 테스트)에는 로그인한 사람이 없다.
    if (Firebase.apps.isEmpty) return false;
    return _auth.currentUser?.isAnonymous ?? false;
  }

  static bool _signedInFromSheet = false;

  /// 웰컴 로그인 시트에서 로그인을 시작했다. 로그인 뒤 첫 홈이 불꽃이 안내를
  /// 다시 띄우는 데 쓴다(앱을 그냥 켠 것·게스트의 계정 연결과 구분한다).
  /// 앱을 다시 켜면 사라지도록 메모리에만 둔다.
  static void markSheetSignIn() => _signedInFromSheet = true;

  /// 로그인이 실패하거나 취소됐다.
  static void clearSheetSignIn() => _signedInFromSheet = false;

  /// [markSheetSignIn] 뒤 처음 한 번만 true. 꺼내면서 지운다.
  static bool takeSheetSignIn() {
    final value = _signedInFromSheet;
    _signedInFromSheet = false;
    return value;
  }

  /// 게스트(익명) 로그인. 로그인 없이 앱을 바로 체험할 수 있게 한다.
  /// 이후 [linkGuestWithGoogle]/[linkGuestWithApple]로 소셜 계정에 연결하면
  /// 그동안 쌓은 기록을 그대로 유지한 채 로그인 상태로 전환된다.
  static Future<UserCredential> signInAsGuest() async {
    debugPrint('게스트: 익명 로그인 시작');
    final result = await _auth.signInAnonymously();
    _logLogin(result, 'guest');
    return result;
  }

  /// 로그인 성공을 Analytics 에 남긴다(전송 결과를 기다리지 않는다).
  static void _logLogin(UserCredential result, String method) {
    unawaited(
      AnalyticsService.logLogin(method: method, isNewUser: _isNewUser(result)),
    );
  }

  /// 이번 로그인이 계정 생성인지 판단한다.
  ///
  /// Kakao 는 서버(`kakaoSignIn`)가 Auth 사용자를 먼저 만든 뒤 커스텀 토큰으로
  /// 로그인하므로 `additionalUserInfo.isNewUser` 가 항상 false 다. 그래서 계정
  /// 생성 시각과 이번 로그인 시각이 거의 같으면 신규로 본다.
  static bool _isNewUser(UserCredential result) {
    if (result.additionalUserInfo?.isNewUser ?? false) return true;
    final meta = result.user?.metadata;
    final created = meta?.creationTime;
    final signedIn = meta?.lastSignInTime;
    if (created == null || signedIn == null) return false;
    return signedIn.difference(created).abs() < const Duration(minutes: 2);
  }

  /// Auth credential 의 제공업체 ID를 Analytics 용 로그인 수단 이름으로 바꾼다.
  static String _methodOf(AuthCredential credential) =>
      switch (credential.providerId) {
        'google.com' => 'google',
        'apple.com' => 'apple',
        final other => other,
      };

  static Future<void> _ensureGoogleInitialized() async {
    if (_googleInitialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _googleServerClientId,
    );
    _googleInitialized = true;
  }

  /// 사용자가 로그인 UI를 닫았거나 취소한 경우인지 판별한다.
  static bool isCanceled(Object error) {
    if (error is GoogleSignInException) {
      return error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted;
    }
    if (error is SignInWithAppleAuthorizationException) {
      return error.code == AuthorizationErrorCode.canceled;
    }
    if (error is KakaoClientException) {
      return error.reason == ClientErrorCause.cancelled;
    }
    return false;
  }

  /// Google 로그인 UI를 띄우고 Firebase 자격 증명을 만든다.
  static Future<AuthCredential> _obtainGoogleCredential() async {
    debugPrint('구글: 로그인 시작');
    await _ensureGoogleInitialized();
    final googleUser = await GoogleSignIn.instance.authenticate();
    debugPrint('구글: 계정 선택 완료 (${googleUser.email})');
    final idToken = googleUser.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google 로그인에서 ID 토큰을 받지 못했습니다.');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  /// Google 로그인.
  ///
  /// [onProviderDone]은 Google 창에서 계정을 고르고 돌아온 직후, Firebase 로그인을
  /// 시작하기 전에 부른다(로그인 시트가 이때부터 로딩 화면을 보인다). Apple·
  /// Kakao 도 같다.
  static Future<UserCredential> signInWithGoogle({
    VoidCallback? onProviderDone,
  }) async {
    final credential = await _obtainGoogleCredential();
    onProviderDone?.call();
    debugPrint('구글: Firebase credential 로그인');
    final result = await _auth.signInWithCredential(credential);
    debugPrint('구글: 로그인 성공 (uid: ${result.user?.uid})');
    _logLogin(result, 'google');
    return result;
  }

  /// 게스트 계정을 Google 계정에 연결한다(uid 유지 → 기록 보존).
  /// 이미 그 Google 계정으로 가입한 이력이 있으면
  /// [GuestUpgradeConflictException]을 던진다.
  ///
  /// [onProviderDone]은 [signInWithGoogle]과 같다: Google 창에서 돌아온 직후,
  /// 연결을 시작하기 전에 부른다(게스트 전환이 이때부터 로딩 화면을 보인다).
  static Future<UserCredential> linkGuestWithGoogle({
    VoidCallback? onProviderDone,
  }) async {
    final credential = await _obtainGoogleCredential();
    onProviderDone?.call();
    debugPrint('구글: 게스트 계정 연결');
    final result = await _linkCurrentUser(credential);
    unawaited(AnalyticsService.logGuestLinked(method: 'google'));
    return result;
  }

  /// 현재(게스트) 사용자에 [credential]을 연결한다. 세션이 없으면 그냥 로그인한다.
  static Future<UserCredential> _linkCurrentUser(
    AuthCredential credential,
  ) async {
    final user = _auth.currentUser;
    if (user == null) return _auth.signInWithCredential(credential);
    try {
      final result = await user.linkWithCredential(credential);
      debugPrint('게스트 연결 성공 (uid 유지: ${result.user?.uid})');
      return result;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use' ||
          e.code == 'email-already-in-use') {
        debugPrint('게스트 연결 충돌: ${e.code}');
        throw GuestUpgradeConflictException(e.credential ?? credential);
      }
      rethrow;
    }
  }

  /// 게스트 연결 충돌 시, 기존 계정으로 로그인한다. 그 계정이 비어 있으면
  /// 게스트 기록을 옮기고, 이미 기록이 있으면 기존 기록을 그대로 쓴다.
  static Future<UserCredential> signInWithExistingCredential(
    AuthCredential credential,
  ) async {
    final result = await _switchAccountCarryingGuestData(
      () => _auth.signInWithCredential(credential),
    );
    _logLogin(result, _methodOf(credential));
    return result;
  }

  /// uid 가 바뀌는 로그인([signIn])을 하면서 게스트 기록을 들고 간다.
  ///
  /// 로그인 전에 기록을 메모리 스냅샷으로 떠서 걸어 두면, 새 uid 로
  /// `FirestoreService.init` 이 돌 때 그 계정이 비어 있는 경우에 한해 써 넣는다.
  /// 로그인이 실패하면 걸어 둔 스냅샷과 리마인더 설정을 되돌린다.
  static Future<UserCredential> _switchAccountCarryingGuestData(
    Future<UserCredential> Function() signIn,
  ) async {
    if (!isGuest) return signIn();

    final snapshot = FirestoreService.exportForMigration();
    final reminderWasOn = FirestoreService.loadDailyReminderEnabled();
    await FirestoreService.detachDeviceForMigration();
    FirestoreService.setPendingImport(snapshot);
    try {
      return await signIn();
    } catch (_) {
      FirestoreService.setPendingImport(null);
      if (reminderWasOn) {
        FirestoreService.saveDailyReminderEnabled(true);
        // 로그인 처리 중이라 권한 창은 띄우지 않는다. 이미 허용된 기기만 다시 등록한다.
        unawaited(PushNotificationService.registerIfPermitted());
      }
      rethrow;
    }
  }

  /// Apple 로그인 (iOS 필수 — 다른 소셜 로그인을 제공하면 애플 심사 정책상 필수)
  static Future<UserCredential> signInWithApple({
    VoidCallback? onProviderDone,
  }) async {
    final appleCredential = await _getAppleIDCredential();
    onProviderDone?.call();
    final oauthCredential = _appleOAuthCredential(appleCredential);
    final result = await _auth.signInWithCredential(oauthCredential);
    await _finishAppleAuth(result, appleCredential);
    _logLogin(result, 'apple');
    return result;
  }

  /// 게스트 계정을 Apple 계정에 연결한다(uid 유지 → 기록 보존).
  /// 이미 그 Apple 계정으로 가입한 이력이 있으면
  /// [GuestUpgradeConflictException]을 던진다.
  ///
  /// [onProviderDone]은 Apple 창에서 돌아온 직후 부른다([linkGuestWithGoogle]).
  static Future<UserCredential> linkGuestWithApple({
    VoidCallback? onProviderDone,
  }) async {
    final appleCredential = await _getAppleIDCredential();
    onProviderDone?.call();
    final oauthCredential = _appleOAuthCredential(appleCredential);
    debugPrint('애플: 게스트 계정 연결');
    final result = await _linkCurrentUser(oauthCredential);
    await _finishAppleAuth(result, appleCredential);
    unawaited(AnalyticsService.logGuestLinked(method: 'apple'));
    return result;
  }

  static Future<AuthorizationCredentialAppleID> _getAppleIDCredential() =>
      SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

  static OAuthCredential _appleOAuthCredential(
    AuthorizationCredentialAppleID appleCredential,
  ) => OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        accessToken: appleCredential.authorizationCode,
      );

  /// Apple 로그인/연결 성공 후 공통 마무리:
  /// 이름 시딩(최초 인증 시에만 내려옴) + 탈퇴용 refresh token 등록.
  static Future<void> _finishAppleAuth(
    UserCredential result,
    AuthorizationCredentialAppleID appleCredential,
  ) async {
    // Apple은 최초 인증 시에만 이름을 내려준다(재로그인부터는 안 옴).
    // 여기서 놓치면 다시는 못 받으므로 Auth 프로필과 Firestore 닉네임에 바로 채워둔다.
    final fullName =
        '${appleCredential.familyName?.trim() ?? ''}${appleCredential.givenName?.trim() ?? ''}'
            .trim();
    final user = result.user;
    if (fullName.isNotEmpty && user != null) {
      if ((user.displayName ?? '').trim().isEmpty) {
        await user.updateDisplayName(fullName);
      }
      await FirestoreService.seedNicknameIfMissing(user.uid, fullName);
    }

    // 탈퇴 시 Apple 토큰을 revoke할 수 있도록 refresh_token을 서버에 등록해둔다.
    // (Apple 심사 정책상 필수. 실패해도 로그인 자체는 막지 않는다.)
    await _registerAppleRefreshToken(appleCredential.authorizationCode);
  }

  static Future<void> _registerAppleRefreshToken(
    String authorizationCode,
  ) async {
    try {
      final callable = FirebaseFunctions.instanceFor(
        region: 'asia-northeast3',
      ).httpsCallable('registerAppleRefreshToken');
      await callable.call({'authorizationCode': authorizationCode});
    } catch (e) {
      debugPrint('Apple refresh token 등록 실패: $e');
    }
  }

  /// Kakao 로그인.
  ///
  /// 카카오는 커스텀 토큰 방식이라 게스트 계정에 `linkWithCredential` 로 연결할
  /// 수 없고 uid 가 바뀐다. 게스트 상태에서 부르면 기록을 들고 넘어간다
  /// ([_switchAccountCarryingGuestData]).
  static Future<UserCredential> signInWithKakao({
    VoidCallback? onProviderDone,
  }) async {
    final wasGuest = isGuest;
    OAuthToken token;
    try {
      debugPrint('카카오: 카카오톡 로그인 시작');
      token = await UserApi.instance.loginWithKakaoTalk();
      debugPrint('카카오: 카카오톡 로그인 성공');
    } catch (error) {
      // 사용자가 취소한 경우 계정 로그인으로 넘기지 않는다.
      if (isCanceled(error)) {
        debugPrint('카카오: 사용자가 취소함');
        rethrow;
      }
      debugPrint('카카오톡 앱 로그인 실패, 카카오계정 로그인으로 대체: $error');
      token = await UserApi.instance.loginWithKakaoAccount();
      debugPrint('카카오: 카카오계정 로그인 성공');
    }

    onProviderDone?.call();
    debugPrint('카카오: Cloud Function kakaoSignIn 호출');
    final callable = FirebaseFunctions.instanceFor(
      region: 'asia-northeast3',
    ).httpsCallable('kakaoSignIn');
    final result = await callable.call({'accessToken': token.accessToken});
    final customToken = result.data['customToken'] as String?;
    if (customToken == null) {
      throw StateError('카카오 로그인 커스텀 토큰 발급에 실패했습니다.');
    }
    debugPrint('카카오: Firebase 커스텀 토큰 로그인');
    final credential = await _switchAccountCarryingGuestData(
      () => _auth.signInWithCustomToken(customToken),
    );
    _logLogin(credential, 'kakao');
    if (wasGuest) unawaited(AnalyticsService.logGuestLinked(method: 'kakao'));
    return credential;
  }

  // 로그아웃
  static Future<void> signOut() async {
    final uid = _auth.currentUser?.uid;
    final providerIds =
        _auth.currentUser?.providerData.map((p) => p.providerId).toList() ??
        const [];
    debugPrint('로그아웃 시작 (uid: ${uid ?? '없음'}, providers: $providerIds)');
    // 아직 이 계정으로 쓸 수 있을 때 리마인더 받는 기기에서 뺀다.
    await PushNotificationService.detachForSignOut();
    // Auth가 끊기기 전에 Firestore 리스너를 먼저 해제한다.
    // (안 그러면 snapshots가 permission-denied를 낸다.)
    SubscriptionService.instance.stop();
    await FirestoreService.dispose();
    await _auth.signOut();
    unawaited(AnalyticsService.setUser(null));
    await _clearProviderSessions(providerIds);
    debugPrint('로그아웃 완료');
  }

  /// 회원 탈퇴. Cloud Function이 Firestore 데이터 + Auth 사용자를 삭제한다.
  /// 이후 로컬 리스너·소셜 세션을 정리한다.
  static Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('로그인된 사용자가 없습니다.');
    }
    final uid = user.uid;
    final providerIds =
        user.providerData.map((p) => p.providerId).toList(growable: false);
    final isKakao = uid.startsWith('kakao:');
    debugPrint('회원 탈퇴 시작 (uid: $uid, providers: $providerIds)');

    // Auth/문서가 사라지기 전에 리스너를 끊는다.
    SubscriptionService.instance.stop();
    await FirestoreService.dispose();

    final callable = FirebaseFunctions.instanceFor(
      region: 'asia-northeast3',
    ).httpsCallable('deleteAccount');
    await callable.call();
    unawaited(AnalyticsService.logAccountDeleted());

    // Admin이 Auth 유저를 지운 뒤 로컬 세션·소셜 연결을 정리한다.
    try {
      await _auth.signOut();
    } catch (_) {
      // 이미 삭제된 계정이면 signOut이 실패할 수 있음
    }
    await _clearProviderSessions(providerIds, unlinkKakao: isKakao);
    debugPrint('회원 탈퇴 완료');
  }

  /// 앱을 다시 설치해 키체인에서 되살아난 게스트를 지운다(`guest_reinstall_reset.dart`).
  /// 서버 기록은 기록 삭제와 같은 `deleteAccount` 함수로 지운다. 다시 설치한 첫
  /// 실행은 App Attest 첫 증명과 함수 콜드 스타트가 겹쳐 몇 초 걸릴 수 있어
  /// [timeout]을 넉넉히 둔다. 시간을 넘기면 Dart 쪽 기다림만 끊기고 요청은
  /// 계속 가는데, 곧바로 로그아웃하면 요청이 인증 없이 거절될 수 있다. 그래도
  /// 앱 시작을 무한정 붙잡을 수는 없어 로그아웃한다. 실패해(오프라인 등) 남은
  /// 서버 기록은 미사용 게스트 파기(마지막 이용일부터 90일) 대상이다.
  static Future<void> discardRestoredGuest({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      await FirebaseFunctions.instanceFor(
        region: 'asia-northeast3',
      ).httpsCallable('deleteAccount').call().timeout(timeout);
    } catch (e) {
      debugPrint('되살아난 게스트 서버 기록 삭제 실패(로그아웃만 함): $e');
    }
    try {
      await _auth.signOut();
    } catch (_) {
      // 서버에서 이미 지워진 계정이면 signOut 이 실패할 수 있다.
    }
  }

  static Future<void> _clearProviderSessions(
    List<String> providerIds, {
    bool unlinkKakao = false,
  }) async {
    if (providerIds.contains('google.com')) {
      try {
        await _ensureGoogleInitialized();
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Google 세션 해제 실패는 무시
      }
    }
    try {
      if (unlinkKakao) {
        await UserApi.instance.unlink();
      } else {
        await UserApi.instance.logout();
      }
    } catch (_) {
      // 카카오 미사용·세션 없음은 무시
    }
  }
}
