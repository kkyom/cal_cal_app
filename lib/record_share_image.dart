import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'app_identity.dart';
import 'flame_status.dart';
import 'month_record_summary.dart';
import 'record_share_scenes.dart';
import 'record_share_style.dart';
import 'record_share_watermark.dart';
import 'record_share_winter.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 공유 이미지의 모양. 같은 내용을 두 비율로 낸다.
enum RecordShareShape {
  /// 9:16(1080×1920). 폰 화면을 꽉 채운다(스토리 등).
  story('전체 화면'),

  /// 4:5(1080×1350). 카드처럼 보인다(피드 게시물 등).
  post('카드');

  const RecordShareShape(this.label);

  /// 미리보기 시트의 고르기 칸에 쓰는 이름. 어디에 올리라고 정해 주지 않도록
  /// 쓰임새(스토리·게시물)가 아니라 보이는 모양으로 부른다.
  final String label;

  /// 논리 크기를 이 배율로 찍는다(폭 360 → 1080px).
  static const double pixelRatio = 3;

  /// 화면에 그리는 논리 크기. 앱의 크기·글자 토큰을 그대로 쓴다.
  Size get logicalSize => Size(
    AppSizes.shareImageWidth,
    this == story ? AppSizes.shareStoryHeight : AppSizes.sharePostHeight,
  );
}

/// 기록한 날이 이보다 적은 달은 말풍선이 다짐하는 문구로 바뀐다.
const int recordShareSparseDays = 7;

/// 공유 이미지 말풍선 문구. 숫자를 넣지 않는다.
String recordShareBubbleCopy(MonthRecordSummary summary) =>
    summary.recordedDays < recordShareSparseDays
    ? '이제 진짜 불 붙인다'
    : '${summary.month.month}월도 잘 탔다!';

/// 읽기 도구에 읽히는 공유 이미지 설명.
String recordShareImageLabel(MonthRecordSummary summary) {
  final parts = [
    '${summary.month.year}년 ${summary.month.month}월 기록 이미지',
    '기록한 날 ${summary.recordedDays}일',
    for (final (_, label, days) in _legend(summary)) '$label $days일',
  ];
  return parts.join(', ');
}

/// 범례에 올리는 종류와 일수. 하루도 없는 종류는 뺀다(0을 숫자로 드러내지 않는다).
/// 이름은 기록 탭 달력의 범례와 같다.
List<(FlameMarkKind, String, int)> _legend(MonthRecordSummary s) => [
  if (s.achievedDays > 0) (FlameMarkKind.big, '달성', s.achievedDays),
  if (s.nearDays > 0) (FlameMarkKind.small, '근접', s.nearDays),
  if (s.recordedOnlyDays > 0) (FlameMarkKind.ember, '기록만', s.recordedOnlyDays),
];

/// 기록 탭에서 공유하는 한 달 이미지(Figma 14절 가, 214:3584·214:4194).
///
/// 바탕 위 흰 달력 카드에 달 이름, 날짜별 불꽃 표시, 기록한 날 수와 종류별
/// 일수, 불꽃이, 앱 이름만 담는다. 칼로리·목표·탄단지·음식 이름은 싣지 않는다.
/// 기록 없는 날은 지난날과 앞날을 가리지 않고 숫자만 둔다.
///
/// 바탕색과 불꽃이는 [style]을 따른다(구독자 꾸미기, Figma 20절 291:902). 기본은
/// 밤색 + 자라는 중이다. 불꽃이는 크기 고정 그림이라 어느 상태를 골라도 몸통
/// 자리가 같다.
///
/// 크기는 [RecordShareShape.logicalSize]로 고정이고 기기의 글자 크기 설정을 따르지
/// 않는다. 화면에서는 줄여서 보이고([FittedBox]), [captureRecordShareImage]가
/// 이 위젯을 감싼 [RepaintBoundary]를 [RecordShareShape.pixelRatio]배로 찍는다.
class RecordShareImage extends StatelessWidget {
  const RecordShareImage({
    super.key,
    required this.summary,
    required this.shape,
    this.style = RecordShareStyle.standard,
    this.arts = const {},
    this.watermark = false,
  });

  final MonthRecordSummary summary;
  final RecordShareShape shape;
  final RecordShareStyle style;

