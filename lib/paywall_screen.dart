import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'analytics_service.dart';
import 'app_remote_config.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'flame_status.dart';
import 'guest_upgrade.dart';
import 'legal_document.dart';
import 'legal_document_screen.dart';
import 'number_text.dart';
import 'nutrition_scan_quota.dart';
import 'paywall_features.dart';
import 'paywall_launch_price.dart';
import 'pro_access.dart';
import 'record_share_style.dart' show RecordShareArt;
import 'subscription_service.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 이 기기에서 구독을 열 수 있는지(iOS만). 진입점(횟수 소진 시트·설정 줄·잠긴
/// 요약 카드·공유 시트 안내)은 false 면 숨는다.
bool paywallAvailable() =>
    debugPaywallAvailableOverride ?? SubscriptionService.instance.isSupported;

/// 테스트에서 진입점을 보이게 하는 덮어쓰기. 앱 코드에서는 쓰지 않는다.
@visibleForTesting
bool? debugPaywallAvailableOverride;

/// 출시 가격 안내가 끝났는지 따질 때 쓰는 지금 시각. 테스트에서 끝나는 순간을
/// 넘겨 보려고 바꾼다. 앱 코드에서는 쓰지 않는다.
@visibleForTesting
DateTime Function()? debugPaywallNow;

DateTime _paywallNow() => (debugPaywallNow ?? DateTime.now)();

/// 구독 중인 사용자에게 아래 고정 바 버튼 위 한 줄로 알리는 다음 결제일. 자동
/// 갱신이 켜져 있으면 "1월 31일에 갱신 예정", 껐으면 "1월 31일까지 이용할
/// 수 있어요"다. 해지 경로는 이 줄에 두지 않는다. 화면 아래 자동 갱신 고지가
/// 이미 알린다(2026-12-18 사용자 결정. 앱에서 App Store 구독 관리로 바로 보내지
/// 않고 글로만 알리는 것은 2026-12-17 결정 그대로).
///
/// 날짜는 [paywallPeriodEnd]다. 이 기기의 갱신 정보([renewal])가 없으면(다른
/// Apple 계정으로 산 구독, 손으로 켠 문서) 갱신 여부를 몰라 '까지'만 알린다.
/// 어느 쪽이든 틀리지 않는 말이다. 날짜를 모르면 null.
String? paywallNextBillingNotice({
  required SubscriptionRenewal? renewal,
  required DateTime? serverExpiresAt,
  required DateTime now,
}) {
  final end = paywallPeriodEnd(
    renewal: renewal,
    serverExpiresAt: serverExpiresAt,
    now: now,
  );
  if (end == null) return null;
  final day = paywallMonthDay(end);
  return renewal?.willAutoRenew == true ? '$day에 갱신 예정' : '$day까지 이용할 수 있어요';
}

/// 지금 구독 기간이 끝나는 날(이 기기 시간대). 자동 갱신이 켜져 있으면 다음
/// 결제일이고, 다른 상품으로 바꾸면 그 상품이 시작하는 날이다. 이 기기 Apple
/// 계정의 갱신 정보([renewal])를 먼저 보고, 없으면 서버 만료일([serverExpiresAt])을
/// 쓴다. 모르거나 이미 지났으면(결제 재시도 중 등) null.
DateTime? paywallPeriodEnd({
  required SubscriptionRenewal? renewal,
  required DateTime? serverExpiresAt,
  required DateTime now,
}) {
  final end = (renewal?.periodEnd ?? serverExpiresAt)?.toLocal();
  return end == null || !end.isAfter(now) ? null : end;
}

/// "1월 31일" 꼴. 구독 기간은 길어야 6개월이라 해는 적지 않는다.
String paywallMonthDay(DateTime date) => '${date.month}월 ${date.day}일';

/// 결제일 줄 자리를 잡아 두는 보이지 않는 글자. [paywallNextBillingNotice]가 낼 수
/// 있는 가장 긴 꼴이라, 큰 글자에서 줄이 바뀌어도 자리가 모자라지 않는다.
const String _billingLinePlaceholder = '12월 31일까지 이용할 수 있어요';

/// 구독 중인 사용자가 보는 아래 고정 바 버튼 글자. 누를 수 없다.
const String kPaywallSubscribedLabel = '구독 중이에요';

/// 구독 중으로 연 화면이 실제로 내는 가격을 기다리는 가장 긴 시간. 스토어가 답하지
/// 않아도 가격과 상품 바꾸기를 막지 않는다.
const Duration kPaywallRenewalWait = Duration(seconds: 3);

/// 구독 중인 사용자의 상품 카드에 붙는 꼬리표.
const String kPaywallCurrentPlanTag = '이용 중';

/// 바꾸기를 예약해 둔 상품 카드에 붙는 꼬리표.
const String kPaywallScheduledPlanTag = '다음 결제일부터';

/// 상품 카드 위 출시 가격 안내 한 줄의 꼬리표([PaywallLaunchPrice]).
const String kPaywallLaunchPriceTag = '출시 가격';

/// 상품 카드 가격 아래 나중 가격 한 줄("2월부터 14,900원"). 나중 가격이 지금
/// 스토어 가격보다 높지 않으면 null이라 줄이 없다.
String? paywallLaterPriceText(PaywallLaunchPrice launch, SubscriptionProduct p) {
  final later = launch.laterPriceAbove(p.plan, p.rawPrice);
  if (later == null) return null;
  return '${launch.laterStartText}부터 ${withThousands(later)}원';
}

/// 바꾸기를 예약해 둔 상품을 골랐을 때의 아래 버튼 글자. 누를 수 없다.
const String kPaywallScheduledLabel = '다음 결제일부터 바뀌어요';

/// 페이월이 일을 마치고 닫힌 까닭. 구독을 연결했거나(구매·복원), 구독 중인
/// 사용자가 다른 기간 상품으로 바로 바꿨거나 바꾸기를 예약했다.
enum PaywallOutcome {
  subscribed,
  restored,
  changedToSixMonths,
  changedToMonthly,
  changeToSixMonths,
  changeToMonthly;

  /// [plan]으로 바로 바꾸고 닫힐 때의 값.
  static PaywallOutcome changedTo(SubscriptionPlan plan) => switch (plan) {
    SubscriptionPlan.sixMonths => changedToSixMonths,
    SubscriptionPlan.monthly => changedToMonthly,
  };

  /// [plan]으로 바꾸기를 예약하고 닫힐 때의 값.
  static PaywallOutcome changeTo(SubscriptionPlan plan) => switch (plan) {
    SubscriptionPlan.sixMonths => changeToSixMonths,
    SubscriptionPlan.monthly => changeToMonthly,
  };
}

/// 닫힐 때 연 쪽 화면에 띄우는 토스트 문구. 상품 변경은 스토어가 알려준 결과대로
/// 바로 바뀌었는지, 다음 결제일부터인지를 가른다.
String paywallOutcomeMessage(PaywallOutcome outcome) => switch (outcome) {
  PaywallOutcome.subscribed => '구독을 시작했어요',
  PaywallOutcome.restored => '구독을 다시 연결했어요',
  PaywallOutcome.changedToSixMonths => '6개월 구독으로 바꿨어요',
  PaywallOutcome.changedToMonthly => '1개월 구독으로 바꿨어요',
  PaywallOutcome.changeToSixMonths => '6개월 구독으로 바꿨어요. 다음 결제일부터 적용돼요',
  PaywallOutcome.changeToMonthly => '1개월 구독으로 바꿨어요. 다음 결제일부터 적용돼요',
};

/// 구독 중인 사용자가 다른 상품을 골랐을 때의 아래 버튼 글자.
String paywallChangeLabel(SubscriptionPlan plan) => switch (plan) {
  SubscriptionPlan.sixMonths => '6개월 구독으로 바꾸기',
  SubscriptionPlan.monthly => '1개월 구독으로 바꾸기',
};

/// 구독 중인 사용자가 [plan]으로 바꾸면 바로 결제되는지. App Store Connect 구독
/// 묶음에서 6개월이 1단계, 1개월이 2단계라 1개월 → 6개월은 바로 결제되고 6개월 →
/// 1개월은 다음 결제일에 바뀐다. 두 등급을 같게 두면 둘 다 다음 결제일로 밀려
/// [paywallChangeNowSummary]가 틀린 안내가 된다.
///
/// 바로 결제하게 둔 까닭: 가격 인상 전에 바꾸기를 고른 사람이 결제일이 인상 뒤여도
/// 출시 가격을 받게 한다(2026-12-28 사용자 결정).
bool paywallChangesNow(SubscriptionPlan plan) =>
    plan == SubscriptionPlan.sixMonths;

/// 바로 결제되는 상품을 골랐을 때의 버튼 위 두 줄. 이미 낸 이용료가 있는데 새로
/// 결제돼 두 번 낸 것처럼 보이지 않게, 남은 기간의 환불을 함께 알린다.
///
/// 환불 줄은 이 기기의 Apple 계정에 그 구독이 있을 때만([refunds]) 쓴다. 다른
/// Apple 계정으로 산 구독이면 바뀌는 것이 아니라 따로 결제되어 환불이 없다.
String paywallChangeNowSummary(SubscriptionProduct p, {required bool refunds}) =>
    '오늘 ${paywallPriceText(p)}이 결제되고 ${p.months}개월마다 갱신돼요'
    '${refunds ? '\n1개월 구독의 남은 기간은 Apple이 환불해요' : ''}';

