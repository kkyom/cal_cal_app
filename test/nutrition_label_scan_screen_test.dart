import 'dart:async';
import 'dart:io';

import 'package:cal_cal_app/keyboard_actions_config.dart';
import 'package:cal_cal_app/nutrition_label_ocr.dart';
import 'package:cal_cal_app/nutrition_label_scan_screen.dart';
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

const _fullReading = NutritionLabelReading(
  productName: '그릭요거트 플레인',
  kcal: 82,
  carb: 4.1,
  protein: 9.8,
  fat: 3.2,
  isPerHundred: true,
  nutrientBasis: NutritionBasis(label: '100g', amount: 100, unit: 'g'),
  totalContent: NutritionBasis(label: '총 내용량', amount: 400, unit: 'g'),
);

late Directory _tmpDir;

/// 화면이 dispose 때 사진을 지우므로 매번 새 파일을 만든다.
XFile _newPhoto() {
  final file = File(
    '${_tmpDir.path}/label_${DateTime.now().microsecondsSinceEpoch}.png',
  )..writeAsBytesSync(_kTinyPng);
  return XFile(file.path);
}

Future<void> _open(
  WidgetTester tester, {
  required Future<NutritionLabelReading> Function(File) recognize,
  bool loggedIn = true,
  Future<XFile?> Function(ImageSource)? pickImage,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: NutritionLabelScanScreen(
        pickImage: pickImage ?? (_) async => _newPhoto(),
        recognize: recognize,
        quotaStream: () => loggedIn
            ? Stream.value(
                const NutritionScanQuotaStatus(
                  isSubscribed: false,
                  remaining: 3,
                ),
              )
            : null,
      ),
    ),
  );
  // 첫 프레임 뒤 사진 선택 → 카메라 복귀 대기(50ms) → 인식까지 진행.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  await tester.pump();
}

/// 글자가 실제로 끝나는 x. 레이블처럼 `Expanded` 안 글자는 칸 폭 전체를 차지하므로
/// 글자 폭으로 센다.
double _textRight(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  return tester.getRect(text).left +
      paragraph.getMaxIntrinsicWidth(double.infinity);
}

Finder _notice(String text) => find.byWidgetPredicate(
  (w) => w is ScanNotice && w.text.contains(text),
  description: 'ScanNotice containing "$text"',
);

