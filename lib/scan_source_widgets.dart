/// 영양성분표 스캔과 음식 사진 분석이 함께 쓰는 "사진 촬영 / 앨범에서 선택"
/// 선택지와 하루 무료 횟수 관련 위젯.
library;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'nutrition_scan_quota.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// "오늘 남은 횟수" + 남색 칩("3 / 10회"). 구독 중이면 무제한 칩 하나만 둔다.
class ScanQuotaRow extends StatelessWidget {
  const ScanQuotaRow({super.key, required this.quota});

  final NutritionScanQuotaStatus quota;

  @override
  Widget build(BuildContext context) {
    if (quota.isSubscribed) {
      return Align(
        alignment: Alignment.centerLeft,
        child: _QuotaChip(text: scanQuotaLabel(quota)),
      );
    }
    final count = '${quota.remaining} / $kFreeDailyScanLimit회';
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Text(
              '오늘 남은 횟수',
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          _QuotaChip(
            text: count,
            semanticsLabel: '$kFreeDailyScanLimit회 중 ${quota.remaining}회',
          ),
        ],
      ),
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
            style: AppButtonStyles.primaryCtaNight,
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

/// 검색 화면 "사진으로 기록"에서 무엇을 찍는지.
enum PhotoRecordKind { nutritionLabel, foodPhoto }

/// [showPhotoRecordSheet]에서 고른 것: 무엇을([kind]) 어디서([source]).
typedef PhotoRecordChoice = ({PhotoRecordKind kind, ImageSource source});

/// 검색 화면 "사진으로 기록"이 여는 시트(Figma 19절 N·O). 먼저 영양성분표인지
/// 음식 사진인지 고르고, 이어서 촬영·앨범을 고른다. 닫거나 횟수를 다 썼으면 null.
///
/// [onSubscribe]·[onWatchAd]는 시트의 context 를 받는다(시트를 닫을지는
/// 호출부가 정한다). [onSubscribe]가 null 이면 구독 안내를 뺀다.
Future<PhotoRecordChoice?> showPhotoRecordSheet(
  BuildContext context, {
  required NutritionScanQuotaStatus quota,
  required void Function(BuildContext sheetContext) onWatchAd,
  void Function(BuildContext sheetContext)? onSubscribe,
}) {
  return showModalBottomSheet<PhotoRecordChoice>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: _PhotoRecordSheet(
          quota: quota,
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
    required this.onWatchAd,
    required this.onSubscribe,
  });

  final NutritionScanQuotaStatus quota;
  final VoidCallback onWatchAd;
  final VoidCallback? onSubscribe;

  @override
  State<_PhotoRecordSheet> createState() => _PhotoRecordSheetState();
}

class _PhotoRecordSheetState extends State<_PhotoRecordSheet> {
  /// 고른 종류. null 이면 첫 단계(무엇을 찍는지).
  PhotoRecordKind? _kind;

  void _pick(ImageSource source) {
    Navigator.pop<PhotoRecordChoice>(context, (kind: _kind!, source: source));
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    final isLabel = kind == PhotoRecordKind.nutritionLabel;
    final title = switch (kind) {
      null => '사진으로 기록하기',
      PhotoRecordKind.nutritionLabel => '영양성분표',
      PhotoRecordKind.foodPhoto => '음식 사진',
    };
    final guide = switch (kind) {
      null => '무엇을 찍을지 골라주세요.',
      PhotoRecordKind.nutritionLabel => '제품 뒷면의 영양성분표가 다 보이게 찍어주세요.',
      PhotoRecordKind.foodPhoto => '음식이 잘 보이게 위에서 찍으면 더 정확해요.',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSheetHeader(
          title: title,
          onBack: kind == null ? null : () => setState(() => _kind = null),
        ),
        const SizedBox(height: AppSpacing.md),
        if (widget.quota.isExhausted)
          ScanQuotaExhaustedNotice(
            onWatchAd: widget.onWatchAd,
            onSubscribe: widget.onSubscribe,
          )
        else ...[
          Text(
            keepAll(guide),
            semanticsLabel: guide,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textSecondary,
              height: AppLineHeight.normal,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ScanQuotaRow(quota: widget.quota),
          const SizedBox(height: AppSpacing.sm),
          if (kind == null) ...[
            SheetOption(
              icon: LucideIcons.scanText,
              title: '영양성분표',
              subtitle: '제품 뒷면의 표를 읽어요',
              onTap: () =>
                  setState(() => _kind = PhotoRecordKind.nutritionLabel),
            ),
            const SizedBox(height: AppSpacing.xs),
            SheetOption(
              icon: LucideIcons.utensils,
              title: '음식 사진',
              subtitle: '음식을 보고 영양을 추정해요',
              onTap: () => setState(() => _kind = PhotoRecordKind.foodPhoto),
            ),
          ] else ...[
            ScanSourceOption(
              icon: LucideIcons.camera,
              label: '사진 촬영',
              description: isLabel ? '지금 성분표를 찍어요' : '지금 음식을 찍어요',
              onTap: () => _pick(ImageSource.camera),
            ),
            const SizedBox(height: AppSpacing.xs),
            ScanSourceOption(
              icon: LucideIcons.images,
              label: '앨범에서 선택',
              description: '찍어 둔 사진에서 골라요',
              onTap: () => _pick(ImageSource.gallery),
            ),
          ],
        ],
      ],
    );
  }
}
