import 'firestore_service.dart';

/// 대시보드 카드의 불꽃이 6상태.
enum FlameState {
  /// 오늘 기록 0건, 어제는 기록 있음.
  beforeRecord,

  /// 기록 1건 이상, 먹은 양이 목표의 40% 미만.
  started,

  /// 40% 이상, 목표 −100 미만.
  growing,

  /// 목표 ±100 이내. [FirestoreService.achievementForDate]의 good 과 같은 기준.
  reached,

  /// 목표 +100 초과.
  over,

  /// 오늘도 어제도 기록 0건.
  missedYesterday,
}

/// 달성 판정(±100)과 어긋나지 않도록 "넘음 → 달성 → 시작 → 자라는 중" 순으로
/// 본다. 목표가 아주 작아(166 미만) 40% 가 "목표 −100" 보다 커져도 달성이
/// 먼저 잡혀 경계가 꼬이지 않는다.
///
/// [intakeKcal]은 음식별 kcal 합(식사 목록·캘린더 달성 판정과 같은 기준)이다.
FlameState flameStateFor({
  required bool hasRecord,
  required double intakeKcal,
  required double goalKcal,
  required bool yesterdayHasRecord,
}) {
  if (!hasRecord) {
    return yesterdayHasRecord
        ? FlameState.beforeRecord
        : FlameState.missedYesterday;
  }
  if (intakeKcal > goalKcal + 100) return FlameState.over;
  if (intakeKcal >= goalKcal - 100) return FlameState.reached;
  if (intakeKcal < goalKcal * 0.4) return FlameState.started;
  return FlameState.growing;
}

/// 상태마다 돌려 쓰는 말풍선 문구(숫자 없음). 첫 줄이 상태가 바뀐 날 쓰는
/// 후보 1이다. 불꽃이가 하는 말이라 모두 반말이다. 권하는 말은 시키는 꼴("적어봐")
/// 대신 "적어보자"로 쓴다. Figma 문구 후보 표(84:1629)에서 말끝만 바꿨다.
const Map<FlameState, List<String>> flameBubbleCopies = {
  FlameState.beforeRecord: [
    '기록해서 불 좀 붙여줘...',
    '첫 끼를 기록하면 불이 붙어',
    '오늘 첫 기록을 기다리고 있어',
    '한 끼만 적어도 불꽃이 깨어나',
  ],
  FlameState.started: [
    '오, 불 붙었다!',
    '불이 붙었어! 천천히 채워가자',
    '좋은 시작이야. 다음 끼니도 적어보자',
    '오늘 불꽃이 막 피어났어',
  ],
  FlameState.growing: [
    '나 쑥쑥 크는 중이야',
    '불꽃이 잘 자라고 있어',
    '기록할수록 불꽃이 커져',
    '지금처럼 천천히 채워가자',
  ],
  FlameState.reached: [
    '오늘 딱 좋아, 완성!',
    '오늘 불꽃 완성이야',
    '오늘은 딱 알맞게 채웠어',
    '목표만큼 잘 챙겨 먹었어',
  ],
  // 넘음은 11개다. 짧은 감탄·되묻기와, 넘쳐도 받아 주는 말 둘을 둔다(Figma F7-4 104:2164).
  FlameState.over: [
    '헐',
    '진짜 더 먹을 거야?',
    '여기까지 먹었다고?',
    '넘친 기록도 록이다',
    '배부른 불꽃도 불꽃이다',
    '어? 벌써 다 찼는데?',
    '깜짝이야, 벌써 넘었어?',
    '오늘 무슨 날이야?',
    '이 정도면 축제인데?',
    '오늘 좀 달렸구나?',
    '엥, 불꽃이 넘쳤어',
  ],
  FlameState.missedYesterday: [
    '보고 싶었어, 다시 왔네?',
    '다시 만나서 반가워!',
    '오늘 다시 불을 붙여보자',
    '첫 끼부터 같이 시작하자',
  ],
};

/// 앱을 켠 뒤 어떤 날을 처음 볼 때의 문구. [FlameBubbleRotation]이 시작점으로 쓴다.
///
/// [priorRunLength]는 보고 있는 날 바로 전날부터 거꾸로, 하루를 마친 상태가
/// 지금 상태와 같았던 날 수. 상태가 바뀐 날은 0 이라 후보 1이 나온다.
String flameBubbleCopyFor(FlameState state, int priorRunLength) {
  final copies = flameBubbleCopies[state]!;
  return copies[priorRunLength % copies.length];
}

/// 다른 탭에서 홈 탭으로 돌아올 때마다 말풍선 문구를 같은 상태의 다음 후보로
/// 넘긴다.
///
/// - 앱을 켠 뒤 어떤 날을 처음 보면 [flameBubbleCopyFor]처럼 며칠째인지로 고른다.
/// - [markReturned] 뒤 첫 [copyFor]에서 그때 보고 있는 날만 한 칸 넘어간다.
///   끝까지 가면 처음으로 돌아간다. 후보가 둘 이상이라 연달아 같은 문구는 없다.
/// - 그날의 상태가 바뀌었으면(첫 끼 기록 등) 새 상태의 후보 1부터다.
/// - 그 밖의 다시 그리기, 날짜 바꾸기, 홈에서 연 화면·시트 닫기로는 바뀌지
///   않는다. 날마다 마지막 문구를 기억해, 다른 날을 보고 돌아와도 같은 문구다.
class FlameBubbleRotation {
  final Map<DateTime, ({FlameState state, int index})> _byDay = {};
  bool _returned = false;

