import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_typography.dart';

/// 앱 [ThemeData]. `main.dart` 와 위젯 테스트가 같은 테마를 쓰도록 함수로 노출한다.
abstract final class AppTheme {
  static ThemeData light() {
    // 색 구성은 예전과 같은 시드 파생 그대로 둔다. primary 를 brandPrimary 로 덮으면
    // 스위치·날짜 선택기·포커스 테두리처럼 기본 색에 기대던 위젯이 모두 달라진다.
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.brandPrimary);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final t = base.textTheme;

    // 기본 textTheme 을 새로 만들지 않고 크기만 바꾼다(letterSpacing·height 유지).
    // 13 미만 슬롯을 13 으로 올려 기본 위젯(도움말·카운터·범례)도 하한을 지키게 한다.
    final textTheme = t.copyWith(
      bodySmall: t.bodySmall?.copyWith(fontSize: AppFontSize.caption),
      labelMedium: t.labelMedium?.copyWith(fontSize: AppFontSize.caption),
      labelSmall: t.labelSmall?.copyWith(fontSize: AppFontSize.caption),
      titleLarge: t.titleLarge?.copyWith(fontSize: AppFontSize.headline),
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
      ),
      // 맨 FilledButton 이 시드 파생 색이 아니라 브랜드 네이비가 되게 한다.
      // 색 구성 전체(primary)를 바꾸면 스위치·포커스 테두리까지 번지므로
      // 버튼 테마에서만 지정한다.
      //
      // 비활성("아직 못 누름")은 같은 버튼을 옅게: 옅은 남색 면 + 흰 글자.
      // 버튼 색은 상태별로 위젯 style → 테마 → 기본값 순으로 찾으므로, 비활성
      // 색을 정하지 않은 style(예: primaryCta)도 여기 값을 쓴다.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandPrimary,
          foregroundColor: AppColors.textOnDark,
          disabledBackgroundColor: AppColors.brandPrimary40,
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
        contentTextStyle: t.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        contentTextStyle: t.bodyLarge?.copyWith(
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
  /// 화면 하단 주요 동작 버튼: 네이비 채움, 높이 52, 폭 가득.
  /// `FilledButton(style: AppButtonStyles.primaryCta, ...)` 로 쓴다.
  static final ButtonStyle primaryCta = FilledButton.styleFrom(
    backgroundColor: AppColors.brandPrimary,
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
  /// (`onPressed: null`) 색은 그대로 두고 버튼 안에 스피너를 둔다. 옅게 바꾸면
  /// "방금 누른 게 안 먹혔나" 하고 다시 누르게 된다.
  /// `style: busy ? AppButtonStyles.primaryCtaBusy : AppButtonStyles.primaryCta`.
  static final ButtonStyle primaryCtaBusy = primaryCta.copyWith(
    backgroundColor: const WidgetStatePropertyAll(AppColors.brandPrimary),
    foregroundColor: const WidgetStatePropertyAll(AppColors.textOnDark),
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
}
