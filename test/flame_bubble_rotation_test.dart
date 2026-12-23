import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/home_tab.dart';
import 'package:cal_cal_app/home_widget_service.dart';
import 'package:cal_cal_app/main_tab_shell.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 다른 탭에서 홈 탭으로 돌아올 때만 말풍선 문구가 다음 후보로 넘어가는지.
/// 홈에서 연 화면·시트·대화창이 닫힐 때는 그대로다.
/// 실제 대시보드는 Firebase 가 필요해, 대시보드와 같은 방식(HomeReturnWatcher +
/// FlameBubbleRotation)으로 문구를 고르는 가짜 홈을 실제 셸에 넣어 본다.

final _day = DateTime(2026, 12, 13);

List<String> _copies(FlameState s) => flameBubbleCopies[s]!;

class _HomeModel {
  _HomeModel({bool observeRoutes = true})
    : routes = observeRoutes ? AppRouteStack() : null;

  /// 앱처럼 Navigator 에 붙인 관찰자. null 이면 관찰자 없이(홈 route 가
  /// current 인지만 보고) 동작한다.
  final AppRouteStack? routes;
  final rotation = FlameBubbleRotation();
  final state = ValueNotifier(FlameState.growing);
  int priorRunLength = 0;
  int priorRunLengthCalls = 0;
}

class _RotatingHome extends StatefulWidget {
  const _RotatingHome({required this.scope, required this.model});

  final MainShellScope scope;
  final _HomeModel model;

  @override
  State<_RotatingHome> createState() => _RotatingHomeState();
}

class _RotatingHomeState extends State<_RotatingHome> {
  int _rebuilds = 0;

  void _openPage() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('위에 연 화면')),
    ),
  );

  Future<void> _openSheet() => showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => TextButton(
      onPressed: () => Navigator.pop(ctx),
      child: const Text('시트 닫기'),
    ),
  );

  Future<void> _openConfirm() async {
    await showConfirmDialog(
      context,
      title: '식사 삭제',
      message: '이 식사를 삭제할까요?',
      confirmLabel: '삭제',
      destructive: true,
    );
  }

  Future<void> _openNameDialog() => showDialog<String>(
    context: context,
    builder: (ctx) => AppDialog(
      title: '식사 이름 바꾸기',
      actions: [
        AppDialogAction(
          label: '저장',
          onPressed: () => Navigator.pop(ctx, '새 이름'),
        ),
      ],
    ),
  );

  Future<void> _openDatePicker() => showDatePicker(
    context: context,
    initialDate: DateTime(2026, 12, 13),
    firstDate: DateTime(2026),
    lastDate: DateTime(2027),
  );

  // 식사 메뉴처럼 대화창만 여는 시트.
  Future<String?> _openQuietSheet() => showModalBottomSheet<String>(
    context: context,
    routeSettings: const RouteSettings(name: homeQuietRouteName),
    builder: (ctx) => TextButton(
      onPressed: () => Navigator.pop(ctx, 'rename'),
      child: const Text('메뉴에서 이름 바꾸기'),
    ),
  );

  Future<void> _openQuietSheetThenDialog() async {
    if (await _openQuietSheet() == 'rename' && mounted) {
      await _openNameDialog();
    }
  }

  // 대화창에서 고른 뒤 화면으로 넘어가는 흐름.
  Future<void> _openDialogThenPage() async {
    await _openNameDialog();
    if (mounted) _openPage();
  }

  // 기록 방법 시트처럼, 시트를 닫자마자 다음 화면을 연다.
  Future<void> _openSheetThenPage() async {
    await _openSheet();
    if (mounted) _openPage();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    return Scaffold(
      body: ListView(
        children: [
          ValueListenableBuilder<FlameState>(
            valueListenable: m.state,
            builder: (_, state, _) => ValueListenableBuilder<DateTime>(
              valueListenable: widget.scope.selectedDate,
              builder: (_, day, _) => HomeReturnWatcher(
                routes: m.routes,
                onReturn: m.rotation.markReturned,
                builder: (_) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      m.rotation.copyFor(
                        day: day,
                        state: state,
                        priorRunLength: () {
                          m.priorRunLengthCalls++;
                          return m.priorRunLength;
                        },
                      ),
                      key: const Key('bubble'),
                    ),
                    // 기록 직후 연출이 읽는 보임 여부.
                    Builder(
                      builder: (ctx) => Text(
                        '${HomeVisibility.maybeOf(ctx)}',
                        key: const Key('visible'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Text('다시 그림 $_rebuilds'),
          TextButton(
            onPressed: () => setState(() => _rebuilds++),
            child: const Text('다시 그리기'),
          ),
          TextButton(onPressed: _openPage, child: const Text('화면 열기')),
          TextButton(onPressed: _openSheet, child: const Text('시트 열기')),
          TextButton(
            onPressed: _openSheetThenPage,
            child: const Text('시트 뒤 화면'),
          ),
          TextButton(onPressed: _openConfirm, child: const Text('확인 창')),
          TextButton(onPressed: _openNameDialog, child: const Text('이름 창')),
          TextButton(onPressed: _openDatePicker, child: const Text('날짜 창')),
          TextButton(
            onPressed: _openQuietSheetThenDialog,
            child: const Text('메뉴 시트'),
          ),
          TextButton(
            onPressed: _openDialogThenPage,
            child: const Text('창 뒤 화면'),
          ),
        ],
      ),
    );
  }
}

class _OtherTab extends StatelessWidget {
  const _OtherTab(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text(label),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('다른 탭 위 화면')),
            ),
          ),
          child: const Text('다른 탭에서 화면 열기'),
        ),
      ],
    ),
  );
}

