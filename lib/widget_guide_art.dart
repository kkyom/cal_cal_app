import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_identity.dart';
import 'flame_status.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 위젯 안내 창([AppPagedDialog])의 장면(Figma 62절 762:133).
enum WidgetGuideScene {
  /// 1장: 홈 화면 위젯 네 가지와 이름.
  widgets,

  /// 2장, iOS 27 이상: 빈 곳을 길게 누르고 붓 버튼 메뉴에서 '위젯 추가'.
  brushMenu,

  /// 2장, iOS 18~26: 붓 대신 '편집', 체크 대신 '완료' 글자다. 메뉴는 같다.
  editMenu,

  /// 2장, iOS 17: '편집' 자리에 '+' 버튼이 있고 메뉴는 없다.
  plusButton,

  /// 3장: 위젯 고르는 화면에서 앱을 찾아 추가.
  gallery;

  String get label => switch (this) {
    widgets => '홈 화면 위젯 네 가지. 남은 칼로리 두 크기, 탄단지, 사진으로 기록',
    brushMenu => "홈 화면의 빈 곳을 길게 누르고, 왼쪽 위 붓 버튼 메뉴에서 '위젯 추가'를 고르는 그림",
    editMenu => "홈 화면의 빈 곳을 길게 누르고, 편집 메뉴에서 '위젯 추가'를 고르는 그림",
    plusButton => "홈 화면의 빈 곳을 길게 누르고, 왼쪽 위 '+' 버튼을 누르는 그림",
    gallery => "위젯 고르는 화면에서 '$appName'을 찾아 위젯을 추가하는 그림",
  };
}

/// 위젯 안내 그림 한 장. 찍어 둔 화면처럼 다룬다.
///
/// - [AppSizes.widgetGuideArtWidth]×[AppSizes.widgetGuideArtHeight]로 그린 뒤 놓이는
///   폭에 맞춰 통째로 키우거나 줄인다.
/// - 숫자는 예시 값이고, 글자는 기기 글자 크기·굵은 텍스트 설정을 따르지 않는다
///   (구독 화면 예시 그림 `PaywallExample`과 같다).
/// - 읽기 도구에는 [WidgetGuideScene.label] 하나만 읽힌다.
class WidgetGuideArt extends StatelessWidget {
  const WidgetGuideArt(this.scene, {super.key});

  final WidgetGuideScene scene;

  static const double aspectRatio =
      AppSizes.widgetGuideArtWidth / AppSizes.widgetGuideArtHeight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: scene.label,
      child: ExcludeSemantics(
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.noScaling, boldText: false),
          child: ColoredBox(
            color: AppColors.widgetGuideBackdrop,
            child: FittedBox(
              child: RepaintBoundary(
                child: SizedBox(
                  width: AppSizes.widgetGuideArtWidth,
                  height: AppSizes.widgetGuideArtHeight,
                  child: switch (scene) {
                    WidgetGuideScene.widgets => const _WidgetsScene(),
                    WidgetGuideScene.brushMenu ||
                    WidgetGuideScene.editMenu ||
                    WidgetGuideScene.plusButton => _HomeScene(scene),
                    WidgetGuideScene.gallery => const _GalleryScene(),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 그림 안 한 줄 글자. 자리가 모자라면 줄을 바꾸지 않고 줄인다.
class _Line extends StatelessWidget {
  const _Line(
    this.text, {
    required this.style,
    this.alignment = Alignment.centerLeft,
  });

  final String text;
  final TextStyle style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }
}

// ---------------------------------------------------------------------------
// 1장: 위젯 네 개
// ---------------------------------------------------------------------------

class _WidgetsScene extends StatelessWidget {
  const _WidgetsScene();

  // 중간 위젯과 작은 위젯이 같은 배율로 나란히 놓인다.
  static const double _mediumLeft = 15.1;
  static const double _mediumWidth = 191.5;
  static const double _smallLeft = 215.3;
  static const double _smallWidth = 89.5;
  static const double _topRow = 17.3;
  static const double _bottomRow = 140.5;

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          left: _mediumLeft,
          top: _topRow,
          width: _mediumWidth,
          child: _Named('남은 칼로리', _RemainingMedium()),
        ),
        Positioned(
          left: _smallLeft,
          top: _topRow,
          width: _smallWidth,
          child: _Named('남은 칼로리', _RemainingSmall()),
        ),
        Positioned(
          left: _mediumLeft,
          top: _bottomRow,
          width: _mediumWidth,
          child: _Named('탄단지', _MacroMedium()),
        ),
        Positioned(
          left: _smallLeft,
          top: _bottomRow,
          width: _smallWidth,
          child: _Named('사진으로 기록', _PhotoSmall()),
        ),
      ],
    );
  }
}

/// 위젯과 그 아래 이름.
class _Named extends StatelessWidget {
  const _Named(this.name, this.card);

