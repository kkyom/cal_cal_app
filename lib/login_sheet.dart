import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'auth_service.dart';
import 'service_consent.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

const String _title = '어떤 계정으로 로그인할까요?';
const String _message = '쓰던 계정이면 기록을 그대로 불러와요';

/// 웰컴 화면의 "로그인하기"가 여는 로그인 시트. 화면을 넘기지 않고 웰컴 위로
/// 올라와 Google / Apple / Kakao 중 하나로 로그인한다. 처음이면 계정이 새로
/// 생기고, 쓰던 계정이면 기록을 불러온다.
///
/// 로그인 중에는 뒤로 가기·바깥 누르기로 닫히지 않는다. 성공하면 시트를 걷고
/// AuthGate가 홈으로 바꾼다.
Future<void> showLoginSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    // 글자를 크게 키우면 기본 높이(화면의 9/16)를 넘을 수 있어 시트 안에서 스크롤한다.
    isScrollControlled: true,
    builder: (_) => const _LoginSheet(),
  );
}

class _LoginSheet extends StatefulWidget {
  const _LoginSheet();

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  /// 로그인 중인 수단. 그 버튼에만 스피너를 돌리고 나머지는 누름만 막는다.
  SocialLoginProvider? _pending;
  String? _error;

  bool get _loading => _pending != null;

  Future<void> _handle(
    SocialLoginProvider provider,
    Future<void> Function() signIn,
  ) async {
    if (_loading) return;
    setState(() {
      _pending = provider;
      _error = null;
    });
    try {
      // 카카오톡처럼 앱 밖으로 나갔다 돌아오는 흐름을 끊지 않는다.
      // 취소 후 Future가 안 끝나는 경우에만 타임아웃으로 스피너를 해제한다.
      await signIn().timeout(const Duration(seconds: 90));
      // 성공 시 AuthGate가 authStateChanges를 통해 홈으로 바꾼다. 이 시트는
      // 웰컴 화면 위에 떠 있으므로 걷어내야 홈이 보인다.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on TimeoutException {
      if (!mounted) return;
      setState(() => _error = '로그인이 너무 오래 걸려요. 다시 시도해 주세요.');
      debugPrint('로그인 타임아웃');
    } catch (e) {
      if (!mounted) return;
      if (!AuthService.isCanceled(e)) {
        setState(() => _error = '로그인하지 못했어요. 다시 시도해 주세요.');
        debugPrint('로그인 실패: $e');
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  Future<void> _handleWithConsent(
    SocialLoginProvider provider,
    Future<void> Function() signIn,
  ) async {
    if (_loading) return;
    final agreed = await showServiceConsentDialog(context);
    if (!agreed || !mounted) return;
    // 동의 전에는 Analytics 수집이 꺼져 있다. 로그인·가입 이벤트가 버려지지
    // 않도록 로그인 요청 전에 켠다.
    await AnalyticsService.enableCollection();
    if (!mounted) return;
    await _handle(provider, signIn);
  }

  Widget _button(SocialLoginProvider provider, Future<void> Function() signIn) {
    return SocialLoginButton(
      provider: provider,
      busy: _pending == provider,
      onPressed: _loading ? null : () => _handleWithConsent(provider, signIn),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return PopScope(
      canPop: !_loading,
      child: SafeArea(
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
                  keepAll(_title),
                  semanticsLabel: _title,
                  style: AppTextStyles.title.copyWith(
                    fontWeight: AppFontWeight.heavy,
                    color: AppColors.textStrong,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                keepAll(_message),
                semanticsLabel: _message,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (error != null) ...[
                Text(
                  keepAll(error),
                  semanticsLabel: error,
                  style: AppTextStyles.small.copyWith(
                    color: AppColors.textDanger,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              _button(SocialLoginProvider.google, AuthService.signInWithGoogle),
              const SizedBox(height: AppSpacing.sm),
              _button(SocialLoginProvider.apple, AuthService.signInWithApple),
              const SizedBox(height: AppSpacing.sm),
              _button(SocialLoginProvider.kakao, AuthService.signInWithKakao),
            ],
          ),
        ),
      ),
    );
  }
}
