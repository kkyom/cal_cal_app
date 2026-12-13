import 'dart:async';

import 'package:flutter/material.dart';

import '../flame_status.dart';
import '../theme/theme.dart';
import 'flame_mascot.dart';

/// 앱을 켤 때 게이트(연결 확인·업데이트 확인·로그인 확인·내 정보 불러오기)가
/// 기다리는 동안 보이는 화면.
///
/// 런치 화면과 같은 `bgApp` 빈 면으로 시작하고, 기다림이 [revealDelay]를
/// 넘을 때만 불꽃이와 문구를 서서히 보인다. 1초 안에 끝나는 기다림에 스피너를
/// 띄우면 깜빡임만 남고, 게이트마다 스피너를 띄우면 짧은 기다림 네 개가 하나의
/// 긴 기다림처럼 보인다.
///
/// 게이트가 차례로 이 화면을 넘겨받아도 기다림은 하나로 센다. 다음 게이트의
/// 화면은 앞 화면이 정리되기 전(같은 프레임)에 만들어지므로, 이 화면이 하나라도
/// 떠 있는 동안에는 처음 시작한 타이머를 그대로 쓴다.
class AppLoadingScreen extends StatefulWidget {
  const AppLoadingScreen({super.key});

  /// 이보다 짧은 기다림에는 아무것도 보이지 않는다.
  static const Duration revealDelay = Duration(seconds: 1);

  /// 불꽃이·문구가 나타나는 시간.
  static const Duration fadeDuration = Duration(milliseconds: 200);

  @override
  State<AppLoadingScreen> createState() => _AppLoadingScreenState();
}

class _AppLoadingScreenState extends State<AppLoadingScreen> {
  static int _alive = 0;
  static Timer? _revealTimer;
  static final ValueNotifier<bool> _revealed = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    if (_alive++ == 0) {
      _revealed.value = false;
      _revealTimer = Timer(
        AppLoadingScreen.revealDelay,
        () => _revealed.value = true,
      );
    }
  }

  @override
  void dispose() {
    if (--_alive == 0) {
      _revealTimer?.cancel();
      _revealTimer = null;
      _revealed.value = false;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ValueListenableBuilder<bool>(
          valueListenable: _revealed,
          builder: (context, revealed, child) => AnimatedOpacity(
            opacity: revealed ? 1 : 0,
            duration: AppLoadingScreen.fadeDuration,
            child: child,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FlameMascot(
                state: FlameState.beforeRecord,
                height: AppSizes.flameMascotHeight,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '불러오는 중이에요',
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