  /// 켜 둔 계절 그림(Remote Config). 켜져 있어도 그 그림을 얹는 바탕이고 그 달에
  /// 맞을 때만 그린다([RecordSharePalette.artFor]).
  ///
  /// 스토리용은 풍경을 앞뒤에 덧그리고 배치는 그대로다(눈 온 날만 불꽃이와 말풍선을
  /// 조금 옮긴다). 게시물용은 달력 카드를 줄여 아래에 풍경 자리를 낸다.
  final Set<RecordShareArt> arts;

  /// 앱 이름을 사선으로 깐다(무료 사용자가 꾸며본 미리보기, Figma 50절). 화면
  /// 캡처로 쓰는 것을 막는 표시라 달력 카드 위까지 지나가되, 불꽃이·날짜·불꽃 표시
  /// 아래에 깔아 그림을 가리지 않는다. 이미지 안에 그려 찍은 그림에도 남는다.
  final bool watermark;

  @override
  Widget build(BuildContext context) {
    final size = shape.logicalSize;
    final story = shape == RecordShareShape.story;
    final art = style.palette.artFor(arts, summary.month);
    final contentWidth = size.width - AppSpacing.xl * 2;
    final card = _CalendarCard(
      summary: summary,
      compact: !story,
      flame: style.flame,
      costume: style.costume,
      watermark: watermark,
    );
    // 앱을 모르는 사람이 보는 그림이라 이름 뒤에 무슨 앱인지 붙인다. 한 줄에 색
    // 하나, 이름만 굵게 둬 로고처럼 읽힌다.
    final appNameLine = Text.rich(
      TextSpan(
        style: AppTextStyles.small.copyWith(color: style.palette.appName),
        children: const [
          TextSpan(
            text: appName,
            style: TextStyle(fontWeight: AppFontWeight.bold),
          ),
          TextSpan(text: ' $appTagline'),
        ],
      ),
      maxLines: 1,
    );

    final Widget body;
    if (!story && art != null) {
      // 그림이 있는 게시물용: 카드를 86%로 줄이고 그 아래 앱 이름을 둔다. 이 묶음은
      // 위 28과 아래 풍경 자리를 뺀 자리 가운데에 오고, 넘치는 6주 달은 통째로 조금
      // 줄인다(AppSizes.shareWinterCardTop 설명).
      const scale = AppSizes.shareWinterCardScale;
      final (nameGap, bottom) = art == RecordShareArt.newYear2027
          ? (AppSizes.shareNewYearNameGap, AppSizes.shareNewYearContentBottom)
          : (AppSizes.shareWinterNameGap, AppSizes.shareWinterContentBottom);
      body = Padding(
        padding: EdgeInsets.only(
          top: AppSizes.shareWinterCardTop,
          bottom: bottom,
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: contentWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    painter: art == RecordShareArt.winter
                        ? const RecordShareBulbStringPainter(
                            radius: AppRadius.xl * scale,
                          )
                        : null,
                    foregroundPainter: art == RecordShareArt.snowDay
                        ? const RecordShareSnowCapPainter(
                            lift: AppSizes.shareSnowCapLiftCompact,
                          )
                        : null,
                    child: SizedBox(
                      width: contentWidth * scale,
                      child: FittedBox(
                        child: SizedBox(width: contentWidth, child: card),
                      ),
                    ),
                  ),
                  SizedBox(height: nameGap),
                  appNameLine,
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      body = Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: story ? AppSizes.shareStorySafeInset : AppSpacing.sm,
        ),
        child: Center(
          // 6주짜리 달이나 줄이 높은 글꼴에서도 넘치지 않게, 자리보다 크면
          // 통째로 줄인다.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: contentWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (story) ...[
                    _MascotLine(
                      copy: recordShareBubbleCopy(summary),
                      style: style,
                      onSnow: art == RecordShareArt.snowDay,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  if (art == RecordShareArt.snowDay)
                    CustomPaint(
                      foregroundPainter: const RecordShareSnowCapPainter(
                        lift: AppSizes.shareSnowCapLift,
                      ),
                      child: card,
                    )
                  else
                    card,
                  SizedBox(height: story ? AppSpacing.sm : AppSpacing.xs),
                  appNameLine,
                ],
              ),
            ),
          ),
        ),
      );
    }

    final picture = art == null
        ? body
        : CustomPaint(
            painter: _artPainter(art, back: true),
            foregroundPainter: _artPainter(art, back: false),
            child: body,
          );
    return MediaQuery(
      // 나가는 이미지는 어느 기기에서 만들어도 같아야 한다.
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.noScaling, boldText: false),
      child: ExcludeSemantics(
        child: SizedBox.fromSize(
          size: size,
          child: ColoredBox(
            color: style.palette.background,
            child: watermark
                ? RecordShareWatermark(
                    color: style.palette.isLight
                        ? AppColors.shareWatermarkOnLight
                        : AppColors.shareWatermarkOnDark,
                    child: picture,
                  )
                : picture,
          ),
        ),
      ),
    );
  }

  /// [art]의 내용 뒤([back]) / 내용 위 그림.
  CustomPainter? _artPainter(RecordShareArt art, {required bool back}) {
    final story = shape == RecordShareShape.story;
    switch (art) {
      case RecordShareArt.winter:
        // 가랜드·눈은 모두 내용 위 층이다(서로 겹치지 않는 자리).
        final colors = style.palette.winter;
        if (back || colors == null) return null;
        return story
            ? RecordShareWinterStoryPainter(colors)
            : RecordShareWinterPostPainter(colors);
      case RecordShareArt.snowDay:
        return RecordShareSnowDayPainter(story: story, back: back);
      case RecordShareArt.newYear2027:
        return RecordShareNewYearPainter(story: story, back: back);
    }
  }
}

