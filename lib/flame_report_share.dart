import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_identity.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 불꽃이 리포트를 긴 그림 한 장으로 내보낸다(앱바 공유 아이콘 > '이미지로
/// 공유', Figma 63절 779:7471). PDF 는 `flame_report_pdf.dart`가 만든다.
///
/// 화면의 카드를 그대로 쓰되, 어느 기기에서 만들어도 같은 그림이 나오도록 폭을
/// [AppSizes.shareImageWidth]로 고정하고 글자 크기·굵게 설정을 따르지 않는다.
/// 화면에서 눌러 둔 막대(꼬리표)는 새로 그리는 카드라 담기지 않는다.

/// 리포트 그림을 찍는 배율(폭 360 → 1080px). 기록 공유 이미지와 같다.
const double kFlameReportImagePixelRatio = 3;

/// 찍은 그림의 긴 변 상한(px). 기기에 따라 한 장으로 만들 수 있는 그림 크기가
/// 8192px 안팎이라, 리포트가 길면 배율을 낮춰 이 안에 맞춘다.
const double kFlameReportImageMaxPixels = 8000;

/// 리포트 그림 파일 이름. 받는 앱에 따라 한글 이름이 깨져서 영문으로 둔다.
String flameReportShareFileName(DateTime month) =>
    'meokdeunmaldeun-report-${month.year}-'
    '${month.month.toString().padLeft(2, '0')}.png';

/// 리포트를 내보내는 두 가지.
enum FlameReportShareKind { image, pdf }

/// 리포트를 이미지로 보낼지 PDF 로 저장할지 고르는 시트(Figma 63절 779:7471).
/// 그냥 닫으면 null.
Future<FlameReportShareKind?> showFlameReportShareSheet(BuildContext context) {
  return showModalBottomSheet<FlameReportShareKind>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sheetHorizontal,
          AppSpacing.xs,
          AppSpacing.sheetHorizontal,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppSheetHeader(title: '공유하기'),
            const SizedBox(height: AppSpacing.xs),
            SheetOption(
              icon: LucideIcons.image,
              title: '이미지로 공유',
              subtitle: '긴 그림 한 장으로 내보내요',
              onTap: () => Navigator.pop(ctx, FlameReportShareKind.image),
            ),
            const SizedBox(height: AppSpacing.xs),
            SheetOption(
              icon: LucideIcons.fileText,
              title: 'PDF로 저장',
              subtitle: 'A4 두 장이라 인쇄하기 좋아요',
              onTap: () => Navigator.pop(ctx, FlameReportShareKind.pdf),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 나가는 리포트 그림: 제목 "N월 리포트" → 화면과 같은 카드들 → 맨 아래 앱 이름
/// 줄. 바탕은 화면과 같은 [AppColors.bgApp]이다.
class FlameReportShareImage extends StatelessWidget {
  const FlameReportShareImage({
    super.key,
    required this.month,
    required this.cards,
  });

  final DateTime month;

  /// 화면과 같은 카드(사이 여백 포함). 그림을 위해 새로 만든 위젯이어야 한다.
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      // 나가는 그림은 어느 기기에서 만들어도 같아야 한다.
      // 화면 크기(size)는 기기 값 그대로다. 카드가 MediaQuery.size 를 읽기
      // 시작하면 기기마다 그림이 달라지니 폭은 LayoutBuilder 로 잰다.
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.noScaling, boldText: false),
      child: SizedBox(
        width: AppSizes.shareImageWidth,
        // 루트 Overlay 에는 Material 이 없어, 바탕을 Material 로 깔아야 글자가
        // 앱 기본 글자 스타일을 받는다(없으면 오류 표시용 밑줄 글꼴로 찍힌다).
        child: Material(
          color: AppColors.bgApp,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xl,
              AppSpacing.screenHorizontal,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${month.month}월 리포트',
                  style: AppTextStyles.headline.copyWith(
                    color: AppColors.textStrong,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ...cards,
                const SizedBox(height: AppSpacing.lg),
                // 앱을 모르는 사람이 보는 그림이라 이름 뒤에 무슨 앱인지 붙인다.
                // 기록 공유 이미지의 이름 줄과 같은 문법(이름만 굵게, 한 색).
                Text.rich(
                  TextSpan(
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: AppFontWeight.semibold,
                    ),
                    children: const [
                      TextSpan(
                        text: appName,
                        style: TextStyle(fontWeight: AppFontWeight.bold),
                      ),
                      TextSpan(text: ' $appTagline'),
                    ],
                  ),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [image]를 화면 밖에 그려 PNG 로 찍는다. '이미지로 공유'가 부르는 기본값이다.
///
/// 리포트는 화면보다 길어 보이는 부분만 찍을 수 없으므로, 루트 Overlay 에 화면
/// 왼쪽 밖으로 밀어 둔 층을 잠깐 넣고 한 프레임 그린 뒤 찍고 뺀다.
Future<Uint8List> captureFlameReportImage(
  BuildContext context,
  Widget image,
) async {
  final shot = OffscreenImageShot.show(context, image);
  try {
    await WidgetsBinding.instance.endOfFrame;
    return await shot.capture();
  } finally {
    shot.remove();
  }
}

/// 압축하지 않은 그림 한 장(점마다 빨강·초록·파랑·불투명도 4바이트).
typedef RawShot = ({Uint8List rgba, int width, int height});

/// 화면 밖에 잠깐 그려 두는 그림 한 장. [show]로 넣고, 한 프레임 뒤
/// [capture]나 [captureRaw]로 찍고, [remove]로 뺀다.
///
/// 읽기 도구·누름에서 빠지고, 화면 왼쪽 밖에 그려져 보이지 않는다. 그림의
/// 높이는 내용대로다(위아래로 제한 없이 그린다).
class OffscreenImageShot {
  OffscreenImageShot._(this._entry, this._key);

  /// [context]의 루트 Overlay 에 [image]를 넣는다. 테마·MediaQuery 는 그
  /// Overlay 자리의 것을 받는다.
  factory OffscreenImageShot.show(BuildContext context, Widget image) {
    final key = GlobalKey();
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 0,
        top: 0,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Transform.translate(
              // 그림 폭보다 넉넉히 왼쪽 밖으로 민다. 찍는 것은 이 층 자신이라
              // 자리와 상관없이 그림 전체가 나온다.
              offset: const Offset(-AppSizes.shareImageWidth * 2, 0),
              child: RepaintBoundary(key: key, child: image),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    return OffscreenImageShot._(entry, key);
  }

  final OverlayEntry _entry;
  final GlobalKey _key;
  bool _removed = false;

  /// 그려진 그림을 PNG 로 찍는다. 기본 배율은 [kFlameReportImagePixelRatio]이고,
  /// 긴 변이 [kFlameReportImageMaxPixels]를 넘으면 그 안에 들도록 낮춘다.
  /// 아직 그려지지 않았으면 [StateError]를 던진다.
  Future<Uint8List> capture() async {
    final boundary = _boundary;
    final longest = math.max(boundary.size.width, boundary.size.height);
    final ratio = math.min(
      kFlameReportImagePixelRatio,
      kFlameReportImageMaxPixels / longest,
    );
    final image = await boundary.toImage(pixelRatio: ratio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('리포트 그림을 PNG 로 바꾸지 못했다');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// 그려진 그림을 [pixelRatio]배로 찍어 압축하지 않은 점으로 돌려준다(PDF 용).
  /// 아직 그려지지 않았으면 [StateError]를 던진다.
  Future<RawShot> captureRaw({required double pixelRatio}) async {
    final image = await _boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = await image.toByteData();
      if (data == null) throw StateError('리포트 그림을 읽지 못했다');
      return (
        rgba: data.buffer.asUint8List(),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  }

  RenderRepaintBoundary get _boundary {
    final boundary = _key.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary || !boundary.hasSize) {
      throw StateError('리포트 그림이 아직 그려지지 않았다');
    }
    return boundary;
  }

  /// 넣었던 층을 뺀다. 여러 번 불러도 된다.
  void remove() {
    if (_removed) return;
    _removed = true;
    _entry.remove();
  }
}
