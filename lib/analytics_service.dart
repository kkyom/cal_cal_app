import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase Analytics 래퍼.
///
/// * `first_open`, `session_start`, `user_engagement` 같은 기본 이벤트는 SDK가
///   자동으로 수집하므로 여기서 따로 보내지 않는다. 리텐션·활성 사용자 지표는
///   이 자동 이벤트만으로 Firebase 콘솔에 나온다.
/// * 여기서는 앱의 핵심 행동(로그인, 온보딩 완료, 식단 기록, 구독, 이미지 공유)만
///   보낸다.
/// * 수집은 이용약관·개인정보 처리방침 동의 전에는 꺼져 있다. iOS Info.plist 의
///   `FIREBASE_ANALYTICS_COLLECTION_ENABLED`, Android 매니페스트의
///   `firebase_analytics_collection_enabled` 를 false 로 두고, 동의 직후
///   [enableCollection] 또는 로그인 상태 진입 시 [setUser] 가 켠다.
///   로그아웃·탈퇴하면 다시 끈다(다음 로그인 때 동의를 다시 받는다).
/// * 분석 전송은 부가 기능이라, 실패해도(또는 Firebase 가 초기화되지 않은
///   테스트 환경이어도) 앱 흐름을 막지 않도록 모든 예외를 삼킨다.
class AnalyticsService {
  AnalyticsService._();

  // --- `meal_logged` 의 `log_method` 값(식단 기록 경로) ---

  /// 음식 검색 결과에서 추가(상세 화면에서 양을 정해 추가한 경우 포함).
  static const String logMethodSearch = 'search';

  /// 검색 화면의 "직접 입력"으로 추가.
  static const String logMethodManual = 'manual';

  /// "마이 식단"(즐겨찾는 음식)에서 골라 추가.
  static const String logMethodMyDiet = 'my_diet';

  /// 영양성분표 촬영으로 추가.
  static const String logMethodLabelScan = 'label_scan';

  /// 홈의 음식 사진 AI 분석으로 추가.
  static const String logMethodPhotoAi = 'photo_ai';

  // --- `image_shared` 의 `content` 값(내보낸 것) ---

  /// 기록 탭 "공유하기"의 달 기록 카드.
  static const String shareContentMonthCard = 'month_card';

  /// 불꽃이 리포트 그림.
  static const String shareContentReport = 'report';

  /// 불꽃이 리포트 PDF.
  static const String shareContentReportPdf = 'report_pdf';

  /// 테스트에서 보낸 이벤트를 받아 보는 가짜. 앱 코드에서는 쓰지 않는다.
  @visibleForTesting
  static FirebaseAnalytics? debugAnalyticsOverride;

  static FirebaseAnalytics? get _analytics {
    final override = debugAnalyticsOverride;
    if (override != null) return override;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAnalytics.instance;
  }

  static Future<void> _run(
    String label,
    Future<void> Function(FirebaseAnalytics a) action,
  ) async {
    try {
      final analytics = _analytics;
      if (analytics == null) return;
      await action(analytics);
    } catch (e) {
      debugPrint('Analytics: $label 실패(무시): $e');
    }
  }

  /// 이용약관·개인정보 처리방침에 동의한 직후 수집을 켠다. 로그인 이벤트가
  /// 버려지지 않도록 로그인 요청 전에 기다려서 부른다.
  static Future<void> enableCollection() => _run(
    'enableCollection',
    (a) => a.setAnalyticsCollectionEnabled(true),
  );

  /// 로그인한 사용자의 Firebase Auth uid 를 Analytics 사용자 ID로 연결한다.
  /// 로그인 상태라면 이미 동의를 받은 것이므로 수집도 켠다(동의 이전 버전에서
  /// 업데이트한 기존 사용자 포함).
  /// 로그아웃 시 `null` 을 넘기면 연결을 끊고 수집도 끈다.
  /// 게스트 계정을 소셜 계정에 연결해도 uid 가 유지되므로 같은 사용자로 이어진다.
  static Future<void> setUser(String? uid, {String? accountType}) =>
      _run('setUser', (a) async {
        if (uid != null) await a.setAnalyticsCollectionEnabled(true);
        await a.setUserId(id: uid);
        await a.setUserProperty(name: 'account_type', value: accountType);
        if (uid == null) await a.setAnalyticsCollectionEnabled(false);
      });

  /// 로그인 성공. [isNewUser] 면 GA4 권장 이벤트 `sign_up` 도 함께 보낸다.
  /// [method] 는 `guest`, `google`, `apple`, `kakao` 중 하나.
  static Future<void> logLogin({
    required String method,
    required bool isNewUser,
  }) => _run('login', (a) async {
    if (isNewUser) await a.logSignUp(signUpMethod: method);
    await a.logLogin(loginMethod: method);
  });

