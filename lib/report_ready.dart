import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flame_report.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 월초에 지난달 불꽃이 리포트가 완성됐다고 홈에서 알리는 배너(Figma 58절).

/// 매달 1일부터 이날까지만 알린다.
const int reportReadyLastDay = 7;

/// 안내를 따질 때 쓰는 지금 시각. 테스트에서 월초·해 넘김을 보려고 바꾼다. 앱
/// 코드에서는 쓰지 않는다.
@visibleForTesting
DateTime Function()? debugReportReadyNow;

DateTime reportReadyNow() => (debugReportReadyNow ?? DateTime.now)();

/// [now]의 지난달 1일. 1월이면 지난해 12월이다.
DateTime reportReadyPreviousMonth(DateTime now) =>
    DateTime(now.year, now.month - 1);

/// 홈에서 완성됐다고 알릴 리포트의 달(그 달 1일). 알릴 것이 없으면 null.
///
/// 지난달에 [recordSummaryReadDays]일 이상 기록했고, 리포트나 미리보기를 열 수
/// 있을 때([canOpen])만 알린다. 날짜 수는 [hasRecord](기기 캐시)로만 세어 서버를
/// 읽지 않는다. 이미 본 달인지는 [ReportReadySeen]이 따로 본다.
DateTime? reportReadyMonth({
  required DateTime now,
  required bool canOpen,
  required bool Function(DateTime day) hasRecord,
}) {
  if (!canOpen || now.day > reportReadyLastDay) return null;
  final month = reportReadyPreviousMonth(now);
  final days = DateTime(month.year, month.month + 1, 0).day;
  var recorded = 0;
  for (var d = 1; d <= days; d++) {
    if (hasRecord(DateTime(month.year, month.month, d))) recorded++;
    if (recorded >= recordSummaryReadDays) return month;
  }
  return null;
}

/// 어느 달의 안내까지 끝났는지(리포트를 열었거나 배너를 닫음). 계정마다 따로 이
/// 기기에 남긴다. 서버에 두지 않아 읽기·쓰기가 늘지 않는다.
class ReportReadySeen extends ChangeNotifier {
  ReportReadySeen._();

  static final ReportReadySeen instance = ReportReadySeen._();

  static const String _prefPrefix = 'reportReadySeen.';

  /// 다 읽은 계정 → 마지막으로 끝난 달("2026-11"). 끝난 달이 없으면 null.
  final Map<String?, String?> _seen = {};

  static String _monthKey(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}';

  /// [uid] 계정의 기록을 읽는다. 이미 읽었으면 아무것도 하지 않는다.
  Future<void> load(String? uid) async {
    if (_seen.containsKey(uid)) return;
    String? stored;
    if (uid != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        stored = prefs.getString('$_prefPrefix$uid');
      } catch (e) {
        debugPrint('리포트 안내 기록을 읽지 못함: $e');
      }
      // 읽는 동안 끝냈으면 그 값을 덮지 않는다.
      if (_seen.containsKey(uid)) return;
    }
    _seen[uid] = stored;
    notifyListeners();
  }

  /// [uid] 계정의 기록을 다 읽었는지.
  bool isLoaded(String? uid) => _seen.containsKey(uid);

  /// [uid] 계정에 [month]의 안내를 보일 수 있는지. 다 읽기 전에는 false라, 보였다가
  /// 사라지지 않는다.
  bool canShow(String? uid, DateTime month) =>
      _seen.containsKey(uid) && _seen[uid] != _monthKey(month);

  /// [month]의 안내를 끝낸다. 저장하지 못해도 앱을 켜 둔 동안은 다시 뜨지 않는다.
  Future<void> markSeen(String? uid, DateTime month) async {
    final key = _monthKey(month);
    if (_seen[uid] == key) return;
    _seen[uid] = key;
    notifyListeners();
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefPrefix$uid', key);
    } catch (e) {
      debugPrint('리포트 안내 기록을 저장하지 못함: $e');
    }
  }

  /// 앱을 새로 켠 것처럼 메모리만 비운다.
  @visibleForTesting
  void debugReset() => _seen.clear();
}

/// "11월 리포트가 완성됐어요". 구독자와 무료 사용자에게 같은 말을 쓴다.
String reportReadyCopy(DateTime month) => '${month.month}월 리포트가 완성됐어요';

/// 홈 대시보드 카드 아래 안내 배너. 리포트에서 만나는 짚는 불꽃이가 알린다.
class ReportReadyBanner extends StatelessWidget {
  const ReportReadyBanner({
    super.key,
    required this.month,
    required this.onTap,
    required this.onDismiss,
  });

  final DateTime month;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final copy = reportReadyCopy(month);
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              const FlamePointerTrimmed(
                height: AppSizes.reportReadyMascotHeight,
                topCrop: AppSizes.reportReadyMascotTopCrop,
                onLightSurface: true,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  button: true,
                  child: Text(
                    keepAll(copy),
                    semanticsLabel: copy,
                    style: AppTextStyles.bodyStrong.copyWith(
                      color: AppColors.textStrong,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(LucideIcons.x, size: AppSizes.iconSm),
                color: AppColors.textMuted,
                tooltip: '배너 닫기',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
