import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'theme/theme.dart';

/// 게스트 → 로그인 전환 시도의 결과.
enum GuestUpgradeResult {
  /// Google/Apple 을 게스트 계정에 연결했다(uid 유지 → 기록 그대로).
  linked,

  /// 다른 uid 의 계정으로 넘어갔다(카카오, 또는 이미 가입된 계정). 게스트 기록은
  /// 그 계정이 비어 있을 때 옮겨진다. 화면은 루트까지 걷어낸 상태다.
  switched,

  /// 사용자가 닫았거나 "나중에"를 골랐다.
  canceled,

  failed,
}

/// 게스트에게 로그인 수단을 고르게 하고, 고른 수단으로 전환까지 마친다.
///
/// 온보딩 직후의 "목표 저장" 시트, 대시보드 백업 배너, 설정 화면이 모두 이
/// 흐름 하나를 쓴다. [source] 는 어디서 띄웠는지(Analytics 용)다.
Future<GuestUpgradeResult> runGuestUpgrade(
  BuildContext context, {
  required String source,
  String title = '로그인하고 기록 백업하기',
  String message = '로그인하면 지금까지 쌓은 기록이 그대로 유지되고, '
      '기기를 바꿔도 이어서 쓸 수 있어요.',
  String? laterLabel,
}) async {
  if (!AuthService.isGuest) return GuestUpgradeResult.canceled;

  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);

  unawaited(AnalyticsService.logLoginPromptShown(source: source));
  final choice = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _GuestUpgradeSheet(
      title: title,
      message: message,
      laterLabel: laterLabel,
    ),
  );
  if (choice == null) {
    unawaited(
      AnalyticsService.logLoginPromptResult(source: source, result: 'later'),
    );
    return GuestUpgradeResult.canceled;
  }

  var progressShown = false;
  void showProgress() {
    if (progressShown) return;
    progressShown = true;
    unawaited(
      navigator.push(
        DialogRoute<void>(
          context: navigator.context,
          barrierDismissible: false,
          builder: (_) => const PopScope(
            canPop: false,
            child: Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }

  void hideProgress() {
    if (!progressShown) return;
    progressShown = false;
    navigator.pop();
  }

  GuestUpgradeResult finish(GuestUpgradeResult result) {
    hideProgress();
    unawaited(
      AnalyticsService.logLoginPromptResult(
        source: source,
        result: '${choice}_${result.name}',
      ),
    );
    switch (result) {
      case GuestUpgradeResult.linked:
        messenger.showSnackBar(
          const SnackBar(content: Text('로그인되었어요. 이제 기록이 백업됩니다.')),
        );
      case GuestUpgradeResult.switched:
        // uid 가 바뀌어 AuthGate 가 새 계정으로 다시 분기한다. 위에 쌓인 화면을
        // 걷어내야 새 대시보드가 보인다.
        navigator.popUntil((route) => route.isFirst);
      case GuestUpgradeResult.failed:
        messenger.showSnackBar(
          const SnackBar(content: Text('로그인에 실패했어요. 잠시 후 다시 시도해 주세요.')),
        );
      case GuestUpgradeResult.canceled:
        break;
    }
    return result;
  }

  showProgress();
  try {
    switch (choice) {
      case 'kakao':
        await AuthService.signInWithKakao();
        return finish(GuestUpgradeResult.switched);
      case 'apple':
        await AuthService.linkGuestWithApple();
      default:
        await AuthService.linkGuestWithGoogle();
    }
    // uid 는 그대로지만 로그인 수단·닉네임이 바뀌었으니 사용자 문서를 다시 맞춘다.
    final uid = AuthService.currentUser?.uid;
    if (uid != null) await FirestoreService.init(uid);
    return finish(GuestUpgradeResult.linked);
  } on GuestUpgradeConflictException catch (conflict) {
    hideProgress();
    final proceed = await navigator.push<bool>(
      RawDialogRoute<bool>(
        barrierDismissible: false,
        pageBuilder: (ctx, _, _) => AlertDialog(
          title: const Text('이미 가입된 계정이에요'),
          content: const Text(
            '이 계정으로 예전에 가입한 이력이 있어요.\n\n'
            '그 계정에 기록이 있으면 기존 기록을 불러오고, '
            '지금 게스트로 쌓은 기록은 옮겨지지 않아요. '
            '비어 있는 계정이면 지금 기록을 그대로 옮겨요.\n\n'
            '기존 계정으로 로그인할까요?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('기존 계정으로 로그인'),
            ),
          ],
        ),
      ),
    );
    if (proceed != true) return finish(GuestUpgradeResult.canceled);
    showProgress();
    try {
      await AuthService.signInWithExistingCredential(conflict.credential);
      return finish(GuestUpgradeResult.switched);
    } catch (e) {
      debugPrint('기존 계정 로그인 실패: $e');
      return finish(GuestUpgradeResult.failed);
    }
  } catch (e) {
    if (AuthService.isCanceled(e)) return finish(GuestUpgradeResult.canceled);
    debugPrint('게스트 전환 실패: $e');
    return finish(GuestUpgradeResult.failed);
  }
}

class _GuestUpgradeSheet extends StatelessWidget {
  const _GuestUpgradeSheet({
    required this.title,
    required this.message,
    this.laterLabel,
  });

  final String title;
  final String message;

  /// 있으면 로그인 버튼 아래에 같은 크기의 "나중에" 버튼을 둔다.
  final String? laterLabel;

  @override
  Widget build(BuildContext context) {
    final laterLabel = this.laterLabel;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(fontSize: AppFontSize.title, fontWeight: AppFontWeight.heavy),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            _UpgradeButton(
              label: 'Google로 로그인',
              icon: Icons.g_mobiledata_rounded,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              borderColor: AppColors.borderStrong,
              onPressed: () => Navigator.pop(context, 'google'),
            ),
            const SizedBox(height: 10),
            _UpgradeButton(
              label: 'Apple로 로그인',
              icon: Icons.apple,
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.pop(context, 'apple'),
            ),
            const SizedBox(height: 10),
            _UpgradeButton(
              label: '카카오로 로그인',
              icon: Icons.chat_bubble_rounded,
              backgroundColor: AppColors.kakaoYellow,
              foregroundColor: Colors.black87,
              onPressed: () => Navigator.pop(context, 'kakao'),
            ),
            if (laterLabel != null) ...[
              const SizedBox(height: 10),
              _UpgradeButton(
                label: laterLabel,
                backgroundColor: AppColors.bgField,
                foregroundColor: AppColors.brandPrimary,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UpgradeButton extends StatelessWidget {
  const _UpgradeButton({
    required this.label,
    this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
    required this.onPressed,
  });

  final String label;
  final IconData? icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final borderColor = this.borderColor;
    return SizedBox(
      height: AppSizes.primaryButtonHeight,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            side: borderColor != null
                ? BorderSide(color: borderColor)
                : BorderSide.none,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 22),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: AppFontSize.body,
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