/// `growing` 불꽃이 그림 상자(136×120) 안에서 몸통이 그려지는 범위(상자 높이에
/// 대한 비율). 상자 위·아래·오른쪽은 투명한 여백이라, 상자끼리 맞추면 몸통은 글자나
/// 말풍선과 어긋나 보인다. 4배로 그려 불투명한 픽셀로 잰 값이다. 공유 이미지는
/// 크기 고정 그림이라 어느 상태든 몸통이 이 자리다(기록 전만 베개 위라 9 높다).
const double _flameBodyTop = 29.75 / 120;
const double _flameBodyBottom = 116 / 120;

/// 크기 고정 그림에서 말풍선 꼬리가 걸치는 높이(상자 y 73~97, 몸통 아래쪽)에 있는
/// 그림의 오른쪽 끝(상자 높이에 대한 비율, 위젯 좌표. 4배로 그려 잰 값). 기록
/// 시작은 손에 든 성냥(120.25), 자라는 중은 벌린 손(115), 달성은 깃대를 쥔 손
/// (114.25), 기록 전은 베개 윗모서리(119), 넘음은 기운 몸통(102), 어제 없음은
/// 달력(143)이다.
/// Zzz·깃발은 꼬리보다 높이 있어 보지 않는다.
/// 차림을 입은 불꽃이는 자라는 중 몸통이다. 산타는 옆에 놓인 선물 상자(128)가
/// 말풍선 몸통 높이까지 내려와 그 오른쪽이고, 눈 맞은 불꽃이는 목도리가 몸통 안에
/// 들고 눈송이가 꼬리보다 높아 몸통 오른쪽 그대로다.
double _flameSideRight(RecordShareStyle style) => switch (style.costume) {
  FlameCostume.santa => 128 / 120,
  FlameCostume.snow => 104.75 / 120,
  null => switch (style.flame) {
    FlameState.beforeRecord => 119 / 120,
    FlameState.started => 120.25 / 120,
    FlameState.growing => 115 / 120,
    FlameState.reached => 114.25 / 120,
    FlameState.over => 102 / 120,
    FlameState.missedYesterday => 143 / 120,
  },
};

/// 스토리용: 카드 위에 선 불꽃이와 그 옆 말풍선.
///
/// 말풍선 아래끝을 불꽃이 몸통 아래끝에 맞추고, 꼬리 끝은 몸통 오른쪽에서
/// [AppSpacing.xxs] 떨어뜨린다(꼬리 높이에 소품이 있으면 그 오른쪽에서).
/// 불꽃이 크기([AppSizes.shareMascotHeight])는 이 맞춤에서 말풍선 가운데(꼬리)가
/// 불꽃이 눈높이에 오도록 골랐다.
class _MascotLine extends StatelessWidget {
  const _MascotLine({
    required this.copy,
    required this.style,
    this.onSnow = false,
  });

  final String copy;
  final RecordShareStyle style;

