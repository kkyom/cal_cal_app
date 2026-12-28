import 'package:flutter/material.dart';

import 'theme/theme.dart';

// 일·토요일 글자 색. 이 달력에서만 쓴다.
const Color _sundayColor = Color(0xFFE0685C);
const Color _saturdayColor = Color(0xFF5C86C9);

/// [AppMonthCalendar.markerLegend] 범례 한 줄(표시 위젯 + 설명).
class CalendarMarkerLegendItem {
  const CalendarMarkerLegendItem({required this.marker, required this.label});

  final Widget marker;
  final String label;
}

/// 날짜 칸의 숫자 아래에 둘 표시(캘린더 탭의 Flame Mark 등).
typedef CalendarDayMarkerBuilder = Widget Function(DateTime day, bool isToday);

/// 세련된 커스텀 달력 다이얼로그. 우측 상단 X 버튼으로만 닫히고,
/// 날짜를 탭하면 바로 선택되어 닫힌다. 좌우 스와이프/화살표로 월 이동.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,

  /// 제목 아래에 작게 들어가는 설명 한 문장.
  String? helpSubtitle,

  /// 상단 헤더(제목·닫기 버튼) 배경색. 지정하지 않으면 기본 accent 색을 쓴다.
  Color? headerColor,
}) {
  return showDialog<DateTime>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (context) => _AppDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: helpText,
      helpSubtitle: helpSubtitle,
      headerColor: headerColor,
    ),
  );
}

class _AppDatePickerDialog extends StatefulWidget {
  const _AppDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.helpText,
    this.helpSubtitle,
    this.headerColor,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? helpText;
  final String? helpSubtitle;
  final Color? headerColor;

  @override
  State<_AppDatePickerDialog> createState() => _AppDatePickerDialogState();
}

class _AppDatePickerDialogState extends State<_AppDatePickerDialog> {
  void _selectDay(DateTime day) => Navigator.of(context).pop(day);

