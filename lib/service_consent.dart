import 'package:flutter/material.dart';

import 'legal_links.dart';
import 'theme/theme.dart';

Future<void> _openLegal(
  BuildContext context,
  Future<bool> Function() open,
) async {
  final ok = await open();
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('문서를 열 수 없어요. 잠시 후 다시 시도해 주세요.')),
    );
  }
}

/// 앱을 시작(게스트)하거나 로그인하기 직전에 이용약관·개인정보 처리방침 동의를
/// 명시적으로 받는다. "동의하고 계속하기"를 눌러야만 true, 취소는 false.
Future<bool> showServiceConsentDialog(BuildContext context) async {
  final agreed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('서비스 이용 동의'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '칼캘을 이용하려면 아래 약관 및 방침에 동의해야 해요.',
              style: TextStyle(fontSize: AppFontSize.body, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 8),
            _TapTarget(
              onTap: () =>
                  _openLegal(dialogContext, LegalLinks.openTermsOfService),
              alignment: Alignment.centerLeft,
              child: const Text(
                '이용약관 보기',
                style: TextStyle(
                  fontSize: AppFontSize.body,
                  color: AppColors.brandPrimary,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
            ),
            _TapTarget(
              onTap: () =>
                  _openLegal(dialogContext, LegalLinks.openPrivacyPolicy),
              alignment: Alignment.centerLeft,
              child: const Text(
                '개인정보 처리방침 보기',
                style: TextStyle(
                  fontSize: AppFontSize.body,
                  color: AppColors.brandPrimary,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('동의하고 계속하기'),
          ),
        ],
      );
    },
  );
  return agreed ?? false;
}

/// 화면 하단에 두는 "이용약관 및 개인정보 처리방침" 링크 한 줄.
class LegalLinksFooter extends StatelessWidget {
  const LegalLinksFooter({super.key, required this.prefix});

  /// 링크 앞에 붙는 말(예: '시작 전 ').
  final String prefix;

  @override
  Widget build(BuildContext context) {
    const plain = TextStyle(fontSize: AppFontSize.caption, color: AppColors.textTertiary);
    const link = TextStyle(
      fontSize: AppFontSize.caption,
      color: AppColors.brandPrimary,
      fontWeight: AppFontWeight.semibold,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prefix, style: plain),
        _TapTarget(
          onTap: () => _openLegal(context, LegalLinks.openTermsOfService),
          child: const Text('이용약관', style: link),
        ),
        const Text(' 및 ', style: plain),
        _TapTarget(
          onTap: () => _openLegal(context, LegalLinks.openPrivacyPolicy),
          child: const Text('개인정보 처리방침', style: link),
        ),
        const Text('을 미리 확인할 수 있어요.', style: plain),
      ],
    );
  }
}

/// 글자 링크의 탭 영역을 최소 높이까지 넓힌다. 글자만 감싸면 손가락으로
/// 누르기 어려울 만큼 작아서, 보이는 모양은 그대로 두고 탭 영역만 키운다.
class _TapTarget extends StatelessWidget {
  const _TapTarget({
    required this.onTap,
    required this.child,
    this.alignment = Alignment.center,
  });

  final VoidCallback onTap;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSizes.minTouchCompact,
        ),
        child: Align(alignment: alignment, widthFactor: 1, child: child),
      ),
    );
  }
}