/// 다음 결제일에 바뀌는 상품을 골랐을 때의 버튼 위 한 줄. 바뀌는 날([from],
/// [paywallPeriodEnd])을 알면 "1월 31일부터", 모르면 "다음 결제일부터"로 쓴다.
/// 금액은 쓰지 않는다. 그 사이 가격이 오르면 얼마가 결제될지 앱이 알 수 없다.
String paywallChangeLaterSummary(SubscriptionPlan plan, {DateTime? from}) {
  final start = from == null ? '다음 결제일' : paywallMonthDay(from);
  return switch (plan) {
    SubscriptionPlan.sixMonths => '$start부터 6개월 구독으로 바뀌어요',
    SubscriptionPlan.monthly => '$start부터 1개월 구독으로 바뀌어요',
  };
}

/// 위 고정 바의 구매 복원 버튼 글자. '구매 복원'보다 누가 눌러야 하는지가 바로
/// 읽힌다(2026-12-17 사용자 결정). 읽기 도구에는 [kPaywallRestoreSemantics]로
/// 알려, 고지의 '구매 복원은 …' 문장과 이어지게 한다.
const String kPaywallRestoreLabel = '이미 구독했어요';
const String kPaywallRestoreSemantics = '이미 구독했어요, 구매 복원';

/// 결제가 스토어 오류로 끝났고 자동 복원으로도 구독을 잇지 못했을 때의 토스트
/// ([SubscriptionFailure.maybeSubscribed]). Apple 계정이 이미 구독 중일 수 있어,
/// 다시 결제해 보라는 말 대신 구매 복원 버튼을 짚는다.
const String kPaywallMaybeSubscribedMessage =
    "결제를 마치지 못했어요. 이미 구독했다면 '$kPaywallRestoreLabel'를 눌러주세요";

/// 구독 화면을 연 자리. 새 입구를 만들면 여기에 값을 더한다([openPaywall]이 꼭
/// 받는다).
enum PaywallFrom {
  /// 설정의 구독 줄.
  settings('settings'),

  /// 기록 탭의 잠긴 달 요약 카드.
  summaryCard('summary_card'),

  /// 공유 시트의 "구독하고 공유하기".
  shareDecor('share_decor'),

  /// 공지 글의 링크.
  notice('notice'),

  /// 불꽃이 리포트 무료 미리보기.
  report('report'),

  /// 사진으로 기록 시트의 "구독하기"([paywallFromSheet]).
  scanLimit('scan_limit'),

  /// 구독 화면에서 로그인해 계정이 바뀐 뒤 다시 열기([PaywallReopen]).
  loginReturn('login_return');

  const PaywallFrom(this.analyticsValue);

  /// Analytics `paywall_*` 이벤트의 `from` 값.
  final String analyticsValue;
}

/// 페이월을 연다. 구독·구매 복원이나 상품 바꾸기를 마치고 닫히면 true.
///
/// 성공 토스트는 페이월이 닫힌 뒤 연 쪽 화면 기준으로 띄운다(탭 안이면 하단바
/// 위). [toastInset]은 그 화면의 아래 버튼처럼 토스트가 가리면 안 되는 높이다.
/// [from]은 연 자리다. 분석 이벤트에 실리고, 리포트에서 열면 제목이 바뀐다.
/// [screen]은 테스트에서 가짜 결제를 넣을 때만 준다.
Future<bool> openPaywall(
  BuildContext context, {
  required PaywallFrom from,
  double toastInset = 0,
  @visibleForTesting PaywallScreen Function(PaywallFrom from)? screen,
}) async {
  final toaster = AppToaster.of(context, extraBottomInset: toastInset);
  final outcome = await Navigator.of(
    context,
  ).push<PaywallOutcome>(
    PaywallScreen.route(screen?.call(from) ?? PaywallScreen(from: from)),
  );
  if (outcome == null) return false;
  toaster.show(paywallOutcomeMessage(outcome), kind: AppToastKind.success);
  return true;
}

/// 사진으로 기록 시트의 "구독하기"(`showPhotoRecordSheet(onSubscribe:)`)에 넘기는
/// 함수. 시트를 닫고 페이월을 연다. 구독을 열 수 없는 기기면 null 이라 시트가
/// 구독 문장과 버튼을 뺀다.
void Function(BuildContext sheetContext)? paywallFromSheet(
  BuildContext context,
) {
  if (!paywallAvailable()) return null;
  return (sheetContext) {
    Navigator.of(sheetContext).pop();
    unawaited(openPaywall(context, from: PaywallFrom.scanLimit));
  };
}

/// 계정이 바뀌는 로그인 뒤에 구독 화면을 다시 열어 달라는 부탁.
///
/// 게스트가 구독 화면에서 이미 가입한 계정(또는 카카오)으로 로그인하면 uid 가 바뀌어
/// 쌓인 화면이 모두 걷히고 [MainTabShell]이 새로 만들어진다. 옛 구독 화면은 남길 수
/// 없어, 여기에 부탁을 걸어 두면 새 셸이 첫 화면을 그린 뒤 꺼내 구독 화면을 다시
/// 올린다(불꽃이 안내보다 먼저).
///
/// 새 셸이 뜨는 때와 로그인이 끝나는 때는 어느 쪽이 먼저일지 모른다. 그래서 로그인
/// 전에 걸고([begin]) 끝난 뒤에 답을 채운다. 셸이 먼저 꺼내 가도 답을 기다리므로,
/// 로그인 흐름이 화면을 다 걷은 뒤에야 구독 화면이 올라간다.
class PaywallReopen {
  PaywallReopen._();

  static Completer<bool>? _pending;

  /// 부탁을 건 계정(게스트)의 uid. 이 계정의 셸은 부탁을 꺼내지 못한다.
  static String? _fromUid;

  /// 로그인을 시작하기 전에 건다. [fromUid]는 지금(로그인 전) 계정의 uid 다.
  /// 로그인이 끝나면 돌려받은 함수에 계정이 바뀌었는지(다시 열어야 하는지)
  /// 알린다. 바뀌지 않았으면 부탁을 거둔다.
  static void Function(bool switched) begin({String? fromUid}) {
    final completer = Completer<bool>();
    _pending = completer;
    _fromUid = fromUid;
    return (switched) {
      if (!switched && identical(_pending, completer)) {
        _pending = null;
        _fromUid = null;
      }
      if (!completer.isCompleted) completer.complete(switched);
    };
  }

  /// 걸린 부탁을 꺼내며 지운다. 없으면 null. 값이 true 면 구독 화면을 다시 연다.
  ///
  /// [uid]는 꺼내는 셸의 계정이다. 부탁을 건 계정과 같으면 꺼내지 않고 남겨 둔다:
  /// 로그인하는 사이 연결이 끊겼다 돌아오면 게스트의 셸이 새로 만들어지는데
  /// ([ConnectivityGate]), 그 셸이 가져가면 새 계정의 셸이 받을 것이 없다.
  static Future<bool>? take({String? uid}) {
    final fromUid = _fromUid;
    if (fromUid != null && fromUid == uid) return null;
    final pending = _pending;
    _pending = null;
    _fromUid = null;
    return pending?.future;
  }
}

const String _chipCopy = '먹든말든 구독';
const String _headlineLead = '사진은 ';
const String _headlineAccent1 = '무제한';
const String _headlineMid = ',\n내 기록을 ';
const String _headlineAccent2 = '리포트';
const String _headlineTail = '로';

/// 머리 블록 제목의 조각들. [accent]인 조각만 주황이다.
typedef _HeadlinePart = ({String text, bool accent});

/// 리포트 미리보기에서 열었으면([fromReport]) 보던 리포트를 이어 말하고, 아니면
/// 평소 제목을 쓴다.
List<_HeadlinePart> _headlineParts({required bool fromReport}) => fromReport
    ? const [
        (text: '불꽃이가 쓴 ', accent: false),
        (text: '리포트', accent: true),
        (text: ',\n마저 볼까요?', accent: false),
      ]
    : const [
        (text: _headlineLead, accent: false),
        (text: _headlineAccent1, accent: true),
        (text: _headlineMid, accent: false),
        (text: _headlineAccent2, accent: true),
        (text: _headlineTail, accent: false),
      ];
const String _bubbleCopy = '내가 더 꼼꼼히 봐줄게';

/// 두 글자 조각 사이에서 줄이 바뀌지 않게 붙이는 보이지 않는 글자(U+2060).
const String _wordJoiner = '\u2060';

const String _noticeRenewal =
    '구독은 이용 기간이 끝나기 24시간 전까지 해지하지 않으면 같은 기간과 요금으로 '
    '자동 갱신돼요.';
const String _noticeBilling = '갱신 요금은 기간이 끝나기 전 24시간 안에 Apple 계정으로 청구돼요.';
const String _noticeCancel =
    '해지는 iPhone 설정 > 내 이름 > 구독에서 언제든 할 수 있고, 해지해도 결제한 '
    '기간이 끝날 때까지 쓸 수 있어요.';
const String _noticeRestore = '구매 복원은 구독을 결제한 계정으로 로그인한 상태에서 할 수 있어요.';

/// 자동 갱신 고지를 문장마다 나눈 줄(갱신·청구·해지·복원). 화면은 줄마다 새 줄에서
/// 시작한다.
const List<String> paywallRenewalNoticeItems = [
  _noticeRenewal,
  _noticeBilling,
  _noticeCancel,
  _noticeRestore,
];

/// 화면에 그리는 고지 줄. 출시 가격 안내가 보이는 동안에는 갱신 문장 바로 뒤에
/// 출시 가격으로 갱신된다는 문장([launchSentence])을 더한다.
List<String> paywallRenewalNoticeLines({String? launchSentence}) => [
  _noticeRenewal,
  ?launchSentence,
  _noticeBilling,
  _noticeCancel,
  _noticeRestore,
];

