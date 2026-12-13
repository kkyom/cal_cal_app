import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'app_identity.dart';
import 'auth_service.dart';
import 'service_consent.dart';
import 'theme/theme.dart';

/// 이미 계정이 있는 사람이 웰컴 화면에서 들어오는 로그인 화면.
/// Google / Apple / Kakao 중 하나로 로그인해 기존 기록을 불러온다.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _handle(Future<void> Function() signIn) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // 카카오톡처럼 앱 밖으로 나갔다 돌아오는 흐름을 끊지 않는다.
      // 취소 후 Future가 안 끝나는 경우에만 타임아웃으로 스피너를 해제한다.
      await signIn().timeout(const Duration(seconds: 90));
      // 성공 시 AuthGate가 authStateChanges를 통해 대시보드로 전환한다. 이 화면은
      // 웰컴 화면 위에 push 돼 있으므로 걷어내야 대시보드가 보인다.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on TimeoutException {
      if (!mounted) return;
      setState(() => _error = '로그인 시간이 초과되었습니다. 다시 시도해 주세요.');
      debugPrint('로그인 타임아웃');
    } catch (e) {
      if (!mounted) return;
      if (!AuthService.isCanceled(e)) {
        setState(() => _error = '로그인에 실패했습니다. 다시 시도해 주세요.');
        debugPrint('로그인 실패: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleWithConsent(Future<void> Function() signIn) async {
    if (_loading) return;
    final agreed = await showServiceConsentDialog(context);
    if (!agreed || !mounted) return;
    // 동의 전에는 Analytics 수집이 꺼져 있다. 로그인·가입 이벤트가 버려지지
    // 않도록 로그인 요청 전에 켠다.
    await AnalyticsService.enableCollection();
    if (!mounted) return;
    await _handle(signIn);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          size: 64,
                          color: AppColors.brandPrimary,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          '$appName\n$appTagline',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: AppFontSize.display,
                            fontWeight: AppFontWeight.heavy,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          '로그인하면 이전에 쓰던 기록을\n그대로 불러와요',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 40),
                        if (_error != null) ...[
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: AppFontSize.small,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        _LoginButton(
                          label: 'Google로 로그인',
                          icon: Icons.g_mobiledata_rounded,
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black87,
                          borderColor: AppColors.borderStrong,
                          loading: _loading,
                          onPressed: () =>
                              _handleWithConsent(AuthService.signInWithGoogle),
                        ),
                        const SizedBox(height: 12),
                        _LoginButton(
                          label: 'Apple로 로그인',
                          icon: Icons.apple,
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          loading: _loading,
                          onPressed: () =>
                              _handleWithConsent(AuthService.signInWithApple),
                        ),
                        const SizedBox(height: 12),
                        _LoginButton(
                          label: '카카오로 로그인',
                          icon: Icons.chat_bubble_rounded,
                          backgroundColor: AppColors.kakaoYellow,
                          foregroundColor: Colors.black87,
                          loading: _loading,
                          onPressed: () =>
                              _handleWithConsent(AuthService.signInWithKakao),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16, top: 12),
                    child: LegalLinksFooter(prefix: '로그인 전 '),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final bool loading;
  final VoidCallback onPressed;

  const _LoginButton({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSizes.primaryButtonHeight,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          elevation: 0,
          // 비활성은 처리 중일 때뿐이라 색을 유지한다(안에 스피너).
          disabledBackgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            side: borderColor != null
                ? BorderSide(color: borderColor!)
                : BorderSide.none,
          ),
        ),
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(foregroundColor),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22),
                  const SizedBox(width: 8),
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
