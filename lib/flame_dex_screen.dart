import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'flame_dex.dart';
import 'flame_status.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 도감 판의 한 줄에 놓는 뱃지 수. 세 묶음(6·6·2)이 모두 줄을 채우거나 왼쪽부터
/// 찬다. 360폭에서 한 칸이 약 98이라 뱃지(72)와 두 줄 이름이 들어간다.
const int _columns = 3;

String _groupTitle(FlameBadgeGroup group) => switch (group) {
  FlameBadgeGroup.today => '오늘의 불꽃이',
  FlameBadgeGroup.recordDays => '기록한 날',
  FlameBadgeGroup.secret => '비밀의 불꽃이',
};

/// 못 모은 비밀의 불꽃이는 이름도 가린다.
String _shownName(FlameDexEntry e) =>
    e.badge.group == FlameBadgeGroup.secret && !e.earned ? '???' : e.badge.name;

/// 기록 탭의 도감 줄: 모은 수와 새로 모은 수를 보여 주고, 누르면 도감을 연다.
class FlameDexRow extends StatelessWidget {
  const FlameDexRow({super.key, required this.dex, required this.onTap});

  final FlameDexSnapshot dex;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final newCount = dex.newCount;
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              const FlameMark(
                kind: FlameMarkKind.big,
                size: AppSizes.flameBadgeRow,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '내가 모은 불꽃이',
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.textStrong,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    // 새 불꽃이 알약은 제목 옆이 아니라 둘째 줄에 둔다. 360폭에서
                    // 제목 옆에 두면 제목이 두 줄로 접힌다. 글자를 키워 한 줄에 안
                    // 들어가면 알약만 다음 줄로 내려간다.
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${dex.total}개 중 ${dex.earnedCount}개',
                          style: AppTextStyles.small.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: AppFontWeight.semibold,
                          ),
                        ),
                        if (newCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: AppSpacing.xxs / 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.brandPrimaryTint,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Text(
                              '새 불꽃이 $newCount',
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.brandPrimary,
                                fontWeight: AppFontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const Icon(
                LucideIcons.chevronRight,
                size: AppSizes.iconNav,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 불꽃이 도감 '내가 모은 불꽃이'. 한 판에 세 묶음을 위에서부터 놓는다:
/// 오늘의 불꽃이 → 기록한 날 → 비밀의 불꽃이. 뱃지를 누르면 시트로 조건을 보인다.
///
/// 받은 [dex]를 그대로 그린다(열려 있는 동안 새로 모은 표시가 남아 있도록).
class FlameDexScreen extends StatelessWidget {
  const FlameDexScreen({super.key, required this.dex});

  final FlameDexSnapshot dex;

  static Route<void> route(FlameDexSnapshot dex) =>
      MaterialPageRoute<void>(builder: (_) => FlameDexScreen(dex: dex));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('내가 모은 불꽃이')),
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 460,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xs,
              AppSpacing.screenHorizontal,
              AppSpacing.lg,
            ),
            children: [
              Text(
                '${dex.total}개 중 ${dex.earnedCount}개를 모았어요',
                style: AppTextStyles.small.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
              for (final group in FlameBadgeGroup.values) ...[
                const SizedBox(height: AppSpacing.sm),
                _GroupBoard(
                  group: group,
                  entries: dex.of(group),
                  recordedDays: dex.recordedDays,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupBoard extends StatelessWidget {
  const _GroupBoard({
    required this.group,
    required this.entries,
    required this.recordedDays,
  });

  final FlameBadgeGroup group;
  final List<FlameDexEntry> entries;
  final int recordedDays;

  @override
  Widget build(BuildContext context) {
    final earned = entries.where((e) => e.earned).length;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      _groupTitle(group),
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: AppColors.textStrong,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                  ),
                ),
                Text(
                  '$earned/${entries.length}',
                  semanticsLabel: '${entries.length}개 중 $earned개',
                  style: AppTextStyles.small.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: AppFontWeight.semibold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (var i = 0; i < entries.length; i += _columns)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + _columns; j++)
                  Expanded(
                    child: j < entries.length
                        ? _BadgeCell(
                            entry: entries[j],
                            recordedDays: recordedDays,
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BadgeCell extends StatelessWidget {
  const _BadgeCell({required this.entry, required this.recordedDays});

  final FlameDexEntry entry;
  final int recordedDays;

  @override
  Widget build(BuildContext context) {
    final name = _shownName(entry);
    return Semantics(
      button: true,
      label: entry.earned
          ? '$name, 모았어요${entry.isNew ? ', 새로 모음' : ''}'
          : entry.badge.group == FlameBadgeGroup.secret
          ? '비밀의 불꽃이, 아직 못 모았어요'
          : '$name, 아직 못 모았어요',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => showFlameBadgeSheet(
          context,
          entry: entry,
          recordedDays: recordedDays,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xxs,
            vertical: AppSpacing.xs,
          ),
          child: ExcludeSemantics(
            child: Column(
              children: [
                _tile(entry, AppSizes.flameBadge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  keepAll(name),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(
                    color: entry.earned
                        ? AppColors.textPrimary
                        : AppColors.textTertiary,
                    fontWeight: entry.earned
                        ? AppFontWeight.bold
                        : AppFontWeight.semibold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _tile(FlameDexEntry e, double size, {bool showNew = true}) =>
    FlameBadgeTile(
      size: size,
      earned: e.earned,
      state: e.badge.state,
      costume: e.badge.costume,
      recordDays: e.badge.days,
      hidden: e.badge.group == FlameBadgeGroup.secret,
      progress: e.progress,
      isNew: showNew && e.isNew,
    );

/// 뱃지를 눌렀을 때의 시트: 큰 뱃지, 이름, 그리고 상태에 따라
/// 모은 날과 조건 / 조건과 진행 / (비밀의 불꽃이) 힌트.
Future<void> showFlameBadgeSheet(
  BuildContext context, {
  required FlameDexEntry entry,
  required int recordedDays,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _BadgeSheet(entry: entry, recordedDays: recordedDays),
  );
}

class _BadgeSheet extends StatelessWidget {
  const _BadgeSheet({required this.entry, required this.recordedDays});

  final FlameDexEntry entry;
  final int recordedDays;

  /// 이름 아래 한두 줄. 첫 줄이 본문, 둘째 줄이 보조다.
  (String, String?) _lines() {
    final badge = entry.badge;
    final on = entry.earnedOn;
    if (on != null) {
      return (
        badge.condition,
        '${on.year}년 ${on.month}월 ${on.day}일에 만났어요',
      );
    }
    switch (badge.group) {
      case FlameBadgeGroup.today:
        return (badge.condition, null);
      case FlameBadgeGroup.recordDays:
        final left = badge.days! - recordedDays;
        return (badge.condition, '$left일 남았어요');
      case FlameBadgeGroup.secret:
        return ('"${badge.hint}"', '만나면 조건을 알 수 있어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (main, sub) = _lines();
    final hidden =
        !entry.earned && entry.badge.group == FlameBadgeGroup.secret;
    return _SheetFrame(
      children: [
        _tile(entry, AppSizes.flameBadgeLarge, showNew: false),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          header: true,
          child: Text(
            _shownName(entry),
            textAlign: TextAlign.center,
            style: AppTextStyles.headline.copyWith(color: AppColors.textStrong),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          keepAll(main),
          semanticsLabel: main,
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyStrong.copyWith(
            color: AppColors.textPrimary,
            height: AppLineHeight.normal,
          ),
        ),
        if (sub != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            keepAll(sub),
            semanticsLabel: sub,
            textAlign: TextAlign.center,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textSecondary,
              // 못 만난 비밀 불꽃이의 줄은 정보가 아니라 안내다.
              fontWeight: hidden ? AppFontWeight.medium : AppFontWeight.semibold,
              height: AppLineHeight.normal,
            ),
          ),
        ],
      ],
    );
  }
}

/// 도감 시트의 틀: 맨 위 머리 아래에 가운데로 쌓는다. 글자를 키우면 시트 안에서
/// 스크롤한다.
///
/// [title]이 있으면 공용 머리(`AppSheetHeader`, 가운데 정렬)를 둔다. 없으면 손잡이만
/// 두고 [children] 맨 앞의 그림이 머리 자리를 차지한다(뱃지 시트: 큰 뱃지가 제목보다
/// 먼저 보여야 해서 머리를 쓰지 않는 예외다).
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sheetHorizontal,
          AppSpacing.xs,
          AppSpacing.sheetHorizontal,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 내용이 좁아도 시트는 화면 폭을 다 쓴다.
            const SizedBox(width: double.infinity),
            if (title case final title?) ...[
              AppSheetHeader(
                title: keepAll(title),
                semanticsLabel: title,
                centered: true,
              ),
              const SizedBox(height: AppSpacing.xs),
            ] else ...[
              const AppSheetHandle(),
              const SizedBox(height: AppSpacing.lg),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

/// 새 불꽃이 시트에 뱃지로 보이는 수. 넘는 것은 "외 N개"로 줄인다(오래 쓴 계정은
/// 도감이 생긴 날 한꺼번에 여럿을 모은다).
const int _noticeMax = 3;

/// 새 불꽃이 시트: 모았는데 아직 알리지 않은 뱃지([entries], 하나 이상)를
/// 알린다. 기록 탭에 들어올 때 셸이 올린다. "도감에서 보기"를 누르면 true,
/// 그냥 닫으면 false 다.
Future<bool> showNewFlamesSheet(
  BuildContext context, {
  required List<FlameDexEntry> entries,
}) async {
  final open = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _NewFlamesSheet(entries: entries),
  );
  return open ?? false;
}

class _NewFlamesSheet extends StatelessWidget {
  const _NewFlamesSheet({required this.entries});

  final List<FlameDexEntry> entries;

  @override
  Widget build(BuildContext context) {
    final count = entries.length;
    final title = count == 1 ? '새 불꽃이를 만났어요' : '새 불꽃이 $count개를 만났어요';
    return _SheetFrame(
      title: title,
      children: [
        if (count == 1) ..._one(entries.first) else ..._many(),
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          style: AppButtonStyles.primaryCta,
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('도감에서 보기'),
        ),
      ],
    );
  }

  /// 하나: 큰 뱃지와 이름, 만난 조건.
  List<Widget> _one(FlameDexEntry entry) {
    final condition = entry.badge.condition;
    return [
      _tile(entry, AppSizes.flameBadgeLarge, showNew: false),
      const SizedBox(height: AppSpacing.md),
      Text(
        entry.badge.name,
        textAlign: TextAlign.center,
        style: AppTextStyles.bodyStrong.copyWith(
          color: AppColors.textStrong,
          fontWeight: AppFontWeight.bold,
        ),
      ),
      const SizedBox(height: AppSpacing.xxs),
      Text(
        keepAll(condition),
        semanticsLabel: condition,
        textAlign: TextAlign.center,
        style: AppTextStyles.small.copyWith(
          color: AppColors.textSecondary,
          fontWeight: AppFontWeight.semibold,
          height: AppLineHeight.normal,
        ),
      ),
    ];
  }

  /// 여럿: 귀한 것부터 [_noticeMax]개를 도감 판과 같은 크기로 한 줄에.
  List<Widget> _many() {
    final shown = entries.take(_noticeMax).toList();
    final rest = entries.length - shown.length;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in shown)
            Expanded(
              child: Column(
                children: [
                  _tile(e, AppSizes.flameBadge, showNew: false),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    keepAll(e.badge.name),
                    semanticsLabel: e.badge.name,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      if (rest > 0) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(
          '외 $rest개',
          style: AppTextStyles.small.copyWith(
            color: AppColors.textSecondary,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
      ],
    ];
  }
}
