import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// keepAll 줄바꿈 규칙(`docs/DESIGN_RULES.md` 8절 "줄바꿈").

const _j = '⁠';
const _n = '\u00A0';

/// [keepAll] 결과를 [width] 폭에 배치했을 때의 줄들(U+2060 과 줄 끝 띄어쓰기는
/// 빼고, U+00A0 은 띄어쓰기로 바꾼다). 테스트 글꼴은 글자 하나가 글자 크기만큼
/// 넓어 폭으로 줄을 정확히 맞출 수 있다.
///
/// [bind] 가 false 면 낱말을 붙이지 않은 결과(띄어쓰기마다 줄바꿈 가능)로 잰다.
List<String> _lines(String text, double width, {bool bind = true}) {
  final shown = bind ? keepAll(text) : keepAll(text).replaceAll(_n, ' ');
  return _layoutLines(shown, width).map(keepAllPlain).map((l) => l.trim()).toList();
}

/// [shown] 을 [width] 폭에 배치한 줄들(글자 그대로).
List<String> _layoutLines(String shown, double width) {
  final painter = TextPainter(
    text: TextSpan(text: shown, style: const TextStyle(fontSize: 10)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width);
  final lines = <String>[];
  var offset = 0;
  while (offset < shown.length) {
    final range = painter.getLineBoundary(TextPosition(offset: offset));
    lines.add(shown.substring(range.start, range.end));
    if (range.end <= offset) break;
    offset = range.end;
  }
  painter.dispose();
  return lines;
}

void main() {
  group('같이 읽히는 낱말은 붙인다', () {
    test('한 글자 낱말은 뒤 낱말과', () {
      expect(bindsToNextWord('이', '기기에서'), isTrue);
      expect(bindsToNextWord('끌', '수'), isTrue);
      expect(bindsToNextWord('수', '있어요.'), isTrue);
      expect(bindsToNextWord('더', '먹을'), isTrue);
    });

    test('의존명사는 앞 낱말과', () {
      expect(bindsToNextWord('먹을', '때'), isTrue);
      expect(bindsToNextWord('할', '줄'), isTrue);
    });

    test('보조용언은 본용언과', () {
      expect(bindsToNextWord('챙겨', '드려요.'), isTrue);
      expect(bindsToNextWord('허용해', '주세요.'), isTrue);
      expect(bindsToNextWord('켜져', '있어요.'), isTrue);
      expect(bindsToNextWord('챙겨', '줄까?'), isTrue);
      expect(bindsToNextWord('하고', '있어요'), isTrue);
      expect(bindsToNextWord('먹지', '않아요'), isTrue);
    });

    test('숫자와 단위', () {
      expect(bindsToNextWord('1,200', 'kcal'), isTrue);
      expect(bindsToNextWord('3', '끼'), isTrue);
    });

    test('그 밖의 띄어쓰기에서는 줄을 바꿀 수 있다', () {
      expect(bindsToNextWord('기록이', '없으면'), isFalse);
      expect(bindsToNextWord('알림', '설정에서'), isFalse);
      // 받침이 있으면 "-아/-어" 꼴이 아니다.
      expect(bindsToNextWord('기록', '보기'), isFalse);
      expect(bindsToNextWord('다시', '입력'), isFalse);
    });
  });

  group('keepAll 결과', () {
    test('붙인 띄어쓰기는 줄바꿈 없는 띄어쓰기(U+00A0)가 된다', () {
      // '띄어쓰기 + U+2060' 은 Flutter 가 줄바꿈 자리로 봐서 묶이지 않는다.
      expect(keepAll('챙겨 드려요'), '챙$_j겨$_n드$_j려$_j요');
      expect(keepAll('다시 입력'), '다$_j시 입$_j력');
    });

    test('keepAllPlain 은 원문으로 돌린다(찾기·비교용)', () {
      const s = '이 기기에서 받으려면 알림을 허용해 주세요.';
      expect(keepAll(s), isNot(s));
      expect(keepAllPlain(keepAll(s)), s);
    });

    test('줄바꿈(\\n)과 두 칸 띄어쓰기는 붙이지 않는다', () {
      expect(keepAll('이\n기기'), '이\n기$_j기');
      expect(keepAll('이  기기'), '이  기$_j기');
    });

    test('문구에 쓴 줄바꿈 없는 띄어쓰기(U+00A0)는 그대로 둔다', () {
      expect(keepAll('불꽃이$_n위젯'), '불$_j꽃$_j이$_n위$_j젯');
      expect(_lines('지금 바로 불꽃이$_n위젯', 80), ['지금 바로', '불꽃이 위젯']);
    });

    test('문구에 쓴 U+00A0 도 묶음 길이에 센다', () {
      // '상태에서 할 수 있어요.' 는 U+00A0 앞뒤까지 한 묶음(10글자)이다.
      expect(
        keepAll('상태에서$_n할 수 있어요.').replaceAll(_j, ''),
        '상태에서$_n할$_n수$_n있어요.',
      );
      // 문구에 쓴 묶음이 이미 길면 그 뒤에는 이어 붙이지 않는다.
      expect(
        keepAll('일이삼사오육칠팔$_n할 수').replaceAll(_j, ''),
        '일이삼사오육칠팔$_n할$_n수',
      );
      expect(
        keepAll('일이삼사오육칠팔구$_n할 수').replaceAll(_j, ''),
        '일이삼사오육칠팔구$_n할 수',
      );
    });

    test('묶음은 maxBoundLength 글자까지만', () {
      // 한 글자 낱말이 이어져도 끝없이 붙지 않는다.
      final shown = keepAll('이 그 저 새 한 두 세 네 다 더 꼭 잘');
      final runs = shown.split(' ');
      expect(runs.length, greaterThan(1));
      for (final run in runs) {
        expect(
          run.replaceAll(_j, '').replaceAll(_n, '').length,
          lessThanOrEqualTo(maxBoundLength),
          reason: run,
        );
      }
    });
  });

  group('묶음은 실제 배치에서도 갈리지 않는다', () {
    // 문자열만 비교하면 엔진이 묶음을 지키는지 알 수 없다. 예전 '띄어쓰기 +
    // U+2060' 묶음은 문자열은 맞았지만, 묶음이 한 줄에 들어가는 폭에서도
    // '기간이 끝날 때까지 쓸 / 수 있어요.'(폭 120)처럼 갈렸다.
    const sentences = [
      '기간이 끝날 때까지 쓸 수 있어요.',
      '언제든 끌 수 있어요. 이 기기에서 받으려면 알림을 허용해 주세요.',
      '저녁에 기록을 챙겨 드려요. 오늘은 1,200 kcal 먹었어요.',
      'Apple 계정으로 로그인한 상태에서 할 수 있어요.',
      '먹을 때 한 끼 더 먹을 수 있어요.',
    ];

    for (final s in sentences) {
      test(s, () {
        final shown = keepAll(s);
        // 묶음(줄을 바꿔도 되는 띄어쓰기 사이) 가운데 가장 긴 것의 폭. 묶음이
        // 한 줄에 들어가는 폭만 본다. 예전 표기('띄어쓰기 + U+2060')도 묶음으로
        // 읽어, 되돌렸을 때 묶음이 들어가는 폭에서 실패하게 한다.
        final longest = shown
            .replaceAll(' $_j', _n)
            .split(' ')
            .map((run) => run.replaceAll(_j, '').length * 10.0)
            .reduce((a, b) => a > b ? a : b);
        for (var width = longest; width <= 400; width += 0.5) {
          final lines = _layoutLines(shown, width);
          // 묶음 안에서 줄이 바뀌면 앞 줄이 U+00A0·U+2060 으로 끝나거나 다음
          // 줄이 그 글자로 시작한다(예전 방식은 다음 줄이 U+2060 으로 시작).
          for (var i = 1; i < lines.length; i++) {
            final before = lines[i - 1], after = lines[i];
            expect(
              before.endsWith(_n) ||
                  before.endsWith(_j) ||
                  after.startsWith(_n) ||
                  after.startsWith(_j),
              isFalse,
              reason: '폭 $width: ${lines.map(keepAllPlain).join(' / ')}',
            );
          }
        }
      });
    }
  });

  group('좁은 폭에서 어색하게 끊기지 않는다', () {
    // 폭 80 = 글자 8개. 붙이지 않으면 어색한 자리에서 갈리는 문장들이다.
    void expectLines(String text, List<String> before, List<String> after) {
      expect(_lines(text, 80, bind: false), before, reason: '붙이기 전');
      expect(_lines(text, 80), after, reason: '붙인 뒤');
    }

    test('챙겨 / 드려요', () {
      expectLines(
        '그날 챙겨 드려요.',
        ['그날 챙겨', '드려요.'],
        ['그날', '챙겨 드려요.'],
      );
    });

    test('끌 수 / 있어요', () {
      expectLines(
        '언제든 끌 수 있어요.',
        ['언제든 끌 수', '있어요.'],
        ['언제든', '끌 수 있어요.'],
      );
    });

    test('이 / 기기에서', () {
      expectLines(
        '있어요. 이 기기에서',
        ['있어요. 이', '기기에서'],
        ['있어요.', '이 기기에서'],
      );
    });

    test('허용해 / 주세요', () {
      expectLines(
        '알림을 허용해 주세요.',
        ['알림을 허용해', '주세요.'],
        ['알림을', '허용해 주세요.'],
      );
    });
  });
}