  /// 게스트 계정을 소셜 계정에 연결(기록 유지한 채 정식 가입).
  /// uid 는 그대로라 사용자 ID는 두고 계정 유형 속성만 바꾼다.
  static Future<void> logGuestLinked({required String method}) =>
      _run('guest_linked', (a) async {
        await a.logEvent(
          name: 'guest_linked',
          parameters: {'method': method},
        );
        await a.setUserProperty(name: 'account_type', value: method);
      });

  /// 회원 탈퇴. 이후 이 기기의 이벤트가 탈퇴한 사용자 ID에 붙지 않도록
  /// 사용자 ID 연결을 끊고, 동의도 함께 철회된 것으로 보고 수집을 끈다.
  static Future<void> logAccountDeleted() =>
      _run('account_deleted', (a) async {
        await a.logEvent(name: 'account_deleted');
        await a.setUserId(id: null);
        await a.setUserProperty(name: 'account_type', value: null);
        await a.setAnalyticsCollectionEnabled(false);
      });

  /// 웰컴 화면에서 약관에 동의하고 "시작하기"로 들어왔다(게스트 시작).
  static Future<void> logWelcomeStart() =>
      _run('welcome_start', (a) => a.logEvent(name: 'welcome_start'));

  /// 목표가 없는 대시보드의 목표 카드를 눌러 온보딩(목표 설정)을 시작했다.
  static Future<void> logGoalSetupStart() =>
      _run('goal_setup_start', (a) => a.logEvent(name: 'goal_setup_start'));

  /// 게스트에게 로그인 유도 시트를 띄웠다. [source] 는 `onboarding`(목표 저장
  /// 시트), `backup_banner`(대시보드 배너), `settings`, `my_diet`(마이 식단 잠금
  /// 화면의 '로그인하기'), `my_diet_star`(식사 검색의 마이 식단 별) 중 하나.
  static Future<void> logLoginPromptShown({required String source}) => _run(
    'login_prompt_shown',
    (a) => a.logEvent(
      name: 'login_prompt_shown',
      parameters: {'source': source},
    ),
  );

  /// 로그인 유도 시트의 결과. [result] 는 `later`(닫음) 또는
  /// `<수단>_<linked|switched|canceled|failed>`.
  static Future<void> logLoginPromptResult({
    required String source,
    required String result,
  }) => _run(
    'login_prompt_result',
    (a) => a.logEvent(
      name: 'login_prompt_result',
      parameters: {'source': source, 'result': result},
    ),
  );

  /// 대시보드의 게스트 백업 안내 배너를 닫았다.
  static Future<void> logBackupBannerDismissed() => _run(
    'backup_banner_dismissed',
    (a) => a.logEvent(name: 'backup_banner_dismissed'),
  );

  /// 최초 온보딩(목표 설정) 완료.
  static Future<void> logOnboardingComplete() => _run(
    'onboarding_complete',
    (a) => a.logEvent(name: 'onboarding_complete'),
  );

  /// 식사에 음식을 새로 기록했다. [method] 는 `logMethod*` 상수,
  /// [foodCount] 는 이번에 그 경로로 추가된 음식 수.
  static Future<void> logMealLogged({
    required String method,
    required int foodCount,
  }) => _run(
    'meal_logged',
    (a) => a.logEvent(
      name: 'meal_logged',
      parameters: {'log_method': method, 'food_count': foodCount},
    ),
  );

  /// AI 인식이 실패했다. [feature] 는 [logMethodLabelScan] 또는
  /// [logMethodPhotoAi], [reason] 은 `AiScanFailure.analyticsValue`,
  /// [code] 는 Cloud Functions 오류 코드(있을 때). App Check 거부처럼 다시
  /// 시도해도 풀리지 않는 실패를 일시 오류와 나눠 본다.
  static Future<void> logAiScanFailed({
    required String feature,
    required String reason,
    String? code,
  }) => _run(
    'ai_scan_failed',
    (a) => a.logEvent(
      name: 'ai_scan_failed',
      parameters: {
        'feature': feature,
        'reason': reason,
        'code': ?code,
      },
    ),
  );

  /// AI 인식은 끝났지만 사진에서 건진 것이 없다(성분표의 탄단지를 하나도 못 읽음,
  /// 음식을 못 찾음). 오류가 아니라서 [logAiScanFailed]와 나눠 센다. [feature] 는
  /// [logMethodLabelScan] 또는 [logMethodPhotoAi], [source] 는 `camera`(촬영) 또는
  /// `gallery`(앨범). 찍는 요령을 더 알려야 하는지 본다.
  static Future<void> logAiScanEmpty({
    required String feature,
    required String source,
  }) => _run(
    'ai_scan_empty',
    (a) => a.logEvent(
      name: 'ai_scan_empty',
      parameters: {'feature': feature, 'source': source},
    ),
  );

