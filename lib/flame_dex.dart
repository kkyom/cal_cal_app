import 'package:flutter/foundation.dart';

import 'firestore_service.dart';
import 'flame_status.dart';
import 'widgets/flame_mascot.dart' show FlameCostume;

/// 불꽃이 도감('내가 모은 불꽃이')의 세 묶음. 화면에서 이 순서로 위에서부터 놓는다.
enum FlameBadgeGroup {
  /// 홈 카드의 6상태. 그 상태를 만나면 모인다.
  today,

  /// 기록한 날 수(누적). 연속이 아니라 빠진 날이 있어도 줄지 않는다.
  recordDays,

  /// 철마다 조건이 다른 불꽃이. 이름과 조건은 처음부터 보이고, 모습만 모을 때까지
  /// 물음표로 가린다.
  secret,
}

/// 비밀의 불꽃이. 달성 여부·음식 종류는 보지 않는다.
enum FlameSecret {
  /// 12월에 앱을 열기. 기록하지 않아도 된다.
  santa,

  /// 겨울(12~2월)에 [snowRunDays]일 연속 기록. 그 겨울 안에만 모을 수 있다.
  snow,
}

/// 기록한 날 묶음의 뱃지가 열리는 날 수.
const List<int> flameRecordDayMilestones = [7, 15, 30, 60, 100, 365];

/// 눈 맞은 불꽃이를 만나는 겨울 연속 기록 일수.
const int snowRunDays = 7;

/// 도감 뱃지 하나. [id]는 도감 장부(`users/{uid}/data/flameDex` 문서)의 키라 바꾸지 않는다.
@immutable
class FlameBadge {
  const FlameBadge._(this.id, this.group, {this.state, this.days, this.secret});

  final String id;
  final FlameBadgeGroup group;

  /// [FlameBadgeGroup.today]의 상태.
  final FlameState? state;

  /// [FlameBadgeGroup.recordDays]의 날 수.
  final int? days;

  /// [FlameBadgeGroup.secret]의 종류.
  final FlameSecret? secret;

  static FlameBadge ofState(FlameState state) =>
      all.firstWhere((b) => b.state == state);

  static FlameBadge ofDays(int days) => all.firstWhere((b) => b.days == days);

  static FlameBadge ofSecret(FlameSecret secret) =>
      all.firstWhere((b) => b.secret == secret);

  /// 도감에 놓는 순서 그대로.
  static final List<FlameBadge> all = List.unmodifiable([
    // 하루가 흘러가는 순서. 쉬다 돌아온 날이 마지막이다.
    for (final s in const [
      FlameState.beforeRecord,
      FlameState.started,
      FlameState.growing,
      FlameState.reached,
      FlameState.over,
      FlameState.missedYesterday,
    ])
      FlameBadge._('state_${s.name}', FlameBadgeGroup.today, state: s),
    for (final n in flameRecordDayMilestones)
      FlameBadge._('days_$n', FlameBadgeGroup.recordDays, days: n),
    for (final s in FlameSecret.values)
      FlameBadge._('secret_${s.name}', FlameBadgeGroup.secret, secret: s),
  ]);

  /// 뱃지 이름.
  String get name => switch (group) {
    FlameBadgeGroup.today => switch (state!) {
      FlameState.beforeRecord => '졸린 불꽃이',
      FlameState.started => '막 붙은 불꽃이',
      FlameState.growing => '자라는 불꽃이',
      FlameState.reached => '완성한 불꽃이',
      FlameState.over => '넘친 불꽃이',
      FlameState.missedYesterday => '다시 만난 불꽃이',
    },
    FlameBadgeGroup.recordDays => '$days일째 불꽃이',
    FlameBadgeGroup.secret => switch (secret!) {
      FlameSecret.santa => '산타 불꽃이',
      FlameSecret.snow => '눈 맞은 불꽃이',
    },
  };

  /// 만나는 조건.
  String get condition => switch (group) {
    FlameBadgeGroup.today => switch (state!) {
      FlameState.beforeRecord => '어제 기록하고 오늘 기록하기 전에 만나요',
      FlameState.started => '첫 기록을 하면 만나요',
      FlameState.growing => '먹은 양이 목표의 40%를 넘으면 만나요',
      FlameState.reached => '먹은 양이 목표와 100 kcal 안으로 맞으면 만나요',
      FlameState.over => '목표보다 100 kcal 넘게 먹으면 만나요',
      FlameState.missedYesterday => '하루 넘게 쉬었다가 돌아오면 만나요',
    },
    FlameBadgeGroup.recordDays => '기록한 날이 $days일이 되면 만나요',
    FlameBadgeGroup.secret => switch (secret!) {
      FlameSecret.santa => '12월에 앱을 열면 만나요',
      FlameSecret.snow => '겨울에 $snowRunDays일 연속으로 기록하면 만나요',
    },
  };

