# 디자인 규칙 (UI 코드 작성용)

대상: `lib/` 아래 위젯·화면 코드를 만들거나 고치는 에이전트. 토큰 정의는 `lib/theme/`가 기준이다. 이 문서와 코드가 다르면 코드를 따르고 이 문서를 고친다.

## 0. 핵심 규칙

화면 코드(`lib/theme/` 밖)에서 아래를 지킨다.

1. 색은 `AppColors.*`만 쓴다. `Color(0x..)`, `Color.fromARGB/fromRGBO`, `Colors.*`(`Colors.transparent` 제외), 파일별 `const Color _x` 상수를 쓰지 않는다. — 같은 의미가 화면마다 다른 색이 되는 것을 막는다.
2. 글자 크기는 `AppTextStyles.*` 또는 `AppFontSize.*`만 쓴다. `fontSize:`에 숫자를 쓰지 않는다. 13 미만은 없다. — 모바일 가독성 하한. 아이콘 크기도 숫자 대신 `AppSizes.icon*`을 쓴다.
3. 굵기는 `AppFontWeight.*`(`regular`/`semibold`/`bold`/`heavy`)만 쓴다. 900은 두지 않는다: 한글 시스템 글꼴(Apple SD Gothic Neo)은 Heavy가 가장 굵어서 900도 800과 똑같이 그려진다. `FontWeight.w500` 등을 직접 쓰지 않는다. 시안의 Medium(500)은 강조되는 글자(토스트 문구, 오류 문구)면 `semibold`, 보조 글자(단위, 부제)면 `regular`로 옮긴다.
4. 탭 영역을 줄이지 않는다. `VisualDensity.compact`, `MaterialTapTargetSize.shrinkWrap`, `BoxConstraints()`(빈 생성자), 탭 위젯의 `minWidth`/`minHeight` < `AppSizes.minTouchCompact`(44) 금지. — 기본 탭 영역 48을 유지한다.
5. 플랫. `LinearGradient`/`RadialGradient`/`SweepGradient`, `BoxShadow`, `BackdropFilter`, `ImageFilter.blur`, `elevation:` 1 이상, `ElevatedButton`을 쓰지 않는다. 겹치는 면은 배경 토큰의 명도 차이(`bgApp` 위 `bgSurface`)로 구분한다. 움직임도 위치·크기·회전·불투명도·평면 색 보간만 쓴다(11절 "움직임"). 예외는 내용 위에 뜬 것 셋의 옅은 그림자뿐이다: 하단 메뉴바, 기록 버튼, 기록 메뉴의 선택지 알약. 밑으로 흰 카드가 지나가서 1px 선만으로는 경계가 흐려지기 때문이다. 같은 알약(`MenuPill`)이라도 홈 식사 메뉴처럼 화면 위 덮개에 뜬 메뉴는 그림자 없이 1px 선만 둔다. 값은 `AppShadows.floatingBar`(메뉴바·선택지 알약) / `floatingButton`(기록 버튼)(`lib/theme/app_shadows.dart`)에 있고, 다른 곳에 쓰거나 화면 코드에 `BoxShadow`를 직접 쓰지 않는다. — 사용자 취향.
6. 브랜드 색은 `AppColors.brandPrimary`로 쓴다. `Theme.of(context).colorScheme.primary`는 시드 파생 색이라 브랜드 네이비와 다르다.
7. 탄단지는 바탕에 따라 두 벌 중 하나만 쓴다. 흰·회색 면은 `AppColors.macroCarbOnLight` / `macroProteinOnLight` / `macroFatOnLight`, 대시보드 밤색 카드(`flameNight`)는 `macroCarbOnDark` / `macroProteinOnDark` / `macroFatOnDark`. 같은 바탕이면 어느 화면이든 같다. **`macroCarbOnLight`는 글자색으로 쓰지 않는다**(흰 바탕 대비 4.06:1, 14 글자 기준 4.5 미달): 막대·점·테두리 같은 그래픽에만 쓰고, 옆 글자는 `textPrimary`/`textSecondary`로 둔다. `*OnDark`는 흰 면에 쓰지 않는다. — [SCREEN_SPEC 3장](SCREEN_SPEC.md#3-공통-규칙) "모든 진행 바에 같은 색".
8. 필요한 토큰이 없으면 화면에 값을 쓰지 않고 `lib/theme/`에 토큰을 추가한다(6절).
9. 토스트·확인 창·입력창은 공용 컴포넌트만 쓴다(7절). `SnackBar`, `AlertDialog`, 화면별 `InputDecoration`을 새로 만들지 않는다.

## 1. import

```dart
import 'theme/theme.dart';                    // lib/ 바로 아래 파일
import 'widgets/widgets.dart';                // 공용 컴포넌트(7절)
import 'package:cal_cal_app/theme/theme.dart'; // 하위 폴더, test/
```

## 2. 필요 → 쓸 것

| 필요 | 쓸 것 |
| --- | --- |
| 화면 배경 | 지정하지 않는다(`scaffoldBackgroundColor` = `AppColors.bgApp`) |
| 카드·시트·대화창 면 | `AppColors.bgSurface` (`Card` 대신 `Container` + `BoxDecoration`) |
| 목록 행·보조 카드 면 | `AppColors.bgSubtle` |
| 입력창 | `AppTextField`(7절). 바탕은 `AppColors.bgSurface`(컴포넌트가 지정). `bgField`는 기존 화면 값을 옮긴 회색이다 |
| 선택된 항목 바탕 | `AppColors.bgSelected` |
| 눌리고 있는 카드 면 | `AppColors.bgPressed`(Figma `bg/pressed` = `navy/200`, #DCE1EF). 식사 카드(`MealCard`)가 누르는 동안 흰 면에서 이 색으로 옮겨 간다. 화면 바탕(`bgApp`)과 갈려야 해서 `bgSelected`(바탕과 거의 같다)를 쓰지 않는다 |
| 본문 글자 | `AppTextStyles.body` + `AppColors.textPrimary` (`Colors.black87` 대체) |
| 목록 행 제목 | `AppTextStyles.bodyStrong` |
| 보조 설명·부제 | `AppTextStyles.small` + `AppColors.textSecondary` (`Colors.black54` 대체) |
| 단위·캡션 | `AppTextStyles.caption` + `AppColors.textTertiary` (`Colors.black45` 대체) |
| 비활성·자리표시 | `AppColors.textMuted` (`Colors.black38` 대체) |
| 주의 문구 | `AppColors.textWarning` |
| 성공·사용 가능 표시 | `AppColors.statusSuccess` |
| 가장 진한 글자 | `AppColors.textStrong` (`Colors.black` 대체) |
| 어두운 바탕 위 글자 | `AppColors.textOnDark` / 흐리게 `AppColors.textOnDarkMuted` (`Colors.white`/`white70` 대체) |
| 오류 문구 | `AppColors.textDanger` |
| 여러 줄 문단 줄 높이 | `height: AppLineHeight.relaxed`(본문·안내문) / `normal`(보조 설명) / `tight`(두 줄 큰 제목). 한 줄 라벨은 지정하지 않는다 |
| 화면 하단 주요 버튼 | `FilledButton(style: AppButtonStyles.primaryCta, ...)` |
| 밤색 주 버튼(핵심 동작) | `FilledButton(style: AppButtonStyles.primaryCtaNight, ...)` (`primaryCta`에서 면만 `flameNight`. 앱의 핵심 동작에만 쓴다(2026-12-16 사용자 결정). **기록으로 이어지는 버튼**: 음식 상세 "기록에 추가하기", 음식 분석 "○○에 기록하기 · n kcal"·"기록에 추가하기 · n kcal", 검색 "기록 완료", 직접 기록 시트 "기록에 추가하기". 그 밖에 웰컴 "로그인하기", 설정 게스트 카드 "로그인하고 기록 백업하기", 마이 식단 게스트 잠금 "로그인하기", 횟수 소진 시트 "구독하기", 온보딩 마지막 "완료"(저장 중은 `primaryCtaNightBusy`). 단계 버튼(성분표 "다음")과 고치기("양 바꾸기")는 `primaryCta`. 같은 직접 기록 시트라도 마이 식단 '직접 입력'의 "마이 식단에 저장"은 기록이 아니라 `primaryCta`. 기록 화면으로 들어가는 입구(검색의 "사진으로 기록"·"직접 기록" 알약, 홈 기록 버튼)는 각자 모양 그대로) |
| 구독 화면(페이월) 주 버튼 | `FilledButton(style: AppButtonStyles.primaryCtaFlame, ...)` / 처리 중 `primaryCtaFlameBusy` (주황 면 `paywallCta` + 잉크 글자 `onPaywallCta`, `title` 18 heavy. 꺼진 동안은 옅은 주황 면 + 흐린 글자. 구독 화면 아래 고정 바의 "구독하기"·"로그인하고 구독하기"에만 쓴다(2026-12-16 사용자 결정: 이 화면은 시선을 끌도록 디자인 시스템보다 조금 화려하게 간다). 다른 화면의 구독 입구(횟수 소진 시트 "구독하기")는 밤색 `primaryCtaNight` 그대로) |
| 서비스 이용 동의 창 "동의하고 계속하기" | `showConfirmDialog(..., night: true)` (`AppDialogActionVariant.primaryNight`: 대화창 주 동작에서 면만 `flameNight`. 웰컴 "로그인하기"와 색을 맞춘다. 이 창에만 쓴다) |
| 그 밖의 채운 버튼 | `FilledButton`(스타일 지정 없음) |
| 보조 버튼 | `OutlinedButton` 또는 `TextButton`(스타일 지정 없음) |
| 주요 버튼 아래 큰 보조 버튼(높이 52) | `TextButton(style: AppButtonStyles.secondaryCta, ...)` (옅은 브랜드 면 + 남색 굵은 글자. 목표 수정 "처음부터 목표 다시 설정하기") |
| 연한 네이비 알약 버튼 | `TextButton(style: AppButtonStyles.pillTonal, ...)` |
| 밝은 면 위 삭제 버튼·삭제 아이콘 | `TextButton.styleFrom(foregroundColor: AppColors.textDanger)` / `Icon(..., color: AppColors.textDanger)` |
| 흰 글자를 얹는 삭제 버튼 면 | `AppColors.dangerFill`(`showConfirmDialog(destructive: true)`가 지정) |
| 흰 아이콘만 얹는 밀어서 삭제 바탕 | `AppColors.statusOver` |
| 찍은 사진을 전체 화면으로 크게 보는 바탕 | `AppColors.photoViewerBackdrop`(검정), 닫기 아이콘 `textOnDark`. 영양성분표 분석·음식 분석의 사진 크게 보기(`ScanPhotoPreview`)만 쓴다 |
| 확인 창 버튼 | `showConfirmDialog`/`AppDialog`가 만든다. 취소는 왼쪽 중립 면(`bgNeutralButton`), 동작은 오른쪽 채운 면. 직접 `TextButton`으로 만들지 않는다 |
| 옅은 브랜드 면(알약·선택·아이콘 바탕) | `AppColors.brandPrimaryTint` |
| 흐린 브랜드 테두리·아이콘 | `AppColors.brandPrimary45` |
| 아직 못 누르는 버튼(조건 미충족) | `onPressed: null`만. 색은 테마가 정한다(`brandPrimary40` 면 + `textOnDark` 글자, 6절). 화면에서 `disabled*Color`를 쓰지 않는다. 예외: 온보딩 신체 정보 "다음"은 `AppButtonStyles.primaryCtaQuietDisabled`(꺼졌을 때 흰 면 `bgSurface` + 1px `borderDefault` + `textMuted` 글자, 켜지면 `primaryCta`. 2026-12-16 사용자 결정: 다 입력하기 전에는 덜 강조한다) |
| 처리 중인 주요 버튼 | `onPressed: null` + `style: AppButtonStyles.primaryCtaBusy`. 글자·색 그대로, 스피너 없음(11절). 보조 버튼은 `secondaryCtaBusy` |
| 처리 중 화면 덮개 | `AppColors.scrimLight` |
| 흰 카드 위 불러오는 중 틀(스켈레톤) 막대 | `AppColors.skeletonFill`(Figma `v2/neutral-button`. 값은 `bgNeutralButton`과 같지만 버튼 면을 빌려 쓰지 않는다) |
| 흰 카드 위 진행 막대의 빈 바탕 | `AppColors.barTrackLight`(Figma `v2/neutral-button`. 검색 화면 탄단지 비율 막대) |
| 흰 카드 위 회색 꼬리표 바탕 | `AppColors.tagNeutral`(Figma `v2/neutral-button`. 마이 식단 '직접 입력' 꼬리표. 값은 `bgNeutralButton`과 같지만 누르는 면이 아니라 따로 둔다) |
| 기록 메뉴·고정 메뉴가 펼쳐졌을 때의 화면 덮개 | `AppColors.scrimMenu`(`bgApp` 90%, 밝은 덮개). `RecordMenu`와 `showAnchoredMenu`(식사 메뉴, 마이 식단 추가 메뉴·카드 메뉴)만 쓴다 |
| 불꽃이 안내가 화면을 덮는 막 | `AppColors.scrimGuide`(검정 54%, 대화창 뒤 덮개와 같은 값). `HomeGuideOverlay`만 쓴다 |
| 달력 일요일 / 토요일 글자 | `AppColors.calendarSunday` / `AppColors.calendarSaturday` |
| Google·Apple·카카오 로그인 버튼 | `SocialLoginButton`(7절). 브랜드 색(`kakaoYellow`·`appleBlack`·`google*`)은 그 버튼과 `GoogleLogo`, 설정 계정 카드의 로그인 수단 배지에서만 |
| 테두리 / 옅은 구분선 | `AppColors.borderDefault` / `AppColors.borderSubtle` |
| 면과 면을 가르는 1px 선(하단 메뉴바 테두리, 홈 날짜 줄 밑선) | `AppColors.divider` (Figma `v2/divider`) |
| 하단 메뉴바 위 기록 버튼 면 / + 아이콘 | `AppColors.recordButton` / `AppColors.onRecordButton` (그 버튼에만. `AppTabBar`가 그린다) |
| 기록 메뉴 선택지 원 아이콘(앨범 / 영양성분표 / 음식) | `AppColors.recordMenuAlbum`·`recordMenuAlbumFace`(파랑) / `recordMenuLabel`·`recordMenuLabelFace`(초록) / `recordMenuFood`·`recordMenuFoodFace`(주황). 검색은 `brandPrimary`·`brandPrimaryTint`. 기록 메뉴에만 쓴다 |
| 대시보드 밤색 카드 면 | `AppColors.flameNight` (**어두운 면 전용** 묶음의 바탕. 이 위에는 아래 어두운 면 전용 토큰만. 밝은 화면에서는 `primaryCtaNight` 버튼 면(핵심 동작: 기록으로 이어지는 버튼·웰컴 "로그인하기"·설정 게스트 카드 "로그인하고 기록 백업하기"·마이 식단 게스트 잠금 "로그인하기"·횟수 소진 시트 "구독하기", 2절 표)과 서비스 이용 동의 창 동작 버튼(`primaryNight`)에만. 기록 공유 이미지(`RecordShareImage`, 7절)의 기본 바탕과 공유 꾸미기 불꽃이 칸의 모은 원(도감 뱃지와 같은 문법)도 이 색이다. 구독 화면(페이월, 7절)의 위 고정 바·머리 블록도 통째로 어두운 면이고, 고른 상품 카드의 테두리·라디오(`paywallSelected`)도 이 색이다) |
| 어두운 면 위 글자 / 흐린 수치 글자 | `AppColors.textOnDark` / `AppColors.textMacroLabel` |
| 어두운 면 위 한 단계 밝은 면(말풍선·카드 안 버튼) | `AppColors.navyRaised` (어두운 면 전용, `navy/500`. 흰 글자 대비 4.83:1) |
| 어두운 면 위 매크로 막대 바탕 | `AppColors.macroTrack` (어두운 면 전용, `navy/700`. 글자를 얹지 않는다) |
| 어두운 면 위 1px 구분선 | `AppColors.dividerOnDark` |
| 불꽃이·불꽃 표시 그림 | `FlameMascot` / `FlameMark` / 도감 뱃지 `FlameBadgeTile` / 웰컴 그림 `FlameDiner`(7절). `flame*` 색을 화면에서 직접 쓰지 않는다 |
| 간격 | `AppSpacing.xxs`(4) `xs`(8) `sm`(12) `md`(16) `lg`(20) `xl`(24) `xxl`(32), 화면 좌우 `AppSpacing.screenHorizontal` |
| 모서리 | `AppRadius.xs`(막대) `sm`(썸네일·태그) `md`(입력창·칩·대화창 버튼) `lg`(카드·목록 행·주요 버튼) `xl`(큰 카드·대화창·시트) `pill` |
| 아이콘 크기 | `AppSizes.iconXs`(16) / `iconSm`(18) / `iconMd`(22) / `iconLg`(26) / `iconNav`(24, 메뉴바·시트의 기본 크기). `size:`에 숫자를 쓰지 않는다 |
| 아이콘 그림 | 새로 넣는 아이콘은 `LucideIcons.*`(`package:lucide_icons_flutter/lucide_icons.dart`, 기본 굵기만). 하단 메뉴바는 옮겼고, 나머지 화면의 `Icons.*`는 옮기는 중이다. 굵기별 묶음(`LucideIcons300` 등)은 쓰지 않는다(글꼴이 굵기마다 따로 묶인다). 예외: 홈 식사 카드 아이콘은 직접 그린 면 그림 `MealIcon`(7절 식사 카드), 홈 '사진으로 기록' 배너 아이콘은 불꽃이 카메라 `FlameCameraIcon`(7절) |
| 움직임 시간·곡선 | `AppMotion.*`(`lib/theme/app_motion.dart`). 화면 코드에 `Duration`·`Curves` 숫자를 쓰지 않는다. 기록 직후 연출, 웰컴 등장 연출(`welcome*`), 기록 메뉴(`recordMenu*`)·기록 버튼 숨김(`recordButtonHiddenScale`), 하단 메뉴바 선택 알약(`tab*`, 시간표 대신 스프링 `tabIndicatorSpring`)·누름(`tabPress*`), 불꽃이 안내(`guide`), 사진 인식 분석 중(`scan*`), 식사 카드 누름(`press*`·`hold`)·식사 메뉴(`mealMenu*`)·순서 끌기(`dragLiftScale`) 토큰이 있다(11절 "누름 반응"·"움직임") |

색을 덧입힐 때: `AppTextStyles.small.copyWith(color: AppColors.textSecondary)`. `const`가 필요하면 `const TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary)`.

## 3. 틀린 예 → 맞는 예

```dart
// ✗
Text('100 kcal', style: TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600));
// ✓
Text('100 kcal', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary, fontWeight: AppFontWeight.semibold));

// ✗
ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF3F5F8B), minimumSize: Size.fromHeight(50)), ...);
// ✓
FilledButton(style: AppButtonStyles.primaryCta, ...);

// ✗
IconButton(visualDensity: VisualDensity.compact, constraints: BoxConstraints(), padding: EdgeInsets.zero, ...);
// ✓
IconButton(...); // 기본 48

// ✗
showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: Text('식사 삭제'), actions: [TextButton(child: Text('아니오')), TextButton(child: Text('예'))]));
ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('저장했어요')));
// ✓
if (await showConfirmDialog(context, title: '식사 삭제', message: '이 식사를 삭제할까요?', confirmLabel: '삭제', destructive: true)) { ... }
showAppToast(context, '저장했어요', kind: AppToastKind.success);

// ✗
Container(decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(blurRadius: 8, color: Colors.black12)]));
// ✓
Container(decoration: BoxDecoration(color: AppColors.bgSurface, borderRadius: BorderRadius.circular(AppRadius.lg)));

// ✗ 화면마다 다른 비활성 색 / 처리 중에 옅어지는 버튼
ElevatedButton(onPressed: ok ? submit : null, style: ElevatedButton.styleFrom(disabledBackgroundColor: AppColors.bgField, disabledForegroundColor: Colors.black38), ...);
FilledButton(onPressed: busy ? null : submit, style: AppButtonStyles.primaryCta, child: busy ? CircularProgressIndicator() : label);
// ✓ 비활성 색은 테마, 처리 중은 색 유지
FilledButton(onPressed: ok ? submit : null, style: AppButtonStyles.primaryCta, ...);
FilledButton(onPressed: (ok && !busy) ? submit : null, style: busy ? AppButtonStyles.primaryCtaBusy : AppButtonStyles.primaryCta, child: label);
```

## 4. 크기

| 토큰 | 값 | 용도 |
| --- | --- | --- |
| `AppFontSize.caption` | 13 | 배지·단위·범례 전용 |
| `AppFontSize.small` | 14 | 보조 설명, 부제 |
| `AppFontSize.body` | 16 | 본문, 목록 제목, 버튼 글자 |
| `AppFontSize.title` | 18 | AppBar 제목, 섹션 제목 |
| `AppFontSize.headline` | 20 | 카드 제목, 대화창 제목, 강조 수치 보조, 탭 제목(`AppPageTitle`)·홈 날짜 |
| `AppFontSize.display` | 24 | 큰 제목 |
| `AppFontSize.hero` | 32 | 대표 수치(오늘 섭취 kcal 등) |

- 탭 영역 최소 `AppSizes.minTouch`(48). 공간이 없을 때만 `AppSizes.minTouchCompact`(44)까지. `GestureDetector`/`InkWell`의 자식이 작으면 `ConstrainedBox`로 48을 채운다.
- 화면 하단 주요 버튼 높이 `AppSizes.primaryButtonHeight`(52) 이상. `AppButtonStyles.primaryCta`가 지킨다.
- 입력 칸 높이 `AppSizes.inputHeight`(56), 대화창 버튼 높이 48, 토스트 최소 높이 `AppSizes.toastMinHeight`(52). 공용 컴포넌트가 지킨다.
- 홈 대시보드: 머리줄 → 4 → 주간 줄 → 12 → 카드(시안 79:3248). 목표일 줄은 홈에 두지 않고 목표 수정 화면의 `AppPickerField`로 바꾼다(저장 전 미리보기, 저장 때 함께 반영).
- 하단 메뉴바는 높이 64 알약이다(칸 `AppSizes.tabBarItemMinHeight` 56 + 안쪽 여백 4씩, 글자를 키우면 늘어난다). 바 위 기록 버튼은 지름 `AppSizes.recordButton`(56)이고 설정 탭에서는 숨는다. 숨어도 그 자리(버튼 + 사이 12 = `AppTabBar.recordButtonSpace`, 68)는 메뉴바 높이에 남고, 설정 탭만 아래 여백에서 그만큼 뺀다(11절 "권한·메뉴"). 홈 머리줄에는 날짜 이동(이전/다음)만 두고 설정·알림·달력은 메뉴바 탭으로 간다. 머리줄에 아이콘 버튼을 다시 넣지 않는다.
- 대시보드 카드(`lib/flame_dashboard.dart`): 불꽃이 상자 `AppSizes.flameBoxWidth`×`flameBoxHeight`(72×66, 숫자와 간격 12), 상자 안 불꽃이 높이 `flameMascotHeight`(59.4), 말풍선 최소 폭 `bubbleMinWidth`(88)·꼬리 `bubbleTailWidth`×`bubbleTailHeight`(14×8), 매크로 막대 두께 `macroBarHeight`(10). 먹은 칼로리는 `hero`(32) 굵게 고정폭 숫자(`FontFeature.tabularFigures()`, 셀 때 옆 글자가 떨리지 않게. 멈춰 있을 때도), "/ 목표 kcal"은 `small`(14) 굵게 같은 줄에 두고, 한 줄에 안 들어갈 때만 목표를 다음 줄로 내린다. 먹은 칼로리 글자는 줄이지 않는다(칸보다 숫자만으로도 넓을 때만 `FittedBox`). 탄단지 줄도 같은 방식이다. 라벨 왼쪽·"g / 목표g %" 오른쪽을 한 줄에 두고, 모자라면 값 묶음을 다음 줄 오른쪽으로 내린다(그래도 넓으면 %·g 값이 띄어쓰기에서 더 접힌다). g 값은 말줄임하거나 글자를 줄이지 않는다.
- 불꽃 표시: 주간 줄·캘린더 칸 `AppSizes.flameMark`(28)와 오늘 링 `flameMarkRing`(34, 2px `brandPrimary`), 주간 줄에서 보고 있는 날 원 `weekDaySelectedDisc`(40, `brandPrimaryTint` 채움. 오늘이면 링이 그 안에 들어간다), 머리줄·범례 `flameMarkSmall`(20). 주간 줄 한 칸 최소 높이 `weekDayCellMinHeight`(60, 칸 폭은 7등분이라 360폭에서 약 46).
- 홈 식단 기록(`lib/home_meal_list.dart`): 식사 카드 최소 높이 `AppSizes.mealCardMinHeight`(72), 아이콘 타일 `mealIconTile`(40, 모서리 `AppRadius.md`), 카드 사이 `AppSpacing.xs`(8). 끝 '간식 추가' 점선 칸 높이 `mealAddSlotHeight`(56)·선 두께 `mealAddSlotBorder`(1.5)·점선 `mealAddSlotDash`/`mealAddSlotDashGap`(6/4). 끌려 떠 있는 카드 테두리 `mealDragBorder`(2). 순서 손잡이는 48 칸이라 그 칸이 카드 오른쪽 여백을 대신한다.
- 도감 뱃지: 도감 판의 한 칸 `AppSizes.flameBadge`(72), 뱃지를 눌러 연 시트 `flameBadgeLarge`(120), 기록 탭의 도감 줄 `flameBadgeRow`(40). 판은 한 줄에 3칸이다(360폭에서 칸 폭 약 98).
- 기록 공유 이미지(`lib/record_share_image.dart`): 논리 크기 `AppSizes.shareImageWidth`(360) × 스토리용 `shareStoryHeight`(640) / 게시물용 `sharePostHeight`(450)를 3배로 찍어 1080×1920 / 1080×1350 으로 낸다. 스토리용은 위아래 `shareStorySafeInset`(80, 240px)에 내용을 두지 않는다(받는 앱의 머리·답장 칸에 가린다). 달력 칸의 표시 `shareFlameMark`(24), 불꽃이 `shareMascotHeight`(70) / 게시물용 카드 머리 `shareMascotHeightCompact`(50). 불꽃이는 그림 상자가 아니라 몸통(상자 안 투명 여백을 뺀 부분)을 기준으로 맞춘다: 스토리용 말풍선은 아래끝을 몸통 아래끝에 맞추고 꼬리 끝을 몸통 오른쪽에서 `AppSpacing.xxs` 띄운다(이 크기에서 꼬리가 눈높이에 온다). 게시물용은 몸통 가운데를 옆 글자 묶음 가운데에 맞춰 머리 끝이 달 이름 윗부분, 몸통 아래끝이 '기록한 날' 아래끝에 온다. 흰 달력 카드 안 글자는 앱 안 달력보다 한 단계씩 굵다(보통 → `semibold`, `bold` → `heavy`). 미리보기 시트는 이 이미지를 `sharePreviewScale`(0.5)로 줄여 `sharePreviewHeight`(320) 자리에 둔다. 불꽃이는 크기 고정 그림(`FlameMascot.fixedBodySize`)이라 어느 상태든 몸통 자리가 같고, 스토리용 말풍선 꼬리 끝은 꼬리가 걸치는 높이에서 그림의 오른쪽 끝(몸통, 기록 전은 방석, 어제 없음은 달력)으로부터 `AppSpacing.xxs` 띄운다(그래서 어제 없음만 말풍선이 약 20 오른쪽이다). 구독자 꾸미기 고르기 칸(Figma 20절 시트 가 291:903): 미리보기 왼쪽 불꽃이 칸은 누르는 칸 `sharePickerFlameTile`(48) 안 원 `sharePickerFlameDisc`(40)에 불꽃이 `sharePickerMascotHeight`(24), 칸 사이 `sharePickerFlameGap`(6). 오른쪽 바탕색 칸은 누르는 칸 `minTouchCompact`(44) 안 색 원 `sharePickerSwatch`(36), 칸 사이 `xs`(48 칸이면 여섯 줄이 328이라 미리보기 높이 320을 넘는다). 고른 칸은 누르는 칸 안쪽에 `sharePickerRing`(2) 테. 칸 줄은 미리보기 옆 자리의 가운데(360폭에서 시트 가장자리부터 57)에 오고, 옆 자리 폭은 `sharePickerSideWidth`(66, 360폭에서 남는 폭)를 넘지 않아 넓은 시트(iPad 560)에서도 미리보기 곁에 붙는다. 폭이 모자라면(320폭) 미리보기를 줄여 칸 자리를 지킨다. 게시물용 겨울 꾸밈(Figma 20절 바-1 353:1705)은 달력 카드를 `shareWinterCardScale`(0.861)로 줄이고 둘레 전구 줄 바깥으로 `shareWinterNameGap`(23) 띄워 앱 이름을 두며, 이 묶음을 위 `shareWinterCardTop`(28)·아래 `shareWinterContentBottom`(37, 바닥 눈 자리)을 뺀 자리 가운데에 둔다(넘치는 6주 달은 통째로 약 95%로 준다). 전구 줄은 카드 바깥 `RecordShareBulbStringPainter.reach`(14)까지 나간다.
- 알림 설정의 알림 카드 최소 높이 `AppSizes.reminderCardMinHeight`(72, 카드 사이 8). 요일 고르기 원 지름 `weekdayDisc`(40), 칸 탭 영역 `minTouchCompact`(44).
- 설정 묶음 행(`SettingsRow`) 최소 높이 `AppSizes.settingsRowMinHeight`(56). 글자를 키우면 늘어난다. 오른쪽 값 글자(앱 버전 등)는 폭을 나눠 갖지 않고 `settingsRowValueMaxWidth`(160) 안에서 오른쪽 끝에 붙으며, 제목은 남은 폭을 모두 쓴다. 계정 카드의 로그인 수단 배지 지름 `providerBadge`(22).
- 달 요약 카드(`lib/record_summary_card.dart`, 구독 전용): 흰 면에 모서리 `AppRadius.xl`, 안쪽 여백 `AppSpacing.md`, 줄 사이 `sm`(폭 320에서 높이 약 168, Figma 시안 '가'). 머리줄 최소 높이 `AppSizes.summaryHeaderMinHeight`(24), 말풍선 옆 불꽃이 `summaryMascotHeight`(40). 숫자 줄은 반반 두 칸이고, 값은 숫자 `headline` 굵게 + 단위 `small`을 기준선에 맞춘 한 줄이다. 칸보다 넓으면 줄을 바꾸지 않고 통째로 줄이되 줄 높이는 그대로 둔다(값이 무엇이든 카드 높이가 같다). 누를 수 있는 달은 머리줄 오른쪽에 꺾쇠(`iconNav` 24)를 두는데, 머리줄 최소 높이와 같아 카드 높이가 그대로다. 말풍선은 리포트 코칭 문구까지 모두 넣은 `recordSummaryBubbleReserve`로 자리를 잡는다. 가장 넓은 코칭 문구 '전보다 단백질 장작이 늘었어'는 폭 320 카드에서 한글 글꼴로 약 156이라 불꽃이 옆(글자 칸 약 206)에 한 줄로 들어간다(`test/record_summary_card_test.dart`, Apple SD Gothic Neo가 있는 기기에서만 잰다). 잠긴 카드(무료 사용자)는 꺾쇠 자리에 '구독 전용' 꼬리표(`brandPrimaryTint` 알약, 자물쇠 `iconXs` + `caption` 굵게 `brandPrimary`), 값 자리에 회색 막대(`AppSizes.summaryLockedBarWidth`(72) × `skeletonTitleHeight`(16), `skeletonFill`)를 두고, 값 한 줄과 같은 높이를 보이지 않는 글자로 잡아 글자 1배에서 구독자 카드와 높이가 같다.
- 구독 화면(페이월, `lib/paywall_screen.dart`, Figma 32절 2차 안 428:219): 좌우 `screenHorizontal`. 위 고정 바(닫기 `x` `iconNav` + '구매 복원' 글자 버튼)와 머리 블록은 `flameNight`. 머리 블록은 위 `xs`·아래 `xl` 여백에 꼬리표 → `sm` → 제목(`hero` 32 heavy, 줄 높이 `tight`, '무제한'·'리포트'만 `paywallAccent`) → `xxl + xs` → 말풍선(`PaywallBubble`, 끝이 불꽃이 몸통 앞에서 멈춘다). 카메라 든 불꽃이 `AppSizes.paywallMascotHeight`(138, `cameraOnDark`)는 몸통 아래끝(`FlameMascot.floorY`)이 혜택 카드 윗선에 앉는다. 혜택 카드는 머리 블록 위로 `paywallHeroOverlap`(20) 겹쳐 올라온 흰 카드(`AppRadius.xl`, 안쪽 가로 `lg`·세로 `md`, 줄 사이 `md`)이고 줄마다 아이콘 타일 `paywallBenefitTile`(48, `bgIconTile`, `AppRadius.md`) 안 아이콘 `paywallBenefitIcon`(32) + 제목 `body` heavy + 설명 `small` `textSecondary`. 제목과 혜택 제목은 `keepAll`로 낱말 가운데서 꺾이지 않게 하고, 색이 바뀌는 '리포트|로' 사이도 붙인다. 상품 카드는 사이 `xs`, 모서리 `AppRadius.lg`, 안쪽 `md`, 라디오 `paywallRadio`(22, 안 고른 테두리 `paywallRadioBorder` 2). 이름(또는 보조 줄)과 가격이 한 줄에 들어가지 않으면(글자를 키운 좁은 화면) 가격을 이름 아래 `xxs`로 내린다(이름이 한 글자씩 꺾이지 않게). 읽기 도구에는 라디오 단추(고름 여부·한 묶음에서 하나)로 알린다. 고른 카드는 테두리 `paywallPlanBorderSelected`(2.5) `paywallSelected`, 안 고른 카드는 1px `borderDefault`. 6개월 가격은 `display` 24 heavy(청구 금액을 가장 크게), 월 가격은 `headline` 20 bold, 보조 줄('월 1,650원'·'매달 결제') `small`. 가격을 불러오는 동안 가격 자리 막대 `paywallPriceSkeletonWidth`(76) × `skeletonTitleHeight`. 그 아래 `md`에 자동 갱신 고지(`caption` `textTertiary`, 줄 높이 `normal`): 문장마다 '·'로 시작하는 줄(사이 `xxs`, 넘치면 글머리표 뒤로 들여 씀)로 나누고, 줄이 바뀌면 어색한 구절('같은 기간과'·'끝나기 전'·'Apple 계정으로 청구돼요'·'>' 앞·'상태에서 할')은 줄바꿈 없는 공백(U+00A0)으로 묶는다. → `xs` → 약관 링크 둘(`caption` semibold `brandPrimary`, 밑줄 없음, '·'로 나눔, 안쪽 가로 `xs`·높이 `minTouchCompact`). 밑줄은 쓰지 않는다: 시스템 글꼴에서 한글과 띄어쓰기의 밑줄 높이가 달라 '개인정보 처리방침' 가운데가 끊겨 보인다. 아래 고정 바는 위 1px `divider`, `bgApp`, 안쪽 `sm`, 요약 줄(`caption` `textSecondary`, 가운데) → `sm` → 주 버튼(`primaryCtaFlame`).
- 불꽃이 리포트 화면(`lib/flame_report_screen.dart`, 구독 전용): 화면 좌우 `screenHorizontal`, 흰 카드 다섯 장(모서리 `AppRadius.xl`, 안쪽 여백 `md`, 카드 사이 `sm`, 제목 `bodyStrong` 아래 `sm`). 한마디 카드의 불꽃이 `AppSizes.reportMascotHeight`(56). 막대(기록한 날 묶음·탄단지)는 두께 `compositionBarHeight`(12)에 끝을 두께의 반으로 둥글리고 조각 사이 `reportBarGap`(2), 값이 0인 조각은 그리지 않는다. 범례·찾은 것 앞 점은 `legendDot`(8)이고 찾은 것의 점은 본문 첫 줄 가운데에 맞춘다. 큰 숫자는 `headline` 굵게 + 단위 `small`을 한 줄에 두고 칸보다 넓으면 통째로 줄인다. 이름·값 줄은 왼쪽 이름(`small` + `textSecondary`), 오른쪽 값(`small` 굵게 + `textStrong`)이고, 큰 글자에서 값이 길면 오른쪽 반 안에서 줄을 바꾼다.
- 음식 검색(`lib/food_search_screen.dart`, Figma 19절): 검색창 높이 `AppSizes.searchFieldHeight`(48, 알약, `divider` 테두리), 그 아래 오른쪽 정렬 `pillTonal` 알약 셋(사이 `xs`), 카드는 흰 면 `AppRadius.lg`·사이 `xs`, 검색 전 돋보기 `emptyStateIcon`(40). 마이 식단에 추가(`MyDietSearchScreen`, Figma 20절 D)는 같은 검색창·카드에 알약 없이, 결과 오른쪽이 '+'(`iconMd`) 또는 체크(`iconSm`) + '저장됨'(`small` 굵게, `brandPrimary`)이다. 직접 기록 시트(`lib/direct_record_sheet.dart`)는 음식명 칸 옆 먹은 양 칸 폭 `directAmountFieldWidth`(104), 탄단지 세 칸은 같은 폭이고 칸 사이 `xs`, 레이블 앞 점 `legendDot`(8).
- 음식 상세(`lib/food_detail_screen.dart`, Figma 21절 E′)의 섭취량 조절기: 숫자 칸 폭 `AppSizes.detailAmountFieldWidth`(110)를 화면 가운데 축에 두고 단위(`headline` 굵게)는 그 오른쪽에 붙인다. 칸 밑줄 `detailAmountLine`(1.5, `borderDefault`), 칸을 누르고 있을 때 밑줄 `detailAmountLineFocused`(2, `brandPrimary`). +/−는 양 끝에서 `md` 안쪽의 흰 둥근 네모(`minTouch` 48, `AppRadius.md`, `borderDefault` 1px, 못 누르면 `borderSubtle`·`textMuted`). 숫자 아래 `sm`에 "2개 · 1개 105g"(개수만 굵게). 영양성분 카드는 머리 "영양성분" + 오른쪽 "210g 기준", 에너지는 이름 굵게 · 숫자 `display`, 탄단지는 `legendDot` 점 + 이름 · 숫자 `body` 굵게 · 단위 `small` 회색, 선 위아래 `sm`.
- 사진 인식 화면(영양성분표 분석·음식 분석, Figma 21절 다듬은 안): 사진 위 `md`, 묶음 사이 `xl`, 묶음 안 `sm`, 붙은 것 `xs`. 사진 · 남은 횟수가 한 묶음이다. 인식이 잘 된 화면은 결과 면 윗선에 빼꼼 불꽃이(7절)를 걸고, 그 머리 자리 때문에 음식 분석의 남은 횟수 줄 → 요약 카드 사이는 `xl`이다. 사진의 크게 보기 원 `AppSizes.photoExpandBadge`(32). 분석 중에는 사진 · 남은 횟수 아래 `xl`에 `ScanAnalyzingFlame`(카메라 불꽃이 `scanAnalyzingMascotHeight` 88 → `sm` → 단계 문구 `bodyStrong` → `xxs` → 보조 줄 `small` `textSecondary`)을 가운데에 두고, 음식 분석은 그 아래 `sm`에 '취소'(`TextButton`)를 둔다. 영양성분표 입력은 제품명 / 기준량 · 열량 / 탄 · 단 · 지(레이블 앞 `legendDot`), 열량 칸은 도움말 줄 대신 빈 칸에 "자동 계산". 음식 분석 요약 카드의 탄단지 막대는 `compositionBarHeight`(12)에 조각 사이 `reportBarGap`(2), kcal 몫이고 범례는 점 + "탄수화물 77g"(이름을 줄이지 않는다. 2026-12-16 사용자 결정. 값만 굵게). 인식이 안 됐을 때(성분표 못 읽음·음식 없음·분석 실패)는 `ScanRetakeBar`만 두고 불꽃이는 두지 않는다(2026-12-16 사용자 결정: 안내 아래 빈 곳이 화면 밖으로 밀려 내려야 보였다). 음식을 못 찾음은 성분표 못 읽음과 같은 실패 안내(`ScanNoticeTone.error`)이고, 사용자가 음식을 다 지운 경우만 정보 안내다. 성분표를 못 읽고 "직접 입력하기"를 누른 뒤에는 못 읽었다는 안내를 지우고 입력칸만 둔다.
- 온보딩 목표 점검(`lib/onboarding_screen.dart`): 일일 목표 칼로리는 목표 수정의 "총 목표 칼로리"와 같은 모양(이름 `body` `textSecondary` → `xxs` → 숫자 `hero` 굵게 `textStrong` + `kcal` `title` `textSecondary`, 기준선 맞춤). 그 아래 `md`에 탄수화물 카드가 오고, 카드 윗선 오른쪽 끝(`sm` 안쪽)에 빼꼼 불꽃이(`AppSizes.reviewPeekHeight` 64, 보이는 높이 약 40)를 건다. 머리는 숫자 줄 오른쪽 빈 곳까지 올라오므로 숫자 줄은 불꽃이 폭 + `sm`만큼 오른쪽을 비우고, 아주 큰 글자에서 넘으면 통째로 줄인다(`FittedBox`). 여러 줄 문구(기준 속도·단백질 설명·면책 문구)는 `keepAll`.
- 강제 업데이트 화면(`lib/force_update_gate.dart`, Figma 27절 '불꽃이 가' 383:67, 2026-12-16 사용자 확정): 맨 위 그림 상자 `AppSizes.forceUpdateArtWidth`×`forceUpdateArtHeight`(218×72)의 가운데에 폰 아이콘(`system_update_rounded`, `forceUpdateIcon` 64, `brandPrimary`)을 두고, 왼쪽에 졸린 불꽃이(`beforeRecord`, 방석 위, `forceUpdateFlameSleepy` 42)·자라는 불꽃이(`growing`, `forceUpdateFlameGrowing` 60), 오른쪽에 완성한 불꽃이(`reached`, `forceUpdateFlameReached` 56)를 세운다. 셋 다 `fixedBodySize: true`·`onLightSurface: true`(Zzz·깃발 잉크색)다. 바닥은 상자 아래끝이고 폰 글리프 아래끝(24칸의 23)도 거기 맞춘다. 불꽃이 상자는 `FlameMascot.floorY`로 몸통(졸린 불꽃이는 방석) 아래끝을 그 바닥에 맞춘다. 몸통 가운데는 폰 가운데에서 −91·−47·+46이다. 320폭에서도 화면 안에 든다(`test/force_update_screen_test.dart`).
- 목표 수정 구성 막대 `AppSizes.compositionBarHeight`(12), 범례 점 `legendDot`(8), 입력칸 라벨 앞 점 `labelDot`(10).
- 알려진 예외(본뜨지 않는다): `lib/calorie_dashboard.dart` 머리줄의 날짜 묶음 `FittedBox`(탭 대상이 아닌 날짜 글자만 큰 글자에서 줄인다).

## 5. 색의 의미

색은 아래 의미로만 쓴다. 다른 뜻에 빌려 쓰지 않는다.

| 토큰 | 의미 |
| --- | --- |
| `brandPrimary`, `brandPrimaryTint` | 주요 버튼, 강조, 대시보드 카드. 강조색은 이것 하나(예외: 아래 기록 버튼의 주황. 기록 메뉴 원 아이콘의 파랑·초록·주황은 강조가 아니라 선택지를 가르는 색이다) |
| `macroCarbOnLight` / `macroProteinOnLight` / `macroFatOnLight` | 흰·회색 면 위 탄수화물 / 단백질 / 지방 그래픽(막대·점). 다른 용도 금지. `macroCarbOnLight`는 글자에 쓰지 않는다(규칙 7). 단백질·지방은 글자에 써도 4.5:1 이상 |
| `macroCarbOnDark` / `macroProteinOnDark` / `macroFatOnDark` | **어두운 면 전용**. `flameNight` 카드 위 탄단지 막대. 흰 면에 쓰지 않는다 |
| `flameNight`, `navyRaised`, `macroTrack`, `textMacroLabel`, `dividerOnDark` | **어두운 면 전용**. 대시보드 카드 바탕 / 그 위 밝은 면(말풍선·알약) / 막대 바탕 / 흐린 수치 글자 / 구분선. 밝은 화면의 남색 강조에 빌려 쓰지 않는다(그건 `brandPrimary`). 예외는 웰컴 "로그인하기" 면(`primaryCtaNight`)과 거기서 이어지는 서비스 이용 동의 창의 동작 버튼(`AppDialogActionVariant.primaryNight`): 첫 화면에서 홈 카드 색을 미리 보여 준다. 설정 게스트 카드 "로그인하고 기록 백업하기", 횟수 소진 시트 "구독하기", 마이 식단 게스트 잠금 "로그인하기", 기록으로 이어지는 버튼, 온보딩 마지막 "완료"(2절 표)도 같은 `primaryCtaNight` 면이다(앱의 핵심 동작을 밤색으로 표시한다). 기록 공유 이미지의 기본(밤) 바탕은 통째로 어두운 면이라 바탕 `flameNight`·말풍선 `navyRaised`를 그대로 쓴다. 공유 시트의 불꽃이 칸(구독자 꾸미기)은 모은 불꽃이를 도감 뱃지(`FlameBadgeTile`)처럼 `flameNight` 원에 그린다. 구독 화면(페이월)의 위 고정 바·머리 블록은 통째로 어두운 면이라 바탕 `flameNight`·말풍선 `navyRaised`(`PaywallBubble`)·글자 `textOnDark`/`textOnDarkMuted`를 쓰고, 고른 상품 카드의 테두리·라디오는 `paywallSelected`(= `flameNight`)다 |
| `shareWinterGreen`·`shareWinterBurgundy`·`sharePink`·`shareMint`·`shareSky`, `shareWinterGreenBubble`·`shareWinterBurgundyBubble`, `shareWinterGreenName`·`shareWinterBurgundyName`, `shareInkOnLight` | 기록 공유 이미지 꾸미기(구독 전용)의 바탕 / 짙은 겨울 바탕 위 말풍선(바탕에 흰색 25%, 흰 글자) / 그 위 앱 이름(흰색 72%) / 밝은 바탕(분홍·민트·하늘) 위 말풍선 글자·앱 이름(밝은 바탕 말풍선은 흰 면 `bgSurface`). 공유 이미지와 그 미리보기 시트의 바탕색 칸에서만 쓴다. 다른 화면의 강조·면에 빌려 쓰지 않는다. 묶음은 `RecordSharePalette`(`lib/record_share_style.dart`)가 갖고 있다 |
| `shareFlameLockedTile` | 꾸미기 불꽃이 칸에서 아직 못 모은 불꽃이의 원 바탕만. `bgBubbleLight`와 값이 같지만 뜻이 달라 따로 둔다 |
| `shareWinterWire`·`shareWinterLeaf`·`shareWinterLeafLight`·`shareWinterBulb`, `shareWinterBerryOnGreen`·`shareWinterBerryLightOnGreen`·`shareWinterBerryOnBurgundy`·`shareWinterBerryLightOnBurgundy`, `shareWinterHillOnGreen`·`shareWinterHillOnBurgundy`, `shareSnow`·`shareSnowFaint` | 공유 이미지 겨울 꾸밈(구독 전용, Remote Config로 켬)의 그림 색만: 가랜드 줄·전구 줄 전선과 소켓 / 잎 두 색 / 전구 / 바탕마다 다른 열매 두 색 / 바닥 눈 뒤 언덕 / 눈·앞 언덕·고르기 칸 땡땡이(흰색, 옅은 눈송이 70%). 묶음은 `RecordShareWinterColors`(`RecordSharePalette.winter`)와 `lib/record_share_winter.dart`가 갖는다. 다른 화면에 빌려 쓰지 않는다 |
| `flameBody`, `flameInk`, `flameProp`, `flameCushion`, `flameScene`, `flameSceneDeep`, `flameEmptyDot`, `flameEmptyTile` | 불꽃이·Flame Mark 그림 안에서만(`lib/widgets/flame_mascot.dart`와 그 `part` 파일 `flame_diner.dart`·`flame_badge.dart`). 홈 '사진으로 기록' 배너의 카메라 `FlameCameraIcon`도 불꽃이 소품이라 같은 파일에서 그린다. 구독 화면의 혜택 아이콘(`lib/widgets/paywall_art.dart`)은 사진 인식 아이콘에 그 카메라 그림(`FlameCameraIconPainter`)을 빌려 쓰고, 나머지 색은 `benefitIcon*` 별칭으로 칠한다. `flameScene`(`navy/300`)·`flameSceneDeep`(`navy/500`)은 웰컴 그림의 음식·땀·속도선 같은 남색 면이다(주황은 불꽃이 몸만). 값이 같은 `textOnDarkMuted`·`navyRaised`를 그림에 빌려 쓰지 않는다 |
| `mealIconAccent` | 식사 아이콘(`MealIcon`) 그림 안의 주황 면만(해·해돋이·쿠키, 달 옆 별). 불꽃이 몸 색과 값이 같지만 뜻이 달라 따로 둔다. 타일(`bgIconTile`) 위 대비가 약 1.7:1이라 혼자 뜻을 나르지 않고 남색 선·점과 함께 모양을 만든다(뜻은 옆 식사 이름 글자가 전한다). 글자·버튼에 쓰지 않는다 |
| `recordButton`, `onRecordButton` | 하단 메뉴바 위 기록 버튼의 면과 + 아이콘만. 불꽃이와 어울리게 몸 색·잉크색과 같은 값이다(대비 약 7.5:1). 주황 면에 흰 글자·아이콘을 얹지 않는다(약 1.9:1). 다른 버튼·강조에 빌려 쓰지 않는다 |
| `paywallCta`·`onPaywallCta`·`paywallCtaDisabled`·`onPaywallCtaDisabled`, `paywallAccent`·`onPaywallAccent`, `paywallSparkle`, `paywallSelected`, `benefitIconInk`·`benefitIconAccent` | 구독 화면(페이월)에서만. 주황 "구독하기" 면·잉크 글자(꺼짐 포함), 제목의 강조 낱말·'먹든말든 구독'·'31% 아껴요' 꼬리표 면, 머리 블록의 별 불티, 고른 상품 테두리·라디오, 혜택 아이콘(`PaywallBenefitIcon`)의 잉크 면·주황 한 점이다. 불꽃이 몸 색·잉크색·밤색과 같은 값의 별칭으로 둬서 그림 전용 `flame*`를 화면 코드에 직접 쓰지 않는다. 다른 화면의 버튼·강조에 빌려 쓰지 않는다 |
| `recordMenuAlbum`·`recordMenuAlbumFace`, `recordMenuLabel`·`recordMenuLabelFace`, `recordMenuFood`·`recordMenuFoodFace` | 기록 메뉴(`RecordMenu`) 선택지 원 아이콘의 아이콘색·면만(앨범 파랑 / 영양성분표 초록 / 음식 주황). 선택지를 한눈에 가르는 색이라 성공·경고·강조 같은 뜻을 나르지 않는다. 초록을 성공(`statusSuccess`)에, 주황을 기록 버튼(`recordButton`)·경고에 빌려 쓰지 않는다. 아이콘과 면 대비는 앨범 4.49 · 영양성분표 4.28 · 음식 4.52:1이다. 초록은 4.2:1에 가까우니 면이나 아이콘 값을 바꾸면 다시 잰다 |
| `textDanger` | 밝은 면(흰색·회색 바탕) 위 글자·아이콘·선: 오류 문구, 입력창 오류 테두리·레이블, 삭제 글자·아이콘 |
| `dangerFill` | 삭제·탈퇴처럼 되돌릴 수 없는 동작의 버튼 면(흰 글자 대비 4.55:1). 글자색으로 쓰지 않는다(앱 배경 `bgApp` 위 13 글자 대비 약 4.2:1) |
| `statusOver` | 목표 초과·삭제를 나타내는 면: 진행 막대, 어두운 면 위 수치, 흰 아이콘만 얹는 밀어서 삭제 바탕. 글자를 얹지 않고 밝은 면 위 글자·아이콘에도 쓰지 않는다(흰색과 대비 약 3:1) |
| `bgInverse`, `onInverseSuccess` / `onInverseDanger` | 토스트 면과 그 위 종류 아이콘만 |
| `bgNeutralButton` | 확인 창 취소처럼 중립 버튼 면, 메뉴 알약 '삭제'의 원 바탕(`MenuPill` `danger`) |
| `tagNeutral` | 흰 카드 위 회색 꼬리표 면만(마이 식단 '직접 입력', 글자 `textSecondary`). 누르는 면이 아니다 |
| `bgBubbleLight` | 흰 면(대화창·카드) 위 불꽃이 말풍선 면만(`navy/100`, `LightBubble`). `bgApp`은 흰 면 위에서 너무 옅다 |
| `switchTrackOff` | 꺼진 스위치(`AppSwitch`) 트랙만. `flameEmptyDot`과 값이 같지만 뜻이 달라 따로 둔다 |
| `statusRemain` | 남은 칼로리 |
| `accentStar` | 즐겨찾기 별만 |
| `calendarSunday` / `calendarSaturday` | 달력 요일 글자만 |
| `kakaoYellow` / `appleBlack` / `googleBlue`·`googleRed`·`googleYellow`·`googleGreen` | 해당 로그인 버튼, 설정 계정 카드의 로그인 수단 배지, Google 로고 그림만 |

- 옛 `macroCarb`/`macroProtein`/`macroFat`·`goalBarCarb`/`goalBarProtein`/`goalBarFat`은 지웠다(사용처는 모두 `macro*OnLight`/`macro*OnDark`로 옮겼다). `accentBlue`를 단백질 대신, `macroProteinOnLight`를 일반 보라·파랑 대신 쓰지 않는다. `macroFiber`는 아직 v3 값이 없어 그대로다.
- 새 코드는 `app_colors.dart`에서 "Figma 변수 없음"이 붙은 토큰보다 Figma 변수 토큰을 먼저 고른다. "Figma 변수 없음" 토큰은 기존 화면 값을 옮기려고 둔 것이다.
- 오류 빨강은 둘이다: 글자·테두리·레이블은 `textDanger`, 버튼 면은 `dangerFill`. 시안의 `v2/danger` 하나를 글자에 그대로 쓰지 않는다.
- Figma 변수와 코드 토큰은 이름이 같아도 값이 다를 수 있다. 코드 값이 기준이다. 알려진 것: Figma `border/subtle`(#DDE3EB) ≠ 코드 `borderSubtle`(#EEEEEE, Figma 값은 `borderChip`과 같다), Figma `text/faint`(#00000042) ≠ 코드 `textFaint`(#B0B0B0, Figma 값은 `textDisabled`와 같다). 시안 값을 옮길 때는 이름이 아니라 값으로 토큰을 고른다.
- 반투명: 화면 코드에서 `.withValues(alpha: ...)`를 쓰지 않고, 새 반투명 변형 토큰도 만들지 않는다. 2절 표의 단계(`brandPrimaryTint` / `brandPrimary45` / `brandPrimary40`, `scrimLight`, `scrimMenu`(기록 메뉴·식사 메뉴 전용), `scrimGuide`(불꽃이 안내 전용), 어두운 면 위 `textOnDarkMuted`) 중 가장 가까운 것을 쓴다. 나머지 알파 토큰(`brandPrimary85` / `80` / `25` / `12` / `8` 등)은 기존 화면 값을 옮긴 것이고 리디자인 때 줄일 대상이다. 그림자 색(`AppShadows`)은 이 규칙 밖이다(0절 5의 예외).

## 6. 테마가 처리하는 것

`AppTheme.light()`가 지정한다. 화면 코드에서 다시 지정하지 않는다.

- `AppBar`: 배경 `bgApp`, 글자색, `elevation: 0`, 스크롤 시 그림자·틴트 없음(`scrolledUnderElevation: 0`), 제목 스타일
- `FilledButton`: 배경 `brandPrimary`, 글자 `textOnDark`, 최소 높이 48, 글자 `AppTextStyles.button`. 비활성(`onPressed: null`)은 `brandPrimary40` 면 + `textOnDark` 글자. 버튼 색은 상태별로 위젯 style → 테마 → 기본값 순으로 찾으므로, 비활성 색을 정하지 않은 `primaryCta`·`styleFrom(...)`도 이 값을 쓴다
- `OutlinedButton`/`ElevatedButton`: 최소 높이 48, 글자 `AppTextStyles.button`. `ElevatedButton`·`Card`: `elevation` 0. `TextButton`: 글자 스타일
- 입력창 `errorMaxLines: 3`, 기본 대화창 본문 글자, 바텀시트 배경 `bgSurface`와 윗모서리 `AppRadius.xl`

테마가 처리하지 않는 것: 하단 주요 버튼의 높이 52·모서리(→ `primaryCta`), 삭제 글자·아이콘 색(→ `textDanger`), 화면 안 글자 색. 확인 창·토스트·입력창 모양은 테마가 아니라 7절 컴포넌트가 정한다.

**토큰이 없을 때**: ① `lib/theme/`의 알맞은 파일(`app_colors.dart`, `app_typography.dart`, `app_dimens.dart`)에 의미 이름으로 `static const`를 추가하고 한 줄 주석(용도, Figma 변수 이름 또는 "Figma 변수 없음")을 단다. ② 화면에서 그 토큰을 쓴다. ③ 기존 토큰 값을 바꾸지 않는다(전 화면이 바뀐다). 반투명 변형은 예외로 새로 만들지 않는다(5절).

## 7. 공용 컴포넌트

`lib/widgets/`. 토스트·확인 창·입력창은 이것만 쓴다. 모양(색·모서리·높이)을 호출부에서 덮어쓰지 않는다.

| 종류 | 쓸 것 | 쓰는 법 |
| --- | --- | --- |
| 토스트 | `showAppToast(context, message, kind: AppToastKind.info/success/error)` | 하단에 2초, 한 번에 하나. `await` 뒤에 띄울 때는 `final toaster = AppToaster.of(context);`를 미리 잡고 `toaster.show(...)` |
| 토스트 위치 | `AppToastScope(bottomInset: h, child: ...)` / `extraBottomInset: h` / `extraBottomInsetWithKeyboard: k` | 토스트는 방금 누른 주요 버튼을 가리지 않고 그 위 12에 뜬다. 하단 메뉴바 셸(`MainTabShell`)은 탭 내용 전체를 `AppToastScope(bottomInset: AppTabBar.heightFor(글자 배율, showRecordButton: false))`로 감싸, 탭 안의 토스트는 모든 탭에서 바(알약) 바로 위 12에 뜬다. 기록 버튼 몫은 빼므로 버튼이 있는 탭에서는 토스트가 기록 버튼과 겹친다(토스트는 누름을 막지 않아 버튼은 그대로 눌린다). 기록 버튼을 비키려고 토스트를 그 위로 띄우거나 폭을 줄이지 않는다. 바와 토스트가 같은 함수를 쓰므로 글자를 키워도 어긋나지 않는다. 키보드가 있으면 메뉴바가 가려지므로 더하지 않는다. 탭 위로 push한 화면(검색·상세·목표 수정 등)은 루트 Navigator에 올라가 스코프 밖이라 메뉴바 높이를 더하지 않는다. 탭 화면에 Navigator를 따로 두지 않는다. **하단 고정 버튼·플로팅 버튼이 있는 화면은 반드시** `extraBottomInset`(버튼 높이 + 버튼 아래 여백)을 넘기고, 이 값은 키보드가 있을 때도 "키보드 + 완료 바" 위에 더해진다. 키보드가 올라오면 버튼이 키보드 밑에 가려지는 화면(`resizeToAvoidBottomInset: false`)은 `extraBottomInsetWithKeyboard: 0`을 같이 넘긴다. 값은 build 결과가 아니라 화면 상태와 상수에서 계산하고, 버튼 높이는 `AppSizes.primaryButtonHeight`로 고정해 쓴다(온보딩·음식 상세·음식 검색은 각 화면의 `_buttonBottomGap` + 버튼 높이. 홈의 기록 버튼은 메뉴바의 일부라 넘기지 않는다) |
| 하단 메뉴바 | `AppTabBar(items: [AppTabBarItem(icon:, label:)], selectedIndex:, onTap:, onRecord:, recordLabel:, recordOpen:, showRecordButton:)` | 셸(`lib/main_tab_shell.dart`)만 쓴다. 내용 위에 뜬 흰 알약 바(좌우 16, 안전 영역 위 8, 1px `divider` 테두리 + `AppShadows.floatingBar`)와 그 위 12 오른쪽 끝의 주황 기록 버튼(`recordButton` 면 + `onRecordButton` +, `AppShadows.floatingButton`)을 함께 그린다(Figma 12절 D, 177:3772). 칸은 4개(홈·기록·마이 식단·설정)이고 순서는 `MainTab`과 같다. 선택 칸은 옅은 남색 알약(`brandPrimaryTint`)이 아이콘과 글자를 함께 감싸고 남색 굵은 글자다. 알약은 칸 사이를 스프링으로 미끄러져 가고, 바를 길게 누르거나 옆으로 끌어 칸을 고를 수도 있다(11절 "움직임"). 누른 칸에는 물결·눌림 면이 없고, 누르는 동안 바 전체가 살짝 커진다(11절 "누름 반응"). 레이블은 한 줄을 유지하고 칸보다 길면 줄여 맞춘다. 기록 버튼은 칸이 아니라 동작이다: 화면을 바꾸지 않고 기록 메뉴(아래 줄)를 여닫는다. 열려 있으면(`recordOpen`) + 가 45도 돌아 × 가 된다. 글자가 없으므로 이름(`recordLabel`, 닫혔을 때 "기록 추가" / 열렸을 때 "닫기")을 읽기 도구와 길게 누름 안내에 넘긴다. 설정 탭에서는 셸이 `showRecordButton: false`를 넘겨 버튼을 숨긴다(누름·읽기 도구에서도 빠진다). 버튼 자리는 비워 둔 채 바 높이를 바꾸지 않는다: 바 높이가 바뀌면 `IndexedStack`에 남은 모든 탭의 아래 여백이 함께 바뀌어, 끝까지 내려 둔 탭이 돌아왔을 때 68만큼 어긋난다. 비운 자리는 누름을 밑의 내용으로 넘긴다. 셸은 `Scaffold(extendBody: true, bottomNavigationBar: AppTabBar(...))`로 둔다. 본문이 바 밑까지 이어지고, 바와 버튼 밖의 빈 자리는 누름을 밑의 내용으로 넘긴다. 높이(기록 버튼 포함, 안전 영역 제외)는 `AppTabBar.heightFor`가 정하고, 그 높이 + 안전 영역이 탭 화면의 `MediaQuery.padding.bottom`이 된다. 설정 탭만 셸이 여기서 `recordButtonSpace`를 뺀 값을 내려 준다(11절 "권한·메뉴") |
| 기록 메뉴 | `RecordMenu(open:, items: [RecordMenuItem(icon:, label:, onTap:, iconColor:, iconFace:)], onDismiss:, notices: [RecordMenuNotice(text, strong:)])` | 셸만 쓴다. 기록 버튼을 누르면 버튼 위로 흰 알약 선택지가 올라온다(위에서부터 검색 · 앨범에서 선택 · 영양성분표 촬영 · 음식 촬영. `items`의 마지막 것이 버튼 바로 위다). 경로(route)가 아니라 셸 본문 `Stack`의 맨 위 층이다. 그래서 덮개(`scrimMenu`)가 탭 내용만 덮고 메뉴바와 기록 버튼은 그 위에 그대로 남는다. 덮개·× 버튼·뒤로 가기·메뉴바 칸을 누르면 닫히고, 선택지를 누르면 닫은 뒤 그 동작을 한다. 선택지 위 안내 줄(`notices`)은 작은 흰 알약이다: 오늘이 아닌 날짜에 기록될 때의 날짜(`strong`)와 오늘 남은 무료 인식 횟수. 선택지는 4개를 넘기지 않는다(넘으면 시트로 옮긴다. 3개에서 4개로 늘린 것은 사용자 결정, 2026-12-15). 선택지 알약은 높이 56 이상, 왼쪽에 40 원 아이콘. 원은 선택지마다 색이 다르다: 검색 남색(`brandPrimaryTint` 면 + `brandPrimary`), 앨범 파랑, 영양성분표 초록, 음식 주황(`recordMenu*`, 2절). 앨범은 영양성분표 / 음식 사진을 고르는 시트(`showPhotoRecordSheet(source: ImageSource.gallery)`, Figma 22절 C)를 거쳐 고른 종류로 앨범을 연다. 작은 폰에서 글자를 아주 키우면 안내 줄과 선택지가 화면 높이를 넘으므로, 그때만 메뉴 전체를 비율대로 줄인다(들어가면 그대로. 375×667·글자 3.1배에서도 선택지 높이는 `minTouch` 이상). 스크롤로 감싸지 않는다: 스크롤 뷰가 바깥을 잘라 평소에도 알약 그림자와 올라오는 움직임이 잘린다 |
| 시트 머리·선택지 | `AppSheetHeader(title:)` / `SheetOption(icon:, title:, subtitle:, onTap:)` | `lib/widgets/app_sheet.dart`. 머리는 손잡이(`sheetHandleWidth`×`sheetHandleHeight`, `borderChip`) → 16 → 제목(`headline` 굵게 `textStrong`)이고, 시트 좌우 여백은 `AppSpacing.xl`이다. 선택지는 Figma Sheet Option v2: `bgFieldTint` 면(모서리 `AppRadius.lg`, 최소 높이 `sheetOptionMinHeight`) 안에 48 타일(`brandPrimary` 면 + `textOnDark` 흰 아이콘 `iconNav`. 2026-12-16 사용자 결정, Figma 22절 C: 연한 타일보다 선택지가 눈에 잘 띈다), 제목 `body` 굵게 `textStrong`, 부제 `small` `textSecondary`, 끝 꺾쇠. 식사 고르기 시트·영양성분표 촬영 시트·사진 출처 시트(`ScanSourceOption`)가 같이 쓴다 |
| 사진으로 기록 시트 | `showPhotoRecordSheet(context, quota:, onWatchAd:, onSubscribe:, only:, source:)` → `PhotoRecordChoice?` | `lib/scan_source_widgets.dart`(Figma 19절 N·O·H). ① 영양성분표 / 음식 사진 → ② 사진 촬영 / 앨범에서 선택. `only`를 주면 ①을 건너뛰고 그 종류의 ②로 열리며 꺾쇠가 없고 제목은 '사진으로 기록하기'다(홈의 음식 사진 기록 `showFoodPhotoSourceSheet`, 횟수를 다 썼을 때의 기록 메뉴 영양성분표 촬영 `only: nutritionLabel`). `source`를 주면 거꾸로 출처를 정해 두고 ①만 묻는다(기록 메뉴 '앨범에서 선택', Figma 22절 C): 제목은 출처 이름('앨범에서 선택'), 그 아래 `small` `textSecondary` 한 줄 "어떤 사진을 고를지 골라주세요." → `md` → 남은 횟수 → ①의 두 선택지이고, 고르면 ② 없이 닫으며 그 출처로 돌려준다. `only`와 함께 주지 않는다. 횟수를 다 썼으면 선택지 대신 `ScanQuotaExhaustedNotice`(이때 `source`의 안내 한 줄은 뺀다) |
| 인식 안내 | `ScanNotice(text:, tone: ScanNoticeTone.info/warning/error, icon:)` | 영양성분표 분석·음식 분석 화면의 안내 한 덩이(`lib/scan_source_widgets.dart`). 카드 없이 화면 바탕 위에 종류별 아이콘(`iconSm`)과 글자만 둔다(Figma 21절, 흰 카드에 넣으면 입력칸·음식 카드와 같은 무게로 보인다). 첫 문장("요. " 등 문장 끝까지)은 `small` 굵은(`bold`) 제목(종류 색), 나머지는 그 아래 줄 `small` 보통 굵기 `textSecondary` 설명이다. 그래서 문구는 "무슨 일이 있었는지. 어떻게 하면 되는지." 두 문장으로 쓰고 `\n`을 넣지 않는다. 색은 아이콘·제목에만 쓴다: 정보 `brandPrimary` / 일부만 됨 `textWarning` / 실패 `textDanger`. 글자는 `keepAll`, 낭독기에는 원문 한 덩이 |
| 안내 아래 글자 버튼 | `ScanNoticeActions(children: [ScanNoticeAction(label:, onPressed:)])` | `ScanNotice` 바로 아래(틈 `xxs`) "직접 입력하기 ›" · "다시 시도 ›" · 오류 신고. 오류 신고(`SupportReportButton`)는 서버·연결 오류일 때만 둔다. 성분표가 아닌 사진처럼 읽은 값이 하나도 없는 경우는 사진 문제라 두지 않는다. 안내 글자와 같은 왼쪽 줄(`ScanNotice.textIndent`)에서 시작하고, `small` 굵은 `brandPrimary` 글자 + `chevronRight`(`iconXs`), 높이 `minTouchCompact` |
| 인식 사진 미리보기 | `ScanPhotoPreview(path:, overlay:)` | 같은 두 화면에서 고른 사진. 폭에 맞춘 1:1, `AppRadius.lg`, `BoxFit.cover`, 오른쪽 아래(`sm` 안쪽) 흰 원(`photoExpandBadge`, `bgSurface`) 안 `maximize2`(`iconXs`, `textStrong`) 크게 보기 표시. 사진 전체가 누름 영역이고 누르면 전체 화면 보기(`photoViewerBackdrop` 바탕, 두 손가락 확대 5배, 왼쪽 위 X). 인식 중에도 덮개를 씌우지 않는다(아래 줄 `ScanAnalyzingFlame`) |
| 분석 중 불꽃이 | `ScanAnalyzingFlame(lines: ScanAnalyzingFlame.foodLines / labelLines, step: AppMotion.scanCopyStepFood / scanCopyStepLabel)` | 영양성분표 분석·음식 분석의 인식 중 표시(`lib/scan_source_widgets.dart`, 2026-12-16 사용자 결정 A+D, Figma 24절 342:840). 사진 · 남은 횟수 아래 가운데에 카메라 든 불꽃이(`FlameMascot(prop: camera)`, 높이 `scanAnalyzingMascotHeight`) → 단계 문구 → "보통 5초 정도 걸려요". 스피너·진행 막대·사진 덮개는 쓰지 않는다. 불꽃이는 몸통 바닥 가운데(`FlameMascot.bodyBottomAlignment`, 136×120 상자의 (68, 116))를 축으로 ±`scanSwayDegrees`(7°)를 `scanSway`(1.4초)에 한 번 왕복하며(사인 곡선) 인식이 끝날 때까지 흔들린다. 문구는 `step`마다 다음 줄로 `scanCopyFade`(200) 동안 바뀌고 마지막 줄에서 멈춘다(처음으로 돌아가지 않는다): 두 화면 모두 첫 줄은 "불꽃이가 사진을 들여다보는 중…"이고, 음식 → "어떤 음식인지 알아보는 중…" → "양을 재보고 있어요" → "칼로리를 계산하고 있어요"(1.8초 간격, 5.4초에 끝줄), 성분표 → "하나씩 옮겨 적는 중…" → "칼로리를 계산하고 있어요"(2초 간격, 4초에 끝줄). 간격은 2026-12-16 사용자 결정이다. 동작 줄이기면 흔들지 않고 페이드 없이 문구만 같은 간격으로 바뀐다(문구 시간표 컨트롤러는 `AnimationBehavior.preserve`. 기본값이면 동작 줄이기에서 0.05배로 빨라진다). 문구는 읽기 도구가 바뀔 때마다 읽는다(live region, 겹쳐 그려지는 동안에도 지금 줄 하나). 성분표 화면은 사진 경로를 키로 줘 새 사진이면 첫 줄부터 다시 시작한다 |
| 사진 아래 남은 횟수 | `ScanQuotaUnderPhoto(quota:)` | 같은 두 화면의 사진 바로 아래(틈 `sm`) `ScanQuotaRow`. 화면이 `nutritionScanQuotaStatusStream()`을 initState 에서 한 번 구독해 값을 넘긴다. null(로그인 전)이면 줄도 틈도 없다. 구독 중에도 줄 모양(왼쪽 글자 + 오른쪽 칩)은 같고 글자만 "사진 인식" + "무제한"이다. 빼꼼 불꽃이 머리가 글자와 칩 사이 빈 가운데에 들어가야 해서, 긴 칩 하나를 왼쪽에 두지 않는다 |
| 다시 고르기 버튼 | `ScanRetakeBar(onCamera:, onGallery:)` | 인식이 안 됐을 때(성분표 못 읽음, 음식 없음, 분석 실패)만 `bottomNavigationBar`에 둔다. "다시 촬영"(`primaryCta` + `camera`) 위, "앨범에서 선택"(`secondaryCta` + `images`) 아래, 사이 `xs`, 둘 다 높이 `primaryButtonHeight`. 다 읽은 화면에는 두지 않는다(다시 찍으려면 뒤로). 함수가 null 이면 그 버튼이 꺼진다(횟수 소진) |
| 빼꼼 불꽃이 | `TopEdgeOverlay(overlay: const FlamePeek(height: AppSizes.scanResultPeekHeight), child: 면)` / 입력칸은 `AppTextField(boxTopOverlay: const FlamePeek(...))` | 인식이 잘 됐을 때(성분표 값을 하나라도 읽음, 음식 분석 결과) 결과 면 뒤에 숨어 위로 빼꼼 내민 불꽃이(2026-12-16 사용자 요청). 음식 분석은 요약 카드, 성분표는 첫 칸(제품명) 윗선 가운데에 건다. 온보딩 목표 점검은 탄수화물 카드 윗선 오른쪽 끝에 건다(`TopEdgeOverlay(alignment: AlignmentDirectional.topEnd, padding: EdgeInsetsDirectional.only(end: AppSpacing.sm), ...)`, 2026-12-16 사용자 요청). `FlamePeek`은 웃는 `growing` 몸통·얼굴을 입 바로 아래에서 잘라 그리고 두 손(몸통색 타원)을 잘린 선에 걸친다. 위젯 크기는 선 위로 보이는 부분(`FlamePeek.visibleHeight`, 상자 높이 80이면 약 50)뿐이고 손은 아래 면 위로 넘쳐 그린다. `TopEdgeOverlay`는 면 크기를 바꾸지 않으므로 화면이 위쪽에 머리 자리를 둔다: 머리는 남은 횟수 줄의 글자와 칩 사이 빈 곳까지 올라오고, 그 줄이 없으면(로그인 전) 사진에 닿지 않게 더 띄운다. 장식이라 누르기·읽기 도구에서 빠진다. 못 읽음·직접 입력·실패 화면에는 불꽃이를 두지 않는다 |
| 메뉴 알약 | `MenuPill(icon:, label:, onTap:, tone: MenuPillTone.normal/danger, floating:, iconColor:, iconFace:)` | 덮개 위 메뉴의 선택지 한 줄(`lib/widgets/menu_pill.dart`): 흰 알약 안에 40 원 아이콘 + 이름, 1px `divider` 선. 기록 메뉴는 `floating: true`(옅은 그림자, 0절 5의 예외)이고 고정 메뉴(`showAnchoredMenu`: 식사 메뉴, 마이 식단 추가 메뉴·카드 메뉴)는 그림자가 없다. `danger`는 삭제처럼 되돌리기 어려운 동작이다(`textDanger` 글자·아이콘, `bgNeutralButton` 원). `iconColor`·`iconFace`(기본 `brandPrimary`·`brandPrimaryTint`)는 기록 메뉴만 바꾼다. 다른 곳에 메뉴 선택지를 새로 그리지 않고 이것을 쓴다 |
| 식사 카드 | `MealCard(meal:, onTap:, onLongPress:, trailing:, lifted:)` | 홈 식단 기록 한 줄(`lib/home_meal_list.dart`, Figma 15절 A). 흰 카드(`AppRadius.lg`)에 식사별 아이콘 타일(`MealIcon(mealIconKindFor(meal))`, `lib/widgets/meal_icon.dart`, Figma 26절 C: 남색 `textStrong` + 주황 `mealIconAccent` 두 색의 납작한 면 그림. 아침 반쯤 뜬 해·점심 해·저녁 초승달과 별·추가한 식사 베어 문 쿠키. Lucide 선 아이콘이 아니라 24 격자에 직접 그리고, 빛살·지평선 굵기는 2.4(격자 기준)다. 이름이 다른 고정 식사(예전 데이터)도 쿠키), 이름과 음식 요약 한 줄(`mealFoodSummary`: 없으면 "아직 기록이 없어요", 둘까지는 쉼표로 잇고 셋부터 "첫 음식 외 N개"), 먹은 kcal(기록이 있을 때만), 끝 꺾쇠. 아침·점심·저녁은 `onLongPress`를 비운다(이름 바꾸기·삭제가 없다). 순서 바꾸기 중에는 `onTap`을 비우고 `trailing`에 손잡이(`MealDragHandle`, 48 칸)를 둔다. 끌기는 카드 전체가 닿자마자 받는다(`ReorderableDragStartListener`로 카드를 감싼다. 손잡이는 끌 수 있다는 표시다). 길게 누른 뒤 끌리게 하면 끄는 게 바로 안 된다고 느낀다. 그동안 카드 위에서 밀면 홈은 스크롤되지 않는다. 끌려 떠 있는 카드는 `lifted: true`(남색 2px 테두리). 누름 모양은 11절 "누름 반응" |
| 불꽃이 카메라 아이콘 | `FlameCameraIcon(width:)` | 홈 '사진으로 기록' 배너(처음 쓰는 사람에게만, 닫거나 사진으로 한 번 기록하면 사라진다)의 아이콘(`lib/widgets/flame_mascot.dart`, Figma 29절 B). 분석 중 화면에서 불꽃이가 드는 카메라와 같은 물건을 손 없이, 기울이지 않고 그린다(잉크 몸체 + 흰 렌즈 테, 밝은 바탕 전용). 그리는 코드도 불꽃이 소품과 같이 쓴다(`_drawCameraBody`). 타일은 바로 아래 식사 카드와 같은 `AppSizes.mealIconTile` 둥근 사각형(`bgIconTile`, `AppRadius.md`), 폭 `AppSizes.photoBannerCamera`(24, 높이 18). 장식이라 읽기 도구에서 빠진다 |
| 구독 화면(페이월) | `openPaywall(context, {toastInset})` → `Future<bool>` / `paywallAvailable()` / `paywallFromSheet(context)` | 구독 화면을 루트가 아닌 지금 Navigator에 전체 화면 대화(`PaywallScreen.route()`, `fullscreenDialog`, 결과 `PaywallOutcome`)로 연다(`lib/paywall_screen.dart`). 구독이나 구매 복원을 마치고 닫히면 true. 성공 토스트('구독을 시작했어요'/'구독을 다시 연결했어요')는 페이월이 아니라 연 쪽 화면 기준으로 띄운다(탭 안이면 하단바 위). 연 화면에 토스트가 가리면 안 되는 아래 버튼이 있으면 `toastInset`으로 그 높이를 준다(공유 시트는 `primaryButtonHeight + xl`). 처리 중에는 닫기·뒤로 가기를 막고(닫기 아이콘 색은 그대로), 처리 중에 약관을 열어 뒀어도 성공하면 약관과 함께 닫힌다. 화면을 열기 전에 시작된 처리가 끝나도 결과를 받아 처리한다. 결제는 `SubscriptionPurchases`(`lib/subscription_service.dart`)만 거치고 테스트는 가짜를 `PaywallScreen(purchases:)`로 넣는다. 진입점 넷(횟수 소진 시트 "구독하기", 설정 구독 줄, 기록 탭 잠긴 요약 카드, 공유 시트 꾸미기 안내)은 `paywallAvailable()`(iOS만, 테스트는 `debugPaywallAvailableOverride`)이 false 면 숨는다. 사진으로 기록 시트에는 `onSubscribe: paywallFromSheet(context)`를 넘긴다(시트를 닫고 연다). 게스트는 결제하지 않고 "로그인하고 구독하기"(`runGuestUpgrade`, source `paywall`)로 로그인부터 하고, 로그인하면 화면에 남아 버튼이 "구독하기"로 바뀐다. 상품은 6개월(기본 선택)·월 둘이고, 받은 상품만 보인다. 가격은 원화면 '9,900원', 그 밖은 스토어 글자다. 결과 토스트는 `paywallResultToast`가 정한다: 성공은 닫고 위 성공 토스트, 승인 대기·복원할 구독 없음·다른 계정·확인 지연은 화면에 남아 알리고, 취소·다른 진행 중(`busy`)은 아무것도 띄우지 않고, `notConfirmed`(결제는 됐을 수 있다)는 다시 결제하라고 하지 않는다. 처리 중에는 글자를 그대로 둔 `primaryCtaFlameBusy`로 누름만 막는다(스피너 없음). 자동 갱신 고지(`paywallRenewalNotice`)는 이용약관 제6조의2와 같은 말이다. 화면 문구에 "AI"·'보여 줄 게 없다'를 쓰지 않는다 |
| 혜택 아이콘 | `PaywallBenefitIcon(PaywallBenefit.unlimitedScan / flameReport / shareDecor)` | 구독 화면 혜택 카드의 아이콘 셋(`lib/widgets/paywall_art.dart`, Figma 427:198). 32 격자에 직접 그린 평면 그림이다: 무한 배지를 단 불꽃이 카메라, 막대 셋 리포트, 색 점 넷 팔레트. 잉크 면(`benefitIconInk`) + 주황 한 점(`benefitIconAccent`)의 같은 문법이고 장식이라 읽기 도구에서 빠진다. 같은 파일의 `PaywallSparklesPainter`(머리 블록 오른쪽 아래 불티 점·별)·`PaywallBubble`(어두운 면 말풍선, 끝쪽 꼬리)도 구독 화면에서만 쓴다 |
| 점선 추가 칸 | `DashedAddSlot(label:, onPressed:)` | 목록 끝에서 항목을 하나 더 만드는 칸(`lib/widgets/dashed_add_slot.dart`). 둥근 사각형 점선(`brandPrimary45`) 안 가운데에 + 와 글자, 높이 56 이상. 홈 '간식 추가'(`MealAddButton`)와 알림 설정 '알림 추가'가 쓴다. 목록 끝 추가는 글자 버튼·채운 버튼 대신 이것으로 맞춘다 |
| 간식 추가 칸 | `MealAddButton(onPressed:)` | 식사 목록 끝의 `DashedAddSlot`('간식 추가'). 머리줄에는 추가 버튼을 두지 않고 '순서' 글자 버튼 하나만 둔다. 순서 바꾸기 중에는 이 칸을 숨기고, 머리줄의 '순서'가 '완료' 알약으로 바뀐다. 끄는 법 안내 문구는 두지 않는다(손잡이 모양과 카드 전체 끌기로 충분하고, 문구 한 줄이 목록을 밀어낸다) |
| 식사 메뉴 | `showMealMenu(context, anchor:, meal:)` → `MealMenuAction?` | 추가한 식사 카드를 길게 누르면 뜬다(Figma 15절 M2). 밝은 덮개(`scrimMenu`) 위, 누른 카드 자리(`anchor`)에 카드를 그대로 두고 바로 아래(자리가 모자라면 바로 위)에 '이름 바꾸기'·'삭제' `MenuPill`을 카드 왼쪽 끝에 맞춰 띄운다(`showAnchoredMenu`, `align: start`). 덮개·카드·뒤로 가기는 null. 대화창 경로라 말풍선 문구를 넘기지 않는다. 삭제는 확인 창을 거친다: 제목 "{이름}을/를 삭제할까요?"(조사는 `withObjectParticle`), 음식이 있으면 본문 "담아 둔 음식 N개도 함께 지워져요.", 지운 뒤 토스트 "{이름}을/를 삭제했어요" |
| 고정 메뉴 | `showAnchoredMenu<T>(context, anchor:, anchorChild:, items: [AnchoredMenuItem(icon:, label:, value:, tone:)], align: AnchoredMenuAlign.start/end/center)` → `T?` | 누른 것 바로 아래(자리가 모자라면 바로 위)에 `MenuPill` 묶음을 띄우는 공용 함수(`lib/widgets/anchored_menu.dart`). 밝은 덮개(`scrimMenu`) 위 누른 자리(`anchor`, 전역 좌표)에 `anchorChild`(누른 카드·버튼과 같은 모양)를 그대로 그리고, 그 자리를 누르면 메뉴만 닫힌다(버튼을 넘겨도 다시 눌리지 않는다. 켜진 색으로 보이게 `onPressed`는 빈 함수로 넘긴다). 알약 묶음은 `align` 쪽 끝에 맞춘다: 왼쪽 끝(식사 메뉴), 오른쪽 끝(마이 식단 제목 줄 '추가'·카드 메뉴), 가운데(마이 식단 빈 상태 '음식 추가'). 덮개·누른 것·뒤로 가기는 null. 덮개 위 메뉴를 새로 만들 때 이것을 쓴다 |
| 마이 식단 추가 메뉴 | `MyDietScreen` 안 | 탭의 제목 줄 오른쪽 '추가'(`AppPageTitle(trailing:)`, 채우지 않은 `brandPrimary` 글자 버튼 + `plus` `iconSm`, `small` 굵게, 탭 영역 48, 읽기 이름 '음식 추가')와 빈 상태의 '음식 추가'(채운 `FilledButton.icon` 알약)가 '음식 검색'(`search`)·'직접 입력'(`pencilLine`)을 띄운다(Figma 20절 C). 빈 상태에서는 제목 줄 '추가'를 숨긴다. 검색에서 push한 마이 식단에는 두지 않는다(식사를 담는 중이다). 플로팅 기록 버튼은 그대로 둔다. '음식 검색'은 `MyDietSearchScreen`('마이 식단에 추가', 키보드를 바로 올린다)을 열고, 결과를 누르면 상세 없이 기준량 그대로 저장하고 토스트 '마이 식단에 저장했어요'. 이미 있는 음식은 처음부터 '저장됨'이고, '저장됨'을 다시 누르면 저장을 취소한다(토스트 '마이 식단에서 삭제했어요', 식사 검색의 별과 같은 켜고 끄기. 읽기 도구에는 '누르면 저장을 취소해요' 안내). 결과가 없으면 "'{검색어}' 검색 결과가 없어요"와 채운 '직접 입력'(검색어를 음식명에 채운다). 검색 요청·결과 해석·합치기는 식사 기록 검색의 `_RemoteSearchResults`를 쓰고 결과 한 줄만 따로 그린다(그래서 `food_search_screen.dart`의 `part`다). 어느 길로도 식사에는 담지 않는다 |
| 음식 입력 시트 | `showDirectRecordSheet(context, offerMyDietSave:)` → `DirectRecordResult?` / `showFoodEntrySheet(context, DirectRecordSheet(title:, amountLabel:, submitLabel:, recordsMeal:, initialName:, offerMyDietSave:, validate:))` / `showMyDietManualEntry(context, initialName:)` | 음식명·양·탄단지(·식이섬유)를 직접 넣는 시트 하나(`lib/direct_record_sheet.dart`, Figma 19절 M)를 문구만 바꿔 쓴다. 시트를 복사해 새로 만들지 않는다. 식사 기록 '직접 기록': 양 '먹은 양', 밤색 '기록에 추가하기', 버튼 바로 위에 '마이 식단에도 저장' `AppSwitch`(기본 꺼짐, 글자를 눌러도 바뀐다. 게스트에게는 두지 않는다: `offerMyDietSave: false`, Figma 28절 J-5). 켜고 기록하면 담으면서 마이 식단에 직접 입력으로 저장하고, 토스트는 '마이 식단에도 저장했어요' 하나만 띄운다. 마이 식단 '직접 입력': 제목 '직접 입력', 양 '기준량', 남색(`primaryCta`) '마이 식단에 저장', 스위치 없음, 같은 음식이 이미 있으면 버튼 위에 '마이 식단에 같은 음식이 이미 있어요'. 양이 비면 라벨을 따라 '먹은 양을/기준량을 숫자로 입력해주세요'. 마이 식단 '음식 수정': 직접 입력한 음식은 `initialFood`로 모든 칸을 채워 연다(식이섬유가 있으면 펼친 채, 숫자는 소수 셋째 자리까지). 검색한 음식은 `nutritionLocked`로 음식명·기준량(그 음식의 단위 g/ml)만 받고, 제목 아래 '검색한 음식은 영양 값을 고칠 수 없어요'(`small` `textSecondary`), 탄단지 칸 대신 읽기 전용 상자(`bgApp` 면, 모서리 `AppRadius.md`, 안쪽 `md`·`sm`: '영양성분 (210g 기준)' + 오른쪽 'N kcal' `bodyStrong`, 아래 '탄 · 단 · 지' `small` `textSecondary`)가 기준량을 바꿀 때마다 1g(ml)당 값으로 다시 셈한다(Figma 20절 I-2의 내용을 M 모양 시트에 담는다). 입력칸만 스크롤되고 오류 문구와 버튼은 시트 아래에 붙어 있어, 작은 화면(360×640)에서 키보드가 올라와도 버튼이 키보드 위에 보인다. 시트는 상태 표시줄 아래에서 멈춘다(`useSafeArea`) |
| 직접 입력 꼬리표 | `MyDietScreen` 안 | 마이 식단 카드에서 직접 입력한 음식(`MyDietItem.source`가 `manual`)의 이름 옆 '직접 입력'. `tagNeutral` 면, `textSecondary` `caption`, 모서리 `AppRadius.xs`. 들어온 길(`source`)이 없는 예전 항목은 검색 저장으로 읽어 붙이지 않는다. 게스트 화면의 예시 카드 위 '예시'도 같은 모양이다(`_GreyTag`) |
| 마이 식단 카드 메뉴 | `MyDietScreen` 안 | 마이 식단 카드(Figma 20절 A: 흰 면 `bgSurface`·모서리 `AppRadius.lg`, `bgApp` 바탕 위. 이름 `body` 굵게 `textStrong`(두 줄까지, 직접 입력이면 꼬리표가 옆에, 자리가 없으면 다음 줄), "기준량 · N kcal", "탄 · 단 · 지" 둘 다 `small` `textSecondary`) 오른쪽 '⋯'(`ellipsis` `iconMd`, `textSecondary`, 탭 영역 48, 읽기 이름 '수정·삭제')를 누르거나 카드를 길게 누르면(햅틱 `mediumImpact`) 카드를 덮개 위 그 자리에 두고 바로 아래(자리가 모자라면 위)에 '수정'(`pencil`)·'삭제'(`trash2`, `danger`)를 카드 오른쪽 끝에 맞춰 띄운다(Figma 20절 G). 카드를 짧게 누르면 지금처럼 음식 상세로 가서 기록한다. 삭제는 확인 창을 거친다: 제목 "{이름}을/를 삭제할까요?"(`withObjectParticle`), 본문 "기록한 식단은 그대로 남아요.", '취소'·'삭제'(`destructive`, 바깥을 눌러 닫지 않는다), 지운 뒤 info 토스트 "{이름}을/를 삭제했어요". 수정은 음식 입력 시트(제목 '음식 수정', 버튼 '저장', 남색)를 열고 저장하면 success 토스트 '수정했어요'. 고친 결과가 다른 항목과 같은 음식(`MyDietItem.sameFood`)이 되면 시트에서 막는다(같은 음식이 둘이면 검색 화면의 별이 둘을 한꺼번에 지운다). 검색에서 push한 마이 식단에도 같다 |
| 마이 식단 게스트 잠금 | `MyDietScreen` 안 / `runMyDietGuestUpgrade(context, source:)` | 게스트(`AuthService.isGuest`)는 마이 식단을 쓰지 못한다(Figma 28절 384:10). 탭(J-1)과 검색에서 push한 화면(J-4) 모두 목록 대신 '예시' 꼬리표 아래 예시 카드 3장(실제 카드에서 '⋯' 자리에 채운 별(`Icons.star_rounded` `iconMd` `accentStar`, 카드 오른쪽 끝에서 `md`)을 둔 모양. 저장한 음식처럼 보이게 한다. `IgnorePointer`·`ExcludeSemantics`로 누를 수 없고 읽기 도구도 건너뛴다)과 그 아래 `xs` 띄운 가운데 세로 '⋮'(`textMuted` 동그라미 셋, 지름 `AppSizes.moreDot`(6)·사이 `moreDotGap`(6). Lucide `ellipsisVertical`은 점이 작아 직접 그린다. 목록이 이어진다는 표시로 예시임을 드러낸다), `xl` 띄우고 가운데 정렬 `title` `textStrong` '자주 먹는 음식을 모아두고 바로 기록해요'와 `body` `textSecondary` '로그인하면 마이 식단을 쓸 수 있어요'(두 줄은 한 덩이로 읽힌다), `lg` 띄우고 밤색 `primaryCtaNight` '로그인하기'(웰컴 '로그인하기'와 같은 밤색, 2절 표. 2026-12-16 사용자 결정)를 둔다. 탭에서는 제목 줄 '추가'를 숨긴다. 글자를 키우면 스크롤한다. '로그인하기'와 식사 검색의 별(검색 결과·담은 목록, J-3)은 게스트 전환 시트(`runGuestUpgrade`)를 제목 '로그인하고 마이 식단 쓰기', 본문 '자주 먹는 음식을 저장해두고 한 번에 기록할 수 있어요. 지금까지 쌓은 기록도 그대로 이어져요.'로 띄운다(Analytics source `my_diet`·`my_diet_star`). 계정을 이으면 그 자리에서 마이 식단이 되고, 별은 누른 음식을 저장하고 '마이 식단에 저장했어요'. 다른 계정으로 넘어가면 화면이 루트까지 걷히므로 저장하지 않는다. 줄바꿈은 문장 가운데 `\n` 없이 `keepAll`로 하고, '바로 기록해요'와 이름 '마이 식단'은 `\u00A0`로 묶는다(묶지 않으면 좁은 폭에서 '기록해요'만 다음 줄에 남는다). 게스트가 전에 저장해 둔 음식은 다루지 않는다 |
| 불꽃이 안내 | `HomeGuideOverlay(step: HomeGuideStep(target:, text:, holePadding:, holeRadius:, placement:), last:, onNext:, onClose:)` | 셸만 쓴다. 셸이 처음 그려진 직후 한 번 뜬다(`shouldShowHomeGuide`): 이 계정이 안내를 본 적이 없거나(뜨는 순간 사용자 문서 `homeGuideSeen` 저장), 웰컴 로그인 시트로 방금 로그인했을 때다(`AuthService.markSheetSignIn`, 메모리에만 두는 한 번짜리 표시. 쓰던 계정이어도 화면이 바뀌었을 수 있다). 목표·기록 여부와는 상관없다. 앱을 그냥 켠 것·게스트의 계정 연결로는 뜨지 않는다. 설정의 "불꽃이 안내 다시 보기"에서도 뜬다. 화면 전체(하단 메뉴바 포함)를 `scrimGuide`로 덮고 한 곳만 뚫어 보인다: 주간 줄 → 목표 없는 카드의 "내 목표 계산하기" → 기록 버튼(+) 순이다(Figma 11절, 164:2652). 구멍 자리는 좌표로 적지 않고 짚는 위젯에 단 키(`HomeGuideTargets`, 기록 버튼은 `AppTabBar.recordButtonKey`. 크기가 변하는 버튼이 아니라 늘 같은 크기의 버튼 자리에 단다)에서 읽는다. 안내는 홈 탭에서만 띄운다(다시 보기는 홈으로 옮긴 뒤 띄운다). 그래서 기록 버튼이 숨는 설정 탭에서는 뜨지 않는다. 화면에 없는 것(목표를 이미 정한 계정의 목표 버튼)은 건너뛴다. 흰 말풍선(`bgSurface`, 모서리 `AppRadius.lg`) 옆에 소품 없는 `growing` 불꽃이(`AppSizes.guideMascotHeight` 80)가 선다. 말풍선에는 문구만 있고 버튼이 없다. 화면 어디를 눌러도(말풍선·뚫린 곳 포함) 다음으로 가고 마지막 단계에서는 끝난다. 뚫린 목표 버튼·기록 버튼도 누름을 받지 못해 동작하지 않는다. 안내를 중간에 끝내는 길은 뒤로 가기뿐이다. 문구는 불꽃이 반말이고 두 문장을 `\n`으로 나눈다(8절) |
| 탭 제목 | `AppPageTitle('설정', trailing:)` | 하단 메뉴바 탭 첫 화면(기록·마이 식단·설정)의 제목. 제목은 메뉴바 칸 이름과 같다(달력 탭도 '기록'). `AppBar` 대신 스크롤 목록의 첫 줄에 두고 본문과 함께 올라간다. 홈 날짜 줄과 같은 상자(최소 높이 `AppSizes.minTouch` 48, 세로 가운데)에 `headline` + `textStrong`이라 탭을 오가도 첫 줄이 같은 자리다. 바깥 여백은 없다: 화면은 `SafeArea(bottom: false)` 안에서 위 `AppSpacing.xxs`, 좌우 `screenHorizontal`을 준다. 제목 아래 여백은 상자 안 여백(약 12)으로 충분해 따로 넣지 않는다. 읽기 도구에 제목(header)으로 알린다. `trailing`은 제목 줄 오른쪽 끝의 동작 하나(마이 식단 '추가')로, 탭 영역 48인 글자 버튼을 넘기고 오른쪽 끝은 본문 여백에 맞는다. 제목(header)에 섞이지 않고 따로 읽힌다. 탭 위로 push한 화면(검색에서 연 마이 식단 등)은 뒤로 가기가 필요하니 `AppBar`를 쓴다 |
| 설정 묶음 | `SettingsGroup(children: [SettingsRow(icon:, title:, subtitle:, value:, onTap:, showChevron:)])` | 설정 첫 화면·앱 정보·문의 화면의 메뉴(`lib/widgets/settings_group.dart`, Figma 17절). 흰 카드(`bgSurface`, `AppRadius.lg`, 그림자 없음) 한 장에 행을 쌓고, 행 사이 1px `divider` 선은 제목 글자 시작(16 + 아이콘 22 + 12)부터 카드 끝까지 긋는다(아이콘 줄을 가르지 않아 한 묶음으로 읽힌다). 누름 물결은 카드 모서리 안에서만 번진다. 행은 최소 높이 56, 왼쪽 16·오른쪽 12, `iconMd` `brandPrimary` 아이콘, 제목 `bodyStrong` + `textStrong`, 부제 `small` + `textSecondary`, 끝 꺾쇠 `chevronRight` `iconSm` `textMuted`. 제목·부제는 말줄임하지 않고 줄을 바꿔 행이 늘어난다. `onTap: null`이면 누를 수 없고 꺾쇠도 없다(값만 보이는 행, `value:` '버전 1.2.3'). 다른 화면으로 가지 않고 그 자리에서 동작하는 행은 `showChevron: false`. 묶음 사이 `AppSpacing.sm`, 목록 여백은 `SettingsGroup.listPadding(context)`(아래에 `MediaQuery.paddingOf(context).bottom`을 더한다). 설정 첫 화면의 구독 줄(Figma 33절 나·다)은 알림 카드 아래 단독 카드 한 줄이다: `LucideIcons.crown` + '먹든말든 구독' + 부제. 무료(게스트 포함)는 부제 '사진 무제한 · 리포트 · 꾸미기'이고 구독 화면을 열고, 구독 중이면 부제 '6개월 구독 중'/'1개월 구독 중'(상품을 모르면 '구독 중', 만료일은 자동 갱신 여부를 몰라 적지 않는다)이고 App Store 구독 관리(`kManageSubscriptionsUrl`)를 연다. 구독을 열 수 없는 기기에는 줄이 없다 |
| 법적 문서 | `openLegalDocument(context, LegalDocument.terms/privacy)` | 이용약관·개인정보 처리방침을 앱 안 화면(`LegalDocumentScreen`, `lib/legal_document_screen.dart`)에 글로 보인다. 앱 안 브라우저·바깥 브라우저로 열지 않는다. 본문은 저장소의 `docs/terms_of_service.md`·`docs/privacy_policy.md`를 pubspec `assets`로 그대로 묶어 읽는다(사본을 두지 않는다. 문서를 고치면 앱도 같이 바뀐다). 마크다운은 두 문서에 쓰인 것만 읽는다(`parseLegalMarkdown`, `lib/legal_document.dart`): `##` 제목(`title` + `textStrong`, 읽기 도구에 제목으로 알림, 위 `AppSpacing.xl`), 문단(`body` + `textPrimary`, `AppLineHeight.relaxed`), 번호·점 목록(번호 칸 + 글자, 둘째 줄은 글자 시작에 맞춤), 글자 안 `**굵게**`(`bold`)·`` `코드` ``(표시만 떼고 그대로). 문서 제목(`#`)은 화면 제목(`AppBar`, 설정 행 이름과 같다)이 대신해 본문에 다시 쓰지 않는다. 표는 가로로 늘어놓지 않고 줄마다 흰 카드(`bgSurface`, `AppRadius.lg`, 안쪽 16)에 머리글(`small` + `textSecondary`)과 값(`body`)을 위아래로 쌓는다(320폭·큰 글자에서도 넘치지 않는다). 첫 칸 값은 `semibold`. 두 칸 표(구분 | 내용)는 카드 하나에 항목 이름과 값을 쌓는다. 모든 글자는 `keepAll`, 읽기 폭은 `ResponsiveContent`, 여백은 `SettingsGroup.listPadding`. 읽기는 거의 바로 끝나 기다리는 동안 아무것도 띄우지 않고(스피너 없음), 한 번 읽은 문서는 기억해 두어 다시 열면 첫 프레임부터 본문이다. 읽지 못하면 "문서를 불러오지 못했어요" 한 줄. 서비스 이용 동의 창·구독 화면에서 열면 그 위에 올라가고, 뒤로 가면 연 자리가 그대로다 |
| 확인 창 | `await showConfirmDialog(context, title:, message:, confirmLabel:, destructive:, barrierDismissible:)` → `bool` | 취소·바깥 탭은 false. `destructive: true`는 저장된 기록을 지우는 동작만(삭제·탈퇴). 본문에 링크 등을 더할 때 `body:` |
| 대화창 겉모양 | `showDialog(builder: (ctx) => AppDialog(header:, title:, message:, content:, actions: [AppDialogAction(...)]))` | 입력창이 든 창, 반환값이 `bool`이 아닌 창. `header`는 제목 위 그림이다(알림 안내의 불꽃이·말풍선, `lib/reminder_permission_screen.dart`). 흰 대화창 위 말풍선은 대시보드 `FlameBubble`(남색 카드 전용 `navyRaised`)이 아니라 `bgBubbleLight` 면을 쓰고, 불꽃이는 흰 소품이 없는 상태(`started`/`growing`)를 `AppSizes.dialogMascotHeight`로 둔다. 버튼은 왼쪽 취소(`AppDialogActionVariant.neutral`)부터 넣는다. `onPressed: null`이면 비활성: 주 동작(`primary`)은 화면 버튼과 같은 옅은 남색, 취소·삭제는 회색(`bgNeutralButton` + `textDisabled`). 창 안에서 저장하는 동안은 `busy: true`: 글자·색 그대로 누름만 막는다(`primaryCtaBusy`와 같은 까닭, 스피너 없음). 처리 중에는 취소도 `busy`로 두고 `PopScope(canPop: false)`·`barrierDismissible: false`로 창이 닫히지 않게 한다. 실패는 창 안 입력칸 오류 문구로 보인다(설정 닉네임 수정) |
| 스위치 | `AppSwitch(value:, onChanged:)` | 켜고 끄는 값(`lib/widgets/app_switch.dart`). 켜짐 `brandPrimary` 트랙, 꺼짐 `switchTrackOff` 트랙, 손잡이는 둘 다 흰색·같은 크기, 테두리 없음, 탭 영역 48. `onChanged: null`은 저장하는 중이라 모양을 그대로 둔다(11절 "버튼 상태"의 처리 중. 옅게 바꾸면 안 눌린 줄 알고 다시 누른다). `Switch`·`SwitchListTile`을 직접 쓰지 않는다 |
| 요일 고르기 | `WeekdayPicker(selected:, onChanged:)` | 요일 7칸(`lib/widgets/weekday_picker.dart`). 앱의 한 주처럼 일요일부터 늘어놓는다. 값은 `DateTime.weekday`(1=월 … 7=일) 그대로이고 보이는 순서는 `weekdaysSundayFirst`가 정한다(알림 일정 글 `formatHabitSchedule`도 같은 순서). 칸은 폭을 똑같이 나누고 탭 영역 높이 `minTouchCompact`(44, 7칸이 360폭에 들어가야 해서), 원 지름 `weekdayDisc`(40, 칸이 좁으면 칸 폭까지). 고른 칸은 `brandPrimary` 면 + `textOnDark` 굵은 글자, 안 고른 칸은 `bgNeutralButton` 면 + `textSecondary` 글자, 테두리 없음. 읽기 도구에는 "일요일"과 선택 여부를 알린다 |
| 고르기 칸(날짜 등) | `AppPickerField(label:, value:, placeholder:, helperText:, labelTrailing:, onTap:)` | `AppTextField`와 같은 레이블·56 칸·보조 안내 모양. 누르면 고르기 창을 열고 키보드는 뜨지 않는다. 목표 수정의 "목표일"(→ `pickGoalDate`, 일요일 시작 날짜 창), 알림 시트의 "시간"(`icon: LucideIcons.clock`, 누르면 시·분 입력 창) |
| 입력창 | `AppTextField(label:, suffix:, hint:, errorText:, helperText:, controller:, focusNode:, boxTopOverlay:, ...)` | 칸 위 고정 레이블, 칸 안 단위. `boxTopOverlay`는 칸 윗선 가운데에 거는 장식(빼꼼 불꽃이)이고 칸 크기·누르기에 영향이 없다. `keyboard_actions` 화면은 같은 `FocusNode`를 넘긴다. 긴 안내는 `hint`가 아니라 `helperText` |
| 반폭 두 칸 | `AppTextFieldRow(children: [AppTextField(...), AppTextField(...)])` | 짝으로 읽어야 뜻이 되는 칸에만 쓴다(11절 "입력칸"). 한쪽 오류에도 다른 칸이 움직이지 않는다. 직접 `Row`를 쓰면 `crossAxisAlignment: CrossAxisAlignment.start` |
| 불꽃이 | `FlameMascot(state: FlameState.x, height: h)` | 6상태(`beforeRecord`/`started`/`growing`/`reached`/`over`/`missedYesterday`). 폭은 높이의 136/120. 상태와 따로 손에 소품 하나를 들게 할 때는 `prop:`을 넘긴다(`FlameMascotProp.camera`: 카메라. 밝은 바탕 전용 잉크색 몸체, `growing` 몸통에 맞춤. 사진 인식 분석 중 화면(`ScanAnalyzingFlame`)에 쓴다. 실패 화면에는 두지 않는다. `FlameMascotProp.cameraOnDark`: 어두운 바탕용 흰 몸체 카메라(Figma 마스코트 24-1d), 구독 화면 머리 블록에 쓴다). 소품(Zzz·깃발·달력)은 남색 카드 위를 전제로 흰색이다. 밝은 바탕에 기록 전 불꽃이를 놓을 때는 `onLightSurface: true`로 Zzz를 잉크색으로 그린다(앱 시작 로딩 화면·런치 화면 그림·강제 업데이트 화면이 켜 둔다. 기록 전 모양은 강제 업데이트 화면의 졸린 불꽃이만 쓴다). 여러 불꽃이를 한 바닥에 세울 때는 `fixedBodySize: true`(몸통을 자라는 중 크기로 고정, Figma 25절)로 그리고, 상자를 `FlameMascot.floorY(state, height)`(몸통 아래끝, 기록 전은 방석 아래끝)만큼 올려 바닥을 맞춘다(강제 업데이트 화면). 넘음은 기울어 바닥이 한 줄이 아니라 맞추지 않는다. 상태는 `flameStateFor`(`lib/flame_status.dart`)로만 정한다(달성 ±100은 `achievementForDate` good과 같은 기준). 장식 그림이라 읽기 도구에서 빠진다. 목표 넘음은 세 모양(`FlameOverPose.squashed`/`tilted`/`puffed`) 중 앱을 켤 때 고른 `FlameOverPose.session`을 앱이 꺼질 때까지 쓴다. 테스트에서는 `overPose:`로 정하거나 `FlameOverPose.debugSession`으로 바꾼다. 넘음 그림에는 글자 소품("헐")을 넣지 않고 글자는 말풍선에만 둔다. 이 바꿔 쓰기는 큰 불꽃이에만 적용하고 `FlameMark`에는 쓰지 않는다(작은 크기에서는 안 3이 달성과 구분되지 않는다). 상태 사이 전환은 `FlameMascotMorphView(morph: FlameMascotMorph(from: FlameMascotLook.of(..), to: .., motion:), progress:, height:)`이다. 진행 0과 다 닿은 뒤는 정지 그림(`FlameMascotPainter`)을 그대로 그려 전환 전후 모양이 같다. 달성이 되는 전체 연출(`motion: grow`)만 깃발이 꽂히는 순간 불티(`FlameSparksPainter`, 상자 밖으로 넘쳐 그리고 레이아웃은 그대로)가 튄다 |
| 불꽃 표시 | `FlameMark(kind: FlameMarkKind.x, size:)`, 오늘 링 `FlameMarkRing(kind:, isToday:)` | `big` 달성 / `small` 근접 / `ember` 벗어남·목표 스냅샷 없음 / `empty` 기록 없는 지난날 / `blank` 오늘·앞날 기록 전. 종류는 `flameMarkKindFor`로만 정한다. 바뀌는 중에는 `from:`·`progress:`(타일 색·불꽃 높이 보간), 링은 `pop:`으로 링 안쪽(30)을 넘지 않게 한 번 커진다 |
| 도감 뱃지 | `FlameBadgeTile(size:, earned:, state:, hidden:, progress:, isNew:)` | 불꽃이 도감('내가 모은 불꽃이', `lib/flame_dex_screen.dart`)의 둥근 뱃지. 달력 칸의 `FlameMark`와 같은 문법이다: 모은 것은 밤색 타일(`flameNight`)에 불꽃이, 못 모은 것은 옅은 회색 타일(`flameEmptyTile`)에 실루엣이고 둘레의 테가 조건에 가까운 만큼(`progress` 0~1) 주황으로 차오른다. `hidden`(비밀의 불꽃이)이면 실루엣 대신 물음표다. `isNew`는 오른쪽 위 주황 점(모은 뒤 도감을 아직 안 열었다). `state`를 비우면 소품 없는 `growing` 모양이고, 그림이 아직 없는 뱃지의 자리 채움이다. 넘음은 `FlameOverPose.tilted`로 고정한다(도감에서는 늘 같은 뱃지여야 한다). 금속 질감·광택·그림자는 쓰지 않는다. 도감은 한 판에 세 묶음을 위에서부터 놓는다(오늘의 불꽃이 → 기록한 날 → 비밀의 불꽃이, 탭으로 가르지 않는다). 뱃지를 누르면 시트(`showFlameBadgeSheet`)가 큰 뱃지·이름과 함께 모은 날과 조건 / 조건과 남은 날 / (못 모은 비밀의 불꽃이) 힌트 한 줄만 보인다. 못 모은 비밀의 불꽃이는 이름도 `???`로 가린다. 조건 판정과 장부는 `lib/flame_dex.dart`다: 조건은 기록에서 계산하고, 모은 사실은 도감 장부(`users/{uid}/data/flameDex` 문서)에 남겨 기록을 지워도 사라지지 않는다. 기록 탭의 도감 줄은 `FlameDexRow`. 새로 모은 것은 두 가지로 따로 남긴다. 알림(`told`): 다른 탭에서 기록 탭으로 들어올 때 아직 알리지 않은 것이 있으면 셸이 새 불꽃이 시트(`showNewFlamesSheet`)를 한 번 올린다. 하나면 큰 뱃지·이름·조건, 여럿이면 귀한 것부터(비밀의 불꽃이 → 기록한 날 큰 것 → 오늘의 불꽃이) 세 개까지 뱃지로 놓고 나머지는 "외 N개"다. 채운 버튼은 "도감에서 보기" 하나이고 닫기 버튼은 두지 않는다(바깥을 누르거나 내려서 닫는다). 뜨는 순간 알린 것으로 남겨 다시 뜨지 않는다. 새 표시(`seen`): 도감 줄의 "새 불꽃이 N"과 뱃지의 주황 점은 시트를 닫아도 남고 도감을 열 때 지운다. 홈에서는 띄우지 않는다(기록 직후 연출·알림 안내와 겹친다) |
| 기록 공유 이미지 | `RecordShareImage(summary:, shape:, style:)` / `showRecordShareSheet(context, summary:, decor:)` / `MonthRecordSummary.of(month, markKindFor:, today:)` | 기록 탭에서 한 달을 이미지로 내보낸다(`lib/record_share_image.dart`, 시트는 `lib/record_share_sheet.dart`, 계산은 `lib/month_record_summary.dart`). **남에게 보이는 그림이라 담는 것을 늘리지 않는다**: 달 이름, 일~토 달력과 날짜별 `FlameMark`, "기록한 날 N일", 종류별 일수(달성·근접·기록만, 범례를 겸한다), 불꽃이(기본 `growing`, 구독자는 고른 불꽃이), 맨 아래 앱 이름 줄(`appName` 굵게 + `appTagline`, 한 줄·한 색)뿐이다. 칼로리·목표·탄단지·체중·음식 이름, 기록 없는 날 수·분모(/31)·퍼센트, 닉네임, 연속 일수는 싣지 않는다(성적표처럼 읽히지 않게). 기록 없는 날은 지난날·앞날을 가리지 않고 숫자만 흐리게 두고 표시를 그리지 않으며, 하루도 없는 종류는 범례에서 뺀다. 바탕은 기본 `flameNight`(구독자는 고른 색), 달력은 흰 카드 한 장이고 그라데이션·그림자·장식을 넣지 않는다(예외: 아래 겨울 꾸밈의 평면 그림). 모양은 스토리용(9:16)·게시물용(4:5) 둘이고 정사각형은 없다. 게시물용은 높이가 모자라 불꽃이가 카드 머리로 들어가고 말풍선이 빠진다. 말풍선(`recordShareBubbleCopy`)은 숫자 없이, 기록한 날이 7일 미만이면 '이제 진짜 불 붙인다', 7일부터 'N월도 잘 탔다!'다. 이미지는 어느 기기에서 만들어도 같아야 하므로 글자 크기·굵게 설정을 따르지 않고(`TextScaler.noScaling`), 자리보다 크면 통째로 줄인다(`FittedBox`). 읽기 도구에는 속 글자를 낱낱이 읽히지 않고 미리보기에 설명 한 줄(`recordShareImageLabel`)을 붙인다. 버튼은 달력 카드 안 범례 아래 `AppButtonStyles.pillTonal` "공유하기"(`AppMonthCalendar.footerBuilder`)이고, 보고 있는 달에 기록한 날이 없으면(앞날의 달 포함) 자리째 숨긴다. 시트는 제목 '나의 N월 기록' → 미리보기(나갈 이미지 그대로) → 고르기 칸(모양 그림 + '전체 화면'/'카드'. 어디에 올리라고 정해 주는 쓰임새 이름(스토리용 등)과 비율 숫자는 적지 않는다) → 채운 버튼 "이미지 공유하기" 하나다. 누르면 미리보기의 `RepaintBoundary`를 찍어(`captureRecordShareImage`) OS 공유 창(`share_plus`)으로 넘기고, 내보내면 시트를 닫고 공유 창을 그냥 닫으면 시트를 남긴다. 만드는 동안은 `primaryCtaBusy`(글자·색 그대로, 스피너 없음)이고 모양·꾸밈을 바꿀 수 없다. **구독자 꾸미기**(Figma 20절, `RecordShareDecor`, `lib/record_share_style.dart`): 구독자(`CalendarTabScreen(isPro:)`)에게만 미리보기 왼쪽에 오늘의 불꽃이 여섯(도감 순서), 오른쪽에 바탕색 여섯(밤·겨울 초록·겨울 버건디·분홍·민트·하늘, `RecordSharePalette`)을 세로로 둔다. 무료 사용자 시트는 구독을 열 수 있는 기기(`paywallAvailable()`)면 같은 칸을 기본 꾸밈으로 옅게(45%) 잠가 두고 미리보기 아래 `xs`에 안내 글자 버튼('불꽃이와 색은 구독하면 고를 수 있어요 ›', `recordShareUnlockCopy`, `small` 굵은 `brandPrimary` + `chevronRight` `iconXs`, 높이 `minTouchCompact`)을 둔다(Figma 33절 마). 잠긴 칸은 읽기 도구에서 빠지고(안내 버튼이 대신 읽힌다), 칸이나 안내를 누르면 `showRecordShareSheet(onUnlock:)`으로 시트 위에 구독 화면을 연다. 구독하고 돌아오면 시트가 꾸미기 칸을 연 모습으로 바뀌고, 그냥 닫으면 그대로 잠겨 있다. 구독을 열 수 없는 기기의 무료 시트에는 칸도 안내도 없다. 고를 수 있는 불꽃이는 도감 장부에서 모은 것(`FlameDexEntry.earned`, 기록을 지워도 남는다)과 기본인 자라는 중이다. 모은 칸은 밤색 원, 못 모은 칸은 `shareFlameLockedTile` 원에 25%로 옅게 그리고(소품은 잉크) 누를 수 없다. 칸 불꽃이와 이미지 불꽃이는 크기 고정 그림이다. 밝은 바탕(분홍·민트·하늘)과 게시물용 흰 카드 머리에서는 불꽃이 소품을 잉크로 그린다(`onLightSurface`). 누르면 미리보기가 바로 바뀌고, 고른 꾸밈은 이 기기에 계정마다 기억해(SharedPreferences `recordShareStyle.<uid>`, 서버에 올리지 않는다) 다음에 그 꾸밈으로 연다. 기억한 불꽃이를 고를 수 없으면 불꽃이만 자라는 중으로 열고, 사용자가 불꽃이를 고르기 전까지는 바탕색만 바꿔도 기억한 불꽃이를 지우지 않는다(도감을 다 읽기 전에 열어도 기억이 남게). 꾸미기는 `loadRecordShareDecor(dex:, uid:)`로 만든다. 읽기 도구에는 불꽃이 칸을 도감 이름('완성한 불꽃이'), 바탕색 칸을 '분홍 바탕'처럼 읽히고 고른 칸과, 못 모은 칸(누를 수 없음, 도감 칸과 같은 말 '아직 못 모았어요')·이미지를 만드는 동안의 칸(누를 수 없음)을 알린다. **겨울 꾸밈**(Figma 20절 마-2·3, 바-1·2, `lib/record_share_winter.dart`): Remote Config `share_winter_decor`(`AppConfigKeys.shareWinterDecor`, 앱 기본값 꺼짐, 12월에 켜고 3월에 끈다)를 켜고 겨울 초록·버건디 바탕일 때만 그린다(`RecordShareImage(winter:)`, `RecordShareDecor.winter`). 스토리용은 위 가랜드(잎·전구·열매), 바닥 눈(물결 언덕 두 겹), 내리는 눈을 내용 위에 덮고 배치는 그대로다. 게시물용은 카드를 줄여 둘레에 전구 줄(전구 수는 카드 둘레 길이를 따라 바뀐다)을 두르고 바닥 눈·가장자리 눈을 그린다. 시트의 겨울 색 칸 원에는 흰 땡땡이를 찍어 꾸밈이 있음을 보인다(꺼져 있으면 무늬 없는 색). 값은 기기에 받아 둔 것을 읽고(`readShareWinterDecor`, 네트워크를 기다리지 않는다), 새 값은 강제 업데이트 확인이 받는다. Remote Config 기본값은 `AppRemoteConfig.defaults` 한곳에 모은다(`setDefaults`는 묶음을 통째로 바꿔 끼운다). 그림은 평면 도형뿐이고 그라데이션·그림자·유리 효과를 넣지 않는다 |
| 달 요약 카드 | `RecordSummaryCard(summary:, average:, today:, bubbleCopy:, onTap:)` / `MonthIntakeAverage.of(summary, intakeFor:)` | 기록 탭에서 구독자에게 달력 카드와 도감 줄 사이(위아래 `AppSpacing.sm`)에 보고 있는 달의 요약을 둔다(`lib/record_summary_card.dart`, 평균 계산은 `lib/month_intake_average.dart`). 구독 여부는 화면이 읽지 않고 셸이 `isProUser()`(`lib/pro_access.dart`)로 `CalendarTabScreen(isPro:)`에 넘긴다. 무료 사용자에게는 같은 자리에 잠긴 카드(`locked: true`, Figma 33절 라)를 둔다: 꺾쇠 자리에 '구독 전용' 꼬리표, 숫자 자리에 회색 막대를 두고 값은 그리지도 읽히지도 않는다(라벨 '기록한 날'·'기록한 날 평균'만 읽힌다). 말풍선은 리포트 코칭이 아니라 아래 기존 문구 규칙이고, 빈 달은 구독자 빈 카드와 같은 문구다. 빈 달이어도 카드 어디를 누르든 구독 화면(`openPaywall`)을 연다. 구독을 열 수 없는 기기(Android)의 무료 화면에는 카드도 그 여백도 없다. 담는 것: "N월 리포트" 머리줄, 소품 없는 `growing` 불꽃이 + 밝은 말풍선(`LightBubble`, `bgBubbleLight`), "기록한 날" N일, "기록한 날 평균" kcal(반올림, 천 단위 쉼표). 평균의 분모는 `MonthRecordSummary.marks`의 날(기록한 날, 오늘 뒤 제외)뿐이고 그날 kcal 은 달성 판정과 같은 기준(음식별 kcal 합, `kcalOverride` 반영)이다. 담지 않는 것: 기록 없는 날 수·분모(/31)·퍼센트·목표 대비·"0일", 종류별 일수(리포트 화면 몫). kcal 은 `MonthRecordSummary`에 싣지 않는다(공유 이미지로 넘어가는 객체라 남에게 보이는 그림에 새기 쉽다). 말풍선은 불꽃이 리포트의 말풍선(코칭 첫 줄, `flameReportCardBubble`)이다. 기록한 날이 7일(`recordSummaryReadDays`) 미만인 달과 아무 규칙도 안 걸린 달은 숫자 없는 기존 문구(`recordSummaryBubbleCopy`)를 쓴다: 이번 달이고 기록한 날이 7일 미만이면 '이번 달도 지켜보는 중이야', 그 밖에는(지난달은 기록한 날 수와 상관없이) 'N월 기록, 내가 읽어봤어'. 공유 이미지 말풍선과 같은 문구를 쓰지 않는다. 말풍선은 후보 문구(기존 문구 + 코칭 말풍선 13개, `recordSummaryBubbleReserve`) 중 가장 큰 것만큼 자리를 잡아(`reserve`) 문구와 달이 바뀌어도 크기가 같다. 기록한 날이 없는 달은 머리줄을 그대로 두고 본문 자리에 불꽃이 없이 가운데 한 줄(`small` + `textSecondary`, `recordSummaryEmptyCopy`)만 둔다: 이번 달 '첫 기록을 남기면 여기에 모여요' / 지난달 '이 달은 모인 기록이 없어요' / 앞날의 달 '아직 오지 않은 달이에요'. 본문은 보이지 않게 자리만 잡아(읽기 도구에서도 빠진다) 글자 배율이 달라도 기록 있는 달과 카드 높이가 같다. 기록한 날이 있는 달은 카드 전체를 누를 수 있다(`Material` + `InkWell`, 읽기 도구에 버튼으로 알린다). 머리줄 오른쪽에 꺾쇠(`LucideIcons.chevronRight`, `iconNav`, `textTertiary`)를 두고, 누르면 그 달의 불꽃이 리포트(아래 줄)를 루트 Navigator로 연다. 빈 달은 누를 수 없고 꺾쇠도 없다. 리포트는 기록 탭이 계산해 카드에 말풍선과 `onTap`만 넘긴다(카드는 기록을 읽지 않는다). 디버그 빌드에서는 설정의 "(디버그) 구독 상태로 보기"(`debugProOverride`, 메모리에만 있고 릴리즈 빌드에서는 줄도 없고 값도 무시한다)로 볼 수 있다 |
| 불꽃이 리포트 | `FlameReportScreen.route(report)` / `FlameReport.of(month, today:, dayFor:, goals:)` | 달 요약 카드를 누르면 열리는 구독 전용 화면(`lib/flame_report_screen.dart`, Figma 18절). 계산은 `lib/flame_report.dart`(순수 Dart, 기록은 주입받은 `ReportDay` 함수로만 읽는다. 앱에서는 `recordedReportDay`·`currentReportGoals`(`lib/calendar_tab_screen.dart`)가 캐시에서 읽어 Firestore 추가 읽기가 없다), 숫자를 넣는 문구 조립은 `lib/flame_report_copy.dart` 한곳이다. 결과는 `MonthRecordSummary`(공유 이미지)에 싣지 않는다. AppBar는 뒤로 + "N월 리포트", 흰 카드 다섯 장을 스크롤한다. ① 불꽃이 한마디: 소품 없는 `growing` 불꽃이 + `LightBubble` → 찾은 것 최대 3줄(점 + 본문 `small` 굵게 `textStrong` + 보조 `caption` `textSecondary`, 줄마다 한 번에 읽힌다. 보조 줄의 '→'는 '에서'로 읽힌다). ② 기록한 날: "N일" → 막대 한 줄을 목표 근처(`brandPrimary`) / 넘은 날(`statusOver`) / 모자란 날(`brandPrimary45`)로 나누고 → 같은 색 점 범례 → "목표에서 300kcal 안쪽이면 목표 근처예요". 목표 근처는 달력의 달성 + 근접과 같은 판정(`goalAchievementFor`, 그날 목표 스냅샷과 ±300)이다. 목표 스냅샷이 없는 날(달력에서 '기록만')은 가르지 않고 넷째 묶음 '목표 없던 날'(`fillPlaceholder`)로 막대·범례에 있을 때만 더해, 묶음의 합이 기록한 날과 같다. 가를 수 있는 날이 하나도 없으면 셋은 빼고 설명을 "목표를 정한 뒤 기록한 날부터 나눠 볼 수 있어요"로 바꾼다. ③ 하루 평균: "1,840 kcal"(요약 카드와 같은 `MonthIntakeAverage`) → "내 목표"(그 달 기록한 날의 목표 스냅샷 평균, 달 안에서 바뀌었으면 "내 목표 평균") / "목표와 차이"("N kcal 적어요·많아요", 0이면 "목표와 같아요") → "기록한 날만 평균에 넣어요". 스냅샷이 없으면 목표 두 줄을 뺀다. ④ 탄단지 비율: "내 평균"·"목표" 막대 두 줄(열량 비율 탄 4·단 4·지 9, 색 `macro*OnLight`) → 색 점 범례 "탄 Ng · 단 Ng · 지 Ng"(내 평균, 탄단지가 있는 날만 나눈다) → "탄단지가 있는 기록 기준". 목표는 날짜별 스냅샷이 없어 지금 목표를 쓰고, 목표가 없는 계정(온보딩 전)은 목표 줄을 뺀다. ⑤ 자주 먹는 음식: 이름(앞뒤 공백을 다듬어 같은 이름)별 횟수 상위 5개(순위 숫자 `brandPrimary` 굵게, 이름 두 줄까지, "N번"), 같은 횟수는 최근에 먹은 것 먼저, 줄 사이 `divider`. **퍼센트·분모(/31)·기록 없는 날 수는 화면 어디에도(읽기 라벨 포함) 쓰지 않는다.** 기록한 날이 7일(`recordSummaryReadDays`) 미만이면 말풍선 '조금만 더 모아줘'와 "7일 이상 기록하면 불꽃이가 찾은 것을 알려줘요" / "지금은 N일이에요" 한 줄만 두고 나머지 네 카드는 그대로다. 기록한 날이 없는 달은 열 수 없다. 코칭은 규칙 기반(AI 호출 없음)이고 짚는 규칙 6개·칭찬 규칙 7개가 `FlameReportRule` 순서대로 우선이다. 말풍선 문구는 사용자 확정이라 고치지 않는다. 조건 숫자는 `FlameReportThresholds` 한곳에 둔다. 찾은 것은 짚기 위 2 + 칭찬 위 1(칭찬이 없으면 짚기 3, 짚기가 모자라면 칭찬으로 채움), 말풍선은 걸린 짚기 맨 위(없으면 칭찬 맨 위, 아무것도 없으면 'N월 기록, 내가 읽어봤어')이고 찾은 것 첫 줄에 온다. 걸린 규칙이 세 줄에 모자라면 규칙과 상관없이 그 달 기록에서 읽은 것(`flameReportFacts`: 가장 자주 먹은 음식 → 가장 길게 이어 기록한 날 → 평일·주말 평균 차이)으로 채운다. 잘잘못을 가리지 않고 있는 그대로 말하고, 걸린 규칙이 이미 말한 내용은 뺀다. "짚을 것이 없다"는 말은 쓰지 않는다(구독 전용 화면이 비어 보인다). 지난달 말풍선 규칙은 이번 달 말풍선에서 건너뛴다(저장하지 않고 지난달 기록으로 같은 계산을 건너뛰기 없이 한 번 돌린다. 건너뛰면 고를 것이 없으면 그대로 쓴다) |
| 웰컴 그림 | `const FlameDiner()` | 로그인 전 웰컴 화면 맨 위 그림 '불꽃이 식당'(Figma 31절 `403:606`, 360×212, 불꽃이는 30절 `웰컴 불꽃이` `402:1134`). 식탁 뒤 가운데 숟가락 든 주인공(기본 얼굴), 왼쪽 셰프(뒤집개·패티)·오른쪽 덤벨(머리띠·땀)로 '먹든 ↔ 말든', 식탁 앞에 닭다리 든 도둑과 쫓는 경찰. 부모 폭을 다 쓰고 높이는 `FlameDiner.aspectRatio`로 정한다(웰컴은 최대 420폭). `FlameMascot`의 몸통·얼굴·붓을 같이 쓰려고 `flame_mascot.dart`의 `part`로 둔다. 소품은 밝은 바탕용 잉크색, 모자·머리띠는 흰 면 + 잉크 선, 음식은 `flameCushion`·`flameScene`·`flameSceneDeep` 남색 면이다. 손은 카메라 엄지처럼 몸통색 타원을 몸통 옆선에 걸쳐 소품 위에 얹는다. 모자·머리띠 옆선은 머리 윤곽 곡선을 따른다(선이 있으면 선 굵기 반만큼 안으로). `FlameDiner(intro:, introFrom:)`으로 등장 연출을 그린다(11절 "움직임"). 둘 다 비우면 정지 그림이다. 장식이라 읽기 도구에 아무것도 내지 않는다 |
| 대시보드 카드 | `FlameDashboardCard(headerLabel:, state:, bubbleText:, intakeKcal:, goalKcal:, macros: [MacroProgress(...)], onEditGoal:)` | 평면 밤색 카드. 말풍선은 숫자 없는 문구 한 줄이다. 문구는 `FlameBubbleRotation`으로 고르고 `HomeReturnWatcher`의 `builder` 안에서 읽는다. 앱을 켠 뒤 그날을 처음 볼 때는 며칠째인지로 고르고(`flameBubbleCopyFor`: 상태가 바뀐 날 후보 1), 그 뒤로는 다른 탭에서 홈 탭으로 돌아올 때마다 같은 상태의 다음 후보로 넘어간다. 탭 고름은 셸이 탭마다 씌우는 `MainTabActive`로 안다(`TickerMode`는 덮은 화면으로도 꺼져 탭 바꾸기와 가를 수 없다). 끝까지 가면 처음으로 돌아간다. 상태가 바뀌면 새 상태의 후보 1부터다. 다시 그리기, 날짜 바꾸기, 백그라운드에서 돌아오기, 홈에서 연 화면·시트·대화창 닫기로는 바뀌지 않는다. `HomeReturnWatcher`가 내려 주는 홈 보임(`HomeVisibility`, 기록 직후 연출이 읽는다)은 화면·시트에 덮이면 꺼지고, 대화창(`showConfirmDialog`·`AppDialog`·`showDialog`·날짜 고르는 창·식사 메뉴 `showMealMenu` 등 `RawDialogRoute`)과 대화창만 여는 작은 시트(`routeSettings: RouteSettings(name: homeQuietRouteName)`)는 덮은 것으로 치지 않는다. 이를 위해 앱 `MaterialApp`에 `navigatorObservers: [appRouteStack]`을 둔다. 넘음 외 상태는 후보 1만 반말이고 후보가 4개, 넘음은 모두 반말이고 후보가 11개다(짧은 감탄·되묻기와 넘쳐도 받아 주는 말, 시키는 반말은 넣지 않는다). 말풍선 글자는 가운데 정렬이라 최소 폭(88)보다 짧은 문구도 가운데에 온다. 막대 색은 `macro*OnDark`. 주간 줄과 카드는 `RecordRevealHost`(`lib/record_reveal.dart`)로 함께 감싸고, `reveal:`(`FlameCardReveal`)·주간 줄 `markTransition:`은 호스트가 넘긴 프레임만 쓴다. 문구는 호스트 밖(`HomeReturnWatcher`의 `builder`)에서 빌드마다 한 번 골라 `RecordRevealValues`로 넘긴다(연출 프레임마다 고르지 않는다) |
| 주간 줄 | `WeekFlameStrip(days: sundayWeekOf(d), today:, selected:, markFor:, streak:, onDayTap:, markTransition:)` | 일~토 7칸, 칸마다 탭 영역. 오늘은 남색 링, 상단 날짜 줄·칸 누르기로 옮겨 간 날(보고 있는 날)은 옅은 남색 원 + 남색 굵은 요일 글자로, 둘을 모양(테두리/채움)으로 가른다. 다른 주로 가면 링은 없고 원만 남는다. "연속 N일"은 기록한 날 기준이고 0이면 숨긴다. `markTransition`은 기록 직후 연출의 그날 칸(위 대시보드 카드)이고, "연속 N일"은 바로 바뀐다 |
| 달력 칸 표시 | `AppMonthCalendar(dayMarkerBuilder:, markerLegend: [CalendarMarkerLegendItem(...)])` | 날짜 아래에 위젯을 둔다(캘린더 탭). 달성 여부는 불꽃 표시로만 보인다. 옛 색 점 모드(`dayDotColorBuilder`·`dotLegend`)와 `achievement*` 색은 지웠다 |
| 로그인 버튼 | `SocialLoginButton(provider: SocialLoginProvider.google/apple/kakao, onPressed:, busy:)` | 로그인 시트(`showLoginSheet`, 웰컴 "로그인하기"가 화면을 넘기지 않고 하단에서 올림)·게스트 전환 시트. 높이 52, 모서리 `AppRadius.lg`. 아이콘은 왼쪽 같은 자리(`iconMd` 칸), 글자는 버튼 가운데라 쌓아도 아이콘 줄이 맞는다. `busy`인 버튼만 스피너, 나머지는 `onPressed: null`로 막되 면 색은 서비스 가이드 색 그대로다. Google 아이콘은 4색 `GoogleLogo(size:)`(설정 계정 배지도 같은 로고) |
| 한글 줄바꿈 | `Text(keepAll(s), semanticsLabel: s)` | 좁은 칸의 한글 문장이 띄어쓰기에서만 줄바꿈되고, 같이 읽히는 낱말 사이에서는 갈리지 않는다(8절 "줄바꿈"). 대화창·입력창·고르기 칸은 이미 적용했다. 두 줄 이상이 될 수 있는 새 글자 자리에는 이것을 쓴다 |
| 앱 시작 로딩 화면 | `const AppLoadingScreen()` / 로그인 처리 중 `appLoadingRoute()` | 앱을 켤 때 게이트(연결·업데이트·로그인·내 정보)가 기다리는 자리와, 웰컴에서 로그인을 처리하는 동안에만 쓴다. 로그인 처리 중에는 `appLoadingRoute()`를 움직임 없이 올린다: "로그인 없이 사용하기"는 약관 동의 직후, Google·Apple·카카오는 계정 창에서 돌아온 직후(`AuthService.signInWith*`의 `onProviderDone`)다. 버튼 스피너를 보며 기다리지 않고, 홈이 준비될 때까지 같은 화면이 이어진다. 실패하면 걷어 내고 원래 자리에 오류를 보인다. 불꽃이(`AppLoadingScreen.mascotState` = 소품 없이 웃는 `growing` 모양, 앱 아이콘과 같은 얼굴, 높이 `AppSizes.launchMascotHeight` 180, `onLightSurface: true`)는 처음부터 보이고, 소품을 뺀 몸통이 화면 한가운데 온다. 몸통이 상자 바닥에 붙어 있어 상자를 `AppLoadingScreen.mascotLift`(19.2, `FlameMascot.bodyCenterOffset`)만큼 올린다. 문구는 1초(`revealDelay`)를 넘을 때만 그 아래에 나타난다. 문구는 `AppLoadingScreen.copies`("불꽃이가 장작 챙기는 중이에요"·"불꽃이가 기록장 펼치는 중이에요")를 돌려 쓴다. 기다림마다 아무 문구에서 시작해 2.5초(`copyInterval`)마다 다음 문구로 서서히 바뀐다. 불꽃이의 자리·크기·모양은 iOS 런치 화면의 그림과 같아야 한다(11절 "앱을 켤 때"). 게이트가 차례로 넘겨받아도 1초는 처음부터 센다(한 번에 하나라도 떠 있으면 같은 기다림). 게이트에 스피너를 따로 두지 않는다 |

공용 컴포넌트를 쓰지 않는 곳(정리 대상 아님): 검색창(`food_search_screen.dart`, 높이 `searchFieldHeight` 알약), 여러 줄 메모(검색 문의 시트는 `AppTextField`와 같은 면·테두리를 직접 그린다), 섭취량 조절기(`food_detail_screen.dart`), 시·분 입력, 날짜 선택·시간 입력·사진 출처 대화창.

목표 수정 `_MacroField`는 `AppTextField`로 옮겼다(라벨 앞 색 점 `labelLeading`, 라벨 오른쪽 `labelTrailing`).

## 8. 문구

- 확인 창 버튼은 동작 이름("삭제"/"취소", "나가기"/"취소"). "예"/"아니오"·"확인"을 쓰지 않는다.
- 오류 문구, 확인 창을 거치는 작업, 이탈 확인 문구는 [SCREEN_SPEC 3장](SCREEN_SPEC.md#3-공통-규칙)을 따른다.
- 토스트·확인 창은 해요체다. "~하시겠습니까?", "~됩니다"를 쓰지 않고 "~할까요?", "~돼요"로 쓴다. 되돌릴 수 없는 무거운 동작(기록 삭제·탈퇴)만 "정말 ~하시겠어요?"를 쓴다.
- "AI"라는 말을 쓰지 않는다(사용자 결정, 2026-12-16). 화면·iOS 위젯·알림 문구 모두다. "AI가 분석해요" 대신 동작만 쓰거나("사진 분석 완료!", "음식을 분석하고 있어요", "사진 인식 무제한 이용 중") 불꽃이를 주어로 쓴다. 코드 주석·테스트 이름·로그는 상관없다.
- 성공 토스트는 "~했어요"로 쓴다. "~완료!"와 느낌표를 쓰지 않는다(느낌표는 불꽃이 말풍선에만).
- 토스트 끝에는 마침표를 찍지 않는다. 두 문장이면 문장 사이에만 찍는다("…실패했어요. 잠시 후 다시 시도해주세요"). 확인 창 본문은 문단이라 마침표를 찍는다.
- 보조용언은 붙여 쓴다(사용자 결정, 2026-12-16). 한글 맞춤법 제47항이 붙여 쓰기를 허용하는 꼴, 곧 본용언이 "-아/-어"로 끝나고 바로 보조용언(주다·드리다·보다·두다·놓다·있다·버리다·내다·가다·오다)이 오는 경우다.
  - 예: "입력해주세요", "시도해주세요", "검색해보세요", "알려드려요", "챙겨드려요", "재보고 있어요", "켜져있어요", "비워둘게요". 불꽃이 반말 말풍선도 같다("보여줘", "붙여줘").
  - 맞춤법상 붙일 수 없는 꼴은 띄운다: "-고 있다·-고 싶다"("계산하고 있어요", "먹고 싶어요"), "-지 않다·-지 못하다"("먹지 않았어요"), "-게 하다·-게 되다", 본용언 뒤에 조사가 붙은 경우("읽어도 보세요"), 본용언이 합성어인 경우("덤벼들어 보세요").
  - 이 규칙 전에 띄어 쓴 문구("켜져 있어요" 등)는 그 문구를 고칠 때 함께 붙인다.
- 탄수화물·단백질·지방: 숫자 옆 라벨은 한 글자("탄 30g · 단 12g · 지 5g". 예외: 음식 분석 요약 카드 범례는 자리가 넉넉해 "탄수화물 77g"처럼 다 쓴다), 오류 문구는 입력칸 이름 그대로("탄수화물·단백질·지방은 …"), 안내 문장은 "탄단지"까지 허용한다. 빗금(탄/단/지)은 쓰지 않는다(읽기 도구가 "빗금"으로 읽는다). 나열은 가운뎃점(·)으로 한다.
- 날짜·목표 용어: "이날"(붙여 씀), "목표일"(목표 날짜 대신), "바꾸기"(변경하기 대신. "이름 바꾸기", "순서"·"순서 바꾸기").
- 줄바꿈: 같이 읽히는 낱말이 줄 끝과 다음 줄로 갈리지 않게 한다. 기기 폭과 글자 크기에 따라 끊기는 자리가 달라 문구로는 맞출 수 없으므로 `keepAll`(`lib/widgets/keep_all.dart`)이 아래 띄어쓰기를 줄바꿈 없는 띄어쓰기(U+00A0)로 바꾼다. 폭이 같아 모양은 그대로다. '띄어쓰기 + U+2060'으로는 묶이지 않는다(Flutter는 띄어쓰기를 늘 줄바꿈 자리로 본다). 규칙을 고치면 `test/keep_all_test.dart`에 예문을 더한다. 그 파일은 문자열뿐 아니라 여러 폭에 실제로 배치해 묶음이 갈리지 않는지도 본다.

  | 붙이는 것 | 예 | 피하는 끊김 |
  | --- | --- | --- |
  | 한 글자 낱말 + 뒤 낱말(관형사·부사·의존명사) | 이 기기, 끌 수 있어요, 더 먹을, 한 끼 | 이 / 기기에서 |
  | 앞 낱말 + 의존명사(수·것·거·줄·때·데·뿐·듯·척·채·적) | 먹을 때, 할 줄 | 먹을 / 때 |
  | 본용언(-아/-어·-고·-게·-지) + 띄어 쓴 보조용언(주다·드리다·보다·두다·놓다·있다·없다·않다·싶다·버리다) | 계산하고 있어요, 먹지 않아요(붙여 쓰는 "-아/-어" 꼴은 이미 한 낱말이다) | 계산하고 / 있어요 |
  | 숫자 + 4글자 이하 단위 | 1,200 kcal, 3 끼 | 1,200 / kcal |

  - 한 묶음은 띄어쓰기를 빼고 10글자(`maxBoundLength`)까지다. 한 줄보다 긴 묶음은 글자 단위로 갈리기 때문이다. 문구에 쓴 U+00A0 앞뒤도 같은 묶음으로 센다.
  - 표에 없는데 꼭 붙여야 하는 곳은 문구에 줄바꿈 없는 띄어쓰기(`\u00A0`)를 쓴다. 표에 넣을 만큼 자주 나오면 규칙에 더한다.
  - 줄바꿈(`\n`)을 문구에 넣어 줄을 맞추지 않는다. 폭이 바뀌면 짧은 줄이 생긴다. 짧은 두 문장을 한 줄에 하나씩 보이려고 문장 사이에 넣는 `\n`만 예외다(제목·말풍선·대화창 설명). 문장 가운데에는 넣지 않는다.
  - 화면 낭독기에는 원문을 넘긴다(`semanticsLabel: s`). 테스트에서 글자로 찾을 때는 `keepAll(s)`로 찾거나 `keepAllPlain(화면 글자)`(U+2060을 빼고 U+00A0을 띄어쓰기로 바꾼다)으로 원문과 비교한다. U+2060만 빼면 묶은 자리의 U+00A0이 남아 어긋난다. `keepAllPlain`은 문구에 직접 쓴 U+00A0도 띄어쓰기로 바꾸므로, 그런 원문은 원문 쪽도 `keepAllPlain`에 넣어 비교한다.
- 불꽃이 말투: 불꽃이는 지켜본다. 압박은 풀 방법이 있는 곳에만 건다.
  - 기록을 안 한 날: 시간이 갈수록 세게 조른다. 기록하면 바로 풀린다.
  - 기록한 날: 숫자가 얼마든 먼저 반긴다.
  - 목표를 넘은 날: 놀람·놀림까지만 한다. "오늘"이라는 날과 불꽃이 자신을 향한 말("오늘 무슨 날이야?", "엥, 불꽃이 넘쳤어")은 괜찮고, 장난기 있는 되물음("진짜 더 먹을 거야?")이 선이다.
  - 쓰지 않는 말: 몸·외모("살찌겠다"), 실망·화("실망이야"), 명령("그만 먹어"), 다음 날까지 끄는 말("어제 많이 먹었으니…").

## 9. 점검 명령

zsh에서 glob은 반드시 따옴표로 감싼다(`--include='*.dart'`). 안 감싸면 `no matches found`로 0처럼 보인다.

```sh
P='Color\(0x|Color\.from(ARGB|RGBO)|(^|[^A-Za-z])Colors\.[a-z]|fontSize: *[0-9]|(^|[^A-Za-z])FontWeight\.|VisualDensity\.compact|MaterialTapTargetSize\.shrinkWrap|BoxConstraints\(\)|Gradient\(|BoxShadow|BackdropFilter|ImageFilter\.blur|elevation: *[1-9]|ElevatedButton|(const|final) Color _|static const Color |withValues\(alpha'

# 1) 이 브랜치에서 바꾼 줄(lib/theme/ 제외). 기대: 출력 없음
git diff -U0 "$(git merge-base main HEAD)" -- lib ':!lib/theme' | grep -E '^\+[^+]' | grep -E "$P" | grep -v 'Colors\.transparent'
# 2) 새로 만든(추적 안 되는) 파일. 1)의 git diff 는 이 파일을 보지 못한다. lib/theme/ 는 토큰 정의라 뺀다. 기대: 출력 없음
git ls-files --others --exclude-standard lib test | grep -v '^lib/theme/' | xargs grep -nE "$P|(^|[^A-Za-z])size: *[0-9]" | grep -v 'Colors\.transparent'
# 3) 탭 영역 하한. 기대: 바꾼 파일에서 탭 위젯 히트 없음(레이아웃용 상자는 허용)
grep -nE 'min(Width|Height): *([0-9]|[1-3][0-9]|4[0-3])(\.[0-9]+)?[,)]' <바꾼 파일들>
# 4) 기대: No issues found. 인자 없는 `flutter analyze`는 build/ 산출물까지 잡으므로 쓰지 않는다
flutter analyze lib test
# 5) 기대: 모두 통과
flutter test
```

`lib/` 전체 대상 grep은 0이 아니다(기존 화면 이전 중). 기준은 1)·2)의 "바꾼 코드에서 0"이다. 아이콘 크기 숫자(`size: 20`)는 기존 줄이 많아 1)의 `P`에 넣지 않았다. 바꾼 줄에서 직접 확인한다.

## 10. UI 변경 전 확인 목록

- [ ] `theme/theme.dart`를 import하고 색·글자·간격을 2절 표에서 골랐다
- [ ] 색 리터럴·`Colors.*`·`fontSize` 숫자·`FontWeight.*`·사설 색 상수가 없다(0절 1~3)
- [ ] 탭 영역 48(최소 44), 하단 주요 버튼 `primaryCta`(0절 4, 4절)
- [ ] 그림자·그라데이션·블러·`ElevatedButton`이 없다(0절 5)
- [ ] 움직임은 `AppMotion` 토큰만 쓰고, 끝나지 않는 애니메이션(분석 중 흔들기 예외)·`Timer` 지연이 없고, 동작 줄이기에서 바로 최종 값이다(11절 "움직임")
- [ ] 색을 5절의 의미대로 썼고 탄단지는 바탕에 맞는 `macro*OnLight`/`macro*OnDark`다. `macroCarbOnLight`를 글자색으로 쓰지 않았다
- [ ] 어두운 면 전용 토큰(`flameNight`·`navyRaised`·`macroTrack`·`textMacroLabel`·`macro*OnDark`)을 밝은 면에 쓰지 않았다(예외: 핵심 동작 `primaryCtaNight`(기록으로 이어지는 버튼·웰컴 "로그인하기"·설정 게스트 카드 로그인·"구독하기" 시트·온보딩 "완료")·동의 창 `primaryNight`·기록 공유 이미지·공유 꾸미기 불꽃이 칸 원·구독 화면 머리 블록과 고른 상품 테두리)
- [ ] 테마가 처리하는 속성을 다시 지정하지 않았다(6절)
- [ ] 토스트 `showAppToast`, 확인 창 `showConfirmDialog`/`AppDialog`(버튼은 동작 이름), 입력창 `AppTextField`다(7·8절)
- [ ] 아직 못 누름은 `onPressed: null`만(색 지정 없음), 처리 중은 `primaryCtaBusy`만(글자 그대로, 스피너 없음)이다. 채운 버튼은 한 화면에 하나, 입력칸은 한 줄에 하나다(11절)
- [ ] 9절 명령 1)~5)의 기대 결과를 확인했다

