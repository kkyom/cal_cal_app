import 'package:cal_cal_app/calendar_tab_screen.dart';
import 'package:cal_cal_app/firestore_service.dart';
import 'package:cal_cal_app/flame_dex.dart';
import 'package:cal_cal_app/flame_dex_screen.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 불꽃이 도감: 조건 판정(순수 함수), 장부 저장, 도감 화면.

DateTime _d(int y, int m, int d) => DateTime(y, m, d);

/// [from]부터 [count]일.
Set<DateTime> _run(DateTime from, int count) => {
  for (var i = 0; i < count; i++) DateTime(from.year, from.month, from.day + i),
};

Map<String, double> _progress(
  DateTime today,
  Set<DateTime> days, {
  Set<FlameState> met = const {},
  bool anySeason = false,
}) => flameDexProgress(
  today: today,
  recordedDays: days,
  metStates: met,
  anySeason: anySeason,
);

String _id(FlameSecret s) => FlameBadge.ofSecret(s).id;

void _record(DateTime day, {double kcal = 500, double? goal = 2000}) {
  FirestoreService.saveMealsForDate(day, [
    MealEntry(
      id: 'l',
      name: '점심',
      isFixed: true,
      foods: [
        FoodRecord(name: '밥', carb: 0, protein: 0, fat: 0, kcalOverride: kcal),
      ],
    ),
  ], goalKcal: goal);
}

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

/// 뱃지 [earned]를 모은(그중 [fresh]는 아직 안 보았고 알리지도 않은) 도감.
FlameDexSnapshot _dex({
  Set<String> earned = const {},
  Set<String> fresh = const {},
  int recordedDays = 0,
  int? snowDaysLeft,
  Map<String, double> progress = const {},
}) => flameDexSnapshotOf(
  snowDaysLeft: snowDaysLeft,
  progress: progress,
  recordedDays: recordedDays,
  ledger: {
    for (final id in earned)
      id: (
        earnedOn: _d(2026, 12, 14),
        seen: !fresh.contains(id),
        told: !fresh.contains(id),
      ),
  },
);

