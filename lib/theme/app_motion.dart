import 'package:flutter/animation.dart';

/// 움직임 토큰. 화면 코드에 시간·곡선 숫자를 쓰지 않고 이 값을 쓴다. 끝나지
/// 않는 애니메이션은 두지 않는다(예외: 사진 인식 분석 중 흔들기). 연출마다 구역을 나누고, 구역 주석에 어느
/// 파일의 연출인지와 시간을 어디서부터 재는지 적는다.
abstract final class AppMotion {
  // --- 불꽃이 안내(`lib/widgets/home_guide.dart`) ---

  /// 덮개가 깔리는 시간이자, 단계가 바뀔 때 구멍이 다음 자리로 옮겨 가고
  /// 말풍선이 바뀌는 시간. Figma 변수 없음.
  static const Duration guide = Duration(milliseconds: 220);

  // --- 기록 버튼 메뉴(`lib/widgets/record_menu.dart`) ---

  /// 기록 버튼(+)을 누른 뒤 선택지가 모두 올라오기까지. 접을 때도 같다.
  /// Figma 변수 없음.
  static const Duration recordMenu = Duration(milliseconds: 220);

  /// 위 길이 중 선택지들이 차례로 출발하는 데 쓰는 몫(0~1). 버튼에 가까운 것이
  /// 먼저 출발한다. Figma 변수 없음.
  static const double recordMenuStagger = 0.3;

  /// 선택지 하나가 올라오는 거리. Figma 변수 없음.
  static const double recordMenuRise = 12;

  /// 메뉴를 펼칠 때 + 가 시계 방향으로 도는 양(바퀴, 135도)과 그 시간·곡선. 면
  /// 색도 같은 값으로 함께 옮겨 간다. 접을 때는 거꾸로 돈다. + 는 90도마다 같은
  /// 모양이라 45도의 홀수 배에서 멈춰야 × 가 된다. 시간·곡선은 참고 영상을
  /// 프레임마다 재서 맞췄다(2026-12-25 사용자 결정). Figma 변수 없음.
  static const double recordButtonTurns = 0.375;
  static const Duration recordButtonTurn = Duration(milliseconds: 300);
  static const Curve recordButtonTurnCurve = Cubic(0.25, 0.2, 0.3, 1);

  /// 기록 버튼(+)이 숨는 탭(설정)을 오갈 때 버튼이 사라지고 나타나는 크기.
  /// 이 크기와 투명 사이에서 [recordMenu] 동안 커지며 나타나고, 거꾸로
  /// 줄며 사라진다(`lib/widgets/app_tab_bar.dart`). Figma 변수 없음.
  static const double recordButtonHiddenScale = 0.8;

  // --- 하단 메뉴바 선택 알약(`lib/widgets/app_tab_bar.dart`) ---
  // 알약은 시간표가 아니라 스프링으로 움직인다. 끄는 동안 목표(손가락 자리)가
  // 계속 바뀌어도 그때의 빠르기를 이어받아 끊기지 않는다. 빠르기는 칸/초다.