  /// 다른 탭에 갔다가 홈 탭으로 돌아왔다.
  void markReturned() => _returned = true;

  /// [priorRunLength]는 그날을 처음 볼 때만 부른다(캐시를 최대 90일 거슬러 본다).
  String copyFor({
    required DateTime day,
    required FlameState state,
    required int Function() priorRunLength,
  }) {
    final key = _dateOnly(day);
    final last = _byDay[key];
    final returned = _returned;
    _returned = false;
    final copies = flameBubbleCopies[state]!;
    final int index;
    if (last == null) {
      index = priorRunLength() % copies.length;
    } else if (last.state != state) {
      index = 0;
    } else if (returned) {
      index = (last.index + 1) % copies.length;
    } else {
      index = last.index;
    }
    _byDay[key] = (state: state, index: index);
    return copies[index];
  }
}

/// [previousStates]는 전날부터 거꾸로 늘어놓은 각 날의 상태.
int flamePriorRunLength(
  FlameState current,
  Iterable<FlameState> previousStates,
) {
  var n = 0;
  for (final s in previousStates) {
    if (s != current) break;
    n++;
  }
  return n;
}

/// 연속 기록 일수. 달성과 관계없이 음식을 기록한 날을 센다. 오늘 기록이 없으면
/// 어제부터 세서, 오늘이 끝나기 전에는 연속이 끊기지 않는다.
int recordStreak({
  required DateTime today,
  required bool Function(DateTime day) hasRecord,
}) {
  var day = _dateOnly(today);
  if (!hasRecord(day)) day = _addDays(day, -1);
  var n = 0;
  while (hasRecord(day)) {
    n++;
    day = _addDays(day, -1);
  }
  return n;
}

/// 주간 줄·캘린더 칸의 불꽃 표시.
enum FlameMarkKind {
  /// 목표 달성(±100).
  big,

  /// 목표 근접(±300).
  small,

  /// 기록은 있지만 벗어났거나 목표 스냅샷이 없음.
  ember,

  /// 지난날인데 기록 없음(회색 점).
  empty,

  /// 앞으로 올 날, 또는 아직 기록 없는 오늘(점 없는 원).
  blank,
}

FlameMarkKind flameMarkKindFor({
  required GoalAchievement achievement,
  required bool hasRecord,
  required DateTime day,
  required DateTime today,
}) {
  switch (achievement) {
    case GoalAchievement.good:
      return FlameMarkKind.big;
    case GoalAchievement.warn:
      return FlameMarkKind.small;
    case GoalAchievement.bad:
      return FlameMarkKind.ember;
    case GoalAchievement.none:
      if (hasRecord) return FlameMarkKind.ember;
      return _dateOnly(day).isBefore(_dateOnly(today))
          ? FlameMarkKind.empty
          : FlameMarkKind.blank;
  }
}

/// [day]가 든 주의 일~토 7일.
List<DateTime> sundayWeekOf(DateTime day) {
  final d = _dateOnly(day);
  final sunday = _addDays(d, -(d.weekday % 7));
  return [for (var i = 0; i < 7; i++) _addDays(sunday, i)];
}

// --- 캐시에서 읽는 도우미 (Firestore 추가 읽기 없음) ---

/// 그날 하루를 마친 상태. [goalKcal]은 저장 당시 스냅샷이 없을 때 쓰는 목표.
FlameState flameStateOfDay(DateTime day, {required double goalKcal}) {
  return flameStateFor(
    hasRecord: FirestoreService.hasRecordForDate(day),
    intakeKcal: FirestoreService.intakeKcalForDate(day),
    goalKcal: FirestoreService.goalKcalSnapshotForDate(day) ?? goalKcal,
    yesterdayHasRecord: FirestoreService.hasRecordForDate(_addDays(day, -1)),
  );
}

/// [day] 전날부터 거꾸로 같은 상태가 이어진 날 수. 기록이 하나도 없는 먼 과거로
/// 끝없이 가지 않도록 [maxDays]에서 멈춘다(문구 순환은 후보 수로 나눈 나머지만 쓴다).
int flamePriorRunLengthFromCache(
  DateTime day,
  FlameState current, {
  required double goalKcal,
  int maxDays = 90,
}) {
  Iterable<FlameState> previous() sync* {
    for (var i = 1; i <= maxDays; i++) {
      yield flameStateOfDay(_addDays(day, -i), goalKcal: goalKcal);
    }
  }

  return flamePriorRunLength(current, previous());
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// 서머타임이 있는 지역에서도 날짜가 밀리지 않도록 Duration 대신 day 를 더한다.
DateTime _addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);
