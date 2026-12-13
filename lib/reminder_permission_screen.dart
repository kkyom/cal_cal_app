import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firestore_service.dart';
import 'flame_status.dart';
import 'notification_permission.dart';
import 'push_notification_service.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 기록 직후 하루 기록 리마인더 안내를 띄울지, 띄운다면 어떤 안내인지.
enum ReminderPromptKind {
  none,

  /// 처음 묻기(계정당 한 번).
  first,

  /// 처음에 "나중에"를 고른 계정에 [reminderPromptRetryAfter] 뒤 한 번 더 묻기.
  retry,

  /// 리마인더는 켜 둔 계정인데 이 기기는 아직 권한을 묻지 않았다
  /// (앱을 다시 깔았거나 새 기기). 이 기기에서 한 번만 묻는다.
  thisDevice,
}

/// 첫 안내에서 "나중에"를 고른 뒤 다시 묻기까지 기다리는 기간.
const Duration reminderPromptRetryAfter = Duration(days: 7);

/// 기록 직후 안내를 정한다. 기준은 `docs/DESIGN_RULES.md` 11절 "권한·메뉴".
///
/// 이 기기에서 알림을 이미 거부했어도 처음 묻기는 계정당 한 번 띄운다. 예전
/// 버전은 앱을 켜자마자 맥락 없이 OS 창을 띄웠어서, 그때 거부한 사람은 이
/// 기능을 모른다. 그 뒤로는(7일 뒤 다시 묻기) 띄우지 않고 알림 설정 화면이
/// 거부 상태를 알린다.
ReminderPromptKind reminderPromptKindFor({
  required NotificationPermissionState permission,
  required bool reminderEnabled,
  required bool promptSeen,
  required DateTime? laterAt,
  required bool retried,
  required bool thisDeviceAsked,
  required DateTime now,
}) {
  if (reminderEnabled) {
    return permission == NotificationPermissionState.notAsked &&
            !thisDeviceAsked
        ? ReminderPromptKind.thisDevice
        : ReminderPromptKind.none;
  }
  if (!promptSeen) return ReminderPromptKind.first;
  if (permission == NotificationPermissionState.denied) {
    return ReminderPromptKind.none;
  }
  if (laterAt != null &&
      !retried &&
      now.difference(laterAt) >= reminderPromptRetryAfter) {
    return ReminderPromptKind.retry;
  }
  return ReminderPromptKind.none;
}

/// [ReminderPromptKind.thisDevice]를 이 기기에서 이미 띄웠는지. 권한은 기기에
/// 붙으므로 계정이 아니라 기기에 남긴다(앱을 지우면 같이 지워진다).
const String _thisDeviceAskedKey = 'reminderPrompt.thisDeviceAsked';

/// 식단을 기록한 직후 부른다. 필요하면 하루 기록 리마인더를 받을지 묻고,
/// "알림 받기"를 고르면 그 자리에서 OS 알림 권한을 요청해 켠다. 이미 거부한
/// 기기는 OS 창을 다시 띄울 수 없어 기기 설정으로 보내고, 돌아왔을 때
/// 허용됐으면 켠다.
Future<void> maybeShowReminderPrompt(BuildContext context) async {
  // 기기 상태를 읽는 사이 기록을 또 하면 안내가 두 번 뜰 수 있어 하나만 돌린다.
  if (_promptInFlight) return;
  _promptInFlight = true;
  try {
    await _maybeShowReminderPrompt(context);
  } finally {
    _promptInFlight = false;
  }
}

bool _promptInFlight = false;

Future<void> _maybeShowReminderPrompt(BuildContext context) async {
  final reminderEnabled = FirestoreService.loadDailyReminderEnabled();
  final promptSeen = FirestoreService.loadReminderPromptSeen();
  final laterAt = FirestoreService.loadReminderPromptLaterAt();
  final retried = FirestoreService.loadReminderPromptRetried();
  // 대부분의 기록은 여기서 끝난다. 기기 상태를 읽을 필요도 없다.
  if (!reminderEnabled && promptSeen && (laterAt == null || retried)) return;

  final NotificationPermissionState permission;
  final SharedPreferences prefs;
  try {
    permission = await NotificationPermission.check();
    prefs = await SharedPreferences.getInstance();
  } catch (e) {
    debugPrint('리마인더 안내: 기기 상태를 읽지 못해 건너뜀: $e');
    return;
  }
  final kind = reminderPromptKindFor(
    permission: permission,
    reminderEnabled: reminderEnabled,
    promptSeen: promptSeen,
    laterAt: laterAt,
    retried: retried,
    thisDeviceAsked: prefs.getBool(_thisDeviceAskedKey) ?? false,
    now: DateTime.now(),
  );
  if (kind == ReminderPromptKind.none || !context.mounted) return;

  // 다시 안 뜨는 게 중요하므로 띄우기 전에 표시해 둔다. 저장 실패는 무시한다
  // (최악의 경우 다음 기록 때 한 번 더 물어볼 뿐이다).
  void ignore(Object e) => debugPrint('리마인더 안내 표시 저장 실패(무시): $e');
  switch (kind) {
    case ReminderPromptKind.first:
      FirestoreService.markReminderPromptSeen().catchError(ignore);
    case ReminderPromptKind.retry:
      FirestoreService.markReminderPromptRetried().catchError(ignore);
    case ReminderPromptKind.thisDevice:
      prefs.setBool(_thisDeviceAskedKey, true).catchError((Object e) {
        ignore(e);
        return false;
      });
    case ReminderPromptKind.none:
      return;
  }

  final toaster = AppToaster.of(context);
  final wants = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => ReminderPromptDialog(
      kind: kind,
      onAnswer: (yes) => Navigator.pop(ctx, yes),
    ),
  );
  if (wants != true) {
    if (kind == ReminderPromptKind.first) {
      FirestoreService.saveReminderPromptLaterAt(DateTime.now());
    }
    return;
  }

  final bool granted;
  switch (permission) {
    case NotificationPermissionState.granted:
      granted = true;
    case NotificationPermissionState.notAsked:
      granted = await NotificationPermission.request();
    case NotificationPermissionState.denied:
      if (!context.mounted) return;
      granted = await showNotificationSettingsGuide(context);
  }
  final onlyThisDevice = kind == ReminderPromptKind.thisDevice;
  if (!granted) {
    toaster.show(
      onlyThisDevice
          ? '알림을 허용하지 않아서 이 기기에서는 받지 않아요'
          : '알림을 허용하지 않아서 켜지 않았어요. 설정에서 다시 켤 수 있어요',
    );
    return;
  }
  if (!onlyThisDevice) FirestoreService.saveDailyReminderEnabled(true);
  toaster.show(
    onlyThisDevice ? '이 기기에서도 알림을 받아요' : '하루 기록 리마인더를 켰어요',
    kind: AppToastKind.success,
  );
  // iOS 는 APNs 토큰을 몇 초 기다리므로 기다리지 않는다.
  unawaited(
    PushNotificationService.register().catchError((Object e) {
      debugPrint('리마인더 토큰 등록 실패: $e');
      return false;
    }),
  );
}

