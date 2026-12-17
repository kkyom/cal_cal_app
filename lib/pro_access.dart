import 'package:flutter/foundation.dart';

import 'firestore_service.dart';

/// 구독 혜택을 쓸 수 있는지. 화면은 구독 여부를 직접 읽지 않고 이것을 거친다.
///
/// 디버그 빌드에서는 [debugProOverride]가 켜져 있으면 구독한 것으로 본다. 결제가
/// 꺼져 있어 실제 구독자가 없는 동안 기기에서 구독 전용 화면을 보기 위한
/// 스위치다(설정의 "(디버그) 구독 상태로 보기"). 메모리에만 있어 앱을 끄면
/// 사라지고, 릴리즈 빌드에서는 값과 상관없이 늘 무시한다.
bool isProUser() =>
    (kDebugMode && debugProOverride.value) || hasActiveSubscription();

/// 서버 기록(`subscriptions/{uid}`)으로 지금 구독 중인지. 디버그 스위치는 보지
/// 않는다. 사진 인식 횟수처럼 서버가 같은 기준으로 다시 따지는 곳은 이것을 써서
/// 화면과 서버가 어긋나지 않게 한다.
bool hasActiveSubscription({DateTime? now}) => isSubscriptionActive(
  isPro: FirestoreService.loadIsPro(),
  expiresAt: FirestoreService.loadProExpiresAt(),
  now: now ?? DateTime.now(),
);

/// `subscriptions/{uid}` 값이 지금 구독 중인지. isPro가 켜져 있고 만료일이 지금보다
/// 뒤여야 한다. 만료일이 없으면 구독이 아니다.
///
/// 서버 알림이 늦거나 오지 않아도 만료일이 지나면 여기서 구독이 끝난다. 서버의
/// `isSubscriptionActive`(functions/subscription-status.js)와 같은 기준이다.
bool isSubscriptionActive({
  required bool isPro,
  required DateTime? expiresAt,
  required DateTime now,
}) => isPro && expiresAt != null && expiresAt.isAfter(now);

/// 지금 쓰는 구독 상품 ID. 구독이 없거나 상품을 모르면(손으로 켠 문서 등) null.
///
/// 디버그 빌드의 가짜 결제 확인은 구독 문서를 남기지 않으므로, 그때는
/// [debugProProductId]를 먼저 본다.
String? currentProProductId() =>
    (kDebugMode ? debugProProductId.value : null) ??
    FirestoreService.loadProProductId();

/// 디버그 빌드 전용. 가짜 결제 확인이 살아 있다고 답한 거래의 상품 ID다
/// (`SubscriptionService`가 적는다). 릴리즈 빌드에서는 보지 않는다.
final ValueNotifier<String?> debugProProductId = ValueNotifier<String?>(null);

/// 디버그 빌드 전용 구독 덮어쓰기. 기록 탭 빌더가 이것을 함께 들어, 바꾸면
/// 바로 다시 그려진다. 릴리즈 빌드에서는 켜도 [isProUser]가 보지 않는다.
final ValueNotifier<bool> debugProOverride = ValueNotifier<bool>(false);
