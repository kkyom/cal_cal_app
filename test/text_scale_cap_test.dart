import 'package:cal_cal_app/main.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 기기 배율이 [deviceScale] 일 때 [TextScaleCap] 아래에서 보이는 배율.
Future<double> _scaleUnderCap(WidgetTester tester, double deviceScale) async {
  late double seen;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(deviceScale)),
      child: TextScaleCap(
        child: Builder(
          builder: (context) {
            seen = MediaQuery.textScalerOf(context).scale(10) / 10;
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  return seen;
}

void main() {
  testWidgets('글자 크기 슬라이더 두 칸(약 1.24배)까지는 그대로 따른다', (tester) async {
    for (final scale in [0.82, 1.0, 1.12, 1.24]) {
      expect(await _scaleUnderCap(tester, scale), closeTo(scale, 1e-9));
    }
  });

  testWidgets('그보다 큰 배율은 1.25배에서 멈춘다', (tester) async {
    expect(kMaxTextScaleFactor, 1.25);
    for (final scale in [1.35, 2.0, 3.1]) {
      expect(await _scaleUnderCap(tester, scale), kMaxTextScaleFactor);
    }
  });

  // 앱이 실제로 쓰는 builder(MyApp.appBuilder)로 본다. main.dart 에서 상한을
  // 빼면 여기서 실패한다.
  testWidgets('앱 builder 는 대화창처럼 위에 올라간 화면까지 상한을 건다', (tester) async {
    late double seen;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: MaterialApp(
          builder: MyApp.appBuilder,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) {
                  seen = MediaQuery.textScalerOf(context).scale(10) / 10;
                  return const SizedBox.shrink();
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(seen, kMaxTextScaleFactor);
  });
}
