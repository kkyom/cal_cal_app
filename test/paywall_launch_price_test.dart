import 'package:cal_cal_app/app_remote_config.dart';
import 'package:cal_cal_app/paywall_launch_price.dart';
import 'package:cal_cal_app/paywall_screen.dart';
import 'package:cal_cal_app/subscription_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 구독 화면 출시 가격 안내 값(Remote Config `paywall_launch_price`).
void main() {
  const valid =
      '{"last_day": "2027-01-31", "six_months": 14900, "monthly": 3900}';

  group('값 읽기', () {
    test('앱 기본값은 빈 글자라 안내가 없다', () {
      expect(AppRemoteConfig.defaults[AppConfigKeys.paywallLaunchPrice], '');
      expect(PaywallLaunchPrice.tryParse(''), isNull);
      expect(PaywallLaunchPrice.tryParse('   '), isNull);
    });

    test('끝 날짜와 두 상품의 나중 가격을 읽는다', () {
      final launch = PaywallLaunchPrice.tryParse(valid)!;
      expect(launch.lastDay, DateTime.utc(2027, 1, 31));
      expect(launch.laterPrices, {
        SubscriptionPlan.sixMonths: 14900,
        SubscriptionPlan.monthly: 3900,
      });
    });

    test('모르는 키가 더 있어도 읽는다', () {
      expect(
        PaywallLaunchPrice.tryParse(
          '{"last_day": "2027-01-31", "six_months": 14900.0, '
          '"monthly": 3900, "memo": "출시"}',
        ),
        isNotNull,
      );
    });

    for (final (name, raw) in [
      ('JSON이 아님', 'true'),
      ('깨진 JSON', '{"last_day": '),
      ('목록', '[1, 2]'),
      ('끝 날짜 없음', '{"six_months": 14900, "monthly": 3900}'),
      ('6개월 가격 없음', '{"last_day": "2027-01-31", "monthly": 3900}'),
      ('월 가격 없음', '{"last_day": "2027-01-31", "six_months": 14900}'),
      (
        '날짜 꼴이 다름',
        '{"last_day": "2027/01/31", "six_months": 14900, "monthly": 3900}',
      ),
      (
        '시각까지 적음',
        '{"last_day": "2027-01-31T00:00:00", "six_months": 14900, '
            '"monthly": 3900}',
      ),
      (
        '없는 날짜',
        '{"last_day": "2027-02-30", "six_months": 14900, "monthly": 3900}',
      ),
      (
        '가격이 글자',
        '{"last_day": "2027-01-31", "six_months": "14900", "monthly": 3900}',
      ),
      ('가격이 0', '{"last_day": "2027-01-31", "six_months": 0, "monthly": 3900}'),
      (
        '가격이 음수',
        '{"last_day": "2027-01-31", "six_months": 14900, "monthly": -1}',
      ),
      (
        '가격에 소수',
        '{"last_day": "2027-01-31", "six_months": 14900.5, "monthly": 3900}',
      ),
    ]) {
      test('$name이면 안내 전체를 숨긴다', () {
        expect(PaywallLaunchPrice.tryParse(raw), isNull);
      });
    }
  });

  group('끝나는 때', () {
    final launch = PaywallLaunchPrice.tryParse(valid)!;

    test('한국 시간 1월 31일 밤까지 보이고 2월 1일 0시부터 안 보인다', () {
      // 한국 시간 = UTC + 9.
      expect(launch.endsAt, DateTime.utc(2027, 1, 31, 15));
      expect(launch.isActiveAt(DateTime.utc(2027, 1, 31, 14, 59, 59)), isTrue);
      expect(launch.isActiveAt(DateTime.utc(2027, 1, 31, 15)), isFalse);
      expect(launch.isActiveAt(DateTime.utc(2027, 2, 3)), isFalse);
      expect(launch.isActiveAt(DateTime.utc(2026, 12, 19)), isTrue);
    });

    test('기기 시간대와 상관없이 같은 순간에 끝난다', () {
      // 같은 순간을 기기 시간으로 들고 와도 답이 같다.
      final justBefore = DateTime.utc(2027, 1, 31, 14, 59).toLocal();
      final atEnd = DateTime.utc(2027, 1, 31, 15).toLocal();
      expect(launch.isActiveAt(justBefore), isTrue);
      expect(launch.isActiveAt(atEnd), isFalse);
    });
  });

  group('문구', () {
    test('날짜 글자는 끝 날짜 값에서 만든다', () {
      final launch = PaywallLaunchPrice.tryParse(valid)!;
      expect(launch.lastDayText, '1월 31일');
      expect(launch.laterStartText, '2월');
      expect(launch.noticeSentence, '1월 31일까지 구독하면 이 가격 그대로');
      expect(
        launch.renewalNoticeSentence,
        '1월 31일까지 구독하면 구독을 유지하는 동안 지금 가격으로 갱신돼요. '
        '구독이 끝나고 60일이 지나 다시 구독하면 그때의 가격이 적용돼요.',
      );
    });

    test('끝 날짜를 옮기면 글자도 따라간다', () {
      final mid = PaywallLaunchPrice.tryParse(
        '{"last_day": "2027-02-15", "six_months": 14900, "monthly": 3900}',
      )!;
      expect(mid.noticeSentence, '2월 15일까지 구독하면 이 가격 그대로');
      expect(mid.laterStartText, '2월 16일');

      final yearEnd = PaywallLaunchPrice.tryParse(
        '{"last_day": "2027-12-31", "six_months": 14900, "monthly": 3900}',
      )!;
      expect(yearEnd.laterStartText, '1월');
      expect(yearEnd.endsAt, DateTime.utc(2027, 12, 31, 15));
    });

    test('나중 가격 줄은 지금 가격보다 높을 때만 만든다', () {
      final launch = PaywallLaunchPrice.tryParse(valid)!;
      SubscriptionProduct monthly(num price) => SubscriptionProduct(
        plan: SubscriptionPlan.monthly,
        priceLabel: '₩$price',
        rawPrice: price.toDouble(),
        currencyCode: 'KRW',
        currencySymbol: '₩',
      );
      expect(paywallLaterPriceText(launch, monthly(2900)), '2월부터 3,900원');
      // 2월 1일에 스토어 가격을 올린 뒤 Remote Config 를 끄지 않은 경우.
      expect(paywallLaterPriceText(launch, monthly(3900)), isNull);
      expect(paywallLaterPriceText(launch, monthly(4900)), isNull);
    });

    test('고지 줄은 안내가 있을 때만 갱신 문장 바로 뒤에 한 줄 더한다', () {
      expect(paywallRenewalNoticeLines(), paywallRenewalNoticeItems);
      final launch = PaywallLaunchPrice.tryParse(valid)!;
      final lines = paywallRenewalNoticeLines(
        launchSentence: launch.renewalNoticeSentence,
      );
      expect(lines, hasLength(paywallRenewalNoticeItems.length + 1));
      expect(lines[0], paywallRenewalNoticeItems[0]);
      expect(lines[1], launch.renewalNoticeSentence);
      expect(lines.sublist(2), paywallRenewalNoticeItems.sublist(1));
    });
  });
}