## 11. 상태·배치 규칙

화면이 "지금 무엇을 할 수 있고 무엇을 해야 하는지"를 보이게 하는 규칙이다. 색·크기(0~7절)가 모양을 정한다면, 이 절은 언제 무엇을 보이고 숨길지를 정한다.

### 버튼 상태

| 상태 | 코드 | 보이는 모양 |
| --- | --- | --- |
| 누를 수 있음 | `onPressed: 함수` | 채운 남색 |
| 아직 못 누름(입력이 비었음, 고르지 않음) | `onPressed: null`. 색은 지정하지 않는다 | 같은 버튼을 옅게: `brandPrimary40` 면 + 흰 글자(테마). 대화창 주 동작도 같고, 취소·글자 버튼은 회색 |
| 처리 중(눌러서 기다리는 중) | `onPressed: null` + `primaryCtaBusy` | 글자·색 유지, 스피너 없음. 옅게 바꾸면 "안 눌렸나" 하고 다시 누른다 |

- 입력을 다 채워야 넘어가는 온보딩 신체 정보 "다음"만 꺼졌을 때 흰 면이다(`primaryCtaQuietDisabled`, 2절 표). 색은 토큰이 정하고 화면은 `onPressed: null`만 쓴다.
- 화면 코드에 `disabledBackgroundColor`/`disabledForegroundColor`를 새로 쓰지 않는다. 예외: 로그인 버튼(`SocialLoginButton`)은 서비스 가이드 색이라 컴포넌트 안에서 꺼진 색을 원래 면·글자 색으로 둔다.
- Figma Button v2에는 비활성 변형이 없다. 이 표가 기준이다.

