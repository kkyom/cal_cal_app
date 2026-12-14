import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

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
  // 로그인 과정의 await 뒤에는 context 가 사라질 수 있어 미리 잡아 둔다.
  final toaster = AppToaster.of(context);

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

  // 계정 창에 다녀오는 동안과 처리 중에는 밑의 화면을 누를 수 없게 투명한 막을
  // 깐다. 계정 창에서 돌아오면 그 위에 로딩 화면([appLoadingRoute])을 올려 남은
  // 일(연결, 기록 옮기기, 내 정보 다시 맞추기)을 로그인 시트와 같은 모양으로
  // 기다린다. 스피너는 두지 않는다. 어느 출구로 끝나든 [finish]가 둘 다 걷는다.
  final blocker = _blockingRoute();
  Route<void>? loading;
  unawaited(navigator.push(blocker));

  void showLoading() {
    if (loading != null) return;
    unawaited(navigator.push(loading = appLoadingRoute()));
  }

  void hideLoading() {
    final route = loading;
    loading = null;
    if (route != null && route.isActive) navigator.removeRoute(route);
  }

  void unblock() {
    hideLoading();
    if (blocker.isActive) navigator.removeRoute(blocker);
  }

  GuestUpgradeResult finish(GuestUpgradeResult result) {
    unblock();
    unawaited(
      AnalyticsService.logLoginPromptResult(
        source: source,
        result: '${choice}_${result.name}',
      ),
    );
    switch (result) {
      case GuestUpgradeResult.linked:
        toaster.show('로그인했어요. 이제 기록이 백업돼요', kind: AppToastKind.success);
      case GuestUpgradeResult.switched:
        // uid 가 바뀌어 AuthGate 가 새 계정으로 다시 분기한다. 위에 쌓인 화면을
        // 걷어내야 새 대시보드가 보인다.
        navigator.popUntil((route) => route.isFirst);
      case GuestUpgradeResult.failed:
        toaster.show(
          '로그인에 실패했어요. 잠시 후 다시 시도해 주세요',
          kind: AppToastKind.error,
        );
      case GuestUpgradeResult.canceled:
        break;
    }
    return result;
  }

  try {
    switch (choice) {
      case 'kakao':
        await AuthService.signInWithKakao(
          onProviderDone: showLoading,
        ).timeout(_providerTimeout);
        return finish(GuestUpgradeResult.switched);
      case 'apple':
        await AuthService.linkGuestWithApple(
          onProviderDone: showLoading,
        ).timeout(_providerTimeout);
      default:
        await AuthService.linkGuestWithGoogle(
          onProviderDone: showLoading,
        ).timeout(_providerTimeout);
    }
    // uid 는 그대로지만 로그인 수단·닉네임이 바뀌었으니 사용자 문서를 다시 맞춘다.
    final uid = AuthService.currentUser?.uid;
    if (uid != null) await FirestoreService.init(uid);
    return finish(GuestUpgradeResult.linked);
  } on GuestUpgradeConflictException catch (conflict) {
    // 확인 창은 로딩 화면이 아니라 원래 화면 위에 띄운다. 막은 그대로 둔다.
    hideLoading();
    // 호출한 화면이 이미 사라졌을 수 있어 미리 잡아 둔 루트 Navigator 로 띄운다.
    final rootContext = navigator.context;
    if (!rootContext.mounted) return finish(GuestUpgradeResult.canceled);
    final proceed = await showConfirmDialog(
      rootContext,
      title: '이미 가입된 계정이에요',
      message: '이 계정으로 예전에 가입한 이력이 있어요.\n\n'
          '그 계정에 기록이 있으면 기존 기록을 불러오고, '
          '지금 게스트로 쌓은 기록은 옮겨지지 않아요. '
          '비어 있는 계정이면 지금 기록을 그대로 옮겨요.\n\n'
          '기존 계정으로 로그인할까요?',
      confirmLabel: '기존 계정으로 로그인',
      barrierDismissible: false,
    );
    if (!proceed) return finish(GuestUpgradeResult.canceled);
    showLoading();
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

/// 계정 창에서 응답이 끝내 오지 않을 때(카카오톡에서 승인하지 않고 앱으로
/// 돌아온 경우 등) 화면을 푸는 한도. 로그인 시트와 같은 값이다. 넘으면 일반
/// 실패로 끝낸다(막을 걷고 실패 토스트).
const Duration _providerTimeout = Duration(seconds: 90);

/// 게스트 전환 중 밑의 화면이 눌리지 않게 까는 투명한 막. 보이는 것은 없고
/// 뒤로 가기·바깥 누르기로 닫히지 않는다. 올린 쪽이 `removeRoute`로 걷는다.
Route<void> _blockingRoute() => PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) =>
          const PopScope(canPop: false, child: SizedBox.expand()),
    );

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
    // 로그인 시트(`showLoginSheet`)와 같은 모양이다. 글자를 크게 키우면 시트
    // 기본 높이를 넘을 수 있어 시트 안에서 스크롤한다.
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.xs,
          AppSpacing.screenHorizontal,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: AppSizes.sheetHandleWidth,
                height: AppSizes.sheetHandleHeight,
                decoration: BoxDecoration(
                  color: AppColors.borderChip,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              header: true,
              child: Text(
                keepAll(title),
                semanticsLabel: title,
                style: AppTextStyles.title.copyWith(
                  fontWeight: AppFontWeight.heavy,
                  color: AppColors.textStrong,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              keepAll(message),
              semanticsLabel: message,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
                height: AppLineHeight.normal,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SocialLoginButton(
              provider: SocialLoginProvider.google,
              onPressed: () => Navigator.pop(context, 'google'),
            ),
            const SizedBox(height: AppSpacing.sm),
            SocialLoginButton(
              provider: SocialLoginProvider.apple,
              onPressed: () => Navigator.pop(context, 'apple'),
            ),
            const SizedBox(height: AppSpacing.sm),
            SocialLoginButton(
              provider: SocialLoginProvider.kakao,
              onPressed: () => Navigator.pop(context, 'kakao'),
            ),
            if (laterLabel != null) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                style: AppButtonStyles.secondaryCta,
                onPressed: () => Navigator.pop(context),
                child: Text(laterLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
