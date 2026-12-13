import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'app_identity.dart';
import 'auth_service.dart';
import 'login_screen.dart';
import 'service_consent.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 로그인하지 않은 사람이 보는 첫 화면.
///
/// "로그인하기"(강조)는 [LoginScreen]으로 가고, "로그인 없이 사용하기"는 약관
/// 동의 뒤 조용히 익명 로그인한다. 게스트도 나중에 설정·백업 안내에서 계정을
/// 연결할 수 있다.
///
/// 불꽃이는 앱 시작 로딩 화면([AppLoadingScreen])과 같은 자리·크기·모양으로
/// 그린다. 런치 화면 → 로딩 화면 → 이 화면으로 넘어가도 불꽃이는 제자리에
/// 있고 글자와 버튼만 나타난다.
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
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    // 로딩 화면은 맨 아래에 불꽃이를 올리는 거리의 두 배를 비워 둔다. 버튼이
    // 홈 표시줄에 붙지 않을 만큼만 아래 칸 안에서 더 띄운다.
    final bottomGap = math.max(
      0.0,
      MediaQuery.paddingOf(context).bottom +
          AppSpacing.md -
          AppLoadingScreen.mascotLift * 2,
    );
    return Scaffold(
      // 위아래 빈 칸 비율·불꽃이·맨 아래 여백이 [AppLoadingScreen]과 같아야
      // 불꽃이가 같은 자리에 온다.
      body: Column(
        children: [
          const Spacer(),
          const FlameMascot(
            state: AppLoadingScreen.mascotState,
            height: AppSizes.launchMascotHeight,
            onLightSurface: true,
          ),
          Expanded(
            child: LayoutBuilder(
              // 글자를 크게 키운 작은 폰에서는 아래 칸이 모자라 스크롤된다.
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.screenHorizontal,
                            AppSpacing.sm,
                            AppSpacing.screenHorizontal,
                            bottomGap,
                          ),
                          child: _content(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: AppLoadingScreen.mascotLift * 2),
        ],
      ),
    );
  }

  Widget _content() {
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            appName,
            textAlign: TextAlign.center,
            style: AppTextStyles.hero.copyWith(
              fontWeight: AppFontWeight.heavy,
              color: AppColors.textStrong,
              height: AppLineHeight.tight,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          keepAll(appSubtitle),
          semanticsLabel: appSubtitle,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
        const Spacer(),
        const SizedBox(height: AppSpacing.xl),
        if (error != null) ...[
          Text(
            keepAll(error),
            semanticsLabel: error,
            textAlign: TextAlign.center,
            style: AppTextStyles.small.copyWith(color: AppColors.textDanger),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        FilledButton(
          style: AppButtonStyles.primaryCta,
          onPressed: _loading ? null : _openLogin,
          child: const Text('로그인하기'),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          style: _loading
              ? AppButtonStyles.secondaryCtaBusy
              : AppButtonStyles.secondaryCta,
          onPressed: _loading ? null : _start,
          child: _loading
              ? const SizedBox.square(
                  dimension: AppSizes.iconSm,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.brandPrimary,
                  ),
                )
              : const Text('로그인 없이 사용하기'),
        ),
      ],
    );
  }
}
