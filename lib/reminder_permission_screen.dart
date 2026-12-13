import 'package:flutter/material.dart';

import 'widgets/widgets.dart';
import 'firestore_service.dart';
import 'push_notification_service.dart';
import 'theme/theme.dart';

/// 식단을 기록한 직후 1회(보통 첫 기록 때), 하루 기록 리마인더 푸시를 받을지 묻는다.
/// 이미 물어봤으면 아무것도 하지 않는다. "예"를 선택하면 그 자리에서 OS 알림
/// 권한을 요청해 등록한다.
Future<void> maybeShowReminderPrompt(BuildContext context) async {
  if (FirestoreService.loadReminderPromptSeen()) return;
  // 다시 안 뜨는 게 중요하므로 먼저 표시해 둔다. 저장 실패는 무시한다
  // (최악의 경우 다음 실행에서 한 번 더 물어볼 뿐이다).
  FirestoreService.markReminderPromptSeen().catchError((Object e) {
    debugPrint('리마인더 동의 완료 저장 실패(무시): $e');
  });

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _ReminderPermissionDialog(
      onAnswer: (yes) async {
        if (!yes) return;
        final granted =
            await PushNotificationService.requestPermissionAndRegister();
        FirestoreService.saveDailyReminderEnabled(granted);
        if (!granted && context.mounted) {
          showAppToast(context, '알림 권한이 꺼져 있어요. 나중에 설정에서 켤 수 있어요');
        }
      },
    ),
  );
}

class _ReminderPermissionDialog extends StatefulWidget {
  const _ReminderPermissionDialog({required this.onAnswer});

  /// 버튼 선택에 따른 실제 처리. 권한 요청이 끝난 뒤에 다이얼로그가 닫힌다.
  final Future<void> Function(bool yes) onAnswer;

  @override
  State<_ReminderPermissionDialog> createState() =>
      _ReminderPermissionDialogState();
}

class _ReminderPermissionDialogState
    extends State<_ReminderPermissionDialog> {
  bool _busy = false;

  Future<void> _tap(bool yes) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onAnswer(yes);
    } finally {
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.notifications_active_outlined,
              size: 48,
              color: AppColors.brandPrimary,
            ),
            const SizedBox(height: 16),
            const Text(
              '기록 완료!\n내일도 잊지 않게 알려드릴까요?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: AppFontWeight.heavy,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '그날 기록이 없으면 저녁에 알림으로 살짝 알려드려요\n설정에서 다른 알림을 추가하거나 끌 수 있어요',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy ? null : () => _tap(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandPrimary,
                  foregroundColor: Colors.white,
                  // 비활성은 처리 중일 때뿐이라 색을 유지한다(안에 스피너).
                  disabledBackgroundColor: AppColors.brandPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  minimumSize: const Size.fromHeight(
                    AppSizes.primaryButtonHeight,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  elevation: 0,
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        '예, 알림 받을게요',
                        style: TextStyle(fontSize: AppFontSize.body, fontWeight: AppFontWeight.heavy),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: _busy ? null : () => _tap(false),
                child: const Text(
                  '아니요, 나중에 할게요',
                  style: TextStyle(
                    fontSize: AppFontSize.body,
                    color: Colors.black54,
                    fontWeight: AppFontWeight.semibold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