### 강조는 하나만

- 한 화면·시트·대화창에서 채운 버튼은 하나다. 나란히 놓인 두 버튼은 주 동작만 채우고, 다른 하나는 중립 면(`bgNeutralButton`)·글자·외곽선 버튼으로 낮춘다. 확인 창은 `showConfirmDialog`/`AppDialog`가 지킨다.
- 자주 쓰지 않는 옵션(고급 설정)은 접어 두고 눌러서 펼친다.
- 빈 상태에서는 쓸 일 없는 동작(정렬·편집·삭제)을 숨긴다. 무엇이 없는지 한 줄("아직 저장한 음식이 없어요")과 채우는 버튼 하나("음식 추가")만 둔다. 같은 동작의 버튼이 제목 줄에도 있으면 빈 상태에서는 제목 줄 쪽을 숨긴다(마이 식단 '추가').

### 누름 반응

- 누를 수 있는 면(카드·목록 행)은 `InkWell`이나 공용 버튼으로 만든다. `GestureDetector`만 쓰면 눌러도 아무 반응이 없다. 예외: 끌기·길게 누르기처럼 제스처 전용인 곳, 누름 모양을 직접 그리는 식사 카드(`MealCard`).
- 하단 메뉴바 칸(`AppTabBar`): 누른 칸에는 물결·눌림·포커스 색을 그리지 않는다(`InkWell`은 두되 `NoSplash` + 투명 `overlayColor`). 대신 손가락이 닿으면 바 전체(흰 알약)가 `AppMotion.tabPressIn`(100) 동안 `tabPressScale`(1.04)까지 커지고, 끌거나 길게 누르는 동안에도 그대로 있다가 마지막 손가락을 뗄 때 `tabPressRelease`(150)에 돌아온다. 빨리 떼도 끝까지 커졌다가 돌아온다. 날것의 포인터(`Listener`)만 보므로 칸 누르기·끌기·길게 누르기와 다투지 않는다. 기록 버튼(+)은 바가 아니라 따로 커지지 않는다. 동작 줄이기에서는 움직이지 않고 바로 그 크기다. 햅틱은 없다. Meta Muse 앱 참고(2026-12-16 사용자 결정).
- 식사 카드(Figma 15절 P): 누르면 `AppMotion.pressIn`(100) 동안 조금(`pressTap`) 줄며 면이 `bgPressed`로 바뀌고, 떼면 `pressRelease`(150)에 돌아온다. 빨리 떼도 그만큼은 보인다. 길게 누르기가 되는 카드(추가한 식사)는 누름이 정해진 때부터 길게 누르기 판정까지(400) `AppMotion.hold`(일정한 속도)로 `pressScale`(0.96)까지 다 줄고, 다 준 순간 `mediumImpact` 햅틱과 함께 식사 메뉴가 뜬다. 줄어드는 정도가 "조금 더 누르면 메뉴"를 알린다. 아침·점심·저녁은 짧은 누름 정도까지만 준다.

