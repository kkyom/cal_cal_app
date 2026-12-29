import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'keep_all.dart';

/// 누르면 고르기 창(날짜 등)을 여는 칸. [AppTextField]와 같은 레이블·56 칸·
/// 보조 줄 자리라 입력칸 사이에 두어도 어긋나지 않는다. 다만 [helperText]는
/// 결과가 아니라 안내라 semibold 다. 글자를 직접 입력하지 않으므로 키보드가
/// 뜨지 않는다.
///
/// ```dart
/// AppPickerField(label: '목표일', value: '2028.08.05', icon: Icons.event,
///   onTap: _pickDate, helperText: '바꾸면 칼로리가 다시 계산돼요');
/// ```
class AppPickerField extends StatelessWidget {
  const AppPickerField({
    super.key,
    required this.label,
    required this.onTap,
    this.value,
    this.placeholder,
    this.icon = Icons.event_outlined,
    this.labelTrailing,
    this.helperText,
  });

  final String label;

  /// 고른 값. null 이면 [placeholder]를 흐리게 보여준다.
  final String? value;
  final String? placeholder;
  final IconData icon;
  final VoidCallback onTap;

  /// 레이블 줄 오른쪽 보조 문구(예: "바뀜").
  final String? labelTrailing;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final trailing = labelTrailing;
    final helper = helperText;
    final radius = BorderRadius.circular(AppRadius.md);
    return Semantics(
      button: true,
      label: label,
      // 칸 전체를 한 덩어리로 읽으므로 레이블 옆 보조 문구도 값에 붙인다.
      value: [value ?? placeholder, trailing].whereType<String>().join(', '),
      hint: helper,
      onTap: onTap,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.small.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.xs),
                Text(
                  trailing,
                  maxLines: 1,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.brandPrimary,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Material(
            color: AppColors.bgSurface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: const BorderSide(color: AppColors.borderDefault),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSizes.inputHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          value ?? placeholder ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.title.copyWith(
                            color: value == null
                                ? AppColors.textMuted
                                : AppColors.textStrong,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Icon(
                        icon,
                        size: AppSizes.iconMd,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (helper != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              keepAll(helper),
              semanticsLabel: helper,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textTertiary,
                height: AppLineHeight.normal,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
