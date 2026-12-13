import 'dart:async';

import 'package:cal_cal_app/food_search_warmup.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late int sent;

  setUp(() {
    FoodSearchWarmup.resetForTest();
    now = DateTime(2026, 12, 13, 9);
    sent = 0;
    FoodSearchWarmup.clock = () => now;
    FoodSearchWarmup.sender = () async => sent++;
  });

  tearDown(FoodSearchWarmup.resetForTest);

  test('처음 부르면 한 번 보낸다', () async {
    FoodSearchWarmup.trigger();
    await FoodSearchWarmup.whenSettled();
    expect(sent, 1);
  });

  test('간격 안에 다시 부르면 보내지 않고, 간격이 지나면 다시 보낸다', () async {
    FoodSearchWarmup.trigger();
    await FoodSearchWarmup.whenSettled();

    now = now.add(FoodSearchWarmup.minInterval - const Duration(seconds: 1));
    FoodSearchWarmup.trigger();
    await FoodSearchWarmup.whenSettled();
    expect(sent, 1);

    now = now.add(const Duration(seconds: 1));
    FoodSearchWarmup.trigger();
    await FoodSearchWarmup.whenSettled();
    expect(sent, 2);
  });

  test('보내는 중에 다시 불러도 겹쳐 보내지 않는다', () async {
    final gate = Completer<void>();
    FoodSearchWarmup.sender = () {
      sent++;
      return gate.future;
    };
    FoodSearchWarmup.trigger();
    now = now.add(FoodSearchWarmup.minInterval * 2);
    FoodSearchWarmup.trigger();
    expect(sent, 1);
    gate.complete();
    await FoodSearchWarmup.whenSettled();
  });

  test('보내다 실패해도 오류가 밖으로 나오지 않는다', () async {
    FoodSearchWarmup.sender = () async => throw StateError('오프라인');
    FoodSearchWarmup.trigger();
    await expectLater(FoodSearchWarmup.whenSettled(), completes);
  });

  test('보내는 함수가 바로 예외를 던져도 오류가 밖으로 나오지 않는다', () async {
    FoodSearchWarmup.sender = () => throw StateError('Firebase 초기화 전');
    expect(FoodSearchWarmup.trigger, returnsNormally);
    await expectLater(FoodSearchWarmup.whenSettled(), completes);
  });

  test('진행 중인 깨우기가 없으면 whenSettled는 바로 끝난다', () async {
    await expectLater(FoodSearchWarmup.whenSettled(), completes);
  });

  test('whenSettled는 진행 중인 깨우기가 끝나야 끝난다', () async {
    final gate = Completer<void>();
    FoodSearchWarmup.sender = () => gate.future;
    FoodSearchWarmup.trigger();

    var settled = false;
    final waiting = FoodSearchWarmup.whenSettled().then((_) => settled = true);
    await Future<void>.delayed(Duration.zero);
    expect(settled, isFalse);

    gate.complete();
    await waiting;
    expect(settled, isTrue);
  });

  testWidgets('깨우기가 끝나지 않아도 whenSettled는 제한 시간 뒤에 끝난다', (tester) async {
    final gate = Completer<void>();
    FoodSearchWarmup.sender = () => gate.future;
    FoodSearchWarmup.trigger();

    var settled = false;
    unawaited(FoodSearchWarmup.whenSettled().then((_) => settled = true));
    await tester.pump(
      FoodSearchWarmup.maxWaitForSearch - const Duration(milliseconds: 1),
    );
    expect(settled, isFalse);
    await tester.pump(const Duration(milliseconds: 2));
    expect(settled, isTrue);
    gate.complete();
  });

  testWidgets('attach는 첫 프레임 뒤에 한 번, 앱으로 돌아올 때마다 다시 깨운다', (tester) async {
    FoodSearchWarmup.attach();
    expect(sent, 0);
    await tester.pumpWidget(const SizedBox());
    expect(sent, 1);

    // 바로 돌아오면 간격 안이라 보내지 않는다.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(sent, 1);

    now = now.add(const Duration(minutes: 30));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(sent, 2);

    // detach 뒤에는 돌아와도 보내지 않는다.
    FoodSearchWarmup.detach();
    now = now.add(const Duration(minutes: 30));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(sent, 2);
  });
}
