import 'package:flutter/widgets.dart';

/// 앱 전체 색상 토큰.
///
/// 이름은 Figma "칼캘 UI" 변수(`bg/app` → [bgApp])와 맞춘다. 화면 코드에서
/// `Color(0x...)` 리터럴 대신 이 값을 쓴다. 모두 `const` 라서 `const TextStyle`,
/// `const Icon` 안에서도 그대로 쓸 수 있다.
///
/// "Figma 변수 없음" 표시는 코드에 이미 쓰이던 값을 화면 변화 없이 옮기려고
/// 만든 토큰이다. 이후 단계에서 Figma 변수로 합치거나 없앨 수 있다.
abstract final class AppColors {
  // --- 배경 ---

  /// `bg/app`(= `navy/50`) 화면 바탕. 아주 옅은 남색 회색.
  /// 런치 화면 색(iOS `LaunchScreen.storyboard`, Android `values/colors.xml`
  /// `app_background`)과 같아야 앱을 켤 때 색이 바뀌지 않는다. 바꾸면 함께 바꾼다.
  static const Color bgApp = Color(0xFFF5F7FB);

  /// `bg/surface` 카드·시트·대화창 바탕.
  static const Color bgSurface = Color(0xFFFFFFFF);

  /// `bg/icon-tile` 작은 아이콘 타일 바탕(구독 화면 예시 그림). 홈 식사 카드와
  /// '사진으로 기록' 배너의 아이콘은 타일 없이 흰 카드 위에 바로 둔다.
  static const Color bgIconTile = Color(0xFFF0F4FA);

  /// 식사 아이콘(`MealIcon`) 그림 안의 주황 면(해·해돋이·쿠키, 달 옆 별).
  /// 불꽃이 몸 색과 같은 값이지만 뜻이 달라 따로 둔다. 흰 카드 위 대비가 약
  /// 1.9:1이라 혼자 뜻을 나르지 않고, 남색 선·점과 함께 모양을 만든다.
  /// 글자·버튼에 쓰지 않는다. Figma 26절 C(375:1729).
  static const Color mealIconAccent = Color(0xFFFFA93A);

  /// 목록 행·보조 카드 바탕. Figma 변수 없음.
  static const Color bgSubtle = Color(0xFFF8F8F8);

  /// 회색 입력창 바탕(설정·알림 편집). Figma 변수 없음.
  static const Color bgField = Color(0xFFEDEDED);

  /// 연한 푸른 입력창 바탕(음식 검색 직접 입력). Figma 변수 없음.
  static const Color bgFieldTint = Color(0xFFF6F8FB);

  /// `surface/tint` 흰 시트 위 옅은 파랑 면: 마이 식단 카테고리의 이모지 원과 순서
  /// 바꾸기 줄. [bgFieldTint]는 흰 시트 위에서 거의 보이지 않는다.
  static const Color bgSurfaceTint = Color(0xFFE8EEF6);

  /// 선택된 항목 바탕(연한 파랑). Figma 변수 없음.
  static const Color bgSelected = Color(0xFFEAF0FB);

  /// `bg/pressed`(= `navy/200`) 눌리고 있는 카드 면(홈 식사 카드). 흰 면에서 이
  /// 색으로 옮겨 가며 줄어든다. 화면 바탕([bgApp], `navy/50`)과 갈리도록
  /// `navy/100` 보다 한 단계 짙게 둔다(글자 [textStrong] 대비 약 11.5:1).
  static const Color bgPressed = Color(0xFFDCE1EF);

  /// 여럿 중 고른 줄의 면(문의 유형 등). `navy/200` — [brandPrimaryTint]보다 한 단계
  /// 진해 고르지 않은 줄([bgFieldTint])과 또렷이 갈린다. [brandPrimary] 글자 대비 약 5:1.
  static const Color bgChoiceSelected = Color(0xFFDCE1EF);

  /// 키보드 위 완료 바 바탕. Figma 변수 없음.
  static const Color bgKeyboardBar = Color(0xFFE7ECF3);

  // --- 브랜드 ---

  /// `brand/primary`(= `navy/600`) 네이비. 강조(아이콘·선택 표시·글자)와 보조 버튼·알약.
  /// 채운 주 버튼 면에는 쓰지 않는다([flameNight]). 흰 글자 대비 6.37:1.
  static const Color brandPrimary = Color(0xFF525D8B);

  /// `brand/primary-tint` primary 10%. 알약 버튼 바탕.
  static const Color brandPrimaryTint = Color(0x1A525D8B);

  /// `brand/goal-calendar` 목표일 캘린더 머리 색.
  static const Color brandGoalCalendar = Color(0xFF5B8DD6);

  /// 강조용 밝은 파랑(검색 화면 추가 버튼 등). 매크로 단백질 색과 값은 같지만
  /// 의미가 달라 따로 둔다. Figma 변수 없음.
  static const Color accentBlue = Color(0xFF2196F3);

  // --- 글자 ---

  /// `text/primary`(= `ink/default`) 본문 기본. 흰 바탕 대비 15:1.
  static const Color textPrimary = Color(0xFF212635);

  /// `text/strong`(= `ink/default`) 목록 제목처럼 가장 진한 글자. 지금은
  /// [textPrimary] 와 값이 같다(Figma 에서 둘 다 ink/default 를 가리킨다).
  static const Color textStrong = Color(0xFF212635);

  /// `text/secondary`(= `ink/muted`) 부제·보조 설명. 흰 바탕 5.54:1, [bgApp] 위 5.17:1.
  static const Color textSecondary = Color(0xFF656875);

  /// `text/tertiary`(= `ink/muted`) 단위·캡션. Figma 에서 secondary 와 합쳐져
  /// 값이 같다. 화면 코드를 건드리지 않으려고 토큰은 남겨 둔다.
  static const Color textTertiary = Color(0xFF656875);

  /// `text/muted` 검정 38%. 비활성·자리표시.
  static const Color textMuted = Color(0x61000000);

  /// `text/on-dark` 어두운 바탕 위 글자.
  static const Color textOnDark = Color(0xFFFFFFFF);

