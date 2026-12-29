import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_identity.dart';
import 'firestore_service.dart';
import 'home_widget_service.dart';
import 'reminder_permission_screen.dart';
import 'widget_guide_art.dart';
import 'widgets/widgets.dart';

/// 위젯을 쓸 수 있는 가장 낮은 iOS. 위젯 확장(`CalCalWidget`)의
/// 최소 버전과 같아야 한다.
const int widgetGuideMinIosVersion = 17;

/// [iosVersion]의 홈 화면 편집 버튼에 맞는 둘째 장. 버튼은 17에서 '+', 18부터 '편집'
/// 메뉴, 27부터 붓 아이콘 메뉴다(27.2.1 실기기와 26.5 시뮬레이터에서 확인).
WidgetGuideScene widgetGuideAddScene(int iosVersion) => switch (iosVersion) {
  >= 27 => WidgetGuideScene.brushMenu,
  >= 18 => WidgetGuideScene.editMenu,
  _ => WidgetGuideScene.plusButton,
};

/// 안내를 띄우기 전에 기록한 날이 며칠이어야 하는지. 첫날에는 기록하는 법부터
/// 익히게 두고, 다시 온 사람에게 알린다(2026-12-29 사용자 결정).
const int widgetGuideMinRecordedDays = 2;

/// 이 기기가 위젯 안내를 볼 수 있는지. iOS가 아니거나 버전을 못 읽으면 아니다.
bool widgetGuideSupported(int? iosVersion) =>
    iosVersion != null && iosVersion >= widgetGuideMinIosVersion;

/// 오늘까지 기록한 날의 수. 앞날에 미리 넣어둔 기록은 세지 않는다.
int recordedDayCountUntil(Iterable<DateTime> recordedDays, DateTime now) =>
    recordedDays.where((day) => !day.isAfter(now)).length;

/// 기록 직후 위젯 안내를 띄울지. 기준은 `docs/DESIGN_RULES.md` 11절 "권한·메뉴".
///
/// [hasWidget]은 우리 위젯을 하나라도 추가했는지이고, 못 읽었으면 null이다. 이미
/// 쓰는 사람에게 소개하지 않도록 null이면 띄우지 않고 다음 기록 때 다시 본다.
bool shouldShowWidgetGuide({
  required bool seen,
  required int recordedDays,
  required int? iosVersion,
  required bool? hasWidget,
  required bool reminderPromptShownToday,
}) =>
    !seen &&
    recordedDays >= widgetGuideMinRecordedDays &&
    widgetGuideSupported(iosVersion) &&
    hasWidget == false &&
    !reminderPromptShownToday;

/// 이 기기에서 안내를 봤는지. 계정(사용자 문서)에도 남기지만, 계정을 바꿔도 같은
/// 기기에서 두 번 보이지 않게 기기에도 남긴다.
const String _deviceSeenKey = 'widgetGuide.seen';

bool _guideInFlight = false;

/// 음식을 기록한 직후 부른다. 조건이 맞으면 위젯 안내를 한 번만 띄운다.
///
/// [isHomeShowing]은 홈이 보이고 그 위에 다른 창이 없는지다. 기기 상태를 읽는
/// 동안 화면이 바뀔 수 있어 띄우기 바로 전에 다시 묻는다.
Future<void> maybeShowWidgetGuide(
  BuildContext context, {
  required bool Function() isHomeShowing,
}) async {
  if (_guideInFlight) return;
  _guideInFlight = true;
  try {
    // 대부분의 기록은 여기서 끝난다. 기기 상태를 읽을 필요도 없다.
    if (FirestoreService.loadWidgetGuideSeen()) return;
    final now = DateTime.now();
    final days = recordedDayCountUntil(FirestoreService.recordedDays(), now);
    if (days < widgetGuideMinRecordedDays || !isHomeShowing()) return;

    final int? iosVersion;
    final bool show;
    try {
      final prefs = await SharedPreferences.getInstance();
      iosVersion = await HomeWidgetService.iosMajorVersion();
      show = shouldShowWidgetGuide(
        seen: prefs.getBool(_deviceSeenKey) ?? false,
        recordedDays: days,
        iosVersion: iosVersion,
        hasWidget: widgetGuideSupported(iosVersion)
            ? await HomeWidgetService.hasInstalledWidget()
            : null,
        reminderPromptShownToday: reminderPromptShownOn(prefs, now),
      );
    } catch (e) {
      debugPrint('위젯 안내: 기기 상태를 읽지 못해 건너뜀: $e');
      return;
    }
    if (!show || !context.mounted || !isHomeShowing()) return;
    await showWidgetGuide(context, iosVersion: iosVersion!);
  } finally {
    _guideInFlight = false;
  }
}

