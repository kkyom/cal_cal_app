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

  /// `bg/app` 화면 바탕(회색).
  static const Color bgApp = Color(0xFFF2F2F2);

  /// `bg/surface` 카드·시트·대화창 바탕.
  static const Color bgSurface = Color(0xFFFFFFFF);

  /// `bg/icon-tile` 식사 아이콘 같은 작은 타일 바탕.
  static const Color bgIconTile = Color(0xFFF0F4FA);

  /// 목록 행·보조 카드 바탕. Figma 변수 없음.
  static const Color bgSubtle = Color(0xFFF8F8F8);

  /// 회색 입력창 바탕(설정·알림 편집). Figma 변수 없음.
  static const Color bgField = Color(0xFFEDEDED);

  /// 연한 푸른 입력창 바탕(음식 검색 직접 입력). Figma 변수 없음.
  static const Color bgFieldTint = Color(0xFFF6F8FB);

  /// 선택된 항목 바탕(연한 파랑). Figma 변수 없음.
  static const Color bgSelected = Color(0xFFEAF0FB);

  /// 키보드 위 완료 바 바탕. Figma 변수 없음.
  static const Color bgKeyboardBar = Color(0xFFE7ECF3);

  // --- 브랜드 ---

  /// `brand/primary` 네이비. 주요 버튼·강조·대시보드 카드.
  static const Color brandPrimary = Color(0xFF3F5F8B);

  /// `brand/primary-tint` primary 10%. 알약 버튼 바탕.
  static const Color brandPrimaryTint = Color(0x1A3F5F8B);

  /// `brand/goal-calendar` 목표일 캘린더 머리 색.
  static const Color brandGoalCalendar = Color(0xFF5B8DD6);

  /// 강조용 밝은 파랑(검색 화면 추가 버튼 등). 매크로 단백질 색과 값은 같지만
  /// 의미가 달라 따로 둔다. Figma 변수 없음.
  static const Color accentBlue = Color(0xFF2196F3);

  // --- 글자 ---

  /// `text/primary` 검정 87%. 본문 기본.
  static const Color textPrimary = Color(0xDD000000);

  /// `text/strong` 검정. 목록 제목처럼 가장 진한 글자.
  static const Color textStrong = Color(0xFF000000);

  /// `text/secondary` 검정 55%. 부제·보조 설명.
  static const Color textSecondary = Color(0x8C000000);

  /// `text/tertiary` 검정 45%. 단위·캡션.
  static const Color textTertiary = Color(0x73000000);

  /// `text/muted` 검정 38%. 비활성·자리표시.
  static const Color textMuted = Color(0x61000000);

  /// `text/on-dark` 어두운 바탕 위 글자.
  static const Color textOnDark = Color(0xFFFFFFFF);

  /// `text/on-dark-muted` 어두운 바탕 위 흐린 글자(흰색 70%).
  static const Color textOnDarkMuted = Color(0xB3FFFFFF);

  /// `text/macro-label` 대시보드 카드의 매크로 수치 글자.
  static const Color textMacroLabel = Color(0xFFD9E2F2);

  /// `text/danger` 밝은 면(흰색·회색 바탕) 위의 오류 문구와 파괴적 동작(삭제
  /// 글자·삭제 아이콘). 흰 바탕 대비 약 10:1 로 글자에 쓸 수 있다.
  /// 어두운 면·진행 바의 "초과" 표시는 [statusOver] 를 쓴다.
  static const Color textDanger = Color(0xFFB3261E);

  /// 진한 남색 잉크. 큰 제목·안내 화면 제목. Figma 변수 없음.
  static const Color textInk = Color(0xFF1F2D3D);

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

  // --- 매크로 ---

  /// `macro/carb` 탄수화물.
  static const Color macroCarb = Color(0xFF34C759);

  /// `macro/protein` 단백질.
  static const Color macroProtein = Color(0xFF2196F3);

  /// `macro/fat` 지방.
  static const Color macroFat = Color(0xFFF5A623);

  /// 식이섬유(직접 기록 입력 카드). Figma 변수 없음.
  static const Color macroFiber = Color(0xFF8D6E63);

  // 목표 설정·수정 화면의 비율 막대 색. 대시보드 매크로 색과 팔레트가 달라
  // 따로 둔다. Figma 변수 없음.
  static const Color goalBarCarb = Color(0xFFFFCE54);
  static const Color goalBarProtein = Color(0xFFF6D55C);
  static const Color goalBarFat = Color(0xFF4B89DC);

  // --- 상태 ---

  /// `status/remain` 남은 칼로리(민트).
  static const Color statusRemain = Color(0xFF5FE0A6);

  /// `status/over` 목표 초과(코랄). 진행 바, 네이비 카드 같은 어두운 면 위
  /// 수치, 흰 글자를 얹는 삭제 배경처럼 "면"으로만 쓴다. 흰 바탕 대비가 약
  /// 3:1 이라 밝은 면 위 글자·아이콘에는 [textDanger] 를 쓴다.
  static const Color statusOver = Color(0xFFFF6B6B);

  /// 성공·사용 가능 표시(초록). Figma 변수 없음.
  static const Color statusSuccess = Color(0xFF4CAF50);

  /// `achievement/good` 캘린더 점: 목표 달성.
  static const Color achievementGood = Color(0xFF06E563);

  /// `achievement/warn` 캘린더 점: 목표 근접.
  static const Color achievementWarn = Color(0xFFFFA200);

  /// `achievement/bad` 캘린더 점: 목표 벗어남.
  static const Color achievementBad = Color(0xFFFF1702);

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

  /// 아주 옅은 테두리·손잡이(검정 12%). Figma 변수 없음.
  static const Color borderFaint = Color(0x1F000000);

  /// `v2/divider` 하단 메뉴바 윗선처럼 면과 면을 가르는 1px 선.
  static const Color divider = Color(0xFFE3E7ED);

  /// 어두운 면 위 구분선(흰색 24%). Figma 변수 없음.
  static const Color dividerOnDark = Color(0x3DFFFFFF);

  /// 빈 목록 안내의 큰 아이콘. Figma 변수 없음.
  static const Color iconEmptyState = Color(0xFFDDDDDD);

  /// 사진 자리표시 같은 중립 회색 면. Figma 변수 없음.
  static const Color fillPlaceholder = Color(0xFFE2E5EA);

  // --- 반투명 변형 ---
  // 화면 코드에서 `.withValues(alpha: ...)` 를 직접 붙이지 않도록 자주 쓰는
  // 조합을 미리 만들어 둔다. 이름 끝 숫자는 불투명도(%).

  /// 처리 중 화면을 덮는 막(검정 20%).
  static const Color scrimLight = Color(0x33000000);

  /// 오프라인·업데이트 안내의 큰 아이콘(브랜드 85%).
  static const Color brandPrimary85 = Color(0xD93F5F8B);

  /// 아바타·원형 아이콘 바탕(브랜드 12%).
  static const Color brandPrimary12 = Color(0x1F3F5F8B);

  /// 아주 옅은 브랜드 바탕(브랜드 8%). 달력 이동 버튼.
  static const Color brandPrimary8 = Color(0x143F5F8B);

  /// 보조 버튼 테두리(브랜드 45%).
  static const Color brandPrimary45 = Color(0x733F5F8B);

  /// 비활성 주요 버튼 바탕(브랜드 40%).
  static const Color brandPrimary40 = Color(0x663F5F8B);

  /// 페이지 점의 비활성(브랜드 25%).
  static const Color brandPrimary25 = Color(0x403F5F8B);

  /// 대화창 확인 글자(브랜드 80%).
  static const Color brandPrimary80 = Color(0xCC3F5F8B);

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

  /// 로그인 제공자를 모를 때의 회색 배지 바탕. Figma 변수 없음.
  static const Color bgBadgeNeutral = Color(0xFFE8E8E8);

  // --- 공용 컴포넌트(토스트·확인 창) ---

  /// `v2/ink` 토스트 같은 짙은 남색 면. [textInk] 와 값이 같지만 글자가 아니라
  /// 면으로 쓰므로 따로 둔다.
  static const Color bgInverse = Color(0xFF1F2D3D);

  /// `v2/neutral-button` 확인 창의 취소처럼 중립 버튼 면.
  static const Color bgNeutralButton = Color(0xFFEEF1F5);

  /// `v2/danger` 삭제·탈퇴처럼 되돌릴 수 없는 동작 버튼의 면(흰 글자 대비 4.55:1).
  /// [statusOver] 는 흰 글자 대비가 약 3:1 이라 버튼 면으로 쓰지 않는다.
  static const Color dangerFill = Color(0xFFD93A3F);

  /// [bgInverse] 위 성공 아이콘(민트). Figma 는 `status/remain` 을 쓰지만
  /// "남은 칼로리" 뜻과 섞이지 않게 따로 둔다.
  static const Color onInverseSuccess = Color(0xFF5FE0A6);

  /// [bgInverse] 위 오류 아이콘(코랄). Figma 는 `status/over` 를 쓰지만
  /// "목표 초과" 뜻과 섞이지 않게 따로 둔다.
  static const Color onInverseDanger = Color(0xFFFF6B6B);
}