  /// `text/on-dark-muted`(= `navy/300`) 어두운 바탕 위 흐린 글자.
  static const Color textOnDarkMuted = Color(0xFFB5BDD8);

  /// `text/macro-label`(= `navy/300`) 어두운 면 전용: 대시보드 카드의 머리줄·
  /// "/ 목표 kcal"·매크로 수치처럼 흐린 글자. [flameNight] 대비 6.5:1.
  static const Color textMacroLabel = Color(0xFFB5BDD8);

  /// `text/danger` 밝은 면(흰색·회색 바탕) 위의 오류 문구와 파괴적 동작(삭제
  /// 글자·삭제 아이콘). 흰 바탕 대비 약 10:1 로 글자에 쓸 수 있다.
  /// 어두운 면·진행 바의 "초과" 표시는 [statusOver] 를 쓴다.
  static const Color textDanger = Color(0xFFB3261E);

  /// `v2/ink`(= `ink/default`) 큰 제목·안내 화면 제목. [textPrimary] 와 값이 같다.
  static const Color textInk = Color(0xFF212635);

  /// 대화창 취소 버튼처럼 중립 동작 글자(보통 80% 로 흐리게 쓴다). Figma 변수 없음.
  static const Color textNeutralAction = Color(0xFF767474);

  /// 빈 목록 안내 문구처럼 아주 흐린 글자. Figma 변수 없음.
  static const Color textPlaceholder = Color(0xFFBBBBBB);

  /// 설정 화면의 흐린 값 글자. Figma 변수 없음.
  static const Color textFaint = Color(0xFFB0B0B0);

  /// 남은 횟수 같은 푸른 회색 안내 글자. Figma 변수 없음.
  static const Color textHintCool = Color(0xFF8A8F98);

  /// 일부만 인식했을 때 같은 주의 문구(짙은 황토색, 흰 바탕 대비 4.5:1 이상).
  /// Figma 변수 없음.
  static const Color textWarning = Color(0xFF9A6700);

  /// 비활성 글자·아이콘(검정 26%). Figma 변수 없음.
  static const Color textDisabled = Color(0x42000000);

  /// 회색 보조 글자(불투명). 영양성분 "먹은양" 같은 중립 라벨. Figma 변수 없음.
  static const Color textNeutral = Color(0xFF757575);

  // --- 매크로 (v3 차가운 세 색) ---
  // 바탕 밝기에 따라 두 벌을 쓴다. 같은 영양소는 어느 화면이든 같은 색 계열이다.

  /// `v3/macro-carb-on-light` 흰·회색 바탕 위 탄수화물 막대·점.
  /// 흰 바탕 대비 4.06:1 이라 **글자에 쓰지 않는다**(그래픽 3:1 만 통과).
  static const Color macroCarbOnLight = Color(0xFF2A86B5);

  /// `v3/macro-protein-on-light` 흰·회색 바탕 위 단백질 막대·점.
  static const Color macroProteinOnLight = Color(0xFF5B45D6);

  /// `v3/macro-fat-on-light` 흰·회색 바탕 위 지방 막대·점.
  static const Color macroFatOnLight = Color(0xFF1A7663);

  /// `v3/macro-carb-on-dark` 어두운 면 전용([flameNight] 카드). 흰 바탕에 쓰지 않는다.
  static const Color macroCarbOnDark = Color(0xFFCFECFA);

  /// `v3/macro-protein-on-dark` 어두운 면 전용.
  static const Color macroProteinOnDark = Color(0xFFB3A6FF);

  /// `v3/macro-fat-on-dark` 어두운 면 전용.
  static const Color macroFatOnDark = Color(0xFF79DDC4);

  /// 식이섬유(직접 기록 입력 카드). Figma 변수 없음.
  static const Color macroFiber = Color(0xFF8D6E63);

  // --- 불꽃이(마스코트)·대시보드 카드 ---

  /// `flame/night` 대시보드 카드 바탕(밤색). 이 위에 얹는 색은 "어두운 면 전용"
  /// 토큰([textOnDark], [textMacroLabel], [navyRaised], [macroTrack],
  /// `macro*OnDark`)만 쓴다.
  static const Color flameNight = Color(0xFF26335F);

  /// 꺼진 주 버튼 바탕([flameNight] 40%). 채운 주 버튼(`AppButtonStyles.primaryCta`,
  /// 맨 `FilledButton` 테마)과 확인 창 주 동작이 `onPressed: null`일 때의 면이다.
  /// 글자는 [textOnDark].
  static const Color flameNight40 = Color(0x6626335F);

  /// `flame/body` 불꽃이 몸통·Flame Mark 불꽃. 다른 용도로 쓰지 않는다.
  static const Color flameBody = Color(0xFFFFA93A);

  /// `flame/ink` 불꽃이 얼굴(눈·입)과 깃발 칸.
  static const Color flameInk = Color(0xFF2A2550);

  /// 하단 메뉴바 위 기록 버튼(주황 원)의 면과 + 아이콘. 불꽃이와 어울리도록
  /// 몸 색·잉크색과 같은 값을 쓴다(대비 약 7.5:1. 주황 위 흰색은 약 1.9:1이라
  /// 쓰지 않는다). 이 버튼에만 쓴다. Figma 12절 D(177:3772).
  static const Color recordButton = flameBody;
  static const Color onRecordButton = flameInk;

  /// 기록 메뉴가 펼쳐진 동안(×)의 기록 버튼 면과 테두리. 위에 뜬 선택지 알약
  /// (`MenuPill`)과 같은 흰 면·1px 선이다. × 는 [onRecordButton] 그대로다. Figma 변수 없음.
  static const Color recordButtonOpen = bgSurface;
  static const Color recordButtonOpenBorder = divider;

  // --- 불꽃이 리포트(`lib/flame_report_screen.dart`, 구독 전용) ---
  // 그림 전용 `flame*`·어두운 면 전용 [flameNight]를 화면 코드에 직접 쓰지 않도록
  // 같은 값의 별칭으로 둔다. 이 화면에만 쓴다.

