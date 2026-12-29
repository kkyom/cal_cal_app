/// 영양성분표 스캔과 음식 사진 분석이 함께 쓰는 "사진 촬영 / 앨범에서 선택"
/// 선택지와 하루 무료 횟수 관련 위젯.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'flame_status.dart';
import 'nutrition_scan_quota.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 왼쪽 글자 + 오른쪽 남색 칩 한 줄. 무료는 "오늘 남은 횟수" + "2 / 3회",
/// 구독 중은 "사진 인식" + "무제한"이다.
///
/// 구독 중에도 줄 모양을 바꾸지 않는다. 음식 분석 결과의 빼꼼 불꽃이 머리가
/// 이 줄의 글자와 칩 사이 빈 가운데에 들어가기 때문이다. 긴 칩 하나를 왼쪽에
/// 두면 머리가 칩 끝을 덮는다.
class ScanQuotaRow extends StatelessWidget {
  const ScanQuotaRow({super.key, required this.quota});

  final NutritionScanQuotaStatus quota;

  @override
  Widget build(BuildContext context) {
    final subscribed = quota.isSubscribed;
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Text(
              subscribed ? '사진 인식' : '오늘 남은 횟수',
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
                fontWeight: AppFontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          _QuotaChip(
            text: subscribed
                ? '무제한'
                : '${quota.remaining} / $kFreeDailyScanLimit회',
            semanticsLabel: subscribed
                ? null
                : '$kFreeDailyScanLimit회 중 ${quota.remaining}회',
          ),
        ],
      ),
    );
  }
}

/// 사진 인식 화면의 사진 바로 아래 "오늘 남은 횟수" 줄. [quota]가 null(로그인 전,
/// 아직 받지 못함)이면 아무것도 그리지 않고, 있으면 위에 `AppSpacing.sm` 틈을 둔다.
///
/// 화면은 [nutritionScanQuotaStatusStream]을 initState 에서 한 번 구독해 받은 값을
/// 넘긴다. 인식하면 서버가 횟수 문서를 바꾸므로 바로 줄어든다. (StreamBuilder 를
/// 여기 두면 화면 모양이 바뀌어 이 줄이 새로 생길 때마다 다시 구독해야 한다.)
class ScanQuotaUnderPhoto extends StatelessWidget {
  const ScanQuotaUnderPhoto({super.key, required this.quota});

  final NutritionScanQuotaStatus? quota;

  @override
  Widget build(BuildContext context) {
    final quota = this.quota;
    if (quota == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: ScanQuotaRow(quota: quota),
    );
  }
}

class _QuotaChip extends StatelessWidget {
  const _QuotaChip({required this.text, this.semanticsLabel});

  final String text;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: AppColors.brandPrimaryTint,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        semanticsLabel: semanticsLabel,
        style: AppTextStyles.small.copyWith(
          color: AppColors.brandPrimary,
          fontWeight: AppFontWeight.bold,
        ),
      ),
    );
  }
}

/// 사진 출처(영양성분표 스캔·음식 사진 분석) 선택지 한 줄. 모양은 [SheetOption].
class ScanSourceOption extends StatelessWidget {
  const ScanSourceOption({
    super.key,
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SheetOption(
      icon: icon,
      title: label,
      subtitle: description,
      onTap: onTap,
    );
  }
}

/// 오늘 무료 횟수를 다 썼을 때 촬영·앨범 선택지 대신 보여주는 안내와 버튼.
///
/// [onSubscribe]가 null 이면(구독을 열지 않은 동안) 구독 문장과 "구독하기"
/// 버튼을 빼고 "내일 다시 쓸 수 있어요."만 적는다. "광고 보고 충전하기"는 늘
/// 보이고, 누르면 [onWatchAd]를 부른다.
class ScanQuotaExhaustedNotice extends StatelessWidget {
  const ScanQuotaExhaustedNotice({
    super.key,
    required this.onWatchAd,
    this.onSubscribe,
  });

  final VoidCallback onWatchAd;
  final VoidCallback? onSubscribe;

