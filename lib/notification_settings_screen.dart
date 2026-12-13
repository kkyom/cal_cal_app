import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import 'widgets/widgets.dart';
import 'firestore_service.dart';
import 'habit_reminder_list_screen.dart';
import 'notification_permission.dart';
import 'push_notification_service.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';

/// 설정 > 알림 설정. 매일 저녁 8시 고정 리마인더와, 사용자가 직접 여러 개
/// 추가하는 습관 알림 목록으로 진입하는 메뉴를 보여준다.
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

  /// 하루 기록 리마인더(서버가 그날 기록 여부를 확인해 저녁 8시에 푸시) on/off.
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
        debugPrint('하루 기록 리마인더 토글 실패: $e\n$st');
      }
      if (!mounted) return;
      setState(() => _dailyEnabled = !value);
      toaster.show('알림 설정을 변경하지 못했어요. 잠시 후 다시 시도해 주세요', kind: AppToastKind.error);
    } finally {
      if (mounted) {
        setState(() => _dailyBusy = false);
        _refreshPermission();
      }
    }
  }

  void _openHabitReminders() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const HabitReminderListScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '알림 설정',
        ),
      ),
      body: ResponsiveContent(
        child: ListView(
          children: [
            if (_permission == NotificationPermissionState.denied) ...[
              const _DeviceNotificationsOffRow(),
              const Divider(height: 1),
            ],
            SwitchListTile(
              secondary: const Icon(
                Icons.notifications_outlined,
                color: AppColors.brandPrimary,
              ),
              title: const Text(
                '하루 기록 리마인더',
                style: TextStyle(color: Colors.black),
              ),
              subtitle: const Text(
                '매일 저녁 8시, 식단 기록을 안 했으면 알려드려요',
                style: TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary),
              ),
              activeThumbColor: AppColors.brandPrimary,
              value: _dailyEnabled,
              onChanged: _dailyBusy ? null : _toggleDailyReminder,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.checklist_outlined,
                color: AppColors.brandPrimary,
              ),
              title: const Text(
                '직접 알림 설정하기',
                style: TextStyle(color: Colors.black),
              ),
              subtitle: const Text(
                '식단 기록, 영양제 먹기, 운동 등 내 습관에 맞는 알림을 직접 설정해요',
                style: TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openHabitReminders,
            ),
            const Divider(height: 1),
          ],
        ),
      ),
    );
  }
}

/// 기기 설정에서 이 앱 알림이 꺼져 있을 때 맨 위에 두는 줄. 스위치를 켜 둬도
/// 알림이 오지 않는 까닭과 고칠 곳을 함께 보인다.
class _DeviceNotificationsOffRow extends StatelessWidget {
  const _DeviceNotificationsOffRow();

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(
        Icons.notifications_off_outlined,
        color: AppColors.textSecondary,
      ),
      title: const Text('기기 알림이 꺼져 있어요'),
      subtitle: const Text(
        '알림을 받으려면 기기 설정에서 허용해 주세요',
        style: TextStyle(
          fontSize: AppFontSize.small,
          color: AppColors.textSecondary,
        ),
      ),
      trailing: TextButton(
        onPressed: NotificationPermission.openSettings,
        child: const Text('설정 열기'),
      ),
    );
  }
}