  final String name;
  final Widget card;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(fit: BoxFit.fitWidth, child: card),
        const SizedBox(height: AppSpacing.xxs),
        _Line(
          name,
          alignment: Alignment.center,
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: AppFontWeight.bold,
            height: AppLineHeight.tight,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 위젯 모형. iOS 위젯(`ios/CalCalWidget/`)의 실제 크기로 그리고 놓는 쪽이 줄인다.
// 위젯 모양을 바꾸면 여기도 맞춘다.
// ---------------------------------------------------------------------------

const double _widgetHeight = 158;
const double _widgetSmallWidth = 158;
const double _widgetMediumWidth = 338;
const double _widgetRadius = 22;

/// 막대 위아래처럼 위젯 안 좁은 사이.
const double _widgetGap = 6;
const double _widgetBarHeight = 6;

/// 실제 위젯(ios/CalorieWidget)의 굵기를 따른다. 앱 기본값과 함께 올리면 흐린
/// 글자와 [_widgetMutedStrong]의 굵기가 같아진다.
final TextStyle _widgetMuted = AppTextStyles.caption.copyWith(
  color: AppColors.textMacroLabel,
  fontWeight: AppFontWeight.medium,
  height: AppLineHeight.tight,
);
final TextStyle _widgetMutedStrong = _widgetMuted.copyWith(
  fontWeight: AppFontWeight.semibold,
);
final TextStyle _widgetStrong = _widgetMutedStrong.copyWith(
  color: AppColors.textOnDark,
);

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({required this.width, required this.children});

  final double width;

  /// 카드 전체를 덮는 [Stack]에 차례로 얹는다.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(_widgetRadius),
      child: ColoredBox(
        color: AppColors.flameNight,
        child: SizedBox(
          width: width,
          height: _widgetHeight,
          child: Stack(children: children),
        ),
      ),
    );
  }
}

