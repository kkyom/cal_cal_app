import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'app_identity.dart';
import 'auth_service.dart';
import 'login_sheet.dart';
import 'service_consent.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 로그인하지 않은 사람이 보는 첫 화면.
///
/// "로그인하기"(강조)는 하단 로그인 시트([showLoginSheet])를 올리고, "로그인 없이 사용하기"는 약관
/// 동의 뒤 조용히 익명 로그인한다. 게스트도 나중에 설정·백업 안내에서 계정을
/// 연결할 수 있다.
///
/// 맨 위 그림은 식탁에 모인 불꽃이들([FlameDiner])이다. 화면 폭(최대 420)에
/// 맞춰 그리고, 그림·제목 묶음과 버튼 사이 빈칸은 위 빈칸의 절반이다.
///
/// 처음 그려질 때 등장 연출([AppMotion.welcomeIntro])이 돈다. 앞 화면인 앱
/// 시작 로딩 화면([AppLoadingScreen])의 불꽃이가 같은 자리·크기에서 작아지며
/// 식탁 뒤 주인공 자리로 가고, 식탁·손님·숟가락이 차례로 나타난 뒤 글자와
/// 버튼이 떠오른다.
/// 동작 줄이기가 켜져 있으면 다 모인 그림부터 보인다.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  bool _loading = false;
  String? _error;

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: AppMotion.welcomeIntro,
  );
  bool _introStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_introStarted) return;
    _introStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_loading) return;
    final agreed = await showServiceConsentDialog(context);
    if (!agreed || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    // 버튼 스피너 대신 앱을 켤 때와 같은 로딩 화면으로 기다린다. 로그인이 되면
    // 밑에서 AuthGate가 이 화면을 홈 준비 화면으로 바꾸므로(이 State 는 사라진다)
    // Navigator 를 미리 잡아 두고 걷는다.
    final navigator = Navigator.of(context);
    final loading = appLoadingRoute();
    navigator.push(loading);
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
      if (loading.isActive) navigator.removeRoute(loading);
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openLogin() {
    if (_loading) return;
    showLoginSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(
        // 글자를 크게 키운 작은 폰에서는 칸이 모자라 스크롤된다.
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: safe.top + AppSpacing.md,
                      bottom: safe.bottom + AppSpacing.md,
                    ),
                    child: _content(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(flex: 2),
        FlameDiner(
          intro: _intro,
          introFrom: AppLoadingScreen.mascotRectFor(MediaQuery.sizeOf(context)),
        ),
        const SizedBox(height: AppSpacing.md),
        _rising(_title()),
        const Spacer(),
        const SizedBox(height: AppSpacing.xl),
        _rising(_actions(error)),
      ],
    );
  }

  /// 등장 연출 끝 무렵 아래에서 떠오르며 나타나는 글자·버튼 묶음.
  Widget _rising(Widget child) {
    return AnimatedBuilder(
      animation: _intro,
      builder: (context, child) {
        final ms = _intro.value * AppMotion.welcomeIntro.inMilliseconds;
        final p =
            ((ms - AppMotion.welcomeTextStart.inMilliseconds) /
                    AppMotion.welcomeTextFade.inMilliseconds)
                .clamp(0.0, 1.0);
        return Opacity(
          opacity: AppMotion.fadeIn.transform(p),
          child: Transform.translate(
            offset: Offset(
              0,
              AppMotion.welcomeTextRise * (1 - AppMotion.settle.transform(p)),
            ),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
        ),
        child: child,
      ),
    );
  }

  Widget _title() {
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
      ],
    );
  }

  Widget _actions(String? error) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          style: AppButtonStyles.primaryCtaNight,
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
