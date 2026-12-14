import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// keepAll 줄바꿈 규칙(`docs/DESIGN_RULES.md` 8절 "줄바꿈").

const _j = '⁠';

/// [keepAll] 결과를 [width] 폭에 배치했을 때의 줄들(U+2060 과 줄 끝 띄어쓰기는 뺀다).
/// 테스트 글꼴은 글자 하나가 글자 크기만큼 넓어 폭으로 줄을 정확히 맞출 수 있다.
///
/// [bind] 가 false 면 낱말을 붙이지 않은 예전 결과(띄어쓰기마다 줄바꿈 가능)로 잰다.
List<String> _lines(String text, double width, {bool bind = true}) {
  final shown = bind ? keepAll(text) : keepAll(text).replaceAll(' $_j', ' ');
  final painter = TextPainter(
    text: TextSpan(text: shown, style: const TextStyle(fontSize: 10)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width);
  final lines = <String>[];
  var offset = 0;
  while (offset < shown.length) {
    final range = painter.getLineBoundary(TextPosition(offset: offset));
    lines.add(shown.substring(range.start, range.end).replaceAll(_j, '').trim());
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
    test('붙인 띄어쓰기 뒤에만 U+2060 이 더 붙는다', () {
      expect(keepAll('챙겨 드려요'), '챙$_j겨 $_j드$_j려$_j요');
      expect(keepAll('다시 입력'), '다$_j시 입$_j력');
    });

    test('U+2060 을 빼면 원문과 같다(찾기·낭독용)', () {
      const s = '이 기기에서 받으려면 알림을 허용해 주세요.';
      expect(keepAll(s).replaceAll(_j, ''), s);
    });

    test('줄바꿈(\\n)과 두 칸 띄어쓰기는 붙이지 않는다', () {
      expect(keepAll('이\n기기'), '이\n기$_j기');
      expect(keepAll('이  기기'), '이  기$_j기');
    });

    test('문구에 쓴 줄바꿈 없는 띄어쓰기(U+00A0)는 그대로 둔다', () {
      expect(keepAll('불꽃이\u00A0위젯'), '불$_j꽃$_j이\u00A0위$_j젯');
      expect(
        _lines('지금 바로 불꽃이\u00A0위젯', 80),
        ['지금 바로', '불꽃이\u00A0위젯'],
      );
    });

    test('묶음은 maxBoundLength 글자까지만', () {
      // 한 글자 낱말이 이어져도 끝없이 붙지 않는다.
      final shown = keepAll('이 그 저 새 한 두 세 네 다 더 꼭 잘');
      final runs = shown.split(RegExp(r' (?!⁠)'));
      for (final run in runs) {
        expect(
          run.replaceAll(_j, '').replaceAll(' ', '').length,
          lessThanOrEqualTo(maxBoundLength),
          reason: run,
        );
      }
    });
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