void main() {
  setUpAll(() {
    _tmpDir = Directory.systemTemp.createTempSync('label_scan_test');
  });

  tearDownAll(() {
    if (_tmpDir.existsSync()) _tmpDir.deleteSync(recursive: true);
  });

  group('다 읽음 (Figma 21절 A′)', () {
    testWidgets('입력 칸과 다음만 있고 다시 촬영 버튼은 없다', (tester) async {
      await _open(tester, recognize: (_) async => _fullReading);

      expect(find.text('3 / 3회'), findsOneWidget);
      expect(find.text('그릭요거트 플레인'), findsOneWidget);
      expect(find.text('다음'), findsOneWidget);
      expect(_notice('인식된 값이 표와 같은지'), findsOneWidget);
      expect(find.byType(ScanRetakeBar), findsNothing);
      expect(find.text('오류 신고'), findsNothing);
    });

    testWidgets('기준 안내는 총 내용량과 기준을 두 줄로, 기준만 굵게 보인다', (tester) async {
      await _open(tester, recognize: (_) async => _fullReading);

      Finder line(String label) => find.byWidgetPredicate(
        (w) => w is Text && (w.semanticsLabel ?? '') == label,
      );
      // 가운데점으로 잇지 않고 총 내용량 줄 아래에 기준 줄을 둔다.
      final top = tester.getRect(line('총 내용량 400g'));
      final below = tester.getRect(line('아래 수치는 100g 기준이에요'));
      expect(below.top, greaterThanOrEqualTo(top.bottom));
      expect(below.left, top.left);
      expect(find.textContaining('·'), findsNothing);

      final hint = tester.widget<Text>(line('아래 수치는 100g 기준이에요'));
      final spans = (hint.textSpan! as TextSpan).children!.cast<TextSpan>();
      final bold = spans.where(
        (t) => t.style?.fontWeight == AppFontWeight.bold,
      );
      expect(bold.map((t) => t.text), [keepAll('100g 기준')]);
    });

    testWidgets("600 부터 쓰고, '굵은 텍스트'를 켜면 기준 안내까지 모두 굵어진다", (tester) async {
      for (final bold in [false, true]) {
        if (bold) useBoldText(tester);
        await tester.pumpWidget(const SizedBox());
        await _open(tester, recognize: (_) async => _fullReading);
        expect(drawnText(tester), contains('아래 수치는'));
        expect(
          drawnThinnerThan(
            tester,
            bold ? AppFontWeight.bold : AppFontWeight.semibold,
          ),
          isEmpty,
        );
      }
    });

    for (final loggedIn in [true, false]) {
      testWidgets('제품명 칸 윗선 가운데에 빼꼼 불꽃이가 걸친다(로그인 $loggedIn)', (
        tester,
      ) async {
        await _open(
          tester,
          recognize: (_) async => _fullReading,
          loggedIn: loggedIn,
        );

        final peek = tester.getRect(find.byType(FlamePeek));
        final box = tester.getRect(find.byType(TopEdgeOverlay));
        final photo = tester.getRect(find.byType(ScanPhotoPreview));
        // 바닥(잘린 선)이 칸 윗선에 닿고, 머리는 레이블 오른쪽 빈 곳에 있다.
        expect(peek.bottom, closeTo(box.top, 0.01));
        expect(peek.center.dx, closeTo(box.center.dx, 0.01));
        expect(peek.left, greaterThan(_textRight(tester, find.text('제품명'))));
        // 남은 횟수 줄이 없어도(로그인 전) 사진에 닿지 않는다.
        expect(peek.top - photo.bottom, greaterThanOrEqualTo(AppSpacing.xs));
      });
    }
  });

  group('못 읽음 (Figma 21절 B′)', () {
    testWidgets('입력 칸 없이 빨강 안내 · 직접 입력하기 · 다시 촬영 버튼', (tester) async {
      await _open(tester, recognize: (_) async => NutritionLabelReading.empty);

      final notice = tester.widget<ScanNotice>(_notice('값을 인식하지 못했어요'));
      expect(notice.tone, ScanNoticeTone.error);
      expect(find.text('직접 입력하기'), findsOneWidget);
      expect(find.text('제품명'), findsNothing);
      expect(find.text('다음'), findsNothing);
      expect(find.byType(ScanRetakeBar), findsOneWidget);
      // 성분표가 아닌 사진은 오류가 아니라 오류 신고를 두지 않는다.
      expect(find.text('오류 신고'), findsNothing);
      // 못 읽은 화면에는 불꽃이를 두지 않는다(빈 자리가 화면 아래로 밀려 안 보였다).
      expect(find.byType(FlameMascot), findsNothing);
      expect(find.byType(FlamePeek), findsNothing);
    });

    testWidgets('직접 입력하기를 누르면 빈 칸이 열리고 못 읽었다는 안내는 사라진다', (tester) async {
      await _open(tester, recognize: (_) async => NutritionLabelReading.empty);

      await tester.tap(find.text('직접 입력하기'));
      await tester.pump();

      expect(find.text('제품명'), findsOneWidget);
      expect(find.text('다음'), findsOneWidget);
      expect(find.text('자동 계산'), findsOneWidget);
      expect(find.byType(ScanNotice), findsNothing);
      expect(find.text('직접 입력하기'), findsNothing);
      expect(find.byType(ScanRetakeBar), findsNothing);
      // 직접 입력하는 빈 칸에는 빼꼼 불꽃이를 두지 않는다.
      expect(find.byType(FlamePeek), findsNothing);
    });

    testWidgets("빈 열량 칸은 단위 없이 '자동 계산'이 좁은 폭에서도 다 보인다", (tester) async {
      await _open(tester, recognize: (_) async => NutritionLabelReading.empty);
      tester.view.physicalSize = const Size(320 * 3, 2532);
      await tester.pump();
      await tester.tap(find.text('직접 입력하기'));
      await tester.pump();

      final hint = tester.renderObject<RenderParagraph>(find.text('자동 계산'));
      expect(
        hint.size.width,
        greaterThanOrEqualTo(hint.getMaxIntrinsicWidth(double.infinity)),
      );
      expect(find.text('kcal'), findsNothing);

      // 값을 넣으면 단위가 붙고 지우면 다시 빠진다. 그동안 포커스는 그대로다.
      final field = find.ancestor(
        of: find.text('자동 계산'),
        matching: find.byType(TextField),
      );
      final kcal = tester.widget<TextField>(field);
      await tester.enterText(field, '82');
      await tester.pump();
      expect(find.text('kcal'), findsOneWidget);
      expect(kcal.focusNode!.hasFocus, isTrue);

      kcal.controller!.clear();
      await tester.pump();
      expect(find.text('kcal'), findsNothing);
      expect(kcal.focusNode!.hasFocus, isTrue);
    });

    testWidgets('서버 오류면 오류 신고를 둔다', (tester) async {
      await _open(
        tester,
        recognize: (_) async =>
            throw FirebaseFunctionsException(message: 'boom', code: 'internal'),
      );

      expect(_notice('지금은 인식이 원활하지 않아요'), findsOneWidget);
      expect(find.text('오류 신고'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
    });

    testWidgets('못 읽을 때마다 사진을 가져온 곳과 함께 Analytics 에 남긴다', (tester) async {
      final analytics = FakeAnalytics.install();
      await _open(tester, recognize: (_) async => NutritionLabelReading.empty);

      expect(analytics.named('ai_scan_empty'), [
        {'feature': 'label_scan', 'source': 'camera'},
      ]);

      await tester.tap(find.text('앨범에서 선택'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      expect(analytics.named('ai_scan_empty'), [
        {'feature': 'label_scan', 'source': 'camera'},
        {'feature': 'label_scan', 'source': 'gallery'},
      ]);
      // 오류가 아니므로 실패로는 세지 않는다.
      expect(analytics.named('ai_scan_failed'), isEmpty);
    });

    testWidgets('일부라도 읽었거나 오류면 못 읽음으로 남기지 않는다', (tester) async {
      final analytics = FakeAnalytics.install();
      await _open(
        tester,
        recognize: (_) async => const NutritionLabelReading(protein: 9.8),
      );
      expect(_notice('일부만 인식했어요'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await _open(
        tester,
        recognize: (_) async =>
            throw FirebaseFunctionsException(message: 'boom', code: 'internal'),
      );

      expect(analytics.named('ai_scan_empty'), isEmpty);
      expect(analytics.named('ai_scan_failed'), hasLength(1));
    });
  });

  group('키보드 툴바', () {
    testWidgets('칸에 포커스가 있으면 툴바 높이만큼 본문을 줄인다', (tester) async {
      await _open(tester, recognize: (_) async => _fullReading);

      AnimatedPadding bodyPadding() => tester.widget<AnimatedPadding>(
        find.ancestor(
          of: find.byType(CustomScrollView),
          matching: find.byType(AnimatedPadding),
        ),
      );
      expect(bodyPadding().padding, EdgeInsets.zero);

      await tester.tap(find.text('그릭요거트 플레인'));
      await tester.pump();
      expect(
        bodyPadding().padding,
        const EdgeInsets.only(bottom: kKeyboardActionsBarHeight),
      );

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(bodyPadding().padding, EdgeInsets.zero);
    });
  });

  group('인식 중', () {
    testWidgets('덮개 없는 사진 아래 카메라 불꽃이와 단계 문구를 보인다', (tester) async {
      final pending = Completer<NutritionLabelReading>();
      await _open(tester, recognize: (_) => pending.future);

      final flame = find.byType(ScanAnalyzingFlame);
      expect(flame, findsOneWidget);
      expect(
        tester.widget<ScanAnalyzingFlame>(flame).lines,
        ScanAnalyzingFlame.labelLines,
      );
      expect(
        find.text(keepAll(ScanAnalyzingFlame.labelLines.first)),
        findsOneWidget,
      );
      // 스피너·사진 덮개·입력 칸·안내·하단 버튼은 없다.
      expect(find.byType(ProgressIndicator), findsNothing);
      final photo = find.byType(ScanPhotoPreview);
      expect(
        find.descendant(of: photo, matching: find.byType(ColoredBox)),
        findsNothing,
      );
      expect(find.byType(AppTextField), findsNothing);
      expect(find.byType(ScanNotice), findsNothing);
      expect(find.byType(ScanRetakeBar), findsNothing);
      expect(
        tester.getTopLeft(flame).dy,
        greaterThan(tester.getBottomLeft(photo).dy),
      );

      // 성분표 간격으로 한 줄씩 넘어가 마지막 줄에서 멈춘다.
      expect(
        tester.widget<ScanAnalyzingFlame>(flame).step,
        AppMotion.scanCopyStepLabel,
      );
      for (final line in ScanAnalyzingFlame.labelLines.skip(1)) {
        await tester.pump(AppMotion.scanCopyStepLabel);
        await tester.pump(AppMotion.scanCopyFade);
        await tester.pump(AppMotion.scanCopyFade);
        expect(find.text(keepAll(line)), findsOneWidget);
      }
      await tester.pump(AppMotion.scanCopyStepLabel * 3);
      expect(
        find.text(keepAll(ScanAnalyzingFlame.labelLines.last)),
        findsOneWidget,
      );

      pending.complete(_fullReading);
      await tester.pump();
      await tester.pump();
      expect(flame, findsNothing);
      expect(find.byType(AppTextField), findsWidgets);
    });

    testWidgets('사진을 고르기 전에는 스피너도 문구도 없다', (tester) async {
      final picking = Completer<XFile?>();
      await _open(
        tester,
        recognize: (_) async => _fullReading,
        pickImage: (_) => picking.future,
      );

      expect(find.byType(ProgressIndicator), findsNothing);
      expect(find.byType(ScanAnalyzingFlame), findsNothing);
      expect(find.textContaining('읽는 중'), findsNothing);

      picking.complete(null);
      await tester.pump();
    });
  });

  group('사진 선택 취소', () {
    /// 아래 화면 위에 스캔 화면을 올린다. 스캔 화면이 닫히면 아래 화면이 보인다.
    Future<void> openOverBase(
      WidgetTester tester,
      Future<XFile?> Function(ImageSource) pickImage,
    ) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: AppTheme.light(),
          home: const Scaffold(body: Text('아래 화면')),
        ),
      );
      unawaited(
        navigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => NutritionLabelScanScreen(
              pickImage: pickImage,
              recognize: (_) async => _fullReading,
              quotaStream: () => null,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    testWidgets('처음 사진 선택을 취소하면 화면을 닫는다', (tester) async {
      await openOverBase(tester, (_) async => null);
      await tester.pumpAndSettle();

      expect(find.byType(NutritionLabelScanScreen), findsNothing);
      expect(find.text('아래 화면'), findsOneWidget);
    });

    testWidgets('사진 선택 중 뒤로 가서 닫히는 동안 취소가 와도 아래 화면은 남는다', (tester) async {
      final picking = Completer<XFile?>();
      await openOverBase(tester, (_) => picking.future);

      // 앨범을 내리자마자 뒤로 스와이프한 것처럼, 선택 결과가 오기 전에 닫는다.
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      // 닫히는 애니메이션이 끝나기 전에 취소 결과가 온다.
      picking.complete(null);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(NutritionLabelScanScreen), findsNothing);
      expect(find.text('아래 화면'), findsOneWidget);
    });
  });
}
