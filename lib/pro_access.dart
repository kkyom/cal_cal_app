import 'package:flutter/foundation.dart';

import 'firestore_service.dart';

/// 구독 혜택을 쓸 수 있는지. 화면은 구독 여부를 직접 읽지 않고 이것을 거친다.
///
/// 디버그 빌드에서는 [debugProOverride]가 켜져 있으면 구독한 것으로 본다. 결제가
/// 꺼져 있어 실제 구독자가 없는 동안 기기에서 구독 전용 화면을 보기 위한
/// 스위치다(설정의 "(디버그) 구독 상태로 보기"). 메모리에만 있어 앱을 끄면
/// 사라지고, 릴리즈 빌드에서는 값과 상관없이 늘 무시한다.
bool isProUser() =>
    (kDebugMode && debugProOverride.value) || FirestoreService.loadIsPro();

/// 디버그 빌드 전용 구독 덮어쓰기. 기록 탭 빌더가 이것을 함께 들어, 바꾸면
/// 바로 다시 그려진다. 릴리즈 빌드에서는 켜도 [isProUser]가 보지 않는다.
final ValueNotifier<bool> debugProOverride = ValueNotifier<bool>(false);
