import 'dart:async';

import 'package:flutter/material.dart';

import 'firestore_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'models.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

String _fmt(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  if ((v - v.round()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

/// 자주 먹는 음식을 별 아이콘으로 저장해두고 다시 꺼내 쓰는 화면.
/// 항목을 누르면 [FoodDetailScreen]에서 그램수를 조정해 현재 식사 기록에 추가한다.
///
/// 두 곳에서 연다.
/// - 음식 검색 안에서 push: 고른 기록을 `Navigator.pop` 으로 검색 화면에 돌려준다.
/// - 하단 메뉴바의 탭: [onRecord]로 넘긴다(셸이 식사를 고르게 해 홈의 날짜에 기록).
///   탭은 셸의 첫 화면이라 pop 하면 앱 화면이 닫히므로 뒤로 가기 버튼도 없다.
class MyDietScreen extends StatefulWidget {
  const MyDietScreen({super.key, this.onRecord});

  final Future<void> Function(FoodRecord record)? onRecord;

  @override
  State<MyDietScreen> createState() => _MyDietScreenState();
}

class _MyDietScreenState extends State<MyDietScreen> {
  late List<MyDietItem> _items;
  StreamSubscription<void>? _changesSub;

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
              ? (_inTab
                  ? Column(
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
                        // 내용 위에 뜬 하단 메뉴바 높이를 빼고 남은 자리의
                        // 가운데에 둔다.
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: bottomInset),
                            child: const _MyDietEmptyState(),
                          ),
                        ),
                      ],
                    )
                  : const _MyDietEmptyState())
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
                      return const AppPageTitle('마이 식단');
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
                                    Text(
                                      food.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: AppFontSize.body,
                                        fontWeight: AppFontWeight.semibold,
                                        color: AppColors.textPrimary,
                                      ),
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

class _MyDietEmptyState extends StatelessWidget {
  const _MyDietEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_border, size: 56, color: AppColors.iconEmptyState),
          SizedBox(height: 14),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              '자주 먹는 음식에 별을 눌러 저장해보세요!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPlaceholder,
                fontSize: AppFontSize.body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
