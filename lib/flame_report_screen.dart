import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle, ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'analytics_service.dart';
import 'flame_report.dart';
import 'flame_report_copy.dart';
import 'flame_report_pdf.dart';
import 'flame_report_share.dart';
import 'flame_status.dart';
import 'number_text.dart';
import 'record_share_sheet.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 불꽃이 리포트(구독 전용, Figma 18절 · 모양은 34절 라 안). 기록 탭 달 요약
/// 카드를 누르면 루트 Navigator 로 올라와 하단 메뉴바를 덮는다.
///
/// 카드 여섯 장: 불꽃이 한마디(밤색) → 지난달과 비교 → 기록한 날(불꽃이 그림표)
/// → 하루 평균(날마다 막대) → 탄단지 비율(원 그래프) → 자주 먹는 음식(시상대).
/// 받은 [report]를 그리기만 하고 기록을 읽지 않는다. 퍼센트는 탄단지 비율에만
/// 쓰고, 분모(/31)·기록 없는 날 수는 어디에도 쓰지 않는다.
///
/// [onUnlock]을 주면 무료 미리보기로 연다(Figma 55절): 찾은 것 첫 줄과 기록한 날
/// 카드만 보이고, 나머지 찾은 것은 주제만, 나머지 카드 넷은 정해진 모양만 보인다.
/// 잠긴 카드는 리포트 값을 받지 않는다(읽기 도구로도 새지 않는다). 구독하면 그
/// 자리에서 전부 열린다.
class FlameReportScreen extends StatefulWidget {
  const FlameReportScreen({
    super.key,
    required this.report,
    this.capture = captureFlameReportImage,
    this.send = sendRecordShareImage,
    this.makePdf = makeFlameReportPdf,
    this.sendPdf = sendFlameReportPdf,
    this.onUnlock,
  });

  final FlameReport report;

  /// 미리보기에서 "구독하고 전체 보기"나 잠긴 카드를 누르면 불린다. null 이면
  /// 처음부터 전부 보인다(구독자).
  final FlameReportUnlock? onUnlock;

  /// 리포트 그림을 PNG 로 찍는다(기본 [captureFlameReportImage]). 테스트가
  /// 바꿔 끼운다.
  final FlameReportCapture capture;

  /// 찍은 PNG 를 OS 공유 창으로 넘긴다(기본 [sendRecordShareImage]).
  final RecordShareSender send;

  /// 리포트를 PDF 로 만든다(기본 [makeFlameReportPdf]). 테스트가 바꿔 끼운다.
  final FlameReportPdfMaker makePdf;

  /// 만든 PDF 를 OS 공유 창으로 넘긴다(기본 [sendFlameReportPdf]).
  final RecordShareSender sendPdf;

  static Route<void> route(FlameReport report, {FlameReportUnlock? onUnlock}) =>
      MaterialPageRoute<void>(
        builder: (_) => FlameReportScreen(report: report, onUnlock: onUnlock),
      );

  @override
  State<FlameReportScreen> createState() => _FlameReportScreenState();
}

/// 리포트 그림([FlameReportShareImage])을 PNG 로 찍는 함수.
typedef FlameReportCapture =
    Future<Uint8List> Function(BuildContext context, Widget image);

/// 미리보기에서 구독 화면을 여는 함수. 구독했으면(이미 구독 중이어도) true.
/// [from]은 누른 자리다.
typedef FlameReportUnlock =
    Future<bool> Function(BuildContext context, FlameReportUnlockFrom from);

/// 미리보기에서 구독 화면을 여는 자리.
enum FlameReportUnlockFrom { button, compare, average, macros, foods }

/// 카드 여섯 장과 그 사이 여백. 화면과 공유 그림이 같은 목록을 쓴다. 부를
/// 때마다 새 위젯이라, 그림에는 화면에서 눌러 둔 상태가 담기지 않는다.
List<Widget> _reportCards(FlameReport report) => [
  _CoachCard(report: report),
  const SizedBox(height: AppSpacing.md),
  _CompareCard(report: report),
  const SizedBox(height: AppSpacing.md),
  _DaysCard(month: report.current),
  const SizedBox(height: AppSpacing.md),
  _AverageCard(month: report.current),
  const SizedBox(height: AppSpacing.md),
  _MacroCard(report: report),
  const SizedBox(height: AppSpacing.md),
  _FoodsCard(foods: report.topFoods),
];

/// 리포트 PDF 두 쪽(Figma 63절 779:7942·779:8161). 첫 쪽은 한마디와 음식 이야기,
/// 둘째 쪽은 칼로리와 기록한 날이다. 그래프가 있는 하루 평균과 글이 긴 한마디가 종이
/// 폭을 다 쓰고, 나머지는 둘씩 나란히 선다.
List<FlameReportPdfPage> flameReportPdfPages(FlameReport report) {
  final through = report.isOngoing ? report.today : null;
  return [
    FlameReportPdfPage(
      month: report.month,
      through: through,
      page: 1,
      pageCount: 2,
      lead: _CoachCard(report: report, wide: true),
      leadBordered: false,
      left: _MacroCard(report: report),
      right: _FoodsCard(foods: report.topFoods),
    ),
    FlameReportPdfPage(
      month: report.month,
      through: through,
      page: 2,
      pageCount: 2,
      lead: _AverageCard(month: report.current, wide: true),
      left: _CompareCard(report: report),
      right: _DaysCard(month: report.current),
    ),
  ];
}

/// 무료 미리보기의 카드들. 볼 수 있는 둘(찾은 것 첫 줄, 기록한 날)을 먼저 두고
/// 잠긴 넷을 아래에 둔다. 잠긴 카드에는 리포트 값을 넘기지 않는다.
List<Widget> _previewCards(
  FlameReport report,
  ValueChanged<FlameReportUnlockFrom> onLockedTap,
) {
  final month = report.month;
  final ongoing = report.isOngoing;
  return [
    _CoachCard(report: report, preview: true),
    const SizedBox(height: AppSpacing.md),
    _DaysCard(month: report.current),
    const SizedBox(height: AppSpacing.md),
    _LockedCard(
      title: flameReportCompareTitle,
      note: flameReportCompareNote(month, ongoing: ongoing),
      onTap: () => onLockedTap(FlameReportUnlockFrom.compare),
      child: _LockedCompare(month: month),
    ),
    const SizedBox(height: AppSpacing.md),
    _LockedCard(
      title: flameReportAverageTitle,
      note: flameReportAverageNote,
      onTap: () => onLockedTap(FlameReportUnlockFrom.average),
      child: const _LockedAverage(),
    ),
    const SizedBox(height: AppSpacing.md),
    _LockedCard(
      title: flameReportMacroTitle,
      note: flameReportMacroNote,
      onTap: () => onLockedTap(FlameReportUnlockFrom.macros),
      child: const _LockedMacros(),
    ),
    const SizedBox(height: AppSpacing.md),
    _LockedCard(
      title: flameReportFoodsTitle,
      note: flameReportFoodsNote(month, ongoing: ongoing),
      onTap: () => onLockedTap(FlameReportUnlockFrom.foods),
      child: const _LockedFoods(),
    ),
  ];
}

class _FlameReportScreenState extends State<FlameReportScreen> {
  final _shareKey = GlobalKey();
  bool _sharing = false;

  /// 무료 미리보기로 보이는 중인지. 구독하면 꺼진다.
  late bool _preview = widget.onUnlock != null;
  bool _unlocking = false;

  /// 구독 화면을 연다. 구독하고 돌아오면 전부 연다.
  Future<void> _unlock(FlameReportUnlockFrom from) async {
    final onUnlock = widget.onUnlock;
    if (onUnlock == null || _unlocking) return;
    _unlocking = true;
    try {
      final unlocked = await onUnlock(context, from);
      if (!mounted || !unlocked) return;
      setState(() => _preview = false);
    } finally {
      _unlocking = false;
    }
  }

