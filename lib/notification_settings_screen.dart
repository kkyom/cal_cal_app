import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'firestore_service.dart';
import 'habit_reminder_sheet.dart';
import 'models.dart';
import 'notification_permission.dart';
import 'notification_service.dart';
import 'push_notification_service.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 설정 > 알림 설정. 한 화면에 위에서부터 (기기 알림이 거부일 때만) 기기 설정
/// 안내 카드, 점심·저녁 식사 기록 리마인더 카드, '원하는 알림' 목록(사용자가
/// 직접 만든 습관 알림)과 끝의 '알림 추가' 점선 칸을 둔다. 알림 추가·수정은
/// 하단 시트([showHabitReminderSheet])로 한다.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> with WidgetsBindingObserver {
  bool _dailyEnabled = FirestoreService.loadDailyReminderEnabled();
  bool _dailyBusy = false;

  List<HabitReminder> _reminders = FirestoreService.loadHabitReminders();

  /// 습관 알림을 저장·예약하는 중. 그동안 목록의 누름만 막고 화면에는 아무것도
  /// 띄우지 않는다(스위치는 색 그대로).
  bool _remindersBusy = false;

  /// 이 기기의 알림 권한. 거부돼 있으면 맨 위에 기기 설정으로 가는 줄을 둔다.
  NotificationPermissionState? _permission;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 기기 설정에서 알림을 바꾸고 돌아오면 다시 읽는다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    try {
      final permission = await NotificationPermission.check();
      if (mounted) setState(() => _permission = permission);
    } catch (e) {
      if (kDebugMode) debugPrint('알림 권한 확인 실패: $e');
    }
  }

  /// 식사 기록 리마인더(서버가 낮 12시 반·저녁 6시 반에 그 끼니 칸이 비었으면
  /// 푸시) on/off. 스위치 하나로 두 끼를 함께 켜고 끈다.
  /// 켤 때 권한을 받고 이 기기의 FCM 토큰을 등록한다. 권한을 못 받으면 되돌린다.
  Future<void> _toggleDailyReminder(bool value) async {
    if (_dailyBusy) return;
    final toaster = AppToaster.of(context);
    setState(() {
      _dailyBusy = true;
      _dailyEnabled = value;
    });
    try {
      if (!value) {
        await PushNotificationService.unregister();
        FirestoreService.saveDailyReminderEnabled(false);
        return;
      }
      final permitted =
          await NotificationPermission.ensureForUserAction(context);
      if (!mounted) return;
      if (!permitted) {
        setState(() => _dailyEnabled = false);
        FirestoreService.saveDailyReminderEnabled(false);
        return;
      }
      FirestoreService.saveDailyReminderEnabled(true);
      // iOS 는 APNs 토큰을 몇 초 기다리므로 스위치를 붙잡지 않는다.
      unawaited(
        PushNotificationService.register().catchError((Object e) {
          if (kDebugMode) debugPrint('리마인더 토큰 등록 실패: $e');
          return false;
        }),
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('식사 기록 리마인더 토글 실패: $e\n$st');
      }
      if (!mounted) return;
      setState(() => _dailyEnabled = !value);
      toaster.show('알림 설정을 변경하지 못했어요. 잠시 후 다시 시도해주세요', kind: AppToastKind.error);
    } finally {
      if (mounted) {
        setState(() => _dailyBusy = false);
        _refreshPermission();
      }
    }
  }

  /// 실제 OS 알림 예약을 현재 [_reminders] 상태에 맞추고 Firestore에 저장한다.
  /// 켜진 항목이 있으면 먼저 권한을 받는다. 못 받으면 모든 항목을 꺼진 상태로
  /// 되돌린다(실제로 예약이 안 되므로).
  Future<void> _applyAndPersist() async {
    setState(() => _remindersBusy = true);
    final anyEnabled =
        _reminders.any((r) => r.enabled && r.weekdays.isNotEmpty);
    final permitted = !anyEnabled ||
        await NotificationPermission.ensureForUserAction(context);
    if (!mounted) return;
    if (!permitted) {
      setState(() {
        _reminders = [for (final r in _reminders) r.copyWith(enabled: false)];
      });
    }
    await NotificationService.syncHabitReminders(_reminders);
    if (!mounted) return;
    FirestoreService.saveHabitReminders(_reminders);
    setState(() => _remindersBusy = false);
    _refreshPermission();
  }

  Future<void> _toggleReminder(int index, bool value) async {
    if (_remindersBusy) return;
    setState(() {
      _reminders[index] = _reminders[index].copyWith(enabled: value);
    });
    await _applyAndPersist();
  }

  Future<void> _addReminder() async {
    if (_remindersBusy) return;
    final result = await showHabitReminderSheet(context);
    if (result is! HabitReminderSaved || !mounted) return;
    setState(() => _reminders = [..._reminders, result.reminder]);
    await _applyAndPersist();
  }

  Future<void> _editReminder(int index) async {
    if (_remindersBusy) return;
    final result = await showHabitReminderSheet(
      context,
      initial: _reminders[index],
    );
    if (result == null || !mounted) return;
    if (result is HabitReminderSaved) {
      setState(() => _reminders[index] = result.reminder);
    } else if (result is HabitReminderDeleted) {
      setState(() => _reminders.removeAt(index));
    }
    await _applyAndPersist();
  }

  @override
  Widget build(BuildContext context) {
    final reminders = _reminders;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '알림 설정',
        ),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: SettingsGroup.listPadding(context),
          children: [
            if (_permission == NotificationPermissionState.denied) ...[
              const _DeviceNotificationsOffCard(),
              const SizedBox(height: AppSpacing.sm),
            ],
            _DailyReminderCard(
              value: _dailyEnabled,
              onChanged: _dailyBusy ? null : _toggleDailyReminder,
            ),
            const Padding(
              padding: EdgeInsets.only(
                top: AppSpacing.xl,
                bottom: AppSpacing.xs,
              ),
              child: Text(
                '원하는 알림',
                style: TextStyle(
                  fontSize: AppFontSize.small,
                  fontWeight: AppFontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (reminders.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  '아직 만든 알림이 없어요',
                  style: AppTextStyles.small.copyWith(
                    fontWeight: AppFontWeight.semibold,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            for (var i = 0; i < reminders.length; i++) ...[
              _HabitReminderCard(
                reminder: reminders[i],
                onTap: _remindersBusy ? null : () => _editReminder(i),
                onToggle:
                    _remindersBusy ? null : (v) => _toggleReminder(i, v),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            DashedAddSlot(label: '알림 추가', onPressed: _addReminder),
          ],
        ),
      ),
    );
  }
}

/// 알림 설정의 흰 카드 면.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
    );
  }
}

