import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_typography.dart';

/// 앱 [ThemeData]. `main.dart` 와 위젯 테스트가 같은 테마를 쓰도록 함수로 노출한다.
abstract final class AppTheme {
  /// 뒤로 아이콘 그림. 익명 함수가 아니라 정적 메서드로 두어야 한다: `light()`를
  /// 부를 때마다 새 함수 객체가 생기면 테마끼리 `==`가 깨져 `MaterialApp`이 리빌드
  /// 때마다 테마 전환 애니메이션을 돌린다(정적 메서드는 늘 같은 객체다).
  static Widget _backButtonIcon(BuildContext _) =>
      const Icon(LucideIcons.chevronLeft, size: AppSizes.iconNav);

  static ThemeData light() {
    // 색 구성은 예전과 같은 시드 파생 그대로 둔다. primary 를 brandPrimary 로 덮으면
    // 스위치·날짜 선택기·포커스 테두리처럼 기본 색에 기대던 위젯이 모두 달라진다.
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.brandPrimary);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final t = base.textTheme;

    // 기본 textTheme 을 새로 만들지 않고 크기와 굵기만 바꾼다(letterSpacing·height
    // 유지). 13 미만 슬롯을 13 으로 올려 기본 위젯(도움말·카운터·범례)도 하한을
    // 지키게 하고, 굵기는 모두 semibold 로 올린다. 굵기를 지정하지 않은
    // 글자(`TextStyle(fontSize:, color:)`), 길게 누르면 뜨는 이름표, 오픈소스
    // 라이선스 화면이 이 값을 쓴다.
    const semibold = TextStyle(fontWeight: AppFontWeight.semibold);
    final textTheme = t.copyWith(
      displayLarge: t.displayLarge?.merge(semibold),
      displayMedium: t.displayMedium?.merge(semibold),
      displaySmall: t.displaySmall?.merge(semibold),
      headlineLarge: t.headlineLarge?.merge(semibold),
      headlineMedium: t.headlineMedium?.merge(semibold),
      headlineSmall: t.headlineSmall?.merge(semibold),
      bodyLarge: t.bodyLarge?.merge(semibold),
      bodyMedium: t.bodyMedium?.merge(semibold),
      bodySmall: t.bodySmall?.copyWith(
        fontSize: AppFontSize.caption,
        fontWeight: AppFontWeight.semibold,
      ),
      labelLarge: t.labelLarge?.merge(semibold),
      labelMedium: t.labelMedium?.copyWith(
        fontSize: AppFontSize.caption,
        fontWeight: AppFontWeight.semibold,
      ),
      labelSmall: t.labelSmall?.copyWith(
        fontSize: AppFontSize.caption,
        fontWeight: AppFontWeight.semibold,
      ),
      titleLarge: t.titleLarge?.copyWith(
        fontSize: AppFontSize.headline,
        fontWeight: AppFontWeight.semibold,
      ),
      titleMedium: t.titleMedium?.merge(semibold),
      titleSmall: t.titleSmall?.merge(semibold),
    );

