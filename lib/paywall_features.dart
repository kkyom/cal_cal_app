/// 구독 화면(페이월)의 기능 설명 구역(Figma 32절 바 471:317). 상품 카드 아래로
/// 내리면 혜택 둘을 예시 그림으로 보여 준다: 불꽃이 리포트([PaywallReportFeature])
/// → 공유 이미지 꾸미기([PaywallShareFeature]).
///
/// 예시는 보고 구독하고 싶어지게 하는 그림이라 실제 화면과 비슷하면 된다. 누를 수
/// 없고, 읽기 도구에는 그림 하나로 읽힌다([PaywallExample]).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'flame_dex.dart';
import 'flame_status.dart';
import 'month_record_summary.dart';
import 'record_share_image.dart';
import 'record_share_scenes.dart';
import 'record_share_sheet.dart';
import 'record_share_style.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 리포트 블록의 제목과 부제.
const String kPaywallReportTitle = '한 달 식단,\n불꽃이가 읽어줘요';
const String kPaywallReportSubtitle = '잘한 것과 놓친 것을 콕 짚어줘요';

/// 공유 꾸미기 블록의 제목(가운데 조각만 주황)과 부제.
const String kPaywallShareTitleLead = '내 기록을\n';
const String kPaywallShareTitleAccent = '내 취향';
const String kPaywallShareTitleTail = '대로 꾸며요';
const String kPaywallShareSubtitle = '모은 불꽃이와 배경색을 골라 담아요';

/// 고르기 칸 예시의 두 줄 이름.
const String kPaywallPickerFlameLabel = '모은 불꽃이';
const String kPaywallPickerPaletteLabel = '배경색';

/// 예시 그림을 읽기 도구에 알리는 말. 읽기 도구가 '이미지'를 덧붙여 읽으므로
/// '그림'이라는 말은 넣지 않는다. 색 이름은 화면의 왼쪽부터 적는다.
const String kPaywallReportExampleLabel =
    '불꽃이 리포트 예시. 불꽃이 한마디, 하루 평균 칼로리, 탄단지 비율, 자주 먹는 음식';
const String kPaywallShareSamplesLabel = '꾸민 공유 이미지 예시. 민트, 분홍, 겨울 버건디 바탕';
const String kPaywallPickerExampleLabel = '고르기 칸 예시. 모은 불꽃이 여섯 칸, 배경색 여섯 칸';

/// 색이 바뀌는 두 글자 조각 사이에서 줄이 바뀌지 않게 붙이는 글자(U+2060).
const String _wordJoiner = '\u2060';

/// 블록 머리: 주황 꼬리표 → 두 줄 제목 → 부제. 글자는 기기 글자 크기를 따른다.
class _FeatureHeader extends StatelessWidget {
  const _FeatureHeader({
    required this.tag,
    required this.title,
    required this.titleLabel,
    required this.subtitle,
    this.onDark = false,
  });

  final String tag;

  /// 제목 조각. 색은 조각마다 덧입힌다.
  final List<InlineSpan> title;

  /// 읽기 도구에 넘기는 제목 원문.
  final String titleLabel;
  final String subtitle;

  /// 밤색 띠 위에 놓이는지.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaywallTag(
          tag,
          face: AppColors.paywallAccent,
          ink: AppColors.onPaywallAccent,
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          header: true,
          label: titleLabel.replaceAll('\n', ' '),
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              style: AppTextStyles.paywallFeatureTitle.copyWith(
                color: onDark ? AppColors.textOnDark : AppColors.textStrong,
              ),
              children: title,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          keepAll(subtitle),
          semanticsLabel: subtitle,
          style: AppTextStyles.body.copyWith(
            color: onDark ? AppColors.textOnDarkMuted : AppColors.textSecondary,
            height: AppLineHeight.normal,
          ),
        ),
      ],
    );
  }
}

