import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'app_identity.dart';
import 'auth_service.dart';
import 'login_screen.dart';
import 'service_consent.dart';
import 'theme/theme.dart';

/// 앱 최초 진입 화면. 로그인 없이 "시작하기" 한 번으로 바로 기록을 해볼 수 있게
/// 한다(약관 동의 뒤 조용히 익명 로그인). 이미 계정이 있는 사람은 아래 링크로
/// [LoginScreen]에 들어가 기존 기록을 불러온다.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _start() async {
    if (_loading) return;
    final agreed = await showServiceConsentDialog(context);
    if (!agreed || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // 동의 전에는 Analytics 수집이 꺼져 있다. 시작 이벤트가 버려지지 않게 먼저 켠다.
      await AnalyticsService.enableCollection();
      unawaited(AnalyticsService.logWelcomeStart());
      await AuthService.signInAsGuest().timeout(const Duration(seconds: 30));
      // 성공 시 AuthGate가 authStateChanges를 통해 대시보드로 전환한다.
    } catch (e) {
      debugPrint('게스트 시작 실패: $e');
      if (!mounted) return;
      setState(() => _error = '시작하지 못했어요. 네트워크 상태를 확인하고 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openLogin() {
    if (_loading) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                          '사진 한 장으로 오늘 먹은 걸 기록해 보세요',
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
                        SizedBox(
                          height: 54,
                          child: ElevatedButton(
                            onPressed: _loading ? null : _start,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.brandPrimary,
                              foregroundColor: Colors.white,
                              // 비활성은 처리 중일 때뿐이라 색을 유지한다(안에 스피너).
                              disabledBackgroundColor: AppColors.brandPrimary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    '시작하기',
                                    style: TextStyle(
                                      fontSize: AppFontSize.body,
                                      fontWeight: AppFontWeight.heavy,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _loading ? null : _openLogin,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.black54,
                          ),
                          child: const Text(
                            '이미 계정이 있어요',
                            style: TextStyle(
                              fontSize: AppFontSize.body,
                              fontWeight: AppFontWeight.semibold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16, top: 12),
                    child: LegalLinksFooter(prefix: '시작 전 '),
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
