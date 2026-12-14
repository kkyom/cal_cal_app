import 'package:flutter/material.dart';

import 'flame_status.dart';
import 'month_intake_average.dart';
import 'month_record_summary.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 이번 달에 기록한 날이 이보다 적으면 불꽃이가 아직 지켜보는 중이라고 말한다.
const int recordSummaryReadDays = 7;

const String _watchingCopy = '이번 달도 지켜보는 중이야';

String _readCopy(int month) => '$month월 기록, 내가 읽어 봤어';

/// 달 요약 카드의 불꽃이 한마디. 숫자를 넣지 않는다.
///
/// 임시 문구다: 리포트 화면이 붙는 다음 작업에서 코칭 첫 줄로 바뀐다. 공유
/// 이미지 말풍선(`recordShareBubbleCopy`)과 같은 문구를 쓰지 않는다.
///
/// "지켜보는 중"은 [today]가 든 달(아직 끝나지 않은 달)에만 쓴다. 지난달은
/// 기록한 날이 적어도 끝난 달이라 읽어 봤다고 말한다.
String recordSummaryBubbleCopy(MonthRecordSummary summary, DateTime today) {
  final month = summary.month;
  final ongoing = month.year == today.year && month.month == today.month;
  return ongoing && summary.recordedDays < recordSummaryReadDays
      ? _watchingCopy
      : _readCopy(month.month);
}

/// 말풍선이 자리를 잡는 문구들. 달 이름이 두 자리인 달(10~12월)까지 넣어, 문구와
/// 달이 바뀌어도 말풍선 크기(그래서 카드 높이)가 그대로다.
final List<String> _bubbleReserve = [
  _watchingCopy,
  for (final m in [10, 11, 12]) _readCopy(m),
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

/// 천 단위 쉼표("1,840").
String _withCommas(int n) {
  final digits = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// 기록 탭의 달 요약 카드(구독 전용, Figma 시안 '가').
///
/// 보고 있는 달의 "N월 리포트" 머리줄, 불꽃이 한마디, 기록한 날 수와 기록한 날의
/// 하루 평균 kcal 을 보여 준다. 기록 없는 날은 숫자로 드러내지 않는다(기록 없는 날
/// 수·분모·퍼센트·목표 대비·"0일"을 쓰지 않는다). 종류별 일수는 리포트 화면 몫이다.
///
/// 표시만 하고 기록을 직접 읽지 않는다. 아직 리포트 화면이 없어 누를 수 없고,
/// 그래서 꺾쇠도 그리지 않는다.
///
/// 기록한 날이 없는 달은 머리줄을 그대로 두고 본문 자리에 한 줄
/// ([recordSummaryEmptyCopy])만 둔다. 본문은 보이지 않게 자리만 잡아 두므로, 글자
/// 배율이 달라도 기록 있는 달과 카드 높이가 같다(달을 넘겨도 카드 아래 도감 줄이
/// 카드 때문에 움직이지 않는다).
class RecordSummaryCard extends StatelessWidget {
  const RecordSummaryCard({
    super.key,
    required this.summary,
    required this.average,
    required this.today,
  });

  final MonthRecordSummary summary;

  /// 기록한 날의 하루 평균. null 이면 기록한 날이 없는 달로 그린다.
  final MonthIntakeAverage? average;

  /// 빈 달 문구(이번 달·지난달·앞날의 달)를 고르는 기준.
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final month = summary.month;
    final average = this.average;
    final Widget body;
    if (summary.isEmpty || average == null) {
      final empty = recordSummaryEmptyCopy(month, today);
      body = Stack(
        children: [
          // 기록 있는 달의 본문과 같은 자리를 잡는다. 값은 보이지도 읽히지도 않는다.
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: _SummaryBody(
              copy: _readCopy(month.month),
              recordedDays: 31,
              averageKcal: 9999,
            ),
          ),
          Positioned.fill(
            child: Center(
              child: Text(
                keepAll(empty),
                semanticsLabel: empty,
                textAlign: TextAlign.center,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      body = _SummaryBody(
        copy: recordSummaryBubbleCopy(summary, today),
        recordedDays: summary.recordedDays,
        averageKcal: average.kcal,
      );
    }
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
            Container(
              constraints: const BoxConstraints(
                minHeight: AppSizes.summaryHeaderMinHeight,
              ),
              alignment: AlignmentDirectional.centerStart,
              // 따로 노드를 둬야 아래 말풍선 글자와 합쳐져 제목으로 읽히지 않는다.
              child: Semantics(
                container: true,
                header: true,
                child: Text(
                  '${month.month}월 리포트',
                  style: AppTextStyles.bodyStrong.copyWith(
                    color: AppColors.textStrong,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            body,
          ],
        ),
      ),
    );
  }
}

/// 불꽃이 줄 + 숫자 줄.
class _SummaryBody extends StatelessWidget {
  const _SummaryBody({
    required this.copy,
    required this.recordedDays,
    required this.averageKcal,
  });

  final String copy;
  final int recordedDays;
  final double averageKcal;

  @override
  Widget build(BuildContext context) {
    final kcal = averageKcal.round();
    const label = TextStyle(
      fontSize: AppFontSize.caption,
      color: AppColors.textTertiary,
    );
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
            Flexible(child: LightBubble(copy, reserve: _bubbleReserve)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        // 반반 두 칸. 표로 두어 한쪽 라벨이 큰 글자에서 두 줄이 돼도 값 줄이
        // 나란히 맞는다. 읽기 도구에는 칸마다 라벨과 값을 한 번에 읽힌다.
        Table(
          columnWidths: const {
            0: FlexColumnWidth(),
            1: FixedColumnWidth(AppSpacing.sm),
            2: FlexColumnWidth(),
          },
          children: [
            TableRow(
              children: [
                Semantics(
                  label: '기록한 날 $recordedDays일',
                  excludeSemantics: true,
                  child: Text(keepAll('기록한 날'), style: label),
                ),
                const SizedBox.shrink(),
                Semantics(
                  label: '기록한 날 평균 $kcal 킬로칼로리',
                  excludeSemantics: true,
                  child: Text(keepAll('기록한 날 평균'), style: label),
                ),
              ],
            ),
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs / 2),
                  child: ExcludeSemantics(
                    child: _StatValue(number: '$recordedDays', unit: '일'),
                  ),
                ),
                const SizedBox.shrink(),
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs / 2),
                  child: ExcludeSemantics(
                    child: _StatValue(number: _withCommas(kcal), unit: ' kcal'),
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

/// 숫자(headline 굵게) + 단위(small)를 기준선에 맞춘 한 줄.
///
/// 칸보다 넓으면(360폭에서 글자를 키운 "1,840 kcal") 줄을 바꾸지 않고 통째로
/// 줄인다. 줄 높이는 줄이지 않은 숫자 한 줄로 고정해, 값이 무엇이든 카드 높이가
/// 같다.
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
    return Stack(
      alignment: AlignmentDirectional.bottomStart,
      children: [
        const Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Text('0', style: _number),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.bottomStart,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: number, style: _number),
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
        ),
      ],
    );
  }
}
