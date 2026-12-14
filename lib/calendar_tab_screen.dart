import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_date_picker.dart';
import 'firestore_service.dart';
import 'flame_dashboard.dart';
import 'flame_dex.dart';
import 'flame_dex_screen.dart';
import 'flame_status.dart';
import 'month_record_summary.dart';
import 'record_share_sheet.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 캐시에 있는 그날 기록으로 고른 Flame Mark. 주간 줄과 같은 기준이다.
FlameMarkKind achievementMarkKind(DateTime day) => flameMarkKindFor(
  achievement: FirestoreService.achievementForDate(day),
  hasRecord: FirestoreService.hasRecordForDate(day),
  day: day,
  today: DateTime.now(),
);

/// 캐시에 있는 그날 먹은 kcal. 음식 기록이 없는 날은 null 이다. 달성 판정과 같은
/// 기준([FirestoreService.intakeKcalForDate])이다.
double? recordedIntakeKcal(DateTime day) =>
    FirestoreService.hasRecordForDate(day)
        ? FirestoreService.intakeKcalForDate(day)
        : null;

const List<CalendarMarkerLegendItem> achievementMarkLegend = [
  CalendarMarkerLegendItem(
    marker: FlameMark(kind: FlameMarkKind.big, size: AppSizes.flameMarkSmall),
    label: '달성',
  ),
  CalendarMarkerLegendItem(
    marker: FlameMark(kind: FlameMarkKind.small, size: AppSizes.flameMarkSmall),
    label: '근접',
  ),
  CalendarMarkerLegendItem(
    marker: FlameMark(kind: FlameMarkKind.ember, size: AppSizes.flameMarkSmall),
    label: '기록만',
  ),
  CalendarMarkerLegendItem(
    marker: FlameMark(kind: FlameMarkKind.empty, size: AppSizes.flameMarkSmall),
    label: '기록 없음',
  ),
];

/// 하단 메뉴바의 기록 탭(달력). 월 달력에 날짜별 달성 여부를 Flame Mark 로 보여준다.
///
/// 날짜를 누르면 그 날을 고르기만 하고, 달력 아래 줄에 그날 먹은 kcal 을 보여준다.
/// 고른 날을 한 번 더 누르거나 아래 줄을 누르면 그 날짜로 홈 탭에 간다
/// ([onDaySelected]). 고른 날은 이 탭 안에서만 쓰고 홈 날짜는 바꾸지 않는다. 달을
/// 넘기면 고른 날을 지운다. 기록이 있는 달은 범례 아래 "공유하기"로 그 달의 공유
/// 이미지를 만든다([showRecordShareSheet]). 달력 아래 도감 줄을 누르면 불꽃이
/// 도감([FlameDexScreen])을 연다.
class CalendarTabScreen extends StatefulWidget {
  const CalendarTabScreen({
    super.key,
    required this.selectedDate,
    required this.onDaySelected,
    this.markKindFor,
    this.intakeKcalFor,
    this.dex,
    this.onDexOpened,
  });

  /// 홈과 함께 보는 날짜. 처음 고른 날로 쓰고, 홈에서 바뀌면 고른 날도 따라간다.
  final ValueListenable<DateTime> selectedDate;

  /// 그 날짜로 홈 탭에 간다.
  final ValueChanged<DateTime> onDaySelected;

  /// 날짜별 Flame Mark. null 이면 표시 없이 날짜만 보여준다.
  final FlameMarkKind Function(DateTime day)? markKindFor;

  /// 그날 먹은 kcal. 기록이 없는 날은 null 을 돌려준다. 이 함수가 null 이면 모든
  /// 날을 기록이 없는 날로 보여준다.
  final double? Function(DateTime day)? intakeKcalFor;

  /// 불꽃이 도감의 지금 모습. null 이면 도감 줄을 두지 않는다.
  final FlameDexSnapshot? dex;

  /// 도감을 열었다. 새로 모은 표시를 지울 때 쓴다.
  final VoidCallback? onDexOpened;

  @override
  State<CalendarTabScreen> createState() => _CalendarTabScreenState();
}

class _CalendarTabScreenState extends State<CalendarTabScreen> {
  /// 이 탭에서 고른 날. 달을 넘기면 null 이 된다.
  late DateTime? _picked = widget.selectedDate.value;

  @override
  void initState() {
    super.initState();
    widget.selectedDate.addListener(_followHomeDate);
  }