### 입력칸

- 한 줄에 하나씩 쌓는다(`Column` 안 `AppTextField`, 칸 사이 `AppSpacing.md`). 눈이 위에서 아래로만 움직이고, 한 칸의 오류 문구가 옆 칸을 밀지 않으며, 키보드 "다음" 순서가 보이는 순서와 같다. 예: 온보딩 신체 정보.
- `AppTextFieldRow`(나란히 두 칸 이상)는 짝으로 읽어야 뜻이 되는 칸에만 쓴다: 시·분, 영양성분표 스캔 결과처럼 짧은 숫자를 표와 대조하며 고치는 칸(`nutrition_label_scan_screen.dart`: 기준량 · 열량 한 줄, 탄 · 단 · 지 한 줄, 키보드 "다음"은 보이는 순서).
- 키보드 위 완료 바(`keyboard_actions`, 높이 `kKeyboardActionsBarHeight`)는 화면 본문 위에 겹쳐 그려진다. `disableScroll: true`로 스크롤을 직접 맡는 화면은 입력칸에 포커스가 있는 동안 본문 아래를 그만큼 띄워(`AnimatedPadding`, 올릴 때 즉시·내릴 때 `AppMotion.keyboardBarDismiss`) 누른 칸이나 바의 위·아래 화살표로 옮겨 간 칸이 바에 가리지 않게 한다(직접 기록 시트·영양성분표 분석).
- 입력칸이 든 대화창의 저장이 서버를 오래 기다려야 하면(닉네임 수정, 서버 함수 1~2초 + 콜드 스타트) 창에서 기다리지 않는다. 막을 수 있는 것(입력 중 중복 힌트로 '이미 사용 중'·확인 중)은 창에서 막고, 저장을 누르면 창이 새 값을 돌려주며 바로 닫힌다. 부른 화면이 새 값을 바로 보이고 저장은 뒤에서 한다(`NicknameUpdater`, `lib/nickname_update.dart`: 요청 순서대로 하나씩 저장해 마지막 요청이 최종값이 된다. 마지막 저장이 실패하면 저장된 값으로 되돌리고 토스트. 토스트 핸들은 기다리기 전에 `AppToaster.of`로 잡아 다른 탭·화면에서도 보인다). 보이는 값은 사용자 문서 캐시에 먼저 넣지 않는다(실시간 리스너가 스냅샷마다 캐시를 통째로 바꿔 옛 값으로 덮인다).
- 이런 창은 키보드와 창이 함께 닫혀야 한다. 키보드가 먼저 내려가는 길은 둘이다. ① 키보드 '완료' 키: 입력칸 기본 동작이 포커스를 놓는다. `AppTextField(onEditingComplete: 저장)`으로 넘기면 포커스를 놓지 않는다(`onSubmitted`로 넘기면 놓는다). 저장할 수 없을 때는 키보드가 그대로 남는다. ② 버튼: 앱 전체의 `KeyboardDismissWrapper`(`lib/keyboard_dismiss.dart`)가 입력칸 밖을 누르는 순간(손가락이 닿을 때) 포커스를 놓는다. 버튼도 예외가 아니다. 창을 `KeepKeyboardOnTap`으로 감싸면 그 안을 눌러도 키보드가 남는다. 창 밖 덮개를 누르면 전처럼 키보드만 내려간다.
- 직접 기록 시트(`lib/direct_record_sheet.dart`)는 시안(Figma 19절 M)대로 "음식명 + 먹은 양" 한 줄, 탄수화물·단백질·지방 한 줄이다. 짧은 g 숫자를 한눈에 채우는 칸이라 키보드 "다음" 순서가 보이는 순서(왼쪽→오른쪽, 위→아래)와 같고, 오류는 칸 아래가 아니라 버튼 위 한 줄로 보여 옆 칸을 밀지 않는다. 마이 식단 '직접 입력'도 같은 시트이고 양 칸 이름만 '기준량'이다(7절 "음식 입력 시트").

