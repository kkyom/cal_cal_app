import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'analytics_service.dart';
import 'app_date_picker.dart';
import 'firestore_service.dart';
import 'flame_dashboard.dart';
import 'flame_dex.dart';
import 'flame_dex_screen.dart';
import 'flame_report.dart';
import 'flame_report_copy.dart';
import 'flame_report_screen.dart';
import 'flame_status.dart';
import 'month_intake_average.dart';
import 'month_record_summary.dart';
import 'number_text.dart';
import 'paywall_screen.dart';
import 'pro_access.dart';
import 'record_share_sheet.dart';
import 'record_summary_card.dart';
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

/// 캐시에 있는 그날 먹은 양. 음식 기록이 없는 날은 null 이다. kcal 은
/// [recordedIntakeKcal]과 같은 기준이다. 캐시에 전체 기록이 있어 따로 읽지 않는다.
DayIntake? recordedDayIntake(DateTime day) =>
    FirestoreService.hasRecordForDate(day)
        ? DayIntake.ofMeals(FirestoreService.loadMealsForDate(day))
        : null;

/// 캐시에 있는 그날 기록을 불꽃이 리포트가 읽는 꼴로. 음식 기록이 없는 날은
/// null 이다. 목표는 그날 저장할 때 남긴 스냅샷이라 달력 판정과 같다. 캐시에 전체
/// 기록이 있어 따로 읽지 않는다.
ReportDay? recordedReportDay(DateTime day) =>
    FirestoreService.hasRecordForDate(day)
        ? ReportDay.ofMeals(
            FirestoreService.loadMealsForDate(day),
            goalKcal: FirestoreService.goalKcalSnapshotForDate(day),
          )
        : null;

/// 지금 목표의 탄단지. 목표를 정하지 않은 계정(온보딩 전)은 null 이다(기본값을
/// 실제 목표처럼 쓰지 않는다. 홈 대시보드와 같은 기준).
ReportGoals? currentReportGoals() => FirestoreService.loadOnboardingCompleted()
    ? ReportGoals(
        carb: FirestoreService.loadCarbGoal(),
        protein: FirestoreService.loadProteinGoal(),
        fat: FirestoreService.loadFatGoal(),
      )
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
/// 날짜를 누르면 그 날을 고르기만 하고, 달력 머리줄(이전/다음 버튼 왼쪽)에 그날
/// 먹은 kcal 을 보여준다. 고른 날을 한 번 더 누르거나 kcal 을 누르면 그 날짜로 홈
/// 탭에 간다
/// ([onDaySelected]). 고른 날은 이 탭 안에서만 쓰고 홈 날짜는 바꾸지 않는다. 달을
/// 넘기면 고른 날을 지운다. 기록이 있는 달은 범례 아래 "공유하기"로 그 달의 공유
/// 이미지를 만든다([showRecordShareSheet]). 달력 아래 도감 줄을 누르면 불꽃이
/// 도감([FlameDexScreen])을 연다.
///
/// 구독자([isPro])에게는 달력과 도감 줄 사이에 보고 있는 달의 요약
/// 카드([RecordSummaryCard])를 둔다. 무료 사용자에게는 같은 자리에 평균을 가린
/// 미리보기 카드를 두고, 누르면 리포트를 미리보기로 연다. 기록한 날이
/// [recordSummaryReadDays]보다 적은 달은 보여 줄 찾은 것이 없어 잠긴 카드이고,
/// 누르면 구독 화면을 연다(구독을 열 수 없는 기기면 카드도 그 여백도 없다).
/// [reportDayFor]가 있으면 기록한 날이 있는 달의 카드를 누를 수 있고, 누르면 그
/// 달의 불꽃이 리포트([FlameReportScreen])를 연다. 카드 말풍선은 리포트의 코칭
/// 첫 줄이다.
class CalendarTabScreen extends StatefulWidget {
  const CalendarTabScreen({
    super.key,
    required this.selectedDate,
    required this.onDaySelected,
    this.markKindFor,
    this.intakeKcalFor,
    this.dex,
    this.onDexOpened,
    this.isPro = false,
    this.dayIntakeFor,
    this.reportDayFor,
    this.reportGoals,
  });

  /// 홈과 함께 보는 날짜. 처음 고른 날로 쓰고, 홈에서 바뀌면 고른 날도 따라간다.
  final ValueListenable<DateTime> selectedDate;

  /// 그 날짜로 홈 탭에 간다.
  final ValueChanged<DateTime> onDaySelected;

  /// 날짜별 Flame Mark. null 이면 표시 없이 날짜만 보여준다.
  final FlameMarkKind Function(DateTime day)? markKindFor;

  /// 그날 먹은 kcal. 기록이 없는 날은 null 을 돌려준다(0 kcal 로 보인다). 이
  /// 함수가 null 이면 kcal 알약을 두지 않는다.
  final double? Function(DateTime day)? intakeKcalFor;

  /// 불꽃이 도감의 지금 모습. null 이면 도감 줄을 두지 않는다.
  final FlameDexSnapshot? dex;

