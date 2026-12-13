// iOS 런치 화면의 불꽃이 그림을 만든다.
//
// 런치 화면은 앱 코드가 돌기 전에 iOS가 보여 주는 정지 화면이라 Flutter 위젯을
// 쓸 수 없다. 대신 앱 시작 로딩 화면(`AppLoadingScreen`)이 그리는 것과 같은
// `FlameMascot`을 같은 크기로 그림 파일로 떠서, 런치 화면에서 로딩 화면으로
// 넘어갈 때 불꽃이가 달라 보이지 않게 한다.
//
// 불꽃이 모양이나 `AppSizes.launchMascotHeight`를 바꾸면 다시 돌린다:
//
//   flutter test tool/launch_flame/render.dart
//
// 만드는 파일: ios/Runner/Assets.xcassets/LaunchFlame.imageset/launch_flame*.png
// 높이를 바꿨으면 LaunchScreen.storyboard의 `<image name="LaunchFlame" .../>`
// 크기도 같이 고친다. 모양이나 높이를 바꿨으면 스토리보드의 그림 세로 가운데
// 맞춤(`centerY` constraint)의 `constant`도 `-AppLoadingScreen.mascotLift`로
// 고친다(아래에 찍힌다). 몸통이 화면 한가운데 오도록 그림을 올리는 값이다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _outDir = 'ios/Runner/Assets.xcassets/LaunchFlame.imageset';

/// (배율, 파일 이름). imageset 의 Contents.json 과 같아야 한다.
const _targets = <(double, String)>[
  (1, 'launch_flame.png'),
  (2, 'launch_flame@2x.png'),
  (3, 'launch_flame@3x.png'),
];

void main() {
  testWidgets('런치 화면 불꽃이 그림 만들기', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          // 바탕을 칠하지 않아 투명한 그림이 된다. 런치 화면 바탕색 위에 얹힌다.
          child: const FlameMascot(
            state: AppLoadingScreen.mascotState,
            height: AppSizes.launchMascotHeight,
            onLightSurface: true,
          ),
        ),
      ),
    );
    // ignore: avoid_print
    print('storyboard centerY constant: ${-AppLoadingScreen.mascotLift}');
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;

    for (final (scale, name) in _targets) {
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: scale);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        final size = '${image.width}×${image.height}';
        image.dispose();
        // ignore: avoid_print
        print('$name: $size');
        return data!.buffer.asUint8List();
      });
      File('$_outDir/$name').writeAsBytesSync(bytes!);
    }
  });
}
