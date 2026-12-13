import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/widgets.dart';

/// 음식 검색 함수(`searchFood`)를 미리 깨워 둔다.
///
/// 검색 함수는 한동안(실측 15~20분) 요청이 없으면 서버에서 내려간다. 다시 뜰
/// 때 식품 데이터 34만 건을 메모리에 올리느라 첫 검색이 2~3초 걸린다. 앱을
/// 켤 때와 검색 화면에 들어올 때 "데이터만 올려 둬"라는 요청을 먼저 보내,
/// 사용자가 화면을 옮기고 글자를 치는 동안 그 준비가 끝나게 한다.
///
/// 깨우기는 실패해도 괜찮다. 그때는 첫 검색이 직접 깨운다(예전과 같은 속도).
class FoodSearchWarmup {
  FoodSearchWarmup._();

  /// `searchFood`가 배포된 리전.
  static const String region = 'asia-northeast3';

  /// 이 간격 안에는 다시 보내지 않는다. 서버가 내려가기까지 15분은 걸리므로
  /// 화면을 드나들 때마다 보낼 필요가 없다.
  static const Duration minInterval = Duration(minutes: 5);

  /// 깨우기 요청 자체의 제한 시간.
  static const Duration callTimeout = Duration(seconds: 10);

  /// 검색이 진행 중인 깨우기를 기다려 주는 최대 시간([whenSettled]).
  static const Duration maxWaitForSearch = Duration(seconds: 6);

  /// 실제로 요청을 보내는 함수. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static Future<void> Function() sender = _callFunction;

  /// 지금 시각. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static DateTime? _lastTriggeredAt;
  static Future<void>? _inFlight;
  static _ResumeObserver? _observer;

  /// 깨우기 요청을 보낸다. 응답을 기다리지 않고 바로 돌아온다.
  ///
  /// 이미 보내는 중이거나 [minInterval] 안에 보낸 적이 있으면 아무것도 하지
  /// 않는다.
  static void trigger() {
    if (_inFlight != null) return;
    final now = clock();
    final last = _lastTriggeredAt;
    if (last != null && now.difference(last) < minInterval) return;
    _lastTriggeredAt = now;

    final call = _send();
    _inFlight = call;
    unawaited(
      call.whenComplete(() {
        if (identical(_inFlight, call)) _inFlight = null;
      }),
    );
  }

  /// 진행 중인 깨우기가 끝날 때까지(최대 [maxWaitForSearch]) 기다린다.
  /// 진행 중인 것이 없으면 바로 끝난다.
  ///
  /// 검색 요청을 보내기 직전에 부른다. 이 함수는 서버 인스턴스 하나가 요청을
  /// 하나씩만 처리한다. 깨우기가 데이터를 올리는 도중에 검색을 보내면 검색은
  /// 새 인스턴스로 가서 처음부터 다시 올리게 된다. 잠깐 기다렸다 보내면
  /// 준비가 끝난 인스턴스가 받는다.
  static Future<void> whenSettled() async {
    final call = _inFlight;
    if (call == null) return;
    await call.timeout(maxWaitForSearch, onTimeout: () {});
  }

  /// 앱이 화면에 뜬 뒤 한 번 깨우고, 이후 백그라운드에서 돌아올 때마다 깨운다.
  /// 앱의 메인 화면이 만들어질 때 부른다.
  static void attach() {
    if (_observer != null) return;
    final observer = _ResumeObserver();
    _observer = observer;
    WidgetsBinding.instance.addObserver(observer);
    // 첫 화면을 그리는 일과 겹치지 않게 첫 프레임 뒤에 보낸다.
    WidgetsBinding.instance.addPostFrameCallback((_) => trigger());
  }

  /// [attach]를 되돌린다.
  static void detach() {
    final observer = _observer;
    if (observer == null) return;
    WidgetsBinding.instance.removeObserver(observer);
    _observer = null;
  }

  /// 테스트용: 보낸 기록과 바꿔 끼운 것을 처음 상태로 돌린다.
  @visibleForTesting
  static void resetForTest() {
    detach();
    _lastTriggeredAt = null;
    _inFlight = null;
    sender = _callFunction;
    clock = DateTime.now;
  }

  static Future<void> _send() async {
    try {
      await sender();
    } catch (_) {
      // 네트워크가 없거나 서버가 아직 이 요청을 모르는 버전이어도 무시한다.
    }
  }

  static Future<void> _callFunction() async {
    final callable = FirebaseFunctions.instanceFor(region: region)
        .httpsCallable(
          'searchFood',
          options: HttpsCallableOptions(timeout: callTimeout),
        );
    await callable.call<dynamic>({'warmup': true});
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) FoodSearchWarmup.trigger();
  }
}
