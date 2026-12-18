part of 'food_search_screen.dart';

/// 마이 식단 탭의 '음식 검색'(Figma 20절 D·D-2). 결과를 누르면 상세 화면 없이
/// 기준량 그대로 마이 식단에 저장한다(식사에는 담지 않는다). 이미 저장한 음식은
/// 처음부터 '저장됨'이고, '저장됨'을 다시 누르면 저장을 취소한다(식사 검색의
/// 별과 같은 켜고 끄기).
///
/// 검색 요청·결과 해석·같은 음식 합치기·검색 중 틀·오류는 식사 기록 검색과 같은
/// [_RemoteSearchResults]를 쓰고, 결과 한 줄과 결과 없음만 이 화면이 그린다.
/// 그 부품들이 `food_search_screen.dart` 안에만 있어 같은 라이브러리(part)로 둔다.
class MyDietSearchScreen extends StatefulWidget {
  const MyDietSearchScreen({super.key, this.search});

  /// Cloud Function 대신 쓸 검색 함수. null 이면 `searchFood`. 테스트가
  /// [MyDietScreen]을 거쳐 넘긴다.
  final FoodSearchRequest? search;

  @override
  State<MyDietSearchScreen> createState() => _MyDietSearchScreenState();
}

class _MyDietSearchScreenState extends State<MyDietSearchScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _hasQuery = false;

  /// '저장됨'을 가리려고 읽어 둔 마이 식단. 저장할 때마다 다시 읽는다.
  List<MyDietItem> _saved = const [];
  StreamSubscription<void>? _changesSub;

  @override
  void initState() {
    super.initState();
    // 앱을 켠 지 오래됐으면 검색 함수가 다시 내려가 있을 수 있다.
    FoodSearchWarmup.trigger();
    _saved = FirestoreService.loadMyDiet();
    _changesSub = FirestoreService.changes.listen((_) => _reloadSaved());
    // 글자가 바뀔 때마다 다시 그려야 결과 목록이 새 검색어를 받는다.
    _searchCtrl.addListener(() {
      setState(() => _hasQuery = _searchCtrl.text.trim().isNotEmpty);
    });
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _reloadSaved() {
    if (mounted) setState(() => _saved = FirestoreService.loadMyDiet());
  }

  bool _isSaved(FoodItem item) =>
      _saved.any((e) => MyDietItem.sameFood(e.food, item));

  /// 저장 전이면 저장하고, '저장됨'이면 같은 음식을 마이 식단에서 뺀다. 문구는
  /// 식사 검색의 별과 같다.
  void _toggle(FoodItem item) {
    final saving = !_isSaved(item);
    if (saving) {
      FirestoreService.addToMyDiet(item);
    } else {
      FirestoreService.removeFromMyDietMatching(item);
    }
    _reloadSaved();
    showAppToast(
      context,
      saving ? '마이 식단에 저장했어요' : '마이 식단에서 삭제했어요',
      kind: saving ? AppToastKind.success : AppToastKind.info,
    );
  }

  /// 결과가 없을 때 '직접 입력': 검색어를 음식명 칸에 채워 연다.
  Future<void> _openManual(String query) async {
    _searchFocus.unfocus();
    final saved = await showMyDietManualEntry(context, initialName: query);
    if (saved) _reloadSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          iconSize: AppSizes.iconNav,
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('마이 식단에 추가'),
        centerTitle: true,
      ),
      body: ResponsiveContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                AppSpacing.xs,
                AppSpacing.screenHorizontal,
                AppSpacing.sm,
              ),
              // '음식 검색'을 골라 들어왔으니 바로 쓸 수 있게 키보드를 올린다.
              child: _SearchField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                hasQuery: _hasQuery,
                autofocus: true,
              ),
            ),
            Expanded(
              child: _hasQuery
                  ? _RemoteSearchResults(
                      query: _searchCtrl.text,
                      search: widget.search ?? _searchRemote,
                      itemBuilder: (context, item) => _MyDietResultCard(
                        item: item,
                        saved: _isSaved(item),
                        onToggle: () => _toggle(item),
                      ),
                      noResultsBuilder: (context, query) => _MyDietNoResults(
                        query: query,
                        onManual: () => _openManual(query),
                      ),
                    )
                  : const _EmptyState(),
            ),
          ],
        ),
      ),
    );
  }
}

/// 마이 식단 검색 결과 한 줄(Figma 20절 D). 카드 어디를 눌러도 바로 저장하고,
/// 다시 누르면 저장을 취소한다. 오른쪽은 저장 전 '+', 저장 뒤 체크 + '저장됨'.
class _MyDietResultCard extends StatelessWidget {
  const _MyDietResultCard({
    required this.item,
    required this.saved,
    required this.onToggle,
  });

  final FoodItem item;
  final bool saved;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    // 읽기 도구에는 카드 한 덩이(버튼)로 읽힌다: 이름·기준량·영양 + '마이
    // 식단에 저장'(저장 전) 또는 '저장됨'과 누르면 취소된다는 안내(저장 뒤).
    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: saved ? '누르면 저장을 취소해요' : null,
        child: _WhiteCard(
          onTap: onToggle,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: _FoodLines(
                  brand: item.brand,
                  name: item.name,
                  serving: item.servingLabel,
                  kcal: _fmt(item.kcal),
                  carb: item.carb,
                  protein: item.protein,
                  fat: item.fat,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              if (saved)
                const _SavedMark()
              else
                const Icon(
                  LucideIcons.plus,
                  size: AppSizes.iconMd,
                  color: AppColors.brandPrimary,
                  semanticLabel: '마이 식단에 저장',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 저장한 결과의 오른쪽 표시: 체크 + '저장됨'.
class _SavedMark extends StatelessWidget {
  const _SavedMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          LucideIcons.check,
          size: AppSizes.iconSm,
          color: AppColors.brandPrimary,
        ),
        const SizedBox(width: AppSpacing.xxs),
        Text(
          '저장됨',
          style: AppTextStyles.small.copyWith(
            color: AppColors.brandPrimary,
            fontWeight: AppFontWeight.bold,
          ),
        ),
      ],
    );
  }
}

/// 마이 식단 검색 결과 없음(Figma 20절 D-2): 검색어를 넣은 한 줄과 '직접 입력'.
class _MyDietNoResults extends StatelessWidget {
  const _MyDietNoResults({required this.query, required this.onManual});

  /// 앞뒤 공백을 뗀 검색어.
  final String query;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) {
    final message = "'$query' 검색 결과가 없어요";
    return Center(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onManual,
              icon: const Icon(LucideIcons.pencilLine, size: AppSizes.iconSm),
              label: const Text('직접 입력'),
            ),
          ],
        ),
      ),
    );
  }
}