  /// 시상대 1등 단의 면과 그 위 순위 숫자. 홈 카드의 밤색·불꽃이 몸 색과 같은
  /// 값이다(대비 약 6.4:1). Figma 변수 없음.
  static const Color reportPodiumFirst = flameNight;
  static const Color onReportPodiumFirst = flameBody;

  /// `navy/300` 시상대 3등 단의 면. 숫자는 [textStrong](대비 약 8:1). 2등 단은
  /// [brandPrimary] 면에 [textOnDark] 숫자다.
  static const Color reportPodiumThird = Color(0xFFB5BDD8);

  /// 날마다 막대를 눌렀을 때 뜨는 꼬리표 면. 글자는 [textOnDark].
  static const Color reportDayTag = flameNight;

  /// 불꽃이 한마디 카드의 면(밤색, Figma 34절 라 463:1723). 이 위 글자는 제목·
  /// 본문 [textOnDark], 보조 줄 [textOnDarkMuted]이고, 말풍선은 밝은
  /// [bgBubbleLight] 그대로다.
  static const Color reportCoachSurface = flameNight;

  /// 불꽃이 한마디 카드의 찾은 것 줄머리 점. 불꽃이 몸 색과 같은 값이다.
  static const Color reportCoachDot = flameBody;

  /// 불꽃이 한마디 카드 첫 줄에서 핵심이 되는 말(밤색 면 위, 대비 약 6.4:1).
  /// 불꽃이 몸 색과 같은 값이다.
  static const Color reportCoachAccent = flameBody;

  /// 흰 카드의 결론에서 핵심이 되는 말 뒤에 까는 형광펜 면. 불꽃이 몸 색 36%를
  /// 흰 면에 얹은 값이고, 위 글자는 [textStrong]이다.
  static const Color reportMarker = Color(0xFFFFE0B8);

  /// 한마디 카드 오른쪽 위와 시상대 1등 둘레의 불티(점·네 갈래 별): 주황(불꽃이
  /// 몸 색), 흰색(밤색 면 위에서만), `navy/300`.
  static const Color reportSpark = flameBody;
  static const Color reportSparkLight = Color(0xFFFFFFFF);
  static const Color reportSparkMuted = Color(0xFFB5BDD8);

  /// `navy/300` 모자란 날: 기록한 날 불꽃이 그림표·묶음 점·날마다 막대, 가장
  /// 적게 먹은 날 원. 이 면 위 눈·화살표는 [textStrong]이다(대비 약 8:1).
  static const Color reportUnderDay = Color(0xFFB5BDD8);

  /// `navy/300` 지난달과 비교 카드의 지난달 막대. 이번 달 막대는 [brandPrimary].
  static const Color reportPreviousMonth = Color(0xFFB5BDD8);

  /// `navy/100` 하루 평균 그래프의 목표 근처 띠(목표 ±300kcal, 막대 뒤).
  static const Color reportNearBand = Color(0xFFE7EBF6);

  /// `navy/200` 탄단지 칸 아래 '목표까지' 막대의 빈 바탕. 채움은 `macro*OnLight`.
  /// 막대가 얇아 `navy/100`으로는 흰 카드에 묻힌다.
  static const Color reportMacroTrack = Color(0xFFDCE1EF);

  /// 무료 미리보기의 잠긴 카드(Figma 55절 다): 정해진 모양의 막대·원·시상대와 값
  /// 자리 막대를 칠하는 `navy/300`·`200`·`100`. 자물쇠도 [reportLockedStrong]이다.
  /// 실제 값의 색(묶음 색·탄단지 색)을 쓰지 않아 내 기록으로 읽히지 않는다. 글자를
  /// 얹지 않는다(시상대 숫자는 [brandPrimary], 읽기 도구에서 빠진다).
  static const Color reportLockedStrong = Color(0xFFB5BDD8);
  static const Color reportLockedMid = Color(0xFFDCE1EF);
  static const Color reportLockedSoft = Color(0xFFE7EBF6);

  /// `navy/200` 미리보기 한마디 카드(밤색)에서 가린 줄의 흐린 글자. 흐리면 어두워
  /// 보여 보조 줄([textOnDarkMuted])보다 밝게 둔다.
  static const Color reportCoachHiddenText = Color(0xFFDCE1EF);

  // 구독 화면(페이월, `lib/paywall_screen.dart`, Figma 32절 2차 안 428:219). 시선을
  // 끌어야 하는 화면이라 앱의 다른 화면보다 화려하게 간다(2026-12-16 사용자 확정):
  // 밤색 머리 블록([flameNight]) + 주황 강조. 이 화면과 혜택 아이콘에만 쓴다.

  /// 페이월 "구독하기" 면과 글자. 기록 버튼([recordButton])과 같은 주황·잉크 짝이다.
  static const Color paywallCta = flameBody;
  static const Color onPaywallCta = flameInk;

  /// [paywallCta]가 꺼졌을 때(가격을 불러오는 중·못 불러옴)의 면과 글자. 주황과
  /// 잉크를 화면 바탕([bgApp]) 위 40%로 섞은 불투명 색. Figma 변수 없음.
  static const Color paywallCtaDisabled = Color(0xFFF9D8AE);
  static const Color onPaywallCtaDisabled = Color(0xFFA69088);

  /// 머리 블록의 꼬리표('먹든말든 구독')·제목 강조 낱말, 6개월 상품의 '31% 아껴요'
  /// 꼬리표. 꼬리표 글자는 [onPaywallAccent].
  static const Color paywallAccent = flameBody;
  static const Color onPaywallAccent = flameInk;

  /// 머리 블록 불티 가운데 노란 별. 주황 점은 [paywallAccent], 흐린 점은
  /// [textOnDarkMuted]. Figma 변수 없음.
  static const Color paywallSparkle = Color(0xFFFFD777);

  /// 고른 상품 카드의 테두리와 채운 라디오. 머리 블록과 같은 밤색이다.
  static const Color paywallSelected = flameNight;

  /// 기능 설명 구역의 리포트 예시(Figma 32절 바 471:397) 하루 평균 막대 그래프:
  /// `navy/100` 목표 근처 띠, `navy/500` 막대, `navy/200` 적게 먹은 날 막대. 넘은
  /// 날 막대는 [statusOver]. 글자를 얹지 않는다.
  static const Color paywallChartBand = Color(0xFFE7EBF6);
  static const Color paywallChartBar = Color(0xFF65709C);
  static const Color paywallChartBarLow = Color(0xFFDCE1EF);