/// 식사 기록 리마인더: 제목·설명과 오른쪽 스위치. 카드 어디를 눌러도 바뀐다.
class _DailyReminderCard extends StatelessWidget {
  const _DailyReminderCard({required this.value, required this.onChanged});

  final bool value;

  /// null 이면 바꾸는 중이다.
  final ValueChanged<bool>? onChanged;

  static const String _title = '식사 기록 리마인더';
  // 시각은 적지 않는다. 서버가 정해서, 바꾸면 업데이트하지 않은 앱의 안내가
  // 틀리게 된다.
  static const String _message = '점심과 저녁에 기록이 없으면 알려드려요';

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return MergeSemantics(
      child: _Card(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.reminderCardMinHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        keepAll(_title),
                        semanticsLabel: _title,
                        style: AppTextStyles.body.copyWith(
                          fontWeight: AppFontWeight.bold,
                          color: AppColors.textStrong,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        keepAll(_message),
                        semanticsLabel: _message,
                        style: AppTextStyles.small.copyWith(
                          color: AppColors.textSecondary,
                          height: AppLineHeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                AppSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 내가 만든 알림 한 장: 이름·일정과 오른쪽 스위치. 누르면 수정 시트를 연다.
class _HabitReminderCard extends StatelessWidget {
  const _HabitReminderCard({
    required this.reminder,
    required this.onTap,
    required this.onToggle,
  });

  final HabitReminder reminder;

  /// null 이면 저장 중이다(누름만 막고 모양은 그대로).
  final VoidCallback? onTap;
  final ValueChanged<bool>? onToggle;

  @override
  Widget build(BuildContext context) {
    final schedule = formatHabitSchedule(reminder);
    return _Card(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSizes.reminderCardMinHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: AppFontWeight.bold,
                        color: AppColors.textStrong,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      keepAll(schedule),
                      semanticsLabel: schedule,
                      style: AppTextStyles.small.copyWith(
                        fontWeight: AppFontWeight.semibold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              AppSwitch(value: reminder.enabled, onChanged: onToggle),
            ],
          ),
        ),
      ),
    );
  }
}

/// 기기 설정에서 이 앱 알림이 꺼져 있을 때 맨 위에 두는 카드. 스위치를 켜 둬도
/// 알림이 오지 않는 까닭과 고칠 곳을 함께 보인다. 버튼은 글 아래에 두어 제목
/// 폭을 먹지 않게 한다.
class _DeviceNotificationsOffCard extends StatelessWidget {
  const _DeviceNotificationsOffCard();

  static const String _title = '기기 알림이 꺼져있어요';
  static const String _message = '알림을 받으려면 기기 설정에서 허용해주세요';

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            LucideIcons.bellOff,
            size: AppSizes.iconMd,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  keepAll(_title),
                  semanticsLabel: _title,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: AppFontWeight.bold,
                    color: AppColors.textStrong,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  keepAll(_message),
                  semanticsLabel: _message,
                  style: AppTextStyles.small.copyWith(
                    color: AppColors.textSecondary,
                    height: AppLineHeight.normal,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  style: AppButtonStyles.pillTonal,
                  onPressed: NotificationPermission.openSettings,
                  child: const Text('설정 열기'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