/// 위젯 안내 창을 연다. 기록 직후([maybeShowWidgetGuide])와 설정의 "위젯
/// 추가 방법"이 같은 창을 쓴다. [closeLabel]은 첫 장에서 창을 닫는 버튼이다.
///
/// 어디서 열었든 본 것으로 남긴다. 다시 안 뜨는 게 중요하므로 띄우기 전에
/// 남기고, 저장 실패는 무시한다.
Future<void> showWidgetGuide(
  BuildContext context, {
  required int iosVersion,
  String closeLabel = '나중에',
}) {
  _markSeen();
  return showDialog<void>(
    context: context,
    builder: (ctx) => WidgetGuideDialog(
      iosVersion: iosVersion,
      closeLabel: closeLabel,
      onClose: () => Navigator.pop(ctx),
    ),
  );
}

Future<void> _markSeen() async {
  try {
    final account = FirestoreService.markWidgetGuideSeen();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_deviceSeenKey, true);
    await account;
  } catch (e) {
    debugPrint('위젯 안내 표시 저장 실패(무시): $e');
  }
}

/// 위젯을 소개하고 추가하는 법을 네 장으로 알리는 창(Figma 62절 762:133). 앞의 셋은
/// 홈 화면이고 마지막은 잠금 화면이다(64절 788:852).
/// 위젯은 앱이 대신 추가할 수 없어 사용자가 할 순서를 보여준다.
class WidgetGuideDialog extends StatelessWidget {
  const WidgetGuideDialog({
    super.key,
    required this.iosVersion,
    required this.closeLabel,
    required this.onClose,
  });

  final int iosVersion;
  final String closeLabel;
  final VoidCallback onClose;

  static const int _lastPage = 3;

  @override
  Widget build(BuildContext context) {
    final addScene = widgetGuideAddScene(iosVersion);
    // 설명은 짧은 두 문장을 한 줄에 하나씩 보인다(DESIGN_RULES 8절 줄바꿈 예외).
    return AppPagedDialog(
      pictureAspectRatio: WidgetGuideArt.aspectRatio,
      pages: [
        const AppDialogPage(
          picture: WidgetGuideArt(WidgetGuideScene.widgets),
          title: '홈 화면에 불꽃이 두기',
          message: '네 가지 중에 골라보세요.\n홈 화면에서 바로 보고 기록해요.',
        ),
        AppDialogPage(
          picture: WidgetGuideArt(addScene),
          title: '빈 곳을 길게 눌러요',
          message: switch (addScene) {
            WidgetGuideScene.brushMenu =>
              "왼쪽 위에 붓 버튼이 나타나요.\n눌러서 '위젯 추가'를 골라주세요.",
            WidgetGuideScene.editMenu => "왼쪽 위에 '편집'이 나타나요.\n'위젯 추가'를 골라주세요.",
            _ => "왼쪽 위에 '+' 버튼이 나타나요.\n그 버튼을 눌러주세요.",
          },
        ),
        const AppDialogPage(
          picture: WidgetGuideArt(WidgetGuideScene.gallery),
          title: "'$appName'을 찾아요",
          message: '검색하면 위젯이 나와요.\n마음에 드는 걸 추가해주세요.',
        ),
        const AppDialogPage(
          picture: WidgetGuideArt(WidgetGuideScene.lockScreen),
          title: '잠금 화면에도 둘 수 있어요',
          message: "길게 눌러 '사용자화'로 들어가요.\n'위젯 추가'에서 '$appName'을 찾아요.",
        ),
      ],
      actions: (index, goTo) => [
        AppDialogAction(
          label: index == 0 ? closeLabel : '이전',
          variant: AppDialogActionVariant.neutral,
          onPressed: index == 0 ? onClose : () => goTo(index - 1),
        ),
        AppDialogAction(
          label: switch (index) {
            0 => '방법 보기',
            _lastPage => '확인했어요',
            _ => '다음',
          },
          onPressed: index == _lastPage ? onClose : () => goTo(index + 1),
        ),
      ],
    );
  }
}
