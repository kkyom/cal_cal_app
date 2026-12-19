/// `parseNutritionLabel`·`analyzeFoodPhoto`(functions/index.js)가 함께 쓰는 무료 일일 한도를 클라이언트에서
/// 조회·표시하기 위한 공용 유틸. 스캔 화면(실시간 구독)과 검색 화면(진입 전
/// 1회 체크) 양쪽에서 같은 기준으로 써야 하므로 여기 하나로 모아둔다.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'firestore_service.dart';
import 'pro_access.dart';

/// functions/index.js의 FREE_DAILY_SCAN_LIMIT과 동일하게 맞춘다.
const int kFreeDailyScanLimit = 3;

/// Asia/Seoul 기준 오늘 날짜(YYYY-MM-DD). 서버의 `todayInSeoul()`과 동일한
/// 기준이어야 한다. 한국은 서머타임이 없어 UTC+9 고정 오프셋으로 충분하다.
String todayInSeoul() {
  final seoul = DateTime.now().toUtc().add(const Duration(hours: 9));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${seoul.year}-${two(seoul.month)}-${two(seoul.day)}';
}

/// `nutritionScanQuota/{uid}` 문서 하나와 구독 여부를 화면에서 쓰기 좋게 요약한 것.
@immutable
class NutritionScanQuotaStatus {
  const NutritionScanQuotaStatus({
    required this.isSubscribed,
    required this.remaining,
  });

  final bool isSubscribed;
  final int remaining;

  bool get isExhausted => !isSubscribed && remaining <= 0;

  /// [isSubscribed]는 `subscriptions/{uid}`로 정한다([hasActiveSubscription]).
  /// 서버의 횟수 제한도 같은 문서를 읽는다. 예전 문서에 남은 `tier` 필드는 보지
  /// 않는다.
  factory NutritionScanQuotaStatus.fromDoc(
    Map<String, dynamic>? data, {
    required bool isSubscribed,
  }) {
    if (isSubscribed) {
      return const NutritionScanQuotaStatus(
        isSubscribed: true,
        remaining: kFreeDailyScanLimit,
      );
    }
    if (data == null) {
      return const NutritionScanQuotaStatus(
        isSubscribed: false,
        remaining: kFreeDailyScanLimit,
      );
    }
    // 날짜가 오늘이 아니면 서버가 아직 리셋 전이어도 이미 새 하루로 본다
    // (consumeNutritionScanQuota의 리셋 로직과 동일).
    final usedToday = data['scanDate'] == todayInSeoul()
        ? ((data['scanCount'] as num?)?.toInt() ?? 0)
        : 0;
    final remaining = kFreeDailyScanLimit - usedToday;
    return NutritionScanQuotaStatus(
      isSubscribed: false,
      remaining: remaining < 0 ? 0 : remaining,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NutritionScanQuotaStatus &&
      other.isSubscribed == isSubscribed &&
      other.remaining == remaining;

  @override
  int get hashCode => Object.hash(isSubscribed, remaining);

  @override
  String toString() =>
      'NutritionScanQuotaStatus(isSubscribed: $isSubscribed, '
      'remaining: $remaining)';
}

DocumentReference<Map<String, dynamic>>? _quotaDocRef() {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return null;
  return FirebaseFirestore.instance.collection('nutritionScanQuota').doc(uid);
}

/// 로그인된 사용자의 quota 문서를 실시간 구독한다. 로그인 안 됐으면 null.
Stream<DocumentSnapshot<Map<String, dynamic>>>? nutritionScanQuotaStream() {
  return _quotaDocRef()?.snapshots();
}

/// [nutritionScanQuotaStream]을 남은 횟수로 바꾼 것. 사진 인식 화면의 "오늘 남은
/// 횟수" 줄(`ScanQuotaUnderPhoto`)이 쓴다. 로그인 안 됐으면 null.
///
/// 구독 상태가 바뀌어도(화면을 연 채 구독함, 만료됨) 다시 알린다.
Stream<NutritionScanQuotaStatus>? nutritionScanQuotaStatusStream() {
  final quotaDocs = nutritionScanQuotaStream();
  if (quotaDocs == null) return null;
  return quotaStatusWithSubscription(
    quotaDocs.map((snap) => snap.data()),
    FirestoreService.changes,
    hasActiveSubscription,
  );
}

/// 횟수 문서([quotaDocs])가 오거나 구독 문서가 바뀔 때([subscriptionChanges])마다
/// 남은 횟수를 다시 셈해 알린다. 횟수 문서를 한 번 받기 전에는 알리지 않고, 같은
/// 값은 거듭 알리지 않는다.
@visibleForTesting
Stream<NutritionScanQuotaStatus> quotaStatusWithSubscription(
  Stream<Map<String, dynamic>?> quotaDocs,
  Stream<void> subscriptionChanges,
  bool Function() isSubscribed,
) {
  late final StreamController<NutritionScanQuotaStatus> controller;
  StreamSubscription<Map<String, dynamic>?>? quotaSub;
  StreamSubscription<void>? changesSub;
  var hasDoc = false;
  Map<String, dynamic>? lastDoc;

  void emit() {
    if (!hasDoc) return;
    controller.add(
      NutritionScanQuotaStatus.fromDoc(lastDoc, isSubscribed: isSubscribed()),
    );
  }

  controller = StreamController<NutritionScanQuotaStatus>(
    onListen: () {
      quotaSub = quotaDocs.listen((doc) {
        hasDoc = true;
        lastDoc = doc;
        emit();
      }, onError: controller.addError);
      changesSub = subscriptionChanges.listen((_) => emit());
    },
    onCancel: () async {
      await quotaSub?.cancel();
      await changesSub?.cancel();
    },
  );
  return controller.stream.distinct();
}

/// 스트림 구독 없이 한 번만 조회한다. 스캔 화면 진입 전 즉시 체크할 때 쓴다.
/// 남은 사진 인식 횟수를 알리는 한 줄. 사진 출처 시트의 칩과 기록 버튼 메뉴가 쓴다.
String scanQuotaLabel(NutritionScanQuotaStatus quota) => quota.isSubscribed
    ? '사진 인식 무제한 이용 중'
    : '오늘 남은 무료 인식 ${quota.remaining}/$kFreeDailyScanLimit회';

Future<NutritionScanQuotaStatus> fetchNutritionScanQuotaStatus() async {
  final ref = _quotaDocRef();
  if (ref == null) {
    return const NutritionScanQuotaStatus(
      isSubscribed: false,
      remaining: kFreeDailyScanLimit,
    );
  }
  final snap = await ref.get();
  return NutritionScanQuotaStatus.fromDoc(
    snap.data(),
    isSubscribed: hasActiveSubscription(),
  );
}
