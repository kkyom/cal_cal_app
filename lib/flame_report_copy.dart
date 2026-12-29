import 'flame_report.dart';
import 'home_meal_list.dart' show withObjectParticle;
import 'number_text.dart';

/// 불꽃이 리포트의 문구 조립(숫자 넣기)을 한곳에 둔다. 계산은 `flame_report.dart`,
/// 그리기는 `flame_report_screen.dart`와 달 요약 카드다.

/// 아무 규칙도 안 걸린 달의 말풍선(달 요약 카드의 기존 문구).
String flameReportReadCopy(int month) => '$month월 기록, 내가 읽어봤어';

/// 기록한 날이 [recordSummaryReadDays]보다 적은 달의 리포트 말풍선.
const String flameReportLowDataBubble = '조금만 더 모아줘';

/// 리포트 화면의 말풍선.
String flameReportBubble(FlameReport report) {
  if (report.isLowData) return flameReportLowDataBubble;
  return report.bubbleRule?.bubble ?? flameReportReadCopy(report.month.month);
}

/// 달 요약 카드의 말풍선으로 쓸 코칭 첫 줄. 기록이 적은 달이나 아무 규칙도 안
/// 걸린 달은 null 이라 카드가 기존 문구를 쓴다.
String? flameReportCardBubble(FlameReport report) =>
    report.isLowData ? null : report.bubbleRule?.bubble;

/// 찾은 것 한 줄: 본문(존댓말)과 그 아래 보조 줄. 카드의 결론 한 줄도 같은 꼴을
/// 쓴다(보조 줄 없이).
class FlameReportLine {
  const FlameReportLine(this.text, [this.sub, this.accent]);

  final String text;
  final String? sub;

  /// [text] 안에서 핵심이 되는 말 하나. 크게 보일 때 이 말만 색으로 짚는다.
  final String? accent;

  /// 읽기 도구에 넘길 본문.
  String get textLabel => text
      .replaceAll('\u00A0', ' ')
      .replaceAll(' kcal', ' 킬로칼로리');

  /// 읽기 도구에 넘길 보조 줄. 화살표(→)를 "에서"로 읽히고, 줄바꿈에서는 쉬어
  /// 읽힌다.
  String? get subLabel => sub?.replaceAll(' → ', '에서 ').replaceAll('\n', ', ');
}

/// 한마디 카드에 보이는 줄 수의 최대.
const int flameReportMaxLines = 3;

/// 리포트 한마디 카드의 줄들. 기록이 적은 달은 안내 한 줄이다. 그 밖에는 걸린
/// 규칙의 줄을 먼저 놓고, [flameReportMaxLines]에 모자라면 규칙과 상관없이 그 달
/// 기록에서 읽은 것([flameReportFacts])으로 채운다. 걸린 규칙이 없는 달에도
/// 리포트가 비어 보이지 않게 하려는 것이다.
List<FlameReportLine> flameReportLines(FlameReport report) {
  if (report.isLowData) {
    return [
      FlameReportLine(
        '$recordSummaryReadDays일 이상 기록하면 불꽃이가 찾은 것을 알려줘요',
        '지금은 ${report.current.recordedDays}일이에요',
      ),
    ];
  }
  final lines = [
    for (final rule in report.findings) flameReportLine(report, rule),
  ];
  for (final fact in flameReportFacts(report)) {
    if (lines.length >= flameReportMaxLines) break;
    lines.add(fact);
  }
  if (lines.isEmpty) {
    return const [FlameReportLine('기록이 더 쌓이면 찾은 것을 알려줄게요')];
  }
  return lines;
}

/// 무료 미리보기의 한마디 카드에서 가린 줄의 주제들. 주제가 겹치면 한 줄로
/// 합친다(순서는 찾은 것 순서).
List<FlameReportTopic> flameReportHiddenTopics(FlameReport report) =>
    {for (final rule in report.hiddenFindings) rule.topic}.toList();

/// 무료 미리보기의 한마디 카드 맨 아래 줄. [count]는 가린 찾은 것의 수다.
String flameReportMoreFound(int count) => '$count개 더 찾았어요';

