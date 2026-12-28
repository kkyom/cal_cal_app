import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'flame_report.dart';
import 'flame_report_copy.dart';
import 'flame_status.dart';
import 'month_intake_average.dart';
import 'month_record_summary.dart';
import 'number_text.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

// 이번 달에 기록한 날이 이보다 적으면 불꽃이가 아직 지켜보는 중이라고 말한다.
// 리포트 계산(`flame_report.dart`)과 같은 값을 쓰려고 거기 두고 여기서 내보낸다.
export 'flame_report.dart' show recordSummaryReadDays;

const String _watchingCopy = '이번 달도 지켜보는 중이야';

/// [month]가 [today]가 든 달(아직 끝나지 않은 달)인지.
bool _isOngoing(DateTime month, DateTime today) =>
    month.year == today.year && month.month == today.month;

/// 리포트 규칙이 하나도 안 걸렸거나 기록이 적은 달의 불꽃이 한마디. 숫자를
/// 넣지 않는다. 그 밖의 달은 리포트의 말풍선(`flameReportCardBubble`)을 쓴다.
/// 공유 이미지 말풍선(`recordShareBubbleCopy`)과 같은 문구를 쓰지 않는다.
///
/// "지켜보는 중"은 [today]가 든 달(아직 끝나지 않은 달)에만 쓴다. 지난달은
/// 기록한 날이 적어도 끝난 달이라 읽어 봤다고 말한다.
String recordSummaryBubbleCopy(MonthRecordSummary summary, DateTime today) {
  final month = summary.month;
  return _isOngoing(month, today) && summary.recordedDays < recordSummaryReadDays
      ? _watchingCopy
      : flameReportReadCopy(month.month);
}

/// 말풍선이 자리를 잡는 문구들. 달 이름이 두 자리인 달(10~12월)과 리포트 규칙의
/// 말풍선을 모두 넣어, 문구와 달이 바뀌어도 말풍선 크기(그래서 카드 높이)가
/// 그대로다. 가장 넓은 것은 '전보다 단백질 장작이 늘었어'다.
final List<String> recordSummaryBubbleReserve = [
  _watchingCopy,
  for (final m in [10, 11, 12]) flameReportReadCopy(m),
  for (final rule in FlameReportRule.values) rule.bubble,
];

/// 기록한 날이 없는 달의 카드 본문 한 줄. [month]가 [today]의 달보다 뒤면 앞날의
/// 달, 같으면 이번 달, 앞이면 지난달이다.
String recordSummaryEmptyCopy(DateTime month, DateTime today) {
  final m = month.year * 12 + month.month;
  final t = today.year * 12 + today.month;
  if (m > t) return '아직 오지 않은 달이에요';
  if (m == t) return '첫 기록을 남기면 여기에 모여요';
  return '이 달은 모인 기록이 없어요';
}

/// 무료 사용자가 이번 달 리포트 미리보기를 열려면 더 기록해야 하는 날 수.
///
/// [today]가 든 달이 아니거나, 아직 첫 기록이 없거나, 이미 [recordSummaryReadDays]를
/// 채웠으면 null 이다. 이 달에 남은 날(오늘을 아직 기록하지 않았으면 오늘 포함)로
/// 채울 수 없을 때도 지키지 못할 말을 하지 않으려고 null 이다.
int? recordSummaryDaysToPreview(MonthRecordSummary summary, DateTime today) {
  if (summary.isEmpty || !_isOngoing(summary.month, today)) return null;
  final needed = recordSummaryReadDays - summary.recordedDays;
  if (needed <= 0) return null;
  final lastDay = DateTime(today.year, today.month + 1, 0).day;
  final todayOpen = summary.marks.containsKey(today.day) ? 0 : 1;
  final available = lastDay - today.day + todayOpen;
  return needed <= available ? needed : null;
}

/// 남은 날 안내 한 줄에서 강조하는 앞말과 나머지. 열리는 것은 리포트 전체가 아니라
/// 미리보기라 그렇게 적는다.
String _remainingLead(int days) => '$days일 더';
const String _remainingRest = ' 기록하면 미리보기가 열려요';

/// 잠긴 카드에 두는 남은 날 안내.
String recordSummaryRemainingCopy(int days) =>
    '${_remainingLead(days)}$_remainingRest';