  @override
  Widget build(BuildContext context) {
    final subscribe = onSubscribe;
    final title = '오늘 쓸 수 있는 $kFreeDailyScanLimit회를 다 썼어요';
    final body = subscribe != null
        ? '구독하면 횟수 제한 없이 쓸 수 있어요.\n무료 횟수는 내일 다시 채워져요.'
        : '내일 다시 쓸 수 있어요.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.bgFieldTint,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                keepAll(title),
                semanticsLabel: title,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textStrong,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                keepAll(body),
                semanticsLabel: body,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                  height: AppLineHeight.normal,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (subscribe != null) ...[
          FilledButton(
            onPressed: subscribe,
            style: AppButtonStyles.primaryCta,
            child: const Text('구독하기'),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        TextButton(
          onPressed: onWatchAd,
          style: AppButtonStyles.secondaryCta,
          child: const Text('광고 보고 충전하기'),
        ),
      ],
    );
  }
}

/// "광고 보고 충전하기"를 아직 광고에 잇지 않은 동안의 동작: 시트를 닫고 준비
/// 중이라고 알린다. 광고 충전을 붙이면 호출부의 `onWatchAd`를 바꾼다.
void closeSheetForPendingAdCharge(BuildContext sheetContext) {
  final toaster = AppToaster.of(sheetContext);
  Navigator.pop(sheetContext);
  toaster.show('광고 보고 충전하기는 준비 중이에요', kind: AppToastKind.info);
}

/// 처음 사진 선택을 취소했을 때 스캔 화면을 닫는다. 자기 화면이 아직 맨 위에
/// 살아 있을 때만 닫는다.
///
/// 앨범을 내리자마자 뒤로 스와이프하면 선택 결과보다 화면이 먼저 닫힌다.
/// 닫히는 애니메이션 동안 `mounted`는 아직 true라, 확인 없이 pop하면 이미
/// 닫히는 화면을 건너뛰고 그 아래 화면(검색 화면, 루트면 검은 화면)을 닫는다.
void popScanScreenIfCurrent(BuildContext context) {
  if (ModalRoute.of(context)?.isCurrent != true) return;
  Navigator.pop(context);
}

/// 검색 화면 "사진으로 기록"에서 무엇을 찍는지.
enum PhotoRecordKind { nutritionLabel, foodPhoto }

/// [showPhotoRecordSheet]에서 고른 것: 무엇을([kind]) 어디서([source]).
typedef PhotoRecordChoice = ({PhotoRecordKind kind, ImageSource source});

/// 검색 화면 "사진으로 기록"이 여는 시트(Figma 19절 N·O). 먼저 영양성분표인지
/// 음식 사진인지 고르고, 이어서 촬영·앨범을 고른다. 닫거나 횟수를 다 썼으면 null.
///
/// [only]를 주면 첫 단계를 건너뛰고 그 종류의 촬영·앨범 선택지만 보인다(홈의
/// 음식 사진 기록). 이때는 돌아갈 단계가 없어 뒤로 꺾쇠를 두지 않고, 제목은
/// 첫 단계와 같은 '사진으로 기록하기'다.
///
/// [source]를 주면 거꾸로 출처가 정해져 있고 종류만 묻는다(홈 기록 메뉴의
/// '앨범에서 선택', Figma 22절 C). 종류를 고르면 둘째 단계 없이 바로 닫으며
/// 그 출처로 돌려준다. 제목은 출처 이름이고, 아래에 무엇을 고르는지 한 줄 알린다.
/// [only]와 함께 주지 않는다.
///
/// [onSubscribe]·[onWatchAd]는 시트의 context 를 받는다(시트를 닫을지는
/// 호출부가 정한다). [onSubscribe]가 null 이면 구독 안내를 뺀다.
Future<PhotoRecordChoice?> showPhotoRecordSheet(
  BuildContext context, {
  required NutritionScanQuotaStatus quota,
  required void Function(BuildContext sheetContext) onWatchAd,
  void Function(BuildContext sheetContext)? onSubscribe,
  PhotoRecordKind? only,
  ImageSource? source,
}) {
  assert(only == null || source == null, 'only와 source는 함께 주지 않는다');
  return showModalBottomSheet<PhotoRecordChoice>(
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
        child: _PhotoRecordSheet(
          quota: quota,
          only: only,
          source: source,
          onWatchAd: () => onWatchAd(ctx),
          onSubscribe: onSubscribe == null ? null : () => onSubscribe(ctx),
        ),
      ),
    ),
  );
}

class _PhotoRecordSheet extends StatefulWidget {
  const _PhotoRecordSheet({
    required this.quota,
    required this.only,
    required this.source,
    required this.onWatchAd,
    required this.onSubscribe,
  });

