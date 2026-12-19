import 'package:cal_cal_app/auth_service.dart';
import 'package:cal_cal_app/direct_record_sheet.dart';
import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/guest_upgrade.dart';
import 'package:cal_cal_app/habit_reminder_sheet.dart';
import 'package:cal_cal_app/login_sheet.dart';
import 'package:cal_cal_app/meal_picker_sheet.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/month_record_summary.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/record_share_sheet.dart';
import 'package:cal_cal_app/scan_source_widgets.dart';
import 'package:cal_cal_app/search_feedback_sheet.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 하단 시트 머리 통일: `AppSheetHeader`와 좌우 여백 `AppSpacing.sheetHorizontal`.

const Size _logical = Size(360, 780);

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = _logical * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// [open]을 누르면 [onOpen]을 부르는 화면 하나를 올린다.
Future<void> _pumpLauncher(
  WidgetTester tester,
  Future<void> Function(BuildContext context) onOpen, {
  double textScale = 1,
}) async {
  _useNarrowView(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => onOpen(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('시트 머리', () {
    /// 시트를 띄우는 방법과, 제목·본문 첫 줄을 찾는 방법.
    final sheets = <String, _SheetCase>{
      '검색 문의': _SheetCase(
        open: (c) => showSearchFeedbackSheet(
          c,
          onSend: (_, _) async => true,
          shownResultCount: 2,
        ),
        title: '검색 결과가 이상한가요?',
        body: () => find.text(keepAll('어떤 점이 이상한지 알려주시면 검색을 고칠 때 참고할게요.')),
      ),
      '사진으로 기록': _SheetCase(
        open: (c) => showPhotoRecordSheet(
          c,
          quota: const NutritionScanQuotaStatus(
            isSubscribed: false,
            remaining: 3,
          ),
          onWatchAd: (_) {},
        ),
        title: '사진으로 기록하기',
        body: () => find.byType(SheetOption).first,
      ),
      '직접 기록': _SheetCase(
        open: showDirectRecordSheet,
        title: '직접 기록',
        body: () => find.byType(AppTextField).first,
      ),
      '식사 고르기': _SheetCase(
        open: (c) => showMealPickerSheet(
          c,
          date: DateTime.now(),
          meals: [MealEntry(id: 'b', name: '아침', isFixed: true)],
        ),
        title: '어느 식사에 기록할까요?',
        body: () => find.byType(SheetOption).first,
      ),
      '알림 추가': _SheetCase(
        open: (c) => showHabitReminderSheet(c),
        title: '알림 추가',
        body: () => find.byType(AppTextField).first,
      ),
      '로그인': _SheetCase(
        open: showLoginSheet,
        title: '어떤 계정으로 로그인할까요?',
        keepAllTitle: true,
        body: () => find.byType(SocialLoginButton).first,
      ),
      '게스트 전환': _SheetCase(
        open: (c) => runGuestUpgrade(c, source: 'test'),
        title: '로그인하고 기록 백업하기',
        keepAllTitle: true,
        body: () => find.byType(SocialLoginButton).first,
        setUp: () => AuthService.debugIsGuest = true,
        tearDown: () => AuthService.debugIsGuest = null,
      ),
    };

    Finder titleFinder(_SheetCase c) =>
        find.text(c.keepAllTitle ? keepAll(c.title) : c.title);

    for (final entry in sheets.entries) {
      testWidgets('${entry.key}: 제목은 왼쪽 24·headline 굵게, 본문도 같은 왼쪽 24에서 시작한다', (
        tester,
      ) async {
        final c = entry.value;
        c.setUp?.call();
        addTearDown(() => c.tearDown?.call());
        await _pumpLauncher(tester, c.open);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final title = titleFinder(c);
        expect(title, findsOneWidget);
        expect(tester.getTopLeft(title).dx, AppSpacing.sheetHorizontal);
        final style = tester.widget<Text>(title).style!;
        expect(style.fontSize, AppFontSize.headline);
        expect(style.fontWeight, AppFontWeight.bold);
        expect(style.color, AppColors.textStrong);
        // 본문 첫 줄이 머리와 어긋나지 않는다(머리만 24 가 되고 본문은 20 으로 남지 않는다).
        expect(tester.getTopLeft(c.body()).dx, AppSpacing.sheetHorizontal);
        // 머리 맨 위에 손잡이가 하나 있다(손잡이 아래 간격 비교는 다음 테스트가 한다).
        expect(find.byType(AppSheetHandle), findsOneWidget);
      });
    }

    testWidgets('시트 일곱 개의 제목은 같은 폭에서 왼쪽 좌표·글자 크기·위쪽 간격이 모두 같다', (
      tester,
    ) async {
      final lefts = <String, double>{};
      final sizes = <String, double?>{};
      final gaps = <String, double>{};
      for (final entry in sheets.entries) {
        final c = entry.value;
        c.setUp?.call();
        await _pumpLauncher(tester, c.open);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final title = titleFinder(c);
        lefts[entry.key] = tester.getTopLeft(title).dx;
        sizes[entry.key] = tester.widget<Text>(title).style?.fontSize;
        // 손잡이 아랫선에서 제목 윗선까지(한 줄 제목이라 모두 같아야 한다).
        gaps[entry.key] =
            tester.getTopLeft(title).dy -
            tester.getBottomLeft(find.byType(AppSheetHandle)).dy;
        c.tearDown?.call();
        // 다음 시트를 위해 화면을 비운다.
        await tester.pumpWidget(const SizedBox());
      }
      expect(lefts.values.toSet(), {AppSpacing.sheetHorizontal});
      expect(sizes.values.toSet(), {AppFontSize.headline});
      expect(gaps.values.toSet().length, 1, reason: '위쪽 간격: $gaps');
    });

    testWidgets('기록 공유: 가운데 정렬 제목도 같은 글자 크기이고 시트 가운데에 놓인다', (tester) async {
      final summary = MonthRecordSummary.of(
        DateTime(2026, 8),
        markKindFor: (d) =>
            d.day <= 14 ? FlameMarkKind.big : FlameMarkKind.empty,
        today: DateTime(2026, 12, 14),
      );
      await _pumpLauncher(
        tester,
        (c) => showRecordShareSheet(c, summary: summary),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final title = find.text('나의 8월 기록');
      expect(title, findsOneWidget);
      final style = tester.widget<Text>(title).style!;
      expect(style.fontSize, AppFontSize.headline);
      expect(style.fontWeight, AppFontWeight.bold);
      expect(tester.getCenter(title).dx, _logical.width / 2);
    });

    testWidgets('뒤로 꺾쇠가 있는 단계는 버튼 48×48이 머리 안에 있어 왼쪽 끝도 눌리고 제목은 버튼 옆에서 시작한다', (
      tester,
    ) async {
      await _pumpLauncher(
        tester,
        (c) => showPhotoRecordSheet(
          c,
          quota: const NutritionScanQuotaStatus(
            isSubscribed: false,
            remaining: 3,
          ),
          onWatchAd: (_) {},
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronLeft), findsNothing);

      await tester.tap(find.text('영양성분표'));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronLeft), findsOneWidget);
      // 버튼 상자는 본문 왼쪽 선(24)에서 시작하고 그림은 그 안 가운데에 놓인다.
      final button = tester.getRect(find.byType(IconButton));
      expect(button.left, AppSpacing.sheetHorizontal);
      expect(button.size, const Size.square(AppSizes.minTouch));
      final icon = tester.getTopLeft(find.byIcon(LucideIcons.chevronLeft));
      expect(
        icon.dx,
        AppSpacing.sheetHorizontal + (AppSizes.minTouch - AppSizes.iconNav) / 2,
      );
      final title = tester.getTopLeft(find.text('영양성분표').first);
      expect(title.dx, AppSpacing.sheetHorizontal + AppSizes.minTouch);

      // 상자 맨 왼쪽 끝(그림 바깥)을 눌러도 앞 단계로 돌아간다.
      await tester.tapAt(Offset(button.left + 1, button.center.dy));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.chevronLeft), findsNothing);
      expect(find.text('사진으로 기록하기'), findsOneWidget);

      // 읽기 도구용 이름으로도 눌린다.
      await tester.tap(find.text('영양성분표'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();
      expect(find.text('사진으로 기록하기'), findsOneWidget);
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('글자 $scale배: 긴 제목은 말줄임 없이 줄바꿈하고 본문을 밀어 내린다', (tester) async {
        final c = sheets['로그인']!;
        await _pumpLauncher(tester, c.open, textScale: scale);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final title = tester.widget<Text>(titleFinder(c));
        expect(title.overflow, isNot(TextOverflow.ellipsis));
        expect(title.maxLines, isNull);
        // 제목 줄이 고정 높이면 글자가 본문 위로 넘친다. 제목 아랫선이 본문 윗선 위에 있어야 한다.
        final titleBottom = tester.getBottomLeft(titleFinder(c)).dy;
        final bodyTop = tester.getTopLeft(c.body()).dy;
        expect(titleBottom, lessThanOrEqualTo(bodyTop));
        // 한 줄일 때(1배)보다 제목 높이가 확실히 커졌다.
        expect(
          tester.getSize(titleFinder(c)).height,
          greaterThan(AppSizes.minTouch),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _SheetCase {
  const _SheetCase({
    required this.open,
    required this.title,
    required this.body,
    this.keepAllTitle = false,
    this.setUp,
    this.tearDown,
  });

  final Future<void> Function(BuildContext context) open;
  final String title;
  final Finder Function() body;
  final bool keepAllTitle;
  final void Function()? setUp;
  final void Function()? tearDown;
}