/// 기록 탭의 달 요약 카드(구독 전용, Figma 시안 '가').
///
/// 보고 있는 달의 "N월 리포트" 머리줄, 불꽃이 한마디, 기록한 날 수와 기록한 날의
/// 하루 평균 kcal 을 보여 준다. 기록 없는 날은 숫자로 드러내지 않는다(기록 없는 날
/// 수·분모·퍼센트·목표 대비·"0일"을 쓰지 않는다). 종류별 일수는 리포트 화면 몫이다.
///
/// 표시만 하고 기록을 직접 읽지 않는다. 기록 탭이 불꽃이 리포트를 계산해 말풍선
/// 문구([bubbleCopy], 코칭 첫 줄)와 누르기([onTap], 리포트 화면 열기)를 넘긴다.
/// [onTap]이 있으면 머리줄 오른쪽에 꺾쇠를 두고 카드 전체를 누를 수 있다. 기록한
/// 날이 없는 달은 리포트가 없어 [onTap]이 있어도 누를 수 없다.
///
/// 기록한 날이 없는 달은 머리줄을 그대로 두고 본문 자리에 한 줄
/// ([recordSummaryEmptyCopy])만 둔다. 본문은 보이지 않게 자리만 잡아 두므로, 글자
/// 배율이 달라도 기록 있는 달과 카드 높이가 같다(달을 넘겨도 카드 아래 도감 줄이
/// 카드 때문에 움직이지 않는다).
///
/// [locked]면 무료 사용자에게 보이는 잠긴 카드다(Figma 33절 라): 꺾쇠 자리에
/// '구독 전용' 꼬리표, 숫자 자리에 회색 막대를 두고 값은 그리지도 읽히지도 않는다.
/// 이번 달만 기록한 날 수를 보이고, 남은 날로 7일을 채울 수 있으면
/// ([recordSummaryDaysToPreview]) 숫자 줄 대신 기록한 날과 남은 날 안내
/// ([recordSummaryRemainingCopy])를 둔다(Figma 57절). 평균은 이번 달도 가린다.
/// 말풍선은 [recordSummaryBubbleCopy], 빈 달은 구독자 빈 카드와 같은 문구다. 빈
/// 달이어도 카드 어디를 누르든 [onTap](구독 화면)이 불린다.
///
/// [preview]면 무료 사용자가 리포트 미리보기를 여는 카드다(Figma 55절 가): 말풍선과
/// 기록한 날은 구독자 카드와 같고 평균만 회색 막대로 가린다. 꺾쇠 앞에 '미리보기'
/// 꼬리표를 둔다. [locked]와 함께 쓰지 않는다.
class RecordSummaryCard extends StatelessWidget {
  const RecordSummaryCard({
    super.key,
    required this.summary,
    required this.average,
    required this.today,
    this.bubbleCopy,
    this.onTap,
    this.locked = false,
    this.preview = false,
  }) : assert(!locked || !preview);

  final MonthRecordSummary summary;

  /// 기록한 날의 하루 평균. null 이면 기록한 날이 없는 달로 그린다.
  final MonthIntakeAverage? average;

  /// 빈 달 문구(이번 달·지난달·앞날의 달)를 고르는 기준.
  final DateTime today;

  /// 말풍선 문구(리포트 코칭 첫 줄). null 이면 [recordSummaryBubbleCopy]를 쓴다.
  /// [recordSummaryBubbleReserve]에 든 문구여야 카드 높이가 그대로다.
  final String? bubbleCopy;

  /// 리포트 화면을 연다. null 이면 누를 수 없고 꺾쇠도 없다. [locked]면 구독
  /// 화면을 연다.
  final VoidCallback? onTap;

  /// 구독 전에 보이는 잠긴 카드인지.
  final bool locked;