  /// 홈 화면 위젯을 눌러 앱에 들어왔다. [action] 은 `photo`(사진 기록 버튼)
  /// 또는 `today`(남은 칼로리 위젯). 위젯이 재방문을 얼마나 만드는지 본다.
  static Future<void> logWidgetTap({required String action}) => _run(
    'widget_tap',
    (a) => a.logEvent(name: 'widget_tap', parameters: {'action': action}),
  );

  /// 무료 사용자가 불꽃이 리포트를 미리보기로 열었다. [hiddenFindings]는 가린 찾은
  /// 것의 수(0~2). 리포트 내용이나 기록 값은 보내지 않는다.
  static Future<void> logReportPreviewOpened({required int hiddenFindings}) =>
      _run(
        'report_preview_opened',
        (a) => a.logEvent(
          name: 'report_preview_opened',
          parameters: {'hidden_findings': hiddenFindings},
        ),
      );

  /// 리포트 미리보기에서 구독 화면을 열었다. [from]은 누른 자리(`button` 또는 잠긴
  /// 카드 `compare`·`average`·`macros`·`foods`).
  static Future<void> logReportPreviewSubscribeTap({required String from}) =>
      _run(
        'report_preview_subscribe_tap',
        (a) => a.logEvent(
          name: 'report_preview_subscribe_tap',
          parameters: {'from': from},
        ),
      );

  /// 리포트 미리보기에서 연 구독 화면에서 구독해 리포트가 열렸다.
  static Future<void> logReportPreviewUnlocked() => _run(
    'report_preview_unlocked',
    (a) => a.logEvent(name: 'report_preview_unlocked'),
  );

  /// 구독 화면을 열었다. 이미 구독 중인 사용자가 연 것('내 구독')은 보내지 않는다.
  /// [from] 은 연 자리(`PaywallFrom.analyticsValue`)다.
  static Future<void> logPaywallOpened({required String from}) => _run(
    'paywall_opened',
    (a) => a.logEvent(name: 'paywall_opened', parameters: {'from': from}),
  );

  /// 구독 화면에서 구독 버튼을 눌렀다. 게스트가 눌러 로그인으로 넘어가는 경우도
  /// 센다(`account_type` 사용자 속성으로 나뉜다). 구독 중에 상품을 바꾸는 누름은
  /// 보내지 않는다. [plan] 은 고른 상품(`SubscriptionPlan.analyticsValue`)이다.
  static Future<void> logPaywallBuyTap({
    required String from,
    required String plan,
  }) => _run(
    'paywall_buy_tap',
    (a) => a.logEvent(
      name: 'paywall_buy_tap',
      parameters: {'from': from, 'plan': plan},
    ),
  );

  /// 구독 화면에서 새로 구독했다. 구매 복원, 상품 변경, 승인 대기는 보내지
  /// 않는다. 나중에 반영된 구독(승인 대기가 풀림, 서버 확인이 늦어짐)은 빠지므로
  /// 정확한 매출은 App Store Connect 에서 본다. 가격과 거래 번호는 보내지 않는다.
  static Future<void> logPaywallSubscribed({
    required String from,
    required String plan,
  }) => _run(
    'paywall_subscribed',
    (a) => a.logEvent(
      name: 'paywall_subscribed',
      parameters: {'from': from, 'plan': plan},
    ),
  );

  /// 이미지나 리포트 PDF 를 공유 창으로 내보냈다(공유 창을 그냥 닫으면 보내지 않는다).
  /// [content] 는 `shareContent*` 상수.
  static Future<void> logImageShared({required String content}) => _run(
    'image_shared',
    (a) => a.logEvent(name: 'image_shared', parameters: {'content': content}),
  );

  /// 경로별 추가 수([countAddedByMethod] 결과)를 경로마다 `meal_logged` 로 보낸다.
  static Future<void> logMealsLoggedByMethod(Map<String, int> counts) async {
    for (final entry in counts.entries) {
      await logMealLogged(method: entry.key, foodCount: entry.value);
    }
  }
}

/// 화면에서 저장한 최종 목록([finalItems]) 중, 이번에 추가하며 경로를 남긴
/// 항목([addMethods])만 경로별로 센다. 추가했다가 지운 항목은 목록에 없으니
/// 세지 않고, 원래 있던 항목은 경로가 없으니 세지 않는다.
/// [addMethods] 는 같은 값의 항목을 따로 세도록 identity 맵이어야 한다.
Map<String, int> countAddedByMethod<T>(
  Iterable<T> finalItems,
  Map<T, String> addMethods,
) {
  final counts = <String, int>{};
  for (final item in finalItems) {
    final method = addMethods[item];
    if (method == null) continue;
    counts[method] = (counts[method] ?? 0) + 1;
  }
  return counts;
}
