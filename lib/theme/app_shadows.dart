import 'package:flutter/painting.dart';

/// 그림자 토큰. 앱은 평면이라 그림자를 쓰지 않는다(DESIGN_RULES 0절 5).
/// 예외는 내용 위에 뜬 하단 메뉴바와 기록 버튼 둘뿐이다: 밑으로 흰 카드가
/// 지나가서 1px 선만으로는 경계가 흐려진다. 다른 곳에 쓰지 않고, 화면 코드에
/// `BoxShadow` 를 직접 쓰지도 않는다. Figma 12절 D(177:3772).
abstract final class AppShadows {
  /// 하단 메뉴바(흰 알약). 검정 5%·8%.
  static const List<BoxShadow> floatingBar = [
    BoxShadow(color: Color(0x0D000000), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x14000000), offset: Offset(0, 4), blurRadius: 14),
  ];

  /// 메뉴바 위 기록 버튼(주황 원). 검정 6%·12%.
  static const List<BoxShadow> floatingButton = [
    BoxShadow(color: Color(0x0F000000), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x1F000000), offset: Offset(0, 4), blurRadius: 12),
  ];
}