### 기다림 표시

- 목록·카드 내용을 불러올 때: 스피너 대신 스켈레톤(최종 모양의 틀, 흰 카드 위 `skeletonFill` 막대, 움직이지 않는다). 예: 음식 검색 결과(결과 카드 4장, 막대 `skeletonTitleHeight`·`skeletonLineHeight`, 사이 `skeletonGap`).
- 스피너(`CircularProgressIndicator`·`CupertinoActivityIndicator` 같은 도는 표시)는 쓰지 않는다(2026-12-15 결정). 기존 화면에 남은 것은 옮기는 중이고, 새로 쓰거나 고치는 화면에서 뺀다. 설정·알림 설정·게스트 전환에서는 뺐다.
- 버튼을 눌러 처리 중일 때: 버튼은 글자·색 그대로 두고 누름만 막는다(위 "버튼 상태"). 예: 기록 공유 시트 "이미지 공유하기".
- 몇 초 걸리는 작업(사진 분석, 영양성분표 스캔): 가짜 진행 막대 대신 단계 문구를 바꿔 보인다. 사진은 덮지 않고 그 아래에 흔들리는 카메라 불꽃이와 단계 문구를 둔다(`ScanAnalyzingFlame`, 7절).
- 1초 안에 끝나는 기다림에는 아무것도 띄우지 않는다. 스피너가 잠깐 깜빡이면 오히려 느려 보인다.
- 앱을 켤 때: 런치 화면(iOS `LaunchScreen.storyboard`, Android `values/colors.xml` `app_background`)은 `bgApp`과 같은 색이고, iOS는 그 한가운데에 불꽃이 그림(`LaunchFlame`, 204×180, 소품 없이 웃는 `growing` 모양) 하나만 둔다. 그림의 세로 가운데 맞춤은 `constant="-19.2"`(`-AppLoadingScreen.mascotLift`)로 올려 몸통이 화면 한가운데 오게 한다. 글자·로고는 두지 않는다. 이어지는 게이트는 `AppLoadingScreen`(7절)이고 같은 자리에 같은 불꽃이를 처음부터 그리므로, 런치 화면에서 넘어올 때 불꽃이가 깜빡이거나 움직이지 않는다. 그래서 짧게 끝나면 불꽃이 한 장 뒤에 바로 홈이 나온다. 불꽃이를 보여 주려고 일부러 기다리지 않는다. 불꽃이 모양이나 크기를 바꾸면 `flutter test tool/launch_flame/render.dart`로 그림을 다시 만들고 스토리보드의 그림 크기와 세로 가운데 맞춤 값(도구가 찍어 준다)도 맞춘다. 맞춤 값이 어긋나면 `flutter test`가 실패한다. iOS는 런치 화면을 저장해 두므로 그림을 바꾼 뒤에도 옛 그림이 한동안 보일 수 있다(앱을 지우고 다시 깔면 바뀐다). Android 런치 화면은 바탕색만 있고, 불꽃이는 Flutter 첫 화면부터 보인다. 첫 화면 앞의 네트워크 대기는 줄이되, 그 기다림이 지키던 순서는 남긴다: 강제 업데이트는 서버 값을 최대 1.5초(`ForceUpdateGate.startWait`) 기다려 Firestore보다 먼저 막고, 넘으면 받아 둔 값으로 들여보낸 뒤 서버 값이 오는 대로 다시 판단한다(쓰는 중에 막히면 연 화면을 닫는다). 알림 재등록은 기다리지 않되 토큰을 쓰기 직전 같은 계정·리마인더 켜짐을 다시 확인한다. 내 정보 읽기는 한꺼번에 보내고, 먼저 보낸 읽기가 App Check 준비 전에 실패하면 한 번 더 읽는다(`FirestoreService.init`).