/// 자동 갱신 고지 전체. 이용약관 제6조의2와 같은 말이다(24시간 전 자동 갱신, 해지
/// 경로, 구매 복원은 결제한 계정으로 로그인한 상태에서).
const String paywallRenewalNotice =
    '$_noticeRenewal $_noticeBilling $_noticeCancel $_noticeRestore';

/// 고지를 그릴 때 줄이 바뀌면 어색한 자리를 줄이 바뀌지 않는 공백(U+00A0)으로 묶는다.
/// '같은 / 기간과', '끝나기 / 전', 'Apple / 계정으로', 줄 첫머리의 '>', 마지막 줄에
/// '청구돼요.'·'할 수 있어요.'만 남는 것을 막는다. 경로 전체를 묶지는 않는다(글꼴 폭에 따라
/// '해지는'이 한 줄에 혼자 남는다). 모두 [keepAll]이 스스로 묶지 않는 자리라 여기서
/// 직접 묶는다('할 수 있어요.'는 keepAll이 묶고, 그 앞 '상태에서'를 여기서 붙인다).
const List<(String, String)> _noticeBindings = [
  ('같은 기간과', '같은\u00A0기간과'),
  ('끝나기 전', '끝나기\u00A0전'),
  ('Apple 계정으로', 'Apple\u00A0계정으로'),
  ('계정으로 청구돼요', '계정으로\u00A0청구돼요'),
  (' > ', '\u00A0> '),
  ('상태에서 할', '상태에서\u00A0할'),
];

String _bindNoticePhrases(String text) {
  var out = text;
  for (final (from, to) in _noticeBindings) {
    out = out.replaceAll(from, to);
  }
  return out;
}

/// 혜택 셋의 제목과 설명.
({String title, String description}) paywallBenefitCopy(PaywallBenefit b) =>
    switch (b) {
      PaywallBenefit.unlimitedScan => (
        title: '사진 인식 무제한',
        description: '하루 $kFreeDailyScanLimit회 제한 없이 마음껏 찍어요',
      ),
      PaywallBenefit.flameReport => (
        title: '불꽃이 리포트',
        description: '한 달 기록을 읽고 짚어줘요',
      ),
      PaywallBenefit.shareDecor => (
        title: '공유 이미지 꾸미기',
        description: '모은 불꽃이와 배경을 골라요',
      ),
    };

/// 청구 금액 글자. 원화는 "9,900원", 그 밖은 스토어가 현지화한 글자 그대로다.
String paywallPriceText(SubscriptionProduct p) => p.currencyCode == 'KRW'
    ? '${withThousands(p.rawPrice.round())}원'
    : p.priceLabel;

/// 여러 달 상품의 한 달 환산 글자("월 1,650원"). 청구 금액보다 작게 보조로만 쓴다.
String paywallPerMonthText(SubscriptionProduct p) => p.currencyCode == 'KRW'
    ? '월 ${withThousands(p.rawPricePerMonth.round())}원'
    : '월 ${p.currencySymbol}${p.rawPricePerMonth.toStringAsFixed(2)}';

/// 구독 중인 사용자에게 보일 상품. 이미 내고 있거나(쓰는 상품) 내기로 한(예약한
/// 상품) 가격을 갱신 정보([renewal])에서 알면 그 값으로 바꾼다. 스토어 가격은 새로
/// 살 때의 값이라, 가격을 올리며 기존 구독자 가격을 유지하면 실제로 내는 돈과
/// 다르다. 원화가 아니면 가격 글자를 스토어가 만들어야 해서 그대로 둔다.
SubscriptionProduct paywallSubscriberProduct(
  SubscriptionProduct p,
  SubscriptionRenewal? renewal,
) {
  final price = p.currencyCode == 'KRW' ? renewal?.priceOf(p) : null;
  if (price == null || price == p.rawPrice) return p;
  return SubscriptionProduct(
    plan: p.plan,
    priceLabel: '${p.currencySymbol}${withThousands(price.round())}',
    rawPrice: price,
    currencyCode: p.currencyCode,
    currencySymbol: p.currencySymbol,
  );
}

/// 6개월 상품이 매달 결제보다 몇 % 싼지. 두 상품의 통화가 다르거나 싸지 않으면 null.
int? paywallSavingsPercent(
  SubscriptionProduct sixMonths,
  SubscriptionProduct monthly,
) {
  if (sixMonths.currencyCode != monthly.currencyCode) return null;
  final full = monthly.rawPrice * sixMonths.months;
  if (full <= 0) return null;
  final percent = ((1 - sixMonths.rawPrice / full) * 100).floor();
  return percent >= 1 ? percent : null;
}

/// 고른 상품의 청구 주기 요약(버튼 위 한 줄).
String paywallPlanSummary(SubscriptionProduct p) {
  final price = paywallPriceText(p);
  final cycle = p.months == 1 ? '매달 $price' : '${p.months}개월마다 $price';
  return '$cycle · 언제든 해지할 수 있어요';
}

/// 결과마다 띄울 토스트. 아무것도 띄우지 않으면 null.
({String message, AppToastKind kind})? paywallResultToast(
  PurchaseFlowState state,
) {
  final restore = state.action == PurchaseFlowAction.restore;
  switch (state.status) {
    case PurchaseFlowStatus.idle:
    case PurchaseFlowStatus.processing:
    case PurchaseFlowStatus.cancelled:
      return null;
    case PurchaseFlowStatus.success:
      return (
        message: paywallOutcomeMessage(
          restore ? PaywallOutcome.restored : PaywallOutcome.subscribed,
        ),
        kind: AppToastKind.success,
      );
    case PurchaseFlowStatus.changed:
      final plan = state.plan;
      if (plan == null) return null;
      return (
        message: paywallOutcomeMessage(PaywallOutcome.changedTo(plan)),
        kind: AppToastKind.success,
      );
    case PurchaseFlowStatus.changeScheduled:
      final plan = state.plan;
      if (plan == null) return null;
      return (
        message: paywallOutcomeMessage(PaywallOutcome.changeTo(plan)),
        kind: AppToastKind.success,
      );
    case PurchaseFlowStatus.awaitingApproval:
      return (message: '결제 승인을 기다리고 있어요', kind: AppToastKind.info);
    case PurchaseFlowStatus.nothingToRestore:
      return (message: '이 계정으로 결제한 구독이 없어요', kind: AppToastKind.info);
    case PurchaseFlowStatus.otherAccount:
      return (
        message: '다른 계정에 연결된 구독이에요. 결제한 계정으로 로그인해주세요',
        kind: AppToastKind.info,
      );
    case PurchaseFlowStatus.failed:
      switch (state.failure) {
        // 다른 구매·복원이 진행 중이다. 그쪽 결과가 따로 온다.
        case SubscriptionFailure.busy:
          return null;
        // 결제는 됐을 수 있다. 다시 결제하라고 하지 않는다(이중 결제 걱정).
        case SubscriptionFailure.notConfirmed:
          return (
            message: '결제 확인이 늦어지고 있어요. 앱을 다시 열면 자동으로 반영돼요',
            kind: AppToastKind.info,
          );
        case SubscriptionFailure.maybeSubscribed:
          return (
            message: kPaywallMaybeSubscribedMessage,
            kind: AppToastKind.error,
          );
        default:
          return (
            message: restore
                ? '구매 복원을 마치지 못했어요. 잠시 후 다시 시도해주세요'
                : '결제를 마치지 못했어요. 잠시 후 다시 시도해주세요',
            kind: AppToastKind.error,
          );
      }
  }
}

enum _Load { loading, ready, failed }