  /// 비밀의 불꽃이가 입는 차림. 비밀이 아닌 뱃지는 null 이라 상태 그림을 그린다.
  FlameCostume? get costume => switch (secret) {
    FlameSecret.santa => FlameCostume.santa,
    FlameSecret.snow => FlameCostume.snow,
    null => null,
  };
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

bool _isWinter(DateTime d) => d.month == 12 || d.month <= 2;

/// 연달아 이어진 날이 가장 길었던 길이.
int _longestRun(Iterable<DateTime> days) {
  final sorted = days.toList()..sort();
  var best = 0;
  var run = 0;
  DateTime? prev;
  for (final d in sorted) {
    run = (prev != null && _addDays(prev, 1) == d) ? run + 1 : 1;
    if (run > best) best = run;
    prev = d;
  }
  return best;
}

/// [today]가 든 겨울(12월 1일부터)의 기록한 날. 겨울이 아니면 null.
Set<DateTime>? _thisWinterDays(DateTime today, Set<DateTime> recordedDays) {
  final now = _dateOnly(today);
  if (!_isWinter(now)) return null;
  final start = DateTime(now.month == 12 ? now.year : now.year - 1, 12);
  return {
    for (final d in recordedDays)
      if (!d.isBefore(start) && !d.isAfter(now)) d,
  };
}

/// 이번 겨울에 지금 이어지고 있는 연속 기록이 [snowRunDays]일이 되기까지 남은 날.
/// 하루 빠지면 처음부터 다시 센다(오늘 아직 기록 전인 것은 빠진 것이 아니다).
/// 이번 겨울에 이미 채웠으면 0, 겨울이 아니면 null.
int? snowDaysLeft({
  required DateTime today,
  required Set<DateTime> recordedDays,
}) {
  final days = _thisWinterDays(today, recordedDays);
  if (days == null) return null;
  if (_longestRun(days) >= snowRunDays) return 0;
  return snowRunDays - recordStreak(today: today, hasRecord: days.contains);
}

/// 기록에서 "만난 적이 있다"고 볼 홈 카드 상태.
///
/// - 기록한 날이 마친 상태([recordedDayState], 목표 스냅샷이 없으면 null)와
///   오늘 지금의 상태.
/// - 기록 전(졸린 불꽃이): 전날에 이어 기록한 날, 또는 어제 기록하고 오늘 아직인 날.
/// - 어제 놓침(다시 만난 불꽃이): 전날을 건너뛰고 기록한 날, 또는 오늘도 어제도
///   기록이 없는 날. 그 전에 기록이 하나라도 있어야 한다(막 가입한 사람은 아니다).
///
/// [recordedDays]는 시각을 뗀 날짜다. [today] 뒤의 날은 보지 않는다.
Set<FlameState> flameStatesMet({
  required DateTime today,
  required Set<DateTime> recordedDays,
  required FlameState? Function(DateTime day) recordedDayState,
}) {
  final now = _dateOnly(today);
  final days = recordedDays.where((d) => !d.isAfter(now)).toSet();
  final met = <FlameState>{};
  if (days.isEmpty) return met;
  final first = days.reduce((a, b) => a.isBefore(b) ? a : b);
  // 그날 기록하기 전에 보았을 상태.
  void addWaiting(DateTime day) {
    final yesterday = _addDays(day, -1);
    if (days.contains(yesterday)) {
      met.add(FlameState.beforeRecord);
    } else if (first.isBefore(yesterday)) {
      met.add(FlameState.missedYesterday);
    }
  }

  for (final d in days) {
    final state = recordedDayState(d);
    if (state != null) met.add(state);
    addWaiting(d);
  }
  if (!days.contains(now)) addWaiting(now);
  return met;
}

/// 뱃지마다 조건에 얼마나 가까운지(0~1). 1이면 조건을 채웠다.
///
/// 비밀의 불꽃이는 그 철 안에서만 센다. 산타는 [today]가 12월이면 기록이 없어도
/// 채운 것이고(앱을 연 날이 [today]다), 눈은 [today]가 든 겨울에 지금 이어지고
/// 있는 연속 기록을 센다([snowDaysLeft]와 같은 기준). 철이 아니면 0이다.
/// [anySeason]이면 지난 철까지 모두 본다(도감을 처음 여는 계정의 지난 기록
/// 소급용). 앱을 연 날은 남기지 않으므로, 지난 12월은 기록한 날이 있으면 연
/// 것으로 본다.
Map<String, double> flameDexProgress({
  required DateTime today,
  required Set<DateTime> recordedDays,
  required Set<FlameState> metStates,
  bool anySeason = false,
}) {
  final now = _dateOnly(today);
  final days = recordedDays.where((d) => !d.isAfter(now)).toSet();
  double secret(FlameSecret s) {
    switch (s) {
      case FlameSecret.santa:
        final met =
            now.month == 12 || (anySeason && days.any((d) => d.month == 12));
        return met ? 1 : 0;
      case FlameSecret.snow:
        if (anySeason && _longestRun(days.where(_isWinter)) >= snowRunDays) {
          return 1;
        }
        final left = snowDaysLeft(today: now, recordedDays: days);
        return left == null ? 0 : (snowRunDays - left) / snowRunDays;
    }
  }

  return {
    for (final b in FlameBadge.all)
      b.id: switch (b.group) {
        FlameBadgeGroup.today => metStates.contains(b.state) ? 1.0 : 0.0,
        FlameBadgeGroup.recordDays => (days.length / b.days!).clamp(0.0, 1.0),
        FlameBadgeGroup.secret => secret(b.secret!),
      },
  };
}

/// 도감의 한 칸: 뱃지와 지금 상태.
@immutable
class FlameDexEntry {
  const FlameDexEntry({
    required this.badge,
    required this.progress,
    this.streakDaysLeft,
    this.earnedOn,
    this.isNew = false,
    this.untold = false,
  });

