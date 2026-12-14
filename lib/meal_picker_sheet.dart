import 'package:flutter/material.dart';

import 'models.dart';
import 'nutrition_scan_quota.dart';
import 'theme/theme.dart';

/// 기록 방법 시트에서 고른 것.
sealed class RecordMethodChoice {
  const RecordMethodChoice();
}

/// "사진으로 기록".
final class RecordWithPhoto extends RecordMethodChoice {
  const RecordWithPhoto();
}

/// "검색해서 기록" → 시트 안에서 고른 식사([mealId])의 검색 화면으로 간다.
final class RecordWithSearch extends RecordMethodChoice {
  const RecordWithSearch(this.mealId);

  final String mealId;
}

/// 하단 메뉴바 가운데 "기록" 칸이 여는 시트. 기록은 [date]의 [meals]에 들어간다.
/// [quota]가 오면 사진 줄 아래에 남은 무료 인식 횟수를 보여준다(실패하면 숨긴다).
Future<RecordMethodChoice?> showRecordMethodSheet(
  BuildContext context, {
  required DateTime date,
  required List<MealEntry> meals,
  Future<NutritionScanQuotaStatus>? quota,
}) {
  // 시트가 그려지기 전에 조회가 실패해도 처리되지 않은 오류로 남지 않게 한다.
  // 실패하면 남은 횟수 줄만 숨긴다.
  quota?.ignore();
  return _showSheet<RecordMethodChoice>(
    context,
    _RecordSheet(date: date, meals: meals, quota: quota, startWithMeals: false),
  );
}

/// 어느 식사에 기록할지 고르는 시트(마이 식단 탭). 고른 식사의 id, 닫으면 null.
Future<String?> showMealPickerSheet(
  BuildContext context, {
  required DateTime date,
  required List<MealEntry> meals,
}) async {
  final choice = await _showSheet<RecordMethodChoice>(
    context,
    _RecordSheet(date: date, meals: meals, startWithMeals: true),
  );
  return choice is RecordWithSearch ? choice.mealId : null;
}

Future<T?> _showSheet<T>(BuildContext context, Widget sheet) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => sheet,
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

class _RecordSheet extends StatefulWidget {
  const _RecordSheet({
    required this.date,
    required this.meals,
    required this.startWithMeals,
    this.quota,
  });

  final DateTime date;
  final List<MealEntry> meals;
  final Future<NutritionScanQuotaStatus>? quota;

  /// true면 식사 고르기부터(마이 식단). 이때는 뒤로 갈 방법 선택이 없다.
  final bool startWithMeals;

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  late bool _pickingMeal = widget.startWithMeals;

  @override
  Widget build(BuildContext context) {
    final notice = recordDateNotice(widget.date);
    final canGoBack = _pickingMeal && !widget.startWithMeals;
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
                  if (canGoBack)
                    IconButton(
                      onPressed: () => setState(() => _pickingMeal = false),
                      icon: const Icon(Icons.arrow_back, size: AppSizes.iconNav),
                      color: AppColors.textSecondary,
                      tooltip: '뒤로',
                    ),
                  Expanded(
                    child: Text(
                      _pickingMeal ? '어느 식사에 기록할까요?' : '어떻게 기록할까요?',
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
                  children: _pickingMeal ? _mealOptions() : _methodOptions(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _methodOptions() {
    final quota = widget.quota;
    return [
      _SheetOption(
        icon: Icons.photo_camera_outlined,
        title: '사진으로 기록',
        subtitle: 'AI가 칼로리 계산',
        onTap: () => Navigator.pop(context, const RecordWithPhoto()),
      ),
      const SizedBox(height: AppSpacing.xs),
      _SheetOption(
        icon: Icons.search,
        title: '검색해서 기록',
        subtitle: '음식 이름으로 찾기',
        onTap: () => setState(() => _pickingMeal = true),
      ),
      if (quota != null)
        FutureBuilder<NutritionScanQuotaStatus>(
          future: quota,
          builder: (context, snapshot) {
            final status = snapshot.data;
            if (status == null) return const SizedBox.shrink();
            // 문구는 사진 촬영 방법 시트의 남은 횟수 칩(ScanQuotaChip)과 같다.
            final text = status.isSubscribed
                ? 'AI 인식 무제한 이용 중'
                : '오늘 남은 무료 인식 ${status.remaining}/$kFreeDailyScanLimit회';
            return Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                text,
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            );
          },
        ),
    ];
  }

  List<Widget> _mealOptions() {
    return [
      for (var i = 0; i < widget.meals.length; i++) ...[
        if (i > 0) const SizedBox(height: AppSpacing.xs),
        _SheetOption(
          icon: Icons.restaurant,
          title: widget.meals[i].name,
          // 홈 식사 목록과 같은 표기: 음식이 없는 식사는 "- kcal".
          subtitle: widget.meals[i].kcal > 0
              ? '${widget.meals[i].kcal.toStringAsFixed(0)} kcal'
              : '- kcal',
          onTap: () =>
              Navigator.pop(context, RecordWithSearch(widget.meals[i].id)),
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
