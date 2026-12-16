/// 한글 문장이 좁은 폭에서 자연스럽게 줄바꿈되게 한다.
///
/// 1. 단어 안 글자 사이에 WORD JOINER(U+2060)를 넣어 띄어쓰기에서만 줄을 바꾼다.
///    Flutter 에는 CSS `word-break: keep-all` 이 없어 "입력해주세요"가
///    "입/력해주세요"처럼 갈린다.
/// 2. 같이 읽혀야 하는 낱말 사이의 띄어쓰기에서도 줄을 바꾸지 않는다
///    ([bindsToNextWord]). "알려 / 드려요", "이 / 기기에서", "끌 수 / 있어요"처럼
///    갈리지 않게 한다. 그 띄어쓰기를 줄바꿈 없는 띄어쓰기(U+00A0)로 바꾼다.
///    Flutter(SkParagraph)는 띄어쓰기를 늘 줄바꿈 자리로 봐서 '띄어쓰기 + U+2060'
///    으로는 묶이지 않는다. U+00A0 은 띄어쓰기와 폭이 같아 보이는 모양은 같다.
///
/// 묶음 하나가 한 줄보다 길면 엔진이 글자 단위로 끊으므로 묶음은
/// [maxBoundLength] 글자까지만 만든다. 문구에 이미 쓴 U+00A0 도 묶음으로 세어
/// 그 뒤에 이어 붙일지 정한다. 목록에 없는데 꼭 붙여야 하는 곳은 문구에
/// U+00A0 을 쓴다.
/// 화면 낭독기에는 원문을 넘긴다(`Text(keepAll(s), semanticsLabel: s)`).
String keepAll(String text) {
  const joiner = '⁠';
  // 줄바꿈(\n)도 단어 경계로 남겨야 해서 공백 문자 전체를 기준으로 나눈다.
  final tokens = RegExp(r'\S+|\s+').allMatches(text).map((m) => m[0]!).toList();
  final out = StringBuffer();
  // 지금 묶음(줄바꿈 없이 이어 붙인 낱말들)의 글자 수. 띄어쓰기는 세지 않는다.
  var boundLength = 0;
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    final isSpace = token.trim().isEmpty;
    if (!isSpace) {
      out.write(token.characters.join(joiner));
      boundLength += token.characters.length;
      continue;
    }
    // 문구에 쓴 줄바꿈 없는 띄어쓰기는 그대로 두고, 앞뒤를 한 묶음으로 센다.
    if (token == nbsp) {
      out.write(token);
      continue;
    }
    final prev = i > 0 ? tokens[i - 1] : null;
    final next = i + 1 < tokens.length ? tokens[i + 1] : null;
    final bind = token == ' ' &&
        prev != null &&
        next != null &&
        next.trim().isNotEmpty &&
        boundLength + next.characters.length <= maxBoundLength &&
        bindsToNextWord(prev, next);
    out.write(bind ? nbsp : token);
    if (!bind) boundLength = 0;
  }
  return out.toString();
}

/// 줄바꿈 없는 띄어쓰기(U+00A0). [keepAll] 이 묶은 띄어쓰기는 이 글자가 된다.
const String nbsp = '\u00A0';

/// [keepAll] 이 넣은 보이지 않는 글자를 빼고 원문 꼴로 돌린다. U+2060 을 빼고
/// U+00A0 을 띄어쓰기로 바꾼다(테스트에서 화면 글자를 원문과 비교할 때).
/// 문구에 직접 쓴 U+00A0 도 띄어쓰기가 되므로, 그런 원문은 원문 쪽도 이 함수에
/// 넣어 비교한다.
String keepAllPlain(String shown) =>
    shown.replaceAll('\u2060', '').replaceAll(nbsp, ' ');

/// 한 묶음의 최대 글자 수(띄어쓰기 제외). 360폭 대화창 본문 한 줄이 약 17자라
/// 글자를 키워도 한 줄에 들어가는 길이로 둔다.
const int maxBoundLength = 10;

/// [prev] 와 [next] 사이 띄어쓰기에서 줄을 바꾸지 않을지. `docs/DESIGN_RULES.md`
/// 8절 "줄바꿈"의 규칙이다.
bool bindsToNextWord(String prev, String next) {
  // 한 글자 낱말(관형사 "이·한·새", 부사 "더·안·못·꼭", 의존명사 "수·것·때")은
  // 줄 끝에 혼자 남으면 어색하다. 뒤 낱말과 붙인다.
  if (_isSingleSyllable(prev)) return true;
  // 의존명사는 앞 말에 붙는다: "먹을 때", "할 줄".
  if (_dependentNouns.contains(next)) return true;
  // 보조용언은 본용언과 붙인다: "챙겨 드려요", "허용해 주세요", "켜져 있어요".
  if (_endsWithConnective(prev) && _startsWithAuxiliary(next)) return true;
  // 숫자와 단위: "1,200 kcal", "3 끼".
  if (_endsWithDigit(prev) && next.characters.length <= 4) return true;
  return false;
}

const _dependentNouns = {'수', '것', '거', '줄', '때', '데', '뿐', '듯', '척', '채', '적'};

/// 보조용언의 첫 음절. 주다·드리다·보다·두다·놓다·있다·없다·않다·싶다·버리다.
const _auxiliaryStarts = {
  '주', '줘', '줄', '줍', '준', '줬', //
  '드', //
  '보', '봐', '볼', '봅', '본', '봤', //
  '두', '둬', '둘', '뒀', //
  '놓', '놔', '놨', //
  '있', '없', '않', '싶', '버',
};

bool _isSingleSyllable(String word) =>
    word.characters.length == 1 && _isHangulSyllable(word.runes.first);

bool _startsWithAuxiliary(String word) =>
    _auxiliaryStarts.contains(word.characters.first);

/// 본용언이 보조용언 앞에서 끝나는 꼴: "-아/-어"(줄어든 "해·려·져·줘" 포함),
/// "-고", "-게", "-지".
bool _endsWithConnective(String word) {
  final last = word.runes.last;
  if (!_isHangulSyllable(last)) return false;
  final syllable = String.fromCharCode(last);
  if (syllable == '고' || syllable == '게' || syllable == '지') return true;
  final index = last - 0xAC00;
  final hasFinal = index % 28 != 0;
  final vowel = (index ~/ 28) % 21;
  // ㅏ ㅐ ㅓ ㅕ ㅘ ㅙ ㅝ ㅞ 로 끝나고 받침이 없다.
  return !hasFinal && const {0, 1, 4, 6, 9, 10, 14, 15}.contains(vowel);
}

bool _endsWithDigit(String word) {
  final last = word.runes.last;
  return last >= 0x30 && last <= 0x39;
}

bool _isHangulSyllable(int rune) => rune >= 0xAC00 && rune <= 0xD7A3;

extension on String {
  // package:characters 를 새로 의존하지 않으려고 rune 단위로 나눈다. 한글 음절은
  // 한 rune 이라 충분하고, 결합 문자는 이 앱 문구에 없다.
  Iterable<String> get characters => runes.map(String.fromCharCode);
}