/// 기록 직후 리마인더 안내 창. "알림 받기"면 true, "나중에"면 false.
///
/// 위에 불꽃이가 반말 말풍선으로 묻고, 제목·설명은 대화창 문구라 해요체다
/// (`docs/DESIGN_RULES.md` 8절: 반말은 불꽃이 말풍선에만).
class ReminderPromptDialog extends StatelessWidget {
  const ReminderPromptDialog({
    super.key,
    required this.kind,
    required this.onAnswer,
  });

  final ReminderPromptKind kind;
  final ValueChanged<bool> onAnswer;

  /// 불꽃이 말풍선. 안내 종류와 관계없이 같다.
  static const String bubbleText = '저녁에 내가 챙겨줄까?';

  @override
  Widget build(BuildContext context) {
    final onlyThisDevice = kind == ReminderPromptKind.thisDevice;
    return AppDialog(
      header: const _FlameSays(bubbleText),
      // 설명은 짧은 두 문장을 한 줄에 하나씩 보인다(DESIGN_RULES 8절 줄바꿈 예외).
      title: onlyThisDevice ? '이 기기도 알림받기' : '하루 기록 리마인더',
      message: onlyThisDevice
          ? '다른 기기에서는 알림을 받아요.\n이 기기에서도 받을까요?'
          : '저녁 8시에 알려드려요.\n알림 설정에서 언제든 끌 수 있어요.',
      actions: [
        AppDialogAction(
          label: '나중에',
          variant: AppDialogActionVariant.neutral,
          onPressed: () => onAnswer(false),
        ),
        AppDialogAction(
          label: '알림 받기',
          onPressed: () => onAnswer(true),
        ),
      ],
    );
  }
}

/// 불꽃이와 그 오른쪽 말풍선. 웃는 모양(growing, 런치 화면과 같은 얼굴)이라
/// 흰 소품이 없어 흰 대화창 위에 그대로 놓인다.
///
/// 불꽃이 그림은 커질 자리를 위에 비워 둬 얼굴이 상자 아래쪽에 있다. 말풍선을
/// 아래에 맞춰야 꼬리가 얼굴을 가리킨다.
class _FlameSays extends StatelessWidget {
  const _FlameSays(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const FlameMascot(
          state: FlameState.growing,
          height: AppSizes.dialogMascotHeight,
        ),
        const SizedBox(width: AppSpacing.xxs),
        Flexible(child: _LightBubble(text)),
      ],
    );
  }
}

/// 흰 면 위 말풍선. 꼬리가 왼쪽(불꽃이)을 가리킨다. 대시보드의 `FlameBubble`은
/// 남색 카드 전용 색이라 흰 대화창에는 이것을 쓴다(바탕 `bgBubbleLight`).
class _LightBubble extends StatelessWidget {
  const _LightBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _LightBubblePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.bubbleTailHeight + AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
          AppSpacing.xs,
        ),
        child: Text(
          keepAll(text),
          semanticsLabel: text,
          style: AppTextStyles.small.copyWith(
            color: AppColors.textPrimary,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
      ),
    );
  }
}

class _LightBubblePainter extends CustomPainter {
  const _LightBubblePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const r = AppRadius.lg;
    const tw = AppSizes.bubbleTailWidth;
    const th = AppSizes.bubbleTailHeight;
    final cy = size.height / 2;
    final body = Path()
      ..addRRect(
        RRect.fromLTRBR(th, 0, size.width, size.height, const Radius.circular(r)),
      );
    // 꼬리는 몸통에 1px 겹쳐 그려 합친다.
    final tail = Path()
      ..moveTo(th + 1, cy - tw / 2)
      ..lineTo(0, cy)
      ..lineTo(th + 1, cy + tw / 2)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.union, body, tail),
      Paint()..color = AppColors.bgBubbleLight,
    );
  }

  @override
  bool shouldRepaint(_LightBubblePainter oldDelegate) => false;
}
