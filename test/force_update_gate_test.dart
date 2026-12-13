import 'package:cal_cal_app/force_update_gate.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 앱을 켤 때의 강제 업데이트 확인 순서를 본다. 서버 확인·받아 둔 값 확인은
/// 걸리는 시간과 결과를 정한 가짜 함수로 바꿔 끼운다.

const _needsUpdate = ForceUpdateInfo(storeUrl: '', message: '');

Future<ForceUpdateInfo?> Function() _after(
  Duration delay,
  ForceUpdateInfo? result, {
  void Function()? onCall,
}) => () {
  onCall?.call();
  return Future<ForceUpdateInfo?>.delayed(delay, () => result);
};

var _bodyBuilt = false;

/// 본문: 다른 화면을 여는 버튼 하나.
class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    _bodyBuilt = true;
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('검색 화면')),
            ),
          ),
          child: const Text('검색 열기'),
        ),
      ),
    );
  }
}

Widget _app({
  required Future<ForceUpdateInfo?> Function() fresh,
  Future<ForceUpdateInfo?> Function()? cached,
}) => MaterialApp(
  theme: AppTheme.light(),
  home: ForceUpdateGate(
    checkFresh: fresh,
    checkCached: cached ?? _after(Duration.zero, null),
    child: const _Body(),
  ),
);

void main() {
  setUp(() => _bodyBuilt = false);

  testWidgets('서버 값이 1.5초 안에 오면 본문보다 먼저 막고 받아 둔 값은 보지 않는다', (tester) async {
    var cachedCalls = 0;
    await tester.pumpWidget(
      _app(
        fresh: _after(const Duration(milliseconds: 500), _needsUpdate),
        cached: _after(Duration.zero, null, onCall: () => cachedCalls++),
      ),
    );
    expect(find.byType(AppLoadingScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ForceUpdateScreen), findsOneWidget);

    await tester.pump(ForceUpdateGate.startWait);
    expect(_bodyBuilt, isFalse);
    expect(cachedCalls, 0);
  });

  testWidgets('1.5초를 넘기면 받아 둔 값으로 들여보내고, 서버 값이 오면 다시 판단한다', (tester) async {
    await tester.pumpWidget(
      _app(fresh: _after(const Duration(seconds: 3), _needsUpdate)),
    );
    await tester.pump(const Duration(milliseconds: 1499));
    expect(_bodyBuilt, isFalse);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('검색 열기'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump();
    expect(find.byType(ForceUpdateScreen), findsOneWidget);
  });

  testWidgets('본문을 쓰는 중에 업데이트가 필요해지면 연 화면을 닫고 업데이트 화면을 보인다', (tester) async {
    await tester.pumpWidget(
      _app(fresh: _after(const Duration(seconds: 3), _needsUpdate)),
    );
    await tester.pump(ForceUpdateGate.startWait);
    await tester.pump();
    await tester.tap(find.text('검색 열기'));
    await tester.pumpAndSettle();
    expect(find.text('검색 화면'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('검색 화면'), findsNothing);
    expect(find.byType(ForceUpdateScreen), findsOneWidget);
  });

  testWidgets('받아 둔 값을 읽는 사이 서버 값이 오면 옛 값으로 덮지 않는다', (tester) async {
    await tester.pumpWidget(
      _app(
        // 서버: 업데이트 필요 없음(1.6초). 받아 둔 값: 예전의 "업데이트 필요"(읽는 데 0.5초).
        fresh: _after(const Duration(milliseconds: 1600), null),
        cached: _after(const Duration(milliseconds: 500), _needsUpdate),
      ),
    );
    for (var t = 0; t < 25; t++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ForceUpdateScreen), findsNothing, reason: '${t}00ms');
    }
    expect(find.text('검색 열기'), findsOneWidget);
  });

  testWidgets('시작 확인 중에 앱으로 돌아와도 서버 확인을 겹쳐 부르지 않는다', (tester) async {
    var freshCalls = 0;
    await tester.pumpWidget(
      _app(
        fresh: _after(
          const Duration(seconds: 3),
          null,
          onCall: () => freshCalls++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(freshCalls, 1);

    await tester.pump(const Duration(seconds: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(freshCalls, 2);
    await tester.pump(const Duration(seconds: 3));
  });
}
