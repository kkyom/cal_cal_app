import 'package:flutter/material.dart';

import 'flame_report.dart';
import 'flame_report_copy.dart';
import 'flame_status.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 불꽃이 리포트(구독 전용, Figma 18절). 기록 탭 달 요약 카드를 누르면 루트
/// Navigator 로 올라와 하단 메뉴바를 덮는다.
///
/// 흰 카드 다섯 장: 불꽃이 한마디 → 기록한 날 → 하루 평균 → 탄단지 비율 → 자주
/// 먹는 음식. 받은 [report]를 그리기만 하고 기록을 읽지 않는다. 퍼센트·분모(/31)·
/// 기록 없는 날 수는 어디에도 쓰지 않는다.
class FlameReportScreen extends StatelessWidget {
  const FlameReportScreen({super.key, required this.report});

  final FlameReport report;

  static Route<void> route(FlameReport report) => MaterialPageRoute<void>(
    builder: (_) => FlameReportScreen(report: report),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${report.month.month}월 리포트')),
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 460,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xs,
              AppSpacing.screenHorizontal,
              AppSpacing.lg,
            ),
            children: [
              _CoachCard(report: report),
              const SizedBox(height: AppSpacing.sm),
              _DaysCard(month: report.current),
              const SizedBox(height: AppSpacing.sm),
              _AverageCard(month: report.current),
              const SizedBox(height: AppSpacing.sm),
              _MacroCard(report: report),
              const SizedBox(height: AppSpacing.sm),
              _FoodsCard(foods: report.topFoods),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 공통 ---

TextStyle get _bodyStyle => AppTextStyles.small.copyWith(
  color: AppColors.textStrong,
  fontWeight: AppFontWeight.semibold,
  height: AppLineHeight.normal,
);

TextStyle get _subStyle => AppTextStyles.caption.copyWith(
  color: AppColors.textSecondary,
  height: AppLineHeight.normal,
);

TextStyle get _noteStyle =>
    AppTextStyles.caption.copyWith(color: AppColors.textSecondary);

/// 제목 한 줄 + 내용. 흰 면, 모서리 `xl`, 안쪽 여백 `md`.
class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text(
                title,
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.textStrong,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// 범례·찾은 것 앞의 점.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.legendDot,
      height: AppSizes.legendDot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// 숫자(headline 굵게) + 단위(small)를 기준선에 맞춘 한 줄. 칸보다 넓으면 통째로
/// 줄인다.
class _BigValue extends StatelessWidget {
  const _BigValue({required this.number, required this.unit});

  final String number;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: number,
              style: AppTextStyles.headline.copyWith(
                fontWeight: AppFontWeight.bold,
                color: AppColors.textStrong,
              ),
            ),
            TextSpan(
              text: unit,
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

/// 가로 막대 하나를 [parts] 비율로 나눈 조각들(조각 사이 [AppSizes.reportBarGap]).
/// 값이 0인 조각은 그리지 않는다. 읽기 도구에는 나오지 않는다(옆 범례가 읽힌다).
class _SplitBar extends StatelessWidget {
  const _SplitBar(this.parts);

  final List<({int flex, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    final shown = parts.where((p) => p.flex > 0).toList();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSizes.compositionBarHeight / 2),
        child: SizedBox(
          height: AppSizes.compositionBarHeight,
          child: Row(
            children: [
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSizes.reportBarGap),
                Expanded(
                  flex: shown[i].flex,
                  child: ColoredBox(color: shown[i].color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 왼쪽 이름, 오른쪽 값. 읽기 도구에는 "이름 값"을 한 번에 읽힌다.
class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.value,
    this.leading,
    this.semanticsValue,
  });

  final String label;
  final String value;
  final Widget? leading;

  /// 읽기 도구에 넘길 값(단위를 말로 읽힐 때).
  final String? semanticsValue;

  @override
  Widget build(BuildContext context) {
    final leading = this.leading;
    return Semantics(
      container: true,
      label: '$label ${semanticsValue ?? value}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: Row(
          children: [
            if (leading != null) ...[
              leading,
              const SizedBox(width: AppSpacing.xs),
            ],
            Expanded(
              child: Text(
                keepAll(label),
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            // 큰 글자에서 길어지면 오른쪽 반 안에서 줄을 바꾼다.
            Flexible(
              child: Text(
                keepAll(value),
                textAlign: TextAlign.end,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- 1. 불꽃이 한마디 ---

class _CoachCard extends StatelessWidget {
  const _CoachCard({required this.report});

  final FlameReport report;

  @override
  Widget build(BuildContext context) {
    // 점을 본문 첫 줄 가운데에 맞춘다.
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(AppFontSize.small) *
        AppLineHeight.normal;
    final lines = flameReportLines(report);
    return _ReportCard(
      title: '불꽃이 한마디',
      children: [
        // 말풍선을 아래에 맞춰야 꼬리가 불꽃이 눈높이를 가리킨다.
        Semantics(
          container: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const FlameMascot(
                state: FlameState.growing,
                height: AppSizes.reportMascotHeight,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Flexible(child: LightBubble(flameReportBubble(report))),
            ],
          ),
        ),
        for (final line in lines) ...[
          const SizedBox(height: AppSpacing.sm),
          // 줄마다 본문과 보조 줄을 한 번에 읽힌다.
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: lineHeight,
                  child: const Center(child: _Dot(AppColors.brandPrimary)),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        keepAll(line.text),
                        semanticsLabel: line.text,
                        style: _bodyStyle,
                      ),
                      if (line.sub case final sub?) ...[
                        const SizedBox(height: AppSpacing.xxs / 2),
                        Text(
                          keepAll(sub),
                          semanticsLabel: line.subLabel,
                          style: _subStyle,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// --- 2. 기록한 날 ---

class _DaysCard extends StatelessWidget {
  const _DaysCard({required this.month});

  final FlameReportMonth month;

  @override
  Widget build(BuildContext context) {
    final judged = month.judgedDays > 0;
    final groups = <({String label, int days, Color color})>[
      if (judged) ...[
        (label: '목표 근처', days: month.near, color: AppColors.brandPrimary),
        (label: '넘은 날', days: month.over, color: AppColors.statusOver),
        (label: '모자란 날', days: month.under, color: AppColors.brandPrimary45),
      ],
      // 목표 스냅샷이 없는 날(달력의 '기록만' 가운데 목표가 없던 날). 있을 때만
      // 넣어 묶음을 더한 값이 기록한 날과 같다.
      if (month.unjudged > 0)
        (
          label: '목표 없던 날',
          days: month.unjudged,
          color: AppColors.fillPlaceholder,
        ),
    ];
    return _ReportCard(
      title: '기록한 날',
      children: [
        Semantics(
          container: true,
          label: '기록한 날 ${month.recordedDays}일',
          excludeSemantics: true,
          child: _BigValue(number: '${month.recordedDays}', unit: '일'),
        ),
        const SizedBox(height: AppSpacing.sm),
        _SplitBar([for (final g in groups) (flex: g.days, color: g.color)]),
        const SizedBox(height: AppSpacing.xs),
        for (final g in groups)
          _ValueRow(
            leading: _Dot(g.color),
            label: g.label,
            value: '${g.days}일',
          ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          keepAll(
            judged
                ? '목표에서 300kcal 안쪽이면 목표 근처예요'
                : '목표를 정한 뒤 기록한 날부터 나눠 볼 수 있어요',
          ),
          style: _noteStyle,
        ),
      ],
    );
  }
}

// --- 3. 하루 평균 ---

class _AverageCard extends StatelessWidget {
  const _AverageCard({required this.month});

  final FlameReportMonth month;

  @override
  Widget build(BuildContext context) {
    final average = month.average;
    final goal = month.goalKcal;
    final averageKcal = average?.kcal.round() ?? 0;
    return _ReportCard(
      title: '하루 평균',
      children: [
        Semantics(
          container: true,
          label: '하루 평균 $averageKcal 킬로칼로리',
          excludeSemantics: true,
          child: _BigValue(number: withThousands(averageKcal), unit: ' kcal'),
        ),
        if (goal != null) ...[
          const SizedBox(height: AppSpacing.xs),
          _ValueRow(
            // 그 달 안에 목표를 바꿨으면 기록한 날 목표의 평균이다.
            label: month.goalKcalVaried ? '내 목표 평균' : '내 목표',
            value: '${flameReportKcal(goal)}kcal',
            semanticsValue: '${goal.round()} 킬로칼로리',
          ),
          _ValueRow(
            label: '목표와 차이',
            value: flameReportKcalDiff(averageKcal - goal.round()),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Text(keepAll('기록한 날만 평균에 넣어요'), style: _noteStyle),
      ],
    );
  }
}

// --- 4. 탄단지 비율 ---

class _MacroCard extends StatelessWidget {
  const _MacroCard({required this.report});

  final FlameReport report;

  /// 열량 비율로 나눈 세 조각(탄 4, 단 4, 지 9 kcal/g).
  static List<({int flex, Color color})> _parts(
    double carb,
    double protein,
    double fat,
  ) => [
    (flex: (carb * 4 * 10).round(), color: AppColors.macroCarbOnLight),
    (flex: (protein * 4 * 10).round(), color: AppColors.macroProteinOnLight),
    (flex: (fat * 9 * 10).round(), color: AppColors.macroFatOnLight),
  ];

  static String _grams(double carb, double protein, double fat) =>
      '탄 ${carb.round()}g · 단 ${protein.round()}g · 지 ${fat.round()}g';

  @override
  Widget build(BuildContext context) {
    final macros = report.current.macros;
    if (macros == null) {
      return _ReportCard(
        title: '탄단지 비율',
        children: [
          Text(
            keepAll('탄단지가 있는 기록이 없어요'),
            style: AppTextStyles.small.copyWith(color: AppColors.textSecondary),
          ),
        ],
      );
    }
    final goals = report.goals;
    final hasGoal = goals != null && goals.carb + goals.protein + goals.fat > 0;
    final label = AppTextStyles.caption.copyWith(
      color: AppColors.textSecondary,
    );
    TableRow row(
      String name,
      List<({int flex, Color color})> parts,
      String semantics,
    ) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
          child: Semantics(
            container: true,
            label: semantics,
            excludeSemantics: true,
            child: Text(name, style: label),
          ),
        ),
        const SizedBox.shrink(),
        _SplitBar(parts),
      ],
    );
    return _ReportCard(
      title: '탄단지 비율',
      children: [
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FixedColumnWidth(AppSpacing.sm),
            2: FlexColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            row(
              '내 평균',
              _parts(macros.carb, macros.protein, macros.fat),
              '내 평균 ${_grams(macros.carb, macros.protein, macros.fat)}',
            ),
            if (hasGoal)
              row(
                '목표',
                _parts(goals.carb, goals.protein, goals.fat),
                '목표 ${_grams(goals.carb, goals.protein, goals.fat)}',
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        // 범례(내 평균 g). 색 점이 막대 조각을 짚는다.
        ExcludeSemantics(
          child: Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              for (final (name, grams, color) in [
                ('탄', macros.carb, AppColors.macroCarbOnLight),
                ('단', macros.protein, AppColors.macroProteinOnLight),
                ('지', macros.fat, AppColors.macroFatOnLight),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Dot(color),
                    const SizedBox(width: AppSpacing.xxs),
                    Text(
                      '$name ${grams.round()}g',
                      style: AppTextStyles.small.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(keepAll('탄단지가 있는 기록 기준'), style: _noteStyle),
      ],
    );
  }
}

// --- 5. 자주 먹는 음식 ---

class _FoodsCard extends StatelessWidget {
  const _FoodsCard({required this.foods});

  final List<FrequentFood> foods;

  @override
  Widget build(BuildContext context) {
    if (foods.isEmpty) {
      return _ReportCard(
        title: '자주 먹는 음식',
        children: [
          Text(
            keepAll('이름이 있는 음식 기록이 없어요'),
            style: AppTextStyles.small.copyWith(color: AppColors.textSecondary),
          ),
        ],
      );
    }
    final rank = AppTextStyles.small.copyWith(
      color: AppColors.brandPrimary,
      fontWeight: AppFontWeight.bold,
    );
    const cell = EdgeInsets.symmetric(vertical: AppSpacing.xs);
    return _ReportCard(
      title: '자주 먹는 음식',
      children: [
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FixedColumnWidth(AppSpacing.sm),
            2: FlexColumnWidth(),
            3: FixedColumnWidth(AppSpacing.sm),
            4: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (var i = 0; i < foods.length; i++)
              TableRow(
                decoration: i == 0
                    ? null
                    : const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: AppColors.divider),
                        ),
                      ),
                children: [
                  Padding(
                    padding: cell,
                    child: ExcludeSemantics(
                      child: Text('${i + 1}', style: rank),
                    ),
                  ),
                  const SizedBox.shrink(),
                  Padding(
                    padding: cell,
                    child: Semantics(
                      container: true,
                      label: '${i + 1}위 ${foods[i].name} ${foods[i].count}번',
                      excludeSemantics: true,
                      child: Text(
                        keepAll(foods[i].name),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.small.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox.shrink(),
                  Padding(
                    padding: cell,
                    child: ExcludeSemantics(
                      child: Text(
                        '${foods[i].count}번',
                        style: AppTextStyles.small.copyWith(
                          color: AppColors.textStrong,
                          fontWeight: AppFontWeight.semibold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
