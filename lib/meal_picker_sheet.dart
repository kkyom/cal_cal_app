import 'package:flutter/material.dart';

import 'models.dart';
import 'theme/theme.dart';

/// 어느 식사에 기록할지 고르는 시트. 기록 버튼 메뉴의 "검색"과 마이 식단
/// 탭의 기록이 쓴다. 기록은 [date]의 [meals]에 들어간다. 고른 식사의 id, 닫으면 null.
Future<String?> showMealPickerSheet(
  BuildContext context, {
  required DateTime date,
  required List<MealEntry> meals,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _MealPickerSheet(date: date, meals: meals),
  );
}

/// 오늘이 아니면 기록이 들어갈 날짜를 알려 주는 문구. 오늘이면 null.
String? recordDateNotice(DateTime date, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (date.year == today.year &&
      date.month == today.month &&
      date.day == today.day) {
    return null;
  }
  const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
  return '${date.month}월 ${date.day}일(${weekdays[date.weekday - 1]})에 기록돼요';
}

class _MealPickerSheet extends StatelessWidget {
  const _MealPickerSheet({required this.date, required this.meals});

  final DateTime date;
  final List<MealEntry> meals;

  @override
  Widget build(BuildContext context) {
    final notice = recordDateNotice(date);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        // 추가한 식사가 많아도 시트가 화면을 넘지 않고 목록만 스크롤된다.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xs,
            AppSpacing.xl,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderChip,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '어느 식사에 기록할까요?',
                      style: AppTextStyles.headline.copyWith(
                        color: AppColors.textStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: AppSizes.iconNav),
                    color: AppColors.textSecondary,
                    tooltip: '닫기',
                  ),
                ],
              ),
              if (notice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                  child: Text(
                    notice,
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.brandPrimary,
                      fontWeight: AppFontWeight.semibold,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.xs),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: _mealOptions(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _mealOptions(BuildContext context) {
    return [
      for (var i = 0; i < meals.length; i++) ...[
        if (i > 0) const SizedBox(height: AppSpacing.xs),
        _SheetOption(
          icon: Icons.restaurant,
          title: meals[i].name,
          // 홈 식사 목록과 같은 표기: 음식이 없는 식사는 "- kcal".
          subtitle: meals[i].kcal > 0
              ? '${meals[i].kcal.toStringAsFixed(0)} kcal'
              : '- kcal',
          onTap: () => Navigator.pop(context, meals[i].id),
        ),
      ],
    ];
  }
}

/// 시트의 선택지 한 줄: 아이콘 타일 + 제목·설명 + 꺾쇠. Figma Sheet Option v2.
class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: AppColors.bgFieldTint,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.sheetOptionMinHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  AppSpacing.sm,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Container(
                      width: AppSizes.minTouch,
                      height: AppSizes.minTouch,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.brandPrimaryTint,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        icon,
                        size: AppSizes.iconNav,
                        color: AppColors.brandPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(
                              color: AppColors.textStrong,
                              fontWeight: AppFontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: AppTextStyles.small.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: AppSizes.iconMd,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
