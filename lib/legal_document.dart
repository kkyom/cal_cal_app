/// 이용약관·개인정보 처리방침 문서와 그 마크다운 읽기.
///
/// 본문은 저장소의 `docs/terms_of_service.md`·`docs/privacy_policy.md` 를 앱에
/// 그대로 묶어(pubspec `assets`) 읽는다. 사본을 두지 않아 문서를 고치면 앱도
/// 같이 바뀐다. 마크다운 전체가 아니라 두 문서에 쓰인 것만 읽는다: `#` 제목,
/// 문단, 번호·점 목록, 표, 글자 안의 `**굵게**`·`` `코드` ``.
library;

/// 앱 안에서 보여 주는 법적 문서.
enum LegalDocument {
  terms('이용약관', 'docs/terms_of_service.md'),
  privacy('개인정보 처리방침', 'docs/privacy_policy.md');

  const LegalDocument(this.title, this.assetPath);

  /// 화면 제목. 설정 행 이름과 같다.
  final String title;

  /// pubspec `assets` 에 넣은 경로(저장소 안 원본 파일 경로와 같다).
  final String assetPath;
}

/// 문서의 한 덩어리.
sealed class LegalBlock {
  const LegalBlock();
}

/// `#`(level 1)·`##`(level 2) 제목.
final class LegalHeading extends LegalBlock {
  const LegalHeading(this.level, this.text);

  final int level;
  final String text;
}

/// 문단. 빈 줄 없이 이어진 줄은 띄어쓰기 하나로 잇는다(마크다운과 같다).
final class LegalParagraph extends LegalBlock {
  const LegalParagraph(this.text);

  final String text;
}

/// 목록 한 줄. [number] 가 있으면 번호 목록("1."), 없으면 점 목록이다.
final class LegalListItem extends LegalBlock {
  const LegalListItem(this.text, {this.number});

  final String text;
  final String? number;
}

/// 표. 머리글 줄과 나머지 줄. 줄마다 칸 수가 머리글과 같도록 맞춘다(모자라면
/// 빈 칸, 넘치면 버린다).
final class LegalTable extends LegalBlock {
  const LegalTable(this.headers, this.rows);

  final List<String> headers;
  final List<List<String>> rows;
}

final RegExp _heading = RegExp(r'^(#{1,6})\s+(.*)$');
final RegExp _bullet = RegExp(r'^\s*[*-]\s+(.*)$');
final RegExp _ordered = RegExp(r'^\s*(\d+)\.\s+(.*)$');
final RegExp _tableRow = RegExp(r'^\s*\|.*\|\s*$');
final RegExp _tableSeparator = RegExp(r'^\s*\|?(\s*:?-+:?\s*\|)+\s*:?-*:?\s*$');

/// [source](마크다운)를 덩어리 목록으로 읽는다.
List<LegalBlock> parseLegalMarkdown(String source) {
  final lines = source.replaceAll('\r\n', '\n').split('\n');
  final blocks = <LegalBlock>[];
  final paragraph = <String>[];

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(LegalParagraph(paragraph.join(' ')));
    paragraph.clear();
  }

  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      flushParagraph();
      i++;
      continue;
    }
    final heading = _heading.firstMatch(trimmed);
    if (heading != null) {
      flushParagraph();
      blocks.add(LegalHeading(heading[1]!.length, heading[2]!.trim()));
      i++;
      continue;
    }
    if (_tableRow.hasMatch(line)) {
      flushParagraph();
      final tableLines = <String>[];
      while (i < lines.length && _tableRow.hasMatch(lines[i])) {
        tableLines.add(lines[i]);
        i++;
      }
      blocks.add(_parseTable(tableLines));
      continue;
    }
    final ordered = _ordered.firstMatch(line);
    if (ordered != null) {
      flushParagraph();
      blocks.add(LegalListItem(ordered[2]!.trim(), number: '${ordered[1]}.'));
      i++;
      continue;
    }
    final bullet = _bullet.firstMatch(line);
    if (bullet != null) {
      flushParagraph();
      blocks.add(LegalListItem(bullet[1]!.trim()));
      i++;
      continue;
    }
    paragraph.add(trimmed);
    i++;
  }
  flushParagraph();
  return blocks;
}

LegalTable _parseTable(List<String> lines) {
  final rows = [
    for (final line in lines)
      if (!_tableSeparator.hasMatch(line)) _splitCells(line),
  ];
  final headers = rows.isEmpty ? const <String>[] : rows.first;
  return LegalTable(headers, [
    for (final row in rows.skip(1))
      [for (var c = 0; c < headers.length; c++) c < row.length ? row[c] : ''],
  ]);
}

List<String> _splitCells(String line) {
  var inner = line.trim();
  if (inner.startsWith('|')) inner = inner.substring(1);
  if (inner.endsWith('|')) inner = inner.substring(0, inner.length - 1);
  return [for (final cell in inner.split('|')) cell.trim()];
}

/// 글자 안의 한 토막. 굵게(`**`)와 코드(`` ` ``)는 표시만 떼고 글자는 그대로다.
final class LegalSpan {
  const LegalSpan(this.text, {this.bold = false, this.code = false});

  final String text;
  final bool bold;
  final bool code;
}

final RegExp _inline = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');

/// 한 줄 글자를 토막으로 나눈다. 짝이 맞지 않는 `**`·`` ` `` 는 글자로 둔다.
List<LegalSpan> parseLegalInline(String text) {
  final spans = <LegalSpan>[];
  var start = 0;
  for (final m in _inline.allMatches(text)) {
    if (m.start > start) spans.add(LegalSpan(text.substring(start, m.start)));
    final bold = m[1];
    spans.add(
      bold != null ? LegalSpan(bold, bold: true) : LegalSpan(m[2]!, code: true),
    );
    start = m.end;
  }
  if (start < text.length) spans.add(LegalSpan(text.substring(start)));
  return spans;
}

/// 표시를 뗀 글자(읽기 도구에 넘기는 원문).
String legalPlainText(String text) =>
    parseLegalInline(text).map((s) => s.text).join();
