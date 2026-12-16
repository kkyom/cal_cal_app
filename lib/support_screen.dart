import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'responsive_content.dart';
import 'support_service.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 메일 앱을 열지 못했을 때 이메일 주소를 안내하는 공통 다이얼로그.
Future<void> showSupportFallbackDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AppDialog(
      title: '메일 앱을 열 수 없어요',
      message: '아래 주소로 문의해주세요.\n\n${SupportService.supportEmail}',
      actions: [
        AppDialogAction(
          label: '닫기',
          variant: AppDialogActionVariant.neutral,
          onPressed: () => Navigator.pop(ctx),
        ),
        AppDialogAction(
          label: '주소 복사',
          onPressed: () {
            Clipboard.setData(
              const ClipboardData(text: SupportService.supportEmail),
            );
            Navigator.pop(ctx);
            showAppToast(
              context,
              '이메일 주소를 복사했어요',
              kind: AppToastKind.success,
            );
          },
        ),
      ],
    ),
  );
}

/// 문의/신고 메일을 연다. 실패 시 이메일 주소 안내 다이얼로그로 대체한다.
Future<void> composeSupportMail(
  BuildContext context,
  SupportTopic topic, {
  String? contextLabel,
  String? extraContent,
}) async {
  final opened = await SupportService.composeMail(
    topic,
    contextLabel: contextLabel,
    extraContent: extraContent,
  );
  if (opened || !context.mounted) return;
  await showSupportFallbackDialog(context);
}

/// 에러 상태 화면에 끼워 넣는 "오류 신고" 링크 버튼.
/// [contextLabel]로 어느 화면에서 눌렀는지 메일에 함께 담는다.
class SupportReportButton extends StatelessWidget {
  const SupportReportButton({super.key, required this.contextLabel});

  final String contextLabel;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => composeSupportMail(
        context,
        SupportTopic.bug,
        contextLabel: contextLabel,
      ),
      icon: const Icon(LucideIcons.circleAlert, size: AppSizes.iconSm),
      label: const Text('오류 신고'),
      style: TextButton.styleFrom(foregroundColor: AppColors.brandPrimary),
    );
  }
}

/// 설정 > 문의 및 피드백. 문의하기 / 오류 신고 진입점.
/// 메일 앱을 열지 못하면 이메일 주소를 안내한다.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  static const String _notice =
      '메일 앱이 열리면서 앱 버전·기기 정보·사용자 식별자가 본문에 자동으로 '
      '채워져요. 문제를 빠르게 확인하는 데만 쓰이며, 원하지 않으면 지우고 '
      '보내도 돼요.';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '문의 및 피드백',
        ),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: SettingsGroup.listPadding(context),
          children: [
            SettingsGroup(
              children: [
                SettingsRow(
                  icon: LucideIcons.mail,
                  title: '문의하기',
                  subtitle: '기능 제안, 사용 중 궁금한 점',
                  onTap: () => composeSupportMail(context, SupportTopic.inquiry),
                ),
                SettingsRow(
                  icon: LucideIcons.circleAlert,
                  title: '오류 신고하기',
                  subtitle: '검색이 안 되거나 값이 이상할 때',
                  onTap: () => composeSupportMail(context, SupportTopic.bug),
                ),
              ],
            ),
            // 묶음 아래 안내문은 행 아이콘 시작에 맞춘다.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SettingsRow.leftPadding,
                AppSpacing.sm,
                SettingsRow.leftPadding,
                0,
              ),
              child: Text(
                keepAll(_notice),
                semanticsLabel: _notice,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                  height: AppLineHeight.relaxed,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
