import 'dart:async';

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
/// [body] 는 설명 아래에 붙는 추가 내용(예: 약관 링크).
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  Widget? body,
  required String confirmLabel,
  String cancelLabel = '취소',
  bool destructive = false,
  bool barrierDismissible = true,
}) async {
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
              : AppDialogActionVariant.primary,
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 버튼 모양. 취소는 [neutral], 일반 동작은 [primary], 되돌릴 수 없는 동작은 [danger].
/// [primary] 의 면은 화면 주 버튼(`AppButtonStyles.primaryCta`)과 같은 밤색
/// ([AppColors.flameNight])이고, 꺼짐은 밤색 40%([AppColors.flameNight40])다.
enum AppDialogActionVariant { primary, neutral, danger }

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
                    _DialogText(title: title, message: message),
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

/// 대화창의 제목과 설명.
class _DialogText extends StatelessWidget {
  const _DialogText({
    required this.title,
    this.message,
    this.messageWeight = AppFontWeight.medium,
  });

  final String title;
  final String? message;
  final FontWeight messageWeight;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              fontWeight: messageWeight,
              height: AppLineHeight.relaxed,
            ),
          ),
        ],
      ],
    );
  }
}

/// [AppPagedDialog]의 한 장.
class AppDialogPage {
  const AppDialogPage({
    required this.picture,
    required this.title,
    required this.message,
  });

  /// 창 위와 양옆 끝까지 채우는 그림.
  final Widget picture;
  final String title;
  final String message;
}

/// 그림을 옆으로 넘겨 보는 대화창. 기능의 사용 순서를 짧게 알릴 때 쓴다.
///
/// 그림은 [AppDialog]와 달리 창 가장자리까지 채우고, 창 바깥 여백은 화면 좌우
/// 여백과 같은 20이다. 밀거나 버튼으로 넘기며 저절로 넘어가지 않는다. 글이 가장
/// 긴 장에 맞춰 높이를 잡아, 넘겨도 버튼 자리가 움직이지 않는다.
///
/// [actions]는 보고 있는 장의 버튼이다(왼쪽부터 1개 또는 2개, [AppDialog.actions]와
/// 같다). `goTo`로 다른 장을 연다. 넘어가는 동안의 누름은 받지 않는다: 같은 자리의
/// 버튼이 "다음"에서 닫는 버튼으로 바뀌므로, 두 번 누른 손가락이 창을 닫지 않게 한다.
class AppPagedDialog extends StatefulWidget {
  const AppPagedDialog({
    super.key,
    required this.pages,
    required this.pictureAspectRatio,
    required this.actions,
  });

  final List<AppDialogPage> pages;
  final double pictureAspectRatio;
  final List<AppDialogAction> Function(int index, ValueChanged<int> goTo)
  actions;

  @override
  State<AppPagedDialog> createState() => _AppPagedDialogState();
}

class _AppPagedDialogState extends State<AppPagedDialog> {
  final PageController _controller = PageController();
  int _index = 0;
  bool _moving = false;
  Timer? _jumpLock;