  @override
  void didUpdateWidget(covariant CalendarTabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate != widget.selectedDate) {
      oldWidget.selectedDate.removeListener(_followHomeDate);
      widget.selectedDate.addListener(_followHomeDate);
    }
  }

  @override
  void dispose() {
    widget.selectedDate.removeListener(_followHomeDate);
    super.dispose();
  }

  /// 홈에서 날짜를 옮기면 그 날을 고른 날로 삼는다(달력도 그 달로 간다).
  void _followHomeDate() =>
      setState(() => _picked = widget.selectedDate.value);

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _onDayTap(DateTime day) {
    final picked = _picked;
    if (picked != null && _sameDay(picked, day)) {
      widget.onDaySelected(day);
    } else {
      setState(() => _picked = day);
    }
  }

  void _onMonthChanged(DateTime month) {
    if (_picked != null) setState(() => _picked = null);
  }

  static bool _isAfterToday(DateTime day, DateTime now) =>
      DateTime(day.year, day.month, day.day)
          .isAfter(DateTime(now.year, now.month, now.day));

  /// 요일 줄 + 6주. 한 주 칸은 숫자 줄 + 2 + 링(34) + 여백이고 최소 58(시안).
  static double _monthHeight(TextScaler scaler) {
    final label = scaler.scale(AppFontSize.caption) * 1.4;
    final week = math.max(58.0, label + 2 + AppSizes.flameMarkRing + 6);
    return label + 4 + 6 * week;
  }

  /// 보고 있는 달의 "공유하기". 기록한 날이 없는 달(앞날의 달 포함)은 내보낼 것이
  /// 없으므로 버튼을 두지 않는다.
  Widget? _shareButton(BuildContext context, DateTime month, DateTime now) {
    final markKindFor = widget.markKindFor;
    if (markKindFor == null) return null;
    final summary = MonthRecordSummary.of(
      month,
      markKindFor: markKindFor,
      today: now,
    );
    if (summary.isEmpty) return null;
    return TextButton.icon(
      style: AppButtonStyles.pillTonal,
      onPressed: () => showRecordShareSheet(context, summary: summary),
      icon: const Icon(LucideIcons.share, size: AppSizes.iconXs),
      // 읽기 도구에는 어느 달을 공유하는지까지 읽힌다.
      label: Text('공유하기', semanticsLabel: '${month.month}월 기록 공유하기'),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 날짜 범위는 홈의 날짜 선택 대화창과 같다.
    final now = DateTime.now();
    final markKindFor = widget.markKindFor;
    final picked = _picked;
    final dex = widget.dex;
    return Scaffold(
      // 고정 바 없이 제목을 본문 첫 줄에 두고 함께 스크롤한다(AppPageTitle).
      body: SafeArea(
        bottom: false,
        child: ResponsiveContent(
          maxWidth: 460,
          child: ListView(
            // 아래 안전 영역(셸 안에서는 내용 위에 뜬 하단 메뉴바와 기록 버튼의
            // 높이)만큼 더 띄워 마지막 줄이 바에 가려지지 않게 한다.
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xxs,
              AppSpacing.screenHorizontal,
              AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              const AppPageTitle('기록'),
              Container(
                // 7칸이 360폭에서도 칸마다 40 이상이 되도록 좌우 여백을 줄였다.
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
                child: AppMonthCalendar(
                  selected: picked,
                  firstDate: DateTime(now.year - 10),
                  lastDate: DateTime(now.year + 1, 12, 31),
                  onSelect: _onDayTap,
                  onMonthChanged: _onMonthChanged,
                  monthHeight: _monthHeight(MediaQuery.textScalerOf(context)),
                  dayMarkerBuilder: markKindFor == null
                      ? null
                      : (day, isToday) => _isAfterToday(day, now)
                          // 앞으로 올 날은 표시 없이 자리만 둔다.
                          ? const SizedBox.square(
                              dimension: AppSizes.flameMarkRing,
                            )
                          : FlameMarkRing(
                              kind: markKindFor(day),
                              isToday: isToday,
                            ),
                  markerLegend:
                      markKindFor == null ? null : achievementMarkLegend,
                  footerBuilder: (context, month) =>
                      _shareButton(context, month, now),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              PickedDayRow(
                day: picked,
                intakeKcal:
                    picked == null ? null : widget.intakeKcalFor?.call(picked),
                onTap: picked == null
                    ? null
                    : () => widget.onDaySelected(picked),
              ),
              if (dex != null) ...[
                const SizedBox(height: AppSpacing.sm),
                FlameDexRow(
                  dex: dex,
                  onTap: () {
                    // 열려 있는 동안에는 받은 스냅샷의 새 표시가 그대로 보인다.
                    Navigator.of(context).push(FlameDexScreen.route(dex));
                    widget.onDexOpened?.call();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 기록 탭 달력 아래 줄: 고른 날과 그날 먹은 kcal. 누르면 그 날의 홈으로 간다.
///
/// 고른 날이 없으면(달을 넘긴 뒤) 안내 문구만 두고 누를 수 없다. 두 줄의 높이를
/// 같게 맞춰 날을 고르고 지울 때 아래 도감 줄이 밀리지 않게 한다.
class PickedDayRow extends StatelessWidget {
  const PickedDayRow({
    super.key,
    required this.day,
    required this.intakeKcal,
    required this.onTap,
  });

  /// 고른 날. null 이면 안내 문구를 보여준다.
  final DateTime? day;

  /// 그날 먹은 kcal. 기록이 없으면 null.
  final double? intakeKcal;

  final VoidCallback? onTap;

  static const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  // 둘째 줄은 글자가 달라도(kcal 숫자·기록 없음 문구·안내) 같은 높이를 쓴다.
  static const _secondLineStrut = StrutStyle(
    fontSize: AppFontSize.title,
    height: AppLineHeight.tight,
    forceStrutHeight: true,
  );

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    final kcal = intakeKcal;
    final String firstLine;
    final Widget secondLine;
    if (day == null) {
      firstLine = '날짜를 눌러 보세요';
      secondLine = Text(
        '그날 먹은 칼로리가 보여요',
        strutStyle: _secondLineStrut,
        style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
      );
    } else {
      firstLine =
          '${day.month}월 ${day.day}일 ${_weekdays[day.weekday % 7]}요일';
      secondLine = kcal == null
          ? Text(
              '기록이 없어요',
              strutStyle: _secondLineStrut,
              style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
            )
          : Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: kcal.toStringAsFixed(0),
                    style: AppTextStyles.title.copyWith(
                      color: AppColors.textStrong,
                    ),
                  ),
                  TextSpan(
                    text: ' kcal',
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              strutStyle: _secondLineStrut,
            );
    }
    return Semantics(
      button: onTap != null,
      child: MergeSemantics(
        child: Material(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          firstLine,
                          style: AppTextStyles.small.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        secondLine,
                      ],
                    ),
                  ),
                  if (day != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      kcal == null ? '기록하기' : '기록 보기',
                      style: AppTextStyles.small.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronRight,
                      size: AppSizes.iconNav,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
