import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'legal_document.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 이용약관·개인정보 처리방침 화면을 지금 화면(또는 대화창) 위에 연다. 뒤로
/// 가면 연 자리(설정, 서비스 이용 동의 창, 구독 화면)가 그대로 남아 있다.
Future<void> openLegalDocument(BuildContext context, LegalDocument document) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LegalDocumentScreen(document: document),
    ),
  );
}

/// 법적 문서를 글로 보여 주는 화면(앱 안 브라우저가 아니다).
///
/// 본문은 앱에 묶은 마크다운([LegalDocument.assetPath])을 읽어 그린다. 읽기는
/// 거의 바로 끝나므로 기다리는 동안 아무것도 띄우지 않고(스피너 없음) 제목만
/// 보인다. 한 번 읽은 문서는 기억해 두어 다시 열 때는 첫 프레임부터 본문이다.
class LegalDocumentScreen extends StatefulWidget {
  const LegalDocumentScreen({
    super.key,
    required this.document,
    @visibleForTesting this.load,
  });

  final LegalDocument document;

  /// 문서 읽기(기본: 앱에 묶은 파일). 테스트에서 바꿔 넣는다.
  final Future<String> Function(String assetPath)? load;

  @override
  State<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

class _LegalDocumentScreenState extends State<LegalDocumentScreen> {
  /// 읽어 둔 문서(기본 읽기만).
  static final Map<LegalDocument, List<LegalBlock>> _cache = {};

  List<LegalBlock>? _blocks;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.load == null) _blocks = _cache[widget.document];
    if (_blocks == null) _read();
  }

  Future<void> _read() async {
    try {
      final source = await (widget.load ?? rootBundle.loadString)(
        widget.document.assetPath,
      );
      final blocks = parseLegalMarkdown(source);
      if (widget.load == null) _cache[widget.document] = blocks;
      if (mounted) setState(() => _blocks = blocks);
    } catch (e) {
      debugPrint('법적 문서 읽기 실패: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _blocks;
    return Scaffold(
      appBar: AppBar(title: Text(widget.document.title)),
      body: ResponsiveContent(
        child: _failed
            ? Padding(
                padding: SettingsGroup.listPadding(context),
                child: Text(
                  keepAll(_failedMessage),
                  semanticsLabel: _failedMessage,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: AppFontWeight.bold,
                    color: AppColors.textSecondary,
                  ),
                ),
              )
            : ListView(
                padding: SettingsGroup.listPadding(context),
                children: [if (blocks != null) ..._buildBlocks(blocks)],
              ),
      ),
    );
  }

  static const String _failedMessage = '문서를 불러오지 못했어요';

  /// 문서 제목(`#`)은 화면 제목이 대신하므로 본문에 다시 쓰지 않는다.
  List<Widget> _buildBlocks(List<LegalBlock> blocks) {
    final widgets = <Widget>[];
    LegalBlock? previous;
    for (final block in blocks) {
      if (block is LegalHeading && block.level == 1) continue;
      final gap = switch (block) {
        _ when previous == null => 0.0,
        LegalHeading() => AppSpacing.xl,
        LegalListItem() when previous is LegalListItem => AppSpacing.xs,
        _ when previous is LegalHeading => AppSpacing.xs,
        _ => AppSpacing.sm,
      };
      widgets.add(
        Padding(
          padding: EdgeInsets.only(top: gap),
          child: switch (block) {
            LegalHeading() => _LegalText(
              block.text,
              style: AppTextStyles.title.copyWith(color: AppColors.textStrong),
              header: true,
            ),
            LegalParagraph() => _LegalText(block.text),
            LegalListItem() => _LegalListRow(item: block),
            LegalTable() => _LegalTableView(table: block),
          },
        ),
      );
      previous = block;
    }
    return widgets;
  }
}

/// 본문 글자 기본 모양. 길게 읽는 글이라 앱 기본값(600)을 따르지 않는다.
final TextStyle _bodyStyle = AppTextStyles.body.copyWith(
  color: AppColors.textPrimary,
  fontWeight: AppFontWeight.medium,
  height: AppLineHeight.relaxed,
);

/// 한 덩어리의 글자. `**굵게**` 는 굵게, `` `코드` `` 는 표시만 떼고 그대로
/// 그린다. 띄어쓰기에서만 줄을 바꾸고([keepAll]) 읽기 도구에는 원문을 넘긴다.
class _LegalText extends StatelessWidget {
  const _LegalText(this.text, {this.style, this.header = false});

  final String text;
  final TextStyle? style;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final spans = parseLegalInline(text);
    final plain = spans.map((s) => s.text).join();
    final rich = Text.rich(
      TextSpan(
        children: [
          for (final span in spans)
            TextSpan(
              text: keepAll(span.text),
              style: span.bold
                  ? const TextStyle(fontWeight: AppFontWeight.bold)
                  : null,
            ),
        ],
      ),
      semanticsLabel: plain,
      style: style ?? _bodyStyle,
    );
    return header ? Semantics(header: true, child: rich) : rich;
  }
}

/// 목록 한 줄: 번호(또는 점) 칸 + 글자. 둘째 줄부터는 글자 시작에 맞춘다.
class _LegalListRow extends StatelessWidget {
  const _LegalListRow({required this.item});

  final LegalListItem item;

  @override
  Widget build(BuildContext context) {
    final marker = item.number ?? '•';
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: MediaQuery.textScalerOf(context).scale(AppSpacing.lg),
            ),
            child: Text(marker, style: _bodyStyle),
          ),
          const SizedBox(width: AppSpacing.xxs),
          Expanded(child: _LegalText(item.text)),
        ],
      ),
    );
  }
}

/// 표. 좁은 화면과 큰 글자에서도 넘치지 않게 가로로 늘어놓지 않고 줄마다 흰
/// 카드에 '머리글 / 값'을 위아래로 쌓는다. 첫 칸 값(제공받는 자·수탁자)은
/// 굵게 둔다. 두 칸짜리 표(구분 | 내용)는 항목 이름과 값의 목록이라 카드 하나에
/// '항목 이름 / 값'을 쌓는다(머리글 '구분'·'내용'은 그 틀을 가리킬 뿐이라 쓰지
/// 않는다).
class _LegalTableView extends StatelessWidget {
  const _LegalTableView({required this.table});

  final LegalTable table;

  @override
  Widget build(BuildContext context) {
    if (table.headers.length == 2) {
      return _card([for (final row in table.rows) _field(row[0], row[1])]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < table.rows.length; r++) ...[
          if (r > 0) const SizedBox(height: AppSpacing.xs),
          _card([
            for (var c = 0; c < table.headers.length; c++)
              _field(table.headers[c], table.rows[r][c], strong: c == 0),
          ]),
        ],
      ],
    );
  }

  Widget _card(List<Widget> fields) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            fields[i],
          ],
        ],
      ),
    ),
  );

  Widget _field(String label, String value, {bool strong = false}) =>
      MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _LegalText(
              label,
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
                fontWeight: AppFontWeight.medium,
                height: AppLineHeight.normal,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            _LegalText(
              value,
              style: strong
                  ? _bodyStyle.copyWith(fontWeight: AppFontWeight.semibold)
                  : _bodyStyle,
            ),
          ],
        ),
      );
}