    const buttonText = AppTextStyles.button;
    const buttonMinSize = Size(64, AppSizes.minTouch);

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: AppColors.bgApp,
      // 플랫: 머티리얼 3 기본값으로 남는 그림자·표면 틴트를 테마에서 끈다.
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.bgApp,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: AppTextStyles.title.copyWith(
          color: AppColors.textPrimary,
        ),
        // 오른쪽 아이콘도 왼쪽 뒤로 아이콘처럼 화면 끝에서 16에 둔다. 뒤로 버튼은 56
        // 칸, 오른쪽 버튼은 48 칸 가운데에 그려서 그대로 두면 12라 바깥으로 나간다.
        actionsPadding: const EdgeInsets.only(right: AppSpacing.xxs),
      ),
      // 뒤로 아이콘은 앱 전체에서 Lucide 꺾쇠 하나다. `BackButtonIcon`이 이 빌더를
      // 읽으므로 `leading`을 지정하지 않은 AppBar의 기본 뒤로 버튼과 `AppBackButton`이
      // 같은 그림이 된다(`actionsIconTheme`는 오른쪽 `actions`용이라 상관없다).
      actionIconTheme: const ActionIconThemeData(
        backButtonIconBuilder: _backButtonIcon,
      ),
      // 맨 FilledButton 이 시드 파생 색이 아니라 채운 주 버튼과 같은 밤색
      // (flameNight)이 되게 한다. 색 구성 전체(primary)를 바꾸면 스위치·포커스
      // 테두리까지 번지므로 버튼 테마에서만 지정한다.
      //
      // 비활성("아직 못 누름")은 같은 버튼을 옅게: 밤색 40% 면 + 흰 글자.
      // 버튼 색은 상태별로 위젯 style → 테마 → 기본값 순으로 찾으므로, 비활성
      // 색을 정하지 않은 style(예: primaryCta)도 여기 값을 쓴다.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.flameNight,
          foregroundColor: AppColors.textOnDark,
          disabledBackgroundColor: AppColors.flameNight40,
          disabledForegroundColor: AppColors.textOnDark,
          minimumSize: buttonMinSize,
          textStyle: buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          minimumSize: buttonMinSize,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonMinSize,
          textStyle: buttonText,
        ),
      ),
      // 글자·아이콘 버튼은 보이는 크기를 기본(40)으로 두고, 탭 영역은
      // materialTapTargetSize.padded(기본값)가 48 로 넓힌다. 그래서 화면 코드에서
      // VisualDensity.compact·shrinkWrap 을 쓰면 탭 영역까지 줄어든다.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(textStyle: buttonText),
      ),
      cardTheme: const CardThemeData(elevation: 0),
      // 글자가 커져 오류 문구가 길어지면 말줄임 대신 줄바꿈한다.
      inputDecorationTheme: const InputDecorationThemeData(errorMaxLines: 3),
      dialogTheme: DialogThemeData(
        contentTextStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        contentTextStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onInverseSurface,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
    );
  }
}

