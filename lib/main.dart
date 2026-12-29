import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
// import 'package:google_mobile_ads/google_mobile_ads.dart'; // 광고 비활성화
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' hide User;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'analytics_service.dart';
import 'auth_service.dart';
import 'connectivity_gate.dart';
import 'firebase_options.dart';
import 'firestore_service.dart';
import 'font_licenses.dart';
import 'force_update_gate.dart';
import 'guest_reinstall_reset.dart';
import 'home_tab.dart';
import 'home_widget_service.dart';
import 'keyboard_dismiss.dart';
import 'main_tab_shell.dart';
import 'notification_permission.dart';
import 'notification_service.dart';
import 'push_notification_service.dart';
import 'subscription_service.dart';
import 'theme/theme.dart';
import 'welcome_screen.dart';
import 'widgets/widgets.dart';

/// Kakao Developers 콘솔에서 발급받은 Native App Key
const String _kakaoNativeAppKey = '17063e7f664a6383c35a1430254f91e2';

void main() async {
  // 쓰지 않는 굵기의 Lucide 글꼴까지 통째로 묶이지 않게 한다(패키지 안내).
  // 실행 중에는 아무 일도 하지 않는다.
  LucideIcons.forceCompileTimeTreeShaking();
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // 디버그 빌드는 debug provider(콘솔에 디버그 토큰 등록 필요)를 쓰고,
  // 릴리즈 빌드는 기기 증명(Play Integrity / App Attest)을 쓴다.
  // App Attest는 Runner.entitlements의 환경이 production이어야 한다. 빠지면
  // 개발 서명 빌드가 development 증명을 보내 Firebase가 403으로 거절한다.
  await FirebaseAppCheck.instance.activate(
    providerAndroid: kDebugMode
        ? AndroidDebugProvider()
        : AndroidPlayIntegrityProvider(),
    providerApple:
        kDebugMode ? AppleDebugProvider() : AppleAppAttestProvider(),
  );
  // 앱을 지웠다 다시 깐 기기에서 되살아난 게스트를 웰컴 화면 전에 버린다.
  // 서버 함수 호출에 App Check 토큰이 함께 가도록 App Check 를 켠 뒤에 부른다.
  await discardGuestRestoredAfterReinstall();
  KakaoSdk.init(nativeAppKey: _kakaoNativeAppKey);
  // await MobileAds.instance.initialize(); // 광고 비활성화
  await NotificationService.init();
  await PushNotificationService.init();
  await HomeWidgetService.init();
  registerFontLicenses();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// 상태바 글자(시계·배터리)의 앱 기본값: 밝은 화면에 맞는 어두운 글자.
  ///
  /// Flutter는 상태바 자리에 걸린 스타일이 하나도 없으면 상태바를 건드리지 않아,
  /// 마지막에 걸린 값이 남는다. 탭 화면들은 `AppBar`가 없어 스스로 걸지 않으므로,
  /// 밝은 글자를 거는 화면(구독 화면)을 닫은 뒤에도 흰 글자가 남았다. 앱 전체에
  /// 기본값을 걸어 두면 닫는 순간 이 값으로 돌아온다. 스스로 거는 화면(`AppBar`,
  /// 구독 화면)은 안쪽 값이 먼저다.
  ///
  /// 상태바 값만 둔다. 아래 시스템 바(Android) 색은 정하지 않는다.
  static const SystemUiOverlayStyle defaultSystemUiStyle = SystemUiOverlayStyle(
    statusBarBrightness: Brightness.light, // iOS: 밝은 바탕 → 어두운 글자
    statusBarIconBrightness: Brightness.dark, // Android
  );

  /// 모든 화면(대화창·시트·토스트 포함)을 감싸는 [MaterialApp.builder].
  /// 글자 배율은 1.25배까지만 따르고([TextScaleCap]), 입력칸 밖을 누르면
  /// 키보드를 내린다([KeyboardDismissWrapper]). 상태바 글자는 따로 건 화면이
  /// 없으면 [defaultSystemUiStyle]이다.
  static Widget appBuilder(BuildContext context, Widget? child) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: defaultSystemUiStyle,
        child: TextScaleCap(child: KeyboardDismissWrapper(child: child)),
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: appBuilder,
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      // 홈이 가려졌는지(기록 직후 연출을 언제 틀지) 볼 때 대화창과 화면을 가를 수
      // 있도록 route 쌓임을 본다.
      navigatorObservers: [appRouteStack],
      // 강제 업데이트 확인은 Firestore 를 쓰기 전(AuthGate 앞)에 한다. 서버 값은
      // 최대 1.5초 기다리고, 넘으면 받아 둔 값으로 들여보낸 뒤 서버 값이 오는 대로
      // 다시 판단한다(ForceUpdateGate.startWait).
      home: const ConnectivityGate(child: ForceUpdateGate(child: AuthGate())),
    );
  }
}

