import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'flame_status.dart';
import 'number_text.dart';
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
    this.reveal,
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

  /// 기록 직후 연출 중이면 이전 값과 진행값. 비우면 지금 값을 그대로 그린다.
  final FlameCardReveal? reveal;

  @override
  Widget build(BuildContext context) {
    final reveal = this.reveal;
    final morph = reveal?.mascot;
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
                  style: AppTextStyles.bodyStrong.copyWith(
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
            // 불꽃이 몸통은 상자 아래쪽에 그려진다. 가운데로 맞추면 숫자가 몸통보다
            // 위로 떠 보여서, 아래끝을 맞춰 숫자 가운데가 몸통 가운데에 오게 한다.
            crossAxisAlignment: CrossAxisAlignment.end,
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
                    child: morph != null && reveal!.mascotProgress < 1
                        ? FlameMascotMorphView(
                            morph: morph,
                            progress: reveal.mascotProgress,
                            height: AppSizes.flameMascotHeight,
                          )
                        : FlameMascot(
                            state: state,
                            height: AppSizes.flameMascotHeight,
                            overPose: overPose,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: KcalLine(
                  intakeKcal: intakeKcal,
                  goalKcal: goalKcal,
                  fromIntakeKcal: reveal?.fromIntakeKcal,
                  progress: reveal?.kcalProgress ?? 1,
                  leadingWidth: AppSizes.flameBoxWidth + AppSpacing.sm,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _bubble(reveal),
          const SizedBox(height: AppSpacing.lg),
          for (var i = 0; i < macros.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _MacroBarRow(
              macro: macros[i],
              fromGrams: reveal?.fromMacroGrams[i],
              progress: reveal?.macroProgress[i] ?? 1,
            ),
          ],
        ],
      ),
    );
  }

  // 꼬리는 불꽃이 상자 가운데(= 불꽃이 몸통 가운데)를 가리킨다.
  static const double _tailCenterX = AppSizes.flameBoxWidth / 2;

  /// 연출 중에는 바꾸는 시점까지 이전 문구를 두고, 그 뒤 새 문구가 꼬리 끝을
  /// 기준으로 작은 크기에서 튀어나온다.
  Widget _bubble(FlameCardReveal? reveal) {
    final previous = reveal?.fromBubbleText;
    if (reveal == null || previous == null || reveal.bubbleProgress >= 1) {
      return FlameBubble(text: bubbleText, tailCenterX: _tailCenterX);
    }
    if (reveal.bubbleProgress <= 0) {
      return FlameBubble(
        text: previous,
        tailCenterX: _tailCenterX,
        semanticsLabel: bubbleText,
      );
    }
    final t = reveal.bubbleProgress;
    final scale = lerpDouble(
      AppMotion.bubblePopFromScale,
      1,
      AppMotion.grow.transform(t),
    )!;
    return Opacity(
      opacity: AppMotion.fadeIn.transform(t),
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.topLeft,
        origin: const Offset(_tailCenterX, 0),
        child: FlameBubble(text: bubbleText, tailCenterX: _tailCenterX),
      ),
    );
  }
}

/// 기록 직후 연출 중인 카드의 이전 값과 진행값. 진행값은 0(이전 값)~1(지금
/// 값)이고 곡선은 카드가 입힌다. 시간표는 `lib/record_reveal.dart`가 정한다.
@immutable
class FlameCardReveal {
  const FlameCardReveal({
    required this.fromIntakeKcal,
    required this.kcalProgress,
    required this.fromMacroGrams,
    required this.macroProgress,
    this.mascot,
    this.mascotProgress = 1,
    this.fromBubbleText,
    this.bubbleProgress = 1,
  });

  final double fromIntakeKcal;
  final double kcalProgress;

  /// 탄·단·지 순서. 카드의 `macros`와 길이가 같다.
  final List<double> fromMacroGrams;
  final List<double> macroProgress;

  /// 불꽃이 전환. 비우면 지금 상태를 그대로 그린다.
  final FlameMascotMorph? mascot;
  final double mascotProgress;

  /// 바꾸기 전 말풍선 문구. 비우면 지금 문구를 바로 보여 준다.
  final String? fromBubbleText;
  final double bubbleProgress;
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

  MacroProgress _withGrams(double value) => MacroProgress(
    label: label,
    grams: value,
    goalGrams: goalGrams,
    color: color,
  );
}

class _MacroBarRow extends StatelessWidget {
  const _MacroBarRow({required this.macro, this.fromGrams, this.progress = 1});

  final MacroProgress macro;

