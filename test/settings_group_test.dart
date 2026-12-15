import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 360폭(가장 좁은 안드로이드 폭). 논리 크기 360×780.
void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.light(),
  builder: (context, inner) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: inner!,
  ),
  home: Scaffold(
    body: ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenHorizontal,
      ),
      children: [child],
    ),
  ),
);

Finder _row(String title) =>
    find.byWidgetPredicate((w) => w is SettingsRow && w.title == title);

Finder _chevronIn(String title) => find.descendant(
  of: _row(title),
  matching: find.byIcon(LucideIcons.chevronRight),
);

void main() {
  testWidgets('행은 최소 높이 56이고 행 전체가 탭 영역이다', (tester) async {
    _useNarrowView(tester);
    var taps = 0;
    await tester.pumpWidget(
      _app(
        SettingsGroup(
          children: [
            SettingsRow(
              icon: LucideIcons.target,
              title: '목표 설정',
              onTap: () => taps++,
            ),
          ],
        ),
      ),
    );

    final rect = tester.getRect(_row('목표 설정'));
    expect(rect.height, greaterThanOrEqualTo(AppSizes.settingsRowMinHeight));
    expect(rect.height, greaterThanOrEqualTo(AppSizes.minTouch));

    // 글자 밖 오른쪽 끝(꺾쇠 옆)을 눌러도 눌린다.
    await tester.tapAt(rect.centerRight - const Offset(4, 0));
    expect(taps, 1);
    await tester.tapAt(rect.centerLeft + const Offset(4, 0));
    expect(taps, 2);
  });

  testWidgets('onTap 이 null 이면 누를 수 없고 꺾쇠가 없다. 값 글자를 보인다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(
        const SettingsGroup(
          children: [
            SettingsRow(icon: LucideIcons.info, title: '버전', value: '1.2.3'),
          ],
        ),
      ),
    );

    expect(find.text('1.2.3'), findsOneWidget);
    expect(_chevronIn('버전'), findsNothing);
    final inkWell = tester.widget<InkWell>(
      find.descendant(of: _row('버전'), matching: find.byType(InkWell)),
    );
    expect(inkWell.onTap, isNull);
    final semantics = tester.getSemantics(_row('버전'));
    expect(semantics.flagsCollection.isButton, isFalse);
  });

  testWidgets('값은 행 오른쪽 끝에 붙고 제목은 남은 폭을 모두 쓴다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(
        SettingsGroup(
          children: [
            SettingsRow(
              icon: LucideIcons.bug,
              // 시험 글꼴은 한 글자가 글자 크기만큼 넓어 10자 = 160. 행 안
              // 남은 폭(약 240)에는 들어가고 절반(약 130)에는 안 들어간다.
              title: '구독 상태 미리 보기',
              value: '끔',
              showChevron: false,
              onTap: () {},
            ),
          ],
        ),
      ),
    );

    final row = tester.getRect(_row('구독 상태 미리 보기'));
    final value = tester.getRect(find.text('끔'));
    expect(value.right, closeTo(row.right - SettingsRow.rightPadding, 0.5));
    // 제목이 한 줄에 들어간다(전에는 값과 폭을 반씩 나눠 두 줄이 됐다).
    final title = tester.getRect(
      find.descendant(
        of: _row('구독 상태 미리 보기'),
        matching: find.byType(Text),
      ).first,
    );
    // 값 글자(같은 크기 한 줄)를 한 줄 높이의 기준으로 쓴다.
    expect(title.height, lessThan(value.height * 1.5));
  });

  testWidgets('꺾쇠: 기본은 보이고 showChevron: false 면 숨긴다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(
        SettingsGroup(
          children: [
            SettingsRow(icon: LucideIcons.bell, title: '알림 설정', onTap: () {}),
            SettingsRow(
              icon: LucideIcons.flame,
              title: '불꽃이 안내 다시 보기',
              showChevron: false,
              onTap: () {},
            ),
          ],
        ),
      ),
    );

    expect(_chevronIn('알림 설정'), findsOneWidget);
    expect(_chevronIn('불꽃이 안내 다시 보기'), findsNothing);
  });

  testWidgets('구분선은 행 사이에만 있고 제목 글자 시작에서 카드 끝까지다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(
        SettingsGroup(
          children: [
            SettingsRow(
              icon: LucideIcons.fileText,
              title: '이용약관',
              onTap: () {},
            ),
            SettingsRow(
              icon: LucideIcons.shieldCheck,
              title: '개인정보 처리방침',
              onTap: () {},
            ),
            SettingsRow(icon: LucideIcons.info, title: '앱 정보', onTap: () {}),
          ],
        ),
      ),
    );

    final dividers = find.byType(SettingsDivider);
    expect(dividers, findsNWidgets(2));

    final card = tester.getRect(find.byType(SettingsGroup));
    final line = tester.getRect(
      find.descendant(of: dividers.first, matching: find.byType(ColoredBox)),
    );
    expect(line.height, 1);
    expect(line.left, card.left + SettingsGroup.dividerIndent);
    expect(line.right, card.right);
    // 들여쓰기는 제목 글자 시작과 같다.
    final title = tester.getRect(find.text(keepAll('이용약관')));
    expect(line.left, title.left);
  });

  testWidgets('행이 하나면 구분선이 없다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(
        SettingsGroup(
          children: [
            SettingsRow(icon: LucideIcons.target, title: '목표 설정', onTap: () {}),
          ],
        ),
      ),
    );
    expect(find.byType(SettingsDivider), findsNothing);
  });

  testWidgets('360폭·글자 1.3배: 넘치지 않고 행이 늘어난다', (tester) async {
    _useNarrowView(tester);
    await tester.pumpWidget(
      _app(
        SettingsGroup(
          children: [
            SettingsRow(
              icon: LucideIcons.mail,
              title: '문의하기',
              subtitle: '기능 제안, 사용 중 궁금한 점',
              onTap: () {},
            ),
            SettingsRow(
              icon: LucideIcons.flame,
              title: '아주 긴 제목이 들어가도 줄을 바꿔서 행이 늘어나야 해요',
              onTap: () {},
            ),
            const SettingsRow(
              icon: LucideIcons.info,
              title: '버전',
              value: '12.345.6789',
            ),
          ],
        ),
        textScale: 1.3,
      ),
    );
    expect(tester.takeException(), isNull);

    final long = tester.getRect(_row('아주 긴 제목이 들어가도 줄을 바꿔서 행이 늘어나야 해요'));
    expect(long.height, greaterThan(AppSizes.settingsRowMinHeight));
    final withSubtitle = tester.getRect(_row('문의하기'));
    expect(
      withSubtitle.height,
      greaterThanOrEqualTo(AppSizes.settingsRowMinHeight),
    );
  });
}