  final NutritionScanQuotaStatus quota;
  final PhotoRecordKind? only;
  final ImageSource? source;
  final VoidCallback onWatchAd;
  final VoidCallback? onSubscribe;

  @override
  State<_PhotoRecordSheet> createState() => _PhotoRecordSheetState();
}

class _PhotoRecordSheetState extends State<_PhotoRecordSheet> {
  /// 출처가 정해진 시트([showPhotoRecordSheet]의 source)에서 종류 위에 두는 한 줄.
  static const _kindPrompt = '어떤 사진을 고를지 골라주세요.';

  /// 고른 종류. null 이면 첫 단계(무엇을 찍는지).
  late PhotoRecordKind? _kind = widget.only;

  void _pick(ImageSource source) {
    Navigator.pop<PhotoRecordChoice>(context, (kind: _kind!, source: source));
  }

  /// 첫 단계에서 종류를 고른다. 출처가 정해져 있으면 둘째 단계 없이 닫는다.
  void _pickKind(PhotoRecordKind kind) {
    final source = widget.source;
    if (source == null) {
      setState(() => _kind = kind);
    } else {
      Navigator.pop<PhotoRecordChoice>(context, (kind: kind, source: source));
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    final isLabel = kind == PhotoRecordKind.nutritionLabel;
    final fixed = widget.only != null;
    final source = widget.source;
    final title = switch (kind) {
      null when source == ImageSource.gallery => '앨범에서 선택',
      null when source == ImageSource.camera => '사진 촬영',
      null => '사진으로 기록하기',
      _ when fixed => '사진으로 기록하기',
      PhotoRecordKind.nutritionLabel => '영양성분표',
      PhotoRecordKind.foodPhoto => '음식 사진',
    };
    // 고를 것이 없으면(횟수 소진) 고르라는 말도 두지 않는다.
    final prompt = source != null && !widget.quota.isExhausted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSheetHeader(
          title: title,
          onBack: (kind == null || fixed)
              ? null
              : () => setState(() => _kind = null),
        ),
        if (prompt) ...[
          Text(
            keepAll(_kindPrompt),
            semanticsLabel: _kindPrompt,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textSecondary,
              height: AppLineHeight.normal,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ] else
          const SizedBox(height: AppSpacing.xs),
        if (widget.quota.isExhausted)
          ScanQuotaExhaustedNotice(
            onWatchAd: widget.onWatchAd,
            onSubscribe: widget.onSubscribe,
          )
        else ...[
          ScanQuotaRow(quota: widget.quota),
          const SizedBox(height: AppSpacing.sm),
          if (kind == null) ...[
            SheetOption(
              icon: LucideIcons.scanText,
              title: '영양성분표',
              subtitle: '제품 뒷면의 표를 읽어요',
              onTap: () => _pickKind(PhotoRecordKind.nutritionLabel),
            ),
            const SizedBox(height: AppSpacing.xs),
            SheetOption(
              icon: LucideIcons.utensils,
              title: '음식 사진',
              subtitle: '음식을 보고 영양을 추정해요',
              onTap: () => _pickKind(PhotoRecordKind.foodPhoto),
            ),
          ] else ...[
            ScanSourceOption(
              icon: LucideIcons.camera,
              label: '사진 촬영',
              // 안내 줄을 따로 두지 않고 여기서 찍는 요령을 알린다. 그래야 두 단계의
              // 시트 높이가 같아 넘어갈 때 시트가 출렁이지 않는다.
              description: isLabel ? '표가 다 보이게 찍어주세요' : '음식이 잘 보이게 위에서 찍어주세요',
              onTap: () => _pick(ImageSource.camera),
            ),
            const SizedBox(height: AppSpacing.xs),
            ScanSourceOption(
              icon: LucideIcons.images,
              label: '앨범에서 선택',
              description: '찍어둔 사진에서 골라요',
              onTap: () => _pick(ImageSource.gallery),
            ),
          ],
        ],
      ],
    );
  }
}

/// [ScanNotice]의 종류. 아이콘과 글자색만 바뀌고 면은 같다.
enum ScanNoticeTone { info, warning, error }