void main() {
  group('뱃지 목록', () {
    test('오늘의 6 · 기록한 날 6 · 비밀 2, id 는 겹치지 않는다', () {
      int count(FlameBadgeGroup g) =>
          FlameBadge.all.where((b) => b.group == g).length;
      expect(count(FlameBadgeGroup.today), 6);
      expect(count(FlameBadgeGroup.recordDays), 6);
      expect(count(FlameBadgeGroup.secret), 2);
      expect(FlameBadge.all.map((b) => b.id).toSet().length, 14);
      expect(flameRecordDayMilestones, [7, 15, 30, 60, 100, 365]);
      // 묶음 순서대로 놓인다.
      expect(
        FlameBadge.all.map((b) => b.group.index).toList(),
        [...FlameBadge.all.map((b) => b.group.index)]..sort(),
      );
    });
  });

  group('기록한 날', () {
    test('누적 날 수로 열리고, 빠진 날이 있어도 센다', () {
      final today = _d(2026, 12, 20);
      // 7일을 띄엄띄엄 기록.
      final days = {for (var i = 0; i < 7; i++) _d(2026, 12, 2 + i * 2)};
      final p = _progress(today, days);
      expect(p[FlameBadge.ofDays(7).id], 1);
      expect(p[FlameBadge.ofDays(15).id], closeTo(7 / 15, 1e-9));
      expect(p[FlameBadge.ofDays(365).id], closeTo(7 / 365, 1e-9));
    });

    test('오늘 뒤에 적어 둔 날은 세지 않는다', () {
      final today = _d(2026, 12, 6);
      final p = _progress(today, _run(_d(2026, 12, 1), 10));
      expect(p[FlameBadge.ofDays(7).id], closeTo(6 / 7, 1e-9));
    });
  });

  group('오늘의 불꽃이', () {
    Set<FlameState> met(
      DateTime today,
      Set<DateTime> days, {
      FlameState? dayState,
    }) => flameStatesMet(
      today: today,
      recordedDays: days,
      recordedDayState: (_) => dayState,
    );

    test('기록이 없으면 아무것도 만나지 않는다', () {
      expect(met(_d(2026, 12, 14), {}), isEmpty);
    });

    test('기록한 날이 마친 상태를 만난다', () {
      expect(
        met(_d(2026, 12, 14), {_d(2026, 12, 14)}, dayState: FlameState.over),
        {FlameState.over},
      );
    });

    test('이틀 이어 기록하면 졸린 불꽃이, 하루 넘게 쉬다 오면 다시 만난 불꽃이', () {
      final today = _d(2026, 12, 14);
      expect(met(today, {_d(2026, 12, 13), _d(2026, 12, 14)}), {
        FlameState.beforeRecord,
      });
      expect(met(today, {_d(2026, 12, 10), _d(2026, 12, 14)}), {
        FlameState.missedYesterday,
      });
    });

    test('오늘 기록 전: 어제 기록이 있으면 졸린, 없으면 다시 만난 불꽃이', () {
      expect(met(_d(2026, 12, 14), {_d(2026, 12, 13)}), {
        FlameState.beforeRecord,
      });
      expect(met(_d(2026, 12, 14), {_d(2026, 12, 10)}), {
        FlameState.missedYesterday,
      });
    });

    test('만난 상태만 진행 1이다', () {
      final p = _progress(
        _d(2026, 12, 14),
        {_d(2026, 12, 14)},
        met: {FlameState.started},
      );
      expect(p[FlameBadge.ofState(FlameState.started).id], 1);
      expect(p[FlameBadge.ofState(FlameState.reached).id], 0);
    });
  });

  group('비밀의 불꽃이', () {
    test('산타: 12월에 앱을 열면, 기록이 없어도', () {
      for (final day in [1, 23, 31]) {
        expect(
          _progress(_d(2026, 12, day), const {})[_id(FlameSecret.santa)],
          1,
          reason: '12월 $day일',
        );
      }
      // 12월이 아니면 지난 12월 기록이 있어도 닫혀 있다.
      final december = {_d(2026, 12, 25)};
      for (final today in [_d(2026, 11, 30), _d(2027, 1, 1)]) {
        expect(_progress(today, december)[_id(FlameSecret.santa)], 0);
      }
    });

    test('눈: 겨울에 7일 연속, 해를 넘겨도 이어진다', () {
      final run = _run(_d(2026, 12, 28), 7); // 12/28 ~ 1/3
      expect(_progress(_d(2027, 1, 3), run)[_id(FlameSecret.snow)], 1);
      expect(
        _progress(_d(2027, 1, 2), run)[_id(FlameSecret.snow)],
        closeTo(6 / 7, 1e-9),
      );
    });

    test('눈: 지금 이어지는 연속만 세고, 하루 빠지면 처음부터', () {
      final days = {..._run(_d(2026, 12, 1), 5), ..._run(_d(2026, 12, 7), 2)};
      // 12/7·12/8 기록. 9일은 아직 기록 전이라 이어져 있고, 10일이면 끊겼다.
      for (final (day, left) in [(5, 2), (6, 2), (7, 6), (8, 5), (9, 5), (10, 7)]) {
        final today = _d(2026, 12, day);
        expect(
          snowDaysLeft(today: today, recordedDays: days),
          left,
          reason: '12월 $day일',
        );
        expect(
          _progress(today, days)[_id(FlameSecret.snow)],
          closeTo((7 - left) / 7, 1e-9),
          reason: '테도 같은 기준, 12월 $day일',
        );
      }
    });

    test('눈: 7일을 채운 뒤 끊겨도 그 겨울 안에서는 채운 것이다', () {
      final days = _run(_d(2026, 12, 1), 7);
      final today = _d(2027, 1, 20);
      expect(snowDaysLeft(today: today, recordedDays: days), 0);
      expect(_progress(today, days)[_id(FlameSecret.snow)], 1);
    });

    test('눈: 겨울이 아니면 0, 지난 겨울은 이번 겨울에 세지 않는다', () {
      final lastWinter = _run(_d(2026, 1, 5), 7);
      expect(_progress(_d(2026, 3, 1), lastWinter)[_id(FlameSecret.snow)], 0);
      expect(_progress(_d(2026, 12, 14), lastWinter)[_id(FlameSecret.snow)], 0);
      expect(
        snowDaysLeft(today: _d(2026, 3, 1), recordedDays: lastWinter),
        isNull,
      );
      expect(
        snowDaysLeft(today: _d(2026, 12, 14), recordedDays: lastWinter),
        7,
      );
      // 가을에 이어 기록해도 겨울 날만 센다.
      final intoWinter = _run(_d(2026, 11, 27), 7); // 11/27 ~ 12/3
      expect(
        _progress(_d(2026, 12, 3), intoWinter)[_id(FlameSecret.snow)],
        closeTo(3 / 7, 1e-9),
      );
    });

    test('소급(anySeason)은 지난 철의 기록도 본다', () {
      // 앱을 연 날은 남지 않아, 12월에 기록한 날이 있으면 연 것으로 본다.
      final days = {_d(2025, 12, 3), ..._run(_d(2026, 1, 5), 7)};
      final p = _progress(_d(2026, 6, 1), days, anySeason: true);
      expect(p[_id(FlameSecret.santa)], 1);
      expect(p[_id(FlameSecret.snow)], 1);
      final noDecember = _run(_d(2026, 1, 5), 7);
      expect(
        _progress(_d(2026, 6, 1), noDecember, anySeason: true)[_id(
          FlameSecret.santa,
        )],
        0,
      );
    });
  });

  group('장부', () {
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    test('조건을 채우면 적히고, 기록을 지워도 남는다', () {
      final today = _d(2026, 10, 20);
      for (final day in _run(_d(2026, 10, 14), 7)) {
        _record(day);
      }
      final dex = syncFlameDex(now: today);
      final seven = dex.entries.firstWhere((e) => e.badge.days == 7);
      expect(seven.earned, isTrue);
      expect(seven.earnedOn, today);
      expect(seven.isNew, isTrue);
      expect(dex.recordedDays, 7);
      // 500/2000 = 25% → 막 붙은 불꽃이, 이어 기록 → 졸린 불꽃이.
      expect(
        dex.entries.where((e) => e.earned).map((e) => e.badge.id).toSet(),
        {
          FlameBadge.ofDays(7).id,
          FlameBadge.ofState(FlameState.started).id,
          FlameBadge.ofState(FlameState.beforeRecord).id,
        },
      );

      for (final day in _run(_d(2026, 10, 14), 7)) {
        FirestoreService.saveMealsForDate(day, const [], goalKcal: null);
      }
      final after = syncFlameDex(now: today);
      expect(after.recordedDays, 0);
      expect(after.earnedCount, 3);
      expect(after.entries.firstWhere((e) => e.badge.days == 7).progress, 0);
    });

    test('겨울에는 기록에서 센 남은 날이 눈 맞은 불꽃이에만 실린다', () {
      for (final day in _run(_d(2026, 12, 11), 4)) {
        _record(day);
      }
      // 미리 적어 둔 앞날은 세지 않는다.
      for (final day in _run(_d(2026, 12, 15), 3)) {
        _record(day);
      }
      final dex = syncFlameDex(now: _d(2026, 12, 14));
      expect(
        {
          for (final e in dex.entries)
            if (e.streakDaysLeft != null) e.badge.secret: e.streakDaysLeft,
        },
        {FlameSecret.snow: 3},
      );
    });

    test('다시 맞춰도 모은 날과 새 표시는 그대로고, 도감을 열면 새 표시가 지워진다', () {
      for (final day in _run(_d(2026, 10, 14), 7)) {
        _record(day);
      }
      syncFlameDex(now: _d(2026, 10, 20));
      // 나흘 쉬고 다시 켠 날: 다시 만난 불꽃이가 하나 더 모인다.
      final again = syncFlameDex(now: _d(2026, 10, 25));
      final seven = again.entries.firstWhere((e) => e.badge.days == 7);
      expect(seven.earnedOn, _d(2026, 10, 20));
      final back = again.entries.firstWhere(
        (e) => e.badge.state == FlameState.missedYesterday,
      );
      expect(back.earnedOn, _d(2026, 10, 25));
      expect(again.newCount, 4);

      FirestoreService.markFlameDexSeen();
      final seen = readFlameDex(now: _d(2026, 10, 25));
      expect(seen.newCount, 0);
      expect(seen.earnedCount, 4);
    });

    test('알렸다고 남겨도 새 표시는 남고, 도감을 열면 알릴 것도 없어진다', () {
      for (final day in _run(_d(2026, 10, 14), 7)) {
        _record(day);
      }
      final today = _d(2026, 10, 20);
      final dex = syncFlameDex(now: today);
      // 귀한 것부터: 기록한 날 → 오늘의 불꽃이(도감 순서).
      expect(dex.untold.map((e) => e.badge.id), [
        FlameBadge.ofDays(7).id,
        FlameBadge.ofState(FlameState.beforeRecord).id,
        FlameBadge.ofState(FlameState.started).id,
      ]);

      FirestoreService.markFlameDexTold([FlameBadge.ofDays(7).id]);
      final told = readFlameDex(now: today);
      expect(told.untold, hasLength(2));
      expect(told.newCount, 3);

      // 도감을 직접 열어 보았으면 나머지도 알리지 않는다.
      FirestoreService.markFlameDexSeen();
      final seen = readFlameDex(now: today);
      expect(seen.untold, isEmpty);
      expect(seen.newCount, 0);
    });

    test('알릴 순서: 비밀의 불꽃이 → 기록한 날(큰 것부터) → 오늘의 불꽃이', () {
      final fresh = {
        FlameBadge.ofState(FlameState.reached).id,
        FlameBadge.ofDays(7).id,
        FlameBadge.ofDays(30).id,
        _id(FlameSecret.snow),
        _id(FlameSecret.santa),
      };
      final dex = _dex(
        earned: {...fresh, FlameBadge.ofDays(15).id},
        fresh: fresh,
      );
      expect(dex.untold.map((e) => e.badge.id), [
        _id(FlameSecret.santa),
        _id(FlameSecret.snow),
        FlameBadge.ofDays(30).id,
        FlameBadge.ofDays(7).id,
        FlameBadge.ofState(FlameState.reached).id,
      ]);
    });

    test('목표 스냅샷이 없는 기록은 상태 뱃지를 주지 않는다', () {
      _record(_d(2026, 10, 20), goal: null);
      final dex = syncFlameDex(now: _d(2026, 10, 20));
      expect(dex.earnedCount, 0);
    });

    test('기록이 하나도 없어도 12월에 켜면 산타를 적고, 해가 바뀌어도 남는다', () {
      final dex = syncFlameDex(now: _d(2026, 12, 1));
      FlameDexEntry santa(FlameDexSnapshot dex) =>
          dex.entries.firstWhere((e) => e.badge.secret == FlameSecret.santa);
      expect(santa(dex).earnedOn, _d(2026, 12, 1));
      expect(dex.earnedCount, 1);
      expect(santa(syncFlameDex(now: _d(2027, 2, 1))).earned, isTrue);
    });

    group('켜 둔 앱에서 산타를 만난다', () {
      final santaId = _id(FlameSecret.santa);
      setUp(() => syncFlameDex(now: _d(2026, 11, 30)));

      test('12월이고 아직 못 만났으면 적는다', () async {
        Future<bool> meet() =>
            meetSantaFlame(now: _d(2026, 12, 1), refresh: () async => true);
        expect(await meet(), isTrue);
        expect(
          FirestoreService.loadFlameDex()[santaId]?.earnedOn,
          _d(2026, 12, 1),
        );
        expect(await meet(), isFalse);
      });

      test('다른 기기에서 이미 만났으면 모은 날과 본 표시를 덮지 않는다', () async {
        final met = await meetSantaFlame(
          now: _d(2026, 12, 5),
          refresh: () async {
            FirestoreService.addFlameDexEarned([santaId], on: _d(2026, 12, 1));
            FirestoreService.markFlameDexSeen();
            return true;
          },
        );
        expect(met, isFalse);
        final santa = FirestoreService.loadFlameDex()[santaId]!;
        expect(santa.earnedOn, _d(2026, 12, 1));
        expect(santa.seen && santa.told, isTrue);
      });

      test('장부를 다시 읽지 못하면 적지 않고, 12월이 아니면 읽지도 않는다', () async {
        expect(
          await meetSantaFlame(
            now: _d(2026, 12, 1),
            refresh: () async => false,
          ),
          isFalse,
        );
        var reads = 0;
        await meetSantaFlame(
          now: _d(2026, 11, 30),
          refresh: () async {
            reads++;
            return true;
          },
        );
        expect(reads, 0);
        expect(FirestoreService.loadFlameDex(), isNot(contains(santaId)));
      });

      test('기록이 바뀌어 맞출 때는 산타를 적지 않는다', () {
        syncFlameDex(now: _d(2026, 12, 1), opened: false);
        expect(FirestoreService.loadFlameDex(), isNot(contains(santaId)));
      });
    });

    test('장부가 없던 계정은 처음 한 번 지난 철까지 소급한다', () {
      _record(_d(2025, 12, 25));
      expect(FirestoreService.hasFlameDexLedger(), isFalse);
      final first = syncFlameDex(now: _d(2026, 6, 1));
      expect(FirestoreService.hasFlameDexLedger(), isTrue);
      expect(
        first.entries.firstWhere((e) => e.badge.secret == FlameSecret.santa)
            .earned,
        isTrue,
      );
    });

    test('장부가 생긴 뒤에는 철이 지난 기록으로 비밀의 불꽃이를 주지 않는다', () {
      // 모은 것이 없어도 첫 맞춤이 장부를 만든다.
      syncFlameDex(now: _d(2026, 6, 1));
      expect(FirestoreService.hasFlameDexLedger(), isTrue);
      // 6월에 지난 크리스마스 날짜로 기록을 채워 넣는다.
      _record(_d(2025, 12, 25));
      final dex = syncFlameDex(now: _d(2026, 6, 2));
      expect(
        dex.entries.firstWhere((e) => e.badge.secret == FlameSecret.santa)
            .earned,
        isFalse,
      );
    });
  });

  group('도감 화면', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('360폭·글자 $scale배: 세 묶음이 위에서부터 놓이고 넘치지 않는다',
          (tester) async {
        _useNarrowView(tester);
        final dex = _dex(
          earned: {
            FlameBadge.ofState(FlameState.reached).id,
            FlameBadge.ofDays(7).id,
          },
          recordedDays: 9,
        );
        await tester.pumpWidget(
          _app(FlameDexScreen(dex: dex), textScale: scale),
        );
        expect(tester.takeException(), isNull);

        expect(find.text('14개 중 2개를 모았어요'), findsOneWidget);
        double top(String title) => tester.getTopLeft(find.text(title)).dy;
        expect(top('오늘의 불꽃이'), lessThan(top('기록한 날')));
        await tester.scrollUntilVisible(find.text('비밀의 불꽃이'), 200);
        expect(tester.takeException(), isNull);
        expect(top('기록한 날'), lessThan(top('비밀의 불꽃이')));
      });
    }

    testWidgets('뱃지는 14칸이고, 못 모은 비밀의 불꽃이도 이름을 보인다', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(FlameDexScreen(dex: _dex())));
      expect(find.byType(FlameBadgeTile), findsNWidgets(14));
      expect(find.text(keepAll('산타 불꽃이')), findsOneWidget);
      expect(find.text(keepAll('눈 맞은 불꽃이')), findsOneWidget);
      expect(find.text(keepAll('7일째 불꽃이')), findsOneWidget);
    });

    testWidgets('못 모은 기록한 날 뱃지: 조건과 남은 날을 보인다', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(FlameDexScreen(dex: _dex(recordedDays: 12))));
      await tester.tap(find.text(keepAll('30일째 불꽃이')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('기록한 날이 30일이 되면 만나요'), findsOneWidget);
      expect(find.bySemanticsLabel('18일 남았어요'), findsOneWidget);
    });

    for (final secret in FlameSecret.values) {
      final badge = FlameBadge.ofSecret(secret);
      testWidgets('못 모은 ${badge.name}: 이름과 조건을 보이고 그림만 가린다', (tester) async {
        tester.view.physicalSize = const Size(1080, 6000);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(FlameDexScreen(dex: _dex())));
        expect(
          find.bySemanticsLabel('${badge.name}, 아직 못 모았어요'),
          findsOneWidget,
        );
        await tester.tap(find.text(keepAll(badge.name)));
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
        expect(inSheet(find.text(badge.name)), findsOneWidget);
        expect(inSheet(find.text(keepAll(badge.condition))), findsOneWidget);
        final tile = tester.widget<FlameBadgeTile>(
          inSheet(find.byType(FlameBadgeTile)),
        );
        expect(tile.earned, isFalse);
        expect(tile.hidden, isTrue);
      });
    }

    for (final left in [3, 0, null]) {
      testWidgets('못 모은 눈 맞은 불꽃이: 남은 날 $left', (tester) async {
        tester.view.physicalSize = const Size(1080, 6000);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(FlameDexScreen(dex: _dex(snowDaysLeft: left))),
        );
        await tester.tap(find.text(keepAll('눈 맞은 불꽃이')));
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('겨울에 7일 연속으로 기록하면 만나요'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            left == 3 ? '3일 남았어요' : RegExp('남았어요'),
          ),
          left == 3 ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('모은 비밀의 불꽃이: 이름·조건·모은 날을 보인다', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final santa = FlameBadge.ofSecret(FlameSecret.santa);
      await tester.pumpWidget(
        _app(FlameDexScreen(dex: _dex(earned: {santa.id}))),
      );
      await tester.tap(find.text(keepAll('산타 불꽃이')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(santa.condition), findsOneWidget);
      expect(find.bySemanticsLabel('2026년 12월 14일에 만났어요'), findsOneWidget);
    });

    testWidgets('비밀의 불꽃이 둘만 차림을 입고 나머지 뱃지는 상태 그림이다', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final santa = FlameBadge.ofSecret(FlameSecret.santa);
      final snow = FlameBadge.ofSecret(FlameSecret.snow);
      await tester.pumpWidget(
        _app(FlameDexScreen(dex: _dex(earned: {santa.id, snow.id}))),
      );
      final tiles = tester
          .widgetList<FlameBadgeTile>(find.byType(FlameBadgeTile))
          .toList();
      expect(tiles.where((t) => t.costume == FlameCostume.santa), hasLength(1));
      expect(tiles.where((t) => t.costume == FlameCostume.snow), hasLength(1));
      expect(tiles.where((t) => t.costume == null), hasLength(12));
      expect(
        tiles.map((t) => t.recordDays).nonNulls,
        flameRecordDayMilestones,
        reason: '기록한 날 뱃지는 날 수를 받아 띠에 적는다',
      );
    });
  });

  group('새 불꽃이 시트', () {
    Future<bool?> open(
      WidgetTester tester,
      Set<String> fresh, {
      double textScale = 1,
    }) async {
      _useNarrowView(tester);
      bool? result;
      final entries = _dex(earned: fresh, fresh: fresh).untold;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showNewFlamesSheet(context, entries: entries),
              child: const Text('열기'),
            ),
          ),
          textScale: textScale,
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return result;
    }

    testWidgets('하나: 이름과 만난 조건을 보이고, 버튼을 누르면 true', (tester) async {
      bool? result;
      _useNarrowView(tester);
      final badge = FlameBadge.ofDays(7);
      final entries = _dex(earned: {badge.id}, fresh: {badge.id}).untold;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showNewFlamesSheet(context, entries: entries),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text(keepAll('새 불꽃이를 만났어요')), findsOneWidget);
      expect(find.text('7일째 불꽃이'), findsOneWidget);
      expect(find.text(keepAll(badge.condition)), findsOneWidget);
      expect(find.byType(FlameBadgeTile), findsOneWidget);
      // 시트의 채운 버튼은 하나다.
      expect(find.byType(FilledButton), findsOneWidget);

      await tester.tap(find.text('도감에서 보기'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('그냥 닫으면 false', (tester) async {
      bool? result;
      _useNarrowView(tester);
      final id = FlameBadge.ofDays(7).id;
      final entries = _dex(earned: {id}, fresh: {id}).untold;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showNewFlamesSheet(context, entries: entries),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(180, 40));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('여럿·글자 $scale배: 세 개까지 뱃지로, 나머지는 "외 N개"', (tester) async {
        await open(
          tester,
          {for (final b in FlameBadge.all.take(8)) b.id},
          textScale: scale,
        );
        expect(find.text(keepAll('새 불꽃이 8개를 만났어요')), findsOneWidget);
        expect(find.byType(FlameBadgeTile), findsNWidgets(3));
        expect(find.text('외 5개'), findsOneWidget);
        // 귀한 것부터: 기록한 날 큰 것(15일째)이 먼저 보인다.
        expect(find.text(keepAll('15일째 불꽃이')), findsOneWidget);
      });
    }

    testWidgets('셋 이하면 "외 N개"가 없다', (tester) async {
      await open(tester, {
        FlameBadge.ofDays(7).id,
        FlameBadge.ofState(FlameState.started).id,
      });
      expect(find.text(keepAll('새 불꽃이 2개를 만났어요')), findsOneWidget);
      expect(find.byType(FlameBadgeTile), findsNWidgets(2));
      expect(find.textContaining('외 '), findsNothing);
    });
  });

  group('기록 탭에 들어올 때', () {
    setUp(FirestoreService.debugReset);
    tearDown(FirestoreService.debugReset);

    final today = _d(2026, 10, 20);

    Widget shell({Future<bool> Function()? meetSanta}) => MainTabShell(
      tabBuilder: (context, tab, scope) =>
          Scaffold(body: Center(child: Text('가짜 ${tab.name}'))),
      widgetActions: const Stream.empty(),
      takeInitialWidgetAction: () async => null,
      fetchScanQuota: () async =>
          const NutritionScanQuotaStatus(isSubscribed: false, remaining: 2),
      shouldShowHomeGuide: () => false,
      readDex: () => readFlameDex(now: today),
      meetSanta: meetSanta,
    );

    Finder barItem(String label) => find.descendant(
      of: find.byType(AppTabBar),
      matching: find.text(label),
    );

    /// 7일 이어 기록해 셋(7일째·졸린·막 붙은)을 모아 둔다.
    void earnThree() {
      for (final day in _run(_d(2026, 10, 14), 7)) {
        _record(day);
      }
      syncFlameDex(now: today);
    }

    testWidgets('알리지 않은 새 불꽃이가 있으면 시트가 한 번 뜬다', (tester) async {
      _useNarrowView(tester);
      earnThree();
      await tester.pumpWidget(_app(shell()));
      await tester.pumpAndSettle();
      // 홈에서는 뜨지 않는다.
      expect(find.text('도감에서 보기'), findsNothing);

      await tester.tap(barItem('기록'));
      await tester.pumpAndSettle();
      expect(find.text(keepAll('새 불꽃이 3개를 만났어요')), findsOneWidget);
      // 뜨는 순간 알린 것으로 남기고, 도감의 새 표시는 그대로 둔다.
      final dex = readFlameDex(now: today);
      expect(dex.untold, isEmpty);
      expect(dex.newCount, 3);

      // 닫고 다른 탭에 다녀와도 다시 뜨지 않는다.
      await tester.tapAt(const Offset(180, 40));
      await tester.pumpAndSettle();
      expect(find.text('도감에서 보기'), findsNothing);
      await tester.tap(barItem('홈'));
      await tester.pumpAndSettle();
      await tester.tap(barItem('기록'));
      await tester.pumpAndSettle();
      expect(find.text('도감에서 보기'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('백그라운드에서 돌아오면 산타를 만나 본다', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _app(
          shell(
            meetSanta: () async {
              calls++;
              return false;
            },
          ),
        ),
      );
      expect(calls, 0);
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      expect(calls, 1);
    });

    testWidgets('앱을 보는 채로 12월을 맞으면 기록 탭에서 만나고 바로 알린다', (tester) async {
      _useNarrowView(tester);
      syncFlameDex(now: today);
      await tester.pumpWidget(
        _app(
          shell(
            meetSanta: () => meetSantaFlame(
              now: _d(2026, 12, 1),
              refresh: () async => true,
            ),
          ),
        ),
      );
      await tester.tap(barItem('기록'));
      await tester.pumpAndSettle();
      expect(find.text('도감에서 보기'), findsOneWidget);
      expect(find.text(keepAll('새 불꽃이를 만났어요')), findsOneWidget);
      final ledger = FirestoreService.loadFlameDex();
      expect(ledger[_id(FlameSecret.santa)]?.told, isTrue);
    });

    testWidgets('"도감에서 보기"를 누르면 도감을 열고 새 표시를 지운다', (tester) async {
      _useNarrowView(tester);
      earnThree();
      await tester.pumpWidget(_app(shell()));
      await tester.tap(barItem('기록'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('도감에서 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(FlameDexScreen), findsOneWidget);
      // 열린 도감에는 새 표시(주황 점)가 남아 있다.
      expect(
        find.byWidgetPredicate((w) => w is FlameBadgeTile && w.isNew),
        findsNWidgets(3),
      );
      expect(readFlameDex(now: today).newCount, 0);
    });

    testWidgets('새 불꽃이가 없으면 아무것도 뜨지 않는다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(shell()));
      await tester.tap(barItem('기록'));
      await tester.pumpAndSettle();
      expect(find.text('가짜 calendar'), findsOneWidget);
      expect(find.text('도감에서 보기'), findsNothing);
    });
  });

  group('기록 탭의 도감 줄', () {
    testWidgets('모은 수와 새로 모은 수를 보이고, 누르면 도감을 열며 알린다', (tester) async {
      _useNarrowView(tester);
      var opened = 0;
      final id = FlameBadge.ofDays(7).id;
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: ValueNotifier(DateTime(2026, 12, 14)),
            onDaySelected: (_) {},
            dex: _dex(earned: {id}, fresh: {id}),
            onDexOpened: () => opened++,
          ),
        ),
      );
      await tester.dragUntilVisible(
        find.text('내가 모은 불꽃이'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      expect(find.text('14개 중 1개'), findsOneWidget);
      expect(find.text('새 불꽃이 1'), findsOneWidget);
      // 360폭에서 새 불꽃이 알약이 있어도 제목은 한 줄이다(알약은 둘째 줄).
      expect(
        tester.getSize(find.text('내가 모은 불꽃이')).height,
        lessThan(AppFontSize.body * 2),
      );

      await tester.tap(find.text('내가 모은 불꽃이'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(find.byType(FlameDexScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('도감을 넘기지 않으면 줄이 없다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(
        _app(
          CalendarTabScreen(
            selectedDate: ValueNotifier(DateTime(2026, 12, 14)),
            onDaySelected: (_) {},
          ),
        ),
      );
      expect(find.byType(FlameDexRow), findsNothing);
    });
  });
}
