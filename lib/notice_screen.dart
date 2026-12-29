import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_identity.dart';
import 'flame_status.dart';
import 'legal_document.dart';
import 'legal_document_screen.dart';
import 'notice.dart';
import 'paywall_screen.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 공지사항 화면을 지금 화면 위에 연다(홈 머리줄의 벨).
Future<void> openNoticeScreen(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const NoticeScreen()));
}

/// 공지사항(Figma 36절 C, 502:2200). SNS 피드처럼 프로필 그림 + 이름 + 글을
/// 가는 선으로 나눠 쌓는다. 지금은 앱 공지만 담고, 커뮤니티·친구 소식이 붙으면
/// 같은 틀에 이름과 그림만 달라진다.
///
/// 화면을 열면 불러온 글을 모두 읽은 것으로 남긴다([NoticeService.markSeen]).
/// 그때 처음 보는 글에는 날짜 옆에 빨간 점을 한 번 보여 준다.
class NoticeScreen extends StatefulWidget {
  const NoticeScreen({
    super.key,
    @visibleForTesting this.load,
    @visibleForTesting this.lastSeenAt,
    @visibleForTesting this.markSeen,
    @visibleForTesting this.openLink,
  });

  /// 글을 읽는 함수. null이면 [NoticeService.load].
  final Future<List<Notice>> Function()? load;

  /// 마지막으로 본 시각. null이면 [NoticeService.lastSeenAt].
  final Future<DateTime?> Function()? lastSeenAt;

  /// 읽음으로 남기는 함수. null이면 [NoticeService.markSeen].
  final Future<void> Function(List<Notice> notices)? markSeen;

  /// 글자 버튼을 눌렀을 때. null이면 웹 주소나 앱 안 화면을 연다.
  final void Function(NoticeLink link)? openLink;

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  List<Notice>? _notices;
  Set<String> _newIds = const {};
  bool _failed = false;

