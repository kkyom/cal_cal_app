import 'package:flutter/widgets.dart';

/// 앱 글자 배율의 상한. 아이폰 글자 크기 슬라이더 두 칸(약 1.24배)까지는 그대로
/// 따르고, 그보다 큰 배율(세 칸 1.35배, 손쉬운 사용 '더 큰 텍스트')은 여기서
/// 멈춘다. 사용자 결정(2026-12-17).
const double kMaxTextScaleFactor = 1.25;

/// 아래 모든 글자의 배율을 [kMaxTextScaleFactor] 까지로 묶는다. 작게 줄인
/// 배율은 그대로 둔다. 앱 전체에 한 번, `MaterialApp.builder` 에서 씌운다.
class TextScaleCap extends StatelessWidget {
  const TextScaleCap({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: kMaxTextScaleFactor,
      child: child ?? const SizedBox.shrink(),
    );
  }
}