/// 구독 화면(페이월, Figma 32절 2차 안 428:219, 2026-12-16 사용자 확정).
///
/// 밤색 머리 블록(꼬리표 · 두 줄 제목 · 말풍선 · 카메라 든 불꽃이) → 그 위로 겹쳐
/// 올라온 혜택 카드 → 상품 둘(6개월 기본 선택, 월)까지가 첫 화면이다. 아래로
/// 내리면 기능 설명 구역(불꽃이 리포트 → 공유 이미지 꾸미기, Figma 32절 바
/// 471:317, `paywall_features.dart`)이 이어지고 맨 끝에 자동 갱신 고지 · 약관
/// 링크가 온다. 아래 고정 바에 고른 상품 요약과 주황 "구독하기", 위 고정 바에
/// 닫기·구매 복원이 있다.
///
/// 결제는 [SubscriptionPurchases]만 거친다(앱은 [SubscriptionService.instance]).
/// 게스트는 결제하지 않고 "로그인하고 구독하기"로 로그인부터 한다(구독은 로그인한
/// 계정에 묶여, 게스트는 앱을 지우면 복원할 수 없다). 처음 쓰는 계정이면 이 화면이
/// 그대로 남고, 이미 가입한 계정이면 화면이 걷혔다가 새 계정의 홈 위에 다시
/// 열린다([PaywallReopen]).
///
/// 이미 구독 중인 사용자에게는 혜택을 다시 보고 상품을 바꾸는 화면이다(설정
/// "구독하기" 줄). 쓰는 상품이 골라져 있고 '이용 중'이 붙으며, 버튼은 눌리지 않는
/// "구독 중이에요", 구매 복원은 없다. 다른 상품을 고르면 버튼이 "○개월 구독으로
/// 바꾸기"가 된다. 6개월로는 바로 결제되며 바뀌고([PurchaseFlowStatus.changed]),
/// 1개월로는 다음 결제일부터 바뀌도록 예약된다([PurchaseFlowStatus.changeScheduled],
/// [paywallChangesNow]). 화면은 닫히며 그 사실을 토스트로 알린다. 해지는 앱에서
/// 보내지 않고 글로만 알린다. 쓰는 상품을 모르는 구독(손으로 켠 문서 등)은 고르지
/// 못한다.
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({
    super.key,
    required this.from,
    this.purchases,
    this.isGuest,
    this.login,
    this.isSubscribed,
    this.winterDecor,
    this.launchPrice,
  });

  /// 이 화면을 연 자리.
  final PaywallFrom from;

  /// 리포트 미리보기에서 열었는지. 제목만 바뀌고(Figma 55절 사) 나머지 화면은 같다.
  bool get fromReport => from == PaywallFrom.report;

  /// 결제 서비스. null 이면 [SubscriptionService.instance].
  final SubscriptionPurchases? purchases;

  /// 지금 게스트인지. null 이면 [AuthService.isGuest]. 테스트용.
  final bool Function()? isGuest;

  /// 게스트 로그인. null 이면 [runGuestUpgrade]. 테스트용.
  final Future<GuestUpgradeResult> Function(BuildContext context)? login;

  /// 이미 구독 중인지. null 이면 [isProUser]. 테스트용.
  final bool Function()? isSubscribed;

  /// 공유 이미지 겨울 꾸밈을 켰는지. null 이면 [readShareArts]로 읽는다. 테스트용.
  final Future<bool> Function()? winterDecor;

  /// 출시 가격 안내 값. null 이면 [readPaywallLaunchPrice]. 테스트용.
  final Future<PaywallLaunchPrice?> Function()? launchPrice;

  /// 구독을 연결하거나 상품 바꾸기를 예약하고 닫히면 [PaywallOutcome], 그냥
  /// 닫히면 null 을 돌려주는 길.
  static Route<PaywallOutcome> route(PaywallScreen screen) =>
      MaterialPageRoute<PaywallOutcome>(
        fullscreenDialog: true,
        builder: (_) => screen,
      );

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen>
    with WidgetsBindingObserver {
  late final SubscriptionPurchases _purchases =
      widget.purchases ?? SubscriptionService.instance;
  final GlobalKey _bottomBarKey = GlobalKey();

  /// 스크롤 창, 그 안의 본문, 상품 카드 묶음. [_fitPlans]가 상품 카드 끝이 창
  /// 어디에 오는지 잰다.
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _contentKey = GlobalKey();
  final GlobalKey _plansKey = GlobalKey();

  /// 위쪽 간격을 얼마나 좁혔는지. 0이면 시안 간격 그대로, 1이면 가장 좁다.
  double _tighten = 0;

  _Load _load = _Load.loading;

  /// 스토어에서 받은 상품(새로 살 때의 가격). 화면에는 [_shownProducts]를 그린다.
  Map<SubscriptionPlan, SubscriptionProduct> _products = const {};
  SubscriptionPlan _selected = SubscriptionPlan.sixMonths;

  /// 로그인 시트처럼 결제 밖의 일을 기다리는 중.
  bool _working = false;

  /// 이 화면이 부른 구매·복원을 기다리는 중. 결과는 그 호출이 받아 처리한다.
  bool _ownRequest = false;

  /// 공유 꾸미기 예시에 겨울 꾸밈을 그릴지. 실제 공유 이미지가 그리는 때만
  /// (Remote Config) 예시에도 그려, 받을 수 없는 꾸밈을 보여 주지 않는다.
  bool _winterDecor = false;

  /// 기능 설명 구역의 두 블록. 상품을 고르거나 결제 흐름이 바뀔 때마다 본문이
  /// 다시 빌드되므로, 같은 위젯을 그대로 넘겨 예시 그림(달력이 든 공유 이미지 셋
  /// 등)을 다시 만들지 않게 한다. 공유 블록은 겨울 꾸밈이 바뀔 때만 새로 만든다.
  static final Widget _reportFeature = PaywallReportFeature(
    tag: paywallBenefitCopy(PaywallBenefit.flameReport).title,
  );
  late Widget _shareFeature = _buildShareFeature();

  Widget _buildShareFeature() => PaywallShareFeature(
    tag: paywallBenefitCopy(PaywallBenefit.shareDecor).title,
    winter: _winterDecor,
  );

  /// Remote Config 의 출시 가격 안내 값. 화면에 보일지는 [_activeLaunchPrice]가
  /// 따진다.
  PaywallLaunchPrice? _launchPrice;

  /// 화면을 띄워 둔 채 안내가 끝나는 순간(한국 시간 0시)을 넘기면 다시 그린다.
  /// 기기가 잠긴 동안에는 늦게 돌 수 있어, 앱으로 돌아올 때도 다시 그린다
  /// ([didChangeAppLifecycleState]).
  Timer? _launchPriceEnd;

  /// 지난 빌드가 안내를 그렸는지. [_fitPlans]가 그 빌드의 간격으로 잰다.
  bool _laidOutLaunchPrice = false;

  Future<void> _loadLaunchPrice() async {
    final launch = await (widget.launchPrice ?? readPaywallLaunchPrice)();
    if (!mounted || launch == null) return;
    setState(() => _launchPrice = launch);
    _scheduleLaunchPriceEnd();
  }

  /// 안내가 끝나는 순간에 다시 그리도록 건다. 이미 끝났으면 걸지 않는다. 조금
  /// 일찍 돌아 아직 끝나지 않았으면 남은 만큼 다시 건다.
  void _scheduleLaunchPriceEnd() {
    _launchPriceEnd?.cancel();
    _launchPriceEnd = null;
    final launch = _launchPrice;
    final now = _paywallNow();
    if (launch == null || !launch.isActiveAt(now)) return;
    _launchPriceEnd = Timer(launch.endsAt.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleLaunchPriceEnd();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _launchPrice == null) return;
    setState(() {});
    _scheduleLaunchPriceEnd();
  }

  /// 구독하지 않은 사용자에게 지금 보일 출시 가격 안내. 값이 없거나, 끝났거나,
  /// 가격을 아직 못 받았거나, 스토어 통화가 원화가 아니면 null이다. 구독 중이면
  /// 이것 대신 [_keepsLaunchPrice]를 따진다. 둘 다 아니면 안내 한 줄·나중 가격
  /// 줄·고지 문장·줄인 여백이 모두 없다.
  PaywallLaunchPrice? get _activeLaunchPrice {
    final launch = _launchPrice;
    if (launch == null || _subscribed || _load != _Load.ready) return null;
    if (!launch.isActiveAt(_paywallNow())) return null;
    if (_products.values.any((p) => p.currencyCode != 'KRW')) return null;
    return launch;
  }

  /// 구독 중인 사용자가 출시 가격으로 갱신되는지. 날짜가 아니라 내는 가격이 나중
  /// 가격보다 낮은지로 따져, 끝 날짜가 지나도 출시 가격 구독자에게만 안내가 남는다.
  /// 이 기기에서 내는 가격을 모르면(다른 Apple 계정으로 산 구독) 끝 날짜까지만
  /// 스토어 가격으로 본다. 그 전에 산 구독은 모두 출시 가격이다.
  ///
  /// 바꾸기를 예약했으면 다음 결제부터 다른 가격이라 '지금 가격 그대로'가 아니다.
  bool get _keepsLaunchPrice {
    final launch = _launchPrice;
    final product = _products[_currentPlan];
    if (launch == null || product == null) return false;
    if (_plansLoad != _Load.ready) return false;
    if (_scheduledPlan != null || product.currencyCode != 'KRW') return false;
    final price =
        _renewal?.priceOf(product) ??
        (launch.isActiveAt(_paywallNow()) ? product.rawPrice : null);
    return price != null && launch.laterPriceAbove(product.plan, price) != null;
  }

  Future<void> _loadWinterDecor() async {
    final read = widget.winterDecor;
    final on = read != null
        ? await read()
        : (await readShareArts()).contains(RecordShareArt.winter);
    if (!mounted || on == _winterDecor) return;
    setState(() {
      _winterDecor = on;
      _shareFeature = _buildShareFeature();
    });
  }

  /// 마지막으로 본 결제 흐름이 처리 중이었는지. 화면을 열 때 바로 잰다(`late`
  /// 초기값으로 두면 흐름이 바뀐 뒤에 처음 읽혀 '처리 중이었다'를 놓친다).
  bool _lastBusy = false;

  bool get _isGuest => (widget.isGuest ?? () => AuthService.isGuest)();

  bool get _isSubscribedNow => (widget.isSubscribed ?? isProUser)();

  /// 화면이 그리는 구독 여부. 열 때 한 번 읽어 둔다. 그릴 때마다 읽으면 결제·복원에
  /// 성공해 닫히는 동안 버튼·상품 카드가 '구독 중' 모양으로 바뀌어 보인다.
  late bool _subscribed;

  /// 구독 중인 상품. 상품을 모르는 구독(손으로 켠 문서 등)이면 null.
  SubscriptionPlan? get _currentPlan {
    if (!_subscribed) return null;
    if (_changingFrom != null) return _changingFrom;
    final productId = currentProProductId();
    return productId == null ? null : SubscriptionPlan.fromProductId(productId);
  }

  /// 바꾸는 동안 붙잡아 둔 쓰던 상품. 바로 바뀌면 구독 문서가 먼저 도착해, 화면이
  /// 닫히는 동안 '이용 중'과 버튼이 새 상품 모양으로 바뀌어 보이는 것을 막는다.
  SubscriptionPlan? _changingFrom;

  /// 지금 구독의 갱신 정보([SubscriptionPurchases.loadRenewal]). 다음 결제일,
  /// 실제로 내는 가격, 예약해 둔 상품을 여기서 읽는다.
  SubscriptionRenewal? _renewal;

  /// 갱신 정보를 다 읽었는지. 읽기 전에는 결제일 줄을 그리지 않는다. 서버
  /// 만료일로 '까지 이용'을 먼저 그렸다가 '갱신 예정'으로 바뀌어 보이지 않게 한다.
  bool _renewalLoaded = false;

  /// 구독 중으로 연 화면인지. 이때는 갱신 정보까지 읽은 뒤에 가격을 그린다
  /// ([_plansLoad]).
  late final bool _openedSubscribed;

  /// 상품 카드가 그릴 단계. 구독 중으로 열었으면 실제로 내는 가격을 알 때까지 회색
  /// 막대로 기다려, 스토어 가격을 먼저 그렸다가 바뀌어 보이지 않게 한다. 연 뒤에
  /// 구독이 켜진 화면은 이미 그린 가격을 지우지 않는다. [kPaywallRenewalWait]가
  /// 지나도 답이 없으면 스토어 가격으로 그리고, 늦게 온 답은 그때 반영한다.
  _Load get _plansLoad =>
      _load == _Load.ready && _openedSubscribed && _renewalWait != null
      ? _Load.loading
      : _load;

  /// 갱신 정보를 기다리는 동안만 있다. 다 읽었거나 기다림이 끝나면 null.
  Timer? _renewalWait;

  /// 화면에 그리는 상품. 구독 중이면 실제로 내는 가격이다.
  Map<SubscriptionPlan, SubscriptionProduct> get _shownProducts => _subscribed
      ? _products.map(
          (plan, p) => MapEntry(plan, paywallSubscriberProduct(p, _renewal)),
        )
      : _products;

  /// 바꾸기를 예약해 둔 상품. 예약이 없으면(또는 쓰는 상품을 모르면) null.
  SubscriptionPlan? get _scheduledPlan {
    final current = _currentPlan;
    final next = _renewal?.nextPlan;
    return current == null || next == current ? null : next;
  }

  Future<void> _loadRenewal() async {
    final renewal = await _purchases.loadRenewal();
    if (!mounted) return;
    _renewalWait?.cancel();
    _renewalWait = null;
    setState(() {
      _renewal = renewal;
      _renewalLoaded = true;
    });
  }

  /// 구독 중인 사용자가 쓰는 상품과 다른 상품을 골랐는지. 쓰는 상품을 모르면
  /// 바꿀 수 없다.
  bool get _isChange {
    final current = _currentPlan;
    return current != null && _selected != current;
  }

  @override
  void initState() {
    super.initState();
    _subscribed = _isSubscribedNow;
    _openedSubscribed = _subscribed;
    _selected = _currentPlan ?? _selected;
    _lastBusy = _purchases.flow.value.isBusy;
    _purchases.flow.addListener(_onFlowChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadProducts());
    unawaited(_loadWinterDecor());
    unawaited(_loadLaunchPrice());
    if (_subscribed) {
      _renewalWait = Timer(kPaywallRenewalWait, () {
        if (mounted) setState(() => _renewalWait = null);
      });
      unawaited(_loadRenewal());
    } else {
      unawaited(
        AnalyticsService.logPaywallOpened(from: widget.from.analyticsValue),
      );
    }
  }

  @override
  void dispose() {
    _launchPriceEnd?.cancel();
    _renewalWait?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _purchases.flow.removeListener(_onFlowChanged);
    super.dispose();
  }

  /// 이 화면이 부르지 않은 처리(열기 전에 시작된 구매·복원)가 끝나도 결과를
  /// 놓치지 않는다. 처리 중에는 닫을 수 없지만, 화면이 다른 길로 사라졌다가 다시
  /// 열린 경우다.
  void _onFlowChanged() {
    final state = _purchases.flow.value;
    final wasBusy = _lastBusy;
    _lastBusy = state.isBusy;
    if (_ownRequest || !wasBusy || state.isBusy || !mounted) return;
    _finish(state);
  }

  Future<void> _loadProducts() async {
    setState(() => _load = _Load.loading);
    final products = await _purchases.loadProducts();
    if (!mounted) return;
    setState(() {
      _products = products;
      _load = products.isEmpty ? _Load.failed : _Load.ready;
      // 고른 상품을 못 받았으면 받은 상품으로 옮긴다. 구독 중인 사용자의 쓰는
      // 상품은 옮기지 않는다(옮기면 바꾸기가 눌러 둔 채로 열린다).
      final keepCurrent = _subscribed && _selected == _currentPlan;
      if (!products.containsKey(_selected) &&
          products.isNotEmpty &&
          !keepCurrent) {
        _selected = SubscriptionPlan.values.firstWhere(products.containsKey);
      }
    });
  }

  /// 토스트가 아래 고정 바(요약 줄·버튼)를 가리지 않게 바 높이만큼 올린다.
  AppToaster _toaster() {
    final box = _bottomBarKey.currentContext?.findRenderObject() as RenderBox?;
    final safe = MediaQuery.paddingOf(context).bottom;
    final bar = box == null ? 0.0 : (box.size.height - safe).clamp(0.0, 400.0);
    return AppToaster.of(context, extraBottomInset: bar);
  }

  Future<void> _subscribe() async {
    // 화면을 연 뒤에 구독이 켜진 경우(승인 대기가 풀림 등). 결제를 다시 걸지 않고
    // 화면을 '구독 중' 모양으로 바꿔, 눌렀는데 아무 일도 없는 것처럼 보이지 않게 한다.
    if (_isSubscribedNow) {
      if (!_subscribed) {
        setState(() {
          _subscribed = true;
          _selected = _currentPlan ?? _selected;
        });
        unawaited(_loadRenewal());
        return;
      }
      // 구독 중: 쓰는 상품과 다른 상품을 골랐을 때만 바꾸기를 건다. 바로
      // 바뀌는지 다음 결제일부터인지는 StoreKit이 상품 등급으로 정한다.
      if (!_isChange || _selected == _scheduledPlan) return;
      // 게스트는 여기서도 결제하지 않는다(손으로 켠 문서, 디버그 스위치).
      if (_isGuest) return _loginFirst();
      _changingFrom = _currentPlan;
      await _request(() => _purchases.buy(_selected));
      return;
    }
    // 구독 중으로 연 화면은 상품을 바꾸는 자리라, 떠 있는 동안 구독이 끝났어도
    // 세지 않는다(열림도 세지 않았다).
    if (!_subscribed) {
      unawaited(
        AnalyticsService.logPaywallBuyTap(
          from: widget.from.analyticsValue,
          plan: _selected.analyticsValue,
        ),
      );
    }
    if (_isGuest) return _loginFirst();
    await _request(() => _purchases.buy(_selected));
  }

  Future<void> _restore() async {
    if (_isGuest) return _loginFirst();
    await _request(_purchases.restore);
  }

  Future<void> _request(Future<PurchaseFlowState> Function() start) async {
    _ownRequest = true;
    final PurchaseFlowState result;
    try {
      result = await start();
    } finally {
      _ownRequest = false;
    }
    if (!mounted) return;
    _finish(result);
  }

  /// 성공(상품 변경과 그 예약 포함)하면 닫으며 결과를 돌려준다(성공 토스트는
  /// [openPaywall]이 연 쪽에 띄운다). 그 밖의 결과는 화면에 남아 토스트로 알린다.
  void _finish(PurchaseFlowState result) {
    final outcome = switch (result.status) {
      PurchaseFlowStatus.success =>
        result.action == PurchaseFlowAction.restore
            ? PaywallOutcome.restored
            : PaywallOutcome.subscribed,
      PurchaseFlowStatus.changed => PaywallOutcome.changedTo(
        result.plan ?? _selected,
      ),
      PurchaseFlowStatus.changeScheduled => PaywallOutcome.changeTo(
        result.plan ?? _selected,
      ),
      _ => null,
    };
    // 구독 중에 상품을 바꾸다 새 거래로 끝난 것은 새 구독이 아니다.
    if (outcome == PaywallOutcome.subscribed && !_subscribed) {
      unawaited(
        AnalyticsService.logPaywallSubscribed(
          from: widget.from.analyticsValue,
          plan: (result.plan ?? _selected).analyticsValue,
        ),
      );
    }
    if (outcome != null) {
      final navigator = Navigator.of(context);
      final route = ModalRoute.of(context);
      // 처리 중에 약관을 열어 뒀으면 그 위 화면부터 닫는다.
      if (route != null && !route.isCurrent) {
        navigator.popUntil((r) => r == route);
      }
      navigator.pop(outcome);
      return;
    }
    // 화면에 남으면 쓰는 상품을 다시 구독 문서에서 읽는다.
    if (_changingFrom != null) setState(() => _changingFrom = null);
    final toast = paywallResultToast(result);
    if (toast != null) _toaster().show(toast.message, kind: toast.kind);
  }

  /// 게스트: 로그인부터 한다. 처음 쓰는 계정이면 이 화면에 남아 버튼이 "구독하기"로
  /// 바뀐다. 이미 가입한 계정으로 넘어가면 이 화면은 걷히고, 새 계정의 홈이 구독
  /// 화면을 다시 연다([PaywallReopen]).
  Future<void> _loginFirst() async {
    setState(() => _working = true);
    final reopen = PaywallReopen.begin(fromUid: FirestoreService.currentUid);
    var switched = false;
    try {
      final login = widget.login ?? _runGuestUpgrade;
      switched = await login(context) == GuestUpgradeResult.switched;
    } finally {
      reopen(switched);
      if (mounted) setState(() => _working = false);
    }
  }

  static Future<GuestUpgradeResult> _runGuestUpgrade(BuildContext context) {
    return runGuestUpgrade(
      context,
      source: 'paywall',
      title: '로그인하고 구독하기',
      message:
          '구독은 로그인한 계정에 연결돼요. 앱을 지우거나 기기를 바꿔도 '
          '이어서 쓸 수 있어요.',
    );
  }

  @override
  Widget build(BuildContext context) {
    // 화면을 돌리거나 글자 크기를 바꾸면 다시 그려, 상품 카드 자리를 다시 잰다
    // ([_fitPlans]). 읽어 두지 않으면 아래 builder 가 다시 돌지 않는다.
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: ValueListenableBuilder<PurchaseFlowState>(
          valueListenable: _purchases.flow,
          builder: (context, flow, _) {
            final busy = flow.isBusy || _working;
            // 처리 중에 닫으면 결과를 알릴 곳이 없어진다. 닫기·뒤로 가기를 막는다.
            return PopScope(
              canPop: !busy,
              child: Column(
                children: [
                  _TopBar(
                    onClose: () => Navigator.of(context).maybePop(),
                    // 구독 중이면 복원할 것이 없다.
                    onRestore: _subscribed ? null : _restore,
                    busy: busy,
                  ),
                  Expanded(child: _scrollBody(busy)),
                  _bottomBar(busy),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// 상품 카드가 아래 고정 바에 걸려 조금 잘리면, 머리 블록·혜택 카드의 간격을
  /// 딱 그만큼 좁혀 카드 끝과 바 사이에 `sm`이 남게 한다. 다 좁혀도
  /// ([paywallMaxTighten]) 안 들어가는 화면(작은 기기, 큰 글자)은 시안 간격 그대로
  /// 두고 스크롤로 본다.
  ///
  /// 구독 중에 다른 상품을 고른 동안은 다시 재지 않는다. 바의 안내가 두 줄로 늘어난
  /// 만큼 위쪽 간격이 좁아져, 누른 카드가 손가락 밑에서 움직여 보인다.
  void _fitPlans() {
    if (!mounted || _isChange) return;
    final viewport =
        _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    final content =
        _contentKey.currentContext?.findRenderObject() as RenderBox?;
    final plans = _plansKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || content == null || plans == null) return;
    if (!viewport.hasSize || !content.hasSize || !plans.hasSize) return;
    final bottom = plans
        .localToGlobal(Offset(0, plans.size.height), ancestor: content)
        .dy;
    // 좁히기 전 높이로 따져야 좁힌 뒤에도 같은 답이 나온다.
    final max = paywallMaxTighten(launchPrice: _laidOutLaunchPrice);
    final natural = bottom + _tighten * max;
    final over = natural + AppSpacing.sm - viewport.size.height;
    final want = over <= 0 || over > max ? 0.0 : over / max;
    if ((want - _tighten).abs() < 0.01) return;
    setState(() => _tighten = want);
  }

  Widget _scrollBody(bool busy) {
    final launch = _activeLaunchPrice;
    final keeps = _keepsLaunchPrice;
    final launchNotice = keeps
        ? PaywallLaunchPrice.keepSentence
        : launch?.noticeSentence;
    _laidOutLaunchPrice = launchNotice != null;
    // 가격이 오거나 아래 바 높이가 바뀌면 다시 잰다.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitPlans());
    // 위로 당기면 머리 블록 위에 빈자리가 드러난다. 머리 블록과 같은 밤색 면을
    // 스크롤 내용 위쪽에 붙여, 얼마나 당기든 내용과 함께 내려와 자리를 채운다.
    final overscrollFill = MediaQuery.sizeOf(context).height;
    // 밤색 면은 내용 밖에 그리므로 위 고정 바를 덮지 않게 자른다.
    return ClipRect(
      child: SingleChildScrollView(
        key: _viewportKey,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ColoredBox(
              color: AppColors.bgApp,
              child: Column(
                key: _contentKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(
                    tighten: _tighten,
                    fromReport: widget.fromReport,
                  ),
                  _BenefitsCard(tighten: _tighten, compact: launchNotice != null),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      launchNotice == null
                          ? _tightened(AppSpacing.md, AppSpacing.sm, _tighten)
                          : _tightened(AppSpacing.sm, AppSpacing.xs, _tighten),
                      AppSpacing.screenHorizontal,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (launchNotice != null) ...[
                          _LaunchPriceNotice(launchNotice),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        Column(
                          key: _plansKey,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _plans(busy, launch),
                        ),
                      ],
                    ),
                  ),
                  // 여기부터는 내려야 보인다. 첫 화면의 상품 카드 자리([_fitPlans])는
                  // 아래에 무엇이 붙든 달라지지 않는다.
                  const SizedBox(height: _featureGap),
                  _reportFeature,
                  const SizedBox(height: _featureGap),
                  _shareFeature,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      AppSpacing.xl,
                      AppSpacing.screenHorizontal,
                      AppSpacing.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _RenewalNotice(
                          launchSentence: keeps
                              ? PaywallLaunchPrice.keepRenewalNoticeSentence
                              : launch?.renewalNoticeSentence,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        const _LegalLinks(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: -overscrollFill,
              left: 0,
              right: 0,
              // 머리 블록과 1 겹쳐 이음매에 밝은 실선이 비치지 않게 한다.
              height: overscrollFill + 1,
              child: const ColoredBox(color: AppColors.flameNight),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _plans(bool busy, PaywallLaunchPrice? launch) {
    // 구독 중이면 쓰는 상품이 처음 고른 상품이고 '이용 중'이 붙는다. 다른 상품을
    // 고르면 아래 버튼이 그 상품으로 바꾸기가 된다. 쓰는 상품을 모르면 고르지
    // 못하고 어느 카드도 고른 모양이 아니다.
    final current = _currentPlan;
    final scheduled = _scheduledPlan;
    final canPick = !_subscribed || current != null;
    switch (_plansLoad) {
      case _Load.failed:
        return [_LoadFailedCard(onRetry: busy ? null : _loadProducts)];
      case _Load.loading:
        return [
          for (final plan in SubscriptionPlan.values) ...[
            if (plan != SubscriptionPlan.values.first)
              const SizedBox(height: AppSpacing.xs),
            _PlanCard(
              plan: plan,
              product: null,
              selected: canPick && plan == _selected,
              onTap: null,
            ),
          ],
        ];
      case _Load.ready:
        final products = _shownProducts;
        final six = products[SubscriptionPlan.sixMonths];
        final monthly = products[SubscriptionPlan.monthly];
        final savings = six != null && monthly != null
            ? paywallSavingsPercent(six, monthly)
            : null;
        final shown = SubscriptionPlan.values.where(products.containsKey);
        return [
          for (final plan in shown) ...[
            if (plan != shown.first) const SizedBox(height: AppSpacing.xs),
            _PlanCard(
              plan: plan,
              product: products[plan],
              laterPrice: launch == null
                  ? null
                  : paywallLaterPriceText(launch, products[plan]!),
              selected: canPick && plan == _selected,
              tag: plan == current
                  ? kPaywallCurrentPlanTag
                  : plan == scheduled
                  ? kPaywallScheduledPlanTag
                  : switch (plan) {
                      SubscriptionPlan.sixMonths =>
                        savings == null ? null : '$savings% 아껴요',
                      SubscriptionPlan.monthly => null,
                    },
              onTap: busy || !canPick
                  ? null
                  : () => setState(() => _selected = plan),
            ),
          ],
        ];
    }
  }

  Widget _bottomBar(bool busy) {
    final guest = _isGuest;
    final product = _shownProducts[_selected];
    final ready = _load == _Load.ready && product != null;
    final subscribed = _subscribed;
    // 구독 중인데 다른 상품을 골랐다: 그 상품으로 바꾸기. 이미 그 상품으로 바꾸기를
    // 예약해 뒀으면 다시 걸지 않고 언제부터 바뀌는지만 알린다.
    final other = subscribed && _isChange && ready;
    final scheduled = other && _selected == _scheduledPlan;
    final change = other && !scheduled;
    // 구독 중이면 쓰는 상품을 보고 있을 때 다음 결제일을, 다른 상품을 고르면 바로
    // 결제되는지 그날부터 바뀌는지를 알린다. 날짜는 갱신 정보를 다 읽은 뒤에만 쓴다
    // (서버 날짜를 먼저 썼다가 기기 날짜로 바뀌어 보이지 않게).
    final serverExpiresAt = FirestoreService.loadProExpiresAt();
    final now = DateTime.now();
    final String? summary = change && paywallChangesNow(_selected)
        ? paywallChangeNowSummary(product, refunds: _renewal != null)
        : other
        ? paywallChangeLaterSummary(
            _selected,
            from: _renewalLoaded
                ? paywallPeriodEnd(
                    renewal: _renewal,
                    serverExpiresAt: serverExpiresAt,
                    now: now,
                  )
                : null,
          )
        : subscribed
        ? (_renewalLoaded
              ? paywallNextBillingNotice(
                  renewal: _renewal,
                  serverExpiresAt: serverExpiresAt,
                  now: now,
                )
              : null)
        : guest
        ? '구독은 로그인한 계정에 연결돼요'
        : (ready ? paywallPlanSummary(product) : null);
    // 구독 중이고 쓰는 상품을 보고 있으면 결제일 줄 자리를 늘 잡아 둔다. 갱신
    // 정보를 읽는 동안이나 날짜를 모를 때도 바 높이가 같아, 열자마자 바가 갑자기
    // 높아지지 않는다.
    final reserveLine = subscribed && !other;
    // 금액이나 날짜가 든 줄은 정보라 굵게, 게스트의 로그인 안내만 기본 굵기다.
    final summaryStyle = AppTextStyles.caption.copyWith(
      color: AppColors.textSecondary,
      fontWeight: guest && !subscribed ? null : AppFontWeight.bold,
    );
    final label = scheduled
        ? kPaywallScheduledLabel
        : change
        ? paywallChangeLabel(_selected)
        : subscribed
        ? kPaywallSubscribedLabel
        : (guest ? '로그인하고 구독하기' : '구독하기');
    final canPress = change || (!subscribed && (guest || ready));
    return DecoratedBox(
      key: _bottomBarKey,
      decoration: const BoxDecoration(
        color: AppColors.bgApp,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.sm,
            AppSpacing.screenHorizontal,
            AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (summary != null || reserveLine) ...[
                Stack(
                  alignment: Alignment.center,
                  children: [
                    if (reserveLine)
                      Visibility(
                        visible: false,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: Text(
                          keepAll(_billingLinePlaceholder),
                          textAlign: TextAlign.center,
                          style: summaryStyle,
                        ),
                      ),
                    if (summary != null)
                      Text(
                        keepAll(summary),
                        semanticsLabel: summary,
                        textAlign: TextAlign.center,
                        style: summaryStyle,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              FilledButton(
                style: busy
                    ? AppButtonStyles.primaryCtaFlameBusy
                    : AppButtonStyles.primaryCtaFlame,
                onPressed: canPress && !busy ? _subscribe : null,
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 밤색 바탕. 아래로 1 더 그려 바로 아래 밤색 면과 겹친다. 화면이 열리며
/// 올라오거나 당겨져 이음매가 픽셀 사이에 놓이면, 딱 맞닿은 두 면 사이로 밝은
/// 화면 바탕이 실선으로 비친다. 크기는 [child] 그대로다.
class _NightGround extends StatelessWidget {
  const _NightGround({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      // 받은 폭을 [child]에 그대로 넘긴다. 기본값(loose)이면 머리 블록이 글자
      // 폭으로 줄어, 오른쪽 끝에 붙인 불꽃이가 안쪽으로 들어온다.
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          bottom: -1,
          child: ColoredBox(color: AppColors.flameNight),
        ),
        child,
      ],
    );
  }
}

/// 위 고정 바: 닫기와 구매 복원. 머리 블록과 같은 밤색이라 경계가 보이지 않는다.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.onClose,
    required this.onRestore,
    required this.busy,
  });

  final VoidCallback onClose;

  /// null 이면 구매 복원을 두지 않는다(구독 중).
  final VoidCallback? onRestore;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return _NightGround(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
          child: Row(
            children: [
              // 처리 중에는 닫지 못한다. 아이콘 색은 그대로다(누름만 막는다).
              IconButton(
                onPressed: busy ? null : onClose,
                tooltip: '닫기',
                icon: const Icon(
                  LucideIcons.x,
                  size: AppSizes.iconNav,
                  color: AppColors.textOnDark,
                ),
              ),
              const Spacer(),
              // 처리 중에도 글자를 옅게 바꾸지 않는다(누름만 막는다).
              if (onRestore != null)
                TextButton(
                  onPressed: busy ? null : onRestore,
                  style: const ButtonStyle(
                    foregroundColor: WidgetStatePropertyAll(
                      AppColors.textOnDark,
                    ),
                  ),
                  child: Text(
                    kPaywallRestoreLabel,
                    semanticsLabel: kPaywallRestoreSemantics,
                    style: AppTextStyles.small.copyWith(
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 상품 카드와 기능 설명 구역 사이, 리포트 블록과 공유 꾸미기 띠 사이.
const double _featureGap = AppSpacing.xxl + AppSpacing.xs;

/// 제목과 말풍선 사이. 시안 간격과, 상품 카드를 한 화면에 담으려 가장 좁힌 간격.
const double _heroGapLoose = AppSpacing.xxl + AppSpacing.xs;
const double _heroGapTight = AppSpacing.xl + AppSpacing.xxs;

/// 좁힌 정도 [t](0~1)에 맞춘 간격. 0이면 [loose], 1이면 [tight].
double _tightened(double loose, double tight, double t) =>
    loose + (tight - loose) * t;

/// 출시 가격 안내가 보이는 동안의 혜택 카드 위아래 여백(14). 안내 한 줄이 늘어난
/// 만큼 혜택 카드에서 빼, 852 높이 첫 화면에 상품 카드 둘이 다 들어가게 한다
/// (Figma 32절 사 507:1469). 줄 사이는 `xs`다.
const double _benefitPadCompact = AppSpacing.sm + AppSpacing.xxs / 2;

/// 간격을 다 좁혔을 때 상품 카드가 올라가는 높이: 제목-말풍선 사이, 혜택 카드
/// 위아래 여백과 줄 사이, 혜택 카드와 상품 카드(안내가 보이면 안내 한 줄) 사이.
/// 안내가 보이는 동안([launchPrice])에는 혜택 카드 줄 사이가 이미 `xs`라 더
/// 좁히지 않는다.
@visibleForTesting
double paywallMaxTighten({bool launchPrice = false}) {
  const hero = _heroGapLoose - _heroGapTight;
  if (launchPrice) {
    return hero +
        (_benefitPadCompact - AppSpacing.sm) * 2 +
        (AppSpacing.sm - AppSpacing.xs);
  }
  return hero +
      (AppSpacing.md - AppSpacing.sm) * (2 + PaywallBenefit.values.length - 1) +
      (AppSpacing.md - AppSpacing.sm);
}

/// 밤색 머리 블록. 아래끝이 혜택 카드 윗선이고, 카메라 든 불꽃이의 몸통 바닥이
/// 거기 앉는다. 말풍선은 불꽃이 몸통 높이에 둔다.
class _Hero extends StatelessWidget {
  const _Hero({required this.tighten, required this.fromReport});

  /// [PaywallScreen.fromReport].
  final bool fromReport;

  /// 0~1. 제목과 말풍선 사이를 좁힌다([_PaywallScreenState._fitPlans]).
  final double tighten;

  static const FlameState _state = FlameState.growing;

  @override
  Widget build(BuildContext context) {
    const height = AppSizes.paywallMascotHeight;
    const width = height * FlameMascot.aspectRatio;
    final sink = height - FlameMascot.floorY(_state, height);
    final headline = AppTextStyles.hero.copyWith(
      color: AppColors.textOnDark,
      fontWeight: AppFontWeight.heavy,
      height: AppLineHeight.tight,
    );
    final accent = headline.copyWith(color: AppColors.paywallAccent);
    final parts = _headlineParts(fromReport: fromReport);
    final headlineText = parts.map((p) => p.text).join();
    return _NightGround(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(painter: PaywallSparklesPainter()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xs,
              AppSpacing.screenHorizontal,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PaywallTag(
                  _chipCopy,
                  face: AppColors.paywallAccent,
                  ink: AppColors.onPaywallAccent,
                ),
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  header: true,
                  label: headlineText.replaceAll('\n', ' '),
                  excludeSemantics: true,
                  // 글자를 키워도 낱말 가운데서 꺾이지 않게 조각마다 keepAll 을
                  // 걸고, 색이 바뀌는 '리포트|로'·'리포트|,' 사이도 붙여 둔다.
                  child: Text.rich(
                    TextSpan(
                      style: headline,
                      children: [
                        for (final part in parts)
                          part.accent
                              ? TextSpan(
                                  text: '${keepAll(part.text)}$_wordJoiner',
                                  style: accent,
                                )
                              : TextSpan(text: keepAll(part.text)),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: _tightened(_heroGapLoose, _heroGapTight, tighten),
                ),
                // 말풍선 꼬리 끝을 불꽃이 몸통 `sm` 앞에 둔다. 문구가 길어지면
                // 왼쪽으로 늘어난다.
                const Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: width - AppSpacing.lg * 2,
                    ),
                    child: PaywallBubble(_bubbleCopy),
                  ),
                ),
              ],
            ),
          ),
          PositionedDirectional(
            end: AppSpacing.xxs,
            bottom: -sink,
            child: const ExcludeSemantics(
              child: FlameMascot(
                state: _state,
                height: height,
                prop: FlameMascotProp.cameraOnDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 혜택 셋. 머리 블록 밤색 위로 [AppSizes.paywallHeroOverlap]만큼 겹쳐 올라온다.
class _BenefitsCard extends StatelessWidget {
  const _BenefitsCard({required this.tighten, required this.compact});

  /// 0~1. 카드 위아래 여백과 줄 사이를 좁힌다([_PaywallScreenState._fitPlans]).
  final double tighten;

  /// 출시 가격 안내가 보이는 동안 여백을 줄인다(위아래 14, 줄 사이 `xs`).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final vertical = compact
        ? _tightened(_benefitPadCompact, AppSpacing.sm, tighten)
        : _tightened(AppSpacing.md, AppSpacing.sm, tighten);
    final gap = compact
        ? AppSpacing.xs
        : _tightened(AppSpacing.md, AppSpacing.sm, tighten);
    return Stack(
      children: [
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: AppSizes.paywallHeroOverlap,
          child: ColoredBox(color: AppColors.flameNight),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenHorizontal,
          ),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: vertical,
            ),
            decoration: BoxDecoration(
              color: AppColors.bgSurface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            child: Column(
              children: [
                for (final b in PaywallBenefit.values) ...[
                  if (b != PaywallBenefit.values.first) SizedBox(height: gap),
                  _BenefitRow(b),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow(this.benefit);

  final PaywallBenefit benefit;

  @override
  Widget build(BuildContext context) {
    final copy = paywallBenefitCopy(benefit);
    return MergeSemantics(
      child: Row(
        children: [
          Container(
            width: AppSizes.paywallBenefitTile,
            height: AppSizes.paywallBenefitTile,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.bgIconTile,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: PaywallBenefitIcon(benefit),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  keepAll(copy.title),
                  semanticsLabel: copy.title,
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textStrong,
                    fontWeight: AppFontWeight.heavy,
                  ),
                ),
                Text(
                  keepAll(copy.description),
                  semanticsLabel: copy.description,
                  style: AppTextStyles.small.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 상품 한 장. [product]가 null 이면 가격을 불러오는 중이라 꼬리표·보조 줄·가격
/// 자리에 회색 막대를 둔다(움직이지 않는다). 6개월은 가격을 가장 크게 보인다.
/// 출시 가격 안내가 보이는 동안에는 가격 아래에 나중 가격 한 줄([laterPrice])을
/// 작은 회색 글자로 둔다. 빗금 친 정가처럼 보이지 않게 한다(아직 받은 적 없는
/// 가격이다).
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.product,
    required this.selected,
    required this.onTap,
    this.tag,
    this.laterPrice,
  });

  final SubscriptionPlan plan;
  final SubscriptionProduct? product;
  final bool selected;
  final VoidCallback? onTap;
  final String? tag;

  /// "2월부터 14,900원". 없으면 줄이 없다.
  final String? laterPrice;

  /// 이름과 가격 사이의 가장 좁은 간격. 더 벌리면 360폭에서 'N% 아껴요' 꼬리표가
  /// 나중 가격 줄에 밀려 이름 아래로 떨어진다. 가격을 이름 아래로 내릴지는 이보다
  /// 넉넉한 `sm`으로 따진다. 딱 맞게 따지면 꼬리표가 좁은 자리에서 두 줄로 꺾인다.
  static const double _priceGap = AppSpacing.xs;

  /// [text]를 한 줄로 그릴 때의 폭. 기기 글자 크기를 따른다.
  static double _textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final product = this.product;
    final six = plan == SubscriptionPlan.sixMonths;
    final name = '${plan.months}개월';
    final sub = product == null
        ? null
        : (six ? paywallPerMonthText(product) : '매달 결제');
    final price = product == null ? null : paywallPriceText(product);
    final tag = product == null ? null : this.tag;
    final later = product == null ? null : laterPrice;
    final semantics = [name, ?price, ?later, ?sub, ?tag].join(', ');
    final nameStyle = AppTextStyles.title.copyWith(
      color: AppColors.textStrong,
      fontWeight: AppFontWeight.heavy,
    );
    final subStyle = AppTextStyles.small.copyWith(
      color: AppColors.textSecondary,
      fontWeight: AppFontWeight.bold,
    );
    final priceStyle = six
        ? AppTextStyles.headline.copyWith(
            color: AppColors.textStrong,
            fontWeight: AppFontWeight.heavy,
          )
        : AppTextStyles.headline.copyWith(
            color: AppColors.textStrong,
            fontWeight: AppFontWeight.bold,
          );
    final side = BorderSide(
      color: selected ? AppColors.paywallSelected : AppColors.borderDefault,
      width: selected ? AppSizes.paywallPlanBorderSelected : 1,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: side,
    );
    final nameBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(name, style: nameStyle),
            if (tag != null)
              six
                  ? PaywallTag(
                      tag,
                      face: AppColors.paywallAccent,
                      ink: AppColors.onPaywallAccent,
                    )
                  : PaywallTag(
                      tag,
                      face: AppColors.brandPrimaryTint,
                      ink: AppColors.brandPrimary,
                    ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs / 2),
        if (sub != null)
          Text(sub, style: subStyle)
        else
          const _Skeleton(
            width: AppSizes.summaryLockedBarWidth,
            height: AppSizes.skeletonLineHeight,
          ),
      ],
    );
    final laterStyle = AppTextStyles.caption.copyWith(
      color: AppColors.textSecondary,
      fontWeight: AppFontWeight.bold,
    );
    // 가격을 이름 아래로 내리면 나중 가격도 왼쪽에 맞춘다.
    Widget priceBlock({required bool stacked}) {
      if (price == null) {
        return const _Skeleton(
          width: AppSizes.paywallPriceSkeletonWidth,
          height: AppSizes.skeletonTitleHeight,
        );
      }
      if (later == null) return Text(price, style: priceStyle);
      return Column(
        crossAxisAlignment: stacked
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Text(price, style: priceStyle),
          Text(later, style: laterStyle),
        ],
      );
    }

    // 라디오 단추처럼 읽힌다: 고름 여부, 한 묶음에서 하나만, 두 번 눌러 고르기.
    return Semantics(
      container: true,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onTap != null,
      onTap: onTap,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: AppColors.bgSurface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 이름(또는 보조 줄)과 가격이 한 줄에 들어가지 않으면(글자를 키운
                // 좁은 화면) 가격을 이름 아래로 내린다. 이름이 한 글자씩 꺾이지
                // 않게 하려는 것이다.
                final room =
                    constraints.maxWidth -
                    AppSizes.paywallRadio -
                    AppSpacing.sm * 2;
                final left = math.max(
                  _textWidth(context, name, nameStyle),
                  sub == null ? 0.0 : _textWidth(context, sub, subStyle),
                );
                final right = price == null
                    ? 0.0
                    : math.max(
                        _textWidth(context, price, priceStyle),
                        later == null
                            ? 0.0
                            : _textWidth(context, later, laterStyle),
                      );
                final stacked = price != null && left + right > room;
                return Row(
                  children: [
                    _Radio(selected: selected),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: stacked
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                nameBlock,
                                const SizedBox(height: AppSpacing.xxs),
                                priceBlock(stacked: true),
                              ],
                            )
                          : nameBlock,
                    ),
                    if (!stacked) ...[
                      const SizedBox(width: _priceGap),
                      priceBlock(stacked: false),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.paywallRadio,
      height: AppSizes.paywallRadio,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.paywallSelected : AppColors.bgSurface,
        border: selected
            ? null
            : Border.all(
                color: AppColors.brandPrimary45,
                width: AppSizes.paywallRadioBorder,
              ),
      ),
      child: selected
          ? Container(
              width: AppSpacing.xs,
              height: AppSpacing.xs,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.textOnDark,
              ),
            )
          : null,
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.skeletonFill,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
    );
  }
}

/// 상품 카드 바로 위 출시 가격 안내 한 줄: 꼬리표 '출시 가격' + "1월 31일까지
/// 구독하면 이 가격 그대로"(Figma 32절 사 507:1469). 출시 가격으로 구독 중이면
/// 문장이 "구독을 유지하면 지금 가격 그대로"다(아-1 727:1413). 꼬리표는 남색이다. 주황은
/// 6개월 카드의 'N% 아껴요'와 강조가 겹친다. 글자를 키워 줄이 넘치면 문장만
/// 다음 줄로 이어진다.
class _LaunchPriceNotice extends StatelessWidget {
  const _LaunchPriceNotice(this.sentence);

  final String sentence;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
      child: MergeSemantics(
        child: Row(
          children: [
            const PaywallTag(
              kPaywallLaunchPriceTag,
              face: AppColors.brandPrimaryTint,
              ink: AppColors.brandPrimary,
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                keepAll(sentence),
                semanticsLabel: sentence,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 가격을 못 불러왔을 때 상품 자리에 두는 안내와 "다시 시도".
class _LoadFailedCard extends StatelessWidget {
  const _LoadFailedCard({required this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          Text(
            '가격을 불러오지 못했어요',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.heavy,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            keepAll('인터넷 연결을 확인하고 다시 시도해주세요'),
            semanticsLabel: '인터넷 연결을 확인하고 다시 시도해주세요',
            textAlign: TextAlign.center,
            style: AppTextStyles.small.copyWith(color: AppColors.textSecondary),
          ),
          TextButton(onPressed: onRetry, child: const Text('다시 시도')),
        ],
      ),
    );
  }
}

/// 자동 갱신 고지. 문장마다 '·'로 시작하는 줄로 나누고, 줄이 넘치면 글머리표 뒤에
/// 맞춰 들여 쓴다. 출시 가격 안내가 보이는 동안에는 출시 가격으로 갱신된다는
/// 줄([launchSentence])이 더해진다([paywallRenewalNoticeLines]).
class _RenewalNotice extends StatelessWidget {
  const _RenewalNotice({required this.launchSentence});

  final String? launchSentence;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.caption.copyWith(
      color: AppColors.textTertiary,
      height: AppLineHeight.normal,
    );
    final lines = paywallRenewalNoticeLines(launchSentence: launchSentence);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in lines) ...[
          if (item != lines.first)
            const SizedBox(height: AppSpacing.xxs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Text('·', style: style)),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  keepAll(_bindNoticePhrases(item)),
                  semanticsLabel: item,
                  style: style,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 이용약관 · 개인정보 처리방침(앱 안 문서 화면). 앱의 다른 약관 링크(서비스 이용
/// 동의 창)처럼 밑줄 없는 `brandPrimary` 굵은 글자다. 밑줄은 시스템 글꼴에서 한글과
/// 띄어쓰기의 밑줄 높이가 달라 '개인정보 처리방침' 가운데가 끊겨 보였다.
class _LegalLinks extends StatelessWidget {
  const _LegalLinks();

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
      foregroundColor: AppColors.brandPrimary,
      minimumSize: const Size(AppSizes.minTouch, AppSizes.minTouchCompact),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      textStyle: AppTextStyles.caption.copyWith(
        fontWeight: AppFontWeight.bold,
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          style: style,
          onPressed: () => openLegalDocument(context, LegalDocument.terms),
          child: const Text('이용약관'),
        ),
        ExcludeSemantics(
          child: Text(
            '·',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textTertiary,
            ),
          ),
        ),
        TextButton(
          style: style,
          onPressed: () => openLegalDocument(context, LegalDocument.privacy),
          child: const Text('개인정보 처리방침'),
        ),
      ],
    );
  }
}
