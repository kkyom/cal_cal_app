import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'analytics_service.dart';
import 'app_remote_config.dart';
import 'flame_dex.dart';
import 'flame_status.dart';
import 'month_record_summary.dart';
import 'record_share_image.dart';
import 'record_share_scenes.dart';
import 'record_share_style.dart';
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
}) => sendShareFile(
  png,
  mimeType: 'image/png',
  fileName: fileName,
  origin: origin,
);

/// 파일 하나를 OS 공유 창으로 넘긴다. 돌려주는 값은 [sendRecordShareImage]와 같다.
Future<bool> sendShareFile(
  Uint8List bytes, {
  required String mimeType,
  required String fileName,
  Rect? origin,
}) async {
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType)],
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

/// 공유 이미지 꾸미기(Figma 20절 시트 가 291:903). 주면 시트의
/// 미리보기 왼쪽에 불꽃이 칸, 오른쪽에 바탕색 칸을 둔다.
@immutable
class RecordShareDecor {
  const RecordShareDecor({
    required this.collected,
    this.costumes = const {},
    this.initial = RecordShareStyle.standard,
    this.onChanged,
    this.arts = const {},
  });

  /// 도감 장부에서 모은 오늘의 불꽃이(기록을 지워도 남는다).
  final Set<FlameState> collected;

  /// 도감 장부에서 모은 비밀의 불꽃이의 차림.
  final Set<FlameCostume> costumes;

  /// 시트를 열 때의 꾸밈(이 기기에 기억해 둔 값). 그 불꽃이를 고를 수 없으면
  /// 불꽃이만 자라는 중으로 연다.
  final RecordShareStyle initial;

  /// 칸을 눌러 꾸밈이 바뀔 때마다 기억해 둘 꾸밈을 넘긴다. 기억해 두는 것은
  /// 호출부 몫이다. [initial]의 불꽃이를 고를 수 없어 자라는 중으로 열었으면,
  /// 사용자가 불꽃이를 고르기 전까지는 넘기는 값에 [initial]의 불꽃이를 그대로
  /// 둔다(도감을 다 읽기 전에 열어 바탕색만 바꿔도 기억해 둔 불꽃이가 지워지지
  /// 않게).
  final ValueChanged<RecordShareStyle>? onChanged;

  /// 켜 둔 계절 그림(Remote Config). 그 그림을 얹는 바탕의 미리보기에 그리고 색
  /// 칸에 표시를 찍는다([recordShareSwatchPainter]).
  final Set<RecordShareArt> arts;

  /// 자라는 중은 기본 그림이라 모으지 않았어도 고를 수 있다(예전 그림인
  /// [FlameCostume.plain]도 같다, [canPickFlameOf]).
  bool canPick(FlameState state) =>
      state == FlameState.growing || collected.contains(state);

  /// [style]의 불꽃이(오늘의 불꽃이나 차림)를 고를 수 있는지.
  bool canPickFlameOf(RecordShareStyle style) {
    final costume = style.costume;
    return switch (costume) {
      null => canPick(style.flame),
      FlameCostume.plain => true,
      _ => costumes.contains(costume),
    };
  }
}

/// 시트에 넘길 꾸미기를 만든다: 도감 장부([dex])에서 모은 오늘의
/// 불꽃이·비밀의 불꽃이와, 이 기기에 [uid] 계정으로 기억해 둔 꾸밈, 켜 둔 계절 그림
/// ([readArts], 기기에 받아 둔 Remote Config 값). [dex]가 아직 없으면 모은
/// 불꽃이가 없는 것으로 본다. [uid]가 없으면 기본 꾸밈으로 열고 기억하지 않는다.
Future<RecordShareDecor> loadRecordShareDecor({
  required FlameDexSnapshot? dex,
  required String? uid,
  Future<Set<RecordShareArt>> Function() readArts = readShareArts,
}) async {
  final today = dex?.of(FlameBadgeGroup.today) ?? const <FlameDexEntry>[];
  final secret = dex?.of(FlameBadgeGroup.secret) ?? const <FlameDexEntry>[];
  return RecordShareDecor(
    collected: {
      for (final e in today)
        if (e.earned) e.badge.state!,
    },
    costumes: {
      for (final e in secret)
        if (e.earned) ?e.badge.costume,
    },
    initial: uid == null
        ? RecordShareStyle.standard
        : await loadRecordShareStyle(uid),
    onChanged: uid == null ? null : (style) => saveRecordShareStyle(uid, style),
    arts: await readArts(),
  );
}