/// 사진 인식 화면(영양성분표 스캔·음식 사진 분석)의 안내 한 덩이.
///
/// 카드 없이 화면 바탕 위에 종류별 아이콘과 글자만 둔다(Figma 21절, 2026-12-15
/// 사용자 결정: 흰 카드에 넣으면 입력칸·음식 카드와 같은 무게로 보인다). 색은
/// 아이콘·제목에만 쓴다.
///
/// [text]의 첫 문장은 제목(굵게, 종류 색), 나머지는 그 아래 설명(안내라 `semibold`,
/// `textSecondary`)으로 나눠 그린다. 한 문단으로 이어 쓰면 무엇이 일어났는지와
/// 어떻게 하면 되는지가 줄 가운데에서 이어져 읽히지 않기 때문이다. 문구에
/// `\n`을 넣지 않고 문장 끝("요. ")에서 나누므로 폭이 바뀌어도 같다.
class ScanNotice extends StatelessWidget {
  const ScanNotice({
    super.key,
    required this.text,
    this.tone = ScanNoticeTone.info,
    this.icon,
  });

  final String text;
  final ScanNoticeTone tone;

  /// 비우면 종류별 기본 아이콘(정보 · 세모 느낌표 · 원 느낌표).
  final IconData? icon;

  /// 첫 문장(마침표·물음표·느낌표 다음 띄어쓰기까지)과 나머지로 나눈다.
  /// 한 문장뿐이면 설명은 null.
  static (String, String?) split(String text) {
    final end = RegExp(r'[.?!]\s+').firstMatch(text);
    if (end == null) return (text, null);
    final body = text.substring(end.end).trim();
    return (text.substring(0, end.start + 1), body.isEmpty ? null : body);
  }

  @override
  Widget build(BuildContext context) {
    final (color, defaultIcon) = switch (tone) {
      ScanNoticeTone.info => (AppColors.brandPrimary, LucideIcons.info),
      ScanNoticeTone.warning => (AppColors.textWarning, LucideIcons.triangleAlert),
      ScanNoticeTone.error => (AppColors.textDanger, LucideIcons.circleAlert),
    };
    final (title, body) = split(text);
    return Semantics(
      // 화면 낭독기에는 나누기 전 원문을 한 번에 읽힌다.
      container: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            // 14 글자 첫 줄 가운데에 아이콘을 맞춘다.
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              icon ?? defaultIcon,
              size: AppSizes.iconSm,
              color: color,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  keepAll(title),
                  style: AppTextStyles.small.copyWith(
                    color: color,
                    fontWeight: AppFontWeight.bold,
                    height: AppLineHeight.normal,
                  ),
                ),
                if (body != null)
                  Text(
                    keepAll(body),
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textSecondary,
                      height: AppLineHeight.normal,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 안내 글자의 왼쪽 끝(아이콘 + 틈). [ScanNoticeAction]이 글자 줄에 맞춘다.
  static const double textIndent = AppSizes.iconSm + AppSpacing.xs;
}

/// [ScanNotice] 바로 아래의 글자 버튼 줄. 안내 글자와 같은 왼쪽 줄에서 시작하고,
/// 넘치면 다음 줄로 내린다. 버튼은 [ScanNoticeAction]이나 오류 신고 버튼.
class ScanNoticeActions extends StatelessWidget {
  const ScanNoticeActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: ScanNotice.textIndent),
      child: Wrap(spacing: AppSpacing.md, children: children),
    );
  }
}

/// [ScanNoticeActions]에 넣는 글자 버튼("직접 입력하기 ›", "다시 시도 ›").
class ScanNoticeAction extends StatelessWidget {
  const ScanNoticeAction({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.brandPrimary,
        minimumSize: const Size(AppSizes.minTouch, AppSizes.minTouchCompact),
        padding: EdgeInsets.zero,
        textStyle: AppTextStyles.small.copyWith(
          fontWeight: AppFontWeight.bold,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: AppSpacing.xxs / 2),
          const Icon(LucideIcons.chevronRight, size: AppSizes.iconXs),
        ],
      ),
    );
  }
}

