import 'package:flutter/material.dart';

import 'flame_status.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 홈의 대시보드 카드(Figma `F/Dashboard Card 다 (혼합형)` 78:3272).
///
/// 밤색 면 위에 머리줄(라벨 + 목표 수정) → 불꽃이 + 먹은/목표 kcal → 말풍선 →
/// 탄단지 막대 순으로 둔다. 이 카드 위 색은 모두 "어두운 면 전용" 토큰이다.
class FlameDashboardCard extends StatelessWidget {
  const FlameDashboardCard({
    super.key,
    required this.headerLabel,
    required this.state,
    required this.bubbleText,
    required this.intakeKcal,
    required this.goalKcal,
    required this.macros,
    required this.onEditGoal,
    this.overPose,
  });

  final String headerLabel;
  final FlameState state;
  final String bubbleText;
  final double intakeKcal;
  final int goalKcal;
  final List<MacroProgress> macros;
  final VoidCallback onEditGoal;

  /// 목표 넘음 모양. 비우면 앱을 켤 때 정한 모양([FlameOverPose.session]).
  final FlameOverPose? overPose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: AppColors.flameNight,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  headerLabel,
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textMacroLabel,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onEditGoal,
                icon: const Icon(Icons.tune, size: AppSizes.iconSm),
                label: const Text('목표 수정'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textOnDark,
                  backgroundColor: AppColors.navyRaised,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  // 보이는 알약은 36, 탭 영역은 기본 padded 48 을 그대로 둔다.
                  minimumSize: const Size(AppSizes.minTouch, 36),
                  textStyle: AppTextStyles.small.copyWith(
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: AppSizes.flameBoxWidth,
                height: AppSizes.flameBoxHeight,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top:
                          (AppSizes.flameBoxHeight -
                              AppSizes.flameMascotHeight) /
                          2,
                    ),
                    child: FlameMascot(
                      state: state,
                      height: AppSizes.flameMascotHeight,
                      overPose: overPose,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: KcalLine(intakeKcal: intakeKcal, goalKcal: goalKcal),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FlameBubble(
            text: bubbleText,
            // 꼬리는 불꽃이 상자 가운데(= 불꽃이 몸통 가운데)를 가리킨다.
            tailCenterX: AppSizes.flameBoxWidth / 2,
          ),
          const SizedBox(height: AppSpacing.lg),
          for (var i = 0; i < macros.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _MacroBarRow(macro: macros[i]),
          ],
        ],
      ),
    );
  }
}

/// 탄단지 한 줄의 값. [color]는 어두운 면용(`macro*OnDark`)이다.
class MacroProgress {
  const MacroProgress({
    required this.label,
    required this.grams,
    required this.goalGrams,
    required this.color,
  });

  final String label;
  final double grams;
  final double goalGrams;
  final Color color;

  double get percent => goalGrams == 0 ? 0 : grams / goalGrams * 100;
}

class _MacroBarRow extends StatelessWidget {
  const _MacroBarRow({required this.macro});

  final MacroProgress macro;

