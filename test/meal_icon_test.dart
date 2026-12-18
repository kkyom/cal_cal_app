import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/home_meal_list.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 홈 식사 카드 아이콘(Figma 26절 C): 어떤 식사에 어떤 그림이 가는지와, 직접
/// 그린 면이 시안 자리에 칠해지는지. 호의 방향이 하나라도 뒤집히면 달·쿠키의
/// 도려낸 자리가 반대쪽으로 가서 아래 칸 검사가 깨진다.

/// 24 격자의 두 배로 그려 칸 가운데를 읽는다.
const int _px = 48;

Future<ByteData> _render(WidgetTester tester, MealIconKind kind) async {
  final data = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    MealIconPainter(
      kind,
    ).paint(Canvas(recorder), Size(_px.toDouble(), _px.toDouble()));
    final image = await recorder.endRecording().toImage(_px, _px);
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    return bytes;
  });
  return data!;
}

/// 24 격자 좌표 (x, y)가 든 칸의 ARGB. 투명이면 0.
int _argbAt(ByteData d, double x, double y) {
  final i = ((y * 2).floor() * _px + (x * 2).floor()) * 4;
  final a = d.getUint8(i + 3);
  if (a == 0) return 0;
  return (a << 24) |
      (d.getUint8(i) << 16) |
      (d.getUint8(i + 1) << 8) |
      d.getUint8(i + 2);
}

final int _ink = AppColors.textStrong.toARGB32();
final int _accent = AppColors.mealIconAccent.toARGB32();
const int _clear = 0;

MealEntry _meal(String name, {bool isFixed = false}) =>
    MealEntry(name: name, isFixed: isFixed);

void main() {
  group('mealIconKindFor', () {
    test('아침·점심·저녁은 시간대 그림', () {
      expect(
        mealIconKindFor(_meal('아침', isFixed: true)),
        MealIconKind.breakfast,
      );
      expect(mealIconKindFor(_meal('점심', isFixed: true)), MealIconKind.lunch);
      expect(mealIconKindFor(_meal('저녁', isFixed: true)), MealIconKind.dinner);
    });

    test('추가한 식사는 이름이 무엇이든 쿠키', () {
      expect(mealIconKindFor(_meal('간식 1')), MealIconKind.snack);
      expect(mealIconKindFor(_meal('야식')), MealIconKind.snack);
      // 이름이 "아침"이어도 추가한 식사면 쿠키다.
      expect(mealIconKindFor(_meal('아침')), MealIconKind.snack);
    });

    test('이름이 다른 고정 식사(예전 데이터)도 쿠키', () {
      expect(mealIconKindFor(_meal('브런치', isFixed: true)), MealIconKind.snack);
    });
  });

  testWidgets('식사 카드는 타일 없이 40 칸 가운데에 28 크기 MealIcon을 둔다', (tester) async {
    for (final (meal, kind) in [
      (_meal('아침', isFixed: true), MealIconKind.breakfast),
      (_meal('점심', isFixed: true), MealIconKind.lunch),
      (_meal('저녁', isFixed: true), MealIconKind.dinner),
      (_meal('간식 1'), MealIconKind.snack),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MealCard(meal: meal, onTap: () {}),
          ),
        ),
      );
      final icon = tester.widget<MealIcon>(find.byType(MealIcon));
      expect(icon.kind, kind, reason: meal.name);
      expect(
        tester.getSize(find.byType(MealIcon)),
        const Size.square(AppSizes.mealIcon),
      );
      // 타일(바탕 있는 Container)은 없고, 칸은 40 그대로다.
      expect(
        find.ancestor(
          of: find.byType(MealIcon),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                (w.decoration as BoxDecoration?)?.color == AppColors.bgIconTile,
          ),
        ),
        findsNothing,
        reason: meal.name,
      );
      final slot = find
          .ancestor(of: find.byType(MealIcon), matching: find.byType(SizedBox))
          .first;
      expect(tester.getSize(slot), const Size.square(AppSizes.mealIconTile));
      expect(tester.getCenter(find.byType(MealIcon)), tester.getCenter(slot));
    }
  });

  group('그린 자리 (24 격자)', () {
    testWidgets('아침: 반쯤 뜬 해는 주황, 지평선은 남색, 해 위 하늘은 비움', (tester) async {
      final d = await _render(tester, MealIconKind.breakfast);
      expect(_argbAt(d, 12, 14), _accent);
      expect(_argbAt(d, 12, 18.5), _ink);
      expect(_argbAt(d, 12, 3), _clear);
      // 지평선 아래는 비워 둔다(그림을 2 올렸다).
      expect(_argbAt(d, 12, 21.5), _clear);
    });

    testWidgets('점심: 가운데 해는 주황, 빛살은 남색, 해와 빛살 사이는 비움', (tester) async {
      final d = await _render(tester, MealIconKind.lunch);
      expect(_argbAt(d, 12, 12), _accent);
      expect(_argbAt(d, 12, 3.5), _ink);
      expect(_argbAt(d, 6, 9), _clear);
    });

    testWidgets('저녁: 달은 남색, 오른쪽 위는 도려내 비우고 그 안에 주황 별', (tester) async {
      final d = await _render(tester, MealIconKind.dinner);
      expect(_argbAt(d, 6, 12), _ink);
      expect(_argbAt(d, 15, 10), _clear);
      expect(_argbAt(d, 18.5, 5), _accent);
    });

    testWidgets('간식: 쿠키는 주황, 초코칩은 남색, 베어 문 자리는 비움', (tester) async {
      final d = await _render(tester, MealIconKind.snack);
      expect(_argbAt(d, 6, 12), _accent);
      expect(_argbAt(d, 12, 12), _ink);
      expect(_argbAt(d, 19, 5), _clear);
    });
  });
}
