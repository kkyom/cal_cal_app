import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// 개인정보처리방침·이용약관 공개 문서 URL.
class LegalLinks {
  LegalLinks._();

  static const String termsOfService =
      'https://app.notion.com/p/3b6e02e0a2e180188abacdcc49bfc121?source=copy_link';

  static const String privacyPolicy =
      'https://app.notion.com/p/3b6e02e0a2e1809e98c8eb9753ee6b3a?source=copy_link';

  /// 앱 안 브라우저 창(iOS Safari 보기, Android Custom Tabs)으로 문서를 연다.
  /// 앱을 떠나지 않고 읽고 닫으면 보던 화면으로 돌아온다. 그 방식이 안 되면
  /// 바깥 브라우저로 한 번 더 시도하고, 그래도 안 되면 false.
  static Future<bool> open(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) return true;
    } catch (e) {
      debugPrint('앱 안 브라우저로 문서 열기 실패: $e');
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('문서 열기 실패: $e');
      return false;
    }
  }

  static Future<bool> openTermsOfService() => open(termsOfService);

  static Future<bool> openPrivacyPolicy() => open(privacyPolicy);
}