  @override
  Widget build(BuildContext context) {
    // 넘어도 막대는 100% 에서 멈추고 색도 그대로 둔다. 넘음은 불꽃이 모양과
    // 말풍선이 보여 준다(DESIGN_RULES 8절 "불꽃이 말투").
    final ratio = (macro.percent / 100).clamp(0.0, 1.0);
    const radius = BorderRadius.all(
      Radius.circular(AppSizes.macroBarHeight / 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MacroBarLabel(macro: macro),
        const SizedBox(height: AppSpacing.xs),
        Container(
          height: AppSizes.macroBarHeight,
          decoration: const BoxDecoration(
            color: AppColors.macroTrack,
            borderRadius: radius,
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: ratio,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: macro.color,
                borderRadius: radius,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 탄단지 라벨과 값("150 / 329g 46%"). 한 줄에 들어가면 라벨 왼쪽·값 오른쪽
/// 으로 두고, 모자라면 값 묶음을 다음 줄 오른쪽으로 내린다. 숫자는 자르거나
/// 줄이지 않는다(잘린 g 값은 틀린 정보가 되고, 글자 최소 크기 규칙이 있다).
class _MacroBarLabel extends StatelessWidget {
  const _MacroBarLabel({required this.macro});

  final MacroProgress macro;

  // 한 줄 판정에서 라벨과 값 사이에 남길 최소 간격.
  static const double _minGap = AppSpacing.sm;

  static final TextStyle _labelStyle = AppTextStyles.body.copyWith(
    color: AppColors.textOnDark,
  );
  static final TextStyle _gramsStyle = AppTextStyles.small.copyWith(
    color: AppColors.textMacroLabel,
  );
  static final TextStyle _percentStyle = AppTextStyles.small.copyWith(
    color: AppColors.textOnDark,
    fontWeight: AppFontWeight.bold,
  );

  @override
  Widget build(BuildContext context) {
    final grams =
        '${macro.grams.toStringAsFixed(0)} / '
        '${macro.goalGrams.toStringAsFixed(0)}g';
    final percent = '${macro.percent.toStringAsFixed(0)}%';
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    double measure(String s, TextStyle style) {
      final p = TextPainter(
        text: TextSpan(text: s, style: base.merge(style)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final valuesW =
            measure(grams, _gramsStyle) +
            AppSpacing.xs +
            measure(percent, _percentStyle);
        final fits =
            measure(macro.label, _labelStyle) + _minGap + valuesW <=
            constraints.maxWidth;
        if (fits) {
          return Row(
            children: [
              Expanded(child: Text(macro.label, style: _labelStyle)),
              Text(grams, style: _gramsStyle),
              const SizedBox(width: AppSpacing.xs),
              Text(percent, style: _percentStyle),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(macro.label, style: _labelStyle),
            Align(
              alignment: Alignment.centerRight,
              // 값 묶음만으로도 폭을 넘는 극단에서는 % 가 한 줄 더 내려가고,
              // g 값도 띄어쓰기에서 접힌다. 어느 경우에도 오른쪽에 붙인다.
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                children: [
                  Text(grams, textAlign: TextAlign.end, style: _gramsStyle),
                  Text(percent, style: _percentStyle),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// "/ 목표 kcal"을 먹은 칼로리 옆에 한 줄로 둘 수 있는지. 먹은 칼로리 글자는
/// 줄이지 않고, 넘칠 때만 목표를 아래 줄로 내린다.
bool kcalFitsOneLine({
  required double intakeWidth,
  required double goalWidth,
  required double gap,
  required double available,
}) => intakeWidth + gap + goalWidth <= available;

/// 먹은 kcal(32 굵게) + "/ 목표 kcal"(14). 한 줄이면 글자 기준선을 맞춘다.
class KcalLine extends StatelessWidget {
  const KcalLine({super.key, required this.intakeKcal, required this.goalKcal});

  final double intakeKcal;
  final int goalKcal;

  static const double _gap = 6;

  static const TextStyle _intakeStyle = TextStyle(
    fontSize: AppFontSize.hero,
    fontWeight: AppFontWeight.bold,
    color: AppColors.textOnDark,
    height: AppLineHeight.tight,
  );

  static const TextStyle _goalStyle = TextStyle(
    fontSize: AppFontSize.small,
    fontWeight: AppFontWeight.bold,
    color: AppColors.textMacroLabel,
  );

  @override
  Widget build(BuildContext context) {
    final intake = intakeKcal.toStringAsFixed(0);
    final goal = '/ $goalKcal kcal';
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    double measure(String s, TextStyle style) {
      final p = TextPainter(
        text: TextSpan(text: s, style: base.merge(style)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final intakeW = measure(intake, _intakeStyle);
        final goalW = measure(goal, _goalStyle);
        final intakeText = Text(intake, maxLines: 1, style: _intakeStyle);
        final goalText = Text(goal, maxLines: 1, style: _goalStyle);
        if (kcalFitsOneLine(
          intakeWidth: intakeW,
          goalWidth: goalW,
          gap: _gap,
          available: constraints.maxWidth,
        )) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              intakeText,
              const SizedBox(width: _gap),
              goalText,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 먹은 칼로리만으로도 칸을 넘는 극단(7자리 이상·아주 큰 글자)에서만 줄인다.
            if (intakeW > constraints.maxWidth)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: intakeText,
              )
            else
              intakeText,
            goalText,
          ],
        );
      },
    );
  }
}

/// 불꽃이 아래 말풍선. 몸통과 위쪽 꼬리를 한 path 로 칠해 이음새가 없다.
/// 문구는 한 줄로 두고 길면 말줄임한다. "헐"처럼 최소 폭보다 짧은 문구가
/// 왼쪽에 붙어 오른쪽이 비어 보이지 않도록 가운데 정렬한다(긴 문구는 폭이
/// 글자에 맞춰져 정렬과 관계없이 같다).
class FlameBubble extends StatelessWidget {
  const FlameBubble({super.key, required this.text, required this.tailCenterX});

  final String text;

  /// 말풍선 왼쪽 끝에서 꼬리 가운데까지 거리.
  final double tailCenterX;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: AppSizes.bubbleMinWidth),
      child: CustomPaint(
        painter: _BubblePainter(tailCenterX: tailCenterX),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textOnDark,
              fontWeight: AppFontWeight.semibold,
            ),
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.tailCenterX});

  final double tailCenterX;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 14.0;
    const tw = AppSizes.bubbleTailWidth;
    const th = AppSizes.bubbleTailHeight;
    // 폭이 좁아도 꼬리가 둥근 모서리 밖으로 나가지 않게 한다.
    final cx = tailCenterX.clamp(r + tw / 2, size.width - r - tw / 2);
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(r)),
      );
    // 꼬리는 몸통에 1px 겹쳐 그려 합친다.
    final tail = Path()
      ..moveTo(cx - tw / 2, 1)
      ..lineTo(cx, 1 - th)
      ..lineTo(cx + tw / 2, 1)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.union, body, tail),
      Paint()..color = AppColors.navyRaised,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) =>
      oldDelegate.tailCenterX != tailCenterX;
}

/// 카드 위 "이번 주" 줄(Figma `F/Week Strip` 57:1749). 일~토 7칸, 칸을 누르면
/// 그 날짜로 간다. 오늘은 링, 보고 있는 날은 남색 굵은 요일 글자.
class WeekFlameStrip extends StatelessWidget {
  const WeekFlameStrip({
    super.key,
    required this.days,
    required this.today,
    required this.selected,
    required this.markFor,
    required this.streak,
    required this.onDayTap,
  });

  final List<DateTime> days;
  final DateTime today;
  final DateTime selected;
  final FlameMarkKind Function(DateTime day) markFor;

  /// 연속 기록 일수. 0 이면 머리줄 오른쪽을 비운다.
  final int streak;
  final ValueChanged<DateTime> onDayTap;

  static const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  static bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _markMeaning(FlameMarkKind k) => switch (k) {
    FlameMarkKind.big => '목표 달성',
    FlameMarkKind.small => '목표 근접',
    FlameMarkKind.ember => '기록함',
    FlameMarkKind.empty => '기록 없음',
    FlameMarkKind.blank => '',
  };

  @override
  Widget build(BuildContext context) {
    final isThisWeek = days.any((d) => _same(d, today));
    final first = days.first;
    final last = days.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isThisWeek
                    ? '이번 주'
                    : '${first.month}.${first.day} – ${last.month}.${last.day}',
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (streak > 0) ...[
              const FlameMark(
                kind: FlameMarkKind.big,
                size: AppSizes.flameMarkSmall,
              ),
              const SizedBox(width: 6),
              Text(
                '연속 $streak일',
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Row(
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(child: _dayCell(days[i], i)),
          ],
        ),
      ],
    );
  }

  Widget _dayCell(DateTime day, int column) {
    final isToday = _same(day, today);
    final isSelected = _same(day, selected);
    final kind = markFor(day);
    final meaning = _markMeaning(kind);
    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${day.month}월 ${day.day}일 ${_weekdays[column]}요일'
          '${isToday ? ', 오늘' : ''}${meaning.isEmpty ? '' : ', $meaning'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onDayTap(day),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.weekDayCellMinHeight,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _weekdays[column],
                style: AppTextStyles.caption.copyWith(
                  color: isSelected
                      ? AppColors.brandPrimary
                      : isToday
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontWeight: isSelected || isToday
                      ? AppFontWeight.bold
                      : AppFontWeight.regular,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              FlameMarkRing(kind: kind, isToday: isToday),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flame Mark 와 그 둘레 34 원. 오늘이면 남색 2px 링을 두른다.
class FlameMarkRing extends StatelessWidget {
  const FlameMarkRing({super.key, required this.kind, required this.isToday});

  final FlameMarkKind kind;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.flameMarkRing,
      height: AppSizes.flameMarkRing,
      alignment: Alignment.center,
      decoration: isToday
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.brandPrimary, width: 2),
            )
          : null,
      child: FlameMark(kind: kind, size: AppSizes.flameMark),
    );
  }
}