Widget _app(_HomeModel model) => MaterialApp(
  theme: AppTheme.light(),
  navigatorObservers: [?model.routes],
  home: MainTabShell(
    tabBuilder: (context, tab, scope) => switch (tab) {
      MainTab.home => _RotatingHome(scope: scope, model: model),
      MainTab.calendar => const _OtherTab('가짜 캘린더'),
      MainTab.myDiet => const _OtherTab('가짜 마이 식단'),
      MainTab.settings => const _OtherTab('가짜 설정'),
    },
    widgetActions: const Stream<HomeWidgetAction>.empty(),
    takeInitialWidgetAction: () async => null,
  ),
);

String _bubble(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const Key('bubble'), skipOffstage: false))
    .data!;

String _visible(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const Key('visible'), skipOffstage: false))
    .data!;

/// AppDialog 글자는 keepAll 을 거쳐 있어 원문으로 돌려 찾는다.
Finder _plain(String text) => find.byWidgetPredicate((w) {
  final String? shown = switch (w) {
    Text(:final data?) => data,
    Text(:final textSpan?) => textSpan.toPlainText(),
    RichText(:final text) => text.toPlainText(),
    _ => null,
  };
  return shown != null && keepAllPlain(shown) == text;
});

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('FlameBubbleRotation', () {
    test('처음 보는 날은 며칠째인지로 고르고, 다시 그려도 그대로다', () {
      final r = FlameBubbleRotation();
      var calls = 0;
      String copy() => r.copyFor(
        day: _day,
        state: FlameState.growing,
        priorRunLength: () {
          calls++;
          return 2;
        },
      );
      expect(copy(), _copies(FlameState.growing)[2]);
      expect(copy(), _copies(FlameState.growing)[2]);
      expect(copy(), _copies(FlameState.growing)[2]);
      // 캐시를 거슬러 보는 계산은 그날 처음 볼 때 한 번만.
      expect(calls, 1);
    });

    test('돌아올 때마다 다음 후보, 끝까지 가면 처음으로', () {
      for (final state in FlameState.values) {
        final r = FlameBubbleRotation();
        final copies = _copies(state);
        String copy() =>
            r.copyFor(day: _day, state: state, priorRunLength: () => 0);
        expect(copy(), copies[0]);
        for (var i = 1; i <= copies.length; i++) {
          r.markReturned();
          expect(copy(), copies[i % copies.length], reason: '$state $i');
        }
      }
    });

    test('연달아 같은 문구가 나오지 않는다', () {
      final r = FlameBubbleRotation();
      var last = r.copyFor(
        day: _day,
        state: FlameState.over,
        priorRunLength: () => 5,
      );
      for (var i = 0; i < 40; i++) {
        r.markReturned();
        final next = r.copyFor(
          day: _day,
          state: FlameState.over,
          priorRunLength: () => 5,
        );
        expect(next, isNot(last));
        last = next;
      }
    });

    test('상태가 바뀌면 새 상태의 후보 1부터(돌아옴과 겹쳐도)', () {
      final r = FlameBubbleRotation();
      r.copyFor(
        day: _day,
        state: FlameState.beforeRecord,
        priorRunLength: () => 3,
      );
      r.markReturned();
      // 첫 끼를 기록하고 검색 화면에서 돌아왔다.
      expect(
        r.copyFor(
          day: _day,
          state: FlameState.started,
          priorRunLength: () => 3,
        ),
        _copies(FlameState.started)[0],
      );
      r.markReturned();
      expect(
        r.copyFor(
          day: _day,
          state: FlameState.started,
          priorRunLength: () => 3,
        ),
        _copies(FlameState.started)[1],
      );
    });

    test('날짜를 바꿔도 넘어가지 않고, 돌아옴은 그때 보던 날에만 적용된다', () {
      final r = FlameBubbleRotation();
      final other = DateTime(2026, 12, 10);
      String at(DateTime d) =>
          r.copyFor(day: d, state: FlameState.reached, priorRunLength: () => 0);
      final c = _copies(FlameState.reached);
      expect(at(_day), c[0]);
      r.markReturned();
      expect(at(_day), c[1]);
      expect(at(other), c[0]);
      expect(at(_day), c[1]);
      r.markReturned();
      expect(at(other), c[1]);
      expect(at(_day), c[1]);
    });
  });

  for (final observe in const [true, false]) {
    group('홈으로 돌아옴 (셸 + HomeReturnWatcher, 관찰자 ${observe ? '있음' : '없음'})', () {
      late _HomeModel model;
      List<String> copies() => _copies(model.state.value);

      setUp(() => model = _HomeModel(observeRoutes: observe));

      testWidgets('앱을 켰을 때는 며칠째인지로 고른 후보', (tester) async {
        model.priorRunLength = 1;
        await tester.pumpWidget(_app(model));
        expect(_bubble(tester), copies()[1]);
      });

      testWidgets('다른 탭에 갔다가 홈 탭으로 오면 다음 후보', (tester) async {
        await tester.pumpWidget(_app(model));
        expect(_bubble(tester), copies()[0]);
        await _tapTab(tester, '기록');
        expect(_bubble(tester), copies()[0]);
        await _tapTab(tester, '홈');
        expect(_bubble(tester), copies()[1]);
        await _tapTab(tester, '설정');
        await _tapTab(tester, '마이 식단');
        await _tapTab(tester, '홈');
        // 여러 탭을 거쳐도 돌아온 것은 한 번.
        expect(_bubble(tester), copies()[2]);
      });

      testWidgets('홈에서 연 화면을 닫아도 그대로', (tester) async {
        await tester.pumpWidget(_app(model));
        await tester.tap(find.text('화면 열기'));
        await tester.pumpAndSettle();
        expect(find.text('위에 연 화면'), findsOneWidget);
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(_bubble(tester), copies()[0]);
      });

      testWidgets('홈에서 연 시트를 닫아도 그대로', (tester) async {
        await tester.pumpWidget(_app(model));
        await tester.tap(find.text('시트 열기'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('시트 닫기'));
        await tester.pumpAndSettle();
        expect(_bubble(tester), copies()[0]);
      });

      testWidgets('시트를 닫자마자 연 화면까지 닫아도 그대로', (tester) async {
        await tester.pumpWidget(_app(model));
        await tester.tap(find.text('시트 뒤 화면'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('시트 닫기'));
        await tester.pumpAndSettle();
        expect(find.text('위에 연 화면'), findsOneWidget);
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(_bubble(tester), copies()[0]);
      });

      testWidgets('시트·화면을 여닫은 뒤에도 탭 돌아옴은 한 칸', (tester) async {
        await tester.pumpWidget(_app(model));
        await tester.tap(find.text('시트 열기'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('시트 닫기'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('화면 열기'));
        await tester.pumpAndSettle();
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        await _tapTab(tester, '기록');
        await _tapTab(tester, '홈');
        expect(_bubble(tester), copies()[1]);
      });

      testWidgets('보임 여부는 그대로: 화면·시트·다른 탭이면 안 보임', (tester) async {
        await tester.pumpWidget(_app(model));
        expect(_visible(tester), 'true');

        await tester.tap(find.text('화면 열기'));
        await tester.pumpAndSettle();
        expect(_visible(tester), 'false');
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(_visible(tester), 'true');

        await tester.tap(find.text('시트 열기'));
        await tester.pumpAndSettle();
        expect(_visible(tester), 'false');
        await tester.tap(find.text('시트 닫기'));
        await tester.pumpAndSettle();
        expect(_visible(tester), 'true');

        await _tapTab(tester, '기록');
        expect(_visible(tester), 'false');
        await _tapTab(tester, '홈');
        expect(_visible(tester), 'true');
      });

      testWidgets('홈에서 다시 그려지기만 하면 그대로', (tester) async {
        await tester.pumpWidget(_app(model));
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.text('다시 그리기'));
          await tester.pump();
        }
        expect(find.text('다시 그림 3'), findsOneWidget);
        expect(_bubble(tester), copies()[0]);
      });

      testWidgets('홈에서 날짜를 바꿔도, 앱이 백그라운드에서 돌아와도 그대로', (tester) async {
        await tester.pumpWidget(_app(model));
        // 셸의 날짜를 하루 앞으로 옮겼다가 돌아온다.
        final notifier = _selectedDateOf(tester);
        final today = notifier.value;
        notifier.value = today.subtract(const Duration(days: 1));
        await tester.pump();
        notifier.value = today;
        await tester.pump();
        expect(_bubble(tester), copies()[0]);

        // 기기가 보내는 순서 그대로(셸의 AppLifecycleListener 가 순서를 확인한다).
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
        await tester.pump();
        expect(_bubble(tester), copies()[0]);
      });

      testWidgets('상태가 바뀌면 후보 1부터', (tester) async {
        model.priorRunLength = 2;
        await tester.pumpWidget(_app(model));
        expect(_bubble(tester), _copies(FlameState.growing)[2]);
        model.state.value = FlameState.reached;
        await tester.pump();
        expect(_bubble(tester), _copies(FlameState.reached)[0]);
        await _tapTab(tester, '기록');
        await _tapTab(tester, '홈');
        expect(_bubble(tester), _copies(FlameState.reached)[1]);
      });

      testWidgets('다른 탭 위에서 연 화면이 닫힐 때는 세지 않고, 홈으로 올 때 한 번 센다', (tester) async {
        await tester.pumpWidget(_app(model));
        await _tapTab(tester, '설정');
        await tester.tap(find.text('다른 탭에서 화면 열기'));
        await tester.pumpAndSettle();
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(_bubble(tester), copies()[0]);
        await _tapTab(tester, '홈');
        expect(_bubble(tester), copies()[1]);
      });
    });
  }

  group('대화창도 돌아옴으로 세지 않는다 (앱처럼 관찰자 있음)', () {
    late _HomeModel model;
    List<String> copies() => _copies(model.state.value);

    setUp(() => model = _HomeModel());

    Future<void> openAndPump(WidgetTester tester, String label) async {
      await tester.tap(_plain(label).last);
      await tester.pumpAndSettle();
    }

    testWidgets('확인 창을 "삭제"로 닫아도 그대로', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '확인 창');
      await openAndPump(tester, '삭제');
      expect(_plain('이 식사를 삭제할까요?'), findsNothing);
      expect(_bubble(tester), copies()[0]);
    });

    testWidgets('확인 창을 "취소"로 닫아도 그대로', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '확인 창');
      await openAndPump(tester, '취소');
      expect(_plain('이 식사를 삭제할까요?'), findsNothing);
      expect(_bubble(tester), copies()[0]);
    });

    testWidgets('이름 바꾸기 창(AppDialog)을 닫아도 그대로', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '이름 창');
      await openAndPump(tester, '저장');
      expect(_bubble(tester), copies()[0]);
    });

    testWidgets('날짜 고르는 창을 닫아도 그대로', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '날짜 창');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await openAndPump(tester, 'Cancel');
      expect(_bubble(tester), copies()[0]);
    });

    testWidgets('식사 메뉴 시트 → 이름 바꾸기 창을 거쳐도 그대로', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '메뉴 시트');
      await openAndPump(tester, '메뉴에서 이름 바꾸기');
      expect(_plain('식사 이름 바꾸기'), findsWidgets);
      await openAndPump(tester, '저장');
      expect(_bubble(tester), copies()[0]);
    });

    testWidgets('대화창 다음에 연 화면까지 닫아도 그대로', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '창 뒤 화면');
      await openAndPump(tester, '저장');
      expect(find.text('위에 연 화면'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(_bubble(tester), copies()[0]);
    });

    testWidgets('대화창이 떠 있어도 홈은 보이는 것으로 본다', (tester) async {
      await tester.pumpWidget(_app(model));
      await openAndPump(tester, '확인 창');
      expect(_visible(tester), 'true');
      await openAndPump(tester, '취소');
      expect(_visible(tester), 'true');
    });

    testWidgets('대화창을 여러 번 열고 닫은 뒤에도 탭 돌아옴은 한 칸', (tester) async {
      await tester.pumpWidget(_app(model));
      for (var i = 0; i < 3; i++) {
        await openAndPump(tester, '확인 창');
        await openAndPump(tester, '취소');
      }
      await _tapTab(tester, '기록');
      await _tapTab(tester, '홈');
      expect(_bubble(tester), copies()[1]);
    });
  });
}

SelectedDateNotifier _selectedDateOf(WidgetTester tester) {
  final home = tester.widget<_RotatingHome>(
    find.byType(_RotatingHome, skipOffstage: false),
  );
  return home.scope.selectedDate;
}