### 그래프(만들 때)

- 최고·최저·목표선 값은 그래프 위에 글자로 띄운다.
- 막대·점을 누르면 그날 내역을 보인다. 마우스를 올려야(hover) 보이는 정보를 두지 않는다. 폰에는 hover가 없다.
- 탄단지 색은 5절을 따른다.

### 움직임

- 기록 직후 연출: 이 기기에서 기록·수정·삭제한 직후(기록 경로가 `RecordRevealController.arm()`만 부른다), 홈이 보이는 순간부터 돈다. 처음 그림, 날짜 바꾸기, 앱 시작, 백그라운드에서 돌아오기, 다른 기기 동기화, 목표 수정은 움직이지 않고 바로 최종 값이다. 홈이 안 보일 때 기록하면 이전 값을 붙들었다가 홈에 돌아온 순간 시작하고, 도중에 홈을 떠나면 끝 값으로 두고 다시 재생하지 않는다.
- 큰 숫자가 늘거나 기록이 0건에서 생기면 전체 연출(지연 300 → 숫자·탄단지 막대 → 불꽃이 → 말풍선 → 주간 칸), 줄면 조용한 연출(지연 없이 400에 한꺼번에, 팝·햅틱·알림 없음)이다. 시간표는 `AppMotion`이 정한다.
- 웰컴 등장 연출: 웰컴 화면이 처음 그려질 때 한 번 돈다(1.4초, `AppMotion.welcome*`). 첫 프레임은 앞 화면인 앱 시작 로딩 화면과 픽셀까지 같다(불꽃이 하나만, `AppLoadingScreen.mascotRectFor` 자리). 그 불꽃이가 같은 '자라는 중' 모양·얼굴 그대로 작아지며 불꽃이 식당의 식탁 뒤 주인공 자리로 가고(`travel` 곡선), 그동안 식탁·음식이 나타나고 손님 넷이 셰프·덤벨·도둑·경찰 차례로 튀어나온다. 주인공이 다 오면 숟가락이 손 가운데에서 커지며 쏙 들어오고, 받는 순간 주인공이 한 번 살짝 눌렸다 돌아온다. 얼굴은 끝까지 바뀌지 않는다. 불티와 글자·버튼(아래에서 8 떠오름)이 마지막에 나타난다. 버튼은 연출 중에도 눌린다.
- 위치·크기·회전·불투명도·평면 색 보간만 쓴다. 그라데이션·그림자·블러·빛 번짐은 움직임에도 쓰지 않는다. 달성 축하는 불꽃이에서 튀는 불티(평면 점, 불꽃이 색 두 가지)까지만 쓰고 화면 전체 색종이·폭죽은 쓰지 않는다.
- 끝나지 않는 애니메이션(반복·숨쉬기·깜빡임)을 두지 않는다. 예외는 사진 인식 분석 중 불꽃이 흔들기 하나다(2026-12-16 사용자 결정). 기다리는 동안만 돌고 인식이 끝나 위젯이 빠지면 멈추며, 동작 줄이기에서는 돌지 않는다. 기다림은 `Timer`가 아니라 컨트롤러 시간표의 앞 구간으로 둔다. 레이아웃을 밀지 않는다(불티처럼 넘쳐 그리는 것도 상자 크기는 그대로).
- 그림 안에서 사라지고 나타나는 부분(얼굴·소품·불티)의 불투명도는 `lib/widgets/flame_mascot.dart` 안의 레이어 도우미로만 다룬다. 화면 코드의 `.withValues(alpha:)` 금지(5절)는 그대로다.
- 동작 줄이기(`MediaQuery.disableAnimationsOf`)가 켜져 있으면 컨트롤러를 돌리지 않고 최종 값을 바로 보인다. 햅틱 한 번과 읽기 도구 알림은 그대로 둔다.
- 햅틱은 연출 한 번에 한 번, 세기만 다르다: 상태 변화 없는 기록은 숫자가 멈출 때 `selectionClick`, 상태가 올라가면(달성 제외) 몸이 다 커질 때 `lightImpact`, 달성이 되면 깃발이 꽂힐 때 `successNotification`(주간 칸 팝·불티와 같은 순간). 넘음이 되거나 값이 줄 때는 없다.
- 움직이는 숫자의 읽기 라벨은 끝 값으로 고정하고, 전체 연출이 끝나면 한 번 알린다("오늘 먹은 칼로리 1240, 목표 2000 킬로칼로리. " + 그때의 말풍선 문구). 한 줄·두 줄 판정은 이전 값과 새 값 중 넓은 쪽으로 고정해 도중에 줄이 바뀌지 않게 한다. 글자 크기는 움직이지 않는다.
- 기록 직후 띄우는 창(알림 권한 묻기 `maybeShowReminderPrompt`)은 `RecordRevealController.whenSettled()`를 기다린 뒤 띄운다. 연출이 없거나 홈이 안 보이면 바로 풀린다.
- 불꽃이 안내(`HomeGuideOverlay`, 7절): 덮개가 `AppMotion.guide`(220) 동안 옅어지며 깔리고, 단계가 바뀌면 같은 시간에 구멍이 다음 자리로 옮겨 가며(위치·크기·모서리 보간) 말풍선이 바뀐다. 동작 줄이기에서는 바로 최종 값이다. 누를 때마다(단계 넘기기·마지막 끝내기) `lightImpact` 햅틱을 한 번 낸다. 세 단계를 끝까지 보면 세 번이고, 뒤로 가기로 끝낼 때는 없다. 동작 줄이기에서도 햅틱은 그대로다.
- 기록 메뉴 펼침(`RecordMenu`, 7절)은 누름에 바로 답하는 짧은 움직임이다. `AppMotion.recordMenu`(220) 동안 덮개가 옅어지며 깔리고, 선택지가 버튼에 가까운 것부터 차례로(`recordMenuStagger`) `recordMenuRise`(12)만큼 올라오며 나타나고, + 가 × 로 돈다. 접을 때는 거꾸로다. 컨트롤러 하나로 돌리고, 불투명도·위치·회전만 쓴다(블러 없음). 동작 줄이기에서는 바로 최종 값이다. 햅틱은 없다.
- 기록 버튼 숨김(`AppTabBar.showRecordButton`, 7절): 설정 탭으로 가면 기록 버튼이 `AppMotion.recordMenu`(220) 동안 `recordButtonHiddenScale`(0.8)까지 줄며 옅어져 사라지고, 다른 탭으로 가면 거꾸로 커지며 나타난다. 곡선은 `settle`이다. 불투명도·크기만 쓰고 자리는 움직이지 않는다. 사라지는 도중에도 누름·읽기 도구에서는 바로 빠진다. 동작 줄이기에서는 바로 최종 값이다. 햅틱은 없다.
- 하단 메뉴바 선택 알약(`AppTabBar`, 7절): iOS 26 탭바의 움직임을 유리 질감 없이 옮긴 것이다(2026-12-16). 알약은 칸에 붙어 있지 않고 스프링(`AppMotion.tabIndicatorSpring`, SwiftUI `spring(duration: 0.4, bounce: 0.25)`과 같다)으로 칸 사이를 옮겨 가며, 끝에서 칸 폭의 3%쯤 넘쳤다 돌아온다. 빠를수록 가로로 늘고(`tabStretch`) 세로로 얇아지며(`tabSquash`) 바 테두리 1px 안쪽까지 부푼다. 이 정도는 시간표가 아니라 그때의 빠르기(`tabStretchSpeed`)에서 나오므로 출발과 멈춤에서는 칸 크기다. 바 밖으로는 나가지 않고 끝 칸에서 넘치면 바 끝에 눌린다. 칸의 아이콘·글자 색은 알약이 걸친 만큼 `textSecondary`에서 `brandPrimary`로 옮겨 가고, 절반을 넘으면 굵어진다. 칸을 누르면 손가락이 닿는 순간 알약이 그 칸으로 출발하고, 탭(화면)은 손을 뗄 때 바뀐다. 닿음은 날것의 포인터(`Listener`)로 본다: 끌기·길게 누르기와 경쟁하는 탭 인식은 눌림을 100ms 늦게 알리고 탭은 뗄 때 정해져, 그것을 기다리면 알약이 한 박자 늦게 따라온다. 아무 칸도 고르지 않고 끝난 누름(OS가 터치를 가져감)이면 지금 칸으로 돌아온다. 위로 밀었다 떼는 것은 끌기로 남아 손가락 밑 칸을 고른다. 셸이 탭을 바꿀 때(뒤로 가기·홈 화면 위젯·안내 다시 보기)도 같이 옮겨 간다. 바 위를 길게 누르거나 옆으로 끌면 알약이 `tabLift`(180) 동안 부풀어 손가락을 따라오고, 밑 칸의 아이콘·글자가 `tabMagnify`(1.12)배 커진다. 알약 부풂과 바 전체가 커진 것(위 "누름 반응")은 손을 뗄 때까지 그대로다. 놓으면 가장 가까운 칸으로 가고, 그 칸이 지금 탭이 아닐 때만 탭을 바꾼다(지금 탭에 놓으면 맨 위로 올라가지 않는다). 셸이 탭을 바꾸지 않으면 알약은 지금 칸으로 돌아온다. 끌기·길게 누르기는 읽기 도구에 내놓지 않는다(칸마다 버튼으로 읽힌다). 위치·크기·평면 색 보간만 쓰고 블러·굴절·그림자는 없다. 동작 줄이기에서는 알약이 바로 새 칸에 있고, 끌면 손가락을 바로 따라오되 늘어나거나 부풀지 않는다. 햅틱은 없다.
- 고정 메뉴(`showAnchoredMenu`, 7절: 식사 메뉴, 마이 식단 추가 메뉴·카드 메뉴): 덮개가 `AppMotion.mealMenu`(180) 동안 옅어지며 깔리고, 알약 묶음이 맞춘 쪽 위 모서리(가운데 맞춤은 위 가운데)에서 `mealMenuFromScale`(0.95)부터 커지며 나타난다. 누른 것은 처음부터 그 자리에 있다. 동작 줄이기에서는 바로 최종 값이다. 햅틱은 길게 눌러 뜰 때(식사 카드, 마이 식단 카드)만 뜨는 순간(위 "누름 반응") 한 번이고, 버튼을 눌러 열 때(마이 식단 '추가'·'⋯')는 햅틱이 없다.
- 식사 순서 바꾸기: 끄는 카드는 `dragLiftScale`(1.03)로 떠오르고 남색 테두리를 두른다. 끄는 카드가 다른 자리로 옮겨 갈 때마다(다른 카드가 비켜 갈 때마다) `selectionClick` 햅틱을 한 번 낸다(`ReorderSlotHaptics`, 제자리로 돌아올 때도 한 번). 같은 자리 안에서 움직일 때와 놓을 때는 없다.

