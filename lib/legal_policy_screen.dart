import 'package:flutter/material.dart';

import 'legal_links.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 설정 > 이용 약관 및 정책. 이용약관·개인정보처리방침 링크를 제공한다.
class LegalPolicyScreen extends StatelessWidget {
  const LegalPolicyScreen({super.key});

  Future<void> _open(BuildContext context, Future<bool> Function() open) async {
    final ok = await open();
    if (!ok && context.mounted) {
      showAppToast(
        context,
        '문서를 열 수 없어요. 잠시 후 다시 시도해 주세요.',
        kind: AppToastKind.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '이용 약관 및 정책',
        ),
      ),
      body: ResponsiveContent(
        child: ListView(
          children: [
            ListTile(
              leading: const Icon(
                Icons.description_outlined,
                color: AppColors.brandPrimary,
              ),
              title: const Text(
                '이용약관',
                style: TextStyle(color: Colors.black),
              ),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => _open(context, LegalLinks.openTermsOfService),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.privacy_tip_outlined,
                color: AppColors.brandPrimary,
              ),
              title: const Text(
                '개인정보 처리방침',
                style: TextStyle(color: Colors.black),
              ),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => _open(context, LegalLinks.openPrivacyPolicy),
            ),
          ],
        ),
      ),
    );
  }
}
