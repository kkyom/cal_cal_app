import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 지금 그린 글자와 굵기. 같은 글자가 여러 번 나오면 가장 얇은 굵기를 남기고,
/// 아이콘은 뺀다. 굵기를 지정하지 않으면 코드에 드러나지 않아 그린 것을 훑는다.
Map<String, FontWeight> drawnText(WidgetTester tester) {
  final found = <String, FontWeight>{};
  void walk(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) return;
    final style = inherited.merge(span.style);
    final text = keepAllPlain(span.text ?? '').trim();
    final icon = RegExp('Lucide|Icons').hasMatch(style.fontFamily ?? '');
    if (text.isNotEmpty && !icon) {
      final weight = style.fontWeight ?? FontWeight.normal;
      final before = found[text];
      if (before == null || weight.value < before.value) found[text] = weight;
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child, style);
    }
  }

  for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
    walk(text.text, const TextStyle());
  }
  return found;
}

/// 지금 그린 글자 중 [below]보다 얇은 것.
Map<String, FontWeight> drawnThinnerThan(
  WidgetTester tester,
  FontWeight below,
) => {
  for (final MapEntry(:key, :value) in drawnText(tester).entries)
    if (value.value < below.value) key: value,
};

/// 이 테스트 동안 기기의 '굵은 텍스트'를 켠다.
void useBoldText(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(boldText: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}