### 권한·메뉴

- 권한은 그 기능을 처음 쓰는 순간에 묻는다. 카메라는 사진 버튼을 누를 때 묻는다. 앱 시작·온보딩에서 미리 묻지 않는다.
- 알림 권한은 `NotificationPermission`(`lib/notification_permission.dart`)으로만 확인·요청한다. 하루 기록 리마인더(FCM)와 습관 알림(로컬)이 같은 권한을 쓴다. OS 권한 창(`request`)은 사용자가 알림을 받겠다고 고른 직후에만 띄우고, 사용자가 아무것도 고르지 않은 경로(앱 시작 재등록, 로그인 처리, 앱으로 돌아옴)는 `check`만 해서 이미 허용된 기기만 맞춘다. 띄울지는 계정에 저장된 값이 아니라 이 기기의 권한 상태로 정한다(권한은 기기에 붙는다).

  | 순간 | 아직 안 물음 | 허용됨 | 거부됨 |
  | --- | --- | --- | --- |
  | 기록 직후, 안내를 본 적 없는 계정 | 안내 창 → "알림 받기" → OS 창 | 안내 창 → "알림 받기"면 바로 켬 | 안내 창 → "알림 받기"면 "설정 열기" 확인 창 |
  | 기록 직후, 첫 안내에서 "나중에"를 고르고 7일 지남(계정당 한 번) | 같음 | 같음 | 띄우지 않음 |
  | 기록 직후, 리마인더를 켠 계정인데 이 기기는 안 물음(재설치·새 기기, 기기당 한 번) | "이 기기에서도" 안내 창 → OS 창 | 띄우지 않음 | 띄우지 않음 |
  | 알림 설정의 리마인더·습관 알림을 켤 때 | 안내 없이 OS 창 | 바로 켬 | "설정 열기" 확인 창 |
  | 앱 시작 | 띄우지 않음 | 토큰·습관 알림 예약을 맞춤 | 띄우지 않음 |
  | 로그인 처리, 앱으로 돌아옴(기기 설정·OS 창에서) | 띄우지 않음 | 토큰만 등록(습관 알림 예약은 습관 알림 화면이 맞춘다) | 띄우지 않음 |

  거부된 기기에도 처음 묻기는 계정당 한 번 띄운다. 예전 버전이 앱 시작 때 맥락 없이 OS 창을 띄워, 그때 거부한 사람은 이 기능을 모르기 때문이다. 그 뒤(7일 뒤 다시 묻기, 이 기기에서도)로는 거부된 기기에 기록 직후 아무것도 띄우지 않는다. 거부 상태는 알림 설정 화면 맨 위 "기기 알림이 꺼져있어요 · 설정 열기" 줄이 알린다. "설정 열기" 확인 창(`showNotificationSettingsGuide`)은 기기 설정에서 허용하고 돌아오면 그대로 켜서, 사용자가 같은 스위치를 다시 누르지 않게 한다. 돌아옴은 앱이 실제로 뒤로 갔다가 앞으로 온 것(`AppReturnWatcher`: hide 뒤 resume)으로 판단한다. 기록 직후 판단은 `reminderPromptKindFor`(`lib/reminder_permission_screen.dart`)가 한다.
