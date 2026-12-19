import 'dart:io';

import 'package:cal_cal_app/goal_date.dart';
import 'package:cal_cal_app/goal_edit_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 목표 수정 화면의 목표일 칸(2026-12-19). 값은 목표 점검과 같은
/// "2027.05.26 (N일 뒤)"다.
void main() {
  Widget app(DateTime goalDate, {String? fontFamily}) => MaterialApp(
    theme: fontFamily == null
        ? AppTheme.light()
        : AppTheme.light().copyWith(
            textTheme: AppTheme.light().textTheme.apply(fontFamily: fontFamily),
          ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(kMaxTextScaleFactor)),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamily: fontFamily),
        child: child!,
      ),
    ),
    home: GoalEditScreen(
      initial: const GoalData(carb: 416, protein: 136, fat: 92),
      showGoalDate: true,
      goalDate: goalDate,
    ),
  );

  void useMiniView(WidgetTester tester) {
    const ratio = 3.0;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = const Size(375, 812) * ratio;
    addTearDown(tester.view.reset);
  }

  // 목표일 칸 값은 목표 점검과 같은 "2027.05.26 (N일 뒤)"다.
  testWidgets('목표일 칸에 남은 날 수가 같이 보이고 도움말은 날 수를 다시 말하지 않는다', (
    tester,
  ) async {
    useMiniView(tester);
    final goalDate = DateTime.now().add(const Duration(days: 70));
    await tester.pumpWidget(app(goalDate));
    await tester.pumpAndSettle();

    final label = formatGoalDateWithDays(goalDate);
    expect(label, endsWith('일 뒤)'));
    expect(find.text(label), findsOneWidget);
    expect(find.textContaining('일 뒤'), findsOneWidget);
  });

  // 테스트 기본 글꼴은 모든 글자가 1em 네모라 실제 폭과 다르다. 이 기기에 한글
  // 시스템 글꼴이 있으면 그것으로 잰다. 없으면(리눅스 CI 등) 건너뛴다.
  final korean = [
    '/System/Library/Fonts/AppleSDGothicNeo.ttc',
    '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
  ].map(File.new).where((f) => f.existsSync()).firstOrNull;
  testWidgets(
    '13 mini 폭, 글자 1.25배에서 네 자리 날 수까지 목표일 칸이 잘리지 않는다(한글 글꼴)',
    skip: korean == null,
    (tester) async {
      useMiniView(tester);
      final loader = FontLoader('KoreanTest')
        ..addFont(
          Future.value(ByteData.sublistView(korean!.readAsBytesSync())),
        );
      await loader.load();
      // 고르기 창의 끝(5년 뒤)에 가까운 날.
      final goalDate = DateTime.now().add(const Duration(days: 1800));
      await tester.pumpWidget(app(goalDate, fontFamily: 'KoreanTest'));
      await tester.pumpAndSettle();

      final value = find.text(formatGoalDateWithDays(goalDate));
      final paragraph = tester.renderObject<RenderParagraph>(value);
      expect(paragraph.didExceedMaxLines, isFalse);
    },
  );
}