/// 규칙에 걸리지 않아도 그 달 기록에서 읽어 줄 수 있는 것. 잘잘못을 가리지 않고
/// 있는 그대로 말한다. 같은 내용을 이미 말한 규칙이 [FlameReport.findings]에
/// 있으면 그 줄은 뺀다.
List<FlameReportLine> flameReportFacts(FlameReport report) {
  final m = report.current;
  final said = report.findings.toSet();
  final top = m.foods.isEmpty ? null : m.foods.first;
  final weekday = m.weekdayKcal;
  final weekend = m.weekendKcal;
  final weekGap = weekday == null || weekend == null
      ? null
      : weekend.round() - weekday.round();
  return [
    if (top != null && !said.contains(FlameReportRule.oneFood))
      FlameReportLine(
        '${withObjectParticle(top.name)} 가장 자주 먹었어요',
        '${top.count}번 기록했어요',
        top.name,
      ),
    if (m.longestStreak >= 2 && !said.contains(FlameReportRule.longStreak))
      FlameReportLine(
        '가장 길게 ${m.longestStreak}일을 이어서 기록했어요',
        null,
        '${m.longestStreak}일',
      ),
    if (weekGap != null &&
        weekGap != 0 &&
        !said.contains(FlameReportRule.weekendSteady) &&
        !said.contains(FlameReportRule.weekendOver))
      FlameReportLine(
        '주말에 평일보다 하루 ${withThousands(weekGap.abs())} kcal '
            '${weekGap > 0 ? '더' : '덜'} 먹었어요',
        '평일은 ${flameReportKcal(weekday!)} kcal, '
            '주말은 ${flameReportKcal(weekend!)} kcal이에요',
        '주말',
      ),
  ];
}

/// 단백질이 모자란 줄의 보조 줄. 한 번으로 채워지는 음식이 있으면 그 음식을, 많이
/// 모자라면 세 끼에 나눠 챙길 양(올림)과 한 번 분량을 견줄 음식을, 그 밖에는 한
/// 번에 채울 수 있는 만큼을 말한다. 할 말이 없으면 null.
String? _proteinLowSub(FlameReport report) {
  final shortfall = report.proteinShortfall ?? 0;
  final food = report.proteinSuggestion;
  final grams = food?.protein.round() ?? 0;
  if (food != null && grams >= shortfall) return '${food.name} 한 번이면 채워져요';
  if (shortfall >= FlameReportThresholds.proteinSplitMinGrams) {
    final perMeal = '세 끼에 ${(shortfall / 3).ceil()}g씩 더 챙겨보세요';
    return food == null ? perMeal : '$perMeal\n${food.name} 한 번이 ${grams}g이에요';
  }
  return food == null ? null : '${food.name} 한 번에 ${grams}g 채울 수 있어요';
}