/// 기록 탭 "공유하기"를 누르면 뜨는 미리보기 시트(Figma 14절 마, 215:4134).
///
/// 나갈 이미지를 그대로 보여 주고, 모양(전체 화면·카드)을 고른 뒤 "이미지
/// 공유하기"를 누르면 그 미리보기를 찍어 [send]로 넘긴다. 찍는 동안 버튼은 글자와
/// 색을 그대로 두고 누름만 막는다(스피너를 쓰지 않는다). 내보내면 시트를 닫고,
/// 공유 창을 그냥 닫았으면 시트는 남는다. [summary]는 기록한 날이 하루 이상이어야
/// 한다(빈 달은 호출부가 버튼을 숨긴다).
///
/// [decor]를 주면 미리보기 양옆에서 불꽃이와 바탕색을 고른다(Figma 20절). 비우면
/// 기본 그림(밤 + 자라는 중)이고 고르기 칸도 없다.
///
/// [onUnlock]까지 주면(무료 사용자, Figma 50절) 칸은 똑같이 눌러 볼 수 있지만, 기본
/// 그림이 아닌 꾸밈은 미리보기에 워터마크를 깔고 공유하지 못한다: 공유 버튼이
/// "구독하고 공유하기"로 바뀌어 [onUnlock](구독 화면, 시트 위로 연다)을 부른다.
/// 구독해 꾸미기를 돌려주면 고른 꾸밈 그대로 공유할 수 있게 된다.
Future<void> showRecordShareSheet(
  BuildContext context, {
  required MonthRecordSummary summary,
  RecordShareDecor? decor,
  Future<RecordShareDecor?> Function(BuildContext context)? onUnlock,
  RecordShareSender send = sendRecordShareImage,
  RecordShareCapture capture = captureRecordShareImage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _RecordShareSheet(
      summary: summary,
      decor: decor,
      onUnlock: onUnlock,
      send: send,
      capture: capture,
    ),
  );
}

/// 무료 사용자 시트의 안내(Figma 50절 50-2): 기본 그림일 때와 꾸며본 뒤.
const String recordShareTryCopy = '불꽃이와 색을 눌러 미리 꾸며보세요';
const String recordShareSubscribeCopy = '꾸민 이미지는 구독하면 공유할 수 있어요';

/// 무료 사용자가 꾸며본 뒤의 공유 버튼. 누르면 구독 화면을 연다.
const String recordShareSubscribeLabel = '구독하고 공유하기';

class _RecordShareSheet extends StatefulWidget {
  const _RecordShareSheet({
    required this.summary,
    required this.decor,
    required this.onUnlock,
    required this.send,
    required this.capture,
  });

  final MonthRecordSummary summary;
  final RecordShareDecor? decor;
  final Future<RecordShareDecor?> Function(BuildContext context)? onUnlock;
  final RecordShareSender send;
  final RecordShareCapture capture;

  @override
  State<_RecordShareSheet> createState() => _RecordShareSheetState();
}

class _RecordShareSheetState extends State<_RecordShareSheet> {
  final GlobalKey _boundaryKey = GlobalKey();
  final GlobalKey _buttonKey = GlobalKey();
  RecordShareShape _shape = RecordShareShape.story;

  /// 꾸미기. 무료 사용자가 시트에서 구독하면 받은 꾸미기로 바뀐다([_unlock]).
  late RecordShareDecor? _decor = widget.decor;
  late RecordShareStyle _style = _initialStyle();

  /// 기억해 둘 불꽃이(바탕색은 보지 않는다). 처음엔 기억해 둔 값이고, 사용자가
  /// 불꽃이를 고르면 그 값으로 바뀐다([RecordShareDecor.onChanged]).
  late RecordShareStyle _savedFlame =
      _decor?.initial ?? RecordShareStyle.standard;
  bool _busy = false;
  bool _unlocking = false;

  /// 아직 구독하지 않은 사용자의 시트인지. 구독하고 돌아오면 꺼진다([_unlock]).
  late bool _free = widget.onUnlock != null;

  /// 구독해야 공유할 수 있는 꾸밈인지. 워터마크·안내·공유 버튼과 공유를 막는 것이
  /// 모두 이 값 하나를 본다.
  bool get _needsSubscription => _free && !_style.isFree;