  @override
  Widget build(BuildContext context) {
    // 대시보드 콘텐츠 폭(좌우 패딩 20 + ResponsiveContent maxWidth: 420)과
    // 동일한 기준으로 계산해, 뒤에 보이는 화면과 좌우 폭이 정확히 맞도록 한다.
    final dialogWidth = (MediaQuery.sizeOf(context).width - 40).clamp(
      0.0,
      420.0,
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        width: dialogWidth,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 32,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              color: widget.headerColor ?? AppColors.brandPrimary,
              // 닫기 버튼 탭 영역(48)이 커진 만큼 위·오른쪽 여백을 줄여
              // 제목과 아이콘 위치를 예전과 맞춘다.
              padding: const EdgeInsets.fromLTRB(20, 6, 6, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (widget.helpText != null)
                        Expanded(
                          child: Text(
                            widget.helpText!,
                            style: const TextStyle(
                              fontSize: AppFontSize.title,
                              fontWeight: AppFontWeight.heavy,
                              letterSpacing: 0.2,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else
                        const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: '닫기',
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: AppColors.textOnDark,
                        ),
                      ),
                    ],
                  ),
                  if (widget.helpSubtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Text(
                        widget.helpSubtitle!,
                        style: TextStyle(
                          fontSize: AppFontSize.small,
                          fontWeight: AppFontWeight.semibold,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
              child: AppMonthCalendar(
                selected: widget.initialDate,
                firstDate: widget.firstDate,
                lastDate: widget.lastDate,
                onSelect: _selectDay,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 월 이름·이전/다음 버튼·좌우로 넘기는 월 달력·표시 범례. 날짜 선택 대화창과
/// 캘린더 탭이 함께 쓴다. 주는 일요일부터 시작한다.
class AppMonthCalendar extends StatefulWidget {
  const AppMonthCalendar({
    super.key,
    required this.selected,
    required this.firstDate,
    required this.lastDate,
    required this.onSelect,
    this.dayMarkerBuilder,
    this.markerLegend,
    this.footerBuilder,
    this.headerTrailing,
    this.onMonthChanged,
    this.monthHeight = 320,
  });

  /// 동그라미로 표시할 날. 바뀌면 그 달로 넘어간다. null 이면 아무 날도 칠하지
  /// 않고 보던 달에 머문다(처음 그릴 때는 이번 달).
  final DateTime? selected;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onSelect;

  /// 사용자가 보고 있는 달을 바꿨다(넘기기·이전/다음 버튼). 그 달의 1일을 받는다.
  /// [selected]가 바뀌어 달력이 스스로 그 달로 옮길 때는 부르지 않는다.
  final ValueChanged<DateTime>? onMonthChanged;

  /// 있으면 이 표시를 숫자 아래에 둔다(칸이 숫자 위·표시 아래로 바뀐다).
  /// 칸이 높아지므로 [monthHeight]를 함께 키운다.
  final CalendarDayMarkerBuilder? dayMarkerBuilder;

  /// [dayMarkerBuilder]용 범례.
  final List<CalendarMarkerLegendItem>? markerLegend;

  /// 달력(범례가 있으면 범례) 아래에 둘 것. 지금 보고 있는 달의 1일을 받고,
  /// null 을 돌려주면 자리도 두지 않는다. 달을 넘길 때마다 다시 부른다.
  final Widget? Function(BuildContext context, DateTime displayedMonth)?
      footerBuilder;

  /// 머리줄에서 월 이름과 이전/다음 버튼 사이에 둘 것. 자리가 모자라면 월 이름과
  /// 나눠 쓰므로 스스로 줄어들 수 있어야 한다. 머리줄 높이는 버튼(44)이 정하므로
  /// 이것이 생기고 없어져도 아래 달력이 밀리지 않는다.
  final Widget? headerTrailing;

  /// 요일 줄을 포함한 월 달력 높이.
  final double monthHeight;

  @override
  State<AppMonthCalendar> createState() => _AppMonthCalendarState();
}

class _AppMonthCalendarState extends State<AppMonthCalendar> {
  static DateTime _monthOnly(DateTime d) => DateTime(d.year, d.month);

  DateTime get _firstMonth => _monthOnly(widget.firstDate);

  int get _pageCount =>
      (_monthOnly(widget.lastDate).year - _firstMonth.year) * 12 +
      (_monthOnly(widget.lastDate).month - _firstMonth.month) +
      1;

  late int _page = _monthIndex(widget.selected ?? DateTime.now())
      .clamp(0, _pageCount - 1);
  late final PageController _pageController = PageController(
    initialPage: _page,
  );

  int _monthIndex(DateTime d) =>
      (d.year - _firstMonth.year) * 12 + (d.month - _firstMonth.month);

  DateTime _monthForPage(int page) =>
      DateTime(_firstMonth.year, _firstMonth.month + page);

  @override
  void didUpdateWidget(covariant AppMonthCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 캘린더 탭: 홈에서 날짜를 옮기고 오면 그 날짜가 든 달을 보여준다.
    final selected = widget.selected;
    if (selected != null &&
        (oldWidget.selected == null ||
            !_MonthView._sameDay(oldWidget.selected!, selected))) {
      _page = _monthIndex(selected).clamp(0, _pageCount - 1);
      if (_pageController.hasClients) {
        // jumpToPage 는 빌드 도중에 onPageChanged 를 부른다. 여기서 부모에게
        // 알리면 부모가 빌드 중에 setState 하게 되므로 알리지 않는다.
        _followingSelected = true;
        _pageController.jumpToPage(_page);
        _followingSelected = false;
      }
    }
  }

  /// [didUpdateWidget]에서 [AppMonthCalendar.selected]를 따라 달을 옮기는 중.
  bool _followingSelected = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _changeMonth(int delta) {
    final target = (_page + delta).clamp(0, _pageCount - 1);
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayedMonth = _monthForPage(_page);
    final footer = widget.footerBuilder?.call(context, displayedMonth);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            // 월 이름과 [headerTrailing]이 버튼 앞 자리를 나눠 쓴다. 이 자리를
            // Expanded 로 꽉 채워 버튼이 늘 오른쪽 끝에 붙게 한다(안쪽 줄의 남는
            // 폭은 둘 사이로 간다). 360폭에서 글자를 키우면 둘 다 줄어든다.
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${displayedMonth.year}년 ${displayedMonth.month}월',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: AppFontSize.title,
                          fontWeight: AppFontWeight.heavy,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  if (widget.headerTrailing case final trailing?) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(child: trailing),
                  ],
                ],
              ),
            ),
            _NavButton(
              icon: Icons.chevron_left,
              onTap: _page > 0 ? () => _changeMonth(-1) : null,
            ),
            _NavButton(
              icon: Icons.chevron_right,
              onTap: _page < _pageCount - 1 ? () => _changeMonth(1) : null,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: widget.monthHeight,
          child: PageView.builder(
            controller: _pageController,
            itemCount: _pageCount,
            onPageChanged: (page) {
              setState(() => _page = page);
              if (!_followingSelected) {
                widget.onMonthChanged?.call(_monthForPage(page));
              }
            },
            itemBuilder: (context, page) => _MonthView(
              month: _monthForPage(page),
              selected: widget.selected,
              today: DateTime.now(),
              firstDate: widget.firstDate,
              lastDate: widget.lastDate,
              onSelect: widget.onSelect,
              markerBuilder: widget.dayMarkerBuilder,
            ),
          ),
        ),
        if (widget.markerLegend case final markers?
            when markers.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              for (final item in markers)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    item.marker,
                    const SizedBox(width: AppSpacing.xxs),
                    Text(
                      item.label,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        if (footer != null) ...[
          const SizedBox(height: AppSpacing.sm),
          footer,
        ],
      ],
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    // 보이는 원은 30 으로 두고 탭 영역만 44 로 넓힌다.
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox.square(
        dimension: AppSizes.minTouchCompact,
        child: Center(
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled ? AppColors.brandPrimary8 : null,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 20,
              color: enabled ? AppColors.brandPrimary : AppColors.textDisabled,
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthView extends StatelessWidget {
  const _MonthView({
    required this.month,
    required this.selected,
    required this.today,
    required this.firstDate,
    required this.lastDate,
    required this.onSelect,
    this.markerBuilder,
  });

  final DateTime month;
  final DateTime? selected;
  final DateTime today;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onSelect;
  final CalendarDayMarkerBuilder? markerBuilder;

  static const _weekdayLabels = ['일', '월', '화', '수', '목', '금', '토'];

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Color _weekdayColor(int columnIndex) {
    if (columnIndex == 0) return _sundayColor;
    if (columnIndex == 6) return _saturdayColor;
    return Colors.black38;
  }

  List<List<DateTime?>> _buildWeeks() {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    // 일요일을 첫 칸으로 두기 위해 weekday(월=1..일=7)를 0(일)~6(토)로 변환.
    final leading = DateTime(month.year, month.month, 1).weekday % 7;
    final cells = <DateTime?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= daysInMonth; d++)
        DateTime(month.year, month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return [for (var i = 0; i < cells.length; i += 7) cells.sublist(i, i + 7)];
  }

  @override
  Widget build(BuildContext context) {
    final weeks = _buildWeeks();
    final firstAllowed = DateTime(
      firstDate.year,
      firstDate.month,
      firstDate.day,
    );
    final lastAllowed = DateTime(lastDate.year, lastDate.month, lastDate.day);

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    _weekdayLabels[i],
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: AppFontWeight.bold,
                      color: _weekdayColor(i),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Column(
            children: [
              for (final week in weeks)
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: _DayCell(
                            day: week[i],
                            columnIndex: i,
                            selected: week[i] != null &&
                                selected != null &&
                                _sameDay(week[i]!, selected!),
                            isToday:
                                week[i] != null && _sameDay(week[i]!, today),
                            disabled:
                                week[i] != null &&
                                (week[i]!.isBefore(firstAllowed) ||
                                    week[i]!.isAfter(lastAllowed)),
                            weekdayColor: _weekdayColor(i),
                            onSelect: onSelect,
                            marker: week[i] != null
                                ? markerBuilder?.call(
                                    week[i]!,
                                    _sameDay(week[i]!, today),
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.columnIndex,
    required this.selected,
    required this.isToday,
    required this.disabled,
    required this.weekdayColor,
    required this.onSelect,
    this.marker,
  });

  final DateTime? day;
  final int columnIndex;
  final bool selected;
  final bool isToday;
  final bool disabled;
  final Color weekdayColor;
  final ValueChanged<DateTime> onSelect;
  final Widget? marker;

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    if (day == null) return const SizedBox.shrink();
    final marker = this.marker;
    if (marker != null) return _buildWithMarker(day, marker);

    final Color textColor;
    if (selected) {
      textColor = Colors.white;
    } else if (disabled) {
      textColor = Colors.black26;
    } else if (columnIndex == 0 || columnIndex == 6) {
      textColor = weekdayColor;
    } else {
      textColor = Colors.black87;
    }

    // 탭 영역을 원(36)이 아니라 칸 전체로 잡는다. 폭 360 에서 칸은 약 40×53.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: disabled ? null : () => onSelect(day),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.brandPrimary : Colors.transparent,
                shape: BoxShape.circle,
                border: (!selected && isToday)
                    ? Border.all(color: AppColors.brandPrimary, width: 1.4)
                    : null,
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: AppFontSize.small,
                  fontWeight: (selected || isToday)
                      ? AppFontWeight.heavy
                      : AppFontWeight.semibold,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 캘린더 탭(Figma 59:2336): 숫자 위, 표시 아래. 보고 있는 날은 숫자를 남색
  /// 알약으로, 오늘은 표시 둘레 링(호출부가 그린다)과 굵은 숫자로 구분한다.
  Widget _buildWithMarker(DateTime day, Widget marker) {
    final Color textColor = selected
        ? AppColors.textOnDark
        : disabled
        ? AppColors.textDisabled
        : AppColors.textPrimary;
    return Semantics(
      button: !disabled,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : () => onSelect(day),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
              decoration: BoxDecoration(
                color: selected ? AppColors.brandPrimary : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              // 칸이 좁아도(360폭 약 42) 두 자리 숫자가 줄바꿈되지 않게 한다.
              child: Text(
                '${day.day}',
                maxLines: 1,
                softWrap: false,
                style: AppTextStyles.caption.copyWith(
                  color: textColor,
                  fontWeight: (selected || isToday)
                      ? AppFontWeight.bold
                      : AppFontWeight.medium,
                ),
              ),
            ),
            const SizedBox(height: 2),
            marker,
          ],
        ),
      ),
    );
  }
}
