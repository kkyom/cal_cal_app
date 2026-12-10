# 디자인 규칙 (UI 코드 작성용)

대상: `lib/` 아래 위젯·화면 코드를 만들거나 고치는 에이전트. 토큰 정의는 `lib/theme/`가 기준이다. 이 문서와 코드가 다르면 코드를 따르고 이 문서를 고친다.

## 0. 핵심 규칙

화면 코드(`lib/theme/` 밖)에서 아래를 지킨다.

1. 색은 `AppColors.*`만 쓴다. `Color(0x..)`, `Color.fromARGB/fromRGBO`, `Colors.*`(`Colors.transparent` 제외), 파일별 `const Color _x` 상수를 쓰지 않는다. — 같은 의미가 화면마다 다른 색이 되는 것을 막는다.
2. 글자 크기는 `AppTextStyles.*` 또는 `AppFontSize.*`만 쓴다. `fontSize:`에 숫자를 쓰지 않는다. 13 미만은 없다. — 모바일 가독성 하한.
3. 굵기는 `AppFontWeight.*`(`regular`/`semibold`/`bold`/`heavy`)만 쓴다. `FontWeight.w500` 등을 직접 쓰지 않는다.
4. 탭 영역을 줄이지 않는다. `VisualDensity.compact`, `MaterialTapTargetSize.shrinkWrap`, `BoxConstraints()`(빈 생성자), 탭 위젯의 `minWidth`/`minHeight` < `AppSizes.minTouchCompact`(44) 금지. — 기본 탭 영역 48을 유지한다.
5. 플랫. `LinearGradient`/`RadialGradient`/`SweepGradient`, `BoxShadow`, `BackdropFilter`, `ImageFilter.blur`, `elevation:` 1 이상, `ElevatedButton`을 쓰지 않는다. 겹치는 면은 배경 토큰의 명도 차이(`bgApp` 위 `bgSurface`)로 구분한다. — 사용자 취향.
6. 브랜드 색은 `AppColors.brandPrimary`로 쓴다. `Theme.of(context).colorScheme.primary`는 시드 파생 색이라 브랜드 네이비와 다르다.
7. 탄단지는 `AppColors.macroCarb` / `macroProtein` / `macroFat`만 쓴다. 어느 화면이든 같다. — [SCREEN_SPEC 3장](SCREEN_SPEC.md#3-공통-규칙) "모든 진행 바에 같은 색".
8. 필요한 토큰이 없으면 화면에 값을 쓰지 않고 `lib/theme/`에 토큰을 추가한다(6절).

## 1. import

```dart
import 'theme/theme.dart';                    // lib/ 바로 아래 파일
import 'package:cal_cal_app/theme/theme.dart'; // 하위 폴더, test/
```

## 2. 필요 → 쓸 것

| 필요 | 쓸 것 |
| --- | --- |
| 화면 배경 | 지정하지 않는다(`scaffoldBackgroundColor` = `AppColors.bgApp`) |
| 카드·시트·대화창 면 | `AppColors.bgSurface` (`Card` 대신 `Container` + `BoxDecoration`) |
| 목록 행·보조 카드 면 | `AppColors.bgSubtle` |
| 입력창 바탕 | `AppColors.bgField` |
| 선택된 항목 바탕 | `AppColors.bgSelected` |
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
| 그 밖의 채운 버튼 | `FilledButton`(스타일 지정 없음) |
| 보조 버튼 | `OutlinedButton` 또는 `TextButton`(스타일 지정 없음) |
| 연한 네이비 알약 버튼 | `TextButton(style: AppButtonStyles.pillTonal, ...)` |
| 밝은 면 위 삭제 버튼·삭제 아이콘 | `TextButton.styleFrom(foregroundColor: AppColors.textDanger)` / `Icon(..., color: AppColors.textDanger)` |
| 흰 글자를 얹는 삭제 면 | `AppColors.statusOver` |
| 확인 창 취소 버튼 | `TextButton.styleFrom(foregroundColor: AppColors.textNeutralAction80)` |
| 옅은 브랜드 면(알약·선택·아이콘 바탕) | `AppColors.brandPrimaryTint` |
| 흐린 브랜드 테두리·아이콘 | `AppColors.brandPrimary45` |
| 비활성 주요 버튼 바탕 | `AppColors.brandPrimary40` |
| 처리 중 화면 덮개 | `AppColors.scrimLight` |
| 달력 일요일 / 토요일 글자 | `AppColors.calendarSunday` / `AppColors.calendarSaturday` |
| 카카오 / Google 로그인 버튼 | `AppColors.kakaoYellow` / `AppColors.googleBlue` (그 버튼에만) |
| 테두리 / 옅은 구분선 | `AppColors.borderDefault` / `AppColors.borderSubtle` |
| 간격 | `AppSpacing.xxs`(4) `xs`(8) `sm`(12) `md`(16) `lg`(20) `xl`(24) `xxl`(32), 화면 좌우 `AppSpacing.screenHorizontal` |
| 모서리 | `AppRadius.xs`(막대) `sm`(썸네일·태그) `md`(입력창·칩·대화창 버튼) `lg`(카드·목록 행·주요 버튼) `xl`(큰 카드·대화창·시트) `pill` |
| 아이콘 크기 | `AppSizes.iconSm` / `iconMd` / `iconLg` |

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
Container(decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(blurRadius: 8, color: Colors.black12)]));
// ✓
Container(decoration: BoxDecoration(color: AppColors.bgSurface, borderRadius: BorderRadius.circular(AppRadius.lg)));
```

## 4. 크기

| 토큰 | 값 | 용도 |
| --- | --- | --- |
| `AppFontSize.caption` | 13 | 배지·단위·범례 전용 |
| `AppFontSize.small` | 14 | 보조 설명, 부제 |
| `AppFontSize.body` | 16 | 본문, 목록 제목, 버튼 글자 |
| `AppFontSize.title` | 18 | AppBar 제목, 섹션 제목 |
| `AppFontSize.headline` | 20 | 카드 제목, 강조 수치 보조 |
| `AppFontSize.display` | 24 | 큰 제목, 대화창 제목 |
| `AppFontSize.hero` | 32 | 대표 수치(오늘 섭취 kcal 등) |

- 탭 영역 최소 `AppSizes.minTouch`(48). 공간이 없을 때만 `AppSizes.minTouchCompact`(44)까지. `GestureDetector`/`InkWell`의 자식이 작으면 `ConstrainedBox`로 48을 채운다.
- 화면 하단 주요 버튼 높이 `AppSizes.primaryButtonHeight`(52) 이상. `AppButtonStyles.primaryCta`가 지킨다.
- 알려진 예외(본뜨지 않는다): `lib/calorie_dashboard.dart` 헤더의 설정·알림 버튼 36×36, 캘린더 알약 탭 영역 32, 날짜 묶음 `FittedBox`. 하단 메뉴바 단계에서 헤더를 다시 짤 때까지 둔다.

## 5. 색의 의미

색은 아래 의미로만 쓴다. 다른 뜻에 빌려 쓰지 않는다.

| 토큰 | 의미 |
| --- | --- |
| `brandPrimary`, `brandPrimaryTint` | 주요 버튼, 강조, 대시보드 카드. 강조색은 이것 하나 |
| `macroCarb` / `macroProtein` / `macroFat` | 탄수화물 / 단백질 / 지방. 다른 용도 금지. 값을 코드나 문서에 적지 않는다(변경 검토 중) |
| `textDanger` | 밝은 면(흰색·회색 바탕) 위 글자·아이콘: 오류 문구, 삭제 등 파괴적 동작 |
| `statusOver` | 목표 초과·삭제를 나타내는 면: 진행 막대, 어두운 면 위 수치, 흰 글자를 얹는 삭제 바탕. 밝은 면 위 글자·아이콘에 쓰지 않는다(흰 바탕 대비 약 3:1) |
| `statusRemain` | 남은 칼로리 |
| `achievementGood` / `achievementWarn` / `achievementBad` | 캘린더 달성 점과 범례만 |
| `accentStar` | 즐겨찾기 별만 |
| `calendarSunday` / `calendarSaturday` | 달력 요일 글자만 |
| `kakaoYellow` / `googleBlue` | 해당 로그인 버튼만 |

- `goalBarCarb` / `goalBarProtein` / `goalBarFat`은 새 코드에서 쓰지 않는다(규칙 7). 온보딩 등 기존 사용처는 탄단지 색 확정 뒤 정리 대상이다. `accentBlue`를 단백질 대신, `macroProtein`을 일반 파랑 대신 쓰지 않는다.
- 새 코드는 `app_colors.dart`에서 "Figma 변수 없음"이 붙은 토큰보다 Figma 변수 토큰을 먼저 고른다. "Figma 변수 없음" 토큰은 기존 화면 값을 옮기려고 둔 것이다.
- 반투명: 화면 코드에서 `.withValues(alpha: ...)`를 쓰지 않고, 새 반투명 변형 토큰도 만들지 않는다. 2절 표의 단계(`brandPrimaryTint` / `brandPrimary45` / `brandPrimary40`, `scrimLight`, 어두운 면 위 `textOnDarkMuted`) 중 가장 가까운 것을 쓴다. 나머지 알파 토큰(`brandPrimary85` / `80` / `25` / `12` / `8` 등)은 기존 화면 값을 옮긴 것이고 리디자인 때 줄일 대상이다.

## 6. 테마가 처리하는 것

`AppTheme.light()`가 지정한다. 화면 코드에서 다시 지정하지 않는다.

- `AppBar`: 배경 `bgApp`, 글자색, `elevation: 0`, 스크롤 시 그림자·틴트 없음(`scrolledUnderElevation: 0`), 제목 스타일
- `FilledButton`: 배경 `brandPrimary`, 글자 `textOnDark`, 최소 높이 48, 글자 `AppTextStyles.button`
- `OutlinedButton`/`ElevatedButton`: 최소 높이 48, 글자 `AppTextStyles.button`. `ElevatedButton`·`Card`: `elevation` 0. `TextButton`: 글자 스타일
- 입력창 `errorMaxLines: 3`, 대화창·SnackBar 본문 글자, 바텀시트 배경 `bgSurface`와 윗모서리 `AppRadius.xl`

테마가 처리하지 않는 것: 하단 주요 버튼의 높이 52·모서리(→ `primaryCta`), 삭제 버튼 색(→ `textDanger`), 화면 안 글자 색.

**토큰이 없을 때**: ① `lib/theme/`의 알맞은 파일(`app_colors.dart`, `app_typography.dart`, `app_dimens.dart`)에 의미 이름으로 `static const`를 추가하고 한 줄 주석(용도, Figma 변수 이름 또는 "Figma 변수 없음")을 단다. ② 화면에서 그 토큰을 쓴다. ③ 기존 토큰 값을 바꾸지 않는다(전 화면이 바뀐다). 반투명 변형은 예외로 새로 만들지 않는다(5절).

## 7. 공용 컴포넌트 (예정)

토스트·확인 창·입력창은 각각 공용 컴포넌트 하나만 쓴다. **아직 없다.** 만들어질 때까지:

| 종류 | 지금 쓸 것 | 정리 대상 |
| --- | --- | --- |
| 토스트 | `showCenterToast(context, message)` (`lib/center_toast.dart`) | 새 `SnackBar`를 추가하지 않는다. 기존 `SnackBar`는 정리 대상 |
| 확인 창 | `showDialog` + `AlertDialog`, 모양·색 지정 없음. 버튼은 `TextButton` 두 개: 왼쪽 "취소", 오른쪽 동작 이름 | 화면별 `AlertDialog` 스타일 |
| 입력창 | `TextField` + `InputDecoration`(바탕 `bgField`, 모서리 `AppRadius.md`, 테두리 `borderDefault`) | 화면별 입력창 장식 |

## 8. 문구

- 확인 창 버튼은 동작 이름("삭제"/"취소", "나가기"/"취소"). "예"/"아니오"를 쓰지 않는다. 정리 대상: `lib/calorie_dashboard.dart`, `lib/goal_edit_screen.dart`의 '예'/'아니오'.
- 오류 문구, 확인 창을 거치는 작업, 이탈 확인 문구는 [SCREEN_SPEC 3장](SCREEN_SPEC.md#3-공통-규칙)을 따른다.

## 9. 점검 명령

zsh에서 glob은 반드시 따옴표로 감싼다(`--include='*.dart'`). 안 감싸면 `no matches found`로 0처럼 보인다.

```sh
P='Color\(0x|Color\.from(ARGB|RGBO)|(^|[^A-Za-z])Colors\.[a-z]|fontSize: *[0-9]|(^|[^A-Za-z])FontWeight\.|VisualDensity\.compact|MaterialTapTargetSize\.shrinkWrap|BoxConstraints\(\)|Gradient\(|BoxShadow|BackdropFilter|ImageFilter\.blur|elevation: *[1-9]|ElevatedButton|(const|final) Color _|static const Color |withValues\(alpha'

