import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../flame_status.dart';
import '../theme/theme.dart';
import 'flame_mascot.dart';

/// 앱을 켤 때 게이트(연결 확인·업데이트 확인·로그인 확인·내 정보 불러오기)가
/// 기다리는 동안 보이는 화면.
///
/// 런치 화면(iOS `LaunchScreen.storyboard`)과 같은 자리·같은 크기로 불꽃이를
/// 처음부터 그린다. 런치 화면의 불꽃이 그림이 이 화면의 불꽃이로 그대로
/// 이어져야 넘어갈 때 깜빡이거나 움직이지 않는다. 모양([mascotState])이나
/// 높이([AppSizes.launchMascotHeight])를 바꾸면 런치 화면 그림도 다시 만들고
/// (`tool/launch_flame/render.dart`), 스토리보드의 세로 가운데 맞춤 값도
/// [mascotLift]에 맞춘다.
///
/// 문구는 기다림이 [revealDelay]를 넘을 때만 서서히 보인다. 1초 안에 끝나는
/// 기다림에 문구나 스피너를 띄우면 깜빡임만 남고, 게이트마다 띄우면 짧은 기다림
/// 네 개가 하나의 긴 기다림처럼 보인다.
///
/// 게이트가 차례로 이 화면을 넘겨받아도 기다림은 하나로 센다. 다음 게이트의
/// 화면은 앞 화면이 정리되기 전(같은 프레임)에 만들어지므로, 이 화면이 하나라도
/// 떠 있는 동안에는 처음 시작한 타이머를 그대로 쓴다.
class AppLoadingScreen extends StatefulWidget {
  const AppLoadingScreen({super.key});

  /// 런치 화면과 이 화면의 불꽃이 모양. 소품 없이 깨어서 웃는 모양으로, 앱
  /// 아이콘의 불꽃이와 같은 얼굴이다. 오늘 기록 상태와는 관계없다.
  static const FlameState mascotState = FlameState.growing;

  /// 불꽃이 상자를 화면 가운데보다 올리는 거리. 몸통이 상자 바닥에 붙어 있어,
  /// 이만큼 올려야 몸통이 화면 한가운데 온다. iOS 런치 화면은 그림의 세로
  /// 가운데 맞춤 값(`constant`)을 이 값의 음수로 둔다.
  static double get mascotLift =>
      FlameMascot.bodyCenterOffset(mascotState, AppSizes.launchMascotHeight);

  /// 크기가 [screen]인 화면에서 이 화면의 불꽃이 상자가 놓이는 자리(화면 좌표).
  /// 위아래 빈 칸이 같고 맨 아래에 [mascotLift]의 두 배를 더 두는 배치를 그대로
  /// 계산한다. 웰컴 등장 연출이 이 자리에서 불꽃이를 출발시킨다.
  static Rect mascotRectFor(Size screen) {
    const height = AppSizes.launchMascotHeight;
    const width = height * FlameMascot.aspectRatio;
    return Rect.fromLTWH(
      (screen.width - width) / 2,
      (screen.height - height - mascotLift * 2) / 2,
      width,
      height,
    );
  }

  /// 이보다 짧은 기다림에는 문구가 보이지 않는다(불꽃이는 처음부터 보인다).
  static const Duration revealDelay = Duration(seconds: 1);

  /// 문구가 나타나는 시간. 문구가 다음 것으로 바뀔 때도 같은 시간으로 엇갈린다.
  static const Duration fadeDuration = Duration(milliseconds: 200);

  /// 기다리는 동안 돌려 쓰는 문구. 기다림마다 아무 문구에서 시작해
  /// [copyInterval]마다 다음 문구로 넘어가고, 끝까지 가면 처음으로 돌아간다.
  static const List<String> copies = ['불꽃이가 장작 챙기는 중이에요', '불꽃이가 기록장 펼치는 중이에요'];

  /// 문구 하나가 머무는 시간. 한 문장을 다 읽을 만큼은 둔다.
  static const Duration copyInterval = Duration(milliseconds: 2500);

  @override
  State<AppLoadingScreen> createState() => _AppLoadingScreenState();
}

/// 로그인 처리 중에 화면 전체를 덮는 [AppLoadingScreen] route.
///
/// 웰컴에서 "로그인 없이 사용하기"를 누른 직후, 또는 Google·Apple·카카오 창에서
/// 돌아온 직후에 올린다. 버튼 안 스피너를 보며 기다리는 대신 앱을 켤 때와 같은
/// 불꽃이 화면이 바로 보이고, 로그인이 끝나 홈이 준비될 때까지 그 화면이 그대로
/// 이어진다(뒤에서 게이트가 같은 화면을 넘겨받아 기다림을 하나로 센다).
///
/// 움직임 없이 바로 뜨고 바로 걷힌다. 뒤로 가기로 닫히지 않으므로, 올린 쪽이
/// 로그인이 끝나거나 실패했을 때 `Navigator.removeRoute`로 걷는다.
Route<void> appLoadingRoute() => PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) =>
          const PopScope(canPop: false, child: AppLoadingScreen()),
    );

class _AppLoadingScreenState extends State<AppLoadingScreen> {
  static int _alive = 0;
  static Timer? _revealTimer;
  static final ValueNotifier<bool> _revealed = ValueNotifier(false);
  static Timer? _copyTimer;
  static final ValueNotifier<int> _copy = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    if (_alive++ == 0) {
      _revealed.value = false;
      _copy.value = math.Random().nextInt(AppLoadingScreen.copies.length);
      _revealTimer = Timer(AppLoadingScreen.revealDelay, () {
        _revealed.value = true;
        _copyTimer = Timer.periodic(
          AppLoadingScreen.copyInterval,
          (_) =>
              _copy.value = (_copy.value + 1) % AppLoadingScreen.copies.length,
        );
      });
    }
  }

  @override
  void dispose() {
    if (--_alive == 0) {
      _revealTimer?.cancel();
      _revealTimer = null;
      _copyTimer?.cancel();
      _copyTimer = null;
      _revealed.value = false;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 위아래 빈 칸이 같은 비율이고 맨 아래에 올리는 거리의 두 배를 더 두어,
      // 불꽃이 상자가 [mascotLift]만큼 위로 가고 몸통이 화면 한가운데 온다.
      // 문구는 아래 칸에 두어, 나타나도 불꽃이를 밀지 않는다.
      body: Column(
        children: [
          const Spacer(),
          const FlameMascot(
            state: AppLoadingScreen.mascotState,
            height: AppSizes.launchMascotHeight,
            onLightSurface: true,
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.sm,
                  AppSpacing.screenHorizontal,
                  0,
                ),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _revealed,
                  builder: (context, revealed, child) => AnimatedOpacity(
                    opacity: revealed ? 1 : 0,
                    duration: AppLoadingScreen.fadeDuration,
                    child: child,
                  ),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _copy,
                    builder: (context, index, _) {
                      final copy = AppLoadingScreen.copies[index];
                      return AnimatedSwitcher(
                        duration: AppLoadingScreen.fadeDuration,
                        child: Text(
                          copy,
                          key: ValueKey(copy),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.small.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      );
                    },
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
}