  Rect? _shareButtonRect() {
    final box = _shareKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// 이미지와 PDF 중에 고르게 하고, 고른 것을 만들어 OS 공유 창에 넘긴다. 시트나
  /// 공유 창을 그냥 닫으면 아무것도 하지 않는다. 그동안 아이콘은 색 그대로 누름만
  /// 막는다.
  Future<void> _share() async {
    if (_sharing) return;
    final toaster = AppToaster.of(context);
    setState(() => _sharing = true);
    try {
      final kind = await showFlameReportShareSheet(context);
      if (kind == null || !mounted) return;
      switch (kind) {
        case FlameReportShareKind.image:
          await _shareImage(toaster);
        case FlameReportShareKind.pdf:
          await _sharePdf(toaster);
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// 카드들을 긴 그림 한 장으로 찍어 넘긴다.
  Future<void> _shareImage(AppToaster toaster) => _send(
    toaster: toaster,
    make: (report) => widget.capture(
      context,
      FlameReportShareImage(month: report.month, cards: _reportCards(report)),
    ),
    send: widget.send,
    fileName: flameReportShareFileName(widget.report.month),
    content: AnalyticsService.shareContentReport,
    failure: '이미지를 공유하지 못했어요. 잠시 후 다시 시도해주세요',
  );

  /// 카드들을 A4 두 쪽에 담아 넘긴다.
  Future<void> _sharePdf(AppToaster toaster) => _send(
    toaster: toaster,
    make: (report) => widget.makePdf(
      context,
      flameReportPdfPages(report),
      title: flameReportPdfTitle(report.month),
    ),
    send: widget.sendPdf,
    fileName: flameReportPdfFileName(widget.report.month),
    content: AnalyticsService.shareContentReportPdf,
    failure: 'PDF를 저장하지 못했어요. 잠시 후 다시 시도해주세요',
  );

  Future<void> _send({
    required AppToaster toaster,
    required Future<Uint8List> Function(FlameReport report) make,
    required RecordShareSender send,
    required String fileName,
    required String content,
    required String failure,
  }) async {
    try {
      final file = await make(widget.report);
      // 만드는 동안 화면을 닫았으면 공유 창을 띄우지 않는다.
      if (!mounted) return;
      // 아이콘 자리는 넘기기 직전에 잰다. 시트를 띄운 채 iPad 를 돌리면 먼저 잰 자리가
      // 화면 밖이 되어 공유 창이 뜨지 않는다.
      final sent = await send(
        file,
        fileName: fileName,
        origin: _shareButtonRect(),
      );
      if (sent) unawaited(AnalyticsService.logImageShared(content: content));
    } catch (e, stack) {
      debugPrint('flame report share failed ($content): $e\n$stack');
      toaster.show(failure, kind: AppToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Scaffold(
      appBar: AppBar(
        title: Text('${report.month.month}월 리포트'),
        // 화면 끝에서 아이콘까지를 왼쪽 뒤로 아이콘과 같은 16으로 맞춘다. 그대로 두면
        // 12라 아래 카드보다 바깥으로 나간다.
        actionsPadding: const EdgeInsets.only(right: AppSpacing.xxs),
        actions: [
          if (!_preview)
            IconButton(
              key: _shareKey,
              onPressed: _sharing ? null : _share,
              icon: const Icon(LucideIcons.share),
              iconSize: AppSizes.iconNav,
              color: AppColors.textStrong,
              disabledColor: AppColors.textStrong,
              tooltip: '공유하기',
            ),
        ],
      ),
      bottomNavigationBar: _preview
          ? _UnlockBar(onPressed: () => _unlock(FlameReportUnlockFrom.button))
          : null,
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: _contentMaxWidth,
          child: ListView(
            // 구독해서 열리면 목록을 새로 만들어, 가렸던 찾은 것부터 읽게 맨 위에서
            // 시작한다.
            key: ValueKey(_preview),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xs,
              AppSpacing.screenHorizontal,
              AppSpacing.lg,
            ),
            children: _preview
                ? _previewCards(report, _unlock)
                : _reportCards(report),
          ),
        ),
      ),
    );
  }
}

/// 내용의 최대 폭(태블릿·가로). 카드와 아래 고정 버튼이 같은 폭을 쓴다.
const double _contentMaxWidth = 460;

/// 미리보기 아래 고정 버튼(구독 화면의 아래 고정 바와 같은 모양).
class _UnlockBar extends StatelessWidget {
  const _UnlockBar({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.bgApp,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        // ResponsiveContent 는 받은 높이를 다 채워 아래 바에 쓸 수 없다.
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenHorizontal,
                vertical: AppSpacing.sm,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: AppButtonStyles.primaryCta,
                  onPressed: onPressed,
                  child: const Text(flameReportUnlockLabel),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- 공통 ---

TextStyle get _bodyStyle => AppTextStyles.body.copyWith(
  color: AppColors.textStrong,
  fontWeight: AppFontWeight.bold,
  height: AppLineHeight.normal,
);

/// 정보가 든 보조 글자(이름, 날짜, 한마디의 둘째 줄).
TextStyle get _subStyle => AppTextStyles.small.copyWith(
  color: AppColors.textSecondary,
  fontWeight: AppFontWeight.bold,
  height: AppLineHeight.normal,
);

/// 기준을 알리는 안내 줄. 이 화면에서 가장 얇은 글자다.
TextStyle get _noteStyle => AppTextStyles.small.copyWith(
  color: AppColors.textSecondary,
  fontWeight: AppFontWeight.semibold,
  height: AppLineHeight.normal,
);

/// 제목 한 줄 + 내용. 흰 면(한마디 카드만 밤색 [dark]), 모서리 `xl`, 안쪽 여백
/// 좌우 `md`·위아래 `lg`. 카드 안은 묶음 안을 좁게(`xxs`~`xs`), 묶음 사이를 넓게
/// (`lg`) 띄운다. [ornament]는 카드 오른쪽 위에 얹는 장식(불티)이다.
class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.children,
    this.headline,
    this.dark = false,
    this.ornament,
    this.trailing,
    this.spread = false,
  });

  final String title;
  final List<Widget> children;

  /// 카드가 내용보다 높으면(PDF 에서 옆 카드와 높이를 맞출 때) 남는 높이를 묶음
  /// 사이에 나눈다. false 면 아래에 몰아 둔다.
  final bool spread;

  /// 제목 바로 아래 크게 보이는 결론 한 줄. 핵심이 되는 말에 형광펜을 긋는다.
  final FlameReportLine? headline;
  final bool dark;
  final Widget? ornament;

  /// 제목 줄 오른쪽 끝(잠긴 카드의 자물쇠).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ornament = this.ornament;
    final trailing = this.trailing;
    final heading = Semantics(
      container: true,
      header: true,
      child: Text(
        title,
        // 이름표처럼 한 단계 낮춰, 아래 결론이나 큰 숫자가 먼저 읽히게 한다.
        style: AppTextStyles.bodyStrong.copyWith(
          color: dark ? AppColors.textOnDarkMuted : AppColors.textSecondary,
        ),
      ),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: spread
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.start,
        children: [
          if (trailing == null)
            heading
          else
            Row(
              children: [
                Expanded(child: heading),
                const SizedBox(width: AppSpacing.xs),
                trailing,
              ],
            ),
          if (headline case final headline?) ...[
            const SizedBox(height: AppSpacing.xs),
            _MarkedLine(line: headline, style: _headlineStyle),
          ],
          SizedBox(height: headline == null ? AppSpacing.sm : AppSpacing.lg),
          ...children,
        ],
      ),
    );
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? AppColors.reportCoachSurface : AppColors.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        // 장식은 내용 아래 층에 둔다. 좁은 폭·큰 글자에서 말풍선이 두 줄로
        // 늘어 불티 자리까지 오면 말풍선이 불티를 덮는다(그 반대가 아니라).
        child: ornament == null
            ? content
            : Stack(
                children: [
                  Positioned(
                    top: ReportSparks.coachOffset.top,
                    right: ReportSparks.coachOffset.right,
                    child: ornament,
                  ),
                  content,
                ],
              ),
      ),
    );
  }
}

/// 값 대신 놓는 막대(무료 미리보기). [width]가 null 이면 부모 폭만큼.
class _HiddenBar extends StatelessWidget {
  const _HiddenBar({this.width, required this.height});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.reportLockedSoft,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
    );
  }
}

/// 범례·찾은 것 앞의 점.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.legendDot,
      height: AppSizes.legendDot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// 글자 첫 줄 가운데에 맞춘 점. [fontSize]는 옆 글자의 것이고 줄 높이는
/// [AppLineHeight.normal]로 본다.
class _LineDot extends StatelessWidget {
  const _LineDot(this.color, {required this.fontSize});

  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height:
          MediaQuery.textScalerOf(context).scale(fontSize) *
          AppLineHeight.normal,
      child: Center(child: _Dot(color)),
    );
  }
}

/// 숫자(굵게) + 단위를 기준선에 맞춘 한 줄. 칸보다 넓으면 통째로 줄인다.
class _BigValue extends StatelessWidget {
  const _BigValue({
    required this.number,
    required this.unit,
    this.numberSize = AppFontSize.hero,
    this.unitSize = AppFontSize.body,
    this.unitStrong = false,
  });

  final String number;
  final String unit;
  final double numberSize;
  final double unitSize;