  /// 펼친 글. 다시 누르면 접힌다.
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _loadFeed();
  }

  Future<void> _loadFeed() async {
    setState(() => _failed = false);
    try {
      final notices = await (widget.load ?? NoticeService.load)();
      DateTime? lastSeen;
      try {
        lastSeen = await (widget.lastSeenAt ?? NoticeService.lastSeenAt)();
      } catch (e) {
        debugPrint('공지 읽음 기록 조회 실패: $e');
      }
      if (!mounted) return;
      setState(() {
        _notices = notices;
        _newIds = NoticeService.newNoticeIds(notices, lastSeen);
      });
      await (widget.markSeen ?? NoticeService.markSeen)(notices);
    } catch (e) {
      debugPrint('공지 불러오기 실패: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _toggle(String id) {
    setState(() {
      if (!_expanded.remove(id)) _expanded.add(id);
    });
  }

  Future<void> _openLink(NoticeLink link) async {
    final custom = widget.openLink;
    if (custom != null) return custom(link);
    switch (link) {
      case NoticeWebLink(:final uri):
        var opened = false;
        try {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (e) {
          debugPrint('공지 링크 열기 실패: $e');
        }
        if (!opened && mounted) {
          showAppToast(context, '링크를 열지 못했어요', kind: AppToastKind.error);
        }
      case NoticeAppLink(:final target):
        switch (target) {
          case NoticeAppTarget.paywall:
            await openPaywall(context, from: PaywallFrom.notice);
          case NoticeAppTarget.terms:
            await openLegalDocument(context, LegalDocument.terms);
          case NoticeAppTarget.privacy:
            await openLegalDocument(context, LegalDocument.privacy);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 피드는 카드 없이 흰 면에 글을 바로 놓는다(Figma 36절 C).
      backgroundColor: AppColors.bgSurface,
      appBar: AppBar(
        backgroundColor: AppColors.bgSurface,
        title: const Text('공지사항'),
      ),
      body: ResponsiveContent(child: _body()),
    );
  }

  Widget _body() {
    if (_failed) {
      return _NoticeMessage(
        message: '공지를 불러오지 못했어요',
        action: OutlinedButton(
          onPressed: _loadFeed,
          child: const Text('다시 시도'),
        ),
      );
    }
    final notices = _notices;
    if (notices == null) return const _NoticeSkeleton();
    if (notices.isEmpty) {
      return const _NoticeMessage(message: '아직 공지가 없어요');
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        0,
        AppSpacing.screenHorizontal,
        AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: notices.length,
      separatorBuilder: (_, _) =>
          Container(height: 1, color: AppColors.divider),
      itemBuilder: (_, i) {
        final notice = notices[i];
        return NoticePost(
          notice: notice,
          isNew: _newIds.contains(notice.id),
          expanded: _expanded.contains(notice.id),
          onToggle: () => _toggle(notice.id),
          onOpenLink: _openLink,
        );
      },
    );
  }
}

/// 공지 글 하나. 본문이 [collapsedLines]줄을 넘으면 끝에 '더 보기'를 붙여
/// 접어 두고, 글을 누르면 그 자리에서 펼친다. 펼친 글은 '접기'가 붙고 다시
/// 누르면 접힌다. 짧은 글은 누를 수 없다.
class NoticePost extends StatelessWidget {
  const NoticePost({
    super.key,
    required this.notice,
    required this.isNew,
    required this.expanded,
    required this.onToggle,
    required this.onOpenLink,
  });

  final Notice notice;
  final bool isNew;
  final bool expanded;
  final VoidCallback onToggle;
  final void Function(NoticeLink link) onOpenLink;

  /// 접힌 글이 보여 주는 본문 줄 수.
  static const int collapsedLines = 3;

  static const String moreLabel = '더 보기';
  static const String foldLabel = '접기';

  /// 본문은 길게 읽는 글이라 앱 기본값(600)을 따르지 않는다.
  static TextStyle get _bodyStyle => AppTextStyles.small.copyWith(
    color: AppColors.textPrimary,
    fontWeight: AppFontWeight.medium,
    height: AppLineHeight.relaxed,
  );

  static TextStyle get _hintStyle => AppTextStyles.small.copyWith(
    color: AppColors.textSecondary,
    fontWeight: AppFontWeight.bold,
    height: AppLineHeight.relaxed,
  );

  /// `2026.12.19` 꼴.
  static String formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bodyWidth =
            constraints.maxWidth - AppSizes.noticeAvatar - AppSpacing.sm;
        final scaler = MediaQuery.textScalerOf(context);
        // 화면의 Text 와 같은 글꼴로 재야 줄 수가 맞는다.
        final base = DefaultTextStyle.of(context).style;
        final collapsed = _collapsedBody(
          bodyWidth,
          scaler,
          base,
          bold: MediaQuery.boldTextOf(context),
        );
        final long = collapsed != null;
        final showLink = notice.hasLink && (expanded || !long);

        final content = Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _NoticeAvatar(),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _meta(),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      keepAll(notice.title),
                      semanticsLabel: notice.title,
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: AppFontWeight.bold,
                        height: AppLineHeight.normal,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    if (long && !expanded)
                      Text.rich(collapsed, semanticsLabel: notice.body)
                    else
                      Text(
                        keepAll(notice.body),
                        semanticsLabel: notice.body,
                        style: _bodyStyle,
                      ),
                    if (long && expanded)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xxs),
                        child: ExcludeSemantics(
                          child: Text(foldLabel, style: _hintStyle),
                        ),
                      ),
                    if (showLink) _linkButton(),
                  ],
                ),
              ),
            ],
          ),
        );
        if (!long) return content;
        return Semantics(
          button: true,
          expanded: expanded,
          hint: expanded ? foldLabel : moreLabel,
          child: InkWell(onTap: onToggle, child: content),
        );
      },
    );
  }

  Widget _meta() {
    return Row(
      children: [
        Flexible(
          child: Text(
            appName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textPrimary,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          formatDate(notice.publishedAt),
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textSecondary,
            fontWeight: AppFontWeight.bold,
          ),
        ),
        if (isNew) ...[
          const SizedBox(width: AppSpacing.xs),
          Semantics(
            label: '새 글',
            child: Container(
              width: AppSizes.noticeNewDot,
              height: AppSizes.noticeNewDot,
              decoration: const BoxDecoration(
                color: AppColors.noticeUnread,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _linkButton() {
    final link = notice.link!;
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => onOpenLink(link),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandPrimary,
          padding: EdgeInsets.zero,
          textStyle: AppTextStyles.small.copyWith(
            fontWeight: AppFontWeight.bold,
          ),
        ),
        iconAlignment: IconAlignment.end,
        icon: const Icon(LucideIcons.chevronRight, size: AppSizes.iconXs),
        label: Text(notice.linkLabel!),
      ),
    );
  }

  /// 본문이 [collapsedLines]줄을 넘으면, 그 줄 수 안에 '… 더 보기'까지 들어가게
  /// 자른 글을 돌려준다. 넘지 않으면 null(접을 것이 없다).
  ///
  /// [bold]는 기기의 '굵은 텍스트' 설정이다. Text 는 그 설정이면 글자를 굵게
  /// 그리므로, 잴 때와 접힌 글에도 같은 굵기를 써야 줄 수와 모양이 맞는다.
  InlineSpan? _collapsedBody(
    double width,
    TextScaler scaler,
    TextStyle base, {
    required bool bold,
  }) {
    if (width <= 0) return null;
    int linesOf(InlineSpan span) {
      final painter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final lines = painter.computeLineMetrics().length;
      painter.dispose();
      return lines;
    }

    final weight = bold ? AppFontWeight.bold : null;
    final style = base.merge(_bodyStyle).copyWith(fontWeight: weight);
    final hintStyle = base.merge(_hintStyle).copyWith(fontWeight: weight);
    if (linesOf(TextSpan(text: keepAll(notice.body), style: style)) <=
        collapsedLines) {
      return null;
    }
    final chars = notice.body.characters;
    InlineSpan cut(int count) => TextSpan(
      style: style,
      children: [
        TextSpan(text: '${keepAll(chars.take(count).toString().trimRight())}…'),
        // 줄바꿈 없는 띄어쓰기로 묶어 '더 보기'만 다음 줄로 떨어지지 않게 한다.
        TextSpan(
          text: '$nbsp${moreLabel.replaceAll(' ', nbsp)}',
          style: hintStyle,
        ),
      ],
    );
    // 들어가는 가장 긴 앞부분을 찾는다.
    var low = 0;
    var high = chars.length;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (linesOf(cut(mid)) <= collapsedLines) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return cut(low);
  }
}

/// 빈 상태·오류처럼 화면 가운데 한 줄로 알리는 글.
class _NoticeMessage extends StatelessWidget {
  const _NoticeMessage({required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              keepAll(message),
              semanticsLabel: message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                fontWeight: AppFontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: AppSpacing.md),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// 불러오는 동안의 틀. 스피너 대신 글 세 개 자리를 움직이지 않는 막대로 보인다.
class _NoticeSkeleton extends StatelessWidget {
  const _NoticeSkeleton();

  static Widget _bar(double widthFactor, double height) => FractionallySizedBox(
    widthFactor: widthFactor,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.skeletonFill,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '공지를 불러오고 있어요',
      excludeSemantics: true,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
        ),
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: AppSizes.noticeAvatar,
                    height: AppSizes.noticeAvatar,
                    decoration: const BoxDecoration(
                      color: AppColors.skeletonFill,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bar(0.4, AppSizes.skeletonLineHeight),
                        const SizedBox(height: AppSizes.skeletonGap),
                        _bar(0.7, AppSizes.skeletonTitleHeight),
                        const SizedBox(height: AppSizes.skeletonGap),
                        _bar(1, AppSizes.skeletonLineHeight),
                        const SizedBox(height: AppSizes.skeletonGap),
                        _bar(0.85, AppSizes.skeletonLineHeight),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 공지 피드의 프로필 그림: 밤색 원에 소품 없는 불꽃이(자라는 중).
///
/// 도감 뱃지([FlameBadgeTile])는 깃발·달력 소품까지 원 안에 들도록 불꽃이를
/// 작게 그리지만, 여기는 소품이 없어 몸통을 원에 가득 차게 키운다. 몸통은 상자
/// 바닥에 붙어 있으므로 상자를 올려 몸통 가운데를 원 가운데에 맞춘다.
/// Figma 36절(504:4533).
class _NoticeAvatar extends StatelessWidget {
  const _NoticeAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.noticeAvatar,
      height: AppSizes.noticeAvatar,
      decoration: const BoxDecoration(
        color: AppColors.flameNight,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Transform.translate(
        offset: Offset(
          0,
          -FlameMascot.bodyCenterOffset(
            FlameState.growing,
            AppSizes.noticeAvatarMascot,
          ),
        ),
        child: const FlameMascot(
          state: FlameState.growing,
          height: AppSizes.noticeAvatarMascot,
        ),
      ),
    );
  }
}