  /// 리포트 예시 시상대의 단. 1등은 밤색 면에 주황 숫자(대비 약 6.4:1), 2등은
  /// 남색 면에 [textOnDark] 숫자, 3등은 `navy/300` 면에 [textStrong] 숫자(약 8:1).
  static const Color paywallPodiumFirst = flameNight;
  static const Color onPaywallPodiumFirst = flameBody;
  static const Color paywallPodiumSecond = brandPrimary;
  static const Color paywallPodiumThird = Color(0xFFB5BDD8);

  /// 흰 카드 위 예시 그림의 흐린 불티(`navy/300`). 주황 불티는 [paywallAccent].
  static const Color paywallSparkOnLight = Color(0xFFB5BDD8);

  /// 혜택 아이콘(`PaywallBenefitIcon`)의 잉크 면과 주황 점. 식사 아이콘·불꽃이
  /// 카메라와 같은 문법이다(Figma 32절 427:198). 면 위 선은 [textOnDark], 꾸미기
  /// 팔레트 점은 공유 바탕색([sharePink]·[shareMint]·[shareSky])을 같이 쓴다.
  static const Color benefitIconInk = flameInk;
  static const Color benefitIconAccent = flameBody;

  // 기록 메뉴(`RecordMenu`) 선택지의 40 원 아이콘. 선택지마다 색을 달리해 한눈에
  // 고르게 한다(사용자 결정, 2026-12-15). 검색은 `brandPrimaryTint` 면 +
  // `brandPrimary` 아이콘 그대로다. 면은 불투명한 옅은 색이고 아이콘은 그 면 위에서
  // 4.2:1 이상이다. 기록 메뉴에만 쓴다. Figma 변수 없음.

  /// 앨범에서 선택: 파랑. 면 위 4.49:1, 흰 바탕 위 5.22:1.
  static const Color recordMenuAlbum = Color(0xFF2F6FB0);
  static const Color recordMenuAlbumFace = Color(0xFFE5EFF9);

  /// 영양성분표 촬영: 초록. 면 위 4.28:1(셋 중 가장 낮다), 흰 바탕 위 4.92:1.
  static const Color recordMenuLabel = Color(0xFF1E7F63);
  static const Color recordMenuLabelFace = Color(0xFFE2F3EC);

  /// 음식 촬영: 주황. 기록 버튼(`recordButton`) 바로 위라 같은 계열 색을 골랐다(값은
  /// 더 짙다). 면 위 4.52:1, 흰 바탕 위 5.18:1.
  static const Color recordMenuFood = Color(0xFFC2410C);
  static const Color recordMenuFoodFace = Color(0xFFFFEDD5);

  // 검색창 오른쪽 '검색어 지우기' 버튼: 칠한 원 안에 흰 x(iOS 검색창 모양).
  // 검색창에만 쓴다.

  /// 원 면. 안내 글자('음식명을 검색하세요', [textMuted])와 같은 회색이라 입력한
  /// 글자보다 덜 눈에 띄는 보조 버튼으로 읽힌다. 흰 검색창 위 약 2.7:1로 3:1에
  /// 못 미치지만, 버튼 이름('검색어 지우기')을 읽기 도구에 넘기고 iOS 기본 검색창도
  /// 같은 옅기라 그대로 둔다. 글자·다른 버튼에 빌려 쓰지 않는다.
  static const Color searchClearFill = textMuted;

  /// 원 안 x.
  static const Color onSearchClear = bgSurface;

  /// `flame/prop` 불꽃이 소품(깃발·놀람 선·zzz·달력). 흰색.
  static const Color flameProp = Color(0xFFFFFFFF);

  /// 차려입은 불꽃이(도감 비밀의 불꽃이)의 빨간 소품: 산타 모자·옷·선물 상자,
  /// 목도리. 기본 불꽃이의 성냥 머리와 달력 머리(47절)에도 쓴다. 값은
  /// `dangerFill`과 같지만 위험을 뜻하지 않아 따로 둔다. 불꽃이 그림 안에서만 쓴다. Figma 변수 없음(시안 39·40절 값 #D93A3F).
  static const Color flameCostumeRed = Color(0xFFD93A3F);

  /// 산타 불꽃이 모자의 접힌 면과 선물 뚜껑. [flameCostumeRed]와 겹치는 면을 그림자
  /// 대신 명도로 가른다. 불꽃이 그림 안에서만 쓴다. Figma 변수 없음(시안 39절 값
  /// #B82B33).
  static const Color flameCostumeRedDeep = Color(0xFFB82B33);

  /// 산타 불꽃이의 방울·선물 리본·반짝임, 달성 불꽃이의 축하 불티, 다시 만난
  /// 불꽃이의 손 흔드는 선(47절). 불꽃이 그림 안에서만 쓴다. Figma 변수 없음
  /// (시안 39절 값 #FFD24A).
  static const Color flameCostumeGold = Color(0xFFFFD24A);

  /// 기본 불꽃이(넘음·어제 없음 빼고)·차려입은 불꽃이·기록한 날 뱃지·웰컴 그림
  /// '불꽃이 식당'의 볼터치와 벌린 입의 혀. 불꽃이 그림 안에서만 쓴다.
  /// Figma 변수 없음(시안 39·40절 값 #FF7A59).
  static const Color flameBlush = Color(0xFFFF7A59);

  // --- 도감 '기록한 날' 뱃지(Figma 43절, 변수 없음) ---
  // 모닥불과 숫자 띠의 색. 불꽃이 그림 안(`flame_record_day.dart`)에서만 쓴다.

  /// 장작 껍질: 뒤·위에 놓인 장작, 잔가지. Deep 은 더 뒤의 장작과 나뭇결, Grain 은
  /// 그 위의 나뭇결이다.
  static const Color flameBark = Color(0xFFB0733F);
  static const Color flameBarkDeep = Color(0xFF9C6435);
  static const Color flameBarkGrain = Color(0xFF85522A);