/// 예시 그림 틀. 안의 내용을 찍어 둔 화면처럼 다룬다.
///
/// - 글자는 기기 글자 크기를 따르지 않는다(공유 이미지와 같다). 예시 카드는 시안
///   크기에 맞춰 짠 그림이라 글자만 커지면 시상대 이름·범례가 칸을 넘는다.
/// - 폭이 [AppSizes.paywallExampleWidth]보다 넓으면 그 폭으로 그리고, 좁으면
///   기준 폭으로 그린 뒤 통째로 줄인다.
/// - 읽기 도구에는 [label] 하나만 읽힌다.
/// - 따로 칠하는 층([RepaintBoundary])이라 화면을 내려도 다시 칠하지 않는다.
class PaywallExample extends StatelessWidget {
  const PaywallExample({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: label,
      child: ExcludeSemantics(
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.noScaling, boldText: false),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.hasBoundedWidth
                  ? math.max(constraints.maxWidth, AppSizes.paywallExampleWidth)
                  : AppSizes.paywallExampleWidth;
              return FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                // 화면을 내릴 때마다 불꽃이와 그래프를 다시 칠하지 않게 한다.
                child: RepaintBoundary(
                  child: SizedBox(width: width, child: child),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 불꽃이 리포트
// ---------------------------------------------------------------------------

/// 불꽃이 리포트 블록(Figma 471:391). 밝은 면에 머리와 예시 카드 셋을 둔다.
///
/// 예시는 34절 '라' 안 모양이다(밤색 한마디 카드, 하루 평균 막대, 탄단지 원
/// 그래프, 시상대). 리포트 화면(`flame_report_screen.dart`)에는 아직 이 모양이
/// 없어 그 화면의 카드를 줄여 쓰지 못하고 여기서 따로 그린다.
class PaywallReportFeature extends StatelessWidget {
  const PaywallReportFeature({super.key, required this.tag});

  /// 머리 꼬리표. 혜택 카드의 혜택 이름과 같은 말이다.
  final String tag;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenHorizontal,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FeatureHeader(
            tag: tag,
            title: [TextSpan(text: keepAll(kPaywallReportTitle))],
            titleLabel: kPaywallReportTitle,
            subtitle: kPaywallReportSubtitle,
          ),
          const SizedBox(height: AppSpacing.lg),
          const PaywallExample(
            label: kPaywallReportExampleLabel,
            child: _ReportExample(),
          ),
        ],
      ),
    );
  }
}

class _ReportExample extends StatelessWidget {
  const _ReportExample();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CoachExample(),
        SizedBox(height: AppSpacing.sm),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _AverageExample()),
              SizedBox(width: AppSpacing.sm),
              Expanded(child: _MacroExample()),
            ],
          ),
        ),
        SizedBox(height: AppSpacing.sm),
        _FoodsExample(),
      ],
    );
  }
}

/// 흰 예시 카드의 틀.
class _ExampleCard extends StatelessWidget {
  const _ExampleCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: child,
    );
  }
}

/// 작은 카드의 제목('하루 평균', '탄단지 비율'). 실제 리포트의 카드 제목과 크기·색이
/// 같다.
class _ExampleCardTitle extends StatelessWidget {
  const _ExampleCardTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.bodyStrong.copyWith(color: AppColors.textSecondary),
    );
  }
}

/// 고르기 칸의 줄 이름('모은 불꽃이', '배경색').
class _ExampleLabel extends StatelessWidget {
  const _ExampleLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.caption.copyWith(
        color: AppColors.textSecondary,
        fontWeight: AppFontWeight.bold,
      ),
    );
  }
}

/// 밤색 '불꽃이 한마디' 카드: 불꽃이와 말풍선, 찾은 것 셋, 오른쪽 위 불티.
class _CoachExample extends StatelessWidget {
  const _CoachExample();