  /// 무료 사용자가 리포트 미리보기를 여는 카드인지.
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final month = summary.month;
    final average = this.average;
    final empty = summary.isEmpty || average == null;
    final onTap = empty && !locked ? null : this.onTap;
    final Widget body;
    if (empty) {
      final emptyCopy = recordSummaryEmptyCopy(month, today);
      body = Stack(
        children: [
          // 기록 있는 달의 본문과 같은 자리를 잡는다. 값은 보이지도 읽히지도 않는다.
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: _SummaryBody(
              copy: flameReportReadCopy(month.month),
              recordedDays: 31,
              averageKcal: 9999,
            ),
          ),
          Positioned.fill(
            child: Center(
              child: Text(
                keepAll(emptyCopy),
                semanticsLabel: emptyCopy,
                textAlign: TextAlign.center,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
            ),
          ),
        ],
      );
    } else if (locked) {
      // 가리는 값은 넘기지 않는다(막대만 그린다).
      final ongoing = _isOngoing(month, today);
      body = _SummaryBody(
        copy: recordSummaryBubbleCopy(summary, today),
        recordedDays: ongoing ? summary.recordedDays : 31,
        averageKcal: 9999,
        hideDays: !ongoing,
        hideAverage: true,
        daysToPreview: recordSummaryDaysToPreview(summary, today),
      );
    } else {
      body = _SummaryBody(
        copy: bubbleCopy ?? recordSummaryBubbleCopy(summary, today),
        recordedDays: summary.recordedDays,
        // 미리보기에는 평균 값을 넘기지 않는다(막대만 그린다).
        averageKcal: preview ? 9999 : average.kcal,
        hideAverage: preview,
      );
    }
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(
              minHeight: AppSizes.summaryHeaderMinHeight,
            ),
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              children: [
                Expanded(
                  // 따로 노드를 둬야 아래 말풍선 글자와 합쳐져 제목으로 읽히지 않는다.
                  child: Semantics(
                    container: true,
                    header: true,
                    child: Text(
                      '${month.month}월 리포트',
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.textStrong,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                  ),
                ),
                // 꺾쇠(24)는 머리줄 최소 높이(24)를 넘지 않아 카드 높이가 그대로다.
                if (locked)
                  const _HeadTag('구독 전용', icon: LucideIcons.lock)
                else if (onTap != null) ...[
                  if (preview) ...[
                    const _HeadTag('미리보기'),
                    const SizedBox(width: AppSpacing.xxs),
                  ],
                  const Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconNav,
                    color: AppColors.textTertiary,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          body,
        ],
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      child: Material(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

/// 머리줄 오른쪽 꼬리표: 잠긴 카드의 '구독 전용'(자물쇠 + 글자), 미리보기 카드의
/// '미리보기'. 따로 노드를 둬야 말풍선 글자와 합쳐져 읽히지 않는다.
class _HeadTag extends StatelessWidget {
  const _HeadTag(this.label, {this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs / 2,
        ),
        decoration: BoxDecoration(
          color: AppColors.brandPrimaryTint,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppSizes.iconXs, color: AppColors.brandPrimary),
              const SizedBox(width: AppSpacing.xxs),
            ],
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.brandPrimary,
                fontWeight: AppFontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 불꽃이 줄 + 숫자 줄. [hideDays]·[hideAverage]면 그 숫자 대신 회색 막대를 두고
/// 라벨만 읽힌다. [daysToPreview]가 있으면 숫자 줄 자리에 기록한 날과 남은 날 안내를
/// 둔다.
class _SummaryBody extends StatelessWidget {
  const _SummaryBody({
    required this.copy,
    required this.recordedDays,
    required this.averageKcal,
    this.hideDays = false,
    this.hideAverage = false,
    this.daysToPreview,
  });

  final String copy;
  final int recordedDays;
  final double averageKcal;
  final bool hideDays;
  final bool hideAverage;
  final int? daysToPreview;

  static const TextStyle _label = TextStyle(
    fontSize: AppFontSize.caption,
    fontWeight: AppFontWeight.semibold,
    color: AppColors.textTertiary,
  );

  @override
  Widget build(BuildContext context) {
    final daysToPreview = this.daysToPreview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 말풍선을 아래에 맞춰야 꼬리가 불꽃이 눈높이를 가리킨다.
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const FlameMascot(
              state: FlameState.growing,
              height: AppSizes.summaryMascotHeight,
            ),
            const SizedBox(width: AppSpacing.xxs),
            Flexible(
              child: LightBubble(copy, reserve: recordSummaryBubbleReserve),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (daysToPreview == null)
          _stats()
        else
          // 숫자 줄은 보이지 않게 자리만 잡아, 글자 배율이 달라도 다른 달과 카드
          // 높이가 같다.
          Stack(
            children: [
              Visibility(
                visible: false,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: _stats(),
              ),
              Positioned.fill(child: _remaining(daysToPreview)),
            ],
          ),
      ],
    );
  }

  /// 기록한 날과 남은 날 안내 두 줄.
  Widget _remaining(int days) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          child: Text('기록한 날 $recordedDays일', style: _label, maxLines: 1),
        ),
        const SizedBox(height: AppSpacing.xxs / 2),
        Semantics(
          container: true,
          label: recordSummaryRemainingCopy(days),
          excludeSemantics: true,
          child: _ValueLine(
            alignment: AlignmentDirectional.centerStart,
            child: _FitLine(
              TextSpan(
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
                children: [
                  TextSpan(
                    text: _remainingLead(days),
                    style: const TextStyle(color: AppColors.brandPrimary),
                  ),
                  const TextSpan(text: _remainingRest),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 기록한 날과 평균. 반반 두 칸이다. 표로 두어 한쪽 라벨이 큰 글자에서 두 줄이
  /// 돼도 값 줄이 나란히 맞는다. 읽기 도구에는 칸마다 라벨과 값을 한 번에 읽힌다.
  Widget _stats() {
    final kcal = averageKcal.round();
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(),
        1: FixedColumnWidth(AppSpacing.sm),
        2: FlexColumnWidth(),
      },
      children: [
        TableRow(
          children: [
            Semantics(
              label: hideDays ? '기록한 날' : '기록한 날 $recordedDays일',
              excludeSemantics: true,
              child: Text(keepAll('기록한 날'), style: _label),
            ),
            const SizedBox.shrink(),
            Semantics(
              label: hideAverage ? '기록한 날 평균' : '기록한 날 평균 $kcal 킬로칼로리',
              excludeSemantics: true,
              child: Text(keepAll('기록한 날 평균'), style: _label),
            ),
          ],
        ),
        TableRow(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs / 2),
              child: ExcludeSemantics(
                child: hideDays
                    ? const _LockedValue()
                    : _StatValue(number: '$recordedDays', unit: '일'),
              ),
            ),
            const SizedBox.shrink(),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs / 2),
              child: ExcludeSemantics(
                child: hideAverage
                    ? const _LockedValue()
                    : _StatValue(number: withThousands(kcal), unit: ' kcal'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 값 한 줄 자리. 줄 높이를 보이지 않는 숫자 한 줄로 고정해, 안에 무엇을 두든 카드
/// 높이가 같다.
class _ValueLine extends StatelessWidget {
  const _ValueLine({required this.alignment, required this.child});

  final AlignmentDirectional alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: alignment,
      children: [
        const Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Text('0', style: _StatValue._number),
        ),
        child,
      ],
    );
  }
}

/// 칸보다 넓으면 줄을 바꾸지 않고 통째로 줄이는 한 줄.
class _FitLine extends StatelessWidget {
  const _FitLine(this.span);

  final TextSpan span;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.bottomStart,
      child: Text.rich(
        span,
        style: const TextStyle(fontWeight: AppFontWeight.semibold),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

/// 잠긴 카드의 값 자리. 값 한 줄과 같은 높이에 회색 막대만 둔다.
class _LockedValue extends StatelessWidget {
  const _LockedValue();

  @override
  Widget build(BuildContext context) {
    return _ValueLine(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        width: AppSizes.summaryLockedBarWidth,
        height: AppSizes.skeletonTitleHeight,
        decoration: BoxDecoration(
          color: AppColors.skeletonFill,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
      ),
    );
  }
}

/// 숫자(headline 굵게) + 단위(small)를 기준선에 맞춘 한 줄.
///
/// 칸보다 넓으면(360폭에서 글자를 키운 "1,840 kcal") 줄을 바꾸지 않고 통째로
/// 줄인다. 줄 높이는 그대로라([_ValueLine]) 값이 무엇이든 카드 높이가 같다.
class _StatValue extends StatelessWidget {
  const _StatValue({required this.number, required this.unit});

  final String number;
  final String unit;

  static const TextStyle _number = TextStyle(
    fontSize: AppFontSize.headline,
    fontWeight: AppFontWeight.bold,
    color: AppColors.textStrong,
  );

  @override
  Widget build(BuildContext context) {
    return _ValueLine(
      alignment: AlignmentDirectional.bottomStart,
      child: _FitLine(
        TextSpan(
          children: [
            TextSpan(text: number, style: _number),
            TextSpan(
              text: unit,
              style: const TextStyle(
                fontSize: AppFontSize.small,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
