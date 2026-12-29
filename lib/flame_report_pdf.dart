import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';

import 'app_identity.dart';
import 'flame_report_share.dart';
import 'flame_status.dart';
import 'record_share_sheet.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 불꽃이 리포트를 A4 PDF 로 저장한다(앱바 공유 아이콘 > 'PDF로 저장', Figma 63절
/// 779:7942·779:8161).
///
/// 쪽마다 위젯([FlameReportPdfPage])을 화면 밖에 그려 그림으로 찍고, 그 그림을 A4
/// 한 쪽에 꽉 채워 싣는다. 카드를 PDF 용으로 다시 그리지 않아 화면과 같은 모양이
/// 나오는 대신, PDF 안의 글자를 고르거나 검색할 수는 없다.

/// 한 쪽을 찍는 배율. 595pt 를 4배로 찍어 288dpi 로 인쇄된다.
const double kFlameReportPdfPixelRatio = 4;

/// PDF 파일 이름. 받는 앱에 따라 한글 이름이 깨져서 영문으로 둔다.
String flameReportPdfFileName(DateTime month) =>
    'meokdeunmaldeun-report-${month.year}-'
    '${month.month.toString().padLeft(2, '0')}.pdf';

/// PDF 제목(첫 줄이자 문서 정보의 제목). 오래 두는 파일이라 해를 함께 적는다.
/// 글꼴에 이 꼴의 글자만 있으므로([AppTextStyles.reportPdfTitle]) 문구를 바꾸면
/// 글꼴 파일도 다시 만든다.
String flameReportPdfTitle(DateTime month) =>
    '${month.year}년 ${month.month}월 리포트';

/// [pages]를 찍어 PDF 로 만드는 함수.
typedef FlameReportPdfMaker =
    Future<Uint8List> Function(
      BuildContext context,
      List<Widget> pages, {
      required String title,
    });

/// 만든 PDF 를 OS 공유 창으로 넘긴다('파일에 저장'도 거기에 있다).
Future<bool> sendFlameReportPdf(
  Uint8List pdf, {
  required String fileName,
  Rect? origin,
}) => sendShareFile(
  pdf,
  mimeType: 'application/pdf',
  fileName: fileName,
  origin: origin,
);

/// [pages]를 화면 밖에 그려 한 쪽씩 찍고 PDF 로 묶는다. 'PDF로 저장'이 부르는
/// 기본값이다. 묶고 압축하는 일은 오래 걸려 다른 아이솔레이트에서 한다.
Future<Uint8List> makeFlameReportPdf(
  BuildContext context,
  List<Widget> pages, {
  required String title,
}) async {
  // 찍는 사이 화면이 닫혀도 [context]를 다시 읽지 않게 한꺼번에 넣는다.
  final shots = [
    for (final page in pages) OffscreenImageShot.show(context, page),
  ];
  try {
    await WidgetsBinding.instance.endOfFrame;
    final images = [
      for (final shot in shots)
        await shot.captureRaw(pixelRatio: kFlameReportPdfPixelRatio),
    ];
    return await compute(buildFlameReportPdf, (title: title, pages: images));
  } finally {
    for (final shot in shots) {
      shot.remove();
    }
  }
}

/// 그림들을 한 장씩 A4 쪽에 꽉 채운 PDF.
Future<Uint8List> buildFlameReportPdf(
  ({String title, List<RawShot> pages}) input,
) {
  final document = PdfDocument();
  PdfInfo(document, title: input.title, creator: appName);
  for (final shot in input.pages) {
    final page = PdfPage(document, pageFormat: PdfPageFormat.a4);
    final image = PdfImage(
      document,
      image: _withoutAlpha(shot.rgba),
      width: shot.width,
      height: shot.height,
      alpha: false,
    );
    page.getGraphics().drawImage(
      image,
      0,
      0,
      page.pageFormat.width,
      page.pageFormat.height,
    );
  }
  return document.save();
}

/// 쪽 바탕이 불투명한 흰색이라 불투명도는 버린다(실으면 파일에 층이 하나 더 생긴다).
Uint8List _withoutAlpha(Uint8List rgba) {
  final rgb = Uint8List(rgba.length ~/ 4 * 3);
  for (var from = 0, to = 0; to < rgb.length; from += 4, to += 3) {
    rgb[to] = rgba[from];
    rgb[to + 1] = rgba[from + 1];
    rgb[to + 2] = rgba[from + 2];
  }
  return rgb;
}

