import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 뒤로 가기 버튼. AppBar `leading`과 시트 머리(`AppSheetHeader`)가 같이 쓴다.
///
/// 그림은 테마(`AppTheme`의 `actionIconTheme.backButtonIconBuilder`)가 정한다.
/// 그래서 `leading`을 지정하지 않은 AppBar의 기본 뒤로 버튼과 모양이 같다. 이
/// 위젯은 그 기본 버튼으로는 안 되는 곳에만 쓴다: 누르면 `Navigator.maybePop`이
/// 아닌 다른 일을 하거나([onPressed]), AppBar 밖(시트)에 둘 때다. 읽기 도구용
/// 이름은 어느 언어 설정에서도 '뒤로'다. 탭 영역은 `AppSizes.minTouch`(48).
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  /// 누르면 할 일. null 이면 지금 화면을 닫는다(`Navigator.maybePop`).
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // AppBar 는 `leading`이 IconButton 일 때만 가운데 정렬로 감싼다. 이 위젯은 한 겹
    // 감싼 것이라 직접 가운데에 둬야 56 칸을 다 채워 커지지 않는다.
    return Center(
      child: IconButton(
        onPressed: onPressed ?? () => Navigator.maybePop(context),
        tooltip: '뒤로',
        color: AppColors.textPrimary,
        constraints: const BoxConstraints.tightFor(
          width: AppSizes.minTouch,
          height: AppSizes.minTouch,
        ),
        icon: const BackButtonIcon(),
      ),
    );
  }
}
