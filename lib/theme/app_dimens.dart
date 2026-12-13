/// 간격 토큰(4 배수). 새로 짜는 레이아웃은 이 값으로 간격을 맞춘다.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  /// 화면 좌우 기본 여백.
  static const double screenHorizontal = 20;
}

/// 모서리 반경 토큰. `BorderRadius.circular(AppRadius.lg)` 처럼 쓴다.
abstract final class AppRadius {
  /// 4 — 얇은 색 막대.
  static const double xs = 4;

  /// 8 — 작은 썸네일·태그.
  static const double sm = 8;

  /// 12 — 입력창, 칩, 작은 타일, 대화창 안 버튼.
  static const double md = 12;

  /// 16 — 카드, 목록 행, 주요 버튼.
  static const double lg = 16;

  /// 24 — 큰 카드, 대화창, 바텀시트 윗모서리.
  static const double xl = 24;

  /// 알약·원형(높이의 절반을 넘으면 완전히 둥글다).
  static const double pill = 999;
}

/// 크기 토큰.
abstract final class AppSizes {
  /// 탭 대상 최소 크기(Material 권장). 아이콘 버튼·알약 버튼도 이 높이를 지킨다.
  static const double minTouch = 48;

  /// 공간이 정말 부족할 때 허용하는 하한(iOS HIG 44pt). 이보다 작게 두지 않는다.
  static const double minTouchCompact = 44;

  /// 화면 하단 주요 동작 버튼 높이.
  static const double primaryButtonHeight = 52;

  /// 입력창(`AppTextField`) 칸 높이. Figma Input Field.
  static const double inputHeight = 56;

  /// 토스트 최소 높이. Figma Toast.
  static const double toastMinHeight = 52;

  /// 하단 메뉴바 칸의 최소 높이(안전 영역·윗선 제외). Figma Tab Item.
  /// 글자를 키우면 레이블 높이만큼 늘어난다(`AppTabBar.heightFor`).
  static const double tabBarItemMinHeight = 64;

  /// 하단 메뉴바 칸의 알약(선택 표시·가운데 기록 칸) 크기. Figma Tab Item Indicator.
  static const double tabIndicatorWidth = 56;
  static const double tabIndicatorHeight = 32;

  /// 기록 방법 시트의 선택지 한 줄 최소 높이. Figma Sheet Option v2.
  static const double sheetOptionMinHeight = 76;

  /// 아이콘 크기.
  /// 16 — 13 글자 옆 안내 아이콘(입력창 오류 줄).
  static const double iconXs = 16;
  static const double iconSm = 18;
  static const double iconMd = 22;
  static const double iconLg = 26;

  /// 24 — 하단 메뉴바·기록 시트처럼 Material 기본 크기 아이콘.
  static const double iconNav = 24;
}