  /// 맨 앞 장작·꼬치와 나이테, 그 위의 나뭇결.
  static const Color flameWood = Color(0xFFD29A63);
  static const Color flameWoodGrain = Color(0xFFBE8751);

  /// 장작의 잘린 면, 마시멜로의 구워진 윗면.
  static const Color flameWoodCut = Color(0xFFF6DDB6);
  static const Color flameToast = Color(0xFFE8B878);

  /// 화덕의 돌은 [flameScene](뒤)과 [flameCushion](앞)이다.
  ///
  /// 숫자 띠의 면(30일 구릿빛, 100일 금색. 60일 은빛은 [flameCushion], 365일은
  /// [flameProp]에 금색 테)과 그 위 숫자. 금색은 불티에도 쓴다. 숫자 대비는 모두
  /// 4.5:1을 넘는다.
  static const Color flameBandBronze = Color(0xFFE08A5B);
  static const Color flameBandGold = Color(0xFFFFD24A);
  static const Color onFlameBandBronze = Color(0xFF5C220F);
  static const Color onFlameBandSilver = Color(0xFF3D4C94);
  static const Color onFlameBandGold = Color(0xFF7A4A00);
  static const Color onFlameBandYear = Color(0xFFA66000);

  /// `flame/cushion` "기록 전" 불꽃이가 앉은 베개. 웰컴 그림 '불꽃이 식당'의
  /// 벽·접시 안쪽·뒤집개 홈처럼 가장 옅은 남색 면에도 쓴다.
  static const Color flameCushion = Color(0xFFD9E0F5);

  /// `navy/300` 불꽃이 그림 안 남색 면: 웰컴 그림 '불꽃이 식당'의 카운터 앞면·
  /// 차양 그늘·빵·닭다리 뼈·경찰 모자 띠·셰프 모자 주름·발밑 그림자. 음식이
  /// 주황(불꽃이 몸)과 섞이지 않게 남색으로 그린다. 불꽃이 그림 안에서만 쓴다.
  static const Color flameScene = Color(0xFFB5BDD8);

  /// `navy/500` 불꽃이 그림 안 짙은 남색 면: 웰컴 그림의 차양 줄무늬·카운터
  /// 상판·패티·닭다리 살·감자튀김 통·땀방울. 불꽃이 그림 안에서만 쓴다.
  static const Color flameSceneDeep = Color(0xFF65709C);

  /// `navy/200` 웰컴 그림 '불꽃이 식당'의 땅바닥 면. 화면 바탕([bgApp])과 발밑
  /// 그림자([flameScene]) 사이의 밝기다. 불꽃이 그림 안에서만 쓴다.
  static const Color flameGround = Color(0xFFDCE1EF);

  /// `flame/empty-dot` Flame Mark "기록 없음" 점.
  static const Color flameEmptyDot = Color(0xFFA9B4C2);

  /// Flame Mark "기록 없음"·"앞으로 올 날" 원 바탕. Figma 변수 없음(시안 값 #EAEEF3).
  static const Color flameEmptyTile = Color(0xFFEAEEF3);

  /// `v2/navy-raised`(= `navy/500`) 어두운 면 전용 한 단계 밝은 면: 카드의
  /// 말풍선·목표 수정 알약. 흰 글자 대비 4.83:1.
  static const Color navyRaised = Color(0xFF65709C);

  /// `v3/macro-track`(= `navy/700`) 어두운 면 전용: 카드의 매크로 막대 바탕.
  /// 글자를 얹지 않는다. 그 위 `macro*OnDark` 막대 대비 3.5:1 이상.
  static const Color macroTrack = Color(0xFF48537C);

  // --- 기록 공유 이미지 꾸미기(구독 전용, Figma 20절 291:902) ---
  // 공유 이미지 바탕과 그 위 말풍선·앱 이름 색, 미리보기 시트의 고르기 칸에만
  // 쓴다. 밤 바탕은 위 [flameNight] 묶음 그대로다.

  /// 겨울 초록 바탕. Figma 변수 없음.
  static const Color shareWinterGreen = Color(0xFF1F4B40);

  /// 겨울 초록 바탕 위 말풍선(바탕에 흰색 25%를 섞음). 흰 글자 대비 4.9:1.
  static const Color shareWinterGreenBubble = Color(0xFF577870);

  /// 겨울 초록 바탕 위 앱 이름(바탕에 흰색 72%를 섞음).
  static const Color shareWinterGreenName = Color(0xFFBCC9C6);

  /// 겨울 버건디 바탕. Figma 변수 없음.
  static const Color shareWinterBurgundy = Color(0xFF7A1F2E);

  /// 겨울 버건디 바탕 위 말풍선(바탕에 흰색 25%를 섞음). 흰 글자 대비 5.3:1.
  static const Color shareWinterBurgundyBubble = Color(0xFF9B5762);

  /// 겨울 버건디 바탕 위 앱 이름(바탕에 흰색 72%를 섞음).
  static const Color shareWinterBurgundyName = Color(0xFFDAC0C4);

  /// 겨울 파랑 바탕(Figma 44절). 말풍선은 눈과 어울리게 흰 면([bgSurface])에
  /// [shareInkOnLight] 글자.
  static const Color shareWinterBlue = Color(0xFF386896);

  /// 겨울 파랑 바탕 위 앱 이름. 바탕 대비 4.9:1.
  static const Color shareWinterBlueName = Color(0xFFE3ECF4);

  /// 새벽 보라 바탕(Figma 46절). 말풍선은 겨울 파랑과 같고 앱 이름은 흰색이다.
  static const Color shareDawnViolet = Color(0xFF51438A);

  /// 분홍·민트·하늘 밝은 바탕. 위 말풍선은 흰 면([bgSurface]), 글자·앱 이름은
  /// [shareInkOnLight]. Figma 변수 없음.
  static const Color sharePink = Color(0xFFFFC7D6);
  static const Color shareMint = Color(0xFFCEEFDF);
  static const Color shareSky = Color(0xFFC5E4F7);