  /// 도감을 열었다. 새로 모은 표시를 지울 때 쓴다.
  final VoidCallback? onDexOpened;

  /// 구독자인지. 셸이 넘긴다(`isProUser`). 켜져 있고 [markKindFor]와
  /// [dayIntakeFor]가 있으면 달 요약 카드를 둔다.
  final bool isPro;

  /// 그날 먹은 양. 기록이 없는 날은 null. 달 요약 카드의 평균에 쓴다.
  final DayIntake? Function(DateTime day)? dayIntakeFor;

  /// 불꽃이 리포트가 읽는 그날 기록. 기록이 없는 날은 null. null 이면 요약 카드를
  /// 누를 수 없고 말풍선은 기존 문구다.
  final ReportDay? Function(DateTime day)? reportDayFor;

  /// 지금 목표의 탄단지(리포트용). 목표가 없는 계정이면 null.
  final ReportGoals? reportGoals;

  @override
  State<CalendarTabScreen> createState() => _CalendarTabScreenState();
}

class _CalendarTabScreenState extends State<CalendarTabScreen> {
  /// 이 탭에서 고른 날. 달을 넘기면 null 이 된다.
  late DateTime? _picked = widget.selectedDate.value;

  /// 달력이 보여 주는 달(그 달 1일). 홈 날짜를 따라가거나 사용자가 달을 넘길
  /// 때 바뀐다. 날짜 누르기는 보이는 달 안의 날만 누르므로 달을 바꾸지 않는다.
  late DateTime _month = _monthOf(widget.selectedDate.value);

  /// 공유 시트를 여는 중(기억해 둔 꾸밈을 읽는 동안 포함). 두 번 눌러 시트가
  /// 둘 뜨지 않게 한다.
  bool _shareOpening = false;

  static DateTime _monthOf(DateTime day) => DateTime(day.year, day.month);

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
  void _followHomeDate() => setState(() {
        _picked = widget.selectedDate.value;
        _month = _monthOf(widget.selectedDate.value);
      });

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

  void _onMonthChanged(DateTime month) => setState(() {
        _picked = null;
        _month = _monthOf(month);
      });

