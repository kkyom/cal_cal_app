import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'keep_all.dart';

/// 확인 창. "취소"면 false, 동작 버튼이면 true, 바깥 탭·뒤로 가기도 false.
///
/// ```dart
/// if (await showConfirmDialog(context,
///     title: '식사 삭제', message: '삭제하면 되돌릴 수 없어요.',
///     confirmLabel: '삭제', destructive: true)) { ... }
/// ```
///
/// [destructive] 는 삭제·탈퇴처럼 되돌릴 수 없는 동작에만 켠다.
/// [night] 는 동작 버튼 면을 웰컴 "로그인하기"와 같은 밤색으로 한다
/// (웰컴에서 여는 서비스 이용 동의 창에만). [destructive] 와 함께 켜지 않는다.
/// [body] 는 설명 아래에 붙는 추가 내용(예: 약관 링크).
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  Widget? body,
  required String confirmLabel,
  String cancelLabel = '취소',
  bool destructive = false,
  bool night = false,
  bool barrierDismissible = true,
}) async {
  assert(!(destructive && night), 'destructive 와 night 는 함께 쓰지 않는다');
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) => AppDialog(
      title: title,
      message: message,
      content: body,
      actions: [
        AppDialogAction(
          label: cancelLabel,
          variant: AppDialogActionVariant.neutral,
          onPressed: () => Navigator.pop(ctx, false),
        ),
        AppDialogAction(
          label: confirmLabel,
          variant: destructive
              ? AppDialogActionVariant.danger
              : night
              ? AppDialogActionVariant.primaryNight
              : AppDialogActionVariant.primary,
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 버튼 모양. 취소는 [neutral], 일반 동작은 [primary], 되돌릴 수 없는 동작은 [danger].
/// [primaryNight] 는 [primary] 에서 면만 대시보드 카드 밤색([AppColors.flameNight])이다.
/// 웰컴 "로그인하기"(`AppButtonStyles.primaryCtaNight`)에서 이어지는 서비스 이용 동의
/// 창에만 쓴다. 꺼짐은 [primary] 와 같은 옅은 남색이다.
enum AppDialogActionVariant { primary, primaryNight, neutral, danger }

/// 대화창 버튼 하나. 위젯이 아니라 값으로 받아야 문구 폭을 재서
/// 가로/세로 배치를 고를 수 있다.
class AppDialogAction {
  const AppDialogAction({
    required this.label,
    required this.onPressed,
    this.variant = AppDialogActionVariant.primary,
    this.busy = false,
  });

  final String label;

  /// null 이면 비활성(예: 입력이 비었을 때 저장).
  final VoidCallback? onPressed;
  final AppDialogActionVariant variant;

  /// 처리 중(대화창 안에서 저장하는 동안). 누름만 막고 글자·색은 그대로 둔다
  /// (`AppButtonStyles.primaryCtaBusy`와 같은 까닭: 옅게 바꾸면 "안 눌렸나" 하고
  /// 다시 누른다). 스피너는 두지 않는다. 처리 중에 창이 닫히지 않게 하는 것
  /// (취소 버튼도 `busy`, `PopScope`, `barrierDismissible: false`)은 띄운 쪽이 한다.
  final bool busy;
}

/// 확인 창의 겉모양. 본문에 입력창이 들어가는 창(이름·닉네임 변경)이나 버튼이
/// 하나뿐인 안내 창도 이것으로 같은 모양을 쓴다.
///
/// ```dart
/// showDialog<String>(context: context, builder: (ctx) => AppDialog(
///   title: '이름 변경', content: AppTextField(...),
///   actions: [AppDialogAction(label: '취소', variant: AppDialogActionVariant.neutral, onPressed: ...),
///             AppDialogAction(label: '저장', onPressed: ...)]));
/// ```
///
/// [actions] 는 왼쪽(취소)부터 넣는다. 버튼 문구가 반폭에 한 줄로 들어가지
/// 않으면 세로로 쌓고, 이때는 동작 버튼이 위·취소가 아래로 온다.
///
/// [header] 는 제목 위에 두는 그림(예: 알림 안내의 불꽃이와 말풍선).
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.header,
    required this.title,
    this.message,
    this.content,
    required this.actions,
  });

  final Widget? header;
  final String title;
  final String? message;
  final Widget? content;

  /// 1개 또는 2개.
  final List<AppDialogAction> actions;

  @override
  Widget build(BuildContext context) {
    assert(actions.isNotEmpty && actions.length <= 2);
    final header = this.header;
    final message = this.message;
    final content = this.content;
    return Dialog(
      backgroundColor: AppColors.bgSurface,
      // M3 기본값의 그림자·표면 틴트를 끈다(플랫).
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.xl,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 글자를 키우거나 설명이 길어도 버튼은 늘 보이도록 위쪽만 스크롤한다.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (header != null) ...[
                      header,
                      const SizedBox(height: AppSpacing.md),
                    ],
                    Semantics(
                      header: true,
                      child: Text(
                        keepAll(title),
                        semanticsLabel: title,
                        style: AppTextStyles.headline.copyWith(
                          color: AppColors.textStrong,
                          height: AppLineHeight.normal,
                        ),
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        keepAll(message),
                        semanticsLabel: message,
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textSecondary,
                          height: AppLineHeight.relaxed,
                        ),
                      ),
                    ],
                    if (content != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      content,
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            _ActionBar(actions: actions),
          ],
        ),
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.actions});

  final List<AppDialogAction> actions;

  static const TextStyle _labelStyle = TextStyle(
    fontSize: AppFontSize.body,
    fontWeight: AppFontWeight.bold,
  );
  static const double _gap = AppSpacing.xs;
  static const double _hPadding = AppSpacing.md;

  bool _fitsSideBySide(BuildContext context, double maxWidth) {
    final slot = (maxWidth - _gap * (actions.length - 1)) / actions.length;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return actions.every((a) {
      final painter = TextPainter(
        text: TextSpan(text: a.label, style: _labelStyle),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width + _hPadding * 2 <= slot;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (actions.length == 1 ||
            _fitsSideBySide(context, constraints.maxWidth)) {
          return Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                Expanded(child: _ActionButton(action: actions[i])),
              ],
            ],
          );
        }
        // 세로로 쌓을 때는 손이 먼저 닿는 위쪽에 동작 버튼을 둔다.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = actions.length - 1; i >= 0; i--) ...[
              if (i < actions.length - 1) const SizedBox(height: _gap),
              _ActionButton(action: actions[i]),
            ],
          ],
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.action});

  final AppDialogAction action;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (action.variant) {
      AppDialogActionVariant.primary => (
        AppColors.brandPrimary,
        AppColors.textOnDark,
      ),
      AppDialogActionVariant.primaryNight => (
        AppColors.flameNight,
        AppColors.textOnDark,
      ),
      AppDialogActionVariant.neutral => (
        AppColors.bgNeutralButton,
        AppColors.textPrimary,
      ),
      AppDialogActionVariant.danger => (
        AppColors.dangerFill,
        AppColors.textOnDark,
      ),
    };
    // 주 동작의 비활성은 화면 주요 버튼(테마)과 같은 옅은 남색이다. 회색으로 두면
    // 옆의 취소 버튼과 똑같아 보여 어느 쪽이 주 동작인지 사라진다.
    // 처리 중은 비활성이 아니다: 꺼진 색을 켜진 색과 같게 두어 모양을 유지한다.
    final (Color disabledBg, Color disabledFg) = action.busy
        ? (bg, fg)
        : switch (action.variant) {
            AppDialogActionVariant.primary ||
            AppDialogActionVariant.primaryNight => (
              AppColors.brandPrimary40,
              AppColors.textOnDark,
            ),
            _ => (AppColors.bgNeutralButton, AppColors.textDisabled),
          };
    return FilledButton(
      onPressed: action.busy ? null : action.onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: disabledBg,
        disabledForegroundColor: disabledFg,
        minimumSize: const Size.fromHeight(AppSizes.minTouch),
        padding: const EdgeInsets.symmetric(horizontal: _ActionBar._hPadding),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        textStyle: _ActionBar._labelStyle,
      ),
      child: Text(
        keepAll(action.label),
        semanticsLabel: action.label,
        textAlign: TextAlign.center,
      ),
    );
  }
}