  /// 밝은 공유 바탕 위 말풍선 글자·앱 이름. [flameNight]와 값이 같지만 바탕이
  /// 아니라 글자라 따로 둔다.
  static const Color shareInkOnLight = Color(0xFF26335F);

  /// 무료 사용자가 꾸며본 공유 이미지의 워터마크 글자(Figma 50절 나 640:4292).
  /// 어두운 바탕 위 흰색 15%, 밝은 바탕 위 [shareInkOnLight] 13%, 흰 달력 카드 위
  /// [shareInkOnLight] 9%. 바탕마다 색을 섞어 두지 않고 반투명으로 둔다.
  static const Color shareWatermarkOnDark = Color(0x26FFFFFF);
  static const Color shareWatermarkOnLight = Color(0x2126335F);
  static const Color shareWatermarkOnCard = Color(0x1726335F);

  /// 구독 화면 고르기 칸 예시에서 못 모은 불꽃이 원 바탕(Figma 291:1127).
  /// [bgBubbleLight]와 값이 같지만 뜻이 달라 따로 둔다.
  static const Color shareFlameLockedTile = Color(0xFFE7EBF6);

  // 크리스마스 꾸밈(Figma 20절·52절 646:5929). 겨울 초록·버건디 바탕에 그리는
  // 가랜드·전구 줄·눈밭 장면 안에서만 쓴다.

  /// 가랜드 줄, 카드 둘레 전구 줄 전선과 전구 소켓.
  static const Color shareWinterWire = Color(0xFF3F8463);

  /// 가랜드 잎(위 잎과 꾸민 트리 / 아래 잎 / 뒷잎과 초록 바탕의 뒤 나무).
  static const Color shareWinterLeaf = Color(0xFF4E9A76);
  static const Color shareWinterLeafLight = Color(0xFF7CC29B);
  static const Color shareWinterLeafDeep = Color(0xFF2F6B53);

  /// 가랜드 전구와 카드 둘레 전구 몸통. 금색 장식(별·공·리본·불 켜진 창)과 사슴
  /// 목도리도 이 색이다.
  static const Color shareWinterBulb = Color(0xFFFFD777);

  /// 가랜드 열매(짙은 것 / 밝은 것). 버건디 바탕에서는 묻히지 않게 더 밝다.
  static const Color shareWinterBerryOnGreen = Color(0xFFE0524A);
  static const Color shareWinterBerryLightOnGreen = Color(0xFFEE6A5E);
  static const Color shareWinterBerryOnBurgundy = Color(0xFFFF4F45);
  static const Color shareWinterBerryLightOnBurgundy = Color(0xFFFF7468);

  /// 매단 공과 트리 띠의 크림색.
  static const Color shareWinterCream = Color(0xFFFFF3DC);

  /// 사슴: 털 / 뿔·다리 / 주둥이·배, 목도리 자락.
  static const Color shareWinterDeer = Color(0xFFC08552);
  static const Color shareWinterDeerDeep = Color(0xFF8E5A38);
  static const Color shareWinterDeerLight = Color(0xFFF0D3B0);
  static const Color shareWinterScarfDeep = Color(0xFFD9952B);

  /// 진저브레드 과자 / 지붕·굴뚝·문.
  static const Color shareWinterCookie = Color(0xFFC98D55);
  static const Color shareWinterCookieDeep = Color(0xFF9A6236);

  /// 바닥 눈의 뒤 언덕(앞 언덕은 [shareSnow]).
  static const Color shareWinterHillOnGreen = Color(0xFFCFE3DA);
  static const Color shareWinterHillOnBurgundy = Color(0xFFE7D7D9);
  static const Color shareWinterHillOnBlue = Color(0xFFC3D7EA);

  /// 눈: 바닥 눈 앞 언덕, 내리는 눈, 고르기 칸의 눈송이.
  static const Color shareSnow = Color(0xFFFFFFFF);

  /// 옅은 내리는 눈(흰색 70%).
  static const Color shareSnowFaint = Color(0xB3FFFFFF);

  // 눈 온 날 그림(Figma 44절 618:4060). 겨울 파랑 바탕의 풍경 안에서만 쓴다.

  /// 눈의 그늘: 눈사람 옆면, 카드 위에 쌓인 눈의 아래 가장자리.
  static const Color shareSnowShade = Color(0xFFD6E4F1);
  static const Color shareSnowCloud = Color(0xFF4F7DA9);

  /// 나뭇잎 / 나무 밑동(크리스마스 눈밭의 나무도 같은 밑동이다).
  static const Color shareSnowTree = Color(0xFF234F78);
  static const Color shareSnowTrunk = Color(0xFF6B4A3A);

  /// 목도리·모자 띠와 방울(겨자색) / 목도리 자락.
  static const Color shareSnowScarf = Color(0xFFF2B544);
  static const Color shareSnowScarfDeep = Color(0xFFD9952B);

  /// 당근 코.
  static const Color shareSnowCarrot = Color(0xFFF08A3C);

  /// 썰매 널 / 썰매 다리·줄과 눈사람 팔.
  static const Color shareSnowWood = Color(0xFFC98D55);
  static const Color shareSnowWoodDeep = Color(0xFF9A6236);

  // 2027 새해 그림(Figma 46절 620:4176). 새벽 보라 바탕의 풍경 안에서만 쓴다.

  /// 해(방패연의 붉은 칸도) / 해 둘레 안쪽·바깥쪽 고리.
  static const Color shareDawnSun = Color(0xFFF0654F);
  static const Color shareDawnRingInner = Color(0xFF8A5C9E);
  static const Color shareDawnRingOuter = Color(0xFF675098);

  /// 산 / 숫자가 서는 앞 언덕 / 구름.
  static const Color shareDawnMountain = Color(0xFF43387A);
  static const Color shareDawnHill = Color(0xFF2E2759);
  static const Color shareDawnCloud = Color(0xFF6456A0);

  /// 숫자와 연 종이 / 연줄(55%) / 별(75%).
  static const Color shareDawnCream = Color(0xFFFFF3DC);
  static const Color shareDawnString = Color(0x8CFFF3DC);
  static const Color shareDawnStar = Color(0xBFFFF3DC);