  /// 알약이 다른 칸으로 옮겨 가는 스프링. SwiftUI
  /// `spring(duration: 0.4, bounce: 0.25)` 와 같다: 한 칸 옮기면 약 0.5초에
  /// 멈추고, 끝에서 칸 폭의 3%쯤 넘쳤다 돌아온다. Figma 변수 없음.
  static final SpringDescription tabIndicatorSpring =
      SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 400),
    bounce: 0.25,
  );

  /// 알약이 늘어나는 정도(0~1)가 빠르기에 따라 차는 눈금: 1 − e^(−빠르기/이 값).
  /// 한 칸 옮길 때 가장 빠른 순간이 약 7칸/초(정도 0.6), 세 칸이면 약 21칸/초
  /// (0.9)다. Figma 변수 없음.
  static const double tabStretchSpeed = 8;

  /// 정도가 1일 때 알약이 가로로 늘어나는 몫(칸 폭 대비)과 세로로 얇아지는 몫.
  /// Figma 변수 없음.
  static const double tabStretch = 0.35;
  static const double tabSquash = 0.1;

  /// 길게 누르거나 옆으로 끌 때 알약이 바 테두리까지 부풀어 오르는 시간. 놓으면
  /// 같은 시간에 가라앉는다. Figma 변수 없음.
  static const Duration tabLift = Duration(milliseconds: 180);

  /// 부푼 알약 밑 칸의 아이콘·글자가 커지는 배율. Figma 변수 없음.
  static const double tabMagnify = 1.12;

  /// 바를 누르는 동안 바 전체가 커지는 배율(누른 칸에는 아무 표시도 없다. Meta
  /// Muse 앱 참고, 2026-12-16 사용자 결정). 손가락이 닿으면 [tabPressIn] 동안
  /// 커지고, 뗄 때까지 그대로 있다가 [tabPressRelease] 동안 돌아온다. Figma 변수 없음.
  static const double tabPressScale = 1.04;
  static const Duration tabPressIn = Duration(milliseconds: 100);
  static const Duration tabPressRelease = Duration(milliseconds: 150);

  // --- 사진 인식 분석 중(`lib/scan_source_widgets.dart` `ScanAnalyzingFlame`) ---
  // 분석 중 화면이 보인 순간(0)부터 잰다. 흔들기는 앱에서 하나뿐인 끝나지 않는
  // 움직임이다(2026-12-16 사용자 결정). 분석이 끝나 화면이 바뀌면 함께 멈춘다.

  /// 카메라 불꽃이가 몸통 바닥 가운데를 축으로 왼쪽·오른쪽으로 한 번 왕복하는
  /// 시간과 가장 기운 각도(도). Figma 24절 342:840.
  static const Duration scanSway = Duration(milliseconds: 1400);
  static const double scanSwayDegrees = 7;

  /// 단계 문구가 다음 줄로 넘어가는 간격(2026-12-16 사용자가 기기에서 보고 정함).
  /// 마지막 줄에 닿는 때: 음식 분석(네 줄)은 5.4초, 영양성분표(세 줄)는 4초.
  /// 근거: 보조 줄 "보통 5초 정도 걸려요"와 같은 무렵 끝줄에 닿게 했다(2026-12-15
  /// 서버 기록의 음식 분석 한 번은 2.2~2.8초, 앱에서 사진 올리기·콜드 스타트까지
  /// 더하면 체감 약 5초). 분석이 빨라지거나 느려지면(Gemini 설정 배포 등) 기기에서
  /// 다시 재서 이 값과 보조 줄 문구를 함께 맞춘다. Figma 변수 없음.
  static const Duration scanCopyStepFood = Duration(milliseconds: 1800);
  static const Duration scanCopyStepLabel = Duration(milliseconds: 2000);

  /// 단계 문구가 바뀔 때 이전 줄이 사라지고 새 줄이 나타나는 시간. Figma 변수 없음.
  static const Duration scanCopyFade = Duration(milliseconds: 200);

  // --- 온보딩 목표 계산 연출(`lib/onboarding_calc_flame.dart` `OnboardingCalcFlame`) ---
  // 신체 정보 '다음'을 누른 순간(0)부터 잰다. 신체 정보가 지난 계산 때와 다를
  // 때만 보인다. 각도는 사진 분석 흔들기와 같은 [scanSwayDegrees]다.

  /// 계산 연출을 보여 주는 시간. 끝나면 목표 점검으로 넘어간다. 동작 줄이기에서도
  /// 같다(문구만 보인다). 2026-12-19 사용자 결정(1초는 문구를 다 읽기 빠듯해
  /// 1.5초로 늘림). Figma 변수 없음.
  static const Duration goalCalc = Duration(milliseconds: 1500);

  /// 돋보기 불꽃이가 몸통 바닥 가운데를 축으로 왼쪽·오른쪽으로 한 번 왕복하는
  /// 시간. [goalCalc](1.5초) 동안 한 번 반 흔들고, [goalCalc]가 이 값의 반의
  /// 배수라 똑바로 선 채 끝난다. 사진 분석의 [scanSway](1.4초)로는 끝날 때
  /// 기울어져 있어 따로 둔다. Figma 변수 없음.
  static const Duration goalCalcSway = Duration(milliseconds: 1000);

  // --- 홈 식사 카드 누름·식사 메뉴·순서 바꾸기(`lib/home_meal_list.dart`) ---
  // 누름은 손가락이 닿은 것으로 정해진 순간(onTapDown)부터 잰다.

  /// 길게 누르기가 되는 카드를 끝까지 눌렀을 때의 크기. 손가락이 닿아 있는 동안
  /// 이 크기까지 천천히 줄어들고, 다 줄어드는 순간 메뉴가 뜬다(줄어드는 시간은
  /// 프레임워크의 길게 누르기 판정 시간에 맞춘다). Figma 15절 P.
  static const double pressScale = 0.96;

  /// 메뉴가 없는 카드(아침·점심·저녁)를 짧게 누를 때 가는 정도(0~1)와 그 시간.
  /// 끝까지 줄지 않아 '길게 눌러도 아무것도 없다'가 보인다. Figma 변수 없음.
  static const double pressTap = 0.5;
  static const Duration pressIn = Duration(milliseconds: 100);

  /// 손을 떼거나 메뉴가 뜬 뒤 원래 크기로 돌아오는 시간. Figma 변수 없음.
  static const Duration pressRelease = Duration(milliseconds: 150);

  /// 식사 메뉴(카드 바로 아래 알약)가 나타나는 시간과 시작 크기(→ 1). 덮개도
  /// 같은 시간에 깔린다. Figma 15절 M2.
  static const Duration mealMenu = Duration(milliseconds: 180);
  static const double mealMenuFromScale = 0.95;

  /// 순서 바꾸기에서 끄는 카드가 커지는 크기. Figma 15절 E-A.
  static const double dragLiftScale = 1.03;

  // --- 키보드 완료 바가 있는 시트(`lib/direct_record_sheet.dart`) ---

  /// 키보드가 내려갈 때 완료 바 자리만큼 시트를 내리는 시간과 곡선(올라올 때는
  /// 바로 붙인다). Figma 변수 없음.
  static const Duration keyboardBarDismiss = Duration(milliseconds: 110);
  static const Curve keyboardBarDismissCurve = Curves.easeOut;

  // --- 기록 직후 연출(`lib/record_reveal.dart`) 시간표 ---
  // 홈이 보인 순간(0)부터 잰다.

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

  /// 기록 전 Zzz·베개, 어제도 기록 없음 달력 소품이 사라지는 길이. Figma 변수 없음.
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

  // --- 웰컴 등장 연출(`lib/welcome_screen.dart`) ---
  // 웰컴 화면이 처음 그려진 순간(0)부터 잰다. 앱 시작 로딩 화면 불꽃이가
  // 작아지며 '불꽃이 식당' 카운터 뒤 주인공 자리로 가고, 식당과 손님들이 나타난
  // 뒤 숟가락이 손에 들어온다.

  /// 웰컴 등장 전체 길이. 아래 구간이 모두 이 안에서 끝난다. Figma 변수 없음.
  static const Duration welcomeIntro = Duration(milliseconds: 1400);

  /// 로딩 불꽃이가 주인공 자리로 날아가며 작아지는 길이(0부터). Figma 변수 없음.
  static const Duration welcomeFlight = Duration(milliseconds: 700);

  /// 식당(바닥·벽·차양·간판·카운터·음식)이 나타나는 시점과 길이.
  /// Figma 변수 없음.
  static const Duration welcomeShopStart = Duration(milliseconds: 250);
  static const Duration welcomeShopFade = Duration(milliseconds: 500);

  /// 손님 넷(셰프·도둑·경찰·운동)이 차례로 튀어나오는 시작·간격·한 마리 길이와
  /// 시작 크기(→ 1). 숟가락이 손에 들어올 때도 같은 시작 크기를 쓴다.
  /// Figma 변수 없음.
  static const Duration welcomeGuestsStart = Duration(milliseconds: 500);
  static const Duration welcomeGuestStagger = Duration(milliseconds: 70);
  static const Duration welcomeGuestPop = Duration(milliseconds: 350);
  static const double welcomeGuestFromScale = 0.6;

  /// 숟가락이 주인공 손에 쏙 들어오는 시점과 길이(손 가운데에서 커짐).
  /// Figma 변수 없음.
  static const Duration welcomeSpoonStart = Duration(milliseconds: 750);
  static const Duration welcomeSpoonPop = Duration(milliseconds: 350);

  /// 숟가락을 받을 때 주인공이 한 번 눌렸다 돌아오는 시점·길이와 가장 눌린
  /// 세로 배율. Figma 변수 없음.
  static const Duration welcomeHeroSettleStart = Duration(milliseconds: 1000);
  static const Duration welcomeHeroSettle = Duration(milliseconds: 250);
  static const double welcomeHeroSquash = 0.95;

  /// 제목·버튼이 나타나며 떠오르는 시점·길이와 떠오르는 거리(논리 픽셀).
  /// Figma 변수 없음.
  static const Duration welcomeTextStart = Duration(milliseconds: 600);
  static const Duration welcomeTextFade = Duration(milliseconds: 400);
  static const double welcomeTextRise = 8;

  // --- 마이 식단 카테고리 줄(`lib/my_diet_category_bar.dart`) ---

  /// 고른 알약이 가려져 있을 때 줄을 밀어 보이게 하는 시간. Figma 변수 없음.
  static const Duration categoryReveal = Duration(milliseconds: 220);

  // --- 여러 장짜리 대화창(`lib/widgets/app_dialog.dart` `AppPagedDialog`) ---

  /// 버튼으로 다음·이전 장을 볼 때 그림이 옆으로 넘어가는 시간. Figma 변수 없음.
  static const Duration dialogPage = Duration(milliseconds: 300);

  // --- 곡선 ---

  /// 한 자리에서 다른 자리로 옮겨 가는 움직임(웰컴 불꽃이 비행). 천천히 떠나
  /// 천천히 닿는다. Figma 변수 없음.
  static const Curve travel = Curves.easeInOutCubic;

  /// 숫자·막대·조용한 연출. 넘치지 않고 끝에서 느려진다. Figma 변수 없음.
  static const Curve settle = Curves.easeOutCubic;

  /// 길게 누르는 동안 카드가 줄어드는 움직임. 남은 시간이 고르게 줄어 보이도록
  /// 빠르기가 일정하다. Figma 변수 없음.
  static const Curve hold = Curves.linear;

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
