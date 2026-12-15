import 'dart:async';

import 'package:cal_cal_app/food_item.dart';
import 'package:cal_cal_app/food_search_screen.dart';
import 'package:cal_cal_app/search_feedback_service.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// 음식 검색의 "검색 결과가 이상해요" 문의: 보내는 내용과 시트의 흐름.

FoodItem _item(String name, {String brand = ''}) => FoodItem.fromApiRow(
      {'FOOD_NM_KR': name, 'BRAND_DISPLAY': brand},
      name,
    );

/// 실제 Firestore 대신 받은 내용을 담아 두는 쓰기 함수로 바꿔 끼운다.
List<Map<String, Object?>> _captureWrites({Object? failWith}) {
  final written = <Map<String, Object?>>[];
  final original = SearchFeedbackService.writer;
  SearchFeedbackService.writer = (data) async {
    if (failWith != null) throw failWith;
    written.add(data);
  };
  addTearDown(() => SearchFeedbackService.writer = original);
  return written;
}

/// 문의 아이콘은 검색 결과가 떠 있을 때만 보이므로, 정해 둔 결과를 내는 검색
/// 함수로 '바나나'를 검색해 둔다.
Future<void> _pumpSearch(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: FoodSearchScreen(
        mealName: '아침',
        search: (q) async => (
          items: [_item('바나나맛우유', brand: '빙그레'), _item('바나나')],
          error: null,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.enterText(find.byType(TextField).first, '바나나');
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('검색 결과가 이상하면 알려주세요'));
  await tester.pumpAndSettle();
}

Future<void> _openSheetAndPick(WidgetTester tester, String category) async {
  await _openSheet(tester);
  await tester.tap(find.text(category));
  await tester.pump();
}

Finder _sendButton() => find.ancestor(
      of: find.text('보내기'),
      matching: find.byType(FilledButton),
    );

Future<void> _send(WidgetTester tester) async {
  await tester.ensureVisible(find.text('보내기'));
  await tester.tap(find.text('보내기'));
  // 토스트는 뜨고 사라지기까지가 한 번의 애니메이션이라, 다 흘려보내면
  // (pumpAndSettle) 사라진 뒤다. 시트가 닫힐 만큼만 흘린다.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

void main() {
  // 위젯 테스트의 가짜 시계 안에서는 플러그인 채널의 답이 오지 않아 앱 버전
  // 조회가 끝나지 않는다. 값을 미리 넣어 둔다.
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: '먹든말든',
      packageName: 'test',
      version: '2.0.0',
      buildNumber: '30',
      buildSignature: '',
    );
  });

  group('보내는 내용', () {
    test('유형·메모·검색어·떠 있던 결과만 담고 누가 보냈는지는 담지 않는다', () {
      final data = SearchFeedback(
        category: '영양성분이 틀린 것 같아요',
        note: ' 칼로리가 너무 낮아요 ',
        query: ' 바나나우유 ',
        shownResults: [_item('바나나맛우유', brand: '빙그레'), _item('바나나')],
      ).toJson(appVersion: '2.0.0 (30)', platform: 'ios');

      expect(data, {
        'category': '영양성분이 틀린 것 같아요',
        'note': '칼로리가 너무 낮아요',
        'query': '바나나우유',
        'results': ['빙그레 바나나맛우유', '바나나'],
        'appVersion': '2.0.0 (30)',
        'platform': 'ios',
      });
      expect(data.keys, isNot(contains('uid')));
    });

    test('보안 규칙의 제한을 넘지 않게 자른다', () {
      final data = SearchFeedback(
        category: '그 밖의 문제',
        note: '가' * 600,
        query: '나' * 150,
        shownResults: [for (var i = 0; i < 8; i++) _item('다' * 200)],
      ).toJson(appVersion: '1', platform: 'ios');

      expect((data['note']! as String).length, SearchFeedback.maxNoteLength);
      expect((data['query']! as String).length, SearchFeedback.maxQueryLength);
      final results = data['results']! as List;
      expect(results, hasLength(SearchFeedback.maxResults));
      expect(
        (results.first as String).length,
        SearchFeedback.maxResultLength,
      );
    });
  });

  group('전송', () {
    const feedback = SearchFeedback(
      category: '기타',
      note: '',
      query: '',
      shownResults: [],
    );

    testWidgets('쓰면 true, 서버가 거절하면 false', (tester) async {
      final written = _captureWrites();
      expect(await tester.runAsync(() => SearchFeedbackService.submit(feedback)),
          isTrue);
      expect(written.single['category'], '기타');

      SearchFeedbackService.writer =
          (_) async => throw StateError('permission-denied');
      expect(await tester.runAsync(() => SearchFeedbackService.submit(feedback)),
          isFalse);
    });

    testWidgets('답이 늦으면(연결 없음) 기기에 쌓인 것으로 보고 true', (tester) async {
      final original = SearchFeedbackService.writer;
      addTearDown(() => SearchFeedbackService.writer = original);
      SearchFeedbackService.writer = (_) => Completer<void>().future;

      bool? sent;
      unawaited(
        SearchFeedbackService.submit(feedback).then((v) => sent = v),
      );
      // 앱 버전 조회(플러그인 없음)가 먼저 끝나도록 한 번 흘린다.
      await tester.pump();
      expect(sent, isNull);
      await tester.pump(SearchFeedbackService.ackTimeout);
      await tester.pump();
      expect(sent, isTrue);
    });
  });

  group('시트', () {
    testWidgets('유형을 골라 보내면 메일 앱 없이 서버에 남기고 토스트로 알린다', (tester) async {
      final written = _captureWrites();
      await _pumpSearch(tester);
      await _openSheetAndPick(tester, '찾는 음식이 없어요');
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextField),
        ),
        '곤약젤리',
      );
      await tester.pump();
      expect(find.text('4/${SearchFeedback.maxNoteLength}'), findsOneWidget);
      await _send(tester);

      expect(written.single['category'], '찾는 음식이 없어요');
      expect(written.single['note'], '곤약젤리');
      expect(written.single['query'], '바나나');
      expect(written.single['results'], ['빙그레 바나나맛우유', '바나나']);
      expect(written.single['appVersion'], '2.0.0 (30)');
      expect(written.single.keys, isNot(contains('uid')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('문의를 보냈어요'), findsOneWidget);

      await tester.pump(AppToaster.displayDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('보내지 못하면 시트와 적은 내용을 남기고 다시 보낼 수 있다', (tester) async {
      _captureWrites(failWith: StateError('permission-denied'));
      await _pumpSearch(tester);
      await _openSheetAndPick(tester, '그 밖의 문제');
      await _send(tester);

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        find.text('문의를 보내지 못했어요. 잠시 후 다시 시도해주세요'),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(_sendButton());
      expect(button.onPressed, isNotNull);

      await tester.pump(AppToaster.displayDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('유형을 고르기 전에는 보낼 수 없다', (tester) async {
      _captureWrites();
      await _pumpSearch(tester);
      await _openSheet(tester);

      final button = tester.widget<FilledButton>(_sendButton());
      expect(button.onPressed, isNull);
    });

    testWidgets('유형 다섯 줄과 함께 보내는 결과 수·글자 수를 보인다', (tester) async {
      _captureWrites();
      await _pumpSearch(tester);
      await _openSheet(tester);

      expect(find.text('검색 결과가 이상한가요?'), findsOneWidget);
      for (final category in const [
        '브랜드, 제조사가 이상해요',
        '영양성분이 틀린 것 같아요',
        '이름이 이상해요',
        '찾는 음식이 없어요',
        '그 밖의 문제',
      ]) {
        expect(find.text(category), findsOneWidget);
        expect(category.length, lessThanOrEqualTo(SearchFeedback.maxCategoryLength));
      }
      expect(find.text(keepAll('검색어와 보인 결과 2개를 함께 보내요')), findsOneWidget);
      expect(find.text('0/${SearchFeedback.maxNoteLength}'), findsOneWidget);
    });
  });
}