/// 탄단지 색 점(범례·입력칸 레이블 앞). 색을 짚는 그래픽이라 글자보다 작다.
class ScanMacroDot extends StatelessWidget {
  const ScanMacroDot({super.key, required this.color});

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

/// 사진 인식 화면(영양성분표 분석·음식 분석)의 분석 중 표시. 사진 아래 가운데에
/// 카메라 든 불꽃이 → 단계 문구 → "보통 5초 정도 걸려요"를 둔다(2026-12-16 사용자
/// 결정 A+D, Figma 24절 342:840). 스피너·진행 막대·사진 덮개는 쓰지 않는다.
///
/// - 불꽃이는 몸통 바닥 가운데를 축으로 ±[AppMotion.scanSwayDegrees]만큼
///   [AppMotion.scanSway]에 한 번 왕복하며 흔들린다. 분석이 끝나 이 위젯이 빠질
///   때까지 이어진다. 동작 줄이기가 켜져 있으면 흔들지 않는다.
/// - 문구는 [step]마다 [lines]의 다음 줄로 넘어가고 마지막 줄에서 멈춘다(처음으로
///   돌아가지 않는다). 동작 줄이기에서도 문구는 바뀌고, 사라지고 나타나는 움직임만
///   없다. 바뀐 문구는 읽기 도구가 읽는다(live region).
class ScanAnalyzingFlame extends StatefulWidget {
  const ScanAnalyzingFlame({
    super.key,
    required this.lines,
    required this.step,
  });

  /// 음식 분석의 단계 문구.
  static const List<String> foodLines = [
    '불꽃이가 사진을 들여다보는 중…',
    '어떤 음식인지 알아보는 중…',
    '양을 재보고 있어요',
    '칼로리를 계산하고 있어요',
  ];

  /// 영양성분표 분석의 단계 문구.
  static const List<String> labelLines = [
    '불꽃이가 사진을 들여다보는 중…',
    '하나씩 옮겨 적는 중…',
    '칼로리를 계산하고 있어요',
  ];

  /// 단계 문구 아래 보조 줄.
  static const String hint = '보통 5초 정도 걸려요';

  /// 흔들리는 불꽃이(회전을 거는 [Transform]). 테스트에서 각도를 읽는다.
  @visibleForTesting
  static const Key swayKey = ValueKey('scanAnalyzingFlameSway');

  /// 차례로 보일 단계 문구(한 줄 이상).
  final List<String> lines;

  /// 다음 줄로 넘어가는 간격(`AppMotion.scanCopyStep*`).
  final Duration step;

  @override
  State<ScanAnalyzingFlame> createState() => _ScanAnalyzingFlameState();
}

class _ScanAnalyzingFlameState extends State<ScanAnalyzingFlame>
    with TickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(
    vsync: this,
    duration: AppMotion.scanSway,
  );

  /// 첫 줄부터 마지막 줄이 나올 때까지의 시간표. 다 닿으면 멈춘다.
  ///
  /// 움직임이 아니라 시간을 재는 것이라 동작 줄이기에서도 같은 빠르기로 돈다.
  /// 기본(`normal`)이면 동작 줄이기에서 시간이 0.05배로 줄어 문구가 곧바로
  /// 마지막 줄로 넘어간다.
  late final AnimationController _copy = AnimationController(
    vsync: this,
    duration: widget.step * (widget.lines.length - 1),
    animationBehavior: AnimationBehavior.preserve,
  )..addListener(_onCopyTick);

