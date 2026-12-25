import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 하단 메뉴바 탭 첫 화면(기록·마이 식단·설정)의 제목 줄.
///
/// 고정 바(AppBar) 대신 본문 첫 줄에 두고 본문과 함께 스크롤한다. 탭 이름은
/// 메뉴바가 늘 보여 주므로 제목이 올라가도 잃는 것이 없다.
///
/// 홈 날짜 줄과 같은 상자(높이 [AppSizes.minTouch] 48)의 한가운데에 놓아,
/// 탭을 오가도, 탭 위로 연 화면(AppBar 제목)과도 제목이 같은 자리에 온다.
/// 스크롤 영역 위 여백은 홈과 같은 [AppSpacing.xxs]로 두고, 좌우는 본문과 같은
/// [AppSpacing.screenHorizontal]에 맞춘다(이 위젯은 바깥 여백을 갖지 않는다).
/// 높이는 최소값이라 글자를 키우면 늘어난다.
///
/// [trailing]은 제목 줄 오른쪽 끝에 두는 동작(마이 식단 '추가'). 탭 영역 48인
/// 글자 버튼을 넘기고, 오른쪽 끝은 본문과 같은 여백에 맞는다. 제목은 이 버튼이
/// 있어도 남은 자리가 아니라 줄 전체의 가운데다. 읽기 도구에서 제목(header)은
/// 글자만이고 [trailing]은 따로 읽힌다.
class AppPageTitle extends StatelessWidget {
  const AppPageTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style: AppTextStyles.headline.copyWith(color: AppColors.textStrong),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
      // Row 로 나란히 두면 제목이 [trailing] 폭의 절반만큼 왼쪽으로 밀린다.
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(heightFactor: 1, child: heading),
          if (trailing != null)
            Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: trailing,
            ),
        ],
      ),
    );
  }
}
