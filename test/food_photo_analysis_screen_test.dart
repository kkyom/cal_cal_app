import 'dart:async';
import 'dart:io';

import 'package:cal_cal_app/food_photo_analysis.dart';
import 'package:cal_cal_app/food_photo_analysis_screen.dart';
import 'package:cal_cal_app/models.dart';
import 'package:cal_cal_app/nutrition_scan_quota.dart';
import 'package:cal_cal_app/scan_source_widgets.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'drawn_text.dart';
import 'fake_analytics.dart';

/// 1x1 투명 PNG.
const List<int> _kTinyPng = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

const _kimchiStew = FoodPhotoItem(
  name: '김치찌개',
  portion: '1인분',
  grams: 400,
  kcal: 316,
  carb: 12,
  protein: 22,
  fat: 20,
);

const _rice = FoodPhotoItem(
  name: '공기밥',
  portion: '1공기',
  grams: 210,
  kcal: 300,
  carb: 65,
  protein: 6,
  fat: 1,
);

final _twoFoods = FoodPhotoAnalysis(
  isFood: true,
  foods: const [_kimchiStew, _rice],
);

late Directory _tmpDir;

/// 화면이 dispose 때 사진을 지우므로 매번 새 파일을 만든다.
XFile _newPhoto() {
  final file = File(
    '${_tmpDir.path}/photo_${DateTime.now().microsecondsSinceEpoch}.png',
  )..writeAsBytesSync(_kTinyPng);
  return XFile(file.path);
}

List<MealEntry> _meals() => [
  MealEntry(id: 'breakfast', name: '아침', isFixed: true),
  MealEntry(id: 'lunch', name: '점심', isFixed: true),
  MealEntry(id: 'dinner', name: '저녁', isFixed: true),
  MealEntry(id: 'snack1', name: '간식 1'),
];

/// 분석 화면을 띄우는 버튼이 있는 테스트 앱. 화면이 돌려준 값을 [results]에 담는다.
class _Harness {
  _Harness({
    required this.analyze,
    Future<XFile?> Function(ImageSource)? pickImage,
    this.hour = 12,
    this.addToPendingList = false,
    this.quota = const NutritionScanQuotaStatus(
      isSubscribed: false,
      remaining: 3,
    ),
  }) : pickImage = pickImage ?? ((_) async => _newPhoto());

  final Future<FoodPhotoAnalysis> Function(File) analyze;
  final Future<XFile?> Function(ImageSource) pickImage;
  final int hour;
  final bool addToPendingList;

  /// 사진 아래 "오늘 남은 횟수". null 이면 로그인 전처럼 줄이 없다.
  final NutritionScanQuotaStatus? quota;
  final List<FoodPhotoLogResult?> results = [];
  bool popped = false;

