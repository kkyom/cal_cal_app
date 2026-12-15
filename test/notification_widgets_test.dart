import 'dart:ui' show Tristate;

import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// 시트와 같은 좌우 여백(24)을 둔 화면.
Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, inner) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: inner!,
  ),
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Center(child: child),
    ),
  ),
);

/// 바꾼 값을 들고 다시 그리는 요일 고르기.
class _Picker extends StatefulWidget {
  const _Picker(this.initial);

  final Set<int> initial;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late Set<int> selected = widget.initial;

  @override
  Widget build(BuildContext context) => WeekdayPicker(
    selected: selected,
    onChanged: (next) => setState(() => selected = next),
  );
}

Finder _day(String label) => find.bySemanticsLabel('$label요일');

void main() {
  group('WeekdayPicker', () {
    testWidgets('일요일부터 토요일까지 왼쪽에서 오른쪽으로 놓인다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(const _Picker({})));
      final lefts = [
        for (final d in ['일', '월', '화', '수', '목', '금', '토'])
          tester.getRect(_day(d)).left,
      ];
      for (var i = 1; i < lefts.length; i++) {
        expect(lefts[i], greaterThan(lefts[i - 1]));
      }
    });

    testWidgets('누르면 고르고 다시 누르면 푼다. 저장 값은 1=월 … 7=일', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(const _Picker({1})));
      final state = tester.state<_PickerState>(find.byType(_Picker));

      expect(
        tester.getSemantics(_day('월')).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(
        tester.getSemantics(_day('일')).flagsCollection.isSelected,
        Tristate.isFalse,
      );

      await tester.tap(_day('일'));
      await tester.pump();
      expect(state.selected, {1, 7});
      expect(
        tester.getSemantics(_day('일')).flagsCollection.isSelected,
        Tristate.isTrue,
      );

      await tester.tap(_day('월'));
      await tester.pump();
      expect(state.selected, {7});
    });

    testWidgets('360폭: 칸은 44 이상, 원은 40, 고른 칸은 남색 면', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(const _Picker({7})));

      for (final d in ['일', '월', '화', '수', '목', '금', '토']) {
        final cell = tester.getSize(_day(d));
        expect(cell.width, greaterThanOrEqualTo(AppSizes.minTouchCompact));
        expect(cell.height, greaterThanOrEqualTo(AppSizes.minTouchCompact));
      }
      final discs = tester.widgetList<Ink>(find.byType(Ink)).toList();
      expect(discs, hasLength(7));
      final sunday = discs.first.decoration! as BoxDecoration;
      final monday = discs[1].decoration! as BoxDecoration;
      expect(sunday.color, AppColors.brandPrimary);
      expect(monday.color, AppColors.bgNeutralButton);
      expect(
        tester.getSize(find.byType(Ink).first),
        const Size.square(AppSizes.weekdayDisc),
      );
    });

    testWidgets('글자 1.3배에서도 넘치지 않는다', (tester) async {
      _useNarrowView(tester);
      await tester.pumpWidget(_app(const _Picker({1, 2}), textScale: 1.3));
      expect(tester.takeException(), isNull);
    });
  });

  group('AppSwitch', () {
    testWidgets('켜짐은 남색·꺼짐은 회청색 트랙, 손잡이는 흰색, 탭 영역 48', (tester) async {
      var value = false;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => AppSwitch(
              value: value,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      );

      final s = tester.widget<Switch>(find.byType(Switch));
      expect(
        s.trackColor!.resolve({WidgetState.selected}),
        AppColors.brandPrimary,
      );
      expect(s.trackColor!.resolve({}), AppColors.switchTrackOff);
      expect(s.thumbColor!.resolve({}), AppColors.bgSurface);
      expect(
        s.thumbColor!.resolve({WidgetState.selected}),
        AppColors.bgSurface,
      );
      expect(s.trackOutlineColor!.resolve({}), Colors.transparent);
      // 켜짐·꺼짐 손잡이 크기를 같게 하려고 두 상태 모두 (빈) 아이콘을 둔다.
      expect(s.thumbIcon!.resolve({}), isNotNull);
      expect(s.thumbIcon!.resolve({WidgetState.selected}), isNotNull);
      expect(
        tester.getSize(find.byType(Switch)).height,
        greaterThanOrEqualTo(AppSizes.minTouch),
      );

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(value, isTrue);
    });

    testWidgets('처리 중(onChanged: null)에도 색이 그대로이고 눌리지 않는다', (tester) async {
      await tester.pumpWidget(
        _app(const AppSwitch(value: true, onChanged: null)),
      );
      final s = tester.widget<Switch>(find.byType(Switch));
      const busy = {WidgetState.selected, WidgetState.disabled};
      expect(s.trackColor!.resolve(busy), AppColors.brandPrimary);
      expect(s.thumbColor!.resolve(busy), AppColors.bgSurface);
      expect(
        s.trackColor!.resolve({WidgetState.disabled}),
        AppColors.switchTrackOff,
      );
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('DashedAddSlot', () {
    testWidgets('글자를 받고 누르면 부른다. 높이 56 이상', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(DashedAddSlot(label: '알림 추가', onPressed: () => taps++)),
      );
      expect(find.text('알림 추가'), findsOneWidget);
      final size = tester.getSize(find.byType(DashedAddSlot));
      expect(size.height, greaterThanOrEqualTo(AppSizes.mealAddSlotHeight));
      await tester.tap(find.text('알림 추가'));
      expect(taps, 1);
    });
  });
}
