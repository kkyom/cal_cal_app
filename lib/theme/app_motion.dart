import 'package:flutter/animation.dart';

/// 움직임 토큰. 기록 직후 연출(`lib/record_reveal.dart`)의 시간표와 곡선, 그리고
/// 기록 버튼 메뉴가 펼쳐지는 움직임이다. 연출의 시점은 홈이 보인 순간(0)부터
/// 잰다. 화면 코드에 시간·곡선 숫자를 쓰지 않고 이 값을 쓴다. 끝나지 않는
/// 애니메이션은 두지 않는다.
abstract final class AppMotion {
  // --- 기록 버튼 메뉴(`lib/widgets/record_menu.dart`) ---

  /// 기록 버튼(+)을 누른 뒤 선택지가 모두 올라오기까지. 접을 때도 같고, 그동안
  /// + 가 × 로 돈다. Figma 변수 없음.
  static const Duration recordMenu = Duration(milliseconds: 220);

  /// 위 길이 중 선택지들이 차례로 출발하는 데 쓰는 몫(0~1). 버튼에 가까운 것이
  /// 먼저 출발한다. Figma 변수 없음.
  static const double recordMenuStagger = 0.3;

  /// 선택지 하나가 올라오는 거리. Figma 변수 없음.
  static const double recordMenuRise = 12;

  // --- 전체 연출 시간표 ---

  /// 0~300: 검색·사진 화면이 닫히는 전환 동안 이전 값을 그대로 둔다. Figma 변수 없음.
  static const Duration revealDelay = Duration(milliseconds: 300);

  /// 먹은 칼로리 카운트업과 탄단지 막대 한 줄의 길이. Figma 변수 없음.
  static const Duration countUp = Duration(milliseconds: 700);

  /// 탄 → 단 → 지 막대가 차례로 출발하는 간격. Figma 변수 없음.
  static const Duration macroStagger = Duration(milliseconds: 60);

  /// 불꽃이 전환이 시작하는 시점. Figma 변수 없음.
  static const Duration mascotStart = Duration(milliseconds: 550);

  /// 불꽃이 몸통이 다른 상태로 바뀌는 길이(이 끝이 "몸이 다 커진 순간"). Figma 변수 없음.
  static const Duration mascotMorph = Duration(milliseconds: 600);

  /// 달성 전환에서 몸이 다 큰 뒤 깃발이 솟아 꽂히는 길이. Figma 변수 없음.
  static const Duration flagRise = Duration(milliseconds: 250);

  /// 달성이 될 때 깃발이 꽂히는 순간부터 불꽃이 몸에서 튄 불티가 사라지기까지. Figma 변수 없음.
  static const Duration sparks = Duration(milliseconds: 550);

  /// 불티가 끝날 때까지 아래로 떨어지는 거리(136×120 상자 단위, p² 에 비례). Figma 변수 없음.
  static const double sparkFall = 10;

  /// 불티 반지름이 끝날 때 줄어드는 비율(r × (1 − 0.5p)). Figma 변수 없음.
  static const double sparkShrink = 0.5;

  /// 불티가 퍼져 나가는 곡선. Figma 변수 없음.
  static const Curve sparkSpread = Curves.easeOutCubic;

  /// 달성에서 벗어날 때 깃발이 내려가는 길이(몸통은 그 뒤에 변한다). Figma 변수 없음.
  static const Duration flagLower = Duration(milliseconds: 200);

  /// 이전 얼굴이 사라지는 길이. 새 얼굴은 그 절반 뒤에 같은 길이로 나타난다. Figma 변수 없음.
  static const Duration mascotFaceFade = Duration(milliseconds: 300);

  /// 기록 전 Zzz·쿠션, 어제도 기록 없음 달력 소품이 사라지는 길이. Figma 변수 없음.
  static const Duration mascotPropOut = Duration(milliseconds: 300);

  /// 상태가 그대로인 기록의 "꿀꺽"(세로 1 → 0.94 → 1.04 → 1). Figma 변수 없음.
  static const Duration gulp = Duration(milliseconds: 300);

  /// "꿀꺽"의 눌린·늘어난 세로 배율. Figma 변수 없음.
  static const double gulpSquash = 0.94;
  static const double gulpStretch = 1.04;

  /// 말풍선 문구를 바꾸는 시점. 그때까지는 이전 문구를 보여 준다. Figma 변수 없음.
  static const Duration bubbleSwap = Duration(milliseconds: 1150);

  /// 새 말풍선이 튀어나오는 길이와 시작 크기(→ 1). Figma 변수 없음.
  static const Duration bubblePop = Duration(milliseconds: 250);
  static const double bubblePopFromScale = 0.92;

  /// 주간 줄 그날 칸의 불꽃 표시가 바뀌는 시점과 길이. 달성이 되는 기록은
  /// 깃발이 꽂히는 순간으로 미뤄 햅틱과 함께 온다. Figma 변수 없음.
  static const Duration weekMarkStart = Duration(milliseconds: 1300);
  static const Duration weekMarkChange = Duration(milliseconds: 350);

  // --- 조용한 연출(수정·삭제로 값이 줄 때) ---

  /// 지연 없이 숫자·막대·불꽃이를 한꺼번에 옮기는 길이. Figma 변수 없음.
  static const Duration quiet = Duration(milliseconds: 400);

  // --- 곡선 ---

  /// 숫자·막대·조용한 연출. 넘치지 않고 끝에서 느려진다. Figma 변수 없음.
  static const Curve settle = Curves.easeOutCubic;

  /// 커지는 불꽃이·깃발·주간 칸 팝. 살짝 넘쳤다 돌아온다. Figma 변수 없음.
  static const Curve grow = Curves.easeOutBack;

  /// 기우뚱한 넘음 모양이 한 번 되흔들리고 멈춘다. Figma 변수 없음.
  static const Curve wobble = Cubic(0.34, 1.56, 0.64, 1);

  /// 사라지는 얼굴·소품(점점 빨리) / 나타나는 얼굴·소품(점점 느리게). Figma 변수 없음.
  static const Curve fadeOut = Curves.easeIn;
  static const Curve fadeIn = Curves.easeOut;

  /// "꿀꺽" 한 구간. Figma 변수 없음.
  static const Curve gulpStep = Curves.easeInOut;
}