  /// 카드 위에 눈이 쌓였는지. 불꽃이를 눈에 살짝 묻고, 흰 말풍선은 눈에서 띄운다.
  final bool onSnow;

  static const double _height = AppSizes.shareMascotHeight;

  /// 말풍선을 눈에서 띄우는 높이. 달성 불꽃이는 깃발이 말풍선 위에 있어 덜 올린다.
  double get _bubbleLift {
    if (!onSnow) return 0;
    return style.costume == null && style.flame == FlameState.reached
        ? AppSizes.shareSnowBubbleLiftFlag
        : AppSizes.shareSnowBubbleLift;
  }

  @override
  Widget build(BuildContext context) {
    final palette = style.palette;
    // 그림 상자 오른쪽 끝에서 꼬리 높이 그림의 오른쪽 끝까지(달력은 상자 밖이라
    // 음수다).
    final rightMargin = FlameMascot.aspectRatio - _flameSideRight(style);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Transform.translate(
            offset: Offset(0, onSnow ? AppSizes.shareSnowFlameDrop : 0),
            child: FlameMascot(
              state: style.flame,
              costume: style.costume,
              height: _height,
              fixedBodySize: true,
              onLightSurface: palette.isLight,
            ),
          ),
          // 자리는 그대로 두고 그림만 옮겨 줄 높이가 변하지 않는다.
          // 가로: 상자 오른쪽 여백만큼 당기고 꼬리(몸통에 1 겹쳐 그린다)와 간격만큼
          // 되민다. 세로: 상자 아래 여백만큼 올려 몸통 아래끝에 맞춘다.
          Flexible(
            child: Transform.translate(
              offset: Offset(
                -_height * rightMargin +
                    (AppSizes.bubbleTailHeight - 1) +
                    AppSpacing.xxs,
                -_height * (1 - _flameBodyBottom) - _bubbleLift,
              ),
              child: _SideBubble(
                text: copy,
                color: palette.bubble,
                textColor: palette.onBubble,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 왼쪽의 불꽃이를 가리키는 말풍선. 대시보드 카드의 `FlameBubble`과 같은 모양·
/// 글자이고 꼬리만 왼쪽이다. 색은 바탕을 따른다([RecordSharePalette.bubble]).
class _SideBubble extends StatelessWidget {
  const _SideBubble({
    required this.text,
    required this.color,
    required this.textColor,
  });

  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SideBubblePainter(color),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: AppSpacing.xs,
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.small.copyWith(
            color: textColor,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
      ),
    );
  }
}

class _SideBubblePainter extends CustomPainter {
  const _SideBubblePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 14.0;
    // 위를 보는 꼬리(폭 14, 높이 8)를 왼쪽으로 눕힌다.
    const along = AppSizes.bubbleTailWidth;
    const out = AppSizes.bubbleTailHeight;
    final cy = size.height / 2;
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(r)),
      );
    // 꼬리는 몸통에 1px 겹쳐 그려 합친다.
    final tail = Path()
      ..moveTo(1, cy - along / 2)
      ..lineTo(1 - out, cy)
      ..lineTo(1, cy + along / 2)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.union, body, tail),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_SideBubblePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 흰 달력 카드. 줄여 보이고 남의 피드에 섞여도 읽히도록 글자를 앱 안 달력보다
/// 한 단계씩 굵게 쓴다(보통 → semibold, bold → heavy).
class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.summary,
    required this.compact,
    required this.flame,
    required this.costume,
    required this.watermark,
  });

  final MonthRecordSummary summary;

  /// 게시물용: 높이가 모자라 불꽃이가 카드 머리로 들어오고 말풍선이 빠진다.
  final bool compact;

  /// 게시물용 카드 머리의 불꽃이. 흰 카드 위라 소품을 늘 잉크로 그린다.
  final FlameState flame;

  /// [flame] 대신 그리는 비밀의 불꽃이 차림.
  final FlameCostume? costume;

  /// [RecordShareImage.watermark]. 흰 카드라 바탕과 따로 깐다.
  final bool watermark;

  static const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  @override
  Widget build(BuildContext context) {
    final month = '${summary.month.year}년 ${summary.month.month}월';
    final count = Text.rich(
      TextSpan(
        style: AppTextStyles.small.copyWith(
          color: AppColors.textSecondary,
          fontWeight: AppFontWeight.semibold,
        ),
        children: [
          const TextSpan(text: '기록한 날 '),
          TextSpan(
            text: '${summary.recordedDays}일',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: AppFontWeight.heavy,
            ),
          ),
        ],
      ),
      maxLines: 1,
    );
    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: compact ? AppSpacing.sm : AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            child: compact
                ? Row(
                    children: [
                      // 상자가 아니라 몸통의 가운데를 옆 글자 묶음 가운데에
                      // 맞춘다. 그러면 머리 끝이 달 이름 윗부분, 몸통 아래끝이
                      // '기록한 날' 아래끝과 맞는다(불꽃이 크기는 이 맞춤으로 골랐다).
                      Transform.translate(
                        offset: const Offset(
                          0,
                          -AppSizes.shareMascotHeightCompact *
                              ((_flameBodyTop + _flameBodyBottom) / 2 - 0.5),
                        ),
                        child: FlameMascot(
                          state: flame,
                          costume: costume,
                          height: AppSizes.shareMascotHeightCompact,
                          fixedBodySize: true,
                          onLightSurface: true,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                month,
                                maxLines: 1,
                                style: AppTextStyles.title.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: AppFontWeight.heavy,
                                ),
                              ),
                              count,
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      // 가장 긴 달 이름과 일수가 한 줄에 안 들어가는 글꼴에서는
                      // 달 이름만 줄인다(기록 탭 달력의 머리와 같다).
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            month,
                            maxLines: 1,
                            style: AppTextStyles.headline.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: AppFontWeight.heavy,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      count,
                    ],
                  ),
          ),
          SizedBox(height: compact ? AppSpacing.xs : AppSpacing.sm),
          Row(
            children: [
              for (final d in _weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      d,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          for (final (i, week) in summary.weeks.indexed) ...[
            // 위 주의 표시와 아래 주의 숫자가 붙어 보이지 않게 띄운다.
            if (i > 0) const SizedBox(height: AppSpacing.xxs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final day in week)
                  Expanded(
                    child: day == null
                        ? const SizedBox.shrink()
                        : _DayCell(day: day, kind: summary.marks[day]),
                  ),
              ],
            ),
          ],
          SizedBox(height: compact ? AppSpacing.xs : AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, (kind, label, days)) in _legend(
                  summary,
                ).indexed) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.md),
                  FlameMark(kind: kind, size: AppSizes.flameMarkSmall),
                  const SizedBox(width: AppSpacing.xxs),
                  Text.rich(
                    TextSpan(
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: AppFontWeight.semibold,
                      ),
                      children: [
                        TextSpan(text: '$label '),
                        TextSpan(
                          text: '$days',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: AppFontWeight.heavy,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: watermark
          ? RecordShareWatermark(
              color: AppColors.shareWatermarkOnCard,
              radius: AppRadius.xl,
              child: content,
            )
          : content,
    );
  }
}

