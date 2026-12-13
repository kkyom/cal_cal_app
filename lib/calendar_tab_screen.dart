import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_date_picker.dart';
import 'firestore_service.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';

/// 저장할 때 남긴 목표 kcal 스냅샷으로 본 그날의 달성 여부 점 색. 기록이 없으면 null.
Color? achievementDotColor(DateTime day) {
  switch (FirestoreService.achievementForDate(day)) {
    case GoalAchievement.good:
      return AppColors.achievementGood;
    case GoalAchievement.warn:
      return AppColors.achievementWarn;
    case GoalAchievement.bad:
      return AppColors.achievementBad;
    case GoalAchievement.none:
      return null;
  }
}

const List<CalendarDotLegendItem> achievementDotLegend = [
  CalendarDotLegendItem(color: AppColors.achievementGood, label: '목표 달성'),
  CalendarDotLegendItem(color: AppColors.achievementWarn, label: '목표 근접'),
  CalendarDotLegendItem(color: AppColors.achievementBad, label: '목표 벗어남'),
];

/// 하단 메뉴바의 캘린더 탭. 월 달력에 날짜별 달성 여부를 점으로 보여주고,
/// 날짜를 누르면 그 날짜로 홈 탭에 간다([onDaySelected]).
class CalendarTabScreen extends StatelessWidget {
  const CalendarTabScreen({
    super.key,
    required this.selectedDate,
    required this.onDaySelected,
    this.dayDotColorBuilder,
  });

  /// 홈과 함께 보는 날짜. 달력에 동그라미로 표시하고, 바뀌면 그 달을 보여준다.
  final ValueListenable<DateTime> selectedDate;
  final ValueChanged<DateTime> onDaySelected;
  final Color? Function(DateTime day)? dayDotColorBuilder;

  @override
  Widget build(BuildContext context) {
    // 날짜 범위는 홈의 날짜 선택 대화창과 같다.
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('캘린더'),
      ),
      body: ResponsiveContent(
        maxWidth: 460,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.xxs,
            AppSpacing.screenHorizontal,
            AppSpacing.lg,
          ),
          children: [
            Text(
              '달성 여부를 한눈에 확인할 수 있어요',
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
              child: ValueListenableBuilder<DateTime>(
                valueListenable: selectedDate,
                builder: (context, selected, _) => AppMonthCalendar(
                  selected: selected,
                  firstDate: DateTime(now.year - 10),
                  lastDate: DateTime(now.year + 1, 12, 31),
                  onSelect: onDaySelected,
                  dayDotColorBuilder: dayDotColorBuilder,
                  dotLegend:
                      dayDotColorBuilder == null ? null : achievementDotLegend,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
