import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 요일을 보이는 순서. 저장 값은 `DateTime.weekday`(1=월 … 7=일)이고, 앱의
/// 한 주는 일요일에 시작하므로 일·월·화·수·목·금·토로 늘어놓는다. 요일
/// 고르기와 알림 일정 글이 같이 쓴다.
const List<int> weekdaysSundayFirst = [7, 1, 2, 3, 4, 5, 6];

/// 저장 값(1=월 … 7=일)의 한 글자 이름.
String weekdayShortLabel(int weekday) =>
    const ['월', '화', '수', '목', '금', '토', '일'][weekday - 1];

/// 저장 값을 보이는 순서(일요일 시작)로 줄 세운다.
List<int> sortWeekdaysSundayFirst(Iterable<int> weekdays) => [...weekdays]
  ..sort(
    (a, b) => weekdaysSundayFirst
        .indexOf(a)
        .compareTo(weekdaysSundayFirst.indexOf(b)),
  );

/// 요일 7칸 고르기(일~토). 칸은 폭을 똑같이 나누고 탭 영역 높이는
/// [AppSizes.minTouchCompact](44)다. 칸 가운데 원(지름 [AppSizes.weekdayDisc],
/// 칸이 좁으면 칸 폭까지)이 고른 칸은 [AppColors.brandPrimary] 면 + 흰 굵은
/// 글자, 안 고른 칸은 [AppColors.bgNeutralButton] 면 + [AppColors.textSecondary]
/// 글자다. 읽기 도구에는 "일요일"과 선택 여부를 알린다.
///
/// [selected]와 [onChanged]는 저장 값(1=월 … 7=일)을 쓴다.
class WeekdayPicker extends StatelessWidget {
  const WeekdayPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  void _toggle(int weekday) {
    final next = {...selected};
    if (!next.remove(weekday)) next.add(weekday);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final weekday in weekdaysSundayFirst)
          Expanded(
            child: _WeekdayCell(
              label: weekdayShortLabel(weekday),
              selected: selected.contains(weekday),
              onTap: () => _toggle(weekday),
            ),
          ),
      ],
    );
  }
}

class _WeekdayCell extends StatelessWidget {
  const _WeekdayCell({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label요일',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        customBorder: const CircleBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.minTouchCompact,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final disc = math.min(AppSizes.weekdayDisc, constraints.maxWidth);
              return Center(
                child: SizedBox.square(
                  dimension: disc,
                  child: Ink(
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.brandPrimary
                          : AppColors.bgNeutralButton,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        label,
                        style: AppTextStyles.body.copyWith(
                          color: selected
                              ? AppColors.textOnDark
                              : AppColors.textSecondary,
                          fontWeight: selected
                              ? AppFontWeight.bold
                              : AppFontWeight.semibold,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