  final FlameBadge badge;

  /// 조건에 가까운 정도(0~1). 모은 뒤에는 쓰지 않는다.
  final double progress;

  /// 연속 기록이 조건인 뱃지(눈 맞은 불꽃이)의 남은 날([snowDaysLeft]). 다른
  /// 뱃지이거나 겨울이 아니면 null.
  final int? streakDaysLeft;

  /// 모은 날. 못 모았으면 null. 한 번 모으면 기록을 지워도 남는다.
  final DateTime? earnedOn;

  /// 모은 뒤 아직 도감을 열어 보지 않았다.
  final bool isNew;

  /// 모았는데 아직 알려 주지 않았다(기록 탭에 들어올 때 새 불꽃이 시트로 알린다).
  /// 시트를 닫아도 [isNew]는 도감을 열 때까지 남는다.
  final bool untold;

  bool get earned => earnedOn != null;
}

/// 도감 전체의 지금 모습.
@immutable
class FlameDexSnapshot {
  const FlameDexSnapshot({required this.entries, required this.recordedDays});

  /// [FlameBadge.all] 순서.
  final List<FlameDexEntry> entries;

  /// 오늘까지 기록한 날 수(누적).
  final int recordedDays;

  int get total => entries.length;
  int get earnedCount => entries.where((e) => e.earned).length;
  int get newCount => entries.where((e) => e.isNew).length;

  /// 아직 알려 주지 않은 새 불꽃이. 귀한 것부터 놓는다: 비밀의 불꽃이 →
  /// 기록한 날(날 수가 큰 것부터) → 오늘의 불꽃이.
  List<FlameDexEntry> get untold {
    int rank(FlameBadge b) => switch (b.group) {
      FlameBadgeGroup.secret => 0,
      FlameBadgeGroup.recordDays => 1,
      FlameBadgeGroup.today => 2,
    };
    // List.sort 는 같은 값의 순서를 지켜 주지 않아, 도감 순서를 끝 기준으로 넣는다.
    final order = [
      for (var i = 0; i < entries.length; i++)
        if (entries[i].untold) i,
    ];
    order.sort((a, b) {
      final x = entries[a].badge;
      final y = entries[b].badge;
      final byGroup = rank(x).compareTo(rank(y));
      if (byGroup != 0) return byGroup;
      final byDays = (y.days ?? 0).compareTo(x.days ?? 0);
      return byDays != 0 ? byDays : a.compareTo(b);
    });
    return [for (final i in order) entries[i]];
  }