  static const List<(String, String)> _findings = [
    ('단백질이 목표보다 하루 28g 모자라요', '닭가슴살 샐러드 한 번이면 채워져요'),
    ('주말에는 목표를 넘는 날이 많아요', '주말 3일 가운데 2일을 넘었어요'),
    ('8일을 이어서 기록했어요', '이번 달 가장 긴 기록이에요'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.flameNight,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _CoachSparksPainter()),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '불꽃이 한마디',
                  style: AppTextStyles.title.copyWith(
                    color: AppColors.textOnDark,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _CoachMascot(),
                    SizedBox(width: AppSpacing.xxs),
                    Flexible(child: LightBubble('단백질 장작이 모자라')),
                  ],
                ),
                for (final (title, detail) in _findings) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _Finding(title: title, detail: detail),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 한마디 카드의 불꽃이. 그림 상자(136×120)의 투명한 여백을 빼고 벌린 두 손까지만
/// 자리를 차지하게 해, 왼손 끝이 글자 줄에 맞고 말풍선이 오른손에 겹치지 않는다.
/// 말풍선 아래끝은 몸통 아래끝에 온다.
class _CoachMascot extends StatelessWidget {
  const _CoachMascot();

  static const double _height = AppSizes.paywallCoachMascotHeight;

  /// 높이 96으로 그렸을 때 두 손 끝까지의 폭과 몸통 높이: 상자 왼쪽 위에서
  /// (16.8, 20)만큼 들어온 75.2×74.
  static const double _left = _height * 16.8 / 96;
  static const double _top = _height * 20 / 96;
  static const double _armsWidth = _height * 75.2 / 96;
  static const double _bodyHeight = _height * 74 / 96;

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: _armsWidth,
      height: _bodyHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -_left,
            top: -_top,
            child: FlameMascot(state: FlameState.growing, height: _height),
          ),
        ],
      ),
    );
  }
}