  /// 반짝임과 가오리연 꼬리.
  static const Color shareDawnGold = Color(0xFFFFCB5C);

  /// 양 얼굴 / 볼.
  static const Color shareDawnSheepFace = Color(0xFFF3B79B);
  static const Color shareDawnCheek = Color(0xFFF0806A);

  // --- 상태 ---

  /// `status/remain` 남은 칼로리(민트).
  static const Color statusRemain = Color(0xFF5FE0A6);

  /// `status/over` 목표 초과(코랄). 진행 바, 네이비 카드 같은 어두운 면 위
  /// 수치, 흰 글자를 얹는 삭제 배경처럼 "면"으로만 쓴다. 흰 바탕 대비가 약
  /// 3:1 이라 밝은 면 위 글자·아이콘에는 [textDanger] 를 쓴다.
  static const Color statusOver = Color(0xFFFF6B6B);

  /// 꺼진 스위치(`AppSwitch`)의 트랙. 흰 손잡이가 또렷이 보이는 회청색이다.
  /// [flameEmptyDot]과 값이 같지만 뜻이 달라 따로 둔다. Figma 변수 없음.
  static const Color switchTrackOff = Color(0xFFA9B4C2);

  /// 성공·사용 가능 표시(초록). Figma 변수 없음.
  static const Color statusSuccess = Color(0xFF4CAF50);

  /// 즐겨찾기 별. Figma 변수 없음.
  static const Color accentStar = Color(0xFFFFC107);

  // --- 테두리 ---

  /// `border/default` 카드·입력창 테두리.
  static const Color borderDefault = Color(0xFFE0E0E0);

  /// 목록 행·구분선처럼 더 옅은 테두리. Figma 변수 없음.
  static const Color borderSubtle = Color(0xFFEEEEEE);

  /// 소셜 로그인 버튼처럼 조금 진한 테두리. Figma 변수 없음.
  static const Color borderStrong = Color(0xFFDDDDDD);

  /// 칩 테두리(푸른 회색). Figma 변수 없음.
  static const Color borderChip = Color(0xFFDDE3EB);

  /// 홈 안내 배너(`HomeNoticeBanner`)의 테두리. `navy/200` — 흰 면이 화면 바탕([bgApp])에
  /// 묻히지 않고, 테두리 없는 식사 카드와도 갈린다.
  static const Color borderHomeNotice = Color(0xFFDCE1EF);

  /// 아주 옅은 테두리·손잡이(검정 12%). Figma 변수 없음.
  static const Color borderFaint = Color(0x1F000000);

  /// `v2/divider` 하단 메뉴바 테두리·홈 날짜 줄 밑선처럼 면과 면을 가르는 1px 선.
  static const Color divider = Color(0xFFE3E7ED);

  /// 어두운 면 위 구분선(흰색 24%). Figma 변수 없음.
  static const Color dividerOnDark = Color(0x3DFFFFFF);

  /// 빈 목록 안내의 큰 아이콘. Figma 변수 없음.
  static const Color iconEmptyState = Color(0xFFDDDDDD);

  /// 사진 자리표시 같은 중립 회색 면. Figma 변수 없음.
  static const Color fillPlaceholder = Color(0xFFE2E5EA);

  /// `v2/neutral-button` 흰 카드 위 불러오는 중 틀(스켈레톤) 막대. 값은
  /// [bgNeutralButton] 과 같지만 뜻이 달라 따로 둔다.
  static const Color skeletonFill = Color(0xFFEEF1F5);

  /// `v2/neutral-button` 흰 카드 위 진행 막대의 빈 바탕(검색 화면 탄단지 비율).
  static const Color barTrackLight = Color(0xFFEEF1F5);

  /// `v2/neutral-button` 흰 카드 위 회색 꼬리표 바탕(마이 식단 '직접 입력').
  /// 글자는 [textSecondary]. 값은 [bgNeutralButton] 과 같지만 누르는 면이
  /// 아니라 따로 둔다.
  static const Color tagNeutral = Color(0xFFEEF1F5);

  // --- 반투명 변형 ---
  // 화면 코드에서 `.withValues(alpha: ...)` 를 직접 붙이지 않도록 자주 쓰는
  // 조합을 미리 만들어 둔다. 이름 끝 숫자는 불투명도(%).

  /// 처리 중 화면을 덮는 막(검정 20%).
  static const Color scrimLight = Color(0x33000000);

  /// 기록 버튼 메뉴가 펼쳐졌을 때 내용을 가리는 밝은 덮개(`bgApp` 90%). 흰 선택지가
  /// 테두리와 옅은 그림자로 떠 보이게, 어둡게 하지 않고 내용만 흐리게 물린다.
  /// Figma 변수 없음.
  static const Color scrimMenu = Color(0xE6F5F7FB);

  /// 불꽃이 안내(`HomeGuideOverlay`)가 화면을 덮는 막(검정 54%, 대화창 뒤 덮개와
  /// 같은 값). 한 곳만 뚫어 보이므로 나머지는 확실히 물린다. 그 안내만 쓴다.
  /// Figma 변수 없음.
  static const Color scrimGuide = Color(0x8A000000);

  /// 오프라인·업데이트 안내의 큰 아이콘(브랜드 85%).
  static const Color brandPrimary85 = Color(0xD9525D8B);

  /// 아바타·원형 아이콘 바탕(브랜드 12%).
  static const Color brandPrimary12 = Color(0x1F525D8B);

  /// 아주 옅은 브랜드 바탕(브랜드 8%). 달력 이동 버튼.
  static const Color brandPrimary8 = Color(0x14525D8B);

  /// 보조 버튼 테두리(브랜드 45%).
  static const Color brandPrimary45 = Color(0x73525D8B);

  /// 페이지 점의 비활성, 켜진 [AppButtonStyles.secondaryCtaContrast] 면(브랜드 25%).
  /// [bgApp] 위에서 [textStrong] 글자 대비 약 9.8:1.
  static const Color brandPrimary25 = Color(0x40525D8B);

  /// 대화창 확인 글자(브랜드 80%).
  static const Color brandPrimary80 = Color(0xCC525D8B);