  /// 기록 직후 연출의 이전 g 값과 진행값(곡선 전).
  final double? fromGrams;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final from = fromGrams;
    final moving = from != null && progress < 1;
    final shown = moving
        ? macro._withGrams(
            lerpDouble(
              from,
              macro.grams,
              AppMotion.settle.transform(progress.clamp(0.0, 1.0)),
            )!,
          )
        : macro;
    // 넘어도 막대는 100% 에서 멈추고 색도 그대로 둔다. 넘음은 불꽃이 모양과
    // 말풍선이 보여 준다(DESIGN_RULES 8절 "불꽃이 말투").
    final ratio = (shown.percent / 100).clamp(0.0, 1.0);
    const radius = BorderRadius.all(
      Radius.circular(AppSizes.macroBarHeight / 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MacroBarLabel(
          macro: shown,
          // 연출 중에는 이전 값과 새 값 중 넓은 쪽으로 줄을 정하고, 읽기
          // 도구에는 새 값만 읽힌다.
          layoutMacros: moving ? [macro._withGrams(from), macro] : null,
          settled: moving ? macro : null,
        ),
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
  const _MacroBarLabel({required this.macro, this.layoutMacros, this.settled});

  final MacroProgress macro;

  /// 한 줄·두 줄을 정할 때 잴 값들. 비우면 [macro]만 잰다.
  final List<MacroProgress>? layoutMacros;

  /// 연출 중이면 끝 값. 읽기 도구는 중간 숫자 대신 이 값을 읽는다.
  final MacroProgress? settled;

  static String _gramsOf(MacroProgress m) =>
      '${m.grams.toStringAsFixed(0)} / ${m.goalGrams.toStringAsFixed(0)}g';

  static String _percentOf(MacroProgress m) =>
      '${m.percent.toStringAsFixed(0)}%';

  // 한 줄 판정에서 라벨과 값 사이에 남길 최소 간격.
  static const double _minGap = AppSpacing.sm;

  static final TextStyle _labelStyle = AppTextStyles.bodyStrong.copyWith(
    color: AppColors.textOnDark,
  );
  static final TextStyle _gramsStyle = AppTextStyles.small.copyWith(
    color: AppColors.textMacroLabel,
    fontWeight: AppFontWeight.semibold,
  );
  static final TextStyle _percentStyle = AppTextStyles.small.copyWith(
    color: AppColors.textOnDark,
    fontWeight: AppFontWeight.bold,
  );

  @override
  Widget build(BuildContext context) {
    final grams = _gramsOf(macro);
    final percent = _percentOf(macro);
    final settled = this.settled;
    final gramsLabel = settled == null ? null : _gramsOf(settled);
    final percentLabel = settled == null ? null : _percentOf(settled);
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
        final valuesW = (layoutMacros ?? [macro])
            .map(
              (m) =>
                  measure(_gramsOf(m), _gramsStyle) +
                  AppSpacing.xs +
                  measure(_percentOf(m), _percentStyle),
            )
            .reduce(math.max);
        final fits =
            measure(macro.label, _labelStyle) + _minGap + valuesW <=
            constraints.maxWidth;
        if (fits) {
          return Row(
            children: [
              Expanded(child: Text(macro.label, style: _labelStyle)),
              Text(grams, semanticsLabel: gramsLabel, style: _gramsStyle),
              const SizedBox(width: AppSpacing.xs),
              Text(percent, semanticsLabel: percentLabel, style: _percentStyle),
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
                  Text(
                    grams,
                    semanticsLabel: gramsLabel,
                    textAlign: TextAlign.end,
                    style: _gramsStyle,
                  ),
                  Text(
                    percent,
                    semanticsLabel: percentLabel,
                    style: _percentStyle,
                  ),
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

/// 먹은 칼로리 숫자를 카드 가운데에 두려면 왼쪽을 얼마나 띄울지. "/ 목표 kcal"은
/// 가운데를 잡을 때 세지 않고 숫자 오른쪽에 붙는다([lineWidth]는 둘을 합친 폭).
/// [leading]은 이 칸 왼쪽에 놓인 것(불꽃이 상자 + 사이)의 폭이다. 목표가 칸
/// 오른쪽 끝을 넘으면 넘는 만큼만 왼쪽으로 당기고, 왼쪽 것과는 겹치지 않는다.
double kcalNumberCenterInset({
  required double numberWidth,
  required double lineWidth,
  required double available,
  required double leading,
}) {
  final centered = (leading + available) / 2 - leading - numberWidth / 2;
  return centered.clamp(0.0, math.max(0.0, available - lineWidth));
}

/// 먹은 kcal(32 굵게) + "/ 목표 kcal"(14). 한 줄이면 글자 기준선을 맞춘다.
class KcalLine extends StatelessWidget {
  const KcalLine({
    super.key,
    required this.intakeKcal,
    required this.goalKcal,
    this.fromIntakeKcal,
    this.progress = 1,
    this.leadingWidth,
  });

  final double intakeKcal;
  final int goalKcal;

  /// 이 줄 왼쪽에 놓인 것의 폭. 주면 먹은 칼로리 숫자를 그 폭까지 합친 전체
  /// (카드 안쪽 폭)의 가운데에 둔다. 두 줄이면 목표는 숫자 가운데 아래에 온다.
  /// 없으면 왼쪽에 붙인다.
  final double? leadingWidth;

  /// 기록 직후 연출의 이전 값. [progress](곡선 전)만큼 [intakeKcal]로 센다.
  final double? fromIntakeKcal;
  final double progress;

  static const double _gap = 6;

  // 셀 때 "/ 목표 kcal"이 좌우로 떨리지 않도록 숫자 폭을 고정한다(멈춰 있을 때도).
  static const TextStyle _intakeStyle = TextStyle(
    fontSize: AppFontSize.hero,
    fontWeight: AppFontWeight.bold,
    color: AppColors.textOnDark,
    height: AppLineHeight.tight,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle _goalStyle = TextStyle(
    fontSize: AppFontSize.small,
    fontWeight: AppFontWeight.bold,
    color: AppColors.textMacroLabel,
  );

  @override
  Widget build(BuildContext context) {
    final from = fromIntakeKcal;
    final moving = from != null && progress < 1;
    final settled = kcalNumber(intakeKcal);
    final intake = moving
        ? kcalNumber(
            lerpDouble(
              from,
              intakeKcal,
              AppMotion.settle.transform(progress.clamp(0.0, 1.0)),
            )!,
          )
        : settled;
    final goal = '/ ${kcalNumber(goalKcal)} kcal';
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
        // 연출 중에는 이전 값과 새 값 중 넓은 쪽으로 줄을 정해, 세는 도중에
        // 목표가 다음 줄로 내려갔다 올라오지 않게 한다.
        final intakeW = moving
            ? math.max(
                measure(kcalNumber(from), _intakeStyle),
                measure(settled, _intakeStyle),
              )
            : measure(intake, _intakeStyle);
        final goalW = measure(goal, _goalStyle);
        final intakeText = Text(
          intake,
          maxLines: 1,
          // 읽기 도구는 세는 중간 숫자 대신 끝 값을 읽는다.
          semanticsLabel: moving ? settled : null,
          style: _intakeStyle,
        );
        final goalText = Text(goal, maxLines: 1, style: _goalStyle);
        final leading = leadingWidth;
        // 세는 중에도 지금 보이는 숫자의 폭으로 가운데를 잡아, 자릿수나 줄 수가
        // 바뀔 때 숫자가 옆으로 튀지 않게 한다. 한 줄에서 목표에 밀려 왼쪽으로
        // 당겨진 만큼만 움직일 수 있다.
        final shownW = moving ? measure(intake, _intakeStyle) : intakeW;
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
              if (leading != null)
                SizedBox(
                  width: kcalNumberCenterInset(
                    numberWidth: shownW,
                    lineWidth: shownW + _gap + goalW,
                    available: constraints.maxWidth,
                    leading: leading,
                  ),
                ),
              intakeText,
              const SizedBox(width: _gap),
              goalText,
            ],
          );
        }
        final numberW = math.min(shownW, constraints.maxWidth);
        final numberInset = leading == null
            ? 0.0
            : kcalNumberCenterInset(
                numberWidth: numberW,
                lineWidth: numberW,
                available: constraints.maxWidth,
                leading: leading,
              );
        final double goalInset = leading == null
            ? 0.0
            : (numberInset + (numberW - goalW) / 2).clamp(
                0.0,
                math.max(0.0, constraints.maxWidth - goalW),
              );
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
              Row(
                children: [
                  SizedBox(width: numberInset),
                  intakeText,
                ],
              ),
            // 목표만으로도 칸을 넘으면 칸 폭 안에서 자른다.
            if (goalW > constraints.maxWidth)
              goalText
            else
              Row(
                children: [
                  SizedBox(width: goalInset),
                  goalText,
                ],
              ),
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
  const FlameBubble({
    super.key,
    required this.text,
    required this.tailCenterX,
    this.semanticsLabel,
  });

  final String text;

  /// 읽기 도구에 읽힐 문구. 연출 중 이전 문구를 보여 줄 때 새 문구를 넘긴다.
  final String? semanticsLabel;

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
            semanticsLabel: semanticsLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textOnDark,
              fontWeight: AppFontWeight.bold,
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
/// 그 날짜로 간다. 오늘은 남색 링, 보고 있는 날은 옅은 남색 원(채움)과 남색
/// 굵은 요일 글자. 둘이 같은 날이면 원 안에 링이 들어간다. 다른 주로 가면
/// 오늘 링은 보이지 않고 보고 있는 날 원만 남는다.
class WeekFlameStrip extends StatelessWidget {
  const WeekFlameStrip({
    super.key,
    required this.days,
    required this.today,
    required this.selected,
    required this.markFor,
    required this.streak,
    required this.onDayTap,
    this.markTransition,
  });

  final List<DateTime> days;
  final DateTime today;
  final DateTime selected;
  final FlameMarkKind Function(DateTime day) markFor;

  /// 연속 기록 일수. 0 이면 머리줄 오른쪽을 비운다.
  final int streak;
  final ValueChanged<DateTime> onDayTap;

  /// 기록 직후 연출에서 바뀌는 그날 칸. "연속 N일"은 바로 바뀐다.
  final FlameMarkTransition? markTransition;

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
                  fontWeight: AppFontWeight.bold,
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
    final change = markTransition;
    final moving = change != null && _same(change.day, day);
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
              // 고른 날은 기록 탭 달력의 고른 날짜와 같은 남색 알약이다.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.brandPrimary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  _weekdays[column],
                  style: AppTextStyles.caption.copyWith(
                    color: isSelected
                        ? AppColors.textOnDark
                        : isToday
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontWeight: isSelected || isToday
                        ? AppFontWeight.bold
                        : AppFontWeight.semibold,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              // 모든 칸이 같은 자리를 잡아, 보고 있는 날을 바꿔도 줄 높이가
              // 그대로다. 오늘 링은 이 원 안쪽에 그대로 그린다.
              Container(
                width: AppSizes.weekDaySelectedDisc,
                height: AppSizes.weekDaySelectedDisc,
                alignment: Alignment.center,
                decoration: isSelected
                    ? const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.brandPrimaryTint,
                      )
                    : null,
                child: FlameMarkRing(
                  kind: kind,
                  isToday: isToday,
                  from: moving ? change.from : null,
                  progress: moving ? change.progress : 1,
                  pop: moving && change.pop,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 주간 줄 한 칸의 불꽃 표시가 바뀌는 중(기록 직후 연출).
@immutable
class FlameMarkTransition {
  const FlameMarkTransition({
    required this.day,
    required this.from,
    required this.progress,
    this.pop = true,
  });

  final DateTime day;

  /// 바뀌기 전 표시. 바뀐 뒤 표시는 주간 줄의 `markFor`가 정한다.
  final FlameMarkKind from;

  /// 0~1(곡선 전).
  final double progress;

  /// 전체 연출이면 넘쳤다 돌아오며 링 안에서 한 번 커진다. 조용한 연출은 false.
  final bool pop;
}

/// Flame Mark 와 그 둘레 34 원. 오늘이면 남색 2px 링을 두른다.
class FlameMarkRing extends StatelessWidget {
  const FlameMarkRing({
    super.key,
    required this.kind,
    required this.isToday,
    this.from,
    this.progress = 1,
    this.pop = false,
  });

  final FlameMarkKind kind;
  final bool isToday;

  /// 기록 직후 연출에서 바뀌기 전 표시와 진행값(곡선 전).
  final FlameMarkKind? from;
  final double progress;
  final bool pop;

  static const double _ringWidth = 2;

  /// 팝이 가장 클 때의 배율. 링 안쪽(34 − 2×2 = 30)을 넘지 않는다.
  static const double _popPeak =
      (AppSizes.flameMarkRing - 2 * _ringWidth) / AppSizes.flameMark;

  @override
  Widget build(BuildContext context) {
    final from = this.from;
    Widget mark = FlameMark(kind: kind, size: AppSizes.flameMark);
    if (from != null && progress < 1) {
      final p = progress.clamp(0.0, 1.0);
      mark = FlameMark(
        kind: kind,
        size: AppSizes.flameMark,
        from: from,
        progress: (pop ? AppMotion.grow : AppMotion.settle).transform(p),
      );
      if (pop) {
        mark = Transform.scale(
          scale: 1 + (_popPeak - 1) * math.sin(math.pi * p),
          child: mark,
        );
      }
    }
    return Container(
      width: AppSizes.flameMarkRing,
      height: AppSizes.flameMarkRing,
      alignment: Alignment.center,
      decoration: isToday
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.brandPrimary,
                width: _ringWidth,
              ),
            )
          : null,
      child: mark,
    );
  }
}
