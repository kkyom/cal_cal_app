import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'direct_record_sheet.dart';
import 'firestore_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'food_search_screen.dart';
import 'models.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

String _fmt(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  if ((v - v.round()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

/// 마이 식단에 같은 음식(이름·단위·1g(ml)당 영양이 같은 것)이 이미 있을 때
/// 직접 입력 시트가 버튼 위에 띄우는 문구.
const String _duplicateMessage = '마이 식단에 같은 음식이 이미 있어요';

/// 마이 식단의 '직접 입력'(Figma 20절). 식사 기록과 같은 직접 기록 시트를
/// 제목 '직접 입력', 양 라벨 '기준량', 남색 버튼 '마이 식단에 저장'으로 열고,
/// 저장하면 직접 입력한 음식([MyDietSource.manual])으로 넣고 토스트를 띄운다.
/// 식사에는 담지 않는다. 같은 음식이 이미 있으면 시트에서 막는다.
///
/// [initialName]은 음식명 칸에 미리 채울 글자(검색 결과가 없을 때의 검색어).
/// 저장했으면 true.
Future<bool> showMyDietManualEntry(
  BuildContext context, {
  String initialName = '',
}) async {
  final toaster = AppToaster.of(context);
  final result = await showFoodEntrySheet(
    context,
    DirectRecordSheet(
      title: '직접 입력',
      amountLabel: '기준량',
      submitLabel: '마이 식단에 저장',
      recordsMeal: false,
      initialName: initialName,
      validate: (record) =>
          FirestoreService.isInMyDiet(
            FoodItem.fromFoodRecordAtLoggedAmount(record),
          )
          ? _duplicateMessage
          : null,
    ),
  );
  if (result == null) return false;
  FirestoreService.addToMyDiet(
    FoodItem.fromFoodRecordAtLoggedAmount(result.record),
    source: MyDietSource.manual,
  );
  toaster.show('마이 식단에 저장했어요', kind: AppToastKind.success);
  return true;
}

/// 마이 식단 '추가' 메뉴에서 고른 것.
enum _AddChoice { search, manual }

/// 자주 먹는 음식을 저장해두고 다시 꺼내 쓰는 화면.
/// 항목을 누르면 [FoodDetailScreen]에서 그램수를 조정해 현재 식사 기록에 추가한다.
///
/// 두 곳에서 연다.
/// - 음식 검색 안에서 push: 고른 기록을 `Navigator.pop` 으로 검색 화면에 돌려준다.
///   식사를 담는 중이라 마이 식단에 더하는 '추가'는 두지 않는다.
/// - 하단 메뉴바의 탭: [onRecord]로 넘긴다(셸이 식사를 고르게 해 홈의 날짜에 기록).
///   탭은 셸의 첫 화면이라 pop 하면 앱 화면이 닫히므로 뒤로 가기 버튼도 없다.
///   제목 줄 오른쪽 '추가'(비었으면 가운데 '음식 추가')가 '음식 검색'·'직접 입력'
///   메뉴를 띄운다(Figma 20절 A·B·C).
class MyDietScreen extends StatefulWidget {
  const MyDietScreen({
    super.key,
    this.onRecord,
    @visibleForTesting this.search,
  });

  final Future<void> Function(FoodRecord record)? onRecord;

  /// 테스트에서 '음식 검색'이 Cloud Function 대신 쓸 검색 함수.
  final FoodSearchRequest? search;

  @override
  State<MyDietScreen> createState() => _MyDietScreenState();
}

class _MyDietScreenState extends State<MyDietScreen> {
  late List<MyDietItem> _items;
  StreamSubscription<void>? _changesSub;

  /// 메뉴를 그 버튼 바로 아래에 띄우려고 자리를 읽는다.
  final GlobalKey _titleAddKey = GlobalKey();
  final GlobalKey _emptyAddKey = GlobalKey();

  bool get _inTab => widget.onRecord != null;

  @override
  void initState() {
    super.initState();
    _items = FirestoreService.loadMyDiet();
    // 탭은 계속 살아 있으므로, 검색 화면에서 별을 누르는 등 다른 곳에서 바뀐
    // 목록을 다시 읽는다(로컬 저장도 실시간 리스너를 거쳐 알려 온다).
    _changesSub = FirestoreService.changes.listen((_) {
      if (mounted) setState(() => _items = FirestoreService.loadMyDiet());
    });
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    super.dispose();
  }

  /// 이 화면에서 바꾼 목록을 다시 읽는다. 로그인 전·테스트에서는 저장이
  /// [FirestoreService.changes]로 알려 오지 않는다.
  void _reload() {
    if (mounted) setState(() => _items = FirestoreService.loadMyDiet());
  }

  /// '추가'·'음식 추가'를 누르면 그 버튼([button], 덮개 위에 그릴 모양) 바로
  /// 아래에 '음식 검색'·'직접 입력' 알약을 띄운다.
  Future<void> _openAddMenu(
    GlobalKey buttonKey,
    Widget button,
    AnchoredMenuAlign align,
  ) async {
    final box = buttonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final choice = await showAnchoredMenu<_AddChoice>(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      anchorChild: button,
      align: align,
      items: const [
        AnchoredMenuItem(
          icon: LucideIcons.search,
          label: '음식 검색',
          value: _AddChoice.search,
        ),
        AnchoredMenuItem(
          icon: LucideIcons.pencilLine,
          label: '직접 입력',
          value: _AddChoice.manual,
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case _AddChoice.search:
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => MyDietSearchScreen(search: widget.search),
          ),
        );
      case _AddChoice.manual:
        await showMyDietManualEntry(context);
    }
    _reload();
  }

  /// 제목 줄 오른쪽 '추가'(Figma 20절 A): 채우지 않은 남색 글자 버튼, 탭 영역
  /// 48. 읽기 도구에는 '음식 추가'로 읽힌다(빈 상태 버튼과 같은 이름).
  Widget _titleAddButton({Key? key, required VoidCallback onPressed}) {
    return TextButton.icon(
      key: key,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.brandPrimary,
        minimumSize: const Size.square(AppSizes.minTouch),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        textStyle: AppTextStyles.small.copyWith(fontWeight: AppFontWeight.bold),
      ),
      icon: const Icon(LucideIcons.plus, size: AppSizes.iconSm),
      label: const Text('추가', semanticsLabel: '음식 추가'),
    );
  }

  /// 빈 상태의 '음식 추가'(Figma 20절 B): 채운 남색 알약.
  Widget _emptyAddButton({Key? key, required VoidCallback onPressed}) {
    return FilledButton.icon(
      key: key,
      onPressed: onPressed,
      icon: const Icon(LucideIcons.plus, size: AppSizes.iconSm),
      label: const Text('음식 추가'),
    );
  }

  Future<void> _openDetail(MyDietItem item) async {
    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(builder: (_) => FoodDetailScreen(food: item.food)),
    );
    if (!mounted || record == null) return;
    final onRecord = widget.onRecord;
    if (onRecord != null) {
      await onRecord(record);
    } else {
      Navigator.pop(context, record);
    }
  }

  void _remove(MyDietItem item) {
    setState(() {
      FirestoreService.removeFromMyDietById(item.id);
      _items = FirestoreService.loadMyDiet();
    });
    showAppToast(context, '마이 식단에서 삭제했어요');
  }

  /// 빈 상태. 탭은 제목 줄(오른쪽 '추가'는 숨긴다) 아래 가운데에 한 줄과
  /// '음식 추가', 검색에서 push 한 화면은 한 줄만 둔다.
  Widget _buildEmpty(double bottomInset) {
    if (!_inTab) return const _MyDietEmptyState();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.xxs,
            AppSpacing.screenHorizontal,
            0,
          ),
          child: AppPageTitle('마이 식단'),
        ),
        // 내용 위에 뜬 하단 메뉴바 높이를 빼고 남은 자리의 가운데에 둔다.
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: _MyDietEmptyState(
              action: _emptyAddButton(
                key: _emptyAddKey,
                onPressed: () => _openAddMenu(
                  _emptyAddKey,
                  _emptyAddButton(onPressed: () {}),
                  AnchoredMenuAlign.center,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // 탭: 고정 바 없이 제목을 본문 첫 줄에 두고 함께 스크롤한다(AppPageTitle).
    // 검색에서 push: 뒤로 가기가 있어야 하므로 고정 바를 둔다.
    final titleRows = _inTab ? 1 : 0;
    // 아래 안전 영역. 탭에서는 내용 위에 뜬 하단 메뉴바와 기록 버튼의 높이다.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.bgSurface,
      appBar: _inTab
          ? null
          : AppBar(
              backgroundColor: AppColors.bgSurface,
              automaticallyImplyLeading: false,
              leading: IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios,
                  color: AppColors.textPrimary,
                  size: 20,
                ),
                onPressed: () => Navigator.pop(context),
              ),
              title: const Text(
                '마이 식단',
              ),
              centerTitle: true,
            ),
      body: SafeArea(
        // 고정 바가 있으면 바가 상태 표시줄 자리를 맡는다.
        top: _inTab,
        bottom: false,
        child: ResponsiveContent(
          child: _items.isEmpty
              ? _buildEmpty(bottomInset)
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    _inTab ? AppSpacing.xxs : AppSpacing.sm,
                    AppSpacing.screenHorizontal,
                    AppSpacing.sm + bottomInset,
                  ),
                  itemCount: titleRows + _items.length,
                  // 제목 줄 아래는 제목 상자(48) 안의 여백으로 충분하다.
                  separatorBuilder: (_, index) =>
                      SizedBox(height: index < titleRows ? 0 : AppSpacing.xs),
                  itemBuilder: (ctx, index) {
                    if (index < titleRows) {
                      return AppPageTitle(
                        '마이 식단',
                        trailing: _titleAddButton(
                          key: _titleAddKey,
                          // 덮개 위에 그릴 모양은 눌리지 않는다. 동작을 null 로
                          // 두면 꺼진 색이 되므로 빈 함수를 넘긴다.
                          onPressed: () => _openAddMenu(
                            _titleAddKey,
                            _titleAddButton(onPressed: () {}),
                            AnchoredMenuAlign.end,
                          ),
                        ),
                      );
                    }
                    final item = _items[index - titleRows];
                    final food = item.food;
                    final servingLabel = food.servingLabel;
                    final nutritionLine =
                        '에너지 ${_fmt(food.kcal)}kcal · 탄 ${_fmt(food.carb)}g · 단 ${_fmt(food.protein)}g · 지 ${_fmt(food.fat)}g';

                    return Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                      decoration: BoxDecoration(
                        color: AppColors.bgSubtle,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _openDetail(item),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            food.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: AppFontSize.body,
                                              fontWeight:
                                                  AppFontWeight.semibold,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                        if (item.isManual) ...[
                                          const SizedBox(width: AppSpacing.xs),
                                          const _ManualTag(),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      servingLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: AppFontSize.small,
                                        color: AppColors.textTertiary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      nutritionLine,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: AppFontSize.caption,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _remove(item),
                            icon: const Icon(
                              Icons.star,
                              color: AppColors.accentStar,
                              size: AppSizes.iconMd,
                            ),
                            tooltip: '마이 식단에서 삭제',
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// 빈 상태(Figma 20절 B): 무엇이 없는지 한 줄과 채우는 버튼 하나.
class _MyDietEmptyState extends StatelessWidget {
  const _MyDietEmptyState({this.action});

  /// 탭에서는 '음식 추가'. 검색에서 push 한 화면에는 없다.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    const message = '아직 저장한 음식이 없어요';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              keepAll(message),
              semanticsLabel: message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (action case final action?) ...[
              const SizedBox(height: AppSpacing.md),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// 직접 입력한 음식의 이름 옆 회색 꼬리표(Figma 20절 A).
class _ManualTag extends StatelessWidget {
  const _ManualTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs / 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.tagNeutral,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        '직접 입력',
        maxLines: 1,
        style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}