  /// 대화창 취소 글자([textNeutralAction] 80%).
  static const Color textNeutralAction80 = Color(0xCC767474);

  /// 스캔 안내 칩 바탕([accentBlue] 10%).
  static const Color accentBlue10 = Color(0x1A2196F3);

  /// 어두운 면 위 반투명 흰 면(18%). 원형 아이콘 바탕·배지.
  static const Color onDarkFill18 = Color(0x2EFFFFFF);

  /// 어두운 면 위 흐린 흰 글자(80%).
  static const Color textOnDark80 = Color(0xCCFFFFFF);

  // --- 달력 ---

  /// 달력 일요일 글자. Figma 변수 없음.
  static const Color calendarSunday = Color(0xFFE0685C);

  /// 달력 토요일 글자. Figma 변수 없음.
  static const Color calendarSaturday = Color(0xFF5C86C9);

  // --- 외부 브랜드 ---
  // 각 서비스의 브랜드 가이드 색. 우리 팔레트가 아니라 바꾸지 않는다.

  /// 카카오 로그인 버튼 노랑.
  static const Color kakaoYellow = Color(0xFFFEE500);

  /// Google "G" 파랑.
  static const Color googleBlue = Color(0xFF4285F4);

  /// Google "G" 빨강(위쪽 호). 로고 그림(`GoogleLogo`) 안에서만.
  static const Color googleRed = Color(0xFFEA4335);

  /// Google "G" 노랑(왼쪽 호). 로고 그림(`GoogleLogo`) 안에서만.
  static const Color googleYellow = Color(0xFFFBBC05);

  /// Google "G" 초록(아래쪽 호). 로고 그림(`GoogleLogo`) 안에서만.
  static const Color googleGreen = Color(0xFF34A853);

  /// Apple로 로그인 버튼 검정(Apple 가이드의 검정 버튼).
  static const Color appleBlack = Color(0xFF000000);

  /// 로그인 제공자를 모를 때의 회색 배지 바탕. Figma 변수 없음.
  static const Color bgBadgeNeutral = Color(0xFFE8E8E8);

  /// 찍은 사진을 전체 화면으로 크게 보는 화면의 바탕(검정). 사진 밖이 눈에 띄지
  /// 않게 한다. 위 닫기 아이콘은 [textOnDark]. Figma 변수 없음.
  static const Color photoViewerBackdrop = Color(0xFF000000);

  // --- 공용 컴포넌트(토스트·확인 창) ---

  /// `bg/inverse`(= `navy/950`) 토스트 같은 가장 짙은 남색 면. 흰 글자 대비 15:1.
  static const Color bgInverse = Color(0xFF1D2443);

  /// `navy/100` 흰 대화창 위 밝은 말풍선 바탕. [bgApp] 은 흰 면 위에서 너무
  /// 옅어 한 단계 진하게 쓴다. [textPrimary] 글자 대비 약 13:1.
  static const Color bgBubbleLight = Color(0xFFE7EBF6);

  // 위젯 안내 창 그림(`lib/widget_guide_art.dart`, Figma 62절 762:133,
  // 잠금 화면은 64절 788:852). 위젯 모형은
  // 실제 위젯과 같은 어두운 면 토큰([flameNight]·[macroTrack] 등)을 쓴다.

  /// `navy/100` 그림 바탕(흐린 홈 화면)이자 위젯 고르는 화면의 검색창·고른 메뉴 줄.
  static const Color widgetGuideBackdrop = Color(0xFFE7EBF6);

  /// `navy/300` 앱 아이콘 자리에 붙은 빼기 배지.
  static const Color widgetGuideBadge = Color(0xFFB5BDD8);

  /// `navy/200` 편집 메뉴 테두리. 그림자 대신 아이콘 자리와 가른다.
  static const Color widgetGuideMenuBorder = Color(0xFFDCE1EF);

  /// 길게 누르는 곳의 세 겹 원. 가운데는 불꽃이 몸 색이고, 바깥 둘은 그 색
  /// 22%·38%를 [widgetGuideBackdrop] 위에 차례로 겹친 값이다. Figma 변수 없음.
  static const Color widgetGuideTouch = flameBody;
  static const Color widgetGuideTouchMid = Color(0xFFF3C995);
  static const Color widgetGuideTouchOuter = Color(0xFFECDCCD);

  /// 잠금 화면 장의 같은 원. 같은 비율로 [flameNight] 위에 겹친 값이다.
  static const Color widgetGuideTouchMidOnDark = Color(0xFF96704C);
  static const Color widgetGuideTouchOuterOnDark = Color(0xFF564D57);

  /// `navy/200` 여러 장짜리 대화창(`AppPagedDialog`)에서 지금 장이 아닌 점.
  /// 지금 장은 [flameNight].
  static const Color dialogPageDot = Color(0xFFDCE1EF);

  /// `v2/neutral-button` 확인 창의 취소처럼 중립 버튼 면.
  static const Color bgNeutralButton = Color(0xFFEEF1F5);

  /// `v2/danger` 삭제·탈퇴처럼 되돌릴 수 없는 동작 버튼의 면(흰 글자 대비 4.55:1).
  /// [statusOver] 는 흰 글자 대비가 약 3:1 이라 버튼 면으로 쓰지 않는다.
  static const Color dangerFill = Color(0xFFD93A3F);

  /// 홈 머리줄 공지 벨과 공지사항 피드의 '새 공지' 점(Figma 36절 502:2200).
  /// 값은 [dangerFill]과 같지만 삭제 면이 아니라 안 읽음 표시라 따로 둔다.
  /// 글자를 얹지 않는다.
  static const Color noticeUnread = dangerFill;

  /// [bgInverse] 위 성공 아이콘(민트). Figma 는 `status/remain` 을 쓰지만
  /// "남은 칼로리" 뜻과 섞이지 않게 따로 둔다.
  static const Color onInverseSuccess = Color(0xFF5FE0A6);

  /// [bgInverse] 위 오류 아이콘(코랄). Figma 는 `status/over` 를 쓰지만
  /// "목표 초과" 뜻과 섞이지 않게 따로 둔다.
  static const Color onInverseDanger = Color(0xFFFF6B6B);
}