/// 달력 한 칸: 숫자 위, 표시 아래. 기록 없는 날은 표시 자리만 비워 둔다.
class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.kind});

  final int day;
  final FlameMarkKind? kind;

  @override
  Widget build(BuildContext context) {
    final kind = this.kind;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$day',
          maxLines: 1,
          softWrap: false,
          style: AppTextStyles.caption.copyWith(
            color: kind == null
                ? AppColors.textTertiary
                : AppColors.textPrimary,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
        const SizedBox(height: 2),
        if (kind == null)
          const SizedBox.square(dimension: AppSizes.shareFlameMark)
        else
          FlameMark(kind: kind, size: AppSizes.shareFlameMark),
      ],
    );
  }
}

/// [boundaryKey]가 붙은 [RepaintBoundary](안에 [RecordShareImage])를 PNG 로 찍는다.
///
/// 화면에서 줄여 보이고 있어도 원래 논리 크기의 [RecordShareShape.pixelRatio]배로
/// 나온다. 아직 그려지지 않았으면 [StateError]를 던진다.
Future<Uint8List> captureRecordShareImage(GlobalKey boundaryKey) async {
  final boundary = boundaryKey.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) {
    throw StateError('공유 이미지가 아직 그려지지 않았다');
  }
  final image = await boundary.toImage(pixelRatio: RecordShareShape.pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('공유 이미지를 PNG 로 바꾸지 못했다');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