/// 규칙 하나의 본문·보조 줄.
FlameReportLine flameReportLine(FlameReport report, FlameReportRule rule) {
  final m = report.current;
  final p = report.previous;
  final month = m.month.month;
  final previousMonth = p.month.month;
  final macros = m.macros;
  final goals = report.goals;
  switch (rule) {
    case FlameReportRule.proteinLow:
      return FlameReportLine(
        '단백질이 목표보다 하루 ${report.proteinShortfall ?? 0}g 모자라요',
        _proteinLowSub(report),
        '단백질',
      );
    case FlameReportRule.underMany:
      return const FlameReportLine(
        '목표보다 한참 적게 먹은 날이 많아요',
        '한 끼를 거르지 않는 것부터 해보세요',
        '한참 적게',
      );
    case FlameReportRule.weekendOver:
      return FlameReportLine(
        '주말에는 목표를 넘는 날이 많아요',
        '주말 ${m.weekendDays}일 가운데 ${m.weekendOver}일을 넘었어요',
        '주말',
      );
    case FlameReportRule.fatHigh:
      final over = goals == null || macros == null
          ? 0
          : macros.fat.round() - goals.fat.round();
      return FlameReportLine(
        '지방이 목표보다 하루 ${over}g 많아요',
        '튀긴 것 대신 구운 것을 골라보세요',
        '지방',
      );
    case FlameReportRule.carbHigh:
      final over = goals == null || macros == null
          ? 0
          : macros.carb.round() - goals.carb.round();
      return FlameReportLine(
        '탄수화물이 목표보다 하루 ${over}g 많아요',
        '탄수화물 많은 음식을 조금 덜어보세요',
        '탄수화물',
      );
    case FlameReportRule.oneFood:
      final top = m.foods.isEmpty ? null : m.foods.first;
      return FlameReportLine(
        top == null
            ? '한 음식을 자주 먹었어요'
            // 이름이 길면 '28번 먹었어요'가 통째로 다음 줄로 내려간다.
            : '${withObjectParticle(top.name)} ${top.count}번\u00A0먹었어요',
        '다른 음식도 섞어보세요',
        top?.name ?? '한 음식',
      );
    case FlameReportRule.nearMost:
      return const FlameReportLine(
        '기록한 날 대부분이 목표 근처였어요',
        '지금처럼만 이어가면 돼요',
        '목표 근처',
      );
    case FlameReportRule.longStreak:
      return FlameReportLine(
        '${m.longestStreak}일을 이어서 기록했어요',
        report.isOngoing ? '이번 달 가장 긴 기록이에요' : '$month월 가장 긴 기록이에요',
        '${m.longestStreak}일',
      );
    case FlameReportRule.proteinGood:
      return FlameReportLine(
        // 이 규칙은 위로 끝이 없다. 탄단지 카드가 '많아요'라고 할 만큼 넘었으면
        // 두 카드의 말이 어긋나지 않게 말을 바꾼다.
        macros != null &&
                goals != null &&
                macros.protein >
                    goals.protein * (1 + FlameReportThresholds.macroNearRatio)
            ? '단백질을 목표보다 많이 먹었어요'
            : '단백질을 목표만큼 먹었어요',
        '하루 평균 ${withThousands((macros?.protein ?? 0).round())}g이에요',
        '단백질',
      );
    case FlameReportRule.weekendSteady:
      final diff = ((m.weekendKcal ?? 0) - (m.weekdayKcal ?? 0)).round();
      return FlameReportLine(
        '평일과 주말이 비슷했어요',
        diff == 0
            ? '주말 평균이 평일과 같아요'
            : '주말 평균이 평일보다 ${withThousands(diff.abs())} kcal '
                  '${diff > 0 ? '많아요' : '적어요'}',
        '평일과 주말',
      );
    case FlameReportRule.moreDays:
      return FlameReportLine(
        '기록한 날이 지난달보다 ${m.recordedDays - p.recordedDays}일 늘었어요',
        // '11월 1일 → 12월 10일'로 쓰면 날 수가 아니라 날짜로 읽힌다.
        '$previousMonth월에는 ${p.recordedDays}일, '
            '$month월에는 ${m.recordedDays}일 기록했어요',
        '기록한 날',
      );
    case FlameReportRule.moreNear:
      return FlameReportLine(
        '목표 근처인 날이 ${m.near - p.near}일 늘었어요',
        '$previousMonth월에는 ${p.near}일, $month월에는 ${m.near}일이에요',
        '목표 근처',
      );
    case FlameReportRule.proteinUp:
      final before = (p.macros?.protein ?? 0).round();
      final now = (macros?.protein ?? 0).round();
      return FlameReportLine(
        '단백질이 지난달보다 하루 ${now - before}g 늘었어요',
        '$previousMonth월 ${before}g → $month월 ${now}g',
        '단백질',
      );
  }
}

// --- 카드의 결론 한 줄 ---
//
// 많고 적음만 말하고 잘잘못은 가리지 않는다. 핵심이 되는 말(accent)은 두 줄로
// 갈리면 형광펜도 갈리므로 줄바꿈 없는 띄어쓰기로 묶는다.

/// 지난달과 비교: 기록한 날 수의 차이. 진행 중인 달은 지난달 전체와 견주므로,
/// 남은 날로 따라잡을 수 있으면 모자란 날 대신 며칠 더 기록하면 되는지 말한다.
/// 지난달 기록이 없으면 null(첫 기준 안내가 대신한다).
FlameReportLine? flameReportCompareHeadline(FlameReport report) {
  final c = report.comparison;
  if (c.kind == FlameReportCompareKind.firstMonth) return null;
  final diff = c.days.current - c.days.previous;
  final days = diff.abs();
  if (diff == 0) {
    final same = '똑같이\u00A0${c.days.current}일';
    return FlameReportLine('지난달과 $same 기록했어요', null, same);
  }
  if (diff < 0 && days <= report.daysLeft) {
    final more = '$days일\u00A0더';
    return FlameReportLine('$more 기록하면 지난달과 같아요', null, more);
  }
  final gap = '$days일\u00A0${diff > 0 ? '더' : '적게'}';
  return FlameReportLine('지난달보다 $gap 기록했어요', null, gap);
}

/// 하루 평균: 목표와의 차이. [diff]는 반올림한 평균 − 반올림한 목표이고, 달 안에
/// 목표를 바꿨으면([varied]) 그 달 목표의 평균과 견준다.
FlameReportLine flameReportAverageHeadline(int diff, {required bool varied}) {
  final goal = varied ? '목표 평균' : '목표';
  if (diff == 0) {
    final same = varied ? '목표 평균과\u00A0같아요' : '목표와\u00A0같아요';
    return FlameReportLine(same, null, same);
  }
  final gap =
      '${withThousands(diff.abs())}\u00A0kcal\u00A0'
      '${diff > 0 ? '많아요' : '적어요'}';
  return FlameReportLine('$goal보다 $gap', null, gap);
}