/// 세션 유무에 따라 웰컴 화면 / 대시보드로 분기하는 앱 최상위 게이트.
///
/// 온보딩(목표 설정)은 여기서 강제하지 않는다. 첫 기록을 먼저 해보고, 대시보드의
/// 목표 카드에서 원할 때 시작한다.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoadingScreen();
        }
        final user = snapshot.data;
        if (user == null) {
          return const WelcomeScreen();
        }
        return _SignedInGate(uid: user.uid);
      },
    );
  }
}

/// 로그인된(게스트 포함) 사용자의 Firestore 데이터를 초기화한 뒤 하단 메뉴바 셸(홈·캘린더·
/// 마이 식단·설정)을 띄운다.
class _SignedInGate extends StatefulWidget {
  final String uid;

  const _SignedInGate({required this.uid});

  @override
  State<_SignedInGate> createState() => _SignedInGateState();
}

class _SignedInGateState extends State<_SignedInGate>
    with WidgetsBindingObserver {
  late Future<void> _initFuture;

  Future<void> _bootstrap(String uid) async {
    // 이후 이벤트(자동 수집 포함)를 이 사용자에 연결한다. 실패해도 진입은 막지 않는다.
    unawaited(
      AnalyticsService.setUser(
        uid,
        accountType: AuthService.isGuest
            ? 'guest'
            : FirestoreService.resolveAuthProvider(),
      ),
    );

    // init() 이 실패한 채로 넘어가면 사용자 문서를 못 읽어, 이미 목표를 정한
    // 사용자에게 목표가 없는 대시보드가 보인다. 콜드 스타트 직후 App Check
    // 토큰이 준비되기 전이면 첫 시도가 실패할 수 있으므로 짧게 재시도하고,
    // 끝내 실패하면 예외를 던져(build 에서 재시도 화면) 빈 상태로 흘러가지 않게 한다.
    Object? lastErr;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        await FirestoreService.init(uid);
        lastErr = null;
        break;
      } catch (e) {
        lastErr = e;
        debugPrint('부트스트랩: Firestore init 실패 ($attempt/3): $e');
        await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
    if (lastErr != null) throw lastErr;

    // 구매 결과 듣기를 시작한다. 앞서 끝내지 못한 거래·갱신·승인된 대기 구매가
    // 오면 서버 확인을 받는다. iOS가 아니면 아무것도 하지 않는다.
    SubscriptionService.instance.start();

    // 알림 재등록은 기다리지 않는다. iOS 는 APNs 토큰을 최대 5초 기다리므로
    // await 하면 그동안 첫 화면이 막힌다. 실패해도 진입과 상관없다.
    unawaited(_resyncNotifications(uid));
  }

  /// 마지막으로 본 이 기기의 알림 권한. 부트스트랩 전이면 null.
  NotificationPermissionState? _lastPermission;

  /// 권한 창은 띄우지 않는다(`docs/DESIGN_RULES.md` 11절 "권한·메뉴"). 이미
  /// 허용된 기기에서만 토큰과 습관 알림 예약을 저장된 값에 맞춘다.
  Future<void> _resyncNotifications(String uid) async {
    try {
      final permission = await NotificationPermission.check();
      _lastPermission = permission;
      if (permission != NotificationPermissionState.granted) return;
      // 식사 기록 리마인더가 켜져 있으면, 재설치 등으로 토큰이 비어 있을 수 있으니
      // 이 기기의 FCM 토큰을 다시 등록해둔다(서버가 그날 기록 여부를 판단해 발송).
      if (FirestoreService.loadDailyReminderEnabled()) {
        await PushNotificationService.register(
          // 기다리는 사이 다른 계정으로 바뀌었거나 리마인더를 껐으면 다시 쓰지 않는다.
          stillWanted: () =>
              FirestoreService.currentUid == uid &&
              FirestoreService.loadDailyReminderEnabled(),
        );
      }
      // 습관 알림은 기기 로컬 예약이라, 재설치 등으로 비어 있을 수 있는 경우를
      // 대비해 저장된 값 기준으로 실제 예약 상태를 다시 맞춘다.
      final habitReminders = FirestoreService.loadHabitReminders();
      if (habitReminders.isNotEmpty) {
        await NotificationService.syncHabitReminders(habitReminders);
      }
    } catch (e) {
      debugPrint('부트스트랩: 알림 재등록 실패(무시): $e');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initFuture = _bootstrap(widget.uid);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 허용되지 않았던 기기가 앱으로 돌아오면(기기 설정에서 알림을 켜고 오거나
  /// OS 권한 창이 닫히면) 다시 확인해, 허용됐으면 리마인더 토큰만 등록한다.
  ///
  /// 습관 알림 예약은 여기서 맞추지 않는다. 습관 알림 화면에서 켜는 중에 OS
  /// 권한 창이 닫혀도 이 콜백이 불리는데, 그때 저장 전의 옛 목록으로 예약을
  /// 맞추면 화면이 방금 한 예약을 지울 수 있다. 습관 알림은 앱 시작과 습관
  /// 알림 화면이 맞춘다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final last = _lastPermission;
    if (last == null || last == NotificationPermissionState.granted) return;
    unawaited(_registerIfNowPermitted(widget.uid));
  }

  Future<void> _registerIfNowPermitted(String uid) async {
    try {
      final permission = await NotificationPermission.check();
      _lastPermission = permission;
      if (permission != NotificationPermissionState.granted) return;
      if (!FirestoreService.loadDailyReminderEnabled()) return;
      await PushNotificationService.register(
        stillWanted: () =>
            FirestoreService.currentUid == uid &&
            FirestoreService.loadDailyReminderEnabled(),
      );
    } catch (e) {
      debugPrint('알림 권한 재확인 실패(무시): $e');
    }
  }

  @override
  void didUpdateWidget(covariant _SignedInGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _initFuture = _bootstrap(widget.uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const AppLoadingScreen();
        }
        // 초기화가 끝내 실패했으면 빈 대시보드로 흘려보내지 말고 재시도 화면을 띄운다.
        if (snapshot.hasError) {
          return _BootstrapErrorScreen(
            onRetry: () => setState(() {
              _initFuture = _bootstrap(widget.uid);
            }),
          );
        }
        // AuthGate를 Navigator 스택에서 제거하지 않는다.
        // (제거하면 로그아웃 시 웰컴 화면으로 전환되지 않는다.)
        // uid 가 바뀌면(게스트 → 카카오 등) 모든 탭의 상태(보던 날짜, 마이 식단
        // 목록 등)를 새로 만든다.
        return MainTabShell(key: ValueKey(widget.uid));
      },
    );
  }
}

/// 로그인은 됐지만 사용자 데이터 초기화에 실패했을 때. 빈 대시보드를 보여주지
/// 않고 재시도만 제공한다(네트워크·App Check 일시 오류가 대부분).
class _BootstrapErrorScreen extends StatelessWidget {
  const _BootstrapErrorScreen({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '내 정보를 불러오지 못했어요.\n네트워크 상태를 확인하고 다시 시도해주세요.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFontSize.body,
                  fontWeight: AppFontWeight.bold,
                  height: 1.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onRetry,
                // 스타일 없는 FilledButton 은 머티리얼 기본 알약 모양이라
                // 다른 화면의 주요 버튼과 모양을 맞춘다.
                style: AppButtonStyles.primaryCta,
                child: const Text('다시 시도'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
