import 'dart:async';

import 'package:cal_cal_app/notification_permission.dart';
import 'package:cal_cal_app/reminder_permission_screen.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 기록 직후 리마인더 안내를 언제 띄우는지(`docs/DESIGN_RULES.md` 11절 "권한·메뉴").

final _now = DateTime(2026, 12, 13, 12);

ReminderPromptKind _kind({
  NotificationPermissionState permission = NotificationPermissionState.notAsked,
  bool reminderEnabled = false,
  bool promptSeen = false,
  DateTime? laterAt,
  bool retried = false,
  bool thisDeviceAsked = false,
}) =>
    reminderPromptKindFor(
      permission: permission,
      reminderEnabled: reminderEnabled,
      promptSeen: promptSeen,
      laterAt: laterAt,
      retried: retried,
      thisDeviceAsked: thisDeviceAsked,
      now: _now,
    );

void main() {
  group('권한 상태 변환', () {
    test('허용·임시 허용은 허용, 아직 안 물음은 안 물음, 거부는 모두 거부', () {
      expect(
        notificationPermissionStateFrom(AuthorizationStatus.authorized),
        NotificationPermissionState.granted,
      );
      expect(
        notificationPermissionStateFrom(AuthorizationStatus.provisional),
        NotificationPermissionState.granted,
      );
      expect(
        notificationPermissionStateFrom(AuthorizationStatus.notDetermined),
        NotificationPermissionState.notAsked,
      );
      expect(
        notificationPermissionStateFrom(AuthorizationStatus.denied),
        NotificationPermissionState.denied,
      );
      expect(
        notificationPermissionStateFrom(AuthorizationStatus.deniedPermanently),
        NotificationPermissionState.denied,
      );
    });
  });

  group('첫 안내', () {
    test('안내를 본 적 없으면 처음 묻기', () {
      expect(_kind(), ReminderPromptKind.first);
    });

    test('기기 권한이 이미 허용돼 있어도 리마인더를 켤지는 묻는다', () {
      expect(
        _kind(permission: NotificationPermissionState.granted),
        ReminderPromptKind.first,
      );
    });

    test('기기 알림이 거부돼 있어도 처음 묻기는 한 번 띄운다', () {
      // 예전 버전이 앱 시작 때 맥락 없이 물어 거부한 사람도 기능을 알게 한다.
      expect(
        _kind(permission: NotificationPermissionState.denied),
        ReminderPromptKind.first,
      );
    });

    test('기기 알림이 거부된 채 이미 본 계정에는 다시 띄우지 않는다', () {
      expect(
        _kind(permission: NotificationPermissionState.denied, promptSeen: true),
        ReminderPromptKind.none,
      );
    });
  });

  group('나중에 고른 뒤 한 번 더', () {
    test('7일이 지나면 한 번 더 묻는다', () {
      expect(
        _kind(
          promptSeen: true,
          laterAt: _now.subtract(reminderPromptRetryAfter),
        ),
        ReminderPromptKind.retry,
      );
    });

    test('7일이 안 됐으면 묻지 않는다', () {
      expect(
        _kind(
          promptSeen: true,
          laterAt: _now.subtract(const Duration(days: 6, hours: 23)),
        ),
        ReminderPromptKind.none,
      );
    });

    test('한 번 더 물은 뒤로는 묻지 않는다', () {
      expect(
        _kind(
          promptSeen: true,
          laterAt: _now.subtract(const Duration(days: 30)),
          retried: true,
        ),
        ReminderPromptKind.none,
      );
    });

    test('"나중에" 기록이 없는 계정(이 기능 전에 본 계정)은 다시 묻지 않는다', () {
      expect(_kind(promptSeen: true), ReminderPromptKind.none);
    });

    test('기기 알림이 거부돼 있으면 7일이 지나도 띄우지 않는다', () {
      expect(
        _kind(
          permission: NotificationPermissionState.denied,
          promptSeen: true,
          laterAt: _now.subtract(const Duration(days: 30)),
        ),
        ReminderPromptKind.none,
      );
    });
  });

  group('리마인더를 켠 계정의 다른 기기', () {
    test('이 기기는 아직 안 물었으면 이 기기용 안내', () {
      expect(
        _kind(reminderEnabled: true, promptSeen: true),
        ReminderPromptKind.thisDevice,
      );
    });

    test('이 기기에서 이미 안내했으면 다시 띄우지 않는다', () {
      expect(
        _kind(reminderEnabled: true, promptSeen: true, thisDeviceAsked: true),
        ReminderPromptKind.none,
      );
    });

    test('이 기기가 이미 허용됐거나 거부했으면 띄우지 않는다', () {
      expect(
        _kind(
          reminderEnabled: true,
          permission: NotificationPermissionState.granted,
        ),
        ReminderPromptKind.none,
      );
      expect(
        _kind(
          reminderEnabled: true,
          permission: NotificationPermissionState.denied,
        ),
        ReminderPromptKind.none,
      );
    });
  });

  group('안내 창', () {
    Future<void> pumpDialog(
      WidgetTester tester,
      ReminderPromptKind kind,
      ValueChanged<bool> onAnswer,
    ) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: ReminderPromptDialog(kind: kind, onAnswer: onAnswer),
          ),
        ),
      );
    }

    testWidgets('360폭·글자 1.3배에서 넘치지 않고 버튼이 답을 넘긴다',
        (tester) async {
      final answers = <bool>[];
      await pumpDialog(tester, ReminderPromptKind.first, answers.add);
      expect(tester.takeException(), isNull);
      // 제목은 keepAll 로 줄바꿈 표시가 들어가 읽기 이름으로 찾는다.
      expect(find.bySemanticsLabel('하루 기록 리마인더'), findsOneWidget);
      // 불꽃이 말풍선은 제목 위에 있다.
      final bubble = find.bySemanticsLabel(ReminderPromptDialog.bubbleText);
      expect(bubble, findsOneWidget);
      expect(
        tester.getRect(bubble).bottom,
        lessThan(
          tester.getRect(find.bySemanticsLabel('하루 기록 리마인더')).top,
        ),
      );

      await tester.tap(find.bySemanticsLabel('알림 받기'));
      await tester.tap(find.bySemanticsLabel('나중에'));
      expect(answers, [true, false]);
    });

    testWidgets('이 기기용 안내는 문구가 다르다', (tester) async {
      await pumpDialog(tester, ReminderPromptKind.thisDevice, (_) {});
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('이 기기도 알림받기'), findsOneWidget);
      expect(
        find.bySemanticsLabel(ReminderPromptDialog.bubbleText),
        findsOneWidget,
      );
    });
  });

  group('기기 설정에서 돌아옴', () {
    void go(WidgetTester tester, List<AppLifecycleState> states) {
      for (final s in states) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    testWidgets('설정이 열리기 전 비활성 깜빡임은 돌아온 것으로 보지 않는다', (tester) async {
      go(tester, [AppLifecycleState.resumed]);
      final watcher = AppReturnWatcher();
      addTearDown(watcher.dispose);
      var back = false;
      unawaited(watcher.returned.then((_) => back = true));

      go(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tester.pump();
      expect(back, isFalse);

      // 기기 설정으로 갔다가 돌아온다.
      go(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump();
      expect(back, isTrue);
    });
  });
}