/// 찾은 것 한 줄: 주황 점 + 한 줄 + 작고 흐린 둘째 줄. 점은 첫 줄 가운데에 맞춘다.
class _Finding extends StatelessWidget {
  const _Finding({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(
          width: AppSizes.legendDot,
          height: AppFontSize.body * AppLineHeight.relaxed,
          child: Center(
            child: _Dot(
              color: AppColors.paywallAccent,
              size: AppSizes.legendDot,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                keepAll(title),
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.textOnDark,
                  height: AppLineHeight.relaxed,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs / 2),
              Text(
                keepAll(detail),
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textOnDarkMuted,
                  fontWeight: AppFontWeight.bold,
                  height: AppLineHeight.normal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

/// 한마디 카드 오른쪽 위의 불티. 좌표는 폭 320 카드 기준이고 오른쪽 끝에 붙여
/// 그려, 카드가 넓어지면 함께 오른쪽으로 간다.
class _CoachSparksPainter extends CustomPainter {
  const _CoachSparksPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width - AppSizes.paywallExampleWidth, 0);
    final accent = Paint()..color = AppColors.paywallAccent;
    final dim = Paint()..color = AppColors.textOnDarkMuted;
    canvas.drawCircle(const Offset(248, 22), 2, dim);
    canvas.drawCircle(const Offset(265, 29), 3, accent);
    canvas.drawCircle(const Offset(289, 21), 5, accent);
    canvas.drawCircle(const Offset(302.5, 46.5), 2.5, dim);
    canvas.drawCircle(const Offset(274, 52), 2, dim);
    PaywallSparklesPainter.paintStar(
      canvas,
      const Offset(295, 69),
      7,
      Paint()..color = AppColors.paywallSparkle,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoachSparksPainter oldDelegate) => false;
}

/// '하루 평균' 작은 카드: 큰 숫자와 날마다 막대 아홉.
class _AverageExample extends StatelessWidget {
  const _AverageExample();

  @override
  Widget build(BuildContext context) {
    return _ExampleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _ExampleCardTitle('하루 평균'),
          const SizedBox(height: AppSpacing.xs),
          // 칸보다 넓으면 줄을 바꾸지 않고 통째로 줄인다.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '1,920',
                  style: AppTextStyles.display.copyWith(
                    color: AppColors.textStrong,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Text(
                  'kcal',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const SizedBox(
            width: double.infinity,
            height: AppSizes.paywallChartHeight,
            child: CustomPaint(painter: _DayBarsPainter()),
          ),
        ],
      ),
    );
  }
}

/// 날마다 막대 아홉과 그 뒤 목표 근처 띠. 좌표는 122×64 그림판 기준이고 가로만
/// 칸 폭에 맞춰 늘린다.
class _DayBarsPainter extends CustomPainter {
  const _DayBarsPainter();

  static const double _gridWidth = 122;
  static const double _barWidth = 9;

  /// 막대 높이와 색. 넘은 날은 [AppColors.statusOver], 적게 먹은 날은 옅게.
  static const List<(double, Color)> _bars = [
    (28, AppColors.paywallChartBarLow),
    (62, AppColors.statusOver),
    (62, AppColors.statusOver),
    (49, AppColors.paywallChartBar),
    (46, AppColors.paywallChartBar),
    (53, AppColors.paywallChartBar),
    (62, AppColors.statusOver),
    (48, AppColors.paywallChartBar),
    (45, AppColors.paywallChartBar),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const radius = Radius.circular(AppSizes.paywallChartBarRadius);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 6, size.width, 20, radius),
      Paint()..color = AppColors.paywallChartBand,
    );
    final barWidth = _barWidth * size.width / _gridWidth;
    final pitch = (size.width - barWidth) / (_bars.length - 1);
    for (final (i, (height, color)) in _bars.indexed) {
      final left = i * pitch;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          left,
          size.height - height,
          left + barWidth,
          size.height,
          topLeft: radius,
          topRight: radius,
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_DayBarsPainter oldDelegate) => false;
}

/// 탄단지 비율(%)과 색. 원 그래프와 범례가 같이 쓴다.
const List<(String, int, Color)> _macroShares = [
  ('탄', 49, AppColors.macroCarbOnLight),
  ('단', 19, AppColors.macroProteinOnLight),
  ('지', 32, AppColors.macroFatOnLight),
];

/// '탄단지 비율' 작은 카드: 원 그래프와 범례 셋.
class _MacroExample extends StatelessWidget {
  const _MacroExample();

  @override
  Widget build(BuildContext context) {
    return _ExampleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const _ExampleCardTitle('탄단지 비율'),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CustomPaint(
                  size: Size.square(AppSizes.paywallDonut),
                  painter: _DonutPainter(),
                ),
                const SizedBox(width: AppSpacing.xs),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, (name, percent, color))
                        in _macroShares.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.xxs / 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Dot(color: color, size: AppSizes.paywallLegendDot),
                          const SizedBox(width: AppSpacing.xxs),
                          // 탄수화물 색은 글자에 쓰지 않는다. 점만 색이다.
                          Text(
                            '$name $percent%',
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.textStrong,
                              fontWeight: AppFontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 탄단지 원 그래프. 12시에서 시계 방향으로 탄 → 단 → 지.
class _DonutPainter extends CustomPainter {
  const _DonutPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = AppSizes.paywallDonutStroke;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    var start = -math.pi / 2;
    for (final (_, percent, color) in _macroShares) {
      final sweep = 2 * math.pi * percent / 100;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..isAntiAlias = true,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter oldDelegate) => false;
}

/// 시상대 한 칸: 순위, 음식 이름, 먹은 횟수, 단 높이·불꽃이 높이, 단 색.
typedef _PodiumEntry = ({
  int rank,
  String name,
  int count,
  double stand,
  double mascot,
  Color face,
  Color ink,
});

/// '자주 먹는 음식' 카드: 1~3등 시상대. 왼쪽부터 2등 · 1등 · 3등이다.
class _FoodsExample extends StatelessWidget {
  const _FoodsExample();

  static const List<_PodiumEntry> _entries = [
    (
      rank: 2,
      name: '아메리카노',
      count: 5,
      stand: AppSizes.paywallPodiumSecond,
      mascot: AppSizes.paywallPodiumMascotSecond,
      face: AppColors.paywallPodiumSecond,
      ink: AppColors.textOnDark,
    ),
    (
      rank: 1,
      name: '닭가슴살 샐러드',
      count: 6,
      stand: AppSizes.paywallPodiumFirst,
      mascot: AppSizes.paywallPodiumMascotFirst,
      face: AppColors.paywallPodiumFirst,
      ink: AppColors.onPaywallPodiumFirst,
    ),
    (
      rank: 3,
      name: '현미밥',
      count: 5,
      stand: AppSizes.paywallPodiumThird,
      mascot: AppSizes.paywallPodiumMascotThird,
      face: AppColors.paywallPodiumThird,
      ink: AppColors.textStrong,
    ),
  ];

  /// 칸 셋을 같은 폭으로 나란히 놓는다.
  static Widget _row(
    Widget Function(_PodiumEntry entry) cell, {
    CrossAxisAlignment align = CrossAxisAlignment.start,
  }) {
    return Row(
      crossAxisAlignment: align,
      children: [
        for (final (i, entry) in _entries.indexed) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(child: cell(entry)),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ExampleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '자주 먹는 음식',
            style: AppTextStyles.title.copyWith(color: AppColors.textStrong),
          ),
          const SizedBox(height: AppSpacing.sm),
          Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _PodiumSparksPainter()),
              ),
              _row(
                (e) => _PodiumStand(entry: e),
                align: CrossAxisAlignment.end,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _row(
            (e) => Text(
              keepAll(e.name),
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textStrong,
                fontWeight: AppFontWeight.bold,
                height: AppLineHeight.relaxed,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          _row(
            (e) => Text(
              '${e.count}번',
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textPrimary,
                fontWeight: AppFontWeight.bold,
                height: AppLineHeight.relaxed,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 시상대 단 하나와 그 위에 선 불꽃이. 불꽃이 몸통 아래끝이 단 윗선에 앉는다.
class _PodiumStand extends StatelessWidget {
  const _PodiumStand({required this.entry});

  final _PodiumEntry entry;

  @override
  Widget build(BuildContext context) {
    final floor = FlameMascot.floorY(FlameState.growing, entry.mascot);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 그림 상자의 몸통 아래 여백은 단 윗선 아래로 넘겨, 몸통이 단에 닿게 한다.
        SizedBox(
          height: floor,
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minWidth: 0,
            maxWidth: double.infinity,
            minHeight: entry.mascot,
            maxHeight: entry.mascot,
            child: FlameMascot(state: FlameState.growing, height: entry.mascot),
          ),
        ),
        Container(
          height: entry.stand,
          alignment: Alignment.topCenter,
          padding: EdgeInsets.only(
            // 낮은 3등 단은 숫자를 조금 올려 단 안에 담는다.
            top: entry.rank == 3 ? AppSpacing.xxs : AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: entry.face,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.md),
            ),
          ),
          child: Text(
            '${entry.rank}',
            style: AppTextStyles.display.copyWith(
              color: entry.ink,
              height: AppLineHeight.tight,
            ),
          ),
        ),
      ],
    );
  }
}

/// 1등 불꽃이 둘레의 불티. 좌표는 폭 288 시상대 기준이고 가운데(1등 단)에 맞춰
/// 그린다.
class _PodiumSparksPainter extends CustomPainter {
  const _PodiumSparksPainter();

  static const double _gridCenter = 144;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2 - _gridCenter, 0);
    final accent = Paint()..color = AppColors.paywallAccent;
    final dim = Paint()..color = AppColors.paywallSparkOnLight;
    canvas.drawCircle(const Offset(102.5, 22.5), 2.5, accent);
    canvas.drawCircle(const Offset(195.5, 17.5), 3.5, accent);
    canvas.drawCircle(const Offset(200, 40), 2, dim);
    canvas.drawCircle(const Offset(94, 44), 2, dim);
    PaywallSparklesPainter.paintStar(canvas, const Offset(90, 24), 6, accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PodiumSparksPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 공유 이미지 꾸미기
// ---------------------------------------------------------------------------

/// 공유 이미지 꾸미기 블록(Figma 471:498). 화면 폭을 다 채운 밤색 띠에 머리, 겹친
/// 공유 이미지 셋, 고르기 칸 예시를 둔다.
///
/// 공유 이미지는 실제 [RecordShareImage]를 가짜 한 달로 줄여 그린다. 고르기 칸은
/// 공유 시트의 칸과 같은 크기·색·테를 쓰되 따로 그린다: 시트의 칸은 세로로 놓인
/// 누르는 칸이고 `Ink`로 칠해, 흰 카드 위에 가로로 놓는 그림으로 쓸 수 없다.
class PaywallShareFeature extends StatelessWidget {
  const PaywallShareFeature({
    super.key,
    required this.tag,
    this.winter = false,
  });

  /// 머리 꼬리표. 혜택 카드의 혜택 이름과 같은 말이다.
  final String tag;

  /// 겨울 꾸밈을 켰는지(Remote Config `share_winter_decor`). 꺼져 있으면 실제 공유
  /// 이미지처럼 겨울 바탕도 무늬 없는 색으로 보인다.
  final bool winter;

  @override
  Widget build(BuildContext context) {
    final title = AppTextStyles.paywallFeatureTitle;
    const side = EdgeInsets.symmetric(horizontal: AppSpacing.screenHorizontal);
    return ColoredBox(
      color: AppColors.flameNight,
      child: Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.xxl + AppSpacing.xxs,
          bottom: AppSpacing.xxl + AppSpacing.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: side,
              child: _FeatureHeader(
                tag: tag,
                onDark: true,
                // 낱말 가운데서 꺾이지 않게 조각마다 keepAll 을 걸고, 색이 바뀌는
                // '취향|대로' 사이도 붙여 둔다.
                title: [
                  TextSpan(text: keepAll(kPaywallShareTitleLead)),
                  TextSpan(
                    text: '${keepAll(kPaywallShareTitleAccent)}$_wordJoiner',
                    style: title.copyWith(color: AppColors.paywallAccent),
                  ),
                  TextSpan(text: keepAll(kPaywallShareTitleTail)),
                ],
                titleLabel:
                    '$kPaywallShareTitleLead$kPaywallShareTitleAccent'
                    '$kPaywallShareTitleTail',
                subtitle: kPaywallShareSubtitle,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: side,
              child: PaywallShareSamples(winter: winter),
            ),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: side,
              child: PaywallExample(
                label: kPaywallPickerExampleLabel,
                child: _PickerExample(winter: winter),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 예시 공유 이미지에 담는 가짜 한 달: 2026년 8월, 기록한 날 24일(달성 14, 근접
/// 6, 기록만 4). 말풍선은 '8월도 잘 탔다!'가 된다.
final MonthRecordSummary _sampleMonth = MonthRecordSummary.of(
  DateTime(2026, 8),
  markKindFor: (day) {
    if (_sampleEmptyDays.contains(day.day)) return FlameMarkKind.empty;
    if (_sampleNearDays.contains(day.day)) return FlameMarkKind.small;
    if (_sampleEmberDays.contains(day.day)) return FlameMarkKind.ember;
    return FlameMarkKind.big;
  },
  today: DateTime(2026, 8, 31),
);
const Set<int> _sampleEmptyDays = {4, 16, 21, 22, 26, 27, 28};
const Set<int> _sampleNearDays = {6, 13, 18, 20, 24, 29};
const Set<int> _sampleEmberDays = {9, 15, 19, 30};

/// 고르기 칸 예시에서 고른 것으로 보이는 불꽃이와 바탕색. 가운데 공유 이미지가
/// 이 둘로 꾸민 모습이다.
const FlameState _pickedFlame = FlameState.reached;
const RecordSharePalette _pickedPalette = RecordSharePalette.pink;

/// 겹쳐 놓은 공유 이미지 셋(Figma 471:504). 가운데 분홍은 바로 서고 띠 색
/// 테두리로 양옆과 갈린다. 왼쪽 민트와 오른쪽 겨울 버건디는 바깥으로 기운다.
/// 그림자 없이 기울임과 테두리로만 겹침을 보인다.
///
/// 상자는 [AppSizes.paywallShareSamplesWidth] × `paywallShareSamplesHeight`
/// 고정이고, 폭이 모자라면 통째로 줄인다.
///
/// 양옆 이미지는 상자 밖으로 나간다(`Clip.none`). 시안에서 왼쪽 민트는 가운데에
/// 더 붙고 오른쪽 버건디는 더 떨어져 있어, 폭이 360 안팎인 화면에서는 버건디의
/// 오른쪽 끝이 화면 끝에 걸쳐 잘린다. 자리를 좌우 같게 맞추지 않는다.
class PaywallShareSamples extends StatelessWidget {
  const PaywallShareSamples({super.key, this.winter = false});

  final bool winter;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: kPaywallShareSamplesLabel,
      child: ExcludeSemantics(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: RepaintBoundary(
              child: SizedBox(
                width: AppSizes.paywallShareSamplesWidth,
                height: AppSizes.paywallShareSamplesHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _ShareSample(
                      center: const Offset(72, 175.8),
                      scale: AppSizes.paywallShareSampleSideScale,
                      degrees: -AppSizes.paywallShareSampleTiltDegrees,
                      style: const RecordShareStyle(
                        palette: RecordSharePalette.mint,
                      ),
                      winter: winter,
                    ),
                    _ShareSample(
                      center: const Offset(276, 160),
                      scale: AppSizes.paywallShareSampleSideScale,
                      degrees: AppSizes.paywallShareSampleTiltDegrees,
                      style: const RecordShareStyle(
                        palette: RecordSharePalette.winterBurgundy,
                        flame: FlameState.started,
                      ),
                      winter: winter,
                    ),
                    _ShareSample(
                      center: const Offset(160, 148),
                      scale: AppSizes.paywallShareSampleScale,
                      style: const RecordShareStyle(
                        palette: _pickedPalette,
                        flame: _pickedFlame,
                      ),
                      winter: winter,
                      bordered: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 줄여 놓은 공유 이미지 한 장. [center]는 겹침 상자 안에서 이미지 가운데의
/// 자리다.
class _ShareSample extends StatelessWidget {
  const _ShareSample({
    required this.center,
    required this.scale,
    required this.style,
    required this.winter,
    this.degrees = 0,
    this.bordered = false,
  });

  final Offset center;
  final double scale;
  final RecordShareStyle style;
  final bool winter;

  /// 시계 방향으로 기울이는 각도(도).
  final double degrees;

  /// 둘레에 띠 색 테두리를 둘러 뒤 이미지와 가른다.
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final size = RecordShareShape.story.logicalSize * scale;
    final border = bordered ? AppSizes.paywallShareSampleBorder : 0.0;
    Widget card = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: SizedBox.fromSize(
        size: size,
        child: FittedBox(
          child: RecordShareImage(
            summary: _sampleMonth,
            shape: RecordShareShape.story,
            style: style,
            arts: winter ? const {RecordShareArt.winter} : const {},
          ),
        ),
      ),
    );
    if (bordered) {
      card = Container(
        padding: EdgeInsets.all(border),
        decoration: BoxDecoration(
          color: AppColors.flameNight,
          borderRadius: BorderRadius.circular(AppRadius.md + border),
        ),
        child: card,
      );
    }
    return Positioned(
      left: center.dx - size.width / 2 - border,
      top: center.dy - size.height / 2 - border,
      child: Transform.rotate(angle: degrees * math.pi / 180, child: card),
    );
  }
}

/// 고르기 칸 예시(Figma 471:1175): 흰 카드에 '모은 불꽃이' 여섯 칸과 '배경색'
/// 여섯 칸. 시안 크기(불꽃이 원 40, 색 원 36)로 짠 칸을
/// [AppSizes.paywallPickerScale]로 줄여 가로로 놓는다. 공유 시트의 칸은 화면 폭을
/// 따라 커지고 색 원도 불꽃이 원과 크기가 같지만, 예시는 따라 키우지 않는다.
/// 불꽃이는 앞의 넷을 모은 것으로, 뒤의 둘을 아직 못 모은 것으로 보인다.
class _PickerExample extends StatelessWidget {
  const _PickerExample({required this.winter});

  final bool winter;

  /// 모은 것으로 보이는 불꽃이 수.
  static const int _collectedCount = 4;

  static final List<FlameState> _flames = [
    for (final b in FlameBadge.all)
      if (b.group == FlameBadgeGroup.today) b.state!,
  ];

  /// 시안 크기로 짠 칸 줄을 줄여 놓는다.
  static Widget _scaled({required double height, required Widget row}) {
    return SizedBox(
      height: height * AppSizes.paywallPickerScale,
      child: FittedBox(alignment: AlignmentDirectional.centerStart, child: row),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ExampleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _ExampleLabel(kPaywallPickerFlameLabel),
          const SizedBox(height: AppSpacing.xs),
          _scaled(
            height: AppSizes.sharePickerFlameTile,
            row: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, state) in _flames.indexed) ...[
                  if (i > 0)
                    const SizedBox(width: AppSizes.sharePickerFlameGap),
                  _FlameCell(
                    state: state,
                    collected: i < _collectedCount,
                    selected: state == _pickedFlame,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const _ExampleLabel(kPaywallPickerPaletteLabel),
          const SizedBox(height: AppSpacing.xs),
          _scaled(
            height: AppSizes.minTouchCompact,
            row: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, palette)
                    in RecordSharePalette.samples.indexed) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.xs),
                  _SwatchCell(
                    palette: palette,
                    winter: winter,
                    selected: palette == _pickedPalette,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 불꽃이 칸 하나. 공유 시트의 불꽃이 칸과 같은 모양이다: 모은 것은 밤색 원,
/// 못 모은 것은 옅은 원에 옅게.
class _FlameCell extends StatelessWidget {
  const _FlameCell({
    required this.state,
    required this.collected,
    required this.selected,
  });

  final FlameState state;
  final bool collected;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final flame = FlameMascot(
      state: state,
      height: AppSizes.sharePickerMascotHeight,
      fixedBodySize: true,
      proportionalLines: true,
      // 못 모은 칸은 밝은 원이라 흰 소품이 보이지 않는다.
      onLightSurface: !collected,
    );
    return Container(
      width: AppSizes.sharePickerFlameTile,
      height: AppSizes.sharePickerFlameTile,
      alignment: Alignment.center,
      foregroundDecoration: selected ? recordSharePickedRing : null,
      child: Container(
        width: AppSizes.sharePickerFlameDisc,
        height: AppSizes.sharePickerFlameDisc,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: collected
              ? AppColors.flameNight
              : AppColors.shareFlameLockedTile,
        ),
        child: collected
            ? flame
            : Opacity(opacity: recordShareLockedFlameOpacity, child: flame),
      ),
    );
  }
}

/// 바탕색 칸 하나. 크기만 작고 공유 시트의 바탕색 칸과 같은 모양이다: 밝은 색 원에는 옅은
/// 테, 겨울 꾸밈을 켰으면 겨울 색 원에 가랜드.
class _SwatchCell extends StatelessWidget {
  const _SwatchCell({
    required this.palette,
    required this.winter,
    required this.selected,
  });

  final RecordSharePalette palette;
  final bool winter;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.minTouchCompact,
      height: AppSizes.minTouchCompact,
      alignment: Alignment.center,
      foregroundDecoration: selected ? recordSharePickedRing : null,
      child: Container(
        width: AppSizes.sharePickerSwatch,
        height: AppSizes.sharePickerSwatch,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: palette.background,
          border: palette.isLight ? Border.all(color: AppColors.divider) : null,
        ),
        child: switch (recordShareSwatchPainter(
          palette,
          winter && palette.art == RecordShareArt.winter ? palette.art : null,
        )) {
          null => null,
          final painter => CustomPaint(painter: painter),
        },
      ),
    );
  }
}