  @override
  void dispose() {
    _jumpLock?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (_moving || index == _index) return;
    if (index < 0 || index >= widget.pages.length) return;
    _moving = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // 바로 바뀌어도 두 번 누른 손가락은 같은 시간만큼 막는다.
      _controller.jumpToPage(index);
      _jumpLock = Timer(AppMotion.dialogPage, () => _moving = false);
      return;
    }
    _controller
        .animateToPage(
          index,
          duration: AppMotion.dialogPage,
          curve: AppMotion.settle,
        )
        .whenComplete(() => _moving = false);
  }

  /// 그림 아래(점·글)를 밀어도 넘어간다.
  void _onTextSwiped(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity == 0) return;
    _goTo(velocity < 0 ? _index + 1 : _index - 1);
  }

  /// 장마다의 버튼 글자. 나란히 놓을지 쌓을지를 모든 장에 똑같이 정한다.
  List<List<String>> get _labelsByPage => [
    for (var i = 0; i < widget.pages.length; i++)
      [for (final action in widget.actions(i, _goTo)) action.label],
  ];

  List<AppDialogAction> get _actions => [
    for (final action in widget.actions(_index, _goTo))
      AppDialogAction(
        label: action.label,
        variant: action.variant,
        busy: action.busy,
        onPressed: action.onPressed == null
            ? null
            : () {
                if (!_moving) action.onPressed!();
              },
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    return Dialog(
      backgroundColor: AppColors.bgSurface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      // 그림을 둥근 모서리에 맞춰 자른다.
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppSizes.pagedDialogMaxWidth,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 화면이 낮거나 글자를 키워도 버튼은 늘 보이도록 위쪽만 스크롤한다.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: widget.pictureAspectRatio,
                      child: PageView(
                        controller: _controller,
                        // 끝에서 더 당겨지면 그림 옆으로 창의 흰 면이 드러난다.
                        physics: const ClampingScrollPhysics(),
                        onPageChanged: (index) =>
                            setState(() => _index = index),
                        children: [for (final page in pages) page.picture],
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onHorizontalDragEnd: _onTextSwiped,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: AppSpacing.sm),
                          _PageDots(count: pages.length, index: _index),
                          const SizedBox(height: AppSpacing.md),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xl,
                            ),
                            child: _PagedText(
                              controller: _controller,
                              pages: pages,
                              index: _index,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.lg,
              ),
              child: _ActionBar(
                actions: _actions,
                labelsByPage: _labelsByPage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$count장 중 ${index + 1}장',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: AppSizes.dialogPageDot),
            Container(
              width: AppSizes.dialogPageDot,
              height: AppSizes.dialogPageDot,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == index
                    ? AppColors.flameNight
                    : AppColors.dialogPageDot,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 모든 장의 글을 겹쳐 두고 보고 있는 장만 보인다. 가장 긴 글이 높이를 정한다.
/// 그림이 넘어가는 만큼 앞 글이 옅어지고, 절반을 지나면 다음 글이 짙어진다.
class _PagedText extends StatelessWidget {
  const _PagedText({
    required this.controller,
    required this.pages,
    required this.index,
  });

  final PageController controller;
  final List<AppDialogPage> pages;
  final int index;

  double get _position =>
      controller.hasClients && controller.position.hasContentDimensions
      ? controller.page ?? index.toDouble()
      : index.toDouble();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Stack(
        children: [
          for (var i = 0; i < pages.length; i++)
            ExcludeSemantics(
              excluding: i != index,
              child: Opacity(
                opacity: (1 - 2 * (_position - i).abs()).clamp(0.0, 1.0),
                child: _DialogText(
                  title: pages[i].title,
                  message: pages[i].message,
                  messageWeight: AppFontWeight.semibold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.actions, this.labelsByPage});

  final List<AppDialogAction> actions;

  /// 여러 장짜리 창의 장별 버튼 글자. 한 장이라도 나란히 안 들어가면 모든 장에서
  /// 쌓는다. 비우면 [actions]만 본다.
  final List<List<String>>? labelsByPage;

  static const TextStyle _labelStyle = TextStyle(
    fontSize: AppFontSize.body,
    fontWeight: AppFontWeight.bold,
  );
  static const double _gap = AppSpacing.xs;
  static const double _hPadding = AppSpacing.md;

  bool _fitsSideBySide(
    BuildContext context,
    List<String> labels,
    double maxWidth,
  ) {
    if (labels.length < 2) return true;
    final slot = (maxWidth - _gap * (labels.length - 1)) / labels.length;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return labels.every((label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: _labelStyle),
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
    final labelsByPage =
        this.labelsByPage ?? [[for (final action in actions) action.label]];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (labelsByPage.every(
          (labels) => _fitsSideBySide(context, labels, constraints.maxWidth),
        )) {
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
    // 주 동작의 비활성은 화면 주요 버튼(테마)과 같은 밤색 40%다. 회색으로 두면
    // 옆의 취소 버튼과 똑같아 보여 어느 쪽이 주 동작인지 사라진다.
    // 처리 중은 비활성이 아니다: 꺼진 색을 켜진 색과 같게 두어 모양을 유지한다.
    final (Color disabledBg, Color disabledFg) = action.busy
        ? (bg, fg)
        : switch (action.variant) {
            AppDialogActionVariant.primary => (
              AppColors.flameNight40,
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