/// PDF 한 쪽: 제목 → 큰 카드 한 장 → 나란한 카드 두 장 → 앱 이름과 쪽 번호.
///
/// 카드는 [AppSizes.reportPdfCardsWidth] 폭에 화면과 같은 글자 크기로 놓고 종이
/// 폭에 맞춰 통째로 줄인다. 음식 이름이 길어 쪽보다 높아지면 그만큼 더 줄여 한
/// 쪽을 넘지 않는다. 어느 기기에서 만들어도 같도록 글자 크기·굵게 설정을 따르지
/// 않는다. 인쇄할 때 깔끔하도록 바탕은 흰색이다.
class FlameReportPdfPage extends StatelessWidget {
  const FlameReportPdfPage({
    super.key,
    required this.month,
    required this.through,
    required this.page,
    required this.pageCount,
    required this.lead,
    this.leadBordered = true,
    required this.left,
    required this.right,
  });

  final DateTime month;

  /// 아직 끝나지 않은 달이면 만든 날("12월 12일까지 기록"). 끝난 달은 null.
  final DateTime? through;

  final int page;
  final int pageCount;

  final Widget lead;

  /// 밤색 카드는 흰 종이와 저절로 갈려 테두리를 두르지 않는다.
  final bool leadBordered;
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    final captionStyle = AppTextStyles.caption.copyWith(
      color: AppColors.textSecondary,
      fontWeight: AppFontWeight.bold,
    );
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.noScaling, boldText: false),
      child: SizedBox(
        width: AppSizes.reportPdfPageWidth,
        height: AppSizes.reportPdfPageHeight,
        // 루트 Overlay 에는 Material 이 없다(FlameReportShareImage 와 같은 까닭).
        child: Material(
          color: AppColors.bgSurface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.reportPdfMarginSide,
              AppSizes.reportPdfMarginTop,
              AppSizes.reportPdfMarginSide,
              AppSizes.reportPdfMarginBottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  flameReportPdfTitle(month),
                  style: AppTextStyles.reportPdfTitle.copyWith(
                    color: AppColors.textStrong,
                  ),
                ),
                if (through case final through?) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '${through.month}월 ${through.day}일까지 기록',
                    style: captionStyle,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: FittedBox(
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: AppSizes.reportPdfCardsWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            leadBordered ? _bordered(lead) : lead,
                            const SizedBox(height: AppSpacing.lg),
                            EqualHeightPair(
                              gap: AppSpacing.lg,
                              left: _bordered(left),
                              right: _bordered(right),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const FlameMascot(
                      state: FlameState.growing,
                      height: AppSizes.reportPdfFooterMascot,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Expanded(
                      child: Text('$appName $appTagline', style: captionStyle),
                    ),
                    Text('$page / $pageCount', style: captionStyle),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 흰 종이 위에서 흰 카드가 갈리도록 옅은 테두리를 두른다.
  static Widget _bordered(Widget card) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: Border.all(
        color: AppColors.divider,
        width: AppSizes.reportPdfCardBorder,
      ),
      borderRadius: BorderRadius.circular(AppRadius.xl),
    ),
    child: card,
  );
}

/// 폭을 반씩 나눠 가진 두 장을 더 높은 쪽 높이로 맞춘다.
///
/// `IntrinsicHeight`는 쓸 수 없다. 카드 안의 [LayoutBuilder](시상대 이름)가 미리
/// 높이를 재는 것을 막아서, 한 번 놓아 보고 높이를 정해 다시 놓는다.
class EqualHeightPair extends MultiChildRenderObjectWidget {
  EqualHeightPair({
    super.key,
    required this.gap,
    required Widget left,
    required Widget right,
  }) : super(children: [left, right]);

  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderEqualHeightPair(gap);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderEqualHeightPair).gap = gap;
}

class _PairParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderEqualHeightPair extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PairParentData> {
  _RenderEqualHeightPair(this._gap);

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PairParentData) {
      child.parentData = _PairParentData();
    }
  }

  @override
  void performLayout() {
    final left = firstChild!;
    final right = childAfter(left)!;
    final width = (constraints.maxWidth - _gap) / 2;
    final loose = BoxConstraints.tightFor(width: width);
    left.layout(loose, parentUsesSize: true);
    right.layout(loose, parentUsesSize: true);
    final height = math.max(left.size.height, right.size.height);
    // 높이는 아래로만 막는다. 폭과 높이를 모두 못 박으면 내용이 바뀌어도 이 줄이 다시
    // 놓이지 않아 옛 높이가 남는다.
    final filled = loose.copyWith(minHeight: height);
    left.layout(filled, parentUsesSize: true);
    right.layout(filled, parentUsesSize: true);
    (right.parentData! as _PairParentData).offset = Offset(width + _gap, 0);
    size = constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