  RecordShareStyle _initialStyle() {
    final decor = _decor;
    if (decor == null) return RecordShareStyle.standard;
    final initial = decor.initial;
    return decor.canPickFlameOf(initial)
        ? initial
        : initial.withFlame(FlameState.growing);
  }

  void _pickStyle(RecordShareStyle next) {
    if (_busy || next == _style) return;
    if (!next.sameFlame(_style)) _savedFlame = next;
    setState(() => _style = next);
    _decor?.onChanged?.call(next.withFlameOf(_savedFlame));
  }

  /// 구독 화면을 연다. 구독해 꾸미기를 받으면 꾸며본 모습을 그대로 두고 기억한다.
  /// 아무것도 바꾸지 않았으면 기억해 둔 꾸밈으로 연다.
  Future<void> _unlock() async {
    final onUnlock = widget.onUnlock;
    if (onUnlock == null || _busy || _unlocking) return;
    _unlocking = true;
    try {
      final decor = await onUnlock(context);
      if (!mounted || decor == null) return;
      final picked = _style;
      final keep =
          picked != RecordShareStyle.standard && decor.canPickFlameOf(picked);
      setState(() {
        _free = false;
        _decor = decor;
        _style = keep ? picked : _initialStyle();
        _savedFlame = keep ? picked : decor.initial;
      });
      if (keep) decor.onChanged?.call(picked);
    } finally {
      _unlocking = false;
    }
  }