  List<FlameDexEntry> of(FlameBadgeGroup group) =>
      [for (final e in entries) if (e.badge.group == group) e];
}

/// 장부([ledger], 뱃지 id → 모은 날·본 적 있는지·알렸는지)에 지금 진행도를 얹는다.
FlameDexSnapshot flameDexSnapshotOf({
  required Map<String, double> progress,
  required Map<String, FlameDexRecord> ledger,
  required int recordedDays,
  int? snowDaysLeft,
}) => FlameDexSnapshot(
  recordedDays: recordedDays,
  entries: [
    for (final b in FlameBadge.all)
      FlameDexEntry(
        badge: b,
        progress: progress[b.id] ?? 0,
        streakDaysLeft: b.secret == FlameSecret.snow ? snowDaysLeft : null,
        earnedOn: ledger[b.id]?.earnedOn,
        isNew: ledger[b.id] != null && !ledger[b.id]!.seen,
        untold: ledger[b.id] != null && !ledger[b.id]!.told,
      ),
  ],
);

/// 조건을 채웠는데 아직 장부에 없는 뱃지.
List<String> flameDexNewlyEarned({
  required Map<String, double> progress,
  required Map<String, FlameDexRecord> ledger,
}) => [
  for (final b in FlameBadge.all)
    if ((progress[b.id] ?? 0) >= 1 && !ledger.containsKey(b.id)) b.id,
];

Map<String, double> _progressNow(DateTime today, {required bool anySeason}) {
  final days = FirestoreService.recordedDays();
  return flameDexProgress(
    today: today,
    recordedDays: days,
    anySeason: anySeason,
    metStates: flameStatesMet(
      today: today,
      recordedDays: days,
      recordedDayState: (day) {
        final goal = FirestoreService.goalKcalSnapshotForDate(day);
        if (goal == null) return null;
        return flameStateFor(
          hasRecord: true,
          intakeKcal: FirestoreService.intakeKcalForDate(day),
          goalKcal: goal,
          yesterdayHasRecord: false,
        );
      },
    ),
  );
}

int _recordedDayCount(DateTime today) {
  final now = _dateOnly(today);
  return FirestoreService.recordedDays().where((d) => !d.isAfter(now)).length;
}

/// 지금 기록과 장부로 그린 도감. 아무것도 저장하지 않는다.
FlameDexSnapshot readFlameDex({DateTime? now}) {
  final today = now ?? DateTime.now();
  return flameDexSnapshotOf(
    progress: _progressNow(today, anySeason: false),
    ledger: FirestoreService.loadFlameDex(),
    recordedDays: _recordedDayCount(today),
    snowDaysLeft: snowDaysLeft(
      today: today,
      recordedDays: FirestoreService.recordedDays(),
    ),
  );
}

/// 새로 조건을 채운 뱃지를 장부에 적는다. 앱을 켰을 때와 기록이 바뀔 때마다
/// 부른다. 이미 적힌 것은 건드리지 않아 여러 번 불러도 같다.
///
/// 장부가 아예 없는 계정(도감이 생기기 전부터 쓰던 사람)은 처음 한 번 지난 철의
/// 비밀의 불꽃이까지 지난 기록으로 채워 준다.
///
/// 기록이 바뀌어 부를 때는 [opened]를 false 로 준다. 산타는 기록이 아니라 앱을
/// 연 것으로 만나므로 그때는 세지 않고, 켜 둔 앱에서는 [meetSantaFlame]이 맡는다.
FlameDexSnapshot syncFlameDex({DateTime? now, bool opened = true}) {
  final today = now ?? DateTime.now();
  final first = !FirestoreService.hasFlameDexLedger();
  final earned = flameDexNewlyEarned(
    progress: _progressNow(today, anySeason: first),
    ledger: FirestoreService.loadFlameDex(),
  );
  if (!first && !opened) earned.remove(_santaId);
  if (first || earned.isNotEmpty) {
    FirestoreService.addFlameDexEarned(earned, on: today);
  }
  return readFlameDex(now: today);
}

final String _santaId =
    FlameBadge.all.firstWhere((b) => b.secret == FlameSecret.santa).id;

/// 켜 둔 앱에서 산타 불꽃이(12월에 앱을 열기)를 만난다. 백그라운드에서 돌아올
/// 때와 기록 탭에 들어올 때 부른다. 새로 만났으면 true.
///
/// 날짜만으로 채워지는 조건이라 다른 기기에서 이미 만났어도 채워진다. 모은 날과
/// 본 표시를 덮지 않게, 적기 전에 장부를 다시 읽는다([refresh], 못 읽으면 다음에).
Future<bool> meetSantaFlame({
  DateTime? now,
  Future<bool> Function() refresh = FirestoreService.refreshFlameDex,
}) async {
  final today = now ?? DateTime.now();
  bool met() => FirestoreService.loadFlameDex().containsKey(_santaId);
  if (today.month != 12 || met()) return false;
  if (!await refresh() || met()) return false;
  FirestoreService.addFlameDexEarned([_santaId], on: today);
  return true;
}
