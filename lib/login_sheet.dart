import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'auth_service.dart';
import 'service_consent.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

const String _title = '어떤 계정으로 로그인할까요?';
const String _message = '쓰던 계정이면 기록을 그대로 불러와요';

/// 로그인 함수. 계정 창에서 돌아온 순간 [onProviderDone]을 부른다.
typedef _SignIn = Future<void> Function({VoidCallback? onProviderDone});

/// 웰컴 화면의 "로그인하기"가 여는 로그인 시트. 화면을 넘기지 않고 웰컴 위로
/// 올라와 Google / Apple / Kakao 중 하나로 로그인한다. 처음이면 계정이 새로
/// 생기고, 쓰던 계정이면 기록을 불러온다.
///
/// 로그인 중에는 뒤로 가기·바깥 누르기로 닫히지 않는다. 계정 창에서 돌아오면
/// 바로 로딩 화면([appLoadingRoute])으로 덮고, 성공하면 시트와 함께 걷는다(그
/// 밑에서 AuthGate가 홈으로 바꾼다). 실패하면 로딩 화면만 걷어 시트에 오류를
/// 보인다.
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
  /// 로그인 중인 수단. 그 버튼을 포함해 모든 버튼의 누름만 막는다(글자·색 그대로).
  SocialLoginProvider? _pending;
  String? _error;

  bool get _loading => _pending != null;

  Future<void> _handle(SocialLoginProvider provider, _SignIn signIn) async {
    if (_loading) return;
    setState(() {
      _pending = provider;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final sheet = ModalRoute.of(context);
    Route<void>? loading;
    void removeLoading() {
      final route = loading;
      if (route != null && route.isActive) navigator.removeRoute(route);
      loading = null;
    }

    // 로그인 뒤 첫 홈이 불꽃이 안내를 다시 띄운다. 쓰던 계정이어도 화면이
    // 바뀌었을 수 있다. 실패·취소면 아래에서 지운다.
    AuthService.markSheetSignIn();
    try {
      // 카카오톡처럼 앱 밖으로 나갔다 돌아오는 흐름을 끊지 않는다.
      // 취소 후 Future가 안 끝나는 경우에만 타임아웃으로 처리 중 상태를 푼다.
      await signIn(
        // 계정 창에서 돌아왔다. 남은 일(Firebase 로그인, 기록 불러오기)은 버튼
        // 스피너가 아니라 로딩 화면으로 기다린다.
        onProviderDone: () {
          if (!mounted || loading != null) return;
          navigator.push(loading = appLoadingRoute());
        },
      ).timeout(const Duration(seconds: 90));
      // 성공 시 AuthGate가 authStateChanges를 통해 홈으로 바꾼다. 이 시트는
      // 웰컴 화면 위에 떠 있으므로 걷어내야 홈이 보인다. 로딩 화면이 덮고 있으면
      // 시트를 그 밑에서 조용히 빼고 로딩 화면을 걷는다(밑의 게이트가 같은 로딩
      // 화면이나 홈을 이미 그리고 있다).
      if (loading != null && sheet != null && sheet.isActive) {
        navigator.removeRoute(sheet);
        removeLoading();
      } else {
        removeLoading();
        if (mounted) navigator.popUntil((route) => route.isFirst);
      }
    } on TimeoutException {
      AuthService.clearSheetSignIn();
      removeLoading();
      if (!mounted) return;
      setState(() => _error = '로그인이 너무 오래 걸려요. 다시 시도해 주세요.');
      debugPrint('로그인 타임아웃');
    } catch (e) {
      AuthService.clearSheetSignIn();
      removeLoading();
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
    _SignIn signIn,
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

  Widget _button(SocialLoginProvider provider, _SignIn signIn) {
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
