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

/// 검색 화면 "성분표 촬영"이 여는 시트(Figma 19절 G·H). 고른 사진 출처를
/// 돌려주고, 닫거나 횟수를 다 썼으면 null.
///
/// [onSubscribe]·[onWatchAd]는 시트의 context 를 받는다(시트를 닫을지는
/// 호출부가 정한다). [onSubscribe]가 null 이면 구독 안내를 뺀다.
Future<ImageSource?> showNutritionLabelSourceSheet(
  BuildContext context, {
  required NutritionScanQuotaStatus quota,
  required void Function(BuildContext sheetContext) onWatchAd,
  void Function(BuildContext sheetContext)? onSubscribe,
}) {
  return showModalBottomSheet<ImageSource>(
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppSheetHeader(title: '영양성분표로 기록하기'),
            const SizedBox(height: AppSpacing.md),
            if (quota.isExhausted)
              ScanQuotaExhaustedNotice(
                onWatchAd: () => onWatchAd(ctx),
                onSubscribe:
                    onSubscribe == null ? null : () => onSubscribe(ctx),
              )
            else ...[
              Text(
                keepAll(_labelSheetGuide),
                semanticsLabel: _labelSheetGuide,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                  height: AppLineHeight.normal,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ScanQuotaRow(quota: quota),
              const SizedBox(height: AppSpacing.sm),
              ScanSourceOption(
                icon: LucideIcons.camera,
                label: '사진 촬영',
                description: '지금 성분표를 찍어요',
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              const SizedBox(height: AppSpacing.xs),
              ScanSourceOption(
                icon: LucideIcons.images,
                label: '앨범에서 선택',
                description: '찍어 둔 사진에서 골라요',
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

const String _labelSheetGuide =
    '제품 뒷면의 영양성분표를 찍으면 영양 정보를 읽어 와요.\n음식 사진은 읽지 못해요.';
