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

  /// 하단 시트의 좌우 여백. 머리(`AppSheetHeader`)와 본문이 같은 값을 써야 해서
  /// 시트 바깥 여백은 이 토큰으로만 준다(화면 여백 `screenHorizontal`과 다르다).
  static const double sheetHorizontal = xl;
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

  /// 작은 알약 버튼(`AppButtonStyles.pillTonalSmall`)의 보이는 높이. 탭 영역은
  /// 둘레의 투명한 여백까지 [minTouch]다. Figma 변수 없음.
  static const double pillSmallHeight = 32;

  /// 화면 하단 주요 동작 버튼 높이.
  static const double primaryButtonHeight = 52;

  /// 입력창(`AppTextField`) 칸 높이. Figma Input Field.
  static const double inputHeight = 56;

  /// 토스트 최소 높이. Figma Toast.
  static const double toastMinHeight = 52;

  /// 하단 메뉴바(내용 위에 뜬 알약) 칸의 최소 높이. 선택한 칸은 이 크기의
  /// 알약이 아이콘과 글자를 함께 감싼다. 바는 여기에 안쪽 여백 4씩을 더한 64다.
  /// 글자를 키우면 레이블 높이만큼 늘어난다(`AppTabBar.heightFor`).
  /// Figma 12절 D(177:3772).
  static const double tabBarItemMinHeight = 56;

  /// 하단 메뉴바 위에 뜬 기록 버튼(원)의 지름.
  static const double recordButton = 56;

  /// 기록 버튼 메뉴(`RecordMenu`) 선택지 한 줄의 최소 높이와 그 안 아이콘 원의 지름.
  static const double recordMenuItemMinHeight = 56;
  static const double recordMenuIcon = 40;

  /// 기록 방법 시트의 선택지 한 줄 최소 높이. Figma Sheet Option v2.
  static const double sheetOptionMinHeight = 76;

  /// 시트 선택지(`SheetOption`) 왼쪽 아이콘 칸의 한 변과 그 안 아이콘 크기.
  /// 홈 식사 카드와 같은 값이다: 타일 없이 칸 가운데에 그림만 둔다. Lucide
  /// 아이콘은 28 상자 안에 그림이 23쯤 차서 식사 그림(22~23)과 크기가 맞는다.
  static const double sheetOptionIconCell = mealIconTile;
  static const double sheetOptionIcon = mealIcon;

  // --- 음식 검색 (Figma 19절) ---

  /// 검색창 높이(알약). 탭 영역 하한과 같다.
  static const double searchFieldHeight = 48;

  /// 검색창 '검색어 지우기' 원의 지름과 그 안 x 아이콘 크기. 누르는 칸은
  /// `IconButton` 기본 48 그대로라 원만 작게 그린다. Lucide `x`는 상자의 가운데
  /// 절반에 그려지므로 14면 원 안에 약 7 너비로 들어간다.
  static const double searchClearCircle = 18;
  static const double searchClearGlyph = 14;

  /// 직접 기록 시트의 "먹은 양" 칸 폭(음식명 칸 옆, 단위 g 포함).
  static const double directAmountFieldWidth = 104;

  /// 검색 전 안내의 옅은 돋보기.
  static const double emptyStateIcon = 40;

  /// 검색 결과 스켈레톤: 이름 막대 두께 / 나머지 막대 두께 / 막대 사이.
  static const double skeletonTitleHeight = 16;
  static const double skeletonLineHeight = 12;
  static const double skeletonGap = 8;

  // --- 마이 식단 카테고리(Figma 60절) ---

  /// 카테고리 알약과 폴더 추가 버튼의 보이는 높이. 탭 영역은 [minTouch] 48이다.
  static const double categoryPillHeight = 40;

  /// 시트 안 카테고리 한 줄(고르기·순서 바꾸기)의 최소 높이.
  static const double categoryRowMinHeight = 56;

  /// 만들기 시트의 이모지 원 지름 / 그 안 이모지 / 오른쪽 아래 배지(+·연필) 지름.
  static const double categoryAvatar = 96;
  static const double categoryAvatarEmoji = 44;
  static const double categoryAvatarBadge = 32;

  /// 이모지를 고르기 전 원 안의 폴더 아이콘.
  static const double categoryAvatarIcon = 36;

  /// 배지를 원과 가르는 흰 테두리.
  static const double categoryAvatarBadgeBorder = 2;

  /// 이모지 고르기 한 칸과 그 안 이모지. 좁은 화면에서는 칸 폭이 줄어든다.
  static const double emojiCell = 52;
  static const double emojiGlyph = 28;

  /// 여럿 고르기의 체크 원 지름과 고르지 않은 원의 테두리.
  static const double checkCircle = 24;
  static const double checkCircleBorder = 2;

  // --- 음식 상세(섭취량 조절기) ---

  /// 섭취량 숫자 칸의 폭(+/− 버튼 사이, 단위 글자 제외).
  static const double detailAmountFieldWidth = 110;

  /// 섭취량 칸 밑줄과 +/− 원 테두리의 굵기 / 칸을 누르고 있을 때 밑줄 굵기.
  static const double detailAmountLine = 1.5;
  static const double detailAmountLineFocused = 2;

  // --- 사진 인식 화면(Figma 21절 다듬은 안) ---

  /// 사진 오른쪽 아래 "크게 보기" 흰 원의 지름(안에 `iconXs` 아이콘). 사진 전체가
  /// 누름 영역이라 이 원은 표시일 뿐이다.
  static const double photoExpandBadge = 32;

  /// 인식이 잘 됐을 때 결과 면(요약 카드·첫 입력칸) 윗선에 걸쳐 빼꼼 내민
  /// 불꽃이([FlamePeek])의 자르기 전 상자 높이. 보이는 높이는 이것의 0.62배다.
  static const double scanResultPeekHeight = 80;

  /// 온보딩 목표 점검의 탄수화물 카드 오른쪽 끝 윗선에 걸친 빼꼼 불꽃이
  /// ([FlamePeek])의 자르기 전 상자 높이. 카드(약 72)가 낮아 사진 인식 결과(80)
  /// 보다 작다. 보이는 높이는 약 40.
  static const double reviewPeekHeight = 64;

  /// 분석 중 사진 아래 가운데의 카메라 불꽃이([ScanAnalyzingFlame]) 상자 높이.
  /// 사진 · 남은 횟수 · 불꽃이 · 문구 두 줄 · 취소가 작은 폰(SE, 667)에서도
  /// 스크롤 없이 거의 들어가는 크기. 빼꼼 불꽃이(80)보다 조금 크다.
  static const double scanAnalyzingMascotHeight = 88;

  /// 온보딩 신체 정보 → 목표 점검 사이 계산 연출의 돋보기 불꽃이
  /// ([OnboardingCalcFlame], 136×132 상자) 높이. 분석 중 카메라 불꽃이(88)와
  /// 불꽃이 크기가 같도록 88 × 132/120으로 둔다.
  static const double goalCalcMascotHeight = 96.8;

  // --- 홈 식단 기록 (Figma 15절 A·E-A·M2) ---

  /// 식사 카드 한 줄의 최소 높이와 왼쪽 아이콘 칸의 한 변. 칸은 바탕 없는
  /// 자리이고, '사진으로 기록' 배너도 같은 칸을 쓴다.
  static const double mealCardMinHeight = 72;
  static const double mealIconTile = 40;

  /// 식사 카드 아이콘(`MealIcon`)의 한 변. 타일 없이 그림만 크게 둔다
  /// (Figma 35절 가). 글자 두 줄 높이(38)의 74%.
  static const double mealIcon = 28;

  /// 목록 끝 '간식 추가' 점선 칸의 높이·선 굵기·점선 길이·점선 사이.
  static const double mealAddSlotHeight = 56;
  static const double mealAddSlotBorder = 1.5;
  static const double mealAddSlotDash = 6;
  static const double mealAddSlotDashGap = 4;

  /// 순서 바꾸기에서 끄는 카드의 남색 테두리 굵기.
  static const double mealDragBorder = 2;

  /// 홈 '사진으로 기록' 배너의 불꽃이 카메라(`FlameCameraIcon`) 폭(높이 22.5).
  /// 바로 아래 식사 카드처럼 타일 없이 [mealIconTile] 칸 가운데에 둔다. 식사
  /// 아이콘([mealIcon], 28)은 칸 안에 그림이 22~23만 차므로, 꽉 찬 잉크 면인
  /// 카메라는 높이를 그 그림 높이에 맞춘다(Figma 35절 가).
  static const double photoBannerCamera = 30;

  // --- 대시보드 카드·불꽃이 (Figma F/Dashboard Card 다, Flame Mark, Week Strip) ---

  /// 카드의 불꽃이 상자. 말풍선 꼬리는 이 상자 가운데를 가리킨다.
  static const double flameBoxWidth = 72;
  static const double flameBoxHeight = 66;

  /// 상자 안 불꽃이 높이(136×120 시안 상자의 0.495배).
  static const double flameMascotHeight = 59.4;

  /// 런치 화면과 앱 시작 로딩 화면의 불꽃이 높이(시안 상자의 1.5배, 폭 204).
  /// iOS 런치 화면 그림(`LaunchFlame`)이 이 크기로 만들어져 있다. 바꾸면
  /// `tool/launch_flame/render.dart`로 그림을 다시 만든다. 15의 배수로 두면
  /// 폭이 정수로 떨어진다.
  static const double launchMascotHeight = 180;

  // --- 강제 업데이트 화면 (Figma 27절 '불꽃이 가' 383:67) ---

  /// 맨 위 그림(폰 아이콘 + 둘레 불꽃이 셋)의 자리. 아래끝이 바닥선이라 폰
  /// 그림과 불꽃이(졸린 불꽃이는 베개)의 아래끝이 여기에 닿는다. 폭은 가장
  /// 바깥 졸린 불꽃이의 베개까지 좌우를 같게 잡았다(폰이 화면 가운데에 남는다).
  static const double forceUpdateArtWidth = 224;
  static const double forceUpdateArtHeight = 72;

  /// 가운데 폰 아이콘(Material `system_update_rounded`) 크기.
  static const double forceUpdateIcon = 64;

  /// 불꽃이 셋의 상자 높이. 크기 고정 그림이라 몸통은 상자의 0.72배다:
  /// 자라는 60(몸통 43), 졸린 42(몸통 30), 완성한 56(몸통 40).
  static const double forceUpdateFlameGrowing = 60;
  static const double forceUpdateFlameSleepy = 42;
  static const double forceUpdateFlameReached = 56;

  /// 바텀시트 맨 위 손잡이 막대(폭×높이). 색은 `AppColors.borderChip`.
  static const double sheetHandleWidth = 36;
  static const double sheetHandleHeight = 4;

  /// 말풍선 최소 폭(짧은 문구에서도 꼬리가 둥근 모서리에 걸리지 않게).
  static const double bubbleMinWidth = 88;

  /// 말풍선 꼬리(위쪽 삼각형) 폭·높이.
  static const double bubbleTailWidth = 14;
  static const double bubbleTailHeight = 8;

  /// 대화창 머리(`AppDialog.header`)의 불꽃이 높이. 옆 말풍선 한 줄보다 조금
  /// 크게 둔다. Figma 변수 없음.
  static const double dialogMascotHeight = 64;

  /// 불꽃이 안내(`HomeGuideOverlay`) 말풍선 옆 불꽃이 높이. Figma 섹션 11(164:2652).
  static const double guideMascotHeight = 80;

  /// 매크로 막대 두께.
  static const double macroBarHeight = 10;

  /// 주간 줄·캘린더 칸의 Flame Mark 와 그 둘레(오늘 표시 링).
  static const double flameMark = 28;
  static const double flameMarkRing = 34;

  /// 홈 머리줄에서 두 화살표 사이 날짜 묶음(날짜 + 오늘·요일 꼬리표) 칸의 폭.
  /// 가장 넓은 '12.28 오늘'(iOS 글꼴로 약 110)이 들어가는 값으로 고정해, 날짜가
  /// 바뀌어도 화살표가 움직이지 않는다. 글자 배율만큼 함께 늘린다. Figma 변수 없음.
  static const double homeDateWidth = 112;

  /// 머리줄·범례에 쓰는 작은 Flame Mark.
  static const double flameMarkSmall = 20;

  /// 불꽃이 도감 뱃지(`FlameBadgeTile`) 지름: 도감 판의 한 칸 / 뱃지를 눌러 연
  /// 시트 / 기록 탭의 도감 줄. Figma 변수 없음.
  static const double flameBadge = 72;
  static const double flameBadgeLarge = 120;
  static const double flameBadgeRow = 40;

  /// 공지사항 피드의 프로필 그림(`FlameBadgeTile`) 지름과 새 글 점 지름.
  /// Figma 36절(502:2200).
  static const double noticeAvatar = 40;
  static const double noticeNewDot = 6;

  /// 공지사항 프로필 그림 안 불꽃이 상자(136×120) 높이. 원 지름의 0.81배로,
  /// 도감 뱃지(0.55배, 소품까지 원 안에 들게)보다 크다. Figma 36절(504:4533).
  static const double noticeAvatarMascot = 32.4;

  /// 기록 탭 공유 이미지의 논리 폭과 두 모양의 높이(스토리용 9:16 / 게시물용
  /// 4:5). 이 크기를 3배로 찍어 1080px 이미지가 된다. Figma 14절(214:3567).
  static const double shareImageWidth = 360;
  static const double shareStoryHeight = 640;
  static const double sharePostHeight = 450;

  /// 스토리용 공유 이미지에서 위아래로 비우는 높이(240px). 스토리 화면이
  /// 계정 줄과 답장 칸으로 덮는 자리다.
  static const double shareStorySafeInset = 80;

  /// 공유 이미지 달력 칸의 Flame Mark. 오늘 링이 없어 앱 달력(28)보다 작다.
  static const double shareFlameMark = 24;

  /// 공유 이미지의 불꽃이 높이: 스토리용(카드 위, 말풍선 옆) / 게시물용(카드 머리).
  /// 스토리용은 말풍선 아래끝을 몸통 아래끝에 맞췄을 때 꼬리가 눈높이에 오는 크기,
  /// 게시물용은 몸통이 달 이름 윗부분부터 '기록한 날' 아래끝까지 오는 크기다.
  static const double shareMascotHeight = 70;
  static const double shareMascotHeightCompact = 50;

  /// 게시물용 겨울 꾸밈(Figma 20절 바-1 353:1705): 달력 카드를 [shareWinterCardScale]
  /// (86%)로 줄이고, 둘레 전구 줄 바깥으로 [shareWinterNameGap] 띄워 앱 이름을
  /// 둔다. 이 묶음은 위 [shareWinterCardTop]·아래 [shareWinterContentBottom](바닥 눈
  /// 자리)을 뺀 자리(28~413) 가운데에 온다. 시안 카드(높이 342)는 이 자리를 꽉
  /// 채우고(카드 28~370, 앱 이름 393~413), 5주 달은 조금 낮아 가운데에, 6주 달은
  /// 넘쳐서 통째로 조금(약 95%) 줄어든다.
  static const double shareWinterCardScale = 0.861;
  static const double shareWinterCardTop = 28;
  static const double shareWinterNameGap = 23;
  static const double shareWinterContentBottom = 37;

  /// 눈 온 날 꾸밈(Figma 44절). 카드 위에 쌓인 눈은 카드 머리 글자에 닿지 않게
  /// 카드 폭 312 기준으로 스토리용 [shareSnowCapLift] / 게시물용
  /// [shareSnowCapLiftCompact] 올린다. 불꽃이·말풍선 자리는 다른 바탕과 같고,
  /// 게시물용 자리는 겨울 꾸밈과 같다.
  static const double shareSnowCapLift = 2;
  static const double shareSnowCapLiftCompact = 5.8;

  /// 게시물용 2027 새해(Figma 46-2 620:4412): 카드 크기와 위 여백은 겨울 꾸밈과
  /// 같고, 아래에 해와 숫자가 설 자리 [shareNewYearContentBottom]을 비우려고 앱
  /// 이름을 카드에서 [shareNewYearNameGap]만 띄운다.
  static const double shareNewYearNameGap = 10;
  static const double shareNewYearContentBottom = 50;

  /// 무료 사용자가 꾸며본 이미지의 사선 워터마크(Figma 50절 640:4292): 줄 사이와
  /// 한 줄 안 앱 이름 사이. 이미지 논리 크기(폭 360) 기준이다.
  static const double shareWatermarkLineGap = 78;
  static const double shareWatermarkTextGap = 56;

  /// 공유 미리보기 시트에서 이미지를 줄여 보이는 배율. 폭 360 화면에서
  /// [sharePreviewScale](0.5, 180×320)이고, 넓은 화면은 양옆 칸 자리
  /// ([sharePickerSideWidth])를 뺀 폭을 다 쓰게 키운다(폭 402에서 222×395).
  /// 시트가 화면을 다 덮지 않게 [sharePreviewMaxScale]과 화면 높이의
  /// [sharePreviewMaxScreenFraction]까지만 키운다(낮은 화면에서도 0.5보다 줄이지는
  /// 않는다).
  static const double sharePreviewScale = 0.5;
  static const double sharePreviewMaxScale = 0.7;
  static const double sharePreviewMaxScreenFraction = 0.46;

  /// 공유 미리보기 시트의 꾸미기 고르기 칸(구독 전용, Figma 20절 시트 가 291:903).
  /// 두 줄 모두 누르는 칸 [sharePickerFlameTile](48) 안에 원 [sharePickerFlameDisc]
  /// (40)이고, 불꽃이는 높이 [sharePickerMascotHeight](24)다. 고른 칸은 누르는 칸
  /// 안쪽에 [sharePickerRing](2) 테를 두른다. 바탕색 여덟 칸 줄은 미리보기 높이를
  /// 넘고 불꽃이 칸 줄도 모은 만큼 길어져, 둘 다 창 안에서 스크롤한다. 창은 전체 화면
  /// 미리보기와 위아래 끝이 같고, 그 안에 5.5칸이 딱 들게 칸 사이를 벌린다(360폭 약
  /// 11, 402폭 약 14). 마지막 칸이 반쯤 잘려 보여 아래에 더 있는 것을 알린다(Figma
  /// 42절 571:3985). [sharePickerFlameGap](6)은 구독 화면 예시의 불꽃이 칸 사이다.
  ///
  /// 위 크기는 폭 360 화면 값이고, 넓은 화면은 미리보기를 키운 만큼 칸과 테를 함께
  /// 키운다(폭 402에서 약 1.23배: 누르는 칸 59). 칸 줄이 놓이는 옆 자리 폭은
  /// [sharePickerSideWidth](66)를 넘지 않는다: 폭 360 화면에서 미리보기(180) 양옆에
  /// 남는 폭이라, 넓은 시트(iPad 560)에서도 칸이 미리보기 곁에 붙는다. 그래서 칸도
  /// [sharePickerMaxCellScale]배(누르는 칸 60)까지만 키운다.
  ///
  /// [sharePickerSwatch](36)는 구독 화면 예시의 색 원 지름이자, 색 칸 그림을 그리는
  /// 판의 크기다.
  static const double sharePickerFlameTile = 48;
  static const double sharePickerFlameDisc = 40;
  static const double sharePickerMascotHeight = 24;
  static const double sharePickerFlameGap = 6;
  static const double sharePickerSwatch = 36;
  static const double sharePickerRing = 2;
  static const double sharePickerSideWidth = 66;
  static const double sharePickerMaxCellScale = 1.25;

  /// 기록 탭 달 요약 카드(구독 전용): 머리줄("N월 리포트") 최소 높이와 말풍선 옆
  /// 불꽃이 높이. Figma 시안 '가'(폭 320에서 카드 높이 약 168). Figma 변수 없음.
  static const double summaryHeaderMinHeight = 24;
  static const double summaryMascotHeight = 40;

  /// 달 요약 카드의 잠긴 모양(무료 사용자, Figma 33절 라 425:352): 숫자 자리를
  /// 가리는 회색 막대 폭. 높이는 [skeletonTitleHeight]. Figma 변수 없음.
  static const double summaryLockedBarWidth = 72;

  /// 구독 화면(페이월, Figma 32절 2차 안): 머리 블록의 카메라 든 불꽃이 높이
  /// (위젯 그림 24-1d의 1.15배), 혜택 아이콘 타일과 그림, 고른 상품 카드 테두리,
  /// 혜택 카드가 머리 블록 밤색에 겹쳐 올라가는 높이. Figma 변수 없음.
  static const double paywallMascotHeight = 138;
  static const double paywallBenefitTile = 48;
  static const double paywallBenefitIcon = 32;
  static const double paywallPlanBorderSelected = 2.5;
  static const double paywallHeroOverlap = 20;

  /// 상품 카드의 라디오 지름과 고르지 않은 라디오 테두리 두께, 가격을 불러오는 중
  /// 가격 자리 회색 막대 폭.
  static const double paywallRadio = 22;
  static const double paywallRadioBorder = 2;
  static const double paywallPriceSkeletonWidth = 76;

  /// 구독 화면의 기능 설명 구역(상품 카드 아래, Figma 32절 바 471:317). 예시 그림은
  /// 이 폭을 기준으로 그리고, 화면이 더 좁으면 통째로 줄인다. Figma 변수 없음.
  static const double paywallExampleWidth = 320;

  /// 리포트 예시(Figma 471:397): 한마디 카드의 불꽃이 높이, 하루 평균 막대 그래프
  /// 높이와 막대 윗모서리, 탄단지 원 그래프의 지름·선 두께, 범례 점.
  static const double paywallCoachMascotHeight = 96;
  static const double paywallChartHeight = 64;
  static const double paywallChartBarRadius = 3;
  static const double paywallDonut = 60;
  static const double paywallDonutStroke = 13;
  static const double paywallLegendDot = 6;

  /// 리포트 예시 시상대: 1·2·3등 단 높이와 단 위 불꽃이 높이(순위가 낮을수록
  /// 작다). 단 윗모서리는 `AppRadius.md`.
  static const double paywallPodiumFirst = 84;
  static const double paywallPodiumSecond = 60;
  static const double paywallPodiumThird = 44;
  static const double paywallPodiumMascotFirst = 60;
  static const double paywallPodiumMascotSecond = 45;
  static const double paywallPodiumMascotThird = 35;

  /// 공유 꾸미기 예시(Figma 471:504): 공유 이미지 셋을 겹쳐 놓는 상자, 가운데·양옆
  /// 이미지를 줄이는 배율, 양옆을 기울이는 각도(도), 가운데 이미지 둘레의 띠 색
  /// 테두리. 고르기 칸 두 줄은 시안 크기의 칸을 [paywallPickerScale]로 줄여 놓는다.
  static const double paywallShareSamplesWidth = 320;
  static const double paywallShareSamplesHeight = 296;
  static const double paywallShareSampleScale = 0.44;
  static const double paywallShareSampleSideScale = 0.36;
  static const double paywallShareSampleTiltDegrees = 7;
  static const double paywallShareSampleBorder = 4;
  static const double paywallPickerScale = 0.84;

  /// 불꽃이 리포트 화면(구독 전용): 한마디 카드의 말풍선 옆 불꽃이 상자 높이와,
  /// 그 상자 위 빈 자리 가운데 잘라 쓰는 높이(제목과 불꽃이 머리 사이가 벌어지지
  /// 않게), 그래프 막대의 최소 높이. Figma 34절 라(463:1726). Figma 변수 없음.
  static const double reportMascotHeight = 96;
  static const double reportMascotTopCrop = 20;

  /// 불꽃이 리포트 결론의 형광펜 면이 글자 좌우로 나가는 폭.
  static const double reportMarkerBleed = 3;

  /// 홈 월초 리포트 안내 배너의 짚는 불꽃이 상자 높이와 위를 잘라 쓰는 높이(보이는
  /// 높이 약 43). 리포트 한마디 카드와 같은 비율로 줄였다. Figma 58절 712:2012.
  static const double reportReadyMascotHeight = 57;
  static const double reportReadyMascotTopCrop = 12;
  static const double reportBarGap = 2;

  /// 기록한 날 카드의 불꽃이 그림표(Figma 34절 라 463:1910): 날마다 불꽃이 하나의
  /// 폭(높이는 몸통 비율로 약 27.1), 가로·세로 간격. 글자를 키워도 그대로다.
  static const double reportTallyWidth = 23;
  static const double reportTallyGapX = 3;
  static const double reportTallyGapY = 4;

  /// 지난달과 비교 카드(Figma 34절 라 470:2096): 막대 폭·한 쌍의 사이·가장 큰
  /// 막대 높이·윗모서리, 값 글자와 막대 사이, 막대와 달 이름 사이.
  static const double reportCompareBarWidth = 30;
  static const double reportCompareBarGap = 8;
  static const double reportCompareBarMaxHeight = 56;
  static const double reportCompareBarRadius = 6;
  static const double reportCompareValueGap = 1;
  static const double reportCompareMonthGap = 4;

  /// 지난달 기록이 없을 때 안내 옆 불꽃이 높이(Figma 470:2138).
  static const double reportCompareMascotHeight = 56;

  /// 하루 평균 카드의 가장 많이·적게 먹은 날 타일 앞 원 지름과, 원·이름·값 사이
  /// (Figma 463:1948).
  static const double reportDayTileBadge = 32;
  static const double reportDayTileGap = 10;

  /// 탄단지 칸 아래 '목표까지' 막대 두께(끝은 두께의 반으로 둥글린다,
  /// Figma 464:1731).
  static const double reportMacroBarHeight = 6;

  /// 불꽃이 리포트 하루 평균 카드의 날마다 막대 그래프(Figma 34절, Figma 변수
  /// 없음): 막대가 서는 높이, 막대 폭의 상한과 칸에서 차지하는 몫, 막대 윗모서리를
  /// 폭의 얼마로 둥글릴지, 목표 점선의 선·틈 길이, 값 글자와 막대 사이 틈, 누른
  /// 날 꼬리표의 안쪽 여백, 누르지 않은 막대의 옅기.
  static const double reportChartHeight = 112;
  static const double reportChartBarMaxWidth = 16;
  static const double reportChartBarShare = 0.6;

  /// 종이 전체 폭으로 그리는 PDF 의 막대 폭 상한(Figma 63절 779:8161). 화면 값을
  /// 그대로 쓰면 넓은 칸에서 막대가 가늘어 보인다.
  static const double reportChartBarMaxWidthWide = 28;
  static const double reportChartBarRadiusShare = 0.3;
  static const double reportChartDash = 3;
  static const double reportChartLabelGap = 3;
  static const double reportChartTagPaddingH = 8;
  static const double reportChartTagPaddingV = 4;
  static const double reportChartDimOpacity = 0.35;

  /// 그래프의 가는 선(바닥 선·목표 점선·올린 값 글자를 잇는 선) 두께.
  static const double reportChartLine = 1;

  /// 불꽃이 리포트 PDF 한 쪽(Figma 63절 779:7942): A4 를 포인트로 잰 크기, 위·좌우·
  /// 아래 여백, 카드를 놓는 논리 폭(작은 카드 353 둘 + 사이 20. 종이 폭에 맞춰
  /// 통째로 줄인다. 31일을 다 기록한 둘째 쪽이 높이에 막혀 더 줄지 않는 가장 좁은
  /// 폭이다), 흰 카드 테두리, 한마디 카드의 불꽃이 자리 폭, 아래 줄 불꽃이
  /// 높이.
  static const double reportPdfPageWidth = 595;
  static const double reportPdfPageHeight = 842;
  static const double reportPdfMarginTop = 40;
  static const double reportPdfMarginSide = 36;
  static const double reportPdfMarginBottom = 26;
  static const double reportPdfCardsWidth = 726;
  static const double reportPdfCardBorder = 1.25;
  static const double reportPdfCoachArtWidth = 300;
  static const double reportPdfFooterMascot = 30;

  /// 불꽃이 리포트 탄단지 카드의 원 그래프 지름·선 두께·조각 사이 틈(Figma 34절
  /// 라 463:1837, 선 두께 27.13 을 27 로). Figma 변수 없음.
  static const double reportDonut = 148;
  static const double reportDonutStroke = 27;
  static const double reportDonutGap = 2;

  /// 불꽃이 리포트 자주 먹는 음식 카드의 시상대(Figma 34절, Figma 변수 없음): 1·2·3등
  /// 단 높이와 단 위 불꽃이 높이. 단 윗모서리는 `AppRadius.md`.
  static const double reportPodiumFirst = 84;
  static const double reportPodiumSecond = 60;
  static const double reportPodiumThird = 44;
  static const double reportPodiumMascotHeight = 48;

  /// 시상대 2등·3등 단 위 불꽃이. 순위가 낮을수록 작다.
  static const double reportPodiumMascotSecond = 36;
  static const double reportPodiumMascotThird = 28;

  /// 무료 미리보기의 잠긴 카드(Figma 55절 다, Figma 변수 없음): 비교 칸 아래 값
  /// 자리, 하루 평균 값 자리(높이는 단위 글자 줄에 맞춘 24), 탄단지 칸 값 자리,
  /// 시상대 이름 자리의 막대 폭과 높이. 정해진 막대 그래프의 높이.
  static const double reportLockedCompareBarWidth = 48;
  static const double reportLockedAverageBarWidth = 88;
  static const double reportLockedAverageBarHeight = 24;
  static const double reportLockedMacroBarWidth = 56;
  static const double reportLockedMacroBarHeight = 18;
  static const double reportLockedFoodBarHeight = 14;
  static const double reportLockedChartHeight = 100;

  /// 미리보기 한마디 카드에서 가린 줄의 흐린 정도(블러 시그마, Figma 55절 아 3번).
  /// 정해 둔 글자를 읽을 수 없되 글자가 있는 줄은 알아볼 만큼.
  static const double reportHiddenTextBlur = 3.5;

  /// 주간 줄 한 칸의 최소 높이(탭 영역). 글자를 키우면 늘어난다.
  static const double weekDayCellMinHeight = 60;

  /// 목표 수정 총 칼로리 카드의 탄단지 구성 막대 두께(끝은 두께의 반으로 둥글린다).
  static const double compositionBarHeight = 12;

  /// 범례 점. 색을 짚는 그래픽이라 글자보다 작다.
  static const double legendDot = 8;

  /// 목표 수정 탄단지 칸 이름 앞 색 막대(폭 × 높이). 온보딩 목표 점검의 탄단지
  /// 줄 막대와 같은 크기다.
  static const double macroLabelBarWidth = 8;
  static const double macroLabelBarHeight = 20;

  /// 마이 식단 게스트 예시 카드 밑 세로 '⋮'의 점 지름과 점 사이 간격.
  /// 목록이 아래로 이어진다는 표시라 범례 점(8)보다 작다.
  static const double moreDot = 6;
  static const double moreDotGap = 6;

  /// 아이콘 크기.
  /// 16 — 13 글자 옆 안내 아이콘(입력창 오류 줄).
  static const double iconXs = 16;
  static const double iconSm = 18;
  static const double iconMd = 22;
  static const double iconLg = 26;

  /// 24 — 하단 메뉴바·식사 고르기 시트의 기본 크기 아이콘.
  static const double iconNav = 24;

  /// 설정 계정 줄의 로그인 수단 배지(지름 22) 안 Google 로고. 로고는 상자를
  /// 꽉 채워 그려서 Material 아이콘보다 한 단계 작게 둔다.
  static const double providerBadgeLogo = 14;

  /// 설정 계정 카드의 로그인 수단 배지(원) 지름. Figma 17절 설정 시안.
  static const double providerBadge = 22;

  /// 요일 고르기(`WeekdayPicker`) 한 칸의 원 지름. 칸(탭 영역)은
  /// [minTouchCompact] 44 이고, 폭이 모자라면 원도 칸 폭까지 줄어든다.
  static const double weekdayDisc = 40;

  /// 알림 설정의 알림 카드(이름·일정·스위치) 최소 높이. 글자를 키우면 늘어난다.
  static const double reminderCardMinHeight = 72;

  /// 설정 묶음(`SettingsGroup`) 한 행(`SettingsRow`)의 최소 높이. 글자를 키우면
  /// 늘어난다. Figma 17절 설정 시안.
  static const double settingsRowMinHeight = 56;

  /// 설정 행(`SettingsRow`) 오른쪽 값 글자(앱 버전 등)의 최대 폭. 값은 이 폭
  /// 안에서 오른쪽 끝에 붙고, 제목은 남은 폭을 모두 쓴다. 넘으면 값이 줄을 바꾼다.
  static const double settingsRowValueMaxWidth = 160;

  /// 여러 장짜리 대화창(`AppPagedDialog`)의 최대 폭. 그림이 폭에 맞춰 커지므로
  /// iPad에서 화면을 다 덮지 않게 묶는다. Figma 변수 없음.
  static const double pagedDialogMaxWidth = 400;

  /// `AppPagedDialog`의 몇 번째 장인지 알리는 점 지름이자 점 사이. Figma 62절.
  static const double dialogPageDot = 6;

  /// 위젯 안내 그림(`WidgetGuideArt`)을 짜는 크기. 놓이는 폭에 맞춰 통째로
  /// 키우거나 줄인다. Figma 62절.
  static const double widgetGuideArtWidth = 320;
  static const double widgetGuideArtHeight = 268;
}
