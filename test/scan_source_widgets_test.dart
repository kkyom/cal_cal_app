import 'dart:io';
import 'dart:math' as math;

import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/scan_source_widgets.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 검색 화면 "사진으로 기록" 시트(Figma 19절 N·O)와 횟수를 다 썼을 때의 안내(H).

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

/// 1x1 투명 PNG.
const List<int> _kTinyPng = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

const _left = NutritionScanQuotaStatus(isSubscribed: false, remaining: 3);
const _exhausted = NutritionScanQuotaStatus(isSubscribed: false, remaining: 0);

void main() {
  group('횟수 소진 안내', () {
    testWidgets('구독을 열면 "구독하기"와 "광고 보고 충전하기" 둘을 두고 각각 부른다', (tester) async {
      var subscribed = 0;
      var watched = 0;
      await _pump(
        tester,
        ScanQuotaExhaustedNotice(
          onSubscribe: () => subscribed++,
          onWatchAd: () => watched++,
        ),
      );

      expect(
        find.text(keepAll('오늘 쓸 수 있는 $kFreeDailyScanLimit회를 다 썼어요')),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(TextButton), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '구독하기'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '광고 보고 충전하기'), findsOneWidget);
      // 예전의 눌러도 반응 없던 버튼과 '직접 기록'은 두지 않는다.
      expect(find.text('구독하고 기능 제한 없이 사용하기'), findsNothing);
      expect(find.text('직접 기록'), findsNothing);

      await tester.tap(find.text('구독하기'));
      await tester.tap(find.text('광고 보고 충전하기'));
      expect(subscribed, 1);
      expect(watched, 1);
    });

    testWidgets('구독을 열지 않으면 구독 문장·버튼 없이 내일 다시 쓴다고만 알린다', (tester) async {
      var watched = 0;
      await _pump(tester, ScanQuotaExhaustedNotice(onWatchAd: () => watched++));

      expect(find.text('구독하기'), findsNothing);
      expect(find.text(keepAll('내일 다시 쓸 수 있어요.')), findsOneWidget);
      expect(find.textContaining('구독'), findsNothing);

      await tester.tap(find.text('광고 보고 충전하기'));
      expect(watched, 1);
    });
  });

  group('사진으로 기록 시트', () {
    /// 시트를 열고, 닫히면 고른 것을 [onPicked]로 받는다.
    Future<void> openSheet(
      WidgetTester tester,
      NutritionScanQuotaStatus quota, {
      void Function(BuildContext sheetContext)? onWatchAd,
      ValueChanged<PhotoRecordChoice?>? onPicked,
      PhotoRecordKind? only,
      ImageSource? source,
    }) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final picked = await showPhotoRecordSheet(
                context,
                quota: quota,
                onWatchAd: onWatchAd ?? (_) {},
                only: only,
                source: source,
              );
              onPicked?.call(picked);
            },
            child: const Text('열기'),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('먼저 영양성분표와 음식 사진 중에 고르게 한다', (tester) async {
      await openSheet(tester, _left);

      expect(find.text('사진으로 기록하기'), findsOneWidget);
      expect(find.text('오늘 남은 횟수'), findsOneWidget);
      expect(find.text('3 / $kFreeDailyScanLimit회'), findsOneWidget);
      expect(find.text('제품 뒷면의 표를 읽어요'), findsOneWidget);
      expect(find.text('음식을 보고 영양을 추정해요'), findsOneWidget);
      expect(find.text('사진 촬영'), findsNothing);
      expect(find.byTooltip('뒤로'), findsNothing);
    });

    testWidgets('영양성분표를 고르면 촬영·앨범이 나오고 고른 것을 돌려준다', (tester) async {
      PhotoRecordChoice? picked;
      await openSheet(tester, _left, onPicked: (c) => picked = c);

      await tester.tap(find.text('영양성분표'));
      await tester.pumpAndSettle();
      expect(find.text('표가 다 보이게 찍어주세요'), findsOneWidget);
      expect(find.text('찍어둔 사진에서 골라요'), findsOneWidget);

      await tester.tap(find.text('앨범에서 선택'));
      await tester.pumpAndSettle();
      expect(picked, (
        kind: PhotoRecordKind.nutritionLabel,
        source: ImageSource.gallery,
      ));
    });

    testWidgets('뒤로 가서 음식 사진을 다시 고를 수 있다', (tester) async {
      PhotoRecordChoice? picked;
      await openSheet(tester, _left, onPicked: (c) => picked = c);

      await tester.tap(find.text('영양성분표'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();
      expect(find.text('사진으로 기록하기'), findsOneWidget);

      await tester.tap(find.text('음식 사진'));
      await tester.pumpAndSettle();
      expect(find.text('음식이 잘 보이게 위에서 찍어주세요'), findsOneWidget);

      await tester.tap(find.text('사진 촬영'));
      await tester.pumpAndSettle();
      expect(picked, (
        kind: PhotoRecordKind.foodPhoto,
        source: ImageSource.camera,
      ));
    });

    testWidgets('다 썼으면 선택지 대신 안내를 보이고, 광고 버튼은 시트를 넘겨 부른다', (tester) async {
      BuildContext? adSheet;
      await openSheet(tester, _exhausted, onWatchAd: (ctx) => adSheet = ctx);

      expect(find.byType(ScanQuotaExhaustedNotice), findsOneWidget);
      expect(find.byType(SheetOption), findsNothing);
      expect(find.text('구독하기'), findsNothing);

      await tester.tap(find.text('광고 보고 충전하기'));
      expect(adSheet, isNotNull);
    });

    testWidgets('종류를 정해 열면(홈) 첫 단계 없이 그 종류의 촬영·앨범만 보인다', (tester) async {
      PhotoRecordChoice? picked;
      await openSheet(
        tester,
        _left,
        only: PhotoRecordKind.foodPhoto,
        onPicked: (c) => picked = c,
      );

      expect(find.text('사진으로 기록하기'), findsOneWidget);
      expect(find.text('음식이 잘 보이게 위에서 찍어주세요'), findsOneWidget);
      expect(find.text('제품 뒷면의 표를 읽어요'), findsNothing);
      // 돌아갈 단계가 없으니 뒤로 꺾쇠도 없다.
      expect(find.byTooltip('뒤로'), findsNothing);

      await tester.tap(find.text('앨범에서 선택'));
      await tester.pumpAndSettle();
      expect(picked, (
        kind: PhotoRecordKind.foodPhoto,
        source: ImageSource.gallery,
      ));
    });

    testWidgets('종류를 정해 열어도 다 썼으면 안내를 보인다', (tester) async {
      await openSheet(tester, _exhausted, only: PhotoRecordKind.foodPhoto);

      expect(find.byType(ScanQuotaExhaustedNotice), findsOneWidget);
      expect(find.byType(SheetOption), findsNothing);
    });

    testWidgets('출처를 정해 열면(기록 메뉴 앨범) 종류만 묻고, 고르면 바로 그 출처로 돌려준다',
        (tester) async {
      final picked = <PhotoRecordChoice?>[];
      await openSheet(
        tester,
        _left,
        source: ImageSource.gallery,
        onPicked: picked.add,
      );

      // Figma 22절 C: 제목은 출처, 그 아래 고를 것을 알리는 한 줄, 남은 횟수, 종류 둘.
      expect(find.text('앨범에서 선택'), findsOneWidget);
      final prompt = find.text(keepAll('어떤 사진을 고를지 골라주세요.'));
      expect(prompt, findsOneWidget);
      expect(
        tester.widget<Text>(prompt).style?.color,
        AppColors.textSecondary,
      );
      expect(find.text('오늘 남은 횟수'), findsOneWidget);
      expect(find.byType(SheetOption), findsNWidgets(2));
      expect(find.byTooltip('뒤로'), findsNothing);

      await tester.tap(find.text('영양성분표'));
      await tester.pumpAndSettle();
      // 촬영·앨범 단계 없이 닫힌다.
      expect(find.text('앨범에서 선택'), findsNothing);
      expect(find.byType(ScanSourceOption), findsNothing);
      expect(picked, [
        (kind: PhotoRecordKind.nutritionLabel, source: ImageSource.gallery),
      ]);

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('음식 사진'));
      await tester.pumpAndSettle();
      expect(picked.last, (
        kind: PhotoRecordKind.foodPhoto,
        source: ImageSource.gallery,
      ));
    });

    testWidgets('출처를 정해 열어도 다 썼으면 안내만 보이고 고르라는 말은 없다', (tester) async {
      await openSheet(tester, _exhausted, source: ImageSource.gallery);

      expect(find.text('앨범에서 선택'), findsOneWidget);
      expect(find.byType(ScanQuotaExhaustedNotice), findsOneWidget);
      expect(find.text(keepAll('어떤 사진을 고를지 골라주세요.')), findsNothing);
      expect(find.byType(SheetOption), findsNothing);
    });

    testWidgets('출처를 카메라로 정하면 제목이 출처 이름 "사진 촬영"이다', (tester) async {
      PhotoRecordChoice? picked;
      await openSheet(
        tester,
        _left,
        source: ImageSource.camera,
        onPicked: (c) => picked = c,
      );

      expect(find.text('사진 촬영'), findsOneWidget);
      await tester.tap(find.text('음식 사진'));
      await tester.pumpAndSettle();
      expect(picked, (
        kind: PhotoRecordKind.foodPhoto,
        source: ImageSource.camera,
      ));
    });
  });

  group('시트 선택지', () {
    testWidgets('아이콘은 타일 없이 남색 그림만 크게 둔다', (tester) async {
      await _pump(
        tester,
        SheetOption(
          icon: LucideIcons.scanText,
          title: '영양성분표',
          subtitle: '제품 뒷면의 표를 읽어요',
          onTap: () {},
        ),
      );

      final icon = tester.widget<Icon>(find.byIcon(LucideIcons.scanText));
      expect(icon.color, AppColors.brandPrimary);
      expect(icon.size, AppSizes.sheetOptionIcon);
      // 아이콘 둘레에 색을 채운 면(타일)이 없다.
      expect(
        find.ancestor(
          of: find.byIcon(LucideIcons.scanText),
          matching: find.byType(Container),
        ),
        findsNothing,
      );
      // 칸(40)과 칸 뒤 간격은 홈 식사 카드와 같다.
      final option = tester.getRect(find.byType(SheetOption));
      expect(
        tester.getRect(find.text('영양성분표')).left - option.left,
        AppSpacing.sm + AppSizes.sheetOptionIconCell + AppSpacing.sm,
      );
    });

    testWidgets('직접 그린 그림을 주면 선 아이콘 대신 칸 가운데에 둔다', (tester) async {
      await _pump(
        tester,
        SheetOption(
          leading: const MealIcon(
            MealIconKind.dinner,
            size: AppSizes.mealIcon,
          ),
          title: '저녁',
          subtitle: '- kcal',
          onTap: () {},
        ),
      );

      expect(find.byType(Icon), findsOneWidget); // 끝 꺾쇠뿐이다.
      final option = tester.getRect(find.byType(SheetOption));
      final art = tester.getRect(find.byType(MealIcon));
      expect(art.size, const Size.square(AppSizes.mealIcon));
      expect(
        art.center.dx - option.left,
        AppSpacing.sm + AppSizes.sheetOptionIconCell / 2,
      );
      expect(art.center.dy, option.center.dy);
    });
  });

  test('시트 선택지는 선 아이콘과 직접 그린 그림 중 하나만 받는다', () {
    expect(
      () => SheetOption(title: '저녁', subtitle: '- kcal', onTap: () {}),
      throwsAssertionError,
    );
    expect(
      () => SheetOption(
        icon: LucideIcons.utensils,
        leading: const MealIcon(MealIconKind.dinner),
        title: '저녁',
        subtitle: '- kcal',
        onTap: () {},
      ),
      throwsAssertionError,
    );
  });

  group('안내 상자', () {
    testWidgets('종류마다 아이콘과 글자색만 다르고 카드 없이 바탕 위에 둔다', (tester) async {
      await _pump(
        tester,
        const Column(
          children: [
            ScanNotice(text: '안내'),
            ScanNotice(text: '주의', tone: ScanNoticeTone.warning),
            ScanNotice(text: '오류', tone: ScanNoticeTone.error),
          ],
        ),
      );

      Color? textColor(String s) =>
          tester.widget<Text>(find.text(keepAll(s))).style?.color;
      expect(textColor('안내'), AppColors.brandPrimary);
      expect(textColor('주의'), AppColors.textWarning);
      expect(textColor('오류'), AppColors.textDanger);

      // 면을 까는 상자가 없다(Figma 21절: 카드 없이 아이콘 · 글자만).
      expect(
        find.descendant(
          of: find.byType(ScanNotice),
          matching: find.byWidgetPredicate(
            (w) =>
                (w is Container && w.decoration != null) ||
                w is DecoratedBox ||
                w is ColoredBox,
          ),
        ),
        findsNothing,
      );
    });

    testWidgets('안내 아래 글자 버튼은 안내 글자와 같은 왼쪽 줄에서 시작한다', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ScanNotice(
              text: '값을 인식하지 못했어요. 직접 입력해주세요.',
              tone: ScanNoticeTone.error,
            ),
            ScanNoticeActions(
              children: [
                ScanNoticeAction(label: '직접 입력하기', onPressed: () => taps++),
              ],
            ),
          ],
        ),
      );

      final title = tester.getTopLeft(find.text(keepAll('값을 인식하지 못했어요.')));
      final action = tester.getTopLeft(
        find.ancestor(
          of: find.text('직접 입력하기'),
          matching: find.byType(TextButton),
        ),
      );
      expect(action.dx, title.dx);
      expect(
        tester.getSize(find.byType(TextButton)).height,
        greaterThanOrEqualTo(AppSizes.minTouchCompact),
      );

      await tester.tap(find.text('직접 입력하기'));
      expect(taps, 1);
    });

    testWidgets('첫 문장은 종류 색 굵은 제목, 나머지는 회색 설명으로 나눈다', (tester) async {
      const text = '값을 인식하지 못했어요. 표가 화면에 꽉 차도록 다시 찍어주세요.';
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        const ScanNotice(text: text, tone: ScanNoticeTone.error),
      );

      final title = tester.widget<Text>(find.text(keepAll('값을 인식하지 못했어요.')));
      expect(title.style?.color, AppColors.textDanger);
      expect(title.style?.fontWeight, AppFontWeight.bold);
      final body = tester.widget<Text>(
        find.text(keepAll('표가 화면에 꽉 차도록 다시 찍어주세요.')),
      );
      expect(body.style?.color, AppColors.textSecondary);
      // 화면 낭독기에는 나누기 전 원문을 한 번에 넘긴다.
      expect(find.bySemanticsLabel(text), findsOneWidget);
      semantics.dispose();
    });

    test('문장 끝(마침표·물음표 + 띄어쓰기)에서만 나눈다', () {
      expect(ScanNotice.split('한 문장이에요.'), ('한 문장이에요.', null));
      expect(
        ScanNotice.split('1.5g 기준이에요. 확인해주세요. 꼭요.'),
        ('1.5g 기준이에요.', '확인해주세요. 꼭요.'),
      );
      expect(ScanNotice.split('괜찮을까요? 다시 찍어주세요.'), ('괜찮을까요?', '다시 찍어주세요.'));
    });
  });

  group('사진 미리보기', () {
    late Directory dir;
    late String path;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('scan_photo_preview');
      path = '${dir.path}/photo.png';
      File(path).writeAsBytesSync(_kTinyPng);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('폭에 맞춘 1:1이고, 누르면 전체 화면으로 열고 X로 닫는다', (tester) async {
      await _pump(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: 320, child: ScanPhotoPreview(path: path)),
        ),
      );

      expect(tester.getSize(find.byType(ScanPhotoPreview)), const Size(320, 320));

      await tester.tap(find.byType(ScanPhotoPreview));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.byType(ScanPhotoPreview), findsOneWidget);
    });

    testWidgets('오른쪽 아래에 크게 보기 표시(흰 원)를 둔다', (tester) async {
      await _pump(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: 320, child: ScanPhotoPreview(path: path)),
        ),
      );

      final photo = tester.getRect(find.byType(ScanPhotoPreview));
      final badge = tester.getRect(
        find.ancestor(
          of: find.byIcon(LucideIcons.maximize2),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration != null,
          ),
        ),
      );
      expect(badge.size, const Size.square(AppSizes.photoExpandBadge));
      expect(photo.right - badge.right, AppSpacing.sm);
      expect(photo.bottom - badge.bottom, AppSpacing.sm);
    });
  });

  group('다시 고르기 버튼', () {
    testWidgets('다시 촬영은 주요 버튼, 앨범에서 선택은 그 아래 보조 버튼이다', (tester) async {
      await _pump(
        tester,
        Scaffold(
          bottomNavigationBar: ScanRetakeBar(onCamera: () {}, onGallery: () {}),
        ),
      );

      final camera = find.ancestor(
        of: find.text('다시 촬영'),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      final gallery = find.ancestor(
        of: find.text('앨범에서 선택'),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      expect(tester.widget(camera), isA<FilledButton>());
      expect(tester.widget(gallery), isA<TextButton>());
      expect(tester.getSize(camera).height, AppSizes.primaryButtonHeight);
      expect(tester.getSize(gallery).height, AppSizes.primaryButtonHeight);
      expect(
        tester.getTopLeft(gallery).dy - tester.getBottomLeft(camera).dy,
        AppSpacing.xs,
      );
    });

    testWidgets('함수가 없는 버튼은 꺼진다', (tester) async {
      var camera = 0;
      await _pump(
        tester,
        Scaffold(
          bottomNavigationBar: ScanRetakeBar(
            onCamera: () => camera++,
            onGallery: null,
          ),
        ),
      );

      await tester.tap(find.text('다시 촬영'));
      expect(camera, 1);
      final gallery = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('앨범에서 선택'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(gallery.enabled, isFalse);
    });
  });

  group('사진 아래 남은 횟수', () {
    testWidgets('값이 없으면 아무것도 그리지 않는다', (tester) async {
      await _pump(tester, const ScanQuotaUnderPhoto(quota: null));

      expect(find.byType(ScanQuotaRow), findsNothing);
      expect(tester.getSize(find.byType(ScanQuotaUnderPhoto)), Size.zero);
    });

    testWidgets('값이 있으면 위에 sm 틈을 두고 남은 횟수를 보인다', (tester) async {
      await _pump(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 320,
            child: ScanQuotaUnderPhoto(
              quota: NutritionScanQuotaStatus(isSubscribed: false, remaining: 2),
            ),
          ),
        ),
      );

      expect(find.text('2 / 3회'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(ScanQuotaRow)).dy -
            tester.getTopLeft(find.byType(ScanQuotaUnderPhoto)).dy,
        AppSpacing.sm,
      );
    });

    testWidgets('구독 중에도 왼쪽 글자 + 오른쪽 칩 모양 그대로 "사진 인식" + "무제한"이다', (
      tester,
    ) async {
      Future<(Rect, Rect)> rowParts(NutritionScanQuotaStatus quota) async {
        await _pump(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 320, child: ScanQuotaRow(quota: quota)),
          ),
        );
        final row = tester.getRect(find.byType(ScanQuotaRow));
        final texts = find.descendant(
          of: find.byType(ScanQuotaRow),
          matching: find.byType(Text),
        );
        return (
          tester.getRect(texts.first).shift(-row.topLeft),
          tester.getRect(texts.last).shift(-row.topLeft),
        );
      }

      final free = await rowParts(
        const NutritionScanQuotaStatus(isSubscribed: false, remaining: 2),
      );
      final subscribed = await rowParts(
        const NutritionScanQuotaStatus(isSubscribed: true, remaining: 5),
      );

      expect(find.text('사진 인식'), findsOneWidget);
      expect(find.text('무제한'), findsOneWidget);
      // 긴 칩 하나("사진 인식 무제한 이용 중")를 왼쪽에 두지 않는다.
      expect(find.text('사진 인식 무제한 이용 중'), findsNothing);
      // 글자는 왼쪽 끝, 칩 글자는 오른쪽에 있어 가운데가 빈다(빼꼼 불꽃이 머리 자리).
      expect(subscribed.$1.left, free.$1.left);
      expect(subscribed.$2.right, closeTo(free.$2.right, 0.01));
    });
  });

  group('분석 중 불꽃이', () {
    const lines = ScanAnalyzingFlame.foodLines;
    const step = AppMotion.scanCopyStepFood;

    Future<void> pumpFlame(WidgetTester tester) => _pump(
      tester,
      const Center(
        child: ScanAnalyzingFlame(lines: lines, step: step),
      ),
    );

    /// 한 단계를 기다리고 페이드가 끝나 이전 줄이 빠질 때까지 넘긴다.
    Future<void> nextLine(WidgetTester tester) async {
      await tester.pump(step);
      // 페이드 컨트롤러는 다음 프레임부터 시간을 재고, 다 사라진 줄은 그다음
      // 프레임에 빠진다. 넉넉히 페이드 두 번만큼 넘긴다.
      await tester.pump(AppMotion.scanCopyFade);
      await tester.pump(AppMotion.scanCopyFade);
    }

    /// 흔들리는 불꽃이가 지금 기운 각도(도). 오른쪽으로 돌면 양수.
    double swayDegrees(WidgetTester tester) {
      final m = tester
          .widget<Transform>(find.byKey(ScanAnalyzingFlame.swayKey))
          .transform;
      return math.atan2(m.entry(1, 0), m.entry(0, 0)) * 180 / math.pi;
    }

    testWidgets('문구는 차례로 바뀌고 마지막 줄에서 멈춘다', (tester) async {
      await pumpFlame(tester);
      expect(find.text(keepAll(lines[0])), findsOneWidget);
      expect(find.text(keepAll(ScanAnalyzingFlame.hint)), findsOneWidget);

      for (var i = 1; i < lines.length; i++) {
        await nextLine(tester);
        expect(find.text(keepAll(lines[i - 1])), findsNothing);
        expect(find.text(keepAll(lines[i])), findsOneWidget);
      }

      // 오래 기다려도 처음으로 돌아가지 않는다.
      for (var i = 0; i < 10; i++) {
        await tester.pump(step);
      }
      expect(find.text(keepAll(lines.last)), findsOneWidget);
      expect(find.text(keepAll(lines[0])), findsNothing);
    });

    testWidgets('바뀐 문구는 읽기 도구가 읽고 불꽃이는 읽지 않는다', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpFlame(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel(lines[0])),
        matchesSemantics(label: lines[0], isLiveRegion: true),
      );

      await tester.pump(step);
      // 바뀌는 동안 두 줄이 겹쳐 그려져도 읽기 도구에는 지금 줄 하나다.
      await tester.pump(AppMotion.scanCopyFade ~/ 2);
      expect(find.bySemanticsLabel(lines[0]), findsNothing);
      expect(find.bySemanticsLabel(lines[1]), findsOneWidget);

      expect(
        find.descendant(
          of: find.byType(FlameMascot),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('몸통 바닥 가운데를 축으로 ±7°를 1.4초에 한 번 왕복한다', (tester) async {
      await pumpFlame(tester);
      expect(swayDegrees(tester), closeTo(0, 0.01));
      final sway = tester.widget<Transform>(
        find.byKey(ScanAnalyzingFlame.swayKey),
      );
      expect(sway.alignment, FlameMascot.bodyBottomAlignment);

      final quarter = AppMotion.scanSway ~/ 4;
      await tester.pump(quarter);
      expect(swayDegrees(tester), closeTo(AppMotion.scanSwayDegrees, 0.01));
      await tester.pump(quarter * 2);
      expect(swayDegrees(tester), closeTo(-AppMotion.scanSwayDegrees, 0.01));
      await tester.pump(quarter);
      expect(swayDegrees(tester), closeTo(0, 0.01));
    });

    testWidgets('동작 줄이기면 흔들지 않고 문구만 바뀐다', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpFlame(tester);

      // 흔들기라면 가장 기울었을 때(¼)·되돌아온 때(½)·반대로 기운 때(¾).
      final quarter = AppMotion.scanSway ~/ 4;
      for (var i = 0; i < 3; i++) {
        await tester.pump(quarter);
        expect(swayDegrees(tester), 0);
      }
      // 문구는 동작 줄이기에서도 같은 간격으로 바뀐다(빨라지지 않는다).
      await tester.pump(step - quarter * 3 - const Duration(milliseconds: 1));
      expect(find.text(keepAll(lines[0])), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      // 사라지고 나타나는 움직임 없이 바로 다음 줄이다.
      await tester.pump();
      expect(find.text(keepAll(lines[0])), findsNothing);
      expect(find.text(keepAll(lines[1])), findsOneWidget);
    });

    testWidgets('스피너·진행 막대를 쓰지 않는다', (tester) async {
      await pumpFlame(tester);
      expect(find.byType(ProgressIndicator), findsNothing);
      final mascot = tester.widget<FlameMascot>(find.byType(FlameMascot));
      expect(mascot.prop, FlameMascotProp.camera);
      expect(mascot.height, AppSizes.scanAnalyzingMascotHeight);
    });
  });
}