  /// 단위를 숫자와 같은 굵기·색으로(퍼센트 기호).
  final bool unitStrong;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: number,
              style: TextStyle(
                fontSize: numberSize,
                fontWeight: AppFontWeight.bold,
                color: AppColors.textStrong,
              ),
            ),
            TextSpan(
              text: unit,
              style: TextStyle(
                fontSize: unitSize,
                fontWeight: unitStrong ? AppFontWeight.bold : null,
                color: unitStrong
                    ? AppColors.textStrong
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
        // 단위의 굵기는 여기서 물려준다. 조각에 직접 주면 기기의 '굵은 텍스트'가
        // 닿지 않아 단위만 얇게 남는다.
        style: const TextStyle(fontWeight: AppFontWeight.bold),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

/// 왼쪽 이름, 오른쪽 값. 읽기 도구에는 "이름 값"을 한 번에 읽힌다.
class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.value,
    this.semanticsValue,
  });

  final String label;
  final String value;

  /// 읽기 도구에 넘길 값(단위를 말로 읽힐 때).
  final String? semanticsValue;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label ${semanticsValue ?? value}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: Row(
          children: [
            Text(
              keepAll(label),
              style: AppTextStyles.body.copyWith(
                color: AppColors.textPrimary,
                fontWeight: AppFontWeight.bold,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            // 값은 남은 폭의 오른쪽 끝에 붙인다. 큰 글자에서 길어지면 그 안에서
            // 줄을 바꾼다.
            Expanded(
              child: Text(
                keepAll(value),
                textAlign: TextAlign.end,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [text]를 [style]로 한 줄에 그렸을 때의 크기(앱 글꼴·글자 배율 그대로).
Size _measureText(BuildContext context, String text, TextStyle style) =>
    _measureSpan(context, TextSpan(text: text, style: style));

/// [span]을 한 줄에 그렸을 때의 크기.
Size _measureSpan(BuildContext context, InlineSpan span) {
  final painter = TextPainter(
    text: TextSpan(style: DefaultTextStyle.of(context).style, children: [span]),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final size = painter.size;
  painter.dispose();
  return size;
}

/// [text]가 폭 [maxWidth] 안에서 [maxLines]줄에 들어가고 낱말 가운데서 끊기지도
/// 않는 가장 큰 크기를 [sizes](큰 것부터)에서 고른다. 다 안 되면 가장 작은 크기다
/// (그때는 줄이 늘어난다).
double _fittingFontSize(
  BuildContext context, {
  required String text,
  required TextStyle style,
  required List<double> sizes,
  required int maxLines,
  required double maxWidth,
}) {
  TextPainter layout(String text, double size, {int? maxLines, double? width}) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(
          context,
        ).style.merge(style).copyWith(fontSize: size),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
    )..layout(maxWidth: width ?? double.infinity);
  }

  // 낱말마다 한 줄씩 놓으면 그 폭이 가장 긴 낱말의 폭이다.
  final words = text.replaceAll(' ', '\n');
  for (final size in sizes) {
    final whole = layout(text, size, maxLines: maxLines, width: maxWidth);
    final longest = layout(words, size);
    final fits = !whole.didExceedMaxLines && longest.width <= maxWidth;
    whole.dispose();
    longest.dispose();
    if (fits) return size;
  }
  return sizes.last;
}

/// [line]의 본문을 [keepAll]로 묶은 글자와, 그 안에서 핵심이 되는 말의 자리.
({String shown, int start, int end}) _accentRange(FlameReportLine line) {
  final shown = keepAll(line.text);
  final accent = line.accent;
  final from = accent == null ? -1 : line.text.indexOf(accent);
  if (from < 0) return (shown: shown, start: 0, end: 0);
  final to = from + accent!.length;
  // keepAll 은 글자 사이에 U+2060 만 끼우므로 그것만 빼고 세면 원문 자리다.
  var plain = 0, start = 0, end = shown.length;
  for (var i = 0; i < shown.length; i++) {
    if (shown[i] == '\u2060') continue;
    if (plain == from) start = i;
    plain++;
    if (plain == to) {
      end = i + 1;
      break;
    }
  }
  return (shown: shown, start: start, end: end);
}

TextSpan _accentSpan(
  ({String shown, int start, int end}) range, {
  required Color? color,
}) => TextSpan(
  children: [
    TextSpan(text: range.shown.substring(0, range.start)),
    TextSpan(
      text: range.shown.substring(range.start, range.end),
      style: TextStyle(color: color),
    ),
    TextSpan(text: range.shown.substring(range.end)),
  ],
);

/// 카드 결론의 글자. 굵기는 카드 제목과 같고, 크기와 색, 형광펜으로 도드라진다.
TextStyle get _headlineStyle =>
    AppTextStyles.display.copyWith(fontWeight: AppFontWeight.bold);

/// 흰 카드의 결론 한 줄. 핵심이 되는 말([FlameReportLine.accent]) 뒤에 형광펜을
/// 긋는다.
class _MarkedLine extends StatelessWidget {
  const _MarkedLine({required this.line, required this.style});

  final FlameReportLine line;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final range = _accentRange(line);
    return Semantics(
      container: true,
      child: _Marker(
        start: range.start,
        end: range.end,
        child: Text.rich(
          _accentSpan(range, color: null),
          semanticsLabel: line.textLabel,
          style: style.copyWith(
            color: AppColors.textStrong,
            height: AppLineHeight.normal,
          ),
        ),
      ),
    );
  }
}

/// 자식 글자의 [start]~[end] 뒤에 형광펜 면을 깐다. 글자가 실제로 놓인 자리를
/// 물어 그리므로 줄이 갈리면 줄마다 하나씩 그린다. 글자 배경색
/// ([TextStyle.backgroundColor])은 모서리를 둥글릴 수 없고, 숫자와 한글의 글꼴이
/// 다르면 면 높이가 어긋나서 쓰지 않는다.
class _Marker extends SingleChildRenderObjectWidget {
  const _Marker({required this.start, required this.end, required super.child});

  final int start;
  final int end;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMarker(start, end);

  @override
  void updateRenderObject(BuildContext context, _RenderMarker renderObject) =>
      renderObject.setRange(start, end);
}

class _RenderMarker extends RenderProxyBox {
  _RenderMarker(this._start, this._end);

  /// 면 아래쪽에서 덜어 내는 몫(줄 높이 기준).
  static const double _bottomTrim = 0.1;

  int _start;
  int _end;

  void setRange(int start, int end) {
    if (start == _start && end == _end) return;
    _start = start;
    _end = end;
    markNeedsPaint();
  }

  static RenderParagraph? _paragraph(RenderObject? node) {
    if (node == null || node is RenderParagraph) return node as RenderParagraph?;
    RenderParagraph? found;
    node.visitChildren((child) => found ??= _paragraph(child));
    return found;
  }

  /// 형광펜 면들(줄마다 하나, 이 상자 기준).
  List<Rect> get marks {
    final text = _paragraph(child);
    if (text == null || _start >= _end) return const [];
    final lines = <Rect>[];
    // 글꼴이 바뀌는 자리마다 상자가 갈리므로 같은 줄끼리 합친다.
    for (final box in text.getBoxesForSelection(
      TextSelection(baseOffset: _start, extentOffset: _end),
      boxHeightStyle: BoxHeightStyle.max,
    )) {
      final rect = box.toRect();
      if (lines.isNotEmpty && (lines.last.top - rect.top).abs() < 1) {
        lines.last = lines.last.expandToInclude(rect);
      } else {
        lines.add(rect);
      }
    }
    final origin = text.localToGlobal(Offset.zero, ancestor: this);
    return [
      for (final r in lines)
        Rect.fromLTRB(
          r.left - AppSizes.reportMarkerBleed,
          r.top,
          // 낱말 가운데서 끊긴 줄은 끝 공백이 글자 상자 밖으로 나간다.
          math.min(r.right, text.size.width) + AppSizes.reportMarkerBleed,
          // 한글은 줄 상자의 위쪽에 앉아 아래가 더 비어 보인다.
          r.bottom - r.height * _bottomTrim,
        ).shift(origin),
    ];
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final paint = Paint()..color = AppColors.reportMarker;
    for (final rect in marks) {
      context.canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.shift(offset),
          const Radius.circular(AppRadius.xs),
        ),
        paint,
      );
    }
    super.paint(context, offset);
  }
}

// --- 1. 불꽃이 한마디 ---

class _CoachCard extends StatelessWidget {
  const _CoachCard({
    required this.report,
    this.preview = false,
    this.wide = false,
  });

  final FlameReport report;

  /// PDF 처럼 넓은 카드: 불꽃이와 말풍선을 글 오른쪽에 세로 가운데로 둔다.
  final bool wide;

  /// 무료 미리보기: 첫 줄만 온전히 보이고 나머지 찾은 것은 주제와 흐린 글자만 둔다.
  final bool preview;

  @override
  Widget build(BuildContext context) {
    const mascotHeight = AppSizes.reportMascotHeight;
    // 짚는 불꽃이(Figma 37절 나): 왼쪽 종이를 지시봉으로 짚는다. 상자 좌우 빈
    // 폭을 잘라 가로대 왼쪽 끝을 아래 글자 줄에 맞추고 말풍선을 몸통 오른쪽에
    // 붙인다. 머리 위 빈 자리는 조금 잘라 제목과 머리 사이가 벌어지지 않게 한다.
    const topCrop = AppSizes.reportMascotTopCrop;
    final all = flameReportLines(report);
    final lines = preview ? all.take(1) : all;
    final hidden = preview ? report.hiddenFindings.length : 0;
    // 말풍선 꼬리(세로 가운데)가 불꽃이 눈높이를 가리키게 둔다.
    final flame = Semantics(
      container: true,
      child: _EyeLevelRow(
        eyeY: FlamePointer.eyeY(mascotHeight) - topCrop,
        gap: AppSpacing.xs,
        children: [
          const FlamePointerTrimmed(height: mascotHeight, topCrop: topCrop),
          LightBubble(flameReportBubble(report), large: true),
        ],
      ),
    );
    final texts = [
      for (final (i, line) in lines.indexed) ...[
        if (i > 0) const SizedBox(height: AppSpacing.lg),
        // 첫 줄은 이 달의 결론이라 크게. 짚을 말이 없는 안내 줄은 그대로 둔다.
        if (i == 0 && line.accent != null)
          _CoachHeadline(line: line)
        else
          // 줄마다 본문과 보조 줄을 한 번에 읽힌다.
          _CoachLine(
            children: [
              Text(
                keepAll(line.text),
                semanticsLabel: line.textLabel,
                style: _bodyStyle.copyWith(color: AppColors.textOnDark),
              ),
              if (line.sub case final sub?) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  keepAll(sub),
                  semanticsLabel: line.subLabel,
                  style: _subStyle.copyWith(color: AppColors.textOnDarkMuted),
                ),
              ],
            ],
          ),
      ],
    ];
    return _ReportCard(
      title: '불꽃이 한마디',
      dark: true,
      ornament: const ReportSparks.coach(),
      children: [
        if (wide)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: texts,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              SizedBox(width: AppSizes.reportPdfCoachArtWidth, child: flame),
            ],
          )
        else ...[
          flame,
          const SizedBox(height: AppSpacing.md),
          ...texts,
        ],
        if (hidden > 0) ...[
          for (final (i, topic) in flameReportHiddenTopics(report).indexed) ...[
            const SizedBox(height: AppSpacing.lg),
            _HiddenLine(topic: topic, index: i),
          ],
          const SizedBox(height: AppSpacing.lg),
          MergeSemantics(
            child: Row(
              children: [
                const Icon(
                  LucideIcons.lock,
                  size: AppSizes.iconXs,
                  color: AppColors.reportCoachDot,
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    keepAll(flameReportMoreFound(hidden)),
                    semanticsLabel: flameReportMoreFound(hidden),
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textOnDark,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// 찾은 것 첫 줄: 점 없이 크게, 핵심이 되는 말만 주황으로. 음식 이름이 길어 세
/// 줄을 넘으면 글자를 줄인다(이름은 자르지 않는다). 보조 줄과 한 번에 읽힌다.
class _CoachHeadline extends StatelessWidget {
  const _CoachHeadline({required this.line});

  final FlameReportLine line;

  @override
  Widget build(BuildContext context) {
    final range = _accentRange(line);
    final style = _headlineStyle.copyWith(
      color: AppColors.textOnDark,
      height: AppLineHeight.normal,
    );
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Text.rich(
              _accentSpan(range, color: AppColors.reportCoachAccent),
              semanticsLabel: line.textLabel,
              style: style.copyWith(
                fontSize: _fittingFontSize(
                  context,
                  text: range.shown,
                  style: style,
                  sizes: const [
                    AppFontSize.display,
                    AppFontSize.headline,
                    AppFontSize.title,
                  ],
                  maxLines: 3,
                  maxWidth: constraints.maxWidth,
                ),
              ),
            ),
          ),
          if (line.sub case final sub?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              keepAll(sub),
              semanticsLabel: line.subLabel,
              style: _subStyle.copyWith(color: AppColors.textOnDarkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// 찾은 것 한 줄: 줄머리 점 + 본문과 보조 줄. 한 번에 읽힌다.
class _CoachLine extends StatelessWidget {
  const _CoachLine({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _LineDot(AppColors.reportCoachDot, fontSize: AppFontSize.body),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// 미리보기에서 가린 찾은 것 한 줄: 주제("**주말 식사**에서 찾은 것")와 흐린 글자.
/// 무엇을 찾았는지는 넘겨받지 않는다. [index]는 몇 번째 가린 줄인지(글자 길이가
/// 줄마다 다르게).
class _HiddenLine extends StatelessWidget {
  const _HiddenLine({required this.topic, required this.index});

  final FlameReportTopic topic;
  final int index;

  @override
  Widget build(BuildContext context) {
    return _CoachLine(
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: keepAll(topic.label),
                style: const TextStyle(
                  color: AppColors.textOnDark,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
              TextSpan(text: keepAll(topic.tail)),
            ],
          ),
          semanticsLabel: '${topic.label}${topic.tail}',
          style: AppTextStyles.body.copyWith(
            color: AppColors.textOnDarkMuted,
            fontWeight: AppFontWeight.bold,
            height: AppLineHeight.normal,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _BlurredText(_blurred[index % _blurred.length]),
      ],
    );
  }

  /// 흐리게 보일 글자. 실제로 찾은 문장이 아니고, 읽어 내도 찾은 것처럼 보이지
  /// 않게 뜻이 없는 글자다.
  static const List<String> _blurred = [
    '가나다 라마 바사아자 차카타 파하가나',
    '라마바사 아자차 카타 파하가 나다라',
  ];
}

/// 오른쪽 끝으로 갈수록 사라지는 흐린 글자 한 줄. 앱에서 블러와 그라데이션을 쓰는
/// 유일한 곳이다(2026-12-25 사용자 결정, DESIGN_RULES 0절 5). 읽기 도구에서 빠진다.
class _BlurredText extends StatelessWidget {
  const _BlurredText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        // 먼저 옅어지게 한 글자를 통째로 흐린다. 거꾸로 하면 번진 부분이 글자
        // 상자에서 잘린다.
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: AppSizes.reportHiddenTextBlur,
            sigmaY: AppSizes.reportHiddenTextBlur,
            tileMode: TileMode.decal,
          ),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              colors: [
                AppColors.textOnDark,
                AppColors.textOnDark,
                Colors.transparent,
              ],
              stops: [0, 0.5, 1],
            ).createShader(bounds),
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: _bodyStyle.copyWith(
                color: AppColors.reportCoachHiddenText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 불꽃이(첫 자식)와 말풍선(둘째 자식)을 [gap]을 두고 한 줄에 놓되, 말풍선의
/// 세로 가운데(꼬리)를 불꽃이 위에서 [eyeY] 내려온 눈높이에 맞춘다. 말풍선이
/// 높아 불꽃이 위로 넘치면 둘을 함께 그만큼 내리고, 불꽃이 아래로 넘치면 줄이
/// 그만큼 높아진다. 말풍선은 남은 폭 안에서 글자만큼 차지한다.
///
/// 줄 맞춤(Row)으로는 말풍선 높이를 알기 전에 자리를 정할 수 없어서 따로 둔다.
/// 아래 맞춤이면 말풍선이 두세 줄로 높아질 때 꼬리가 머리 쪽으로 올라간다.
class _EyeLevelRow extends MultiChildRenderObjectWidget {
  const _EyeLevelRow({
    required this.eyeY,
    required this.gap,
    required super.children,
  }) : assert(children.length == 2);

  final double eyeY;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderEyeLevelRow(eyeY: eyeY, gap: gap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderEyeLevelRow renderObject,
  ) {
    renderObject
      ..eyeY = eyeY
      ..gap = gap;
  }
}

class _EyeLevelParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderEyeLevelRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _EyeLevelParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _EyeLevelParentData> {
  _RenderEyeLevelRow({required double eyeY, required double gap})
    : _eyeY = eyeY,
      _gap = gap;

  double _eyeY;
  set eyeY(double v) {
    if (v == _eyeY) return;
    _eyeY = v;
    markNeedsLayout();
  }

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _EyeLevelParentData) {
      child.parentData = _EyeLevelParentData();
    }
  }

  @override
  void performLayout() {
    final flame = firstChild!;
    final bubble = childAfter(flame)!;
    flame.layout(constraints.loosen(), parentUsesSize: true);
    final left = flame.size.width + _gap;
    bubble.layout(
      BoxConstraints(maxWidth: math.max(0, constraints.maxWidth - left)),
      parentUsesSize: true,
    );
    final bubbleTop = _eyeY - bubble.size.height / 2;
    final shift = math.max(0.0, -bubbleTop);
    (flame.parentData! as _EyeLevelParentData).offset = Offset(0, shift);
    (bubble.parentData! as _EyeLevelParentData).offset = Offset(
      left,
      bubbleTop + shift,
    );
    size = constraints.constrain(
      Size(
        constraints.maxWidth,
        math.max(flame.size.height, bubbleTop + bubble.size.height) + shift,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

// --- 2. 지난달과 비교 ---

/// 지난달과 비교: 칸마다 막대 한 쌍(지난달 옅게, 이번 달 진하게)과 차이를 말로.
/// 지난달 기록이 하루라도 있으면 세 칸을 늘 다 둔다. 지난달 기록이 없으면 '이번
/// 달이 첫 기준' 안내만 둔다. 퍼센트·분모는 쓰지 않고,
/// 하루 평균은 많고 적음만 말한다(좋고 나쁨을 색으로 가르지 않는다).
class _CompareCard extends StatelessWidget {
  const _CompareCard({required this.report});

  final FlameReport report;

  @override
  Widget build(BuildContext context) {
    final c = report.comparison;
    if (c.kind == FlameReportCompareKind.firstMonth) {
      return _ReportCard(
        title: flameReportCompareTitle,
        children: [
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        keepAll(flameReportFirstMonthTitle),
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: AppFontWeight.bold,
                          height: AppLineHeight.relaxed,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(keepAll(flameReportFirstMonthBody), style: _noteStyle),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                const FlameMascot(
                  state: FlameState.growing,
                  height: AppSizes.reportCompareMascotHeight,
                ),
              ],
            ),
          ),
        ],
      );
    }
    final before = c.previousMonth.month;
    final now = before % 12 + 1;
    final cells = <_CompareCellData>[
      (
        label: '기록한 날',
        pair: c.days,
        shown: (int v) => '$v일',
        spoken: (int v) => '$v일',
        diff: flameReportCompareDays(c.days.current - c.days.previous),
        spokenDiff: flameReportCompareDays(c.days.current - c.days.previous),
      ),
      (
        label: '하루 평균',
        pair: c.averageKcal,
        shown: withThousands,
        spoken: (int v) => '$v 킬로칼로리',
        diff: flameReportCompareKcal(
          c.averageKcal.current - c.averageKcal.previous,
        ),
        spokenDiff: flameReportCompareKcalSpoken(
          c.averageKcal.current - c.averageKcal.previous,
        ),
      ),
      (
        label: '목표 근처',
        pair: c.near,
        shown: (int v) => '$v일',
        spoken: (int v) => '$v일',
        diff: flameReportCompareDays(c.near.current - c.near.previous),
        spokenDiff: flameReportCompareDays(c.near.current - c.near.previous),
      ),
    ];
    return _ReportCard(
      title: flameReportCompareTitle,
      headline: flameReportCompareHeadline(report),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, cell) in cells.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _CompareCell(
                  data: cell,
                  previousMonth: before,
                  currentMonth: now,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

typedef _CompareCellData = ({
  String label,
  ReportPair pair,
  String Function(int) shown,
  String Function(int) spoken,
  String diff,
  String spokenDiff,
});

/// 비교 한 칸: 이름 → 막대 한 쌍(위에 값, 아래 달) → 차이.
class _CompareCell extends StatelessWidget {
  const _CompareCell({
    required this.data,
    required this.previousMonth,
    required this.currentMonth,
  });

  final _CompareCellData data;
  final int previousMonth;
  final int currentMonth;

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Semantics(
      container: true,
      label:
          '${d.label}, $previousMonth월에 ${d.spoken(d.pair.previous)}, '
          '$currentMonth월에 ${d.spoken(d.pair.current)}, ${d.spokenDiff}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            keepAll(d.label),
            textAlign: TextAlign.center,
            style: _compareLabelStyle,
          ),
          const SizedBox(height: AppSpacing.xs),
          _ComparePair(
            previous: (value: d.shown(d.pair.previous), raw: d.pair.previous),
            current: (value: d.shown(d.pair.current), raw: d.pair.current),
            previousMonth: '$previousMonth월',
            currentMonth: '$currentMonth월',
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            keepAll(d.diff),
            textAlign: TextAlign.center,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle get _compareLabelStyle => AppTextStyles.small.copyWith(
  color: AppColors.textPrimary,
  fontWeight: AppFontWeight.bold,
);

TextStyle get _comparePreviousStyle => AppTextStyles.caption.copyWith(
  color: AppColors.textSecondary,
  fontWeight: AppFontWeight.bold,
);

TextStyle get _compareCurrentStyle => AppTextStyles.caption.copyWith(
  color: AppColors.textStrong,
  fontWeight: AppFontWeight.bold,
);

/// 막대 한 쌍. 큰 값이 [AppSizes.reportCompareBarMaxHeight], 작은 값은 그 비율
/// 이다. 값 글자는 막대 위 가운데에 두되, 글자가 막대보다 넓어 서로 겹치면 쌍의
/// 가운데에서 바깥으로 밀어 낸다(칸 밖으로는 나가지 않는다).
class _ComparePair extends StatelessWidget {
  const _ComparePair({
    required this.previous,
    required this.current,
    required this.previousMonth,
    required this.currentMonth,
    this.colors = const [AppColors.reportPreviousMonth, AppColors.brandPrimary],
  });

  final ({String value, int raw}) previous;
  final ({String value, int raw}) current;
  final String previousMonth;
  final String currentMonth;

  /// 지난달·이번 달 막대 색.
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const barW = AppSizes.reportCompareBarWidth;
        const gap = AppSizes.reportCompareBarGap;
        const maxH = AppSizes.reportCompareBarMaxHeight;
        final width = constraints.maxWidth;
        final top = math.max(math.max(previous.raw, current.raw), 1);
        double barHeight(int v) =>
            v <= 0 ? 0 : math.max(v / top * maxH, AppSizes.reportBarGap);
        final valueSizes = [
          _measureText(context, previous.value, _comparePreviousStyle),
          _measureText(context, current.value, _compareCurrentStyle),
        ];
        final monthSizes = [
          _measureText(context, previousMonth, _comparePreviousStyle),
          _measureText(context, currentMonth, _compareCurrentStyle),
        ];
        final valueH = math.max(valueSizes[0].height, valueSizes[1].height);
        final monthH = math.max(monthSizes[0].height, monthSizes[1].height);
        final barBottom = valueH + AppSizes.reportCompareValueGap + maxH;
        final mid = width / 2;
        final centers = [mid - gap / 2 - barW / 2, mid + gap / 2 + barW / 2];
        final heights = [barHeight(previous.raw), barHeight(current.raw)];

        // 값·달 글자는 칸의 반을 넘지 않게(넘으면 통째로 줄인다) 해서 두 글자가
        // 늘 나란히 들어가게 한다(좁은 폭·큰 글자에서 1,990과 2,010처럼
        // 비슷한 값이 겹치지 않게).
        final labelMax = math.max((width - AppSizes.reportBarGap) / 2, 0.0);
        double capped(Size size) => math.min(size.width, labelMax);

        // 값·달 글자의 왼쪽 끝: 막대 가운데에 두고, 쌍의 가운데를 넘으면
        // 바깥으로 밀고, 칸 밖으로는 나가지 않게.
        double leftOf(int i, double w) {
          final centered = centers[i] - w / 2;
          final pushed = i == 0
              ? math.min(centered, mid - AppSizes.reportBarGap / 2 - w)
              : math.max(centered, mid + AppSizes.reportBarGap / 2);
          return pushed.clamp(0.0, math.max(width - w, 0.0));
        }

        final children = <Widget>[];
        final styles = [_comparePreviousStyle, _compareCurrentStyle];
        final values = [previous.value, current.value];
        final months = [previousMonth, currentMonth];
        for (var i = 0; i < 2; i++) {
          children
            ..add(
              Positioned(
                left: centers[i] - barW / 2,
                top: barBottom - heights[i],
                width: barW,
                height: heights[i],
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors[i],
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppSizes.reportCompareBarRadius),
                    ),
                  ),
                ),
              ),
            )
            ..add(
              Positioned(
                left: leftOf(i, capped(valueSizes[i])),
                top:
                    barBottom -
                    heights[i] -
                    AppSizes.reportCompareValueGap -
                    valueSizes[i].height,
                width: capped(valueSizes[i]),
                height: valueSizes[i].height,
                child: _fitted(values[i], styles[i]),
              ),
            )
            ..add(
              Positioned(
                left: leftOf(i, capped(monthSizes[i])),
                top: barBottom + AppSizes.reportCompareMonthGap,
                width: capped(monthSizes[i]),
                height: monthSizes[i].height,
                child: _fitted(months[i], styles[i]),
              ),
            );
        }
        return SizedBox(
          width: width,
          height: barBottom + AppSizes.reportCompareMonthGap + monthH,
          child: Stack(clipBehavior: Clip.none, children: children),
        );
      },
    );
  }

  /// 한 줄 글자. 자리보다 넓으면 통째로 줄인다.
  static Widget _fitted(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false, style: style),
  );
}

// --- 3. 기록한 날 ---

/// 묶음(목표 근처·넘은 날·모자란 날·목표 없던 날)의 색. 기록한 날 그림표·점과
/// 날마다 막대가 같은 색을 쓴다.
Color _bandColor(DayBand? band) => switch (band) {
  DayBand.near => AppColors.brandPrimary,
  DayBand.over => AppColors.statusOver,
  DayBand.under => AppColors.reportUnderDay,
  null => AppColors.fillPlaceholder,
};

/// 묶음 색 면 위에 얹는 글자·눈·화살표 색. 진한 면은 밝게, 옅은 면은 진하게.
Color _onBandColor(DayBand? band) => switch (band) {
  DayBand.near || DayBand.over => AppColors.textOnDark,
  DayBand.under || null => AppColors.textStrong,
};

class _DaysCard extends StatelessWidget {
  const _DaysCard({required this.month});

  final FlameReportMonth month;

  @override
  Widget build(BuildContext context) {
    final judged = month.judgedDays > 0;
    final groups = <({String label, int days, DayBand? band, int? achieved})>[
      if (judged) ...[
        (
          label: '목표 근처',
          days: month.near,
          band: DayBand.near,
          achieved: month.achieved,
        ),
        (label: '넘은 날', days: month.over, band: DayBand.over, achieved: null),
        (
          label: '모자란 날',
          days: month.under,
          band: DayBand.under,
          achieved: null,
        ),
      ],
      // 목표 스냅샷이 없는 날(달력의 '기록만' 가운데 목표가 없던 날). 있을 때만
      // 넣어 묶음을 더한 값이 기록한 날과 같다.
      if (month.unjudged > 0)
        (label: '목표 없던 날', days: month.unjudged, band: null, achieved: null),
    ];
    // 넷이면 두 줄(둘씩), 셋까지는 한 줄.
    final perRow = groups.length > 3 ? 2 : math.max(groups.length, 3);
    return _ReportCard(
      title: '기록한 날',
      children: [
        Semantics(
          container: true,
          label: '기록한 날 ${month.recordedDays}일',
          excludeSemantics: true,
          child: _BigValue(number: '${month.recordedDays}', unit: ' 일'),
        ),
        const SizedBox(height: AppSpacing.md),
        // 날마다 불꽃이 하나. 그림은 읽기 도구에서 빠지고(FlameTally), 바로 아래
        // 칸이 묶음별 일수를 읽는다. 그림에도 라벨을 달면 같은 일수가 두 번
        // 읽힌다.
        FlameTally(
          groups: [
            for (final g in groups)
              FlameTallyGroup(
                count: g.days,
                body: _bandColor(g.band),
                eye: _onBandColor(g.band),
              ),
          ],
        ),
        for (var start = 0; start < groups.length; start += perRow) ...[
          // 그림과는 넓게, 글자가 커서 칸이 갈린 줄끼리는 좁게.
          SizedBox(height: start == 0 ? AppSpacing.lg : AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = start; i < start + perRow; i++) ...[
                if (i > start) const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: i < groups.length
                      ? _GroupCell(
                          label: groups[i].label,
                          days: groups[i].days,
                          color: _bandColor(groups[i].band),
                          achieved: groups[i].achieved,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        // 시안대로 쉼표 뒤에서 줄을 바꾼다. 폭이 넓어도 한 줄로 붙지 않게 줄을
        // 따로 둔다.
        if (judged) ...[
          Text(keepAll('목표에서 300 kcal 안쪽이면 목표 근처,'), style: _noteStyle),
          Text(keepAll('100 kcal 안쪽이면 달성이에요'), style: _noteStyle),
        ] else
          Text(keepAll('목표를 정한 뒤 기록한 날부터 나눠볼 수 있어요'), style: _noteStyle),
      ],
    );
  }
}

/// 묶음 한 칸: 색 점 + 이름, 아래 "N일". 목표 근처 칸은 그 아래 "달성 N일".
class _GroupCell extends StatelessWidget {
  const _GroupCell({
    required this.label,
    required this.days,
    required this.color,
    required this.achieved,
  });

  final String label;
  final int days;
  final Color color;
  final int? achieved;

  @override
  Widget build(BuildContext context) {
    final achieved = this.achieved;
    return Semantics(
      container: true,
      label: achieved == null
          ? '$label $days일'
          : '$label $days일, 그 가운데 달성 $achieved일',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LineDot(color, fontSize: AppFontSize.small),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(child: Text(keepAll(label), style: _subStyle)),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          _BigValue(
            number: '$days',
            unit: ' 일',
            numberSize: AppFontSize.display,
            unitSize: AppFontSize.small,
          ),
          if (achieved != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(keepAll('달성 $achieved일'), style: _subStyle),
            ),
        ],
      ),
    );
  }
}

// --- 4. 하루 평균 ---

class _AverageCard extends StatelessWidget {
  const _AverageCard({required this.month, this.wide = false});

  final FlameReportMonth month;

  /// PDF 처럼 넓은 카드: 막대를 굵게, 많이·적게 먹은 날을 나란히 둔다.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final average = month.average;
    final goal = month.goalKcal;
    final averageKcal = average?.kcal.round() ?? 0;
    final highest = month.highestDay;
    final lowest = month.lowestDay;
    Widget most(ReportDayKcal day) =>
        _DayTile(label: '가장 많이 먹은 날', day: day, high: true);
    Widget least(ReportDayKcal day) =>
        _DayTile(label: '가장 적게 먹은 날', day: day, high: false);
    return _ReportCard(
      title: flameReportAverageTitle,
      children: [
        Semantics(
          container: true,
          label: '하루 평균 $averageKcal 킬로칼로리',
          excludeSemantics: true,
          child: _BigValue(number: withThousands(averageKcal), unit: ' kcal'),
        ),
        if (goal != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          _MarkedLine(
            line: flameReportAverageHeadline(
              averageKcal - goal.round(),
              varied: month.goalKcalVaried,
            ),
            style: _headlineStyle.copyWith(fontSize: AppFontSize.title),
          ),
        ],
        if (month.dayKcals.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          _DayBarChart(
            days: month.dayKcals,
            goalKcal: goal,
            barMaxWidth: wide
                ? AppSizes.reportChartBarMaxWidthWide
                : AppSizes.reportChartBarMaxWidth,
          ),
        ],
        // 하루뿐이거나 모두 같은 값이면 견줄 두 날이 없다.
        if (highest != null && lowest != null && highest.date != lowest.date) ...[
          const SizedBox(height: AppSpacing.lg),
          if (wide)
            Row(
              children: [
                Expanded(child: most(highest)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: least(lowest)),
              ],
            )
          else ...[
            most(highest),
            const SizedBox(height: AppSpacing.xs),
            least(lowest),
          ],
        ],
        const SizedBox(height: AppSpacing.sm),
        if (goal != null) ...[
          _ValueRow(
            // 그 달 안에 목표를 바꿨으면 기록한 날 목표의 평균이다.
            label: month.goalKcalVaried ? '내 목표 평균' : '내 목표',
            value: '${flameReportKcal(goal)} kcal',
            semanticsValue: '${goal.round()} 킬로칼로리',
          ),
        ],
        // 값 줄의 아래 여백(xxs)이나 타일 아래 여백(sm)에 더해 살짝 더 띄운다.
        SizedBox(height: goal != null ? AppSpacing.sm : AppSpacing.xs),
        Text(keepAll('기록한 날만 평균에 넣어요'), style: _noteStyle),
      ],
    );
  }
}

/// 가장 많이·적게 먹은 날 타일(전체 폭 한 줄): 방향 원 → 이름과 그 아래 날짜 →
/// 오른쪽 끝에 값. 원은 많이 = 넘은 날 색 + 위 화살표, 적게 = 모자란 날 색 + 아래
/// 화살표다.
class _DayTile extends StatelessWidget {
  const _DayTile({required this.label, required this.day, required this.high});

  final String label;
  final ReportDayKcal day;
  final bool high;

  @override
  Widget build(BuildContext context) {
    final date = flameReportDate(day.date);
    final band = high ? DayBand.over : DayBand.under;
    return LayoutBuilder(
      builder: (context, constraints) => _build(
        date,
        band,
        valueMaxWidth:
            (constraints.maxWidth -
                AppSpacing.sm * 2 -
                AppSizes.reportDayTileBadge -
                AppSizes.reportDayTileGap * 2) /
            2,
      ),
    );
  }

  Widget _build(String date, DayBand band, {required double valueMaxWidth}) {
    return Semantics(
      container: true,
      label: '$label $date ${day.kcal.round()} 킬로칼로리',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.bgApp,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          children: [
            Container(
              width: AppSizes.reportDayTileBadge,
              height: AppSizes.reportDayTileBadge,
              decoration: BoxDecoration(
                color: _bandColor(band),
                shape: BoxShape.circle,
              ),
              child: Icon(
                high ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                size: AppSizes.iconSm,
                color: _onBandColor(band),
              ),
            ),
            const SizedBox(width: AppSizes.reportDayTileGap),
            // 글자를 키워 값과 한 줄에 안 들어가면 이름이 줄을 바꾼다.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(keepAll(label), style: _bodyStyle),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(keepAll(date), style: _subStyle),
                ],
              ),
            ),
            const SizedBox(width: AppSizes.reportDayTileGap),
            // 값은 줄을 바꾸지 않고, 남은 폭의 절반을 넘으면 통째로 줄인다.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: valueMaxWidth),
              child: _BigValue(
                number: flameReportKcal(day.kcal),
                unit: ' kcal',
                numberSize: AppFontSize.display,
                unitSize: AppFontSize.small,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle get _chartValueStyle => AppTextStyles.caption.copyWith(
  color: AppColors.textStrong,
  fontWeight: AppFontWeight.bold,
);

/// 그래프 아래 날짜와 오른쪽 목표 두 줄("목표" / "2,000").
TextStyle get _chartAxisStyle => AppTextStyles.caption.copyWith(
  color: AppColors.textSecondary,
  fontWeight: AppFontWeight.bold,
);

/// 누른 날 꼬리표: 날짜보다 값을 굵게. 둘의 색이 같아 굵기로만 갈린다.
TextStyle get _chartTagStyle => AppTextStyles.caption.copyWith(
  color: AppColors.textOnDark,
  fontWeight: AppFontWeight.semibold,
);

/// 바탕 글자([_chartTagStyle])는 그리거나 재는 쪽에서 준다. 조각에 직접 주면 기기의
/// '굵은 텍스트'가 날짜에 닿지 않는다.
TextSpan _tagSpan(ReportDayKcal day) {
  final tag = flameReportDayTag(day);
  return TextSpan(
    text: '${tag.date} ',
    children: [
      TextSpan(
        text: tag.value,
        style: const TextStyle(fontWeight: AppFontWeight.bold),
      ),
    ],
  );
}

/// 그래프 위에 놓는 글자 하나. [rect]는 막대가 서는 면의 왼쪽 위를 (0, 0)으로 한
/// 자리다(위로 나가면 y 가 음수).
typedef _ChartText = ({String text, Rect rect, bool strong});

/// 날마다 막대 그래프의 자리 계산. 폭과 글자 크기가 정해지면 막대·값 글자·날짜·
/// 목표 글자·꼬리표의 자리가 모두 여기서 나온다.
class _ChartGeometry {
  _ChartGeometry._({
    required this.plotWidth,
    required this.slot,
    required this.topPad,
    required this.height,
    required this.bars,
    required this.goalY,
    required this.band,
    required this.values,
    required this.connectors,
    required this.dates,
    required this.goalTexts,
    required this.tag,
  });

  factory _ChartGeometry.of(
    BuildContext context, {
    required double width,
    required List<ReportDayKcal> days,
    required double? goalKcal,
    required double barMaxWidth,
    required int? selected,
  }) {
    Size measure(String text, TextStyle style) =>
        _measureText(context, text, style);
    const plotHeight = AppSizes.reportChartHeight;
    const gap = AppSizes.reportChartLabelGap;
    final n = days.length;

    // 목표 값은 그래프 오른쪽 여백에 두 줄("목표" / "2,000")로 둔다.
    final goalName = goalKcal == null ? null : measure('목표', _chartAxisStyle);
    final goalValueText = goalKcal == null ? null : flameReportKcal(goalKcal);
    final goalValue = goalValueText == null
        ? null
        : measure(goalValueText, _chartAxisStyle);
    final goalColumn = goalName == null
        ? 0.0
        : math.max(goalName.width, goalValue!.width) + AppSpacing.xs;
    final plotWidth = math.max(width - goalColumn, 0.0);

    final slot = plotWidth / n;
    final barWidth = math.min(
      barMaxWidth,
      slot * AppSizes.reportChartBarShare,
    );
    // 목표 근처 띠(목표 ±300kcal)가 그래프 안에 다 들도록 띠 윗선까지 높이에
    // 넣는다.
    var top = goalKcal == null ? 0.0 : goalKcal + reportNearKcal;
    var hi = 0, lo = 0;
    for (var i = 0; i < n; i++) {
      if (days[i].kcal > top) top = days[i].kcal;
      if (days[i].kcal > days[hi].kcal) hi = i;
      if (days[i].kcal < days[lo].kcal) lo = i;
    }
    if (top <= 0) top = 1;
    final bars = [
      for (var i = 0; i < n; i++)
        Rect.fromLTRB(
          slot * i + (slot - barWidth) / 2,
          plotHeight -
              (days[i].kcal <= 0
                  ? 0
                  : math.max(
                      days[i].kcal / top * plotHeight,
                      AppSizes.reportBarGap,
                    )),
          slot * i + (slot + barWidth) / 2,
          plotHeight,
        ),
    ];

    // 최고·최저 값 글자. 막대 바로 위 → 이웃 막대를 피해 옆으로 → 그래도 겹치면
    // 위로 올려 가는 선으로 잇는다.
    final values = <_ChartText>[];
    final connectors = <(Offset, Offset)>[];
    void placeValue(int i) {
      final text = flameReportKcal(days[i].kcal);
      final size = measure(text, _chartValueStyle);
      final bar = bars[i];
      Rect at(double left) => Rect.fromLTWH(
        left,
        bar.top - gap - size.height,
        size.width,
        size.height,
      );
      Rect? hit(Rect r) {
        for (var j = 0; j < n; j++) {
          if (j != i && bars[j].inflate(1).overlaps(r)) return bars[j];
        }
        for (final v in values) {
          if (v.rect.inflate(gap).overlaps(r)) return v.rect;
        }
        return null;
      }

      final double centered = (bar.center.dx - size.width / 2).clamp(
        0.0,
        math.max(plotWidth - size.width, 0.0),
      );
      for (final left in [
        centered,
        // 왼쪽은 카드 안쪽 여백으로 조금 나가도 된다.
        if (i + 1 < n) bars[i + 1].left - AppSizes.reportBarGap - size.width,
        if (i > 0) bars[i - 1].right + AppSizes.reportBarGap,
      ]) {
        final r = at(left);
        if (r.left >= -AppSpacing.xs &&
            r.right <= plotWidth &&
            hit(r) == null) {
          values.add((text: text, rect: r, strong: true));
          return;
        }
      }
      var r = at(centered);
      for (var blocker = hit(r); blocker != null; blocker = hit(r)) {
        r = r.shift(Offset(0, blocker.top - gap - 1 - r.bottom));
      }
      values.add((text: text, rect: r, strong: true));
      connectors.add((
        Offset(bar.center.dx, r.bottom + 1),
        Offset(bar.center.dx, bar.top - 1),
      ));
    }

    // 최고·최저 날이 가까우면 위로 올린 최저 값의 선이 최고 값 글자를 지난다.
    // 한 글자는 제 막대 위로 올려 선으로 잇고, 다른 글자는 그 선 옆으로 비킨다.
    // 비킬 자리가 그래프 끝에 걸리면 두 글자의 역할을 바꾼다.
    void separateValues() {
      final [high, low] = values;
      final (top, bottom) = connectors.single;
      final line = Rect.fromPoints(top, bottom).inflate(AppSizes.reportBarGap);
      if (!line.overlaps(high.rect)) return;
      for (final (raised, aside) in [(lo, hi), (hi, lo)]) {
        final raisedText = raised == hi ? high : low;
        final asideText = aside == hi ? high : low;
        final x = bars[raised].center.dx;
        // 최고 값 높이라 어느 막대에도 닿지 않는다.
        final r = Rect.fromLTWH(
          aside < raised ? x - gap - asideText.rect.width : x + gap,
          high.rect.top,
          asideText.rect.width,
          asideText.rect.height,
        );
        if (r.left < -AppSpacing.xs || r.right > plotWidth) continue;
        final up = Rect.fromLTWH(
          (x - raisedText.rect.width / 2).clamp(
            0.0,
            math.max(plotWidth - raisedText.rect.width, 0.0),
          ),
          r.top - gap - 1 - raisedText.rect.height,
          raisedText.rect.width,
          raisedText.rect.height,
        );
        final highRect = raised == hi ? up : r;
        final lowRect = raised == hi ? r : up;
        values
          ..clear()
          ..add((text: high.text, rect: highRect, strong: true))
          ..add((text: low.text, rect: lowRect, strong: true));
        connectors
          ..clear()
          ..addAll([
            for (final (i, rect) in [
              if (raised == hi) (hi, highRect),
              (lo, lowRect),
            ])
              (
                Offset(bars[i].center.dx, rect.bottom + 1),
                Offset(bars[i].center.dx, bars[i].top - 1),
              ),
          ]);
        return;
      }
    }

    if (n > 0) {
      placeValue(hi);
      if (lo != hi) {
        placeValue(lo);
        if (connectors.length == 1) separateValues();
      }
    }

    // 날짜. 칸마다 들어가면 모두, 아니면 최고·최저·처음·끝만(누른 날이 있으면 그
    // 날·처음·끝). 겹치는 것은 뒤 순서부터 뺀다.
    final strongDays = selected != null ? {selected} : {hi, lo};
    final dateSizes = [
      for (final d in days) measure('${d.date.day}', _chartValueStyle),
    ];
    final widest = dateSizes.fold(0.0, (w, s) => math.max(w, s.width));
    final everyDay = widest + AppSizes.reportBarGap <= slot;
    final dateOrder = everyDay
        ? [for (var i = 0; i < n; i++) i]
        : <int>{...strongDays, 0, n - 1}.toList();
    final dates = <_ChartText>[];
    for (final i in dateOrder) {
      final size = dateSizes[i];
      final r = Rect.fromLTWH(
        (bars[i].center.dx - size.width / 2).clamp(
          0.0,
          math.max(plotWidth - size.width, 0.0),
        ),
        plotHeight + AppSpacing.xxs,
        size.width,
        size.height,
      );
      if (dates.any((d) => d.rect.inflate(AppSpacing.xxs).overlaps(r))) {
        continue;
      }
      dates.add((
        text: '${days[i].date.day}',
        rect: r,
        strong: strongDays.contains(i),
      ));
    }
    final dateHeight = dateSizes.isEmpty ? 0.0 : dateSizes.first.height;

    // 누른 날 꼬리표. 가장 큰 막대를 눌렀을 때의 자리만큼 위를 늘 비워 둬, 누를
    // 때 그래프 높이가 바뀌지 않는다.
    final tagHeight =
        measure('0', _chartTagStyle).height +
        AppSizes.reportChartTagPaddingV * 2;
    Rect? tag;
    if (selected != null) {
      final w =
          _measureSpan(
            context,
            TextSpan(style: _chartTagStyle, children: [_tagSpan(days[selected])]),
          ).width +
          AppSizes.reportChartTagPaddingH * 2;
      tag = Rect.fromLTWH(
        (bars[selected].center.dx - w / 2).clamp(
          0.0,
          // 오른쪽 목표 글자를 덮지 않게 막대가 서는 면 안에 둔다.
          math.max(plotWidth - w, 0.0),
        ),
        bars[selected].top - gap - tagHeight,
        w,
        tagHeight,
      );
    }
    var topPad = n == 0 ? 0.0 : gap + tagHeight - bars[hi].top;
    for (final v in values) {
      topPad = math.max(topPad, -v.rect.top);
    }
    topPad = math.max(topPad, 0);

    // 목표 글자: 점선 높이 가운데, 그래프 밖으로 나가지 않게.
    final goalY = goalKcal == null
        ? null
        : plotHeight - goalKcal / top * plotHeight;
    final band = goalKcal == null
        ? null
        : Rect.fromLTRB(
            0,
            plotHeight - (goalKcal + reportNearKcal) / top * plotHeight,
            plotWidth,
            plotHeight -
                math.max(goalKcal - reportNearKcal, 0) / top * plotHeight,
          );
    final goalTexts = <_ChartText>[];
    if (goalY != null) {
      final block = goalName!.height + goalValue!.height;
      final double y = (goalY - block / 2).clamp(
        -topPad,
        math.max(plotHeight - block, -topPad),
      );
      goalTexts
        ..add((
          text: '목표',
          rect: Rect.fromLTWH(
            width - goalName.width,
            y,
            goalName.width,
            goalName.height,
          ),
          strong: false,
        ))
        ..add((
          text: goalValueText!,
          rect: Rect.fromLTWH(
            width - goalValue.width,
            y + goalName.height,
            goalValue.width,
            goalValue.height,
          ),
          strong: true,
        ));
    }

    return _ChartGeometry._(
      plotWidth: plotWidth,
      slot: slot,
      topPad: topPad,
      height: topPad + plotHeight + AppSpacing.xxs + dateHeight,
      bars: bars,
      goalY: goalY,
      band: band,
      values: values,
      connectors: connectors,
      dates: dates,
      goalTexts: goalTexts,
      tag: tag,
    );
  }

  /// 막대가 서는 면의 폭(오른쪽 목표 글자 자리를 뺀 폭)과 날 하나의 칸 폭.
  final double plotWidth;
  final double slot;

  /// 막대가 서는 면 위의 여백(값 글자·꼬리표 자리)과 그래프 전체 높이.
  final double topPad;
  final double height;

  final List<Rect> bars;
  final double? goalY;

  /// 목표 근처 띠(목표 ±300kcal). 목표가 없으면 null.
  final Rect? band;
  final List<_ChartText> values;

  /// 위로 올린 값 글자와 그 막대를 잇는 선.
  final List<(Offset, Offset)> connectors;
  final List<_ChartText> dates;
  final List<_ChartText> goalTexts;

  /// 누른 날 꼬리표의 자리(글자는 그리는 쪽이 [_tagSpan]으로 만든다).
  final Rect? tag;

  /// 가로 자리 [dx]의 날. 막대가 서는 면 밖이면 null.
  int? indexAt(double dx) {
    if (bars.isEmpty || dx < 0 || dx >= plotWidth) return null;
    return (dx / slot).floor().clamp(0, bars.length - 1);
  }
}

/// 기록한 날마다 먹은 양을 세운 막대 그래프. 막대 색은 그날의 묶음, 점선은 목표,
/// 최고·최저 값은 막대 위 글자다. 막대를 누르면 그날 값이 꼬리표로 뜨고 다른
/// 막대는 옅어진다. 같은 막대를 다시 누르거나 그래프 밖을 누르면 닫힌다.
class _DayBarChart extends StatefulWidget {
  const _DayBarChart({
    required this.days,
    required this.goalKcal,
    required this.barMaxWidth,
  });

  final List<ReportDayKcal> days;
  final double? goalKcal;

  /// 기록한 날이 적어도 막대가 이보다 굵어지지 않는다.
  final double barMaxWidth;

  @override
  State<_DayBarChart> createState() => _DayBarChartState();
}

class _DayBarChartState extends State<_DayBarChart> {
  int? _selected;

  /// 누르기: 같은 막대를 다시 누르면 닫는다.
  void _select(int? index) => _show(index == _selected ? null : index);

  void _show(int? index) {
    if (index != _selected) setState(() => _selected = index);
  }

  /// 읽기 도구의 조절 동작(위·아래로 쓸기)으로 날을 하나씩 옮긴다.
  void _step(int by) => _show(_stepped(by));

  /// 지금 고른 날에서 [by]만큼 옮긴 날. 고른 날이 없으면 앞으로는 첫날, 뒤로는
  /// 끝 날이고, 양 끝에서는 더 가지 않는다.
  int? _stepped(int by) {
    final last = widget.days.length - 1;
    if (last < 0) return null;
    final from = _selected;
    return from == null ? (by > 0 ? 0 : last) : (from + by).clamp(0, last);
  }

  /// 읽기 도구에 읽힐 그날 값.
  String _spoken(int? index) {
    if (index == null) return '고른 날 없음';
    final day = widget.days[index];
    return '${day.date.day}일 ${day.kcal.round()} 킬로칼로리';
  }

  @override
  void didUpdateWidget(_DayBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.days, widget.days)) _selected = null;
  }

  Widget _text(_ChartText t, double topPad, TextStyle style) => Positioned(
    left: t.rect.left,
    top: t.rect.top + topPad,
    child: Text(t.text, maxLines: 1, softWrap: false, style: style),
  );

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final selected = _selected;
    return TapRegion(
      onTapOutside: (_) => _select(null),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final g = _ChartGeometry.of(
            context,
            width: constraints.maxWidth,
            days: days,
            goalKcal: widget.goalKcal,
            barMaxWidth: widget.barMaxWidth,
            selected: selected,
          );
          final colors = [for (final d in days) _bandColor(d.band)];
          final tag = g.tag;
          return Semantics(
            container: true,
            label: '날마다 먹은 양 그래프, 기록한 날 ${days.length}일',
            // 조절 요소로 읽힌다: 위·아래로 쓸어 날을 하나씩 옮기며 값을 듣는다.
            value: _spoken(selected),
            increasedValue: _spoken(_stepped(1)),
            decreasedValue: _spoken(_stepped(-1)),
            onIncrease: () => _step(1),
            onDecrease: () => _step(-1),
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) =>
                  _select(g.indexAt(details.localPosition.dx)),
              // 기록한 날이 많으면 칸이 좁아 한 번에 짚기 어렵다. 누른 채 옆으로
              // 끌면 손가락 아래 날로 옮겨 간다(그래프 밖으로 나가면 그대로 둔다).
              onHorizontalDragStart: (details) =>
                  _show(g.indexAt(details.localPosition.dx) ?? _selected),
              onHorizontalDragUpdate: (details) =>
                  _show(g.indexAt(details.localPosition.dx) ?? _selected),
              child: SizedBox(
                key: const ValueKey('flame-report-day-chart'),
                width: constraints.maxWidth,
                height: g.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (g.band case final band?)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _NearBandPainter(
                            band: band,
                            topPad: g.topPad,
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: Opacity(
                        opacity: selected == null
                            ? 1
                            : AppSizes.reportChartDimOpacity,
                        child: CustomPaint(
                          painter: _DayBarsPainter(
                            bars: g.bars,
                            colors: colors,
                            topPad: g.topPad,
                            skip: selected,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _DayChartLinesPainter(
                          geometry: g,
                          selected: selected,
                          selectedColor: selected == null
                              ? null
                              : colors[selected],
                        ),
                      ),
                    ),
                    if (selected == null)
                      for (final v in g.values)
                        _text(v, g.topPad, _chartValueStyle),
                    for (final d in g.dates)
                      _text(
                        d,
                        g.topPad,
                        d.strong ? _chartValueStyle : _chartAxisStyle,
                      ),
                    for (final t in g.goalTexts)
                      _text(t, g.topPad, _chartAxisStyle),
                    if (tag != null)
                      Positioned.fromRect(
                        rect: tag.shift(Offset(0, g.topPad)),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.reportDayTag,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Center(
                            child: Text.rich(
                              _tagSpan(days[selected!]),
                              style: _chartTagStyle,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 목표 근처 띠. 막대 뒤에 깔고, 누른 날이 있어도 옅게 하지 않는다.
class _NearBandPainter extends CustomPainter {
  const _NearBandPainter({required this.band, required this.topPad});

  final Rect band;
  final double topPad;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        band.shift(Offset(0, topPad)),
        const Radius.circular(AppRadius.xs),
      ),
      Paint()..color = AppColors.reportNearBand,
    );
  }

  @override
  bool shouldRepaint(_NearBandPainter old) =>
      old.band != band || old.topPad != topPad;
}

RRect _barShape(Rect bar) {
  final radius = Radius.circular(
    math.min(bar.width * AppSizes.reportChartBarRadiusShare, bar.height),
  );
  return RRect.fromRectAndCorners(bar, topLeft: radius, topRight: radius);
}

/// 막대들([skip] 하나는 빼고). 누른 날이 있으면 이 층만 옅게 그린다.
class _DayBarsPainter extends CustomPainter {
  const _DayBarsPainter({
    required this.bars,
    required this.colors,
    required this.topPad,
    required this.skip,
  });

  final List<Rect> bars;
  final List<Color> colors;
  final double topPad;
  final int? skip;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(0, topPad);
    final paint = Paint();
    for (var i = 0; i < bars.length; i++) {
      if (i == skip) continue;
      canvas.drawRRect(_barShape(bars[i]), paint..color = colors[i]);
    }
  }

  @override
  bool shouldRepaint(_DayBarsPainter old) =>
      old.skip != skip ||
      old.topPad != topPad ||
      !listEquals(old.bars, bars) ||
      !listEquals(old.colors, colors);
}

/// 바닥 선, 누른 막대, 목표 점선, 올린 값 글자를 잇는 선.
class _DayChartLinesPainter extends CustomPainter {
  const _DayChartLinesPainter({
    required this.geometry,
    required this.selected,
    required this.selectedColor,
  });

  final _ChartGeometry geometry;
  final int? selected;
  final Color? selectedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    canvas.translate(0, g.topPad);
    const plotHeight = AppSizes.reportChartHeight;
    final line = Paint()
      ..strokeWidth = AppSizes.reportChartLine
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      const Offset(0, plotHeight),
      Offset(g.plotWidth, plotHeight),
      line..color = AppColors.divider,
    );
    final selected = this.selected;
    if (selected != null) {
      canvas.drawRRect(
        _barShape(g.bars[selected]),
        Paint()..color = selectedColor!,
      );
    }
    final goalY = g.goalY;
    if (goalY != null) {
      // 글자를 지나는 조각은 그리지 않는다.
      final covered = [
        if (selected == null)
          for (final v in g.values) v.rect.inflate(AppSizes.reportBarGap),
        ?g.tag,
      ];
      const dash = AppSizes.reportChartDash;
      line.color = AppColors.textSecondary;
      for (var x = 0.0; x < g.plotWidth; x += dash * 2) {
        final end = math.min(x + dash, g.plotWidth);
        final piece = Rect.fromLTRB(x, goalY - 1, end, goalY + 1);
        if (covered.any((r) => r.overlaps(piece))) continue;
        canvas.drawLine(Offset(x, goalY), Offset(end, goalY), line);
      }
    }
    if (selected == null) {
      line.color = AppColors.textSecondary;
      for (final (from, to) in g.connectors) {
        canvas.drawLine(from, to, line);
      }
    }
  }

  @override
  bool shouldRepaint(_DayChartLinesPainter old) =>
      old.geometry != geometry || old.selected != selected;
}

// --- 5. 탄단지 비율 ---

class _MacroCard extends StatelessWidget {
  const _MacroCard({required this.report});

  final FlameReport report;

  @override
  Widget build(BuildContext context) {
    final macros = report.current.macros;
    final percents = macros == null ? null : macroKcalPercents(macros);
    if (macros == null || percents == null) {
      return _ReportCard(
        title: flameReportMacroTitle,
        children: [
          Text(
            keepAll('탄단지가 있는 기록이 없어요'),
            style: AppTextStyles.body.copyWith(
              color: AppColors.textSecondary,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ],
      );
    }
    final goals = report.goals;
    final hasGoal = goals != null && goals.carb + goals.protein + goals.fat > 0;
    final rows = [
      (
        name: '탄수화물',
        color: AppColors.macroCarbOnLight,
        percent: percents.carb,
        grams: macros.carb,
        goal: hasGoal ? goals.carb : null,
      ),
      (
        name: '단백질',
        color: AppColors.macroProteinOnLight,
        percent: percents.protein,
        grams: macros.protein,
        goal: hasGoal ? goals.protein : null,
      ),
      (
        name: '지방',
        color: AppColors.macroFatOnLight,
        percent: percents.fat,
        grams: macros.fat,
        goal: hasGoal ? goals.fat : null,
      ),
    ];
    return _ReportCard(
      title: flameReportMacroTitle,
      headline: flameReportMacroHeadline(report),
      children: [
        _Donut([for (final r in rows) (value: r.percent, color: r.color)]),
        const SizedBox(height: AppSpacing.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MacroColumn(
                  name: r.name,
                  color: r.color,
                  percent: r.percent,
                  grams: r.grams,
                  goal: r.goal,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(keepAll('탄단지가 있는 기록 기준이에요'), style: _noteStyle),
        Text(keepAll('비율은 열량으로 따져요'), style: _noteStyle),
      ],
    );
  }
}

/// 카드 가운데의 원 그래프(가운데 "내 평균"). 그림이라 읽기 도구에서 빠진다.
class _Donut extends StatelessWidget {
  const _Donut(this.parts);

  final List<({int value, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Center(
        child: SizedBox.square(
          dimension: AppSizes.reportDonut,
          child: CustomPaint(
            painter: _DonutPainter(parts),
            child: Center(
              // 고리 안쪽 폭 안에서, 글자가 커지면 통째로 줄인다.
              child: SizedBox(
                width:
                    AppSizes.reportDonut -
                    AppSizes.reportDonutStroke * 2 -
                    AppSpacing.xs,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '내 평균',
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 탄단지 칸의 이름 줄: 색 점 + 이름.
class _MacroName extends StatelessWidget {
  const _MacroName({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LineDot(color, fontSize: AppFontSize.small),
        const SizedBox(width: AppSpacing.xxs),
        // 낱말 중간에서 끊기지 않게, 칸보다 넓으면 통째로 줄인다.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              name,
              maxLines: 1,
              style: AppTextStyles.small.copyWith(
                color: AppColors.textPrimary,
                fontWeight: AppFontWeight.bold,
                height: AppLineHeight.normal,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 탄단지 한 칸: 색 점 + 이름 → 퍼센트(크게) → 내 평균 g(굵게) → 목표 g(회색) →
/// 목표까지 막대(내 평균 ÷ 목표, 1을 넘으면 꽉 채움). 목표가 없으면 목표 줄과
/// 막대를 뺀다.
class _MacroColumn extends StatelessWidget {
  const _MacroColumn({
    required this.name,
    required this.color,
    required this.percent,
    required this.grams,
    required this.goal,
  });

  final String name;
  final Color color;
  final int percent;
  final double grams;
  final double? goal;

  @override
  Widget build(BuildContext context) {
    final goal = this.goal;
    return Semantics(
      container: true,
      label:
          '$name $percent퍼센트, 평균 ${grams.round()}그램'
          '${goal == null ? '' : ', 목표 ${goal.round()}그램'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MacroName(name: name, color: color),
          const SizedBox(height: AppSpacing.xxs),
          _BigValue(
            number: '$percent',
            unit: '%',
            numberSize: AppFontSize.display,
            unitSize: AppFontSize.display,
            unitStrong: true,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            keepAll('${grams.round()}g'),
            style: AppTextStyles.small.copyWith(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.bold,
            ),
          ),
          if (goal != null && goal > 0) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              keepAll('목표 ${goal.round()}g'),
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
                fontWeight: AppFontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(
                AppSizes.reportMacroBarHeight / 2,
              ),
              // 폭을 칸 전체로 못 박는다. 비워 두면 바탕이 채움 폭만큼으로 줄어
              // 목표까지 남은 자리가 보이지 않는다.
              child: SizedBox(
                width: double.infinity,
                height: AppSizes.reportMacroBarHeight,
                child: ColoredBox(
                  color: AppColors.reportMacroTrack,
                  child: FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: (grams / goal).clamp(0.0, 1.0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(
                          AppSizes.reportMacroBarHeight / 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 원 그래프(고리). 12시에서 시계 방향으로 [parts] 순서대로, 조각 사이를 조금
/// 띄운다. 값이 0인 조각은 그리지 않는다.
class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.parts);

  final List<({int value, Color color})> parts;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = parts.where((p) => p.value > 0).toList();
    final total = shown.fold(0, (sum, p) => sum + p.value);
    if (total <= 0) return;
    const stroke = AppSizes.reportDonutStroke;
    final radius = (size.shortestSide - stroke) / 2;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    // 틈은 고리 가운데 선에서 잰 길이다. 조각이 하나면 틈이 없다.
    final gap = shown.length < 2 ? 0.0 : AppSizes.reportDonutGap / radius;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    var start = -math.pi / 2;
    for (final p in shown) {
      final sweep = p.value / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0),
        false,
        paint..color = p.color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) {
    if (old.parts.length != parts.length) return true;
    for (var i = 0; i < parts.length; i++) {
      if (old.parts[i] != parts[i]) return true;
    }
    return false;
  }
}

// --- 6. 자주 먹는 음식 ---

/// 시상대에 올리는 수.
const int _podium = 3;

/// 시상대 세 칸. 왼쪽부터 2등 · 1등 · 3등이고, [count]에 없는 순위는 자리만
/// 비운다. [build]는 순위(0부터)를 받는다.
Widget _podiumColumns({
  required int count,
  required Widget Function(int index) build,
  required CrossAxisAlignment align,
}) => Row(
  crossAxisAlignment: align,
  children: [
    for (final (slot, index) in const [1, 0, 2].indexed) ...[
      if (slot > 0) const SizedBox(width: AppSpacing.sm),
      Expanded(child: index < count ? build(index) : const SizedBox.shrink()),
    ],
  ],
);

/// 시상대 그림: 단과 불꽃이, 1등 단 둘레에 불티. 읽기 도구에서 빠진다.
class _PodiumStand extends StatelessWidget {
  const _PodiumStand({required this.count, this.locked = false});

  final int count;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    // 1등 칸은 가운데라 칸 가운데가 폭의 가운데이고, 1등 단 윗선은 그 위 불꽃이
    // 높이만큼 내려와 있다(가장 높은 칸이다).
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _podiumColumns(
            count: count,
            build: (i) => _PodiumBlock(rank: i + 1, locked: locked),
            align: CrossAxisAlignment.end,
          ),
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left:
                        constraints.maxWidth / 2 + ReportSparks.podiumOffset.dx,
                    top:
                        AppSizes.reportPodiumMascotHeight +
                        ReportSparks.podiumOffset.dy,
                    child: const ReportSparks.podium(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FoodsCard extends StatelessWidget {
  const _FoodsCard({required this.foods});

  final List<FrequentFood> foods;

  @override
  Widget build(BuildContext context) {
    if (foods.isEmpty) {
      return _ReportCard(
        title: flameReportFoodsTitle,
        children: [
          Text(
            keepAll('이름이 있는 음식 기록이 없어요'),
            style: AppTextStyles.body.copyWith(
              color: AppColors.textSecondary,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ],
      );
    }
    final rest = foods.skip(_podium).toList();
    const cell = EdgeInsets.symmetric(vertical: AppSpacing.xs);
    return _ReportCard(
      title: flameReportFoodsTitle,
      // 4등부터가 없으면 시상대가 바닥으로 내려가므로 위에 붙여 둔다.
      spread: rest.isNotEmpty,
      children: [
        // 카드 높이가 남아도(PDF) 시상대와 이름·횟수는 붙어 있게 한 묶음으로 둔다.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PodiumStand(count: foods.length),
            const SizedBox(height: AppSpacing.xs),
            _podiumColumns(
              count: foods.length,
              build: (i) => _PodiumName(rank: i + 1, food: foods[i]),
              align: CrossAxisAlignment.start,
            ),
            const SizedBox(height: AppSpacing.xxs),
            // 이름이 몇 줄이든 횟수는 같은 높이에 온다. 이름 쪽에서 함께 읽힌다.
            ExcludeSemantics(
              child: _podiumColumns(
                count: foods.length,
                build: (i) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${foods[i].count}번',
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ),
                align: CrossAxisAlignment.start,
              ),
            ),
          ],
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Table(
            columnWidths: const {
              0: IntrinsicColumnWidth(),
              1: FixedColumnWidth(AppSpacing.md),
              2: FlexColumnWidth(),
              3: FixedColumnWidth(AppSpacing.sm),
              4: IntrinsicColumnWidth(),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              for (final (i, food) in rest.indexed)
                TableRow(
                  children: [
                    Padding(
                      padding: cell.add(
                        const EdgeInsets.only(left: AppSpacing.sm),
                      ),
                      child: ExcludeSemantics(
                        child: Text(
                          '${i + 1 + _podium}',
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: AppFontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox.shrink(),
                    Padding(
                      padding: cell,
                      child: Semantics(
                        container: true,
                        sortKey: OrdinalSortKey((i + 1 + _podium).toDouble()),
                        label:
                            '${i + 1 + _podium}위 ${food.name} ${food.count}번',
                        excludeSemantics: true,
                        child: Text(
                          keepAll(food.name),
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.textStrong,
                            fontWeight: AppFontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox.shrink(),
                    Padding(
                      padding: cell,
                      child: ExcludeSemantics(
                        child: Text(
                          '${food.count}번',
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: AppFontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 시상대 단 하나. 단마다 불꽃이가 서고, 순위가 낮을수록 작다. 1등만 팔을 든
/// 자라는 중 그림이고, 2·3등은 팔과 볼터치가 없는 예전 기본 그림이다(작아도
/// 또렷하고 1등이 도드라진다). 1등 숫자는 월계수 잎이 감싼다.
class _PodiumBlock extends StatelessWidget {
  const _PodiumBlock({required this.rank, this.locked = false});

  /// 1·2·3.
  final int rank;

  /// 무료 미리보기의 잠긴 시상대: 단과 숫자를 옅은 남색으로만 칠한다.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final (height, openFace, openInk, mascot) = switch (rank) {
      1 => (
        AppSizes.reportPodiumFirst,
        AppColors.reportPodiumFirst,
        AppColors.onReportPodiumFirst,
        AppSizes.reportPodiumMascotHeight,
      ),
      2 => (
        AppSizes.reportPodiumSecond,
        AppColors.brandPrimary,
        AppColors.textOnDark,
        AppSizes.reportPodiumMascotSecond,
      ),
      _ => (
        AppSizes.reportPodiumThird,
        AppColors.reportPodiumThird,
        AppColors.textStrong,
        AppSizes.reportPodiumMascotThird,
      ),
    };
    final face = !locked
        ? openFace
        : switch (rank) {
            1 => AppColors.reportLockedStrong,
            2 => AppColors.reportLockedMid,
            _ => AppColors.reportLockedSoft,
          };
    final ink = locked ? AppColors.brandPrimary : openInk;
    // 글자를 키워도 단 높이는 그대로라 숫자를 단 안에서 줄인다.
    final number = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text('$rank', style: AppTextStyles.display.copyWith(color: ink)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FlameMascot(
          state: FlameState.growing,
          height: mascot,
          costume: rank == 1 ? null : FlameCostume.plain,
        ),
        Container(
          height: height,
          padding: const EdgeInsets.all(AppSpacing.xxs),
          decoration: BoxDecoration(
            color: face,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.md),
            ),
          ),
          alignment: Alignment.center,
          child: rank == 1
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    ReportLaurel(color: ink),
                    number,
                  ],
                )
              : number,
        ),
      ],
    );
  }
}

/// 시상대 단 아래의 음식 이름. 1등은 한 단계 크다. 칸이 좁아(약 88) 긴 이름은 두
/// 줄을 넘기 쉬우므로, 넘치면 글자를 줄이고 그래도 길면 줄을 늘린다. 이름은
/// 자르지 않는다. 읽기 도구에는 순위와 횟수까지 한 번에 읽힌다.
class _PodiumName extends StatelessWidget {
  const _PodiumName({required this.rank, required this.food});

  final int rank;
  final FrequentFood food;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.body.copyWith(
      color: AppColors.textStrong,
      fontWeight: AppFontWeight.bold,
      height: AppLineHeight.normal,
    );
    final name = keepAll(food.name);
    return Semantics(
      container: true,
      sortKey: OrdinalSortKey(rank.toDouble()),
      label: '$rank위 ${food.name} ${food.count}번',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) => Text(
          name,
          textAlign: TextAlign.center,
          style: style.copyWith(
            fontSize: _fittingFontSize(
              context,
              text: name,
              style: style,
              sizes: [
                if (rank == 1) AppFontSize.title,
                AppFontSize.body,
                AppFontSize.small,
              ],
              maxLines: 2,
              maxWidth: constraints.maxWidth,
            ),
          ),
        ),
      ),
    );
  }
}

// --- 무료 미리보기의 잠긴 카드 ---

/// 잠긴 카드: 제목과 자물쇠, 무엇을 보는 카드인지 한 줄, 정해진 모양의 그림. 카드
/// 전체가 버튼이고 읽기 도구에는 제목과 설명만 읽힌다.
///
/// [child]들은 리포트를 받지 않는다. 막대 높이와 비율이 모두 상수라 내 기록과
/// 상관없고, 값이 그림이나 읽기 라벨로 새지 않는다.
class _LockedCard extends StatelessWidget {
  const _LockedCard({
    required this.title,
    required this.note,
    required this.onTap,
    required this.child,
  });

  final String title;
  final String note;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: '$title, 구독 전용. $note',
      onTap: onTap,
      excludeSemantics: true,
      child: Stack(
        children: [
          _ReportCard(
            title: title,
            trailing: const Icon(
              LucideIcons.lock,
              size: AppSizes.iconSm,
              color: AppColors.reportLockedStrong,
            ),
            children: [
              Text(keepAll(note), style: _noteStyle),
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
          // 카드 면이 불투명해 물결이 그 위에 그려지도록 투명한 층을 덮는다.
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.xl),
                onTap: onTap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedCompare extends StatelessWidget {
  const _LockedCompare({required this.month});

  final DateTime month;

  /// 칸마다 지난달·이번 달 막대의 높이 비(정해진 모양).
  static const List<({String label, int previous, int current})> _cells = [
    (label: '기록한 날', previous: 9, current: 13),
    (label: '하루 평균', previous: 13, current: 10),
    (label: '목표 근처', previous: 7, current: 12),
  ];

  @override
  Widget build(BuildContext context) {
    final previous = DateTime(month.year, month.month - 1).month;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, cell) in _cells.indexed) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              children: [
                Text(
                  keepAll(cell.label),
                  textAlign: TextAlign.center,
                  style: _compareLabelStyle,
                ),
                _ComparePair(
                  previous: (value: '', raw: cell.previous),
                  current: (value: '', raw: cell.current),
                  previousMonth: '$previous월',
                  currentMonth: '${month.month}월',
                  colors: const [
                    AppColors.reportLockedSoft,
                    AppColors.reportLockedStrong,
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                const _HiddenBar(
                  width: AppSizes.reportLockedCompareBarWidth,
                  height: AppSizes.skeletonLineHeight,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _LockedAverage extends StatelessWidget {
  const _LockedAverage();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const _HiddenBar(
              width: AppSizes.reportLockedAverageBarWidth,
              height: AppSizes.reportLockedAverageBarHeight,
            ),
            const SizedBox(width: AppSpacing.xxs),
            Text(
              'kcal',
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
                fontWeight: AppFontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const SizedBox(
          height: AppSizes.reportLockedChartHeight,
          child: CustomPaint(painter: _LockedChartPainter()),
        ),
      ],
    );
  }
}

/// 정해진 모양의 날마다 막대: 목표 근처 띠, 막대 아홉, 바닥 선.
class _LockedChartPainter extends CustomPainter {
  const _LockedChartPainter();

  /// 막대 높이와 띠의 위·아래(그래프 높이에 대한 몫).
  static const List<double> _bars = [
    0.56, 0.88, 0.70, 0.92, 0.64, 0.80, 0.90, 0.60, 0.76, //
  ];
  static const double _bandTop = 0.18;
  static const double _bandBottom = 0.44;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.reportLockedSoft;
    canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        size.height * _bandTop,
        size.width,
        size.height * _bandBottom,
        const Radius.circular(AppRadius.xs),
      ),
      paint,
    );
    final slot = size.width / _bars.length;
    final width = slot * AppSizes.reportChartBarShare;
    paint.color = AppColors.reportLockedStrong;
    for (final (i, share) in _bars.indexed) {
      final height = size.height * share;
      canvas.drawRRect(
        _barShape(
          Rect.fromLTWH(
            slot * i + (slot - width) / 2,
            size.height - height,
            width,
            height,
          ),
        ),
        paint,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        size.height - AppSizes.reportChartLine,
        size.width,
        AppSizes.reportChartLine,
      ),
      paint..color = AppColors.divider,
    );
  }

  @override
  bool shouldRepaint(_LockedChartPainter old) => false;
}

class _LockedMacros extends StatelessWidget {
  const _LockedMacros();

  /// 조각의 몫(정해진 모양).
  static const List<({String name, int value, Color color})> _parts = [
    (name: '탄수화물', value: 49, color: AppColors.reportLockedStrong),
    (name: '단백질', value: 19, color: AppColors.reportLockedMid),
    (name: '지방', value: 32, color: AppColors.reportLockedSoft),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Donut([for (final p in _parts) (value: p.value, color: p.color)]),
        const SizedBox(height: AppSpacing.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, p) in _parts.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MacroName(name: p.name, color: p.color),
                    const SizedBox(height: AppSpacing.xs),
                    const _HiddenBar(
                      width: AppSizes.reportLockedMacroBarWidth,
                      height: AppSizes.reportLockedMacroBarHeight,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _LockedFoods extends StatelessWidget {
  const _LockedFoods();

  /// 1·2·3등 이름 자리 막대가 칸 폭에서 차지하는 몫.
  static const List<double> _nameShares = [0.82, 0.68, 0.55];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _PodiumStand(count: _podium, locked: true),
        const SizedBox(height: AppSpacing.xs),
        _podiumColumns(
          count: _podium,
          build: (i) => FractionallySizedBox(
            widthFactor: _nameShares[i],
            child: const _HiddenBar(height: AppSizes.reportLockedFoodBarHeight),
          ),
          align: CrossAxisAlignment.start,
        ),
      ],
    );
  }
}
