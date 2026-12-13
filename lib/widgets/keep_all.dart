/// 한글 문장이 좁은 폭에서 음절 단위로 끊기지 않고 띄어쓰기에서만 줄바꿈되게
/// 단어 안 글자 사이에 WORD JOINER(U+2060)를 넣는다.
///
/// Flutter 에는 CSS `word-break: keep-all` 이 없어 "입력해주세요"가 "입/력해주세요"
/// 처럼 갈린다. 한 단어가 한 줄보다 길면 엔진이 알아서 글자 단위로 끊는다.
/// 화면 낭독기에는 원문을 넘긴다(`Text(keepAll(s), semanticsLabel: s)`).
String keepAll(String text) {
  const joiner = '\u2060';
  // 줄바꿈(\n)도 단어 경계로 남겨야 해서 공백 문자 전체를 기준으로 나눈다.
  return text.replaceAllMapped(
    RegExp(r'\S+'),
    (m) => m[0]!.characters.join(joiner),
  );
}

extension on String {
  // package:characters 를 새로 의존하지 않으려고 rune 단위로 나눈다. 한글 음절은
  // 한 rune 이라 충분하고, 결합 문자는 이 앱 문구에 없다.
  Iterable<String> get characters => runes.map(String.fromCharCode);
}