  int _index = 0;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    if (widget.lines.length > 1) _copy.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _sway
        ..stop()
        ..value = 0;
    } else if (!_sway.isAnimating) {
      _sway.repeat();
    }
  }

  void _onCopyTick() {
    final last = widget.lines.length - 1;
    // 진행값은 초 단위 나눗셈이라 경계(예: 1.8 / 3.6)에서 0.4999…가 될 수 있다.
    // 그만큼 늦지 않게 아주 작은 값을 더한다.
    final index = math.min((_copy.value * last + 1e-9).floor(), last);
    if (index != _index) setState(() => _index = index);
  }

  @override
  void dispose() {
    _sway.dispose();
    _copy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.lines[_index];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _sway,
          builder: (context, child) => Transform.rotate(
            key: ScanAnalyzingFlame.swayKey,
            angle:
                math.sin(_sway.value * 2 * math.pi) *
                AppMotion.scanSwayDegrees *
                math.pi /
                180,
            alignment: FlameMascot.bodyBottomAlignment,
            child: child,
          ),
          child: const FlameMascot(
            state: FlameState.growing,
            prop: FlameMascotProp.camera,
            height: AppSizes.scanAnalyzingMascotHeight,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // 바뀌는 동안 두 줄이 겹쳐 그려지므로 읽기 도구에는 지금 줄 하나만 넘긴다.
        Semantics(
          liveRegion: true,
          label: line,
          child: ExcludeSemantics(
            child: AnimatedSwitcher(
              duration: _reduceMotion ? Duration.zero : AppMotion.scanCopyFade,
              child: Text(
                keepAll(line),
                key: ValueKey(_index),
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          keepAll(ScanAnalyzingFlame.hint),
          semanticsLabel: ScanAnalyzingFlame.hint,
          textAlign: TextAlign.center,
          style: AppTextStyles.small.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

/// 사진 인식 화면(영양성분표 분석·음식 분석)에서 고른 사진. 폭에 맞춘 1:1 정사각형으로
/// 보여주고, 누르면 전체 화면에서 크게(두 손가락으로 확대) 본다.
///
/// 사진이 불투명해 [InkWell]의 물결이 사진 밑에 가려지므로, 사진 위에 투명한 면을
/// 한 겹 올려 거기에 그린다.
class ScanPhotoPreview extends StatelessWidget {
  const ScanPhotoPreview({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    final shape = RoundedRectangleBorder(borderRadius: radius);
    return Semantics(
      button: true,
      label: '사진 크게 보기',
      child: ClipRRect(
        borderRadius: radius,
        child: AspectRatio(
          aspectRatio: 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.file(File(path), fit: BoxFit.cover),
              // 누르면 크게 본다는 표시. 사진 전체가 누름 영역이라 표시만 한다.
              const Positioned(
                right: AppSpacing.sm,
                bottom: AppSpacing.sm,
                child: _ExpandBadge(),
              ),
              Material(
                type: MaterialType.transparency,
                shape: shape,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _open(context),
                  customBorder: shape,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _ScanPhotoViewer(path: path),
      ),
    );
  }
}

/// 사진 오른쪽 아래의 흰 원 + 크게 보기 아이콘.
class _ExpandBadge extends StatelessWidget {
  const _ExpandBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.photoExpandBadge,
      height: AppSizes.photoExpandBadge,
      decoration: const BoxDecoration(
        color: AppColors.bgSurface,
        shape: BoxShape.circle,
      ),
      child: const Icon(
        LucideIcons.maximize2,
        size: AppSizes.iconXs,
        color: AppColors.textStrong,
      ),
    );
  }
}

/// [ScanPhotoPreview]를 누르면 여는 전체 화면 사진 보기. 검정 바탕에 사진을
/// 가득 맞추고, 두 손가락으로 5배까지 키운다. 사진이나 왼쪽 위 X를 누르면 닫힌다.
class _ScanPhotoViewer extends StatelessWidget {
  const _ScanPhotoViewer({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.photoViewerBackdrop,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(child: Image.file(File(path))),
                ),
              ),
            ),
            Positioned(
              top: AppSpacing.xxs,
              left: AppSpacing.xxs,
              child: IconButton(
                icon: const Icon(LucideIcons.x),
                iconSize: AppSizes.iconLg,
                color: AppColors.textOnDark,
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 사진 인식이 안 됐을 때(영양성분표를 못 읽음 · 음식을 못 찾음 · 분석 실패)
/// 화면 아래에 붙이는 "다시 촬영"(주요) · "앨범에서 선택"(보조) 두 줄.
/// 다 읽은 화면에는 두지 않는다(다시 찍으려면 뒤로 간다, Figma 21절 다듬은 안).
///
/// `Scaffold.bottomNavigationBar`에 넣는다. [onCamera]·[onGallery]가 null 이면
/// 그 버튼을 끈다(횟수 소진).
class ScanRetakeBar extends StatelessWidget {
  const ScanRetakeBar({
    super.key,
    required this.onCamera,
    required this.onGallery,
  });

  final VoidCallback? onCamera;
  final VoidCallback? onGallery;

  @override
  Widget build(BuildContext context) {
    // ResponsiveContent 로 감싸지 않는다: 하단 자리는 화면 높이를 다 받으므로
    // 그 최소 높이 맞춤 때문에 버튼 줄이 화면을 덮는다.
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.sm,
          AppSpacing.screenHorizontal,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: AppSizes.primaryButtonHeight,
              child: FilledButton.icon(
                onPressed: onCamera,
                style: AppButtonStyles.primaryCta,
                icon: const Icon(LucideIcons.camera, size: AppSizes.iconSm),
                label: const Text('다시 촬영'),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              height: AppSizes.primaryButtonHeight,
              child: TextButton.icon(
                onPressed: onGallery,
                style: AppButtonStyles.secondaryCta,
                icon: const Icon(LucideIcons.images, size: AppSizes.iconSm),
                label: const Text('앨범에서 선택'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
