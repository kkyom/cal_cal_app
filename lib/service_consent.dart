import 'package:flutter/material.dart';

import 'app_identity.dart';
import 'legal_document.dart';
import 'legal_document_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 앱을 시작(게스트)하거나 로그인하기 직전에 이용약관·개인정보 처리방침 동의를
/// 명시적으로 받는다. "동의하고 계속하기"를 눌러야만 true, 취소는 false.
/// 문서 보기는 창 위에 문서 화면을 올리고, 뒤로 가면 이 창이 그대로 있다.
Future<bool> showServiceConsentDialog(BuildContext context) {
  return showConfirmDialog(
    context,
    title: '서비스 이용 동의',
    message: '$appName을 이용하려면 아래 약관 및 방침에 동의해야 해요.',
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TapTarget(
          onTap: () => openLegalDocument(context, LegalDocument.terms),
          alignment: Alignment.centerLeft,
          child: const Text('이용약관 보기', style: _linkStyle),
        ),
        _TapTarget(
          onTap: () => openLegalDocument(context, LegalDocument.privacy),
          alignment: Alignment.centerLeft,
          child: const Text('개인정보 처리방침 보기', style: _linkStyle),
        ),
      ],
    ),
    confirmLabel: '동의하고 계속하기',
    // 웰컴 "로그인하기"(primaryCtaNight)에서 이어지는 창이라 동작 버튼 색을 맞춘다.
    night: true,
    barrierDismissible: false,
  );
}

const TextStyle _linkStyle = TextStyle(
  fontSize: AppFontSize.body,
  color: AppColors.brandPrimary,
  fontWeight: AppFontWeight.semibold,
);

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
