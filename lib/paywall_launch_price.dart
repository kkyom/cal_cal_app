import 'dart:convert';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

import 'app_remote_config.dart';
import 'subscription_service.dart';

/// 구독 화면의 출시 가격 안내(Figma 32절 사 507:1469, 2026-12-19 사용자 확정).
///
/// 출시 가격(스토어 정가)으로 [lastDay]까지 구독한 사람은 구독을 유지하는 동안 그
/// 가격으로 갱신되고, 그다음 날부터 새 구독자는 [laterPrices]로 산다. 지금 가격은
/// 스토어에서 읽고, 나중 가격과 끝 날짜는 스토어에서 미리 읽을 수 없어 Remote
/// Config([AppConfigKeys.paywallLaunchPrice])에 둔다. 값은 JSON 글자다.
///
/// ```json
/// {"last_day": "2027-01-31", "six_months": 14900, "monthly": 3900}
/// ```
///
/// - `last_day`: 출시 가격으로 구독할 수 있는 마지막 날(한국 날짜, `YYYY-MM-DD`).
///   그날 밤까지 안내가 보이고 다음 날 0시(한국 시간)부터 사라진다.
/// - `six_months` / `monthly`: 다음 날부터의 새 구독자 가격(원, 정수).
///
/// 하나라도 없거나 모양이 틀리면 안내 전체를 숨긴다([tryParse]가 null).
///
/// 출시 가격으로 구독 중인 사람에게는 끝 날짜가 지나도 [keepSentence]를 보인다
/// (Figma 32절 아-1~3, 2026-12-28 사용자 확정). 그래서 2월 1일이 지나도 Remote
/// Config 값을 지우지 않는다.
@immutable
class PaywallLaunchPrice {
  const PaywallLaunchPrice({required this.lastDay, required this.laterPrices});

  /// 출시 가격의 마지막 날. 한국 날짜를 UTC 자정으로 담는다(시각은 쓰지 않는다).
  final DateTime lastDay;

  /// 상품마다 나중 가격(원).
  final Map<SubscriptionPlan, int> laterPrices;

  /// 한국 시간은 일광 절약 시간이 없어 늘 UTC+9다.
  static const Duration _kstOffset = Duration(hours: 9);

  static final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Remote Config 글자를 읽는다. 비었거나 모양이 틀리면 null.
  static PaywallLaunchPrice? tryParse(String raw) {
    if (raw.trim().isEmpty) return null;
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    final lastDay = _parseDate(json['last_day']);
    final six = _parseWon(json['six_months']);
    final monthly = _parseWon(json['monthly']);
    if (lastDay == null || six == null || monthly == null) return null;
    return PaywallLaunchPrice(
      lastDay: lastDay,
      laterPrices: {
        SubscriptionPlan.sixMonths: six,
        SubscriptionPlan.monthly: monthly,
      },
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String) return null;
    final m = _datePattern.firstMatch(value);
    if (m == null) return null;
    final y = int.parse(m[1]!);
    final mo = int.parse(m[2]!);
    final d = int.parse(m[3]!);
    final date = DateTime.utc(y, mo, d);
    // 2월 30일처럼 넘친 날짜는 다음 달로 넘어가므로 되짚어 거른다.
    if (date.year != y || date.month != mo || date.day != d) return null;
    return date;
  }

  static int? _parseWon(Object? value) {
    if (value is! num || !value.isFinite || value <= 0) return null;
    if (value != value.roundToDouble()) return null;
    return value.toInt();
  }

  /// 나중 가격이 시작하는 날(한국 날짜, UTC 자정).
  DateTime get _firstLaterDay =>
      DateTime.utc(lastDay.year, lastDay.month, lastDay.day + 1);

  /// 안내가 사라지는 순간: 마지막 날 다음 날 0시(한국 시간).
  DateTime get endsAt => _firstLaterDay.subtract(_kstOffset);

  /// [now]에 안내를 보여도 되는지. 기기 시간대와 상관없이 같은 순간에 끝난다.
  bool isActiveAt(DateTime now) => now.toUtc().isBefore(endsAt);

  /// "1월 31일". 안내 한 줄과 자동 갱신 고지가 쓴다.
  String get lastDayText => '${lastDay.month}월 ${lastDay.day}일';

  /// 나중 가격이 시작하는 때. 그달 1일이면 "2월", 아니면 "1월 16일".
  String get laterStartText {
    final first = _firstLaterDay;
    return first.day == 1 ? '${first.month}월' : '${first.month}월 ${first.day}일';
  }

  /// 상품 카드 위 안내 문장(꼬리표 '출시 가격' 옆).
  String get noticeSentence => '$lastDayText까지 구독하면 이 가격 그대로';

  /// 자동 갱신 고지에 더하는 문장.
  String get renewalNoticeSentence =>
      '$lastDayText까지 구독하면 $keepRenewalNoticeSentence';

  /// 출시 가격으로 구독 중인 사람에게 [noticeSentence] 대신 보이는 문장.
  static const String keepSentence = '구독을 유지하면 지금 가격 그대로';

  /// 출시 가격으로 구독 중인 사람의 자동 갱신 고지에 더하는 문장.
  /// App Store는 구독이 끝나도 60일 안에는 유지한 가격으로 다시 구독하게 해 준다
  /// (App Store Connect 도움말의 기존 구독자 가격 유지).
  static const String keepRenewalNoticeSentence =
      '구독을 유지하는 동안 지금 가격으로 갱신돼요. '
      '구독이 끝나고 60일이 지나 다시 구독하면 그때의 가격이 적용돼요.';

  /// [plan]의 나중 가격(원). 지금 스토어 가격 [currentWon]보다 높지 않으면 null이다.
  /// 스토어 가격을 올린 뒤 Remote Config를 끄지 않았어도 "2월부터 3,900원"이
  /// 3,900원 옆에 뜨지 않게 한다.
  int? laterPriceAbove(SubscriptionPlan plan, num currentWon) {
    final later = laterPrices[plan];
    if (later == null || later <= currentWon.round()) return null;
    return later;
  }
}

/// 구독 화면 출시 가격 안내 값([AppConfigKeys.paywallLaunchPrice]).
///
/// 네트워크를 기다리지 않고 기기에 받아 둔 값으로 바로 판단한다(겨울 꾸밈
/// [readShareArts]와 같다). 못 읽거나 모양이 틀리면 null이라 안내가 없다.
Future<PaywallLaunchPrice?> readPaywallLaunchPrice() async {
  if (kIsWeb) return null;
  try {
    final rc = FirebaseRemoteConfig.instance;
    try {
      await AppRemoteConfig.ensureSetup(rc);
      // 지난번에 받아 두고 아직 적용하지 않은 값이 있으면 적용한다(기기 안 작업).
      await rc.activate();
    } catch (e) {
      AppRemoteConfig.resetSetup();
      debugPrint('출시 가격 안내: Remote Config 준비 실패(저장된 값 사용): $e');
    }
    return PaywallLaunchPrice.tryParse(
      rc.getString(AppConfigKeys.paywallLaunchPrice),
    );
  } catch (e) {
    debugPrint('출시 가격 안내: 읽기 실패(안내 없음): $e');
    return null;
  }
}