/// "760 kcal".
class _Kcal extends StatelessWidget {
  const _Kcal();

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '760',
              style: AppTextStyles.hero.copyWith(
                color: AppColors.textOnDark,
                fontWeight: AppFontWeight.bold,
                height: AppLineHeight.tight,
              ),
            ),
            TextSpan(text: ' kcal', style: _widgetMutedStrong),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: _widgetBarHeight,
        child: ColoredBox(
          color: AppColors.macroTrack,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 남은 칼로리, 작은 크기.
class _RemainingSmall extends StatelessWidget {
  const _RemainingSmall();

  @override
  Widget build(BuildContext context) {
    return _WidgetCard(
      width: _widgetSmallWidth,
      children: [
        const Positioned.fill(
          child: FlameSidePeek(
            edge: FlamePeekEdge.right,
            eyeInset: 7.7,
            eyeY: 59,
            scale: 0.72,
            degrees: -16,
          ),
        ),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Line('오늘 남은 칼로리', style: _widgetMutedStrong),
                const Spacer(),
                const _Kcal(),
                const _Bar(value: 0.62, color: AppColors.textOnDark),
                const SizedBox(height: _widgetGap),
                _Line('목표 2,000kcal', style: _widgetMuted),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 남은 칼로리, 중간 크기.
class _RemainingMedium extends StatelessWidget {
  const _RemainingMedium();

  static const double _flameHeight = 102;
  static const double _flameLeft = 26.2;
  static const double _columnWidth = 145;
  static const double _buttonHeight = 32;

  @override
  Widget build(BuildContext context) {
    return _WidgetCard(
      width: _widgetMediumWidth,
      children: [
        const Positioned(
          left: _flameLeft,
          top: 1,
          child: FlameMascot(
            state: FlameState.growing,
            costume: FlameCostume.plain,
            height: _flameHeight,
          ),
        ),
        Positioned(
          left: AppSpacing.md,
          bottom: AppSpacing.md,
          width: _columnWidth,
          child: _Line(
            '나 쑥쑥 크는 중이야',
            style: AppTextStyles.small.copyWith(
              color: AppColors.textOnDark,
              fontWeight: AppFontWeight.semibold,
              height: AppLineHeight.tight,
            ),
          ),
        ),
        Positioned(
          top: AppSpacing.md,
          right: AppSpacing.md,
          bottom: AppSpacing.md,
          width: _columnWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Line('오늘 남은 칼로리', style: _widgetMutedStrong),
              const _Kcal(),
              _Line('1,240 / 2,000 kcal', style: _widgetMuted),
              const Spacer(),
              Container(
                height: _buttonHeight,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.camera,
                        size: AppSizes.iconXs,
                        color: AppColors.flameNight,
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      Text(
                        '사진으로 기록',
                        style: AppTextStyles.small.copyWith(
                          color: AppColors.flameNight,
                          fontWeight: AppFontWeight.semibold,
                          height: AppLineHeight.tight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 탄단지, 중간 크기.
class _MacroMedium extends StatelessWidget {
  const _MacroMedium();

  static const double _leftWidth = 134;
  static const double _rightWidth = 156;

  @override
  Widget build(BuildContext context) {
    return _WidgetCard(
      width: _widgetMediumWidth,
      children: [
        const Positioned.fill(
          child: FlameSidePeek(
            edge: FlamePeekEdge.left,
            eyeInset: 7.6,
            eyeY: 66,
            scale: 0.6,
            degrees: 16,
          ),
        ),
        Positioned(
          left: AppSpacing.md,
          top: AppSpacing.md,
          bottom: AppSpacing.md,
          width: _leftWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Line('오늘 남은 칼로리', style: _widgetMutedStrong),
              const Spacer(),
              const _Kcal(),
              _Line('1,240 / 2,000kcal', style: _widgetMuted),
            ],
          ),
        ),
        const Positioned(
          top: AppSpacing.md,
          right: AppSpacing.md,
          bottom: AppSpacing.md,
          width: _rightWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MacroRow(
                  '탄',
                  amount: '150 / 250g',
                  percent: 60,
                  color: AppColors.macroCarbOnDark,
                ),
              ),
              Expanded(
                child: _MacroRow(
                  '단',
                  amount: '80 / 120g',
                  percent: 67,
                  color: AppColors.macroProteinOnDark,
                ),
              ),
              Expanded(
                child: _MacroRow(
                  '지',
                  amount: '40 / 60g',
                  percent: 67,
                  color: AppColors.macroFatOnDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow(
    this.name, {
    required this.amount,
    required this.percent,
    required this.color,
  });

  final String name;
  final String amount;
  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(name, style: _widgetStrong),
            const SizedBox(width: AppSpacing.xxs),
            Expanded(
              child: _Line(
                amount,
                style: _widgetMuted,
                alignment: Alignment.centerRight,
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            Text('$percent%', style: _widgetStrong),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        _Bar(value: percent / 100, color: color),
      ],
    );
  }
}

/// 사진으로 기록, 작은 크기.
class _PhotoSmall extends StatelessWidget {
  const _PhotoSmall();

  static const double _flameHeight = 84;
  static const double _flameLeft = 28.4;

  @override
  Widget build(BuildContext context) {
    return _WidgetCard(
      width: _widgetSmallWidth,
      children: [
        const Positioned(
          left: _flameLeft,
          top: -1,
          child: FlameMascot(
            state: FlameState.growing,
            prop: FlameMascotProp.cameraOnDark,
            height: _flameHeight,
          ),
        ),
        Positioned(
          left: AppSpacing.md,
          right: AppSpacing.md,
          bottom: AppSpacing.md,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Line(
                '사진으로 기록',
                style: AppTextStyles.title.copyWith(
                  color: AppColors.textOnDark,
                  height: AppLineHeight.tight,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              _Line('찍으면 바로', style: _widgetMuted),
              _Line('칼로리를 계산해요', style: _widgetMuted),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2장: 흔들리는 홈 화면
// ---------------------------------------------------------------------------

/// 홈 화면을 길게 누른 모습. iOS 버전마다 위쪽 버튼이 다르다([WidgetGuideScene]).
/// iOS 17에는 메뉴가 없고 왼쪽 위 '+' 버튼뿐이다.
class _HomeScene extends StatelessWidget {
  const _HomeScene(this.scene);

  final WidgetGuideScene scene;

  static const double _pillTop = 15.5;
  static const double _pillHeight = 31;
  static const double _pillLeft = 18.1;
  static const double _plusWidth = 42;
  static const double _pillWidth = 52.8;

  static const double _firstRow = 67.1;
  static const double _secondRow = 147.1;
  static const List<Offset> _apps = [
    Offset(18.1, _firstRow),
    Offset(92.9, _firstRow),
    Offset(167.7, _firstRow),
    Offset(242.6, _firstRow),
    Offset(18.1, _secondRow),
    Offset(92.9, _secondRow),
  ];
  static const double _appSize = 56.8;
  static const double _appRadius = 13.6;
  static const double _badgeSize = 18.1;
  static const double _badgeOffset = 6.5;

  static const Offset _touch = Offset(233.6, 185.8);
  static const List<(double, Color)> _touchRings = [
    (72.3, AppColors.widgetGuideTouchOuter),
    (46.5, AppColors.widgetGuideTouchMid),
    (23.2, AppColors.widgetGuideTouch),
  ];

  static const double _menuTop = 54.2;
  static const double _menuWidth = 152;
  static const double _menuRowHeight = 35;

  @override
  Widget build(BuildContext context) {
    final menu = scene != WidgetGuideScene.plusButton;
    return Stack(
      children: [
        for (final app in _apps) ...[
          Positioned(
            left: app.dx,
            top: app.dy,
            width: _appSize,
            height: _appSize,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                borderRadius: BorderRadius.circular(_appRadius),
              ),
            ),
          ),
          Positioned(
            left: app.dx - _badgeOffset,
            top: app.dy - _badgeOffset,
            width: _badgeSize,
            height: _badgeSize,
            child: const _RemoveBadge(),
          ),
        ],
        for (final (diameter, color) in _touchRings)
          Positioned(
            left: _touch.dx - diameter / 2,
            top: _touch.dy - diameter / 2,
            width: diameter,
            height: diameter,
            child: DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
        Positioned(
          right: _pillLeft,
          top: _pillTop,
          width: _pillWidth,
          height: _pillHeight,
          child: scene == WidgetGuideScene.brushMenu
              ? const _Pill.icon(LucideIcons.check)
              : const _Pill('완료'),
        ),
        Positioned(
          left: _pillLeft,
          top: _pillTop,
          width: menu ? _pillWidth : _plusWidth,
          height: _pillHeight,
          child: switch (scene) {
            WidgetGuideScene.brushMenu => const _Pill.icon(
              LucideIcons.paintbrush,
              dark: true,
            ),
            WidgetGuideScene.editMenu => const _Pill('편집', dark: true),
            _ => const _Pill.icon(LucideIcons.plus, dark: true),
          },
        ),
        if (menu)
          Positioned(
            left: _pillLeft,
            top: _menuTop,
            width: _menuWidth,
            child: Container(
              padding: const EdgeInsets.all(_widgetGap),
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.widgetGuideMenuBorder),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MenuRow(
                    '위젯 추가',
                    icon: LucideIcons.grid2x2Plus,
                    selected: true,
                    height: _menuRowHeight,
                  ),
                  _MenuRow(
                    '사용자화',
                    icon: LucideIcons.paintbrush,
                    height: _menuRowHeight,
                  ),
                  _MenuRow(
                    '배경화면 편집',
                    icon: LucideIcons.flower,
                    height: _menuRowHeight,
                  ),
                  _MenuRow(
                    '페이지 편집',
                    icon: LucideIcons.copy,
                    height: _menuRowHeight,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _RemoveBadge extends StatelessWidget {
  const _RemoveBadge();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.widgetGuideBadge,
      ),
      child: Center(
        child: SizedBox(
          width: 9,
          height: 2,
          child: ColoredBox(color: AppColors.bgSurface),
        ),
      ),
    );
  }
}

/// 홈 화면 위쪽의 알약 버튼. [dark]가 이번에 누를 버튼이다.
class _Pill extends StatelessWidget {
  const _Pill(String this.label, {this.dark = false}) : icon = null;

  const _Pill.icon(IconData this.icon, {this.dark = false}) : label = null;

  final String? label;
  final IconData? icon;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final color = dark ? AppColors.textOnDark : AppColors.textStrong;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? AppColors.flameNight : AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Center(
        child: switch (label) {
          final label? => _Line(
            label,
            style: AppTextStyles.small.copyWith(
              color: color,
              fontWeight: AppFontWeight.bold,
              height: AppLineHeight.tight,
            ),
          ),
          null => _SystemIcon(icon!, size: AppSizes.iconSm, color: color),
        },
      ),
    );
  }
}

/// iOS 화면의 아이콘을 닮은 Lucide 아이콘. 붓은 iOS와 반대로 손잡이가 오른쪽 위에
/// 있어 반 바퀴 돌린다. 사용자가 이 모양을 보고 버튼을 찾는다.
class _SystemIcon extends StatelessWidget {
  const _SystemIcon(this.icon, {required this.size, required this.color});

  final IconData icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return RotatedBox(
      quarterTurns: icon == LucideIcons.paintbrush ? 2 : 0,
      child: Icon(icon, size: size, color: color),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(
    this.label, {
    required this.icon,
    this.selected = false,
    required this.height,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.textStrong : AppColors.textSecondary;
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: selected ? AppColors.widgetGuideBackdrop : null,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          _SystemIcon(icon, size: AppSizes.iconXs, color: color),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: _Line(
              label,
              style: AppTextStyles.small.copyWith(
                color: color,
                fontWeight: selected
                    ? AppFontWeight.bold
                    : AppFontWeight.medium,
                height: AppLineHeight.tight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3장: 위젯 고르는 화면
// ---------------------------------------------------------------------------

class _GalleryScene extends StatelessWidget {
  const _GalleryScene();

  static const double _sheetHeight = 237.8;
  static const double _searchHeight = 33.5;
  static const double _buttonWidth = 98.9;
  static const double _buttonHeight = 31;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        0,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: Container(
          height: _sheetHeight,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                height: _searchHeight,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.widgetGuideBackdrop,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.search,
                      size: AppSizes.iconSm,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: _Line(
                        appName,
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textStrong,
                          fontWeight: AppFontWeight.bold,
                          height: AppLineHeight.tight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const FittedBox(fit: BoxFit.fitWidth, child: _MacroMedium()),
              const SizedBox(
                width: _buttonWidth,
                height: _buttonHeight,
                child: _Pill('+ 위젯 추가', dark: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