  /// 머리줄의 고른 날 kcal(숫자 + 단위 글자). 누르면 그 날짜로 홈에 간다. 고른
  /// 날이 없으면(달을 넘긴 뒤) 자리도 두지 않는다. 날짜는 달력의 채운 원이 보여
  /// 주므로 적지 않는다.
  Widget? _pickedKcal(DateTime? picked) {
    final intakeKcalFor = widget.intakeKcalFor;
    if (picked == null || intakeKcalFor == null) return null;
    final kcal = kcalNumber(intakeKcalFor(picked) ?? 0);
    return Semantics(
      button: true,
      label: '${picked.month}월 ${picked.day}일 $kcal 킬로칼로리, 이 날 기록 보기',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => widget.onDaySelected(picked),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        // 누르는 높이는 옆 이전/다음 버튼과 같은 44다. 더 높으면 머리줄이
        // 높아져 달력이 밀린다.
        child: SizedBox(
          height: AppSizes.minTouchCompact,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            // 좁은 화면에서 글자를 키우면 글자만 줄인다(누르는 영역은 그대로).
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: kcal,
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
                maxLines: 1,
              ),
            ),
          ),
        ),
      ),
    );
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
      onPressed: () => _openShareSheet(context, summary),
      icon: const Icon(LucideIcons.share, size: AppSizes.iconXs),
      // 읽기 도구에는 어느 달을 공유하는지까지 읽힌다.
      label: Text('공유하기', semanticsLabel: '${month.month}월 기록 공유하기'),
    );
  }

  /// 공유 미리보기 시트를 연다. 구독자에게는 꾸미기 칸을 함께 연다: 도감 장부에서
  /// 모은 오늘의 불꽃이와 이 기기에 기억해 둔 꾸밈을 넘기고, 바꾼 꾸밈은 계정마다
  /// 이 기기에 기억한다([loadRecordShareDecor]). 구독을 열 수 있는 기기의 무료
  /// 사용자도 같은 칸으로 꾸며보고, 꾸민 이미지를 공유하려면 시트 위로 구독 화면을
  /// 연다([_unlockShareDecor]).
  Future<void> _openShareSheet(
    BuildContext context,
    MonthRecordSummary summary,
  ) async {
    if (_shareOpening) return;
    _shareOpening = true;
    try {
      // 무료 사용자는 늘 기본 그림에서 시작하고 꾸며본 것을 기억하지 않는다.
      final canSubscribe = !widget.isPro && paywallAvailable();
      RecordShareDecor? decor;
      if (widget.isPro || canSubscribe) {
        decor = await loadRecordShareDecor(
          dex: widget.dex,
          uid: widget.isPro ? FirestoreService.currentUid : null,
        );
        if (!context.mounted) return;
      }
      await showRecordShareSheet(
        context,
        summary: summary,
        decor: decor,
        onUnlock: canSubscribe ? _unlockShareDecor : null,
      );
    } finally {
      _shareOpening = false;
    }
  }

  /// 공유 시트에서 구독 화면을 연다. 구독하면 그 시트에 넘길 꾸미기를 만든다.
  /// 성공 토스트는 시트의 공유 버튼을 가리지 않게 그 높이만큼 띄운다.
  ///
  /// 시트나 구독 화면이 열린 동안 구독이 다른 길로 확인될 수 있다(승인 대기가 풀림,
  /// 구독 문서가 늦게 도착). 그때 구독 화면은 결제 없이 '구독 중'으로 바뀌고 닫아도
  /// false라, 구독자가 잠긴 시트에 남지 않게 구독 여부를 직접 다시 본다.
  Future<RecordShareDecor?> _unlockShareDecor(BuildContext sheetContext) async {
    if (!isProUser()) {
      final subscribed = await openPaywall(
        sheetContext,
        toastInset: AppSizes.primaryButtonHeight + AppSpacing.xl,
      );
      if (!subscribed && !isProUser()) return null;
    }
    return loadRecordShareDecor(
      dex: widget.dex,
      uid: FirestoreService.currentUid,
    );
  }

  /// 리포트 미리보기에서 구독 화면을 연다. 가린 찾은 것이 있으면 구독 화면 제목이
  /// 그 수를 말한다. 그사이 구독이 다른 길로 확인됐으면 구독 화면 없이 바로 연다
  /// ([_unlockShareDecor]와 같다).
  Future<bool> _unlockReport(
    BuildContext reportContext,
    FlameReport report,
    FlameReportUnlockFrom from,
  ) async {
    if (isProUser()) return true;
    unawaited(AnalyticsService.logReportPreviewSubscribeTap(from: from.name));
    final subscribed = await openPaywall(
      reportContext,
      screen: PaywallScreen(hiddenFindings: report.hiddenFindings.length),
    );
    final unlocked = subscribed || isProUser();
    // 게스트가 다른 계정으로 로그인해 미리보기까지 걷혔으면 열린 것이 아니다.
    if (unlocked && reportContext.mounted) {
      unawaited(AnalyticsService.logReportPreviewUnlocked());
    }
    return unlocked;
  }

  /// 무료 사용자에게 리포트를 미리보기로 연다.
  void _openReportPreview(BuildContext context, FlameReport report) {
    unawaited(
      AnalyticsService.logReportPreviewOpened(
        hiddenFindings: report.hiddenFindings.length,
      ),
    );
    Navigator.of(context).push(
      FlameReportScreen.route(
        report,
        onUnlock: (reportContext, from) =>
            _unlockReport(reportContext, report, from),
      ),
    );
  }

  /// 보고 있는 달의 요약 카드. 계산할 기록 함수가 없거나, 무료 사용자인데 구독을
  /// 열 수 없는 기기면 null. 무료 사용자에게는 미리보기 카드나 잠긴 카드다.
  Widget? _summaryCard(BuildContext context, DateTime now) {
    final markKindFor = widget.markKindFor;
    final dayIntakeFor = widget.dayIntakeFor;
    if (markKindFor == null || dayIntakeFor == null) return null;
    if (!widget.isPro && !paywallAvailable()) return null;
    final summary = MonthRecordSummary.of(
      _month,
      markKindFor: markKindFor,
      today: now,
    );
    final reportDayFor = widget.reportDayFor;
    // 구독자는 기록한 날이 있는 달만(빈 달은 누를 수 없다), 무료 사용자는 미리보기로
    // 보여 줄 것이 있는 달만 리포트를 만든다.
    final minDays = widget.isPro ? 1 : recordSummaryReadDays;
    final report = reportDayFor == null || summary.recordedDays < minDays
        ? null
        : FlameReport.of(
            _month,
            today: now,
            dayFor: reportDayFor,
            goals: widget.reportGoals,
          );
    if (!widget.isPro) {
      final preview = report != null && !report.isLowData;
      return RecordSummaryCard(
        summary: summary,
        average: MonthIntakeAverage.of(summary, intakeFor: dayIntakeFor),
        today: now,
        locked: !preview,
        preview: preview,
        bubbleCopy: preview ? flameReportCardBubble(report) : null,
        onTap: preview
            ? () => _openReportPreview(context, report)
            : () => openPaywall(context),
      );
    }
    final canOpen = report != null && report.current.recordedDays > 0;
    return RecordSummaryCard(
      summary: summary,
      average: MonthIntakeAverage.of(summary, intakeFor: dayIntakeFor),
      today: now,
      bubbleCopy: canOpen ? flameReportCardBubble(report) : null,
      onTap: canOpen
          ? () => Navigator.of(context).push(FlameReportScreen.route(report))
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 날짜 범위는 홈의 날짜 선택 대화창과 같다.
    final now = DateTime.now();
    final markKindFor = widget.markKindFor;
    final picked = _picked;
    final dex = widget.dex;
    final summaryCard = _summaryCard(context, now);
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
                  headerTrailing: _pickedKcal(picked),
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
              if (summaryCard != null) ...[
                const SizedBox(height: AppSpacing.sm),
                summaryCard,
              ],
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