# 1) 이 브랜치에서 바꾼 줄(lib/theme/ 제외). 기대: 출력 없음
git diff -U0 "$(git merge-base main HEAD)" -- lib ':!lib/theme' | grep -E '^\+[^+]' | grep -E "$P" | grep -v 'Colors\.transparent'
# 2) 새로 만든(추적 안 되는) 파일. lib/theme/ 파일은 넣지 않는다(토큰 정의라 당연히 걸린다). 기대: 출력 없음
grep -nE "$P" <새 파일들> | grep -v 'Colors\.transparent'
# 3) 탭 영역 하한. 기대: 바꾼 파일에서 탭 위젯 히트 없음(레이아웃용 상자는 허용)
grep -nE 'min(Width|Height): *([0-9]|[1-3][0-9]|4[0-3])(\.[0-9]+)?[,)]' <바꾼 파일들>
# 4) 기대: No issues found. 인자 없는 `flutter analyze`는 build/ 산출물까지 잡으므로 쓰지 않는다
flutter analyze lib test
# 5) 기대: 모두 통과
flutter test
```

`lib/` 전체 대상 grep은 0이 아니다(기존 화면 이전 중). 기준은 1)·2)의 "바꾼 코드에서 0"이다.

## 10. UI 변경 전 확인 목록

- [ ] `theme/theme.dart`를 import하고 색·글자·간격을 2절 표에서 골랐다
- [ ] 색 리터럴·`Colors.*`·`fontSize` 숫자·`FontWeight.*`·사설 색 상수가 없다(0절 1~3)
- [ ] 탭 영역 48(최소 44), 하단 주요 버튼 `primaryCta`(0절 4, 4절)
- [ ] 그림자·그라데이션·블러·`ElevatedButton`이 없다(0절 5)
- [ ] 색을 5절의 의미대로 썼고 탄단지는 `macro*`다
- [ ] 테마가 처리하는 속성을 다시 지정하지 않았다(6절)
- [ ] 확인 창 버튼이 동작 이름이고 토스트는 `showCenterToast`다(7·8절)
- [ ] 9절 명령 1)~5)의 기대 결과를 확인했다