- 하단 메뉴바는 4칸(홈·기록·마이 식단·설정)이고 스크롤해도 내용 위에 떠 있다(7절 `AppTabBar`). 칸을 늘리지 않는다(360폭에서 칸 폭 80). 기록 추가는 칸이 아니라 바 위 기록 버튼(+)이고 설정 탭에서는 숨긴다(설정에서는 기록할 일이 없고, 버튼이 마지막 줄을 가린다). 기록 메뉴가 펼쳐진 채 설정 탭으로 가면 메뉴도 접는다. 누르면 기록 메뉴(7절 `RecordMenu`)가 펼쳐지고, 고른 것은 탭을 바꾸지 않고 지금 화면 위에 열리며, 기록은 홈이 보고 있는 날짜에 들어간다. 음식 촬영은 촬영·앨범을 고르는 시트를 건너뛰고 바로 카메라를 열어 음식 분석으로 간다. 앨범에서 선택은 영양성분표 / 음식 사진을 고르는 시트를 띄우고, 고른 종류로 바로 앨범을 연다. 영양성분표 촬영은 바로 카메라를 열어 영양성분표 분석 → 음식 상세(먹은 양)를 거친 뒤 식사를 고르는 시트(`showMealPickerSheet`)에서 고른 식사에 기록한다(앨범에서 고른 성분표도 같다). 셋 다 무료 횟수를 다 썼으면 카메라·앨범 대신 안내 시트가 뜬다. 검색은 식사를 고르는 시트(`showMealPickerSheet`)를 거친다. 탭 화면은 스크롤 아래 여백에 `MediaQuery.paddingOf(context).bottom`(셸 안에서는 메뉴바 + 기록 버튼 높이, 설정 탭은 메뉴바 높이만)을 더해, 끝까지 내리면 마지막 줄이 기록 버튼 위(설정 탭은 바 위)로 올라오게 한다. `ListView`에 `padding`을 주지 않으면 저절로 더해지고, `padding`을 직접 주는 목록(홈·캘린더·마이 식단)은 아래 값에 더한다. 화면 아래에 붙여 두는 것(빈 상태 안내의 가운데 맞춤 등)도 같은 값만큼 올린다. 홈 날짜 줄(이전/날짜/다음)은 스크롤 밖에 고정한다. 숨기면 보고 있는 날짜를 잃는다. 위 여백은 상태 표시줄 아래 `AppSpacing.xxs`로 얇게 두고, 내용이 그 밑으로 들어갈 때만 1px `AppColors.divider` 선을 보인다. 주간 줄은 높이(약 84)가 커서 작은 폰에서 내용 자리를 너무 먹으므로 내용과 함께 스크롤한다. 다른 탭은 고정 바 없이 제목(`AppPageTitle`, 7절)이 본문과 함께 올라간다. 탭 이름은 메뉴바가 늘 보여 주므로 제목이 가려져도 잃는 것이 없고, 조금 올릴 때마다 제목을 다시 꺼내는 방식(퀵 리턴)은 쓰지 않는다. 대신 지금 탭의 메뉴바 칸을 다시 누르면 맨 위로 올라간다(홈은 오늘로도 간다). 셸이 탭마다 `PrimaryScrollController`를 내려 주므로, 탭 화면의 세로 목록은 `controller`를 지정하지 않는다(지정하면 다시 눌러도 올라가지 않는다). 한 탭에 controller 없는 세로 목록을 둘 두지 않는다.
