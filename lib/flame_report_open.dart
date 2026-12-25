import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics_service.dart';
import 'firestore_service.dart';
import 'flame_report.dart';
import 'flame_report_screen.dart';
import 'paywall_screen.dart';
import 'pro_access.dart';
import 'report_ready.dart';

// 불꽃이 리포트를 앱의 기록으로 만들고 여는 곳. 기록 탭의 달 요약 카드와 홈의
// 월초 안내 배너가 함께 쓴다.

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

/// 불꽃이 리포트를 연다. 구독자([isPro])에게는 전부, 무료 사용자에게는 미리보기다.
///
/// 지난달 리포트를 열면 어디서 열었든 홈의 월초 안내([ReportReadySeen])를 끝낸다.
void openFlameReport(
  BuildContext context,
  FlameReport report, {
  required bool isPro,
}) {
  if (!isPro) {
    unawaited(
      AnalyticsService.logReportPreviewOpened(
        hiddenFindings: report.hiddenFindings.length,
      ),
    );
  }
  Navigator.of(context).push(
    FlameReportScreen.route(report, onUnlock: isPro ? null : _unlockReport),
  );
  if (report.month == reportReadyPreviousMonth(reportReadyNow())) {
    unawaited(
      ReportReadySeen.instance.markSeen(
        FirestoreService.currentUid,
        report.month,
      ),
    );
  }
}

/// 리포트 미리보기에서 구독 화면을 연다. 구독 화면 제목이 보던 리포트를 이어
/// 말한다. 그사이 구독이 다른 길로 확인됐으면 구독 화면 없이 바로 연다.
Future<bool> _unlockReport(
  BuildContext reportContext,
  FlameReportUnlockFrom from,
) async {
  if (isProUser()) return true;
  unawaited(AnalyticsService.logReportPreviewSubscribeTap(from: from.name));
  final subscribed = await openPaywall(
    reportContext,
    screen: const PaywallScreen(fromReport: true),
  );
  final unlocked = subscribed || isProUser();
  // 게스트가 다른 계정으로 로그인해 미리보기까지 걷혔으면 열린 것이 아니다.
  if (unlocked && reportContext.mounted) {
    unawaited(AnalyticsService.logReportPreviewUnlocked());
  }
  return unlocked;
}
