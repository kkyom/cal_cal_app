import 'flame_status.dart';

/// 한 달 기록 요약: 날짜별 불꽃 표시와 종류별 일수.
///
/// 기록 탭의 공유 이미지가 쓴다. 기록한 날만 담는다. 기록 없는 날은 지난날과
/// 앞날을 가리지 않고 빠지고, 그 수와 달의 날 수 대비 비율은 내지 않는다(남에게
/// 보이는 숫자가 성적표처럼 읽히지 않게 한다).
class MonthRecordSummary {
  MonthRecordSummary._(this.month, Map<int, FlameMarkKind> marks)
    : marks = Map.unmodifiable(marks);

  /// [month]가 든 달을 [markKindFor]로 읽어 만든다. [today] 뒤의 날은 미리 적어
  /// 둔 기록이 있어도 세지 않는다(달력이 앞날에 표시를 두지 않는 것과 같다).
  factory MonthRecordSummary.of(
    DateTime month, {
    required FlameMarkKind Function(DateTime day) markKindFor,
    required DateTime today,
  }) {
    final first = DateTime(month.year, month.month);
    final last = DateTime(today.year, today.month, today.day);
    final marks = <int, FlameMarkKind>{};
    final days = DateTime(first.year, first.month + 1, 0).day;
    for (var d = 1; d <= days; d++) {
      final day = DateTime(first.year, first.month, d);
      if (day.isAfter(last)) break;
      final kind = markKindFor(day);
      if (_recorded.contains(kind)) marks[d] = kind;
    }
    return MonthRecordSummary._(first, marks);
  }

  static const _recorded = {
    FlameMarkKind.big,
    FlameMarkKind.small,
    FlameMarkKind.ember,
  };

  /// 그 달 1일.
  final DateTime month;

  /// 기록한 날(1~31) → 표시. 달성·근접·기록만 셋 중 하나다.
  final Map<int, FlameMarkKind> marks;

  int _count(FlameMarkKind kind) => marks.values.where((k) => k == kind).length;

  /// 달성(±100)한 날 수.
  int get achievedDays => _count(FlameMarkKind.big);

  /// 근접(±300)한 날 수.
  int get nearDays => _count(FlameMarkKind.small);

  /// 기록은 했지만 벗어났거나 목표가 없던 날 수.
  int get recordedOnlyDays => _count(FlameMarkKind.ember);

  /// 기록한 날 수(위 셋의 합).
  int get recordedDays => marks.length;

  bool get isEmpty => marks.isEmpty;

  /// 일요일부터 시작하는 주 단위 날짜. 그 달이 아닌 칸은 null 이다. 달에 따라
  /// 4~6주다.
  List<List<int?>> get weeks {
    final days = DateTime(month.year, month.month + 1, 0).day;
    // weekday(월=1..일=7)를 0(일)~6(토)로 바꾼다.
    final leading = month.weekday % 7;
    final cells = <int?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= days; d++) d,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return [for (var i = 0; i < cells.length; i += 7) cells.sublist(i, i + 7)];
  }
}