/// 탄단지 비율: 목표에서 가장 많이 벗어난 것 하나. 목표가 없으면 null.
FlameReportLine? flameReportMacroHeadline(FlameReport report) {
  final gap = report.macroGap;
  if (gap == null) return null;
  final macro = gap.macro;
  if (macro == null) {
    return const FlameReportLine('셋 다 목표에 가까웠어요', null, '가까웠어요');
  }
  final name = switch (macro) {
    ReportMacro.carb => '탄수화물이',
    ReportMacro.protein => '단백질이',
    ReportMacro.fat => '지방이',
  };
  final tail = gap.grams > 0
      ? '많아요'
      : macro == ReportMacro.protein
      ? '모자라요'
      : '적어요';
  final amount = '${withThousands(gap.grams.abs())}g\u00A0$tail';
  return FlameReportLine('$name 하루 $amount', null, amount);
}

/// "1,840 kcal"처럼 쓰는 kcal 숫자(반올림, 천 단위 쉼표).
String flameReportKcal(double kcal) => withThousands(kcal.round());

const List<String> _weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

/// "12월 5일 (토)". 가장 많이·적게 먹은 날 타일의 날짜 줄.
String flameReportDate(DateTime date) =>
    '${date.month}월 ${date.day}일 (${_weekdayNames[date.weekday - 1]})';

/// 날마다 막대를 눌렀을 때 뜨는 꼬리표: 날짜("9일 (수)")와 그 옆에 굵게 놓는
/// 값("1,960 kcal"). 가운데점으로 가르지 않고 굵기로 가른다.
({String date, String value}) flameReportDayTag(ReportDayKcal day) => (
  date: '${day.date.day}일 (${_weekdayNames[day.date.weekday - 1]})',
  value: '${flameReportKcal(day.kcal)} kcal',
);

// --- 카드 제목 ---

const String flameReportCompareTitle = '지난달과 비교';
const String flameReportAverageTitle = '하루 평균';
const String flameReportMacroTitle = '탄단지 비율';
const String flameReportFoodsTitle = '자주 먹는 음식';

// --- 무료 미리보기의 잠긴 카드 ---

/// 미리보기 아래 고정 버튼.
const String flameReportUnlockLabel = '구독하고 전체 보기';

/// 잠긴 카드의 설명 한 줄. 끝난 달의 리포트에서는 '이번 달' 대신 달 이름을 쓴다.
String flameReportCompareNote(DateTime month, {required bool ongoing}) {
  if (ongoing) return '지난달과 이번 달을 나란히 봐요';
  final previous = DateTime(month.year, month.month - 1).month;
  return '$previous월과 ${month.month}월을 나란히 봐요';
}

const String flameReportAverageNote = '많이 먹은 날과 적게 먹은 날을 찾아줘요';
const String flameReportMacroNote = '목표와 얼마나 다른지 한눈에 봐요';

String flameReportFoodsNote(DateTime month, {required bool ongoing}) =>
    '${ongoing ? '이번 달' : '${month.month}월'} 가장 자주 먹은 음식을 알려줘요';

// --- 지난달과 비교 ---

/// 지난달 기록이 하루도 없을 때의 안내(제목, 본문).
const String flameReportFirstMonthTitle = '이번 달이 첫 기준이에요';
const String flameReportFirstMonthBody = '다음 달 리포트부터\n이번 달과 나란히 비교해드려요';

/// 기록한 날·목표 근처의 차이("2일 더", "1일 적게"). [diff]는 이번 달 − 지난달.
String flameReportCompareDays(int diff) =>
    diff == 0 ? '같아요' : '${diff.abs()}일 ${diff > 0 ? '더' : '적게'}';

/// 하루 평균의 차이("120 kcal 적게"). 많고 적음만 말하고 좋고 나쁨은 가르지 않는다.
String flameReportCompareKcal(int diff) => diff == 0
    ? '같아요'
    : '${withThousands(diff.abs())} kcal ${diff > 0 ? '더' : '적게'}';

/// [flameReportCompareKcal]의 읽기 도구용. 막대 값처럼 '킬로칼로리'로 읽힌다.
String flameReportCompareKcalSpoken(int diff) => diff == 0
    ? '같아요'
    : '${diff.abs()} 킬로칼로리 ${diff > 0 ? '더' : '적게'}';