  Rect? _buttonRect() {
    final box = _buttonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _share() async {
    if (_busy || _needsSubscription) return;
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
      if (!sent) return;
      unawaited(
        AnalyticsService.logImageShared(
          content: AnalyticsService.shareContentMonthCard,
        ),
      );
      if (mounted) navigator.pop();
    } catch (e, stack) {
      debugPrint('record share failed: $e\n$stack');
      toaster.show('이미지를 공유하지 못했어요. 잠시 후 다시 시도해주세요', kind: AppToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 나갈 이미지를 [scale]배로 줄여 보인다. 찍는 것은 줄이기 전 크기다.
  Widget _preview(double scale) {
    final size = _shape.logicalSize;
    return Semantics(
      image: true,
      label: recordShareImageLabel(widget.summary),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          width: size.width * scale,
          height: size.height * scale,
          child: FittedBox(
            child: RepaintBoundary(
              key: _boundaryKey,
              child: RecordShareImage(
                summary: widget.summary,
                shape: _shape,
                style: _style,
                arts: _decor?.arts ?? const {},
                watermark: _needsSubscription,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 미리보기 양옆에 고르기 칸을 둔다(Figma 20절 시트 가). 칸 줄은 옆 자리의
  /// 가운데에 오고, 옆 자리는 [AppSizes.sharePickerSideWidth]를 넘지 않아 넓은
  /// 시트에서도 미리보기 곁에 붙는다.
  Widget _decoratedPreview(
    RecordShareDecor decor, {
    required double width,
    required double scale,
  }) {
    final onChanged = _busy ? null : _pickStyle;
    final side = math.min(
      AppSizes.sharePickerSideWidth,
      (width - AppSizes.shareImageWidth * scale) / 2,
    );
    // 칸도 미리보기를 키운 만큼 키워, 화면이 커져도 같은 수(5.5칸)가 보이게 한다.
    final cellScale = (scale / AppSizes.sharePreviewScale).clamp(
      1.0,
      AppSizes.sharePickerMaxCellScale,
    );
    // 칸 줄이 잘리는 선을 전체 화면 미리보기의 아래 끝과 맞춘다.
    final window = AppSizes.shareStoryHeight * scale;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: side,
          child: Center(
            child: _FlamePicker(
              cellScale: cellScale,
              window: window,
              selected: _style,
              canPick: decor.canPickFlameOf,
              onChanged: onChanged == null
                  ? null
                  : (f) => onChanged(_style.withFlameOf(f)),
            ),
          ),
        ),
        _preview(scale),
        SizedBox(
          width: side,
          child: Center(
            child: _PalettePicker(
              cellScale: cellScale,
              window: window,
              selected: _style.palette,
              arts: decor.arts,
              month: widget.summary.month,
              onChanged: onChanged == null
                  ? null
                  : (p) => onChanged(_style.withPalette(p)),
            ),
          ),
        ),
      ],
    );
  }

  /// 시트 내용 폭이 [width]일 때 미리보기 배율. 양옆 칸 자리를 뺀 폭을 다 쓰되
  /// 시트가 화면을 덮지 않을 만큼만 키우고, 폭이 모자란 화면(320폭)은 칸 자리를
  /// 지키도록 줄인다.
  double _previewScale(double width) {
    final maxScale = math.min(
      AppSizes.sharePreviewMaxScale,
      MediaQuery.sizeOf(context).height *
          AppSizes.sharePreviewMaxScreenFraction /
          AppSizes.shareStoryHeight,
    );
    final fit =
        (width - AppSizes.sharePickerSideWidth * 2) / AppSizes.shareImageWidth;
    if (fit > AppSizes.sharePreviewScale) {
      return math.max(AppSizes.sharePreviewScale, math.min(fit, maxScale));
    }
    return math.min(
      AppSizes.sharePreviewScale,
      (width - AppSizes.sharePickerFlameTile * 2) / AppSizes.shareImageWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final decor = _decor;
    final needsSubscription = _needsSubscription;
    final title = '나의 ${summary.month.month}월 기록';
    return SafeArea(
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
          children: [
            // 내용이 좁아도 시트는 화면 폭을 다 쓴다.
            const SizedBox(width: double.infinity),
            AppSheetHeader(title: title, centered: true),
            const SizedBox(height: AppSpacing.xs),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final scale = _previewScale(width);
                // 모양을 바꿔도 시트 높이가 변하지 않게 전체 화면 높이로 자리를
                // 고정한다. 미리보기를 줄인 좁은 화면에서도 칸 줄 자리는 지킨다.
                return SizedBox(
                  height:
                      AppSizes.shareStoryHeight *
                      math.max(scale, AppSizes.sharePreviewScale),
                  child: decor != null
                      ? _decoratedPreview(decor, width: width, scale: scale)
                      : Center(child: _preview(scale)),
                );
              },
            ),
            if (_free) ...[
              const SizedBox(height: AppSpacing.xs),
              _FreeHint(needsSubscription: needsSubscription),
            ],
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
                onPressed: _busy
                    ? null
                    : needsSubscription
                    ? _unlock
                    : _share,
                child: Text(
                  needsSubscription ? recordShareSubscribeLabel : '이미지 공유하기',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 무료 사용자 시트의 미리보기 아래 안내. 두 문구 가운데 큰 쪽만큼 자리를 잡아,
/// 좁은 화면이나 큰 글자에서 한쪽만 두 줄이 돼도 꾸며볼 때 시트가 튀지 않는다. 문구가
/// 바뀌면 읽기 도구에도 알린다.
class _FreeHint extends StatelessWidget {
  const _FreeHint({required this.needsSubscription});

  final bool needsSubscription;

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: needsSubscription ? 1 : 0,
      alignment: Alignment.center,
      children: [
        for (final copy in const [recordShareTryCopy, recordShareSubscribeCopy])
          Semantics(
            liveRegion: true,
            child: Text(
              keepAll(copy),
              semanticsLabel: copy,
              textAlign: TextAlign.center,
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

/// 이미지 모양 고르기: 모양 그림과 모양 이름(전체 화면·카드). 누르면 위 미리보기가
/// 그 모양으로 바뀐다. 비율 숫자와 쓰임새(스토리용 등)는 적지 않는다.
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
                          : AppFontWeight.semibold,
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

/// 못 모은 불꽃이를 옅게 그리는 불투명도(Figma 291:1128 레이어 25%). 구독 화면의
/// 고르기 칸 예시도 같은 값을 쓴다.
const double recordShareLockedFlameOpacity = 0.25;

/// 고른 칸 둘레의 테. 누르는 칸 안쪽에 그린다. 구독 화면의 고르기 칸 예시도 같은
/// 테를 쓴다.
const BoxDecoration recordSharePickedRing = BoxDecoration(
  shape: BoxShape.circle,
  border: Border.fromBorderSide(
    BorderSide(color: AppColors.brandPrimary, width: AppSizes.sharePickerRing),
  ),
);

/// 예전 기본 그림 칸의 이름(읽기 도구). 도감에 없는 그림이라 따로 붙인다.
const String recordSharePlainFlameName = '기본 불꽃이';

/// 불꽃이 고르기: 시트를 처음 열 때 골라져 있는 자라는 중을 맨 위에, 그 아래에
/// 예전 기본 그림([FlameCostume.plain])을 놓는다. 둘은 늘 있고 밤 바탕이면 무료로
/// 공유한다. 나머지 오늘의 불꽃이와 비밀의 불꽃이는 도감 순서대로 세로로 놓는다.
/// 모은 것은 밤색 원(도감 뱃지와 같은 문법)이다. 불꽃이는 공유 이미지와 같은 크기
/// 고정 그림이고, 비밀의 불꽃이는 차림 그대로다.
///
/// 모은 것만 놓는다. 무료 사용자에게도 같다: 못 고르는 것을 보였다가 구독한 뒤에
/// 사라지지 않게 한다.
///
/// 칸 줄은 5.5칸 창([_PickerColumn]) 안에서 위아래로 스크롤한다. 다 들지
/// 않으면 마지막 칸이 반쯤 잘려 보여 아래에 더 있는 것을 알린다(Figma 42절 42-3 나,
/// 571:3985).
class _FlamePicker extends StatelessWidget {
  const _FlamePicker({
    required this.cellScale,
    required this.window,
    required this.selected,
    required this.canPick,
    required this.onChanged,
  });

  /// 칸을 키우는 배율(폭 360 화면에서 1).
  final double cellScale;

  /// 칸 줄 창의 높이([_PickerColumn.window]).
  final double window;

  /// 고른 꾸밈(불꽃이만 본다).
  final RecordShareStyle selected;
  final bool Function(RecordShareStyle flame) canPick;

  /// 고른 불꽃이를 꾸밈에 담아 넘긴다(바탕색은 기본값이라 보지 않는다). null
  /// 이면 누를 수 없다(이미지를 만드는 중).
  final ValueChanged<RecordShareStyle>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final choices = [
      (FlameBadge.ofState(FlameState.growing).name, const RecordShareStyle()),
      (
        recordSharePlainFlameName,
        const RecordShareStyle(costume: FlameCostume.plain),
      ),
      for (final badge in FlameBadge.all)
        if (badge.state != FlameState.growing)
          if (_flameOf(badge) case final flame?)
            if (canPick(flame)) (badge.name, flame),
    ];
    return _PickerColumn(
      tile: AppSizes.sharePickerFlameTile * cellScale,
      window: window,
      selectedIndex: choices.indexWhere((c) => c.$2.sameFlame(selected)),
      children: [
        for (final (name, flame) in choices)
          _FlameOption(
            name: name,
            flame: flame,
            selected: flame.sameFlame(selected),
            onTap: onChanged == null ? null : () => onChanged(flame),
          ),
      ],
    );
  }
}

/// 뱃지의 불꽃이를 꾸밈에 담는다. 기록한 날 뱃지는 따로 그린 그림이 없어 null.
RecordShareStyle? _flameOf(FlameBadge badge) => switch (badge.group) {
  FlameBadgeGroup.today => RecordShareStyle(flame: badge.state!),
  FlameBadgeGroup.secret => RecordShareStyle(costume: badge.costume),
  FlameBadgeGroup.recordDays => null,
};

/// 고르기 칸 세로 줄. [window] 높이에 5.5칸이 딱 들게 칸 사이를 벌려 위아래로
/// 스크롤한다. 처음 열 때는 맨 위에서 시작하고, 고른 칸이 거기서 다 보이지 않을
/// 때만 그 칸이 창 가운데 오도록 스크롤해 둔다.
class _PickerColumn extends StatefulWidget {
  const _PickerColumn({
    required this.tile,
    required this.window,
    required this.selectedIndex,
    required this.children,
  });

  /// 칸 하나의 높이. [children]은 이 높이에 맞춰 통째로 키운다.
  final double tile;

  /// 스크롤 창의 높이.
  final double window;

  /// 고른 칸의 차례. 없으면 -1.
  final int selectedIndex;
  final List<Widget> children;

  @override
  State<_PickerColumn> createState() => _PickerColumnState();
}

class _PickerColumnState extends State<_PickerColumn> {
  final ScrollController _scroll = ScrollController();

  /// 고른 칸이 맨 위에서도 다 보이면 맨 위로, 아니면 그 칸을 창 가운데로
  /// 스크롤한다. 맨 위 칸을 까닭 없이 가리지 않는다.
  void _revealSelected() {
    if (!mounted || !_scroll.hasClients || widget.selectedIndex < 0) return;
    final position = _scroll.position;
    final top = widget.selectedIndex * (widget.tile + _gap);
    final fitsAtTop = top + widget.tile <= position.viewportDimension;
    final target = fitsAtTop
        ? 0.0
        : top - (position.viewportDimension - widget.tile) / 2;
    _scroll.jumpTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 창에 온전히 보이는 칸 수. 다음 칸이 반쯤 잘려 보여야 아래에 더 있는 것을 알
  /// 수 있다.
  static const int _wholeCells = 5;

  double get _gap =>
      (widget.window - widget.tile * (_wholeCells + 0.5)) / _wholeCells;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 화면을 돌리거나 창 크기를 바꾸면 칸 크기가 바뀌어 고른 칸이 밖으로 밀릴 수
    // 있다.
    MediaQuery.sizeOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.window),
      child: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, child) in widget.children.indexed) ...[
              if (i > 0) SizedBox(height: _gap),
              SizedBox.square(
                dimension: widget.tile,
                child: FittedBox(child: child),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FlameOption extends StatelessWidget {
  const _FlameOption({
    required this.name,
    required this.flame,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final RecordShareStyle flame;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final mascot = FlameMascot(
      state: flame.flame,
      costume: flame.costume,
      height: AppSizes.sharePickerMascotHeight,
      fixedBodySize: true,
      // 공유 이미지(줄여 보이는 미리보기)와 같은 얼굴 굵기로 그린다.
      proportionalLines: true,
    );
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      inMutuallyExclusiveGroup: true,
      label: name,
      child: _PickerCell(
        size: AppSizes.sharePickerFlameTile,
        selected: selected,
        onTap: onTap,
        child: Ink(
          width: AppSizes.sharePickerFlameDisc,
          height: AppSizes.sharePickerFlameDisc,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.flameNight,
          ),
          child: Center(child: mascot),
        ),
      ),
    );
  }
}

/// 바탕색 고르기: 색 원을 세로로 놓는다. 밝은 색 원에는 옅은 테를 둘러 흰 시트와
/// 가르고, 계절 그림을 그리는 색 원에는 그 표시를 찍는다.
///
/// 불꽃이 칸 줄처럼 5.5칸 창([_PickerColumn]) 안에서 스크롤한다.
class _PalettePicker extends StatelessWidget {
  const _PalettePicker({
    required this.cellScale,
    required this.window,
    required this.selected,
    required this.arts,
    required this.month,
    required this.onChanged,
  });

  /// 칸을 키우는 배율(폭 360 화면에서 1).
  final double cellScale;

  /// 칸 줄 창의 높이([_PickerColumn.window]).
  final double window;

  final RecordSharePalette selected;

  /// 켜 둔 계절 그림과 공유하는 달. 미리보기에 그림이 나오는 칸에만 표시를 찍는다.
  final Set<RecordShareArt> arts;
  final DateTime month;

  /// null 이면 누를 수 없다(이미지를 만드는 중).
  final ValueChanged<RecordSharePalette>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    const palettes = RecordSharePalette.values;
    return _PickerColumn(
      tile: AppSizes.sharePickerFlameTile * cellScale,
      window: window,
      selectedIndex: palettes.indexOf(selected),
      children: [
        for (final palette in palettes)
          Semantics(
            button: true,
            selected: palette == selected,
            enabled: onChanged != null,
            inMutuallyExclusiveGroup: true,
            label: '${palette.label} 바탕',
            child: _PickerCell(
              size: AppSizes.sharePickerFlameTile,
              selected: palette == selected,
              onTap: onChanged == null ? null : () => onChanged(palette),
              child: Ink(
                width: AppSizes.sharePickerFlameDisc,
                height: AppSizes.sharePickerFlameDisc,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.background,
                  border: palette.isLight
                      ? Border.all(color: AppColors.divider)
                      : null,
                ),
                child: switch (recordShareSwatchPainter(
                  palette,
                  palette.artFor(arts, month),
                )) {
                  null => null,
                  final painter => CustomPaint(painter: painter),
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// 고르기 칸 하나: [size] 원 안 가운데에 [child]를 두고, 고른 칸이면 둘레에 테를
/// 두른다. 누름 물결은 원 안에서만 퍼진다.
class _PickerCell extends StatelessWidget {
  const _PickerCell({
    required this.size,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final double size;
  final bool selected;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      foregroundDecoration: selected ? recordSharePickedRing : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(child: child),
        ),
      ),
    );
  }
}
