import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 하단 메뉴바 탭 첫 화면(캘린더·마이 식단·설정)의 제목 줄.
///
/// 고정 바(AppBar) 대신 본문 첫 줄에 두고 본문과 함께 스크롤한다. 탭 이름은
/// 메뉴바가 늘 보여 주므로 제목이 올라가도 잃는 것이 없다.
///
/// 홈 날짜 줄과 같은 상자(높이 [AppSizes.minTouch] 48)의 세로 가운데에 놓아,
/// 탭을 오가도 첫 줄이 같은 자리에 온다. 스크롤 영역 위 여백은 홈과 같은
/// [AppSpacing.xxs]로 두고, 좌우는 본문과 같은 [AppSpacing.screenHorizontal]에
/// 맞춘다(이 위젯은 바깥 여백을 갖지 않는다). 높이는 최소값이라 글자를 키우면
/// 늘어난다.
class AppPageTitle extends StatelessWidget {
  const AppPageTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: AppTextStyles.headline.copyWith(
              color: AppColors.textStrong,
            ),
          ),
        ),
      ),
    );
  }
}
