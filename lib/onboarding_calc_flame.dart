import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 온보딩 신체 정보 → 목표 점검 사이의 계산 연출(2026-12-19 사용자 결정).
/// 돋보기 불꽃이가 좌우로 흔들리고 그 아래 문구 한 줄을 [AppMotion.goalCalc]
/// 동안 보인 뒤 [onDone]을 부른다.
///
/// 흔들기는 사진 분석 중 불꽃이(`ScanAnalyzingFlame`)와 같은 방식이다: 몸통 바닥
/// 가운데를 축으로 ±[AppMotion.scanSwayDegrees]를 사인 곡선으로 돈다. 한 번
/// 왕복은 [AppMotion.goalCalcSway]다. 동작 줄이기면 흔들지 않고 문구만 같은
/// 시간 동안 보인다. 스피너·진행 막대는 쓰지 않는다.
class OnboardingCalcFlame extends StatefulWidget {
  const OnboardingCalcFlame({super.key, required this.onDone});

  /// 불꽃이 아래 문구.
  static const String message = '내 몸에 맞는 목표를 계산하고 있어요';

  /// 흔들리는 불꽃이(회전을 거는 [Transform]). 테스트에서 각도를 읽는다.
  @visibleForTesting
  static const Key swayKey = ValueKey('onboardingCalcFlameSway');

  /// 연출이 끝났을 때 한 번 부른다. 위젯이 그 전에 빠지면 부르지 않는다.
  final VoidCallback onDone;

  @override
  State<OnboardingCalcFlame> createState() => _OnboardingCalcFlameState();
}

class _OnboardingCalcFlameState extends State<OnboardingCalcFlame>
    with SingleTickerProviderStateMixin {
  /// 연출 시간표. 흔들기와 끝나는 때를 함께 잰다.
  ///
  /// 움직임만이 아니라 기다리는 시간이기도 해서 동작 줄이기에서도 같은 빠르기로
  /// 돈다. 기본(`normal`)이면 동작 줄이기에서 시간이 0.05배로 줄어 문구가 곧바로
  /// 사라진다.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: AppMotion.goalCalc,
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_onStatus);

  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _clock.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) widget.onDone();
  }

  /// 지금 기운 각도(라디안). 오른쪽으로 돌면 양수.
  double get _angle {
    if (_reduceMotion) return 0;
    final turns =
        _clock.value *
        AppMotion.goalCalc.inMicroseconds /
        AppMotion.goalCalcSway.inMicroseconds;
    return math.sin(turns * 2 * math.pi) *
        AppMotion.scanSwayDegrees *
        math.pi /
        180;
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _clock,
          builder: (context, child) => Transform.rotate(
            key: OnboardingCalcFlame.swayKey,
            angle: _angle,
            alignment: FlameMagnifier.bodyBottomAlignment,
            child: child,
          ),
          child: const FlameMagnifier(
            height: AppSizes.goalCalcMascotHeight,
            onLightSurface: true,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          liveRegion: true,
          label: OnboardingCalcFlame.message,
          child: ExcludeSemantics(
            child: Text(
              keepAll(OnboardingCalcFlame.message),
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyStrong.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
