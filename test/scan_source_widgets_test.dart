import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/scan_source_widgets.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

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
      expect(find.text('찍어 둔 사진에서 골라요'), findsOneWidget);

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
  });
}
