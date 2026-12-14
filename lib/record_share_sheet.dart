import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'month_record_summary.dart';
import 'record_share_image.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// PNG 를 기기 밖으로 내보낸다. 내보냈으면 true, 사용자가 공유 창을 그냥 닫았으면
/// false. [origin]은 iPad 에서 공유 창이 붙을 자리다.
typedef RecordShareSender =
    Future<bool> Function(
      Uint8List png, {
      required String fileName,
      Rect? origin,
    });

/// 미리보기의 [RepaintBoundary]를 PNG 로 찍는다([captureRecordShareImage]).
typedef RecordShareCapture = Future<Uint8List> Function(GlobalKey boundaryKey);

/// OS 공유 시트로 넘긴다. 공유 결과를 알려 주지 않는 기기(일부 Android)는
/// 내보낸 것으로 본다.
Future<bool> sendRecordShareImage(
  Uint8List png, {
  required String fileName,
  Rect? origin,
}) async {
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(png, mimeType: 'image/png')],
      fileNameOverrides: [fileName],
      sharePositionOrigin: origin,
    ),
  );
  return result.status != ShareResultStatus.dismissed;
}

/// 공유 이미지 파일 이름. 받는 앱에 따라 한글 이름이 깨져서 영문으로 둔다.
String recordShareFileName(MonthRecordSummary summary) {
  final m = summary.month;
  return 'meokdeunmaldeun-${m.year}-${m.month.toString().padLeft(2, '0')}.png';
}

/// 기록 탭 "공유하기"를 누르면 뜨는 미리보기 시트(Figma 14절 마, 215:4134).
///
/// 나갈 이미지를 그대로 보여 주고, 모양(스토리용·게시물용)을 고른 뒤 "이미지
/// 공유하기"를 누르면 그 미리보기를 찍어 [send]로 넘긴다. 내보내면 시트를 닫고,
/// 공유 창을 그냥 닫았으면 시트는 남는다. [summary]는 기록한 날이 하루 이상이어야
/// 한다(빈 달은 호출부가 버튼을 숨긴다).
Future<void> showRecordShareSheet(
  BuildContext context, {
  required MonthRecordSummary summary,
  RecordShareSender send = sendRecordShareImage,
  RecordShareCapture capture = captureRecordShareImage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) =>
        _RecordShareSheet(summary: summary, send: send, capture: capture),
  );
}

class _RecordShareSheet extends StatefulWidget {
  const _RecordShareSheet({
    required this.summary,
    required this.send,
    required this.capture,
  });

  final MonthRecordSummary summary;
  final RecordShareSender send;
  final RecordShareCapture capture;

  @override
  State<_RecordShareSheet> createState() => _RecordShareSheetState();
}

class _RecordShareSheetState extends State<_RecordShareSheet> {
  final GlobalKey _boundaryKey = GlobalKey();
  final GlobalKey _buttonKey = GlobalKey();
  RecordShareShape _shape = RecordShareShape.story;
  bool _busy = false;

  Rect? _buttonRect() {
    final box = _buttonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _share() async {
    if (_busy) return;
    // 토스트가 방금 누른 버튼을 가리지 않게 버튼 높이와 아래 여백만큼 띄운다.
    final toaster = AppToaster.of(
      context,
      extraBottomInset: AppSizes.primaryButtonHeight + AppSpacing.xl,
    );
    final navigator = Navigator.of(context);
    final origin = _buttonRect();
    setState(() => _busy = true);
    try {
      final png = await widget.capture(_boundaryKey);
      final sent = await widget.send(
        png,
        fileName: recordShareFileName(widget.summary),
        origin: origin,
      );
      if (sent && mounted) navigator.pop();
    } catch (e, stack) {
      debugPrint('record share failed: $e\n$stack');
      toaster.show('이미지를 공유하지 못했어요. 잠시 후 다시 시도해 주세요', kind: AppToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final title = '나의 ${summary.month.month}월 기록';
    final size = _shape.logicalSize;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 내용이 좁아도 시트는 화면 폭을 다 쓴다.
            const SizedBox(width: double.infinity),
            Container(
              width: AppSizes.sheetHandleWidth,
              height: AppSizes.sheetHandleHeight,
              decoration: BoxDecoration(
                color: AppColors.borderChip,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyles.headline.copyWith(
                  color: AppColors.textStrong,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // 모양을 바꿔도 시트 높이가 변하지 않게 자리를 고정한다.
            SizedBox(
              height: AppSizes.sharePreviewHeight,
              child: Center(
                child: Semantics(
                  image: true,
                  label: recordShareImageLabel(summary),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: SizedBox(
                      width: size.width * AppSizes.sharePreviewScale,
                      height: size.height * AppSizes.sharePreviewScale,
                      child: FittedBox(
                        child: RepaintBoundary(
                          key: _boundaryKey,
                          child: RecordShareImage(
                            summary: summary,
                            shape: _shape,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _ShapePicker(
              selected: _shape,
              onChanged: _busy ? null : (s) => setState(() => _shape = s),
            ),
            const SizedBox(height: AppSpacing.md),
            // 토스트가 버튼 위치를 계산할 수 있게 높이를 토큰으로 고정한다.
            SizedBox(
              width: double.infinity,
              height: AppSizes.primaryButtonHeight,
              child: FilledButton(
                key: _buttonKey,
                style: _busy
                    ? AppButtonStyles.primaryCtaBusy
                    : AppButtonStyles.primaryCta,
                onPressed: _busy ? null : _share,
                child: _busy
                    ? const SizedBox.square(
                        dimension: AppSizes.iconMd,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.textOnDark,
                        ),
                      )
                    : const Text('이미지 공유하기'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 이미지 모양 고르기: 모양 그림과 쓰임새 이름. 누르면 위 미리보기가 그 모양으로
/// 바뀐다. 비율 숫자는 적지 않는다.
class _ShapePicker extends StatelessWidget {
  const _ShapePicker({required this.selected, required this.onChanged});

  final RecordShareShape selected;

  /// null 이면 누를 수 없다(이미지를 만드는 중).
  final ValueChanged<RecordShareShape>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxs),
      decoration: BoxDecoration(
        color: AppColors.bgNeutralButton,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          for (final shape in RecordShareShape.values)
            Expanded(
              child: _ShapeOption(
                shape: shape,
                selected: shape == selected,
                onTap: onChanged == null ? null : () => onChanged!(shape),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShapeOption extends StatelessWidget {
  const _ShapeOption({
    required this.shape,
    required this.selected,
    required this.onTap,
  });

  final RecordShareShape shape;
  final bool selected;
  final VoidCallback? onTap;

  /// 모양 그림(테두리만 있는 작은 네모)의 폭. 높이는 이미지 비율을 따른다.
  static const double _glyphWidth = 10;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.textPrimary : AppColors.textSecondary;
    final size = shape.logicalSize;
    final radius = BorderRadius.circular(AppRadius.sm);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? AppColors.bgSurface : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.minTouchCompact,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: _glyphWidth,
                    height: _glyphWidth * size.height / size.width,
                    decoration: BoxDecoration(
                      border: Border.all(color: color, width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    shape.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.small.copyWith(
                      color: color,
                      fontWeight: selected
                          ? AppFontWeight.bold
                          : AppFontWeight.regular,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