/// 자주 쓰는 버튼 스타일 프리셋.
abstract final class AppButtonStyles {
  /// 화면 하단 주요 동작 버튼: 대시보드 카드와 같은 밤색([AppColors.flameNight]) 면,
  /// 흰 글자(대비 약 12:1), 높이 52, 폭 가득. 앱의 채운 주 버튼은 모두 이 색 하나다
  /// (2026-12-19 사용자 결정, Figma 38절). 예외는 구독 화면의 주황
  /// [primaryCtaFlame]과, 밤색 면 위에 올려 흰 면 + 밤색 글자로 두는 버튼(홈 카드
  /// "내 목표 계산하기")뿐이다. 꺼졌을 때(`onPressed: null`)는 테마의 밤색 40%
  /// ([AppColors.flameNight40]) 면 + 흰 글자다.
  /// `FilledButton(style: AppButtonStyles.primaryCta, ...)` 로 쓴다.
  static final ButtonStyle primaryCta = FilledButton.styleFrom(
    backgroundColor: AppColors.flameNight,
    foregroundColor: AppColors.textOnDark,
    minimumSize: const Size.fromHeight(AppSizes.primaryButtonHeight),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    textStyle: const TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: AppFontWeight.bold,
    ),
  );

  /// [primaryCta]의 처리 중 모양. 처리 중은 비활성이 아니다: 눌림은 막되
  /// (`onPressed: null`) 색과 글자는 그대로 둔다. 옅게 바꾸면 "방금 누른 게 안
  /// 먹혔나" 하고 다시 누르게 된다. 스피너는 두지 않는다(11절 "기다림 표시").
  /// `style: busy ? AppButtonStyles.primaryCtaBusy : AppButtonStyles.primaryCta`.
  static final ButtonStyle primaryCtaBusy = primaryCta.copyWith(
    backgroundColor: const WidgetStatePropertyAll(AppColors.flameNight),
    foregroundColor: const WidgetStatePropertyAll(AppColors.textOnDark),
  );

  /// [primaryCta]와 같고, 꺼졌을 때(`onPressed: null`)만 테마의 밤색 40% 대신
  /// 흰 면([AppColors.bgSurface]) + 1px [AppColors.borderDefault] 테두리 +
  /// [AppColors.textMuted] 글자다. 입력을 다 채워야 넘어가는 단계 버튼에서, 아직
  /// 못 누르는 버튼이 채운 버튼처럼 눈에 띄지 않게 덜 강조한다(2026-12-16 사용자
  /// 결정: 온보딩 신체 정보 "다음"). 다 채우면 [primaryCta]와 같은 밤색이 된다.
  static final ButtonStyle primaryCtaQuietDisabled = primaryCta.copyWith(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.bgSurface
          : AppColors.flameNight,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.textMuted
          : AppColors.textOnDark,
    ),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? const BorderSide(color: AppColors.borderDefault)
          : BorderSide.none,
    ),
  );

  /// 구독 화면(페이월) "구독하기": [primaryCta]와 모양은 같고 주황 면
  /// ([AppColors.paywallCta]) + 잉크 글자를 한 단계 크고 굵게 쓴다. 페이월은 시선을
  /// 끌어야 해서 밤색 대신 기록 버튼과 같은 주황 짝을 쓴다(2026-12-16 사용자 확정,
  /// Figma 32절 2차 안). 이 버튼에만 쓴다. 꺼졌을 때(가격을 불러오는 중·못 불러옴)는
  /// 테마의 밤색 40% 대신 옅은 주황([AppColors.paywallCtaDisabled])이다.
  static final ButtonStyle primaryCtaFlame = primaryCta.copyWith(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.paywallCtaDisabled
          : AppColors.paywallCta,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.onPaywallCtaDisabled
          : AppColors.onPaywallCta,
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: AppFontSize.title, fontWeight: AppFontWeight.heavy),
    ),
  );

  /// [primaryCtaFlame]의 처리 중 모양(결제 창·서버 확인을 기다리는 동안).
  /// [primaryCtaBusy]와 같은 까닭으로 면·글자 색을 그대로 둔다.
  static final ButtonStyle primaryCtaFlameBusy = primaryCtaFlame.copyWith(
    backgroundColor: const WidgetStatePropertyAll(AppColors.paywallCta),
    foregroundColor: const WidgetStatePropertyAll(AppColors.onPaywallCta),
  );

  /// 화면 하단 보조 동작 버튼: 옅은 네이비 면 + 네이비 글자, 높이 52, 폭 가득.
  /// [primaryCta] 바로 아래에 둔다. `TextButton(style: AppButtonStyles.secondaryCta, ...)`.
  static final ButtonStyle secondaryCta = TextButton.styleFrom(
    foregroundColor: AppColors.brandPrimary,
    backgroundColor: AppColors.brandPrimaryTint,
    minimumSize: const Size.fromHeight(AppSizes.primaryButtonHeight),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    textStyle: const TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: AppFontWeight.bold,
    ),
  );

  /// [secondaryCta]의 처리 중 모양. [primaryCtaBusy]와 같은 까닭으로 면·글자
  /// 색을 그대로 둔다(TextButton은 꺼지면 면이 사라진다).
  static final ButtonStyle secondaryCtaBusy = secondaryCta.copyWith(
    backgroundColor: const WidgetStatePropertyAll(AppColors.brandPrimaryTint),
    foregroundColor: const WidgetStatePropertyAll(AppColors.brandPrimary),
  );

  /// 켜지고 꺼지는 것이 바로 보여야 하는 [secondaryCta]. 꺼지면(`onPressed: null`)
  /// 회색 면에 흐린 글자, 켜지면 [secondaryCta]보다 짙은 남색 면에 진한 글자다.
  /// 꺼져도 면을 남기는 까닭: 글자만 남으면 버튼인 줄 모른다. 색은 서서히
  /// 바뀌지 않는다. 기본값(0.2초)이면 값을 고친 뒤 버튼이 한 박자 늦게 켜져
  /// 보인다(2026-12-29 사용자 의견). 마이 식단에서 연 음식 상세의 "이 양을 마이
  /// 식단에 저장"이 쓴다.
  static final ButtonStyle secondaryCtaContrast = secondaryCta.copyWith(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.bgNeutralButton
          : AppColors.brandPrimary25,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? AppColors.textMuted
          : AppColors.textStrong,
    ),
    animationDuration: Duration.zero,
  );

  /// 연한 네이비 알약 버튼(대시보드 캘린더·목표일). 보이는 높이 40, 탭 영역 48.
  static final ButtonStyle pillTonal = TextButton.styleFrom(
    foregroundColor: AppColors.brandPrimary,
    backgroundColor: AppColors.brandPrimaryTint,
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    minimumSize: const Size(48, 40),
    textStyle: const TextStyle(
      fontSize: AppFontSize.small,
      fontWeight: AppFontWeight.bold,
    ),
  );

  /// 제목 줄처럼 높이 48인 줄에 두는 작은 [pillTonal](마이 식단 '추가'). 보이는
  /// 높이 32, 탭 영역 48. 40이면 바로 아래 카드와 4밖에 안 떨어져 답답하다.
  static final ButtonStyle pillTonalSmall = pillTonal.copyWith(
    minimumSize: const WidgetStatePropertyAll(
      Size(AppSizes.minTouch, AppSizes.pillSmallHeight),
    ),
  );
}