  Widget build() {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                final r = await Navigator.push<FoodPhotoLogResult>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FoodPhotoAnalysisScreen(
                      initialSource: ImageSource.camera,
                      meals: addToPendingList ? const [] : _meals(),
                      addToPendingList: addToPendingList,
                      pickImage: pickImage,
                      analyze: analyze,
                      now: () => DateTime(2026, 11, 14, hour),
                      quotaStream: () =>
                          quota == null ? null : Stream.value(quota!),
                    ),
                  ),
                );
                popped = true;
                results.add(r);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _open(
  WidgetTester tester,
  _Harness h, {
  Size physicalSize = const Size(1200, 4200),
}) async {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(h.build());
  await tester.tap(find.text('open'));
  // 화면 전환 + 첫 프레임 뒤 사진 선택·분석까지 진행.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Finder _submitButton() => find.textContaining('에 기록하기');

/// 글자가 실제로 끝나는 x. 레이블처럼 `Expanded` 안 글자는 칸 폭 전체를 차지하므로
/// 글자 폭으로 센다.
double _textRight(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  return tester.getRect(text).left +
      paragraph.getMaxIntrinsicWidth(double.infinity);
}


/// 안내 상자(`ScanNotice`)는 첫 문장과 나머지를 나눠 `keepAll`로 그리므로,
/// 상자에 넘긴 원문에서 [text]를 찾는다.
Finder _notice(String text) => find.byWidgetPredicate(
      (w) => w is ScanNotice && w.text.contains(text),
      description: 'ScanNotice containing "$text"',
    );

/// 기록 버튼: 동작 이름과 합계 'n kcal'을 버튼 안에 따로 둔다(가운데점 없이 간격과
/// 색으로 가른다).
void _expectRecordButton(String label, String kcal) {
  final button = find.widgetWithText(FilledButton, label);
  expect(button, findsOneWidget, reason: label);
  expect(
    find.descendant(of: button, matching: find.text(kcal)),
    findsOneWidget,
    reason: kcal,
  );
}

void main() {
  setUpAll(() {
    _tmpDir = Directory.systemTemp.createTempSync('food_photo_test');
  });

  tearDownAll(() {
    if (_tmpDir.existsSync()) _tmpDir.deleteSync(recursive: true);
  });

  group('분석 결과', () {
    testWidgets('인식된 음식과 합계 kcal을 보여준다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      expect(find.text('음식 분석'), findsOneWidget);
      expect(find.text('인식된 음식 2개'), findsOneWidget);
      expect(find.text('김치찌개'), findsOneWidget);
      expect(find.text('1인분(400g)'), findsOneWidget);
      expect(find.text('316 kcal'), findsOneWidget);
      expect(find.text('공기밥'), findsOneWidget);
      // 요약 카드의 탄단지는 비율 막대 아래 점 범례로 하나씩, 이름을 다 쓴다.
      expect(find.text('탄수화물 77g'), findsOneWidget);
      expect(find.text('단백질 28g'), findsOneWidget);
      expect(find.text('지방 21g'), findsOneWidget);
      _expectRecordButton('점심에 기록하기', '616 kcal');
    });

    testWidgets("600 부터 쓰고, '굵은 텍스트'를 켜면 단위까지 모두 굵어진다", (tester) async {
      for (final bold in [false, true]) {
        if (bold) useBoldText(tester);
        await tester.pumpWidget(const SizedBox());
        await _open(tester, _Harness(analyze: (_) async => _twoFoods));
        expect(drawnText(tester), contains('kcal'));
        expect(drawnText(tester), contains('g'));
        expect(
          drawnThinnerThan(
            tester,
            bold ? AppFontWeight.bold : AppFontWeight.semibold,
          ),
          isEmpty,
        );
      }
    });

    testWidgets('사진 바로 아래 오늘 남은 횟수를 보여준다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      expect(find.text('오늘 남은 횟수'), findsOneWidget);
      expect(find.text('3 / 3회'), findsOneWidget);
      final photo = tester.getRect(find.byType(ScanPhotoPreview));
      final quota = tester.getRect(find.byType(ScanQuotaRow));
      expect(quota.top - photo.bottom, AppSpacing.sm);
    });

    // 남은 횟수 줄은 상태마다 글자가 다르다. 머리 자리는 상태마다 따로 잰다.
    for (final (state, quota, label, chip) in [
      (
        '무료',
        const NutritionScanQuotaStatus(isSubscribed: false, remaining: 3),
        '오늘 남은 횟수',
        '3 / 3회',
      ),
      (
        '구독',
        const NutritionScanQuotaStatus(isSubscribed: true, remaining: 5),
        '사진 인식',
        '무제한',
      ),
      ('로그인 전', null, null, null),
    ]) {
      testWidgets('요약 카드 윗선 가운데에 빼꼼 불꽃이가 걸친다($state)', (tester) async {
        final h = _Harness(analyze: (_) async => _twoFoods, quota: quota);
        await _open(tester, h);

        final peek = tester.getRect(find.byType(FlamePeek));
        final card = tester.getRect(find.byType(TopEdgeOverlay));
        final photo = tester.getRect(find.byType(ScanPhotoPreview));
        expect(peek.bottom, closeTo(card.top, 0.01));
        expect(peek.center.dx, closeTo(card.center.dx, 0.01));
        expect(peek.top - photo.bottom, greaterThanOrEqualTo(AppSpacing.xs));
        if (label != null && chip != null) {
          // 머리는 남은 횟수 줄의 글자와 칩 사이 빈 곳에 들어간다.
          expect(peek.left, greaterThan(_textRight(tester, find.text(label))));
          expect(peek.right, lessThan(tester.getRect(find.text(chip)).left));
        }
      });
    }

    testWidgets('기록 버튼은 밤색 주요 버튼이다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      final button = tester.widget<FilledButton>(
        find.ancestor(of: _submitButton(), matching: find.byType(FilledButton)),
      );
      expect(button.style, same(AppButtonStyles.primaryCta));
    });

    testWidgets('결과 화면에는 다시 촬영 · 앨범 버튼이 없다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      expect(find.byType(ScanRetakeBar), findsNothing);
      expect(find.text('다시 촬영'), findsNothing);
    });

    testWidgets('결과의 사진은 1:1이고 누르면 전체 화면으로 크게 본다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      final size = tester.getSize(find.byType(ScanPhotoPreview));
      expect(size.width, size.height);

      await tester.tap(find.byType(ScanPhotoPreview));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('연필을 누르면 양을 고치는 상세가 "양 바꾸기"로 열린다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      await tester.tap(find.byTooltip('양 수정').first);
      await tester.pumpAndSettle();
      expect(find.text('양 바꾸기'), findsOneWidget);
      expect(find.text('기록에 추가하기'), findsNothing);
    });

    testWidgets('아침 시간이면 아침을 기본으로 고른다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods, hour: 8);
      await _open(tester, h);
      _expectRecordButton('아침에 기록하기', '616 kcal');
    });

    testWidgets('저녁 시간이면 저녁을 기본으로 고른다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods, hour: 19);
      await _open(tester, h);
      _expectRecordButton('저녁에 기록하기', '616 kcal');
    });

    testWidgets('식사 칩을 바꾸면 버튼 문구도 바뀐다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      await tester.tap(find.text('간식 1'));
      await tester.pump();
      _expectRecordButton('간식 1에 기록하기', '616 kcal');
    });

    testWidgets('기록하면 고른 식사와 음식들을 돌려준다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      await tester.tap(find.text('저녁'));
      await tester.pump();
      await tester.tap(_submitButton());
      await tester.pumpAndSettle();

      expect(h.results, hasLength(1));
      final r = h.results.single!;
      expect(r.mealId, 'dinner');
      expect(r.foods.map((f) => f.name), ['김치찌개', '공기밥']);
      expect(r.foods.first.kcal, closeTo(316, 0.001));
      expect(r.foods.first.sourceLoggedAmount, 400);
    });

    testWidgets('왼쪽으로 밀면 음식이 빠지고 합계가 다시 계산된다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      await tester.drag(find.text('김치찌개'), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(find.text('김치찌개'), findsNothing);
      expect(find.text('인식된 음식 1개'), findsOneWidget);
      _expectRecordButton('점심에 기록하기', '300 kcal');
    });

    testWidgets('음식을 모두 지우면 기록 버튼 없이 안내를 보여준다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h);

      await tester.drag(find.text('김치찌개'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.text('공기밥'), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(_submitButton(), findsNothing);
      expect(_notice('모두 지웠어요'), findsOneWidget);
      expect(_notice('찾지 못했어요'), findsNothing);
      // 사용자가 지운 것이라 오류(빨강)가 아니다.
      expect(
        tester.widget<ScanNotice>(_notice('모두 지웠어요')).tone,
        ScanNoticeTone.info,
      );
    });
  });

  // 가장 좁은 안드로이드 폭(360)에서 글자·버튼을 키운 뒤에도 넘치지 않는지 본다.
  group('360폭', () {
    const narrow = Size(1080, 2340);

    testWidgets('분석 결과가 넘치지 않는다', (tester) async {
      final h = _Harness(analyze: (_) async => _twoFoods);
      await _open(tester, h, physicalSize: narrow);

      expect(find.text('인식된 음식 2개'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('음식이 아닐 때 버튼 두 개가 넘치지 않는다', (tester) async {
      final h = _Harness(
        analyze: (_) async => const FoodPhotoAnalysis(isFood: false, foods: []),
      );
      await _open(tester, h, physicalSize: narrow);

      expect(find.text('앨범에서 선택'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('음식이 없거나 실패했을 때', () {
    testWidgets('음식이 아니면 안내와 다시 찍기 버튼을 보여준다', (tester) async {
      final h = _Harness(
        analyze: (_) async => const FoodPhotoAnalysis(isFood: false, foods: []),
      );
      await _open(tester, h);

      // 영양성분표 못 읽음과 같은 빨강 안내(원 느낌표 아이콘).
      final notice = tester.widget<ScanNotice>(_notice('사진에서 음식을 찾지 못했어요'));
      expect(notice.tone, ScanNoticeTone.error);
      expect(notice.icon, isNull);
      expect(find.text('3 / 3회'), findsOneWidget);
      // 실패 화면에는 불꽃이를 두지 않는다. 빼꼼 불꽃이는 결과에만.
      expect(find.byType(FlameMascot), findsNothing);
      expect(find.byType(FlamePeek), findsNothing);
      // 다시 촬영(주요) · 앨범에서 선택(보조)은 화면 아래에 붙는다.
      expect(
        find.descendant(
          of: find.byType(ScanRetakeBar),
          matching: find.text('다시 촬영'),
        ),
        findsOneWidget,
      );
      expect(find.text('앨범에서 선택'), findsOneWidget);
      expect(_submitButton(), findsNothing);
    });

    testWidgets('앨범에서 선택을 누르면 앨범으로 다시 고른다', (tester) async {
      final sources = <ImageSource>[];
      var calls = 0;
      final h = _Harness(
        pickImage: (source) async {
          sources.add(source);
          return _newPhoto();
        },
        analyze: (_) async => calls++ == 0
            ? const FoodPhotoAnalysis(isFood: false, foods: [])
            : _twoFoods,
      );
      await _open(tester, h);

      await tester.tap(find.text('앨범에서 선택'));
      await tester.pump();
      await tester.pump();

      expect(sources, [ImageSource.camera, ImageSource.gallery]);
      expect(find.text('인식된 음식 2개'), findsOneWidget);
    });

    testWidgets('음식을 못 찾을 때마다 사진을 가져온 곳과 함께 Analytics 에 남긴다', (
      tester,
    ) async {
      final analytics = FakeAnalytics.install();
      final h = _Harness(
        analyze: (_) async => const FoodPhotoAnalysis(isFood: false, foods: []),
      );
      await _open(tester, h);

      expect(analytics.named('ai_scan_empty'), [
        {'feature': 'photo_ai', 'source': 'camera'},
      ]);

      await tester.tap(find.text('앨범에서 선택'));
      await tester.pump();
      await tester.pump();

      expect(analytics.named('ai_scan_empty'), [
        {'feature': 'photo_ai', 'source': 'camera'},
        {'feature': 'photo_ai', 'source': 'gallery'},
      ]);
      // 오류가 아니므로 실패로는 세지 않는다.
      expect(analytics.named('ai_scan_failed'), isEmpty);
    });

    testWidgets('앨범을 열었다 취소하고 다시 시도하면 원래 찍은 사진으로 남긴다', (tester) async {
      final analytics = FakeAnalytics.install();
      var calls = 0;
      final h = _Harness(
        pickImage: (source) async =>
            source == ImageSource.camera ? _newPhoto() : null,
        analyze: (_) async {
          if (calls++ == 0) throw const SocketException('offline');
          return const FoodPhotoAnalysis(isFood: false, foods: []);
        },
      );
      await _open(tester, h);
      // 오류는 못 찾음으로 세지 않는다.
      expect(analytics.named('ai_scan_empty'), isEmpty);

      await tester.tap(find.text('앨범에서 선택'));
      await tester.pump();
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      await tester.pump();

      expect(analytics.named('ai_scan_empty'), [
        {'feature': 'photo_ai', 'source': 'camera'},
      ]);
    });

    testWidgets('찾은 음식을 사용자가 모두 지운 것은 못 찾음으로 남기지 않는다', (tester) async {
      final analytics = FakeAnalytics.install();
      final h = _Harness(
        analyze: (_) async =>
            const FoodPhotoAnalysis(isFood: true, foods: [_kimchiStew]),
      );
      await _open(tester, h);

      await tester.drag(find.text('김치찌개'), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(_notice('모두 지웠어요'), findsOneWidget);
      expect(analytics.named('ai_scan_empty'), isEmpty);
    });

    testWidgets('로그인 전이라 횟수를 모르면 그 줄을 비운다', (tester) async {
      final h = _Harness(
        analyze: (_) async => const FoodPhotoAnalysis(isFood: false, foods: []),
        quota: null,
      );
      await _open(tester, h);

      expect(find.text('오늘 남은 횟수'), findsNothing);
      expect(_notice('사진에서 음식을 찾지 못했어요'), findsOneWidget);
    });

    testWidgets('무료 한도를 넘기면 다시 찍기를 막는다', (tester) async {
      final h = _Harness(
        analyze: (_) async =>
            throw const FoodPhotoQuotaExceeded('무료 이용은 하루 10회까지예요.'),
      );
      await _open(tester, h);

      expect(_notice('무료 이용은 하루 10회까지예요.'), findsOneWidget);
      expect(find.text('다시 시도'), findsNothing);
      final retake = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('다시 촬영'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(retake.onPressed, isNull);
    });

    testWidgets('네트워크 오류면 같은 사진으로 다시 시도할 수 있다', (tester) async {
      var calls = 0;
      final h = _Harness(
        analyze: (_) async {
          calls++;
          if (calls == 1) throw const SocketException('offline');
          return _twoFoods;
        },
      );
      await _open(tester, h);

      expect(_notice('인터넷 연결이 불안정해요'), findsOneWidget);
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      await tester.pump();

      expect(calls, 2);
      expect(find.text('인식된 음식 2개'), findsOneWidget);
    });

    testWidgets('App Check 거부면 다시 시도 대신 다른 기록 방법을 안내한다', (tester) async {
      final h = _Harness(
        analyze: (_) async => throw FirebaseFunctionsException(
          message: 'Unauthenticated',
          code: 'unauthenticated',
        ),
      );
      await _open(tester, h);

      expect(
        _notice('지금은 사진 분석을 쓸 수 없어요. 음식 검색으로 기록해주세요.'),
        findsOneWidget,
      );
      expect(find.text('다시 시도'), findsNothing);
    });

    testWidgets('분석 중에는 덮개 없는 사진 아래 카메라 불꽃이와 단계 문구를 보인다', (
      tester,
    ) async {
      final pending = Completer<FoodPhotoAnalysis>();
      final h = _Harness(analyze: (_) => pending.future);
      await _open(tester, h);

      final flame = find.byType(ScanAnalyzingFlame);
      expect(flame, findsOneWidget);
      expect(
        tester.widget<ScanAnalyzingFlame>(flame).lines,
        ScanAnalyzingFlame.foodLines,
      );
      expect(
        tester.widget<ScanAnalyzingFlame>(flame).step,
        AppMotion.scanCopyStepFood,
      );
      expect(
        find.text(keepAll(ScanAnalyzingFlame.foodLines.first)),
        findsOneWidget,
      );
      expect(find.text(keepAll(ScanAnalyzingFlame.hint)), findsOneWidget);
      // 스피너·진행 막대·사진 덮개는 없다.
      expect(find.byType(ProgressIndicator), findsNothing);
      final photo = find.byType(ScanPhotoPreview);
      expect(
        find.descendant(of: photo, matching: find.byType(ColoredBox)),
        findsNothing,
      );
      // 불꽃이는 사진(· 남은 횟수) 아래에 있다.
      expect(
        tester.getTopLeft(flame).dy,
        greaterThan(tester.getBottomLeft(photo).dy),
      );

      pending.complete(_twoFoods);
      await tester.pump();
      expect(flame, findsNothing);
    });

    testWidgets('분석 중에는 취소할 수 있다', (tester) async {
      final pending = Completer<FoodPhotoAnalysis>();
      final h = _Harness(analyze: (_) => pending.future);
      await _open(tester, h);

      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(h.popped, isTrue);
      expect(h.results.single, isNull);

      // 화면을 닫은 뒤 결과가 와도 문제없어야 한다.
      pending.complete(_twoFoods);
      await tester.pump();
    });

    testWidgets('검색 화면에서 열면 식사를 묻지 않고 음식만 돌려준다', (tester) async {
      final h = _Harness(
        analyze: (_) async => _twoFoods,
        addToPendingList: true,
      );
      await tester.pumpWidget(h.build());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('어느 식사에 기록할까요?'), findsNothing);
      await tester.tap(find.text('기록에 추가하기'));
      await tester.pumpAndSettle();

      expect(h.results.single!.mealId, isEmpty);
      expect(h.results.single!.foods.map((f) => f.name), ['김치찌개', '공기밥']);
    });

    testWidgets('처음 사진 선택을 취소하면 화면을 닫는다', (tester) async {
      final h = _Harness(
        analyze: (_) async => _twoFoods,
        pickImage: (_) async => null,
      );
      await _open(tester, h);
      await tester.pumpAndSettle();

      expect(h.popped, isTrue);
      expect(h.results.single, isNull);
    });

    testWidgets('사진 선택 중 뒤로 가서 닫히는 동안 취소가 와도 아래 화면은 남는다', (tester) async {
      final picking = Completer<XFile?>();
      final h = _Harness(
        analyze: (_) async => _twoFoods,
        pickImage: (_) => picking.future,
      );
      await _open(tester, h);

      // 앨범을 내리자마자 뒤로 스와이프한 것처럼, 선택 결과가 오기 전에 닫는다.
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      // 닫히는 애니메이션이 끝나기 전에 취소 결과가 온다.
      picking.complete(null);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('open'), findsOneWidget);
      expect(h.popped, isTrue);
      expect(h.results.single, isNull);
    });
  });
}
