import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'auth_service.dart';
import 'direct_record_sheet.dart';
import 'firestore_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'food_search_screen.dart';
import 'guest_upgrade.dart';
import 'home_meal_list.dart' show withObjectParticle;
import 'models.dart';
import 'my_diet_card.dart';
import 'my_diet_category.dart';
import 'my_diet_category_bar.dart';
import 'my_diet_category_food_screen.dart';
import 'my_diet_category_form.dart';
import 'my_diet_category_sheets.dart';
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 마이 식단에 같은 음식(이름·단위·1g(ml)당 영양이 같은 것)이 이미 있을 때
/// 직접 입력·수정 시트가 버튼 위에 띄우는 문구. 같은 음식이 둘이 되면 검색
/// 화면의 별(같은 음식을 찾아 지운다)이 둘을 한꺼번에 지우므로 막는다.
const String _duplicateMessage = '마이 식단에 같은 음식이 이미 있어요';

/// 마이 식단의 '직접 입력'(Figma 20절). 식사 기록과 같은 직접 기록 시트를
/// 제목 '직접 입력', 양 라벨 '기준량', 버튼 '마이 식단에 저장'으로 열고,
/// 저장하면 직접 입력한 음식([MyDietSource.manual])으로 넣고 토스트를 띄운다.
/// 식사에는 담지 않는다. 같은 음식이 이미 있으면 시트에서 막는다.
///
/// [initialName]은 음식명 칸에 미리 채울 글자(검색 결과가 없을 때의 검색어).
/// [category]를 주면(그 카테고리를 보는 중에 열었다) 거기에도 함께 담는다.
/// 저장했으면 true.
Future<bool> showMyDietManualEntry(
  BuildContext context, {
  String initialName = '',
  MyDietCategory? category,
}) async {
  final toaster = AppToaster.of(context);
  final result = await showFoodEntrySheet(
    context,
    DirectRecordSheet(
      title: '직접 입력',
      amountLabel: '기준량',
      submitLabel: '마이 식단에 저장',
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
  final food = FoodItem.fromFoodRecordAtLoggedAmount(result.record);
  FirestoreService.addToMyDiet(food, source: MyDietSource.manual);
  final inCategory =
      category != null &&
      FirestoreService.addToMyDietCategory(category.id, food);
  toaster.show(
    inCategory ? '${category.name}에 담았어요' : '마이 식단에 저장했어요',
    kind: AppToastKind.success,
  );
  return true;
}

/// 게스트 로그인 시트의 제목·본문(Figma 28절 J-2). "마이 식단"은 이름이라
/// 줄 끝에서 갈리지 않게 줄바꿈 없는 띄어쓰기로 묶는다(DESIGN_RULES 8절).
const String _guestSheetTitle = '로그인하고 마이\u00A0식단 쓰기';
const String _guestSheetMessage =
    '자주 먹는 음식을 저장해두고 한 번에 기록할 수 있어요. '
    '지금까지 쌓은 기록도 그대로 이어져요.';

/// 게스트에게 마이 식단을 쓰려면 로그인하라고 하는 시트(Figma 28절 J-2·J-3).
/// 설정·백업 배너와 같은 게스트 전환 흐름([runGuestUpgrade])에 문구만 바꾼다.
/// [source]는 Analytics 에 남길 띄운 자리다.
Future<GuestUpgradeResult> runMyDietGuestUpgrade(
  BuildContext context, {
  required String source,
}) => runGuestUpgrade(
  context,
  source: source,
  title: _guestSheetTitle,
  message: _guestSheetMessage,
);

/// 마이 식단 '추가' 메뉴에서 고른 것.
enum _AddChoice { search, manual, pick }

/// 카드 '⋯'·길게 누르기 메뉴에서 고른 것.
enum _ItemAction { edit, category, delete }

/// 고른 카테고리 알약의 메뉴에서 고른 것.
enum _CategoryAction { pick, edit, reorder, delete }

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
///
/// 저장한 음식이 있으면 위에 카테고리 알약 줄([MyDietCategoryBar], Figma 60절)을
/// 고정한다. '전체'나 카테고리로 거르고, 탭에서는 만들기·고치기까지 한다. push 한
/// 화면에서는 거르기만 한다.
///
/// 게스트는 마이 식단을 쓰지 못한다. 두 곳 모두 목록 대신 예시 카드와
/// '로그인하기'를 보이고, 계정을 이으면 그 자리에서 목록으로 바뀐다(Figma 28절
/// J-1·J-4). 게스트가 전에 저장해 둔 음식은 따로 다루지 않는다.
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
  late List<MyDietCategory> _categories;
  StreamSubscription<void>? _changesSub;

  /// 고른 카테고리. null 이면 '전체'. 화면이 사는 동안만 기억한다.
  String? _selectedId;

  /// 메뉴를 그 버튼 바로 아래에 띄우려고 자리를 읽는다.
  final GlobalKey _titleAddKey = GlobalKey();
  final GlobalKey _emptyAddKey = GlobalKey();

  bool get _inTab => widget.onRecord != null;

  /// 카테고리 줄이 위에 붙을 때까지 스크롤되는 제목 줄의 높이.
  double get _titleExtent =>
      _inTab ? AppSpacing.xxs + AppSizes.minTouch : 0;

  /// 고른 카테고리. 그사이 지워졌으면(다른 기기) null, 곧 '전체'다.
  MyDietCategory? get _selected =>
      _categories.where((e) => e.id == _selectedId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
    // 탭은 계속 살아 있으므로, 검색 화면에서 별을 누르는 등 다른 곳에서 바뀐
    // 목록을 다시 읽는다(로컬 저장도 실시간 리스너를 거쳐 알려 온다).
    _changesSub = FirestoreService.changes.listen((_) => _reload());
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    super.dispose();
  }

  /// 이 화면에서 바꾼 목록을 다시 읽는다. 로그인 전·테스트에서는 저장이
  /// [FirestoreService.changes]로 알려 오지 않는다.
  void _reload() {
    if (mounted) setState(_load);
  }

  void _load() {
    _items = FirestoreService.loadMyDiet();
    _categories = FirestoreService.loadMyDietCategories();
    // 음식이 없으면 카테고리 줄도 없다. 보이지 않는 카테고리가 골라진 채로
    // 남으면 '음식 추가'로 넣은 것이 거기에 담긴다.
    if (_items.isEmpty) _selectedId = null;
  }

  /// '추가'·'음식 추가'를 누르면 그 버튼([button], 덮개 위에 그릴 모양) 바로
  /// 아래에 '음식 검색'·'직접 입력' 알약을 띄운다. 카테고리를 보는 중이면 넣은
  /// 음식을 그 카테고리에도 담고, '저장한 음식 고르기'를 더한다.
  Future<void> _openAddMenu(
    GlobalKey buttonKey,
    Widget button,
    AnchoredMenuAlign align,
  ) async {
    final box = buttonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final category = _selected;
    final choice = await showAnchoredMenu<_AddChoice>(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      // 메뉴는 이 자리를 탭 영역(48) 크기로 꽉 채워 그린다. 그대로 넘기면 높이
      // 32인 알약이 메뉴를 여는 순간 48로 커지므로, 제 크기로 가운데에 둔다.
      anchorChild: Center(child: button),
      align: align,
      items: [
        const AnchoredMenuItem(
          icon: LucideIcons.search,
          label: '음식 검색',
          value: _AddChoice.search,
        ),
        const AnchoredMenuItem(
          icon: LucideIcons.pencilLine,
          label: '직접 입력',
          value: _AddChoice.manual,
        ),
        if (category != null)
          const AnchoredMenuItem(
            icon: LucideIcons.listChecks,
            label: '저장한 음식 고르기',
            value: _AddChoice.pick,
          ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case _AddChoice.search:
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => MyDietSearchScreen(
              search: widget.search,
              categoryId: category?.id,
            ),
          ),
        );
      case _AddChoice.manual:
        await showMyDietManualEntry(context, category: category);
      case _AddChoice.pick:
        await _pickFoods(category!);
    }
    _reload();
  }

  // --- 카테고리(Figma 60절) ---

  /// 카테고리를 바꾸면 목록을 맨 위부터 보인다. 줄이 위에 붙어 있을 만큼 내렸으면
  /// 제목이 다시 나올 만큼은 올리지 않는다(방금 누른 알약이 손 밑에서 움직인다).
  /// 짧은 목록에서도 그 자리에 있게 [_buildList]가 끝에 빈 자리를 둔다.
  void _select(String? id) {
    if (id == _selectedId) return;
    setState(() => _selectedId = id);
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll == null || !scroll.hasClients) return;
    if (scroll.offset > _titleExtent) scroll.jumpTo(_titleExtent);
  }

  /// 만들면 그 카테고리를 고르고 바로 담을 음식을 고르게 한다. 고르지 않고
  /// 돌아오면 빈 카테고리로 남는다.
  Future<void> _createCategory() async {
    if (_categories.length >= maxMyDietCategories) {
      showAppToast(context, myDietCategoryLimitMessage);
      return;
    }
    final created = await showMyDietCategoryForm(context);
    if (!mounted || created == null) return;
    _reload();
    _select(created.id);
    await _pickFoods(created);
  }

  /// 저장한 음식에서 [category]에 담을 것을 고른다(60-7).
  Future<void> _pickFoods(MyDietCategory category) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => MyDietCategoryFoodScreen(category: category),
      ),
    );
    _reload();
  }

  /// 고른 알약을 다시 누르거나 길게 누르면 그 아래에 메뉴를 띄운다(60-4).
  Future<void> _openCategoryMenu(
    MyDietCategory category,
    Rect anchor,
    Widget pill,
    AnchoredMenuAlign align,
  ) async {
    final action = await showAnchoredMenu<_CategoryAction>(
      context,
      anchor: anchor,
      anchorChild: pill,
      align: align,
      items: [
        const AnchoredMenuItem(
          icon: LucideIcons.listChecks,
          label: '음식 고르기',
          value: _CategoryAction.pick,
        ),
        const AnchoredMenuItem(
          icon: LucideIcons.pencil,
          label: '수정',
          value: _CategoryAction.edit,
        ),
        if (_categories.length > 1)
          const AnchoredMenuItem(
            icon: LucideIcons.arrowUpDown,
            label: '순서 바꾸기',
            value: _CategoryAction.reorder,
          ),
        const AnchoredMenuItem(
          icon: LucideIcons.trash2,
          label: '삭제',
          value: _CategoryAction.delete,
          tone: MenuPillTone.danger,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _CategoryAction.pick:
        await _pickFoods(category);
      case _CategoryAction.edit:
        final toaster = AppToaster.of(context);
        final edited = await showMyDietCategoryForm(context, initial: category);
        _reload();
        if (edited != null) {
          toaster.show('수정했어요', kind: AppToastKind.success);
        }
      case _CategoryAction.reorder:
        await showMyDietCategoryReorderSheet(context);
        _reload();
      case _CategoryAction.delete:
        await _deleteCategory(category);
    }
  }

  /// 카테고리만 지운다. 담은 음식은 마이 식단에 남는다고 먼저 알린다.
  Future<void> _deleteCategory(MyDietCategory category) async {
    final toaster = AppToaster.of(context);
    final name = withObjectParticle(category.name);
    final confirmed = await showConfirmDialog(
      context,
      title: '$name 삭제할까요?',
      message: '담긴 음식은 마이 식단에 남아요.',
      confirmLabel: '삭제',
      destructive: true,
      barrierDismissible: false,
    );
    if (!confirmed) return;
    FirestoreService.removeMyDietCategory(category.id);
    _reload();
    if (mounted) _select(null);
    toaster.show('$name 삭제했어요');
  }

  /// 카드 메뉴의 '카테고리'. 고를 카테고리가 없으면 만들기부터 열고, 만든 곳에 이
  /// 음식을 담는다.
  Future<void> _openItemCategories(MyDietItem item) async {
    final toaster = AppToaster.of(context);
    if (_categories.isEmpty) {
      final created = await showMyDietCategoryForm(context, itemIds: [item.id]);
      _reload();
      if (created != null) {
        toaster.show('${created.name}에 담았어요', kind: AppToastKind.success);
      }
      return;
    }
    final saved = await showMyDietItemCategorySheet(context, item);
    // 저장하지 않고 닫아도 그 안에서 카테고리를 만들었을 수 있다.
    _reload();
    if (saved) toaster.show('저장했어요', kind: AppToastKind.success);
  }

  /// 제목 줄 오른쪽 '추가': 옅은 남색 작은 알약(보이는 높이 32, 탭 영역 48).
  /// 오른쪽 끝이 아래 카드와 맞는다. 읽기 도구에는 '음식 추가'로 읽힌다(빈 상태
  /// 버튼과 같은 이름).
  Widget _titleAddButton({Key? key, required VoidCallback onPressed}) {
    return TextButton.icon(
      key: key,
      onPressed: onPressed,
      style: AppButtonStyles.pillTonalSmall,
      icon: const Icon(LucideIcons.plus, size: AppSizes.iconXs),
      label: const Text('추가', semanticsLabel: '음식 추가'),
    );
  }

  /// 빈 상태의 '음식 추가'(Figma 48절 가): 채운 알약. 색은 테마의
  /// 채운 주 버튼과 같은 밤색이다.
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
      MaterialPageRoute(
        builder: (_) => FoodDetailScreen(
          food: item.food,
          onSaveServing: (amount) => _saveServing(item, amount),
        ),
      ),
    );
    if (!mounted || record == null) return;
    final onRecord = widget.onRecord;
    if (onRecord != null) {
      await onRecord(record);
    } else {
      Navigator.pop(context, record);
    }
  }

  /// 상세의 '이 양을 마이 식단에 저장': 기준량만 [amount]로 바꾼다. 상세를 연 사이
  /// 다른 기기에서 이름이나 영양을 고쳤을 수 있어 지금 저장된 음식을 고친다.
  /// 그사이 지워졌으면 null.
  FoodItem? _saveServing(MyDietItem item, double amount) {
    final now = FirestoreService.loadMyDiet()
        .where((e) => e.id == item.id)
        .firstOrNull
        ?.food;
    if (now == null) {
      _reload();
      return null;
    }
    // 이름과 영양이 그대로면 상세를 열 때의 음식에서 셈한다. 고쳤다가 처음 양으로
    // 되돌리면 "1개(55g)"도 되살아난다.
    final unchanged =
        now.name == item.food.name &&
        now.foodCode == item.food.foodCode &&
        now.hasSameNutrition(item.food);
    final food = (unchanged ? item.food : now).withServing(
      amount,
      isManual: item.isManual,
    );
    final updated = FirestoreService.updateMyDietItem(item.id, food);
    _reload();
    return updated ? food : null;
  }

  /// 카드의 '⋯'를 누르거나 카드를 길게 누르면, 카드를 덮개 위 그 자리에 두고
  /// 바로 아래(자리가 모자라면 위)에 '수정'·'카테고리'·'삭제'를 카드 오른쪽 끝에
  /// 맞춰 띄운다(Figma 20절 G, 60절 60-8). push 한 화면에는 '카테고리'가 없고,
  /// 검색한 음식에는 '수정'이 없다([MyDietItem.isEditable]).
  Future<void> _openItemMenu(MyDietItem item, Rect card) async {
    final action = await showAnchoredMenu<_ItemAction>(
      context,
      anchor: card,
      // 덮개 위에 그릴 모양. 눌리지 않으므로 동작은 비운다.
      anchorChild: MyDietCard(item: item, onTap: () {}, onMenu: (_) {}),
      align: AnchoredMenuAlign.end,
      items: [
        if (item.isEditable)
          const AnchoredMenuItem(
            icon: LucideIcons.pencil,
            label: '수정',
            value: _ItemAction.edit,
          ),
        if (_inTab)
          const AnchoredMenuItem(
            icon: LucideIcons.folder,
            label: '카테고리',
            value: _ItemAction.category,
          ),
        const AnchoredMenuItem(
          icon: LucideIcons.trash2,
          label: '삭제',
          value: _ItemAction.delete,
          tone: MenuPillTone.danger,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _ItemAction.edit:
        await _edit(item);
      case _ItemAction.category:
        await _openItemCategories(item);
      case _ItemAction.delete:
        await _delete(item);
    }
  }

  /// 음식 수정(Figma 20절 I). 이름·기준량·탄단지를 모두 채워 연다. 검색한 음식은
  /// 메뉴에 '수정'이 없어 여기로 오지 않는다. 기준량을 바꿔도 탄단지는 적힌 값
  /// 그대로다(비율대로 바꾸는 것은 상세의 '이 양을 마이 식단에 저장').
  /// 고친 결과가 다른 항목과 같은 음식이 되면 시트에서 막는다.
  Future<void> _edit(MyDietItem item) async {
    final toaster = AppToaster.of(context);
    FoodItem edited(FoodRecord record) =>
        item.food.withEdits(record, isManual: item.isManual);
    final result = await showFoodEntrySheet(
      context,
      DirectRecordSheet(
        title: '음식 수정',
        amountLabel: '기준량',
        submitLabel: '저장',
        initialFood: item.food,
        validate: (record) =>
            FirestoreService.isInMyDiet(edited(record), exceptId: item.id)
            ? _duplicateMessage
            : null,
      ),
    );
    if (result == null) return;
    // 시트가 열린 동안 다른 기기에서 지웠으면 고칠 항목이 없다. 목록만 다시
    // 읽어 사라진 것을 보이고, 고쳤다고 알리지 않는다.
    final updated = FirestoreService.updateMyDietItem(
      item.id,
      edited(result.record),
    );
    _reload();
    if (updated) toaster.show('수정했어요', kind: AppToastKind.success);
  }

  /// 삭제 확인(Figma 20절 H-1) 뒤 지우고 알린다(H-2). 기록한 식사는 그대로다.
  Future<void> _delete(MyDietItem item) async {
    final toaster = AppToaster.of(context);
    final name = item.food.name;
    final confirmed = await showConfirmDialog(
      context,
      title: '${withObjectParticle(name)} 삭제할까요?',
      message: '기록한 식단은 그대로 남아요.',
      confirmLabel: '삭제',
      destructive: true,
      barrierDismissible: false,
    );
    if (!confirmed) return;
    FirestoreService.removeFromMyDietById(item.id);
    _reload();
    toaster.show('${withObjectParticle(name)} 삭제했어요');
  }

  /// 게스트의 '로그인하기'. 계정을 이으면(같은 uid) 그 자리에서 마이 식단
  /// 목록으로 바뀐다. 다른 계정으로 넘어가면 [runGuestUpgrade]가 화면을 루트까지
  /// 걷어낸다.
  Future<void> _login() async {
    await runMyDietGuestUpgrade(context, source: 'my_diet');
    _reload();
  }

  /// 게스트 화면(Figma 28절 J-1·J-4). 글자를 키우면 길어지므로 스크롤한다.
  Widget _buildGuestLock(double bottomInset) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        _inTab ? AppSpacing.xxs : AppSpacing.sm,
        AppSpacing.screenHorizontal,
        AppSpacing.sm + bottomInset,
      ),
      children: [
        if (_inTab) const AppPageTitle('마이 식단'),
        _MyDietGuestLock(onLogin: _login),
      ],
    );
  }

  /// 빈 상태. 탭은 제목 줄(오른쪽 '추가'는 숨긴다) 아래 가운데에 쓰임새와
  /// '음식 추가', 검색에서 push 한 화면은 채우는 방법(검색 결과의 별)만 둔다.
  Widget _buildEmpty(double bottomInset) {
    if (!_inTab) {
      return const _MyDietEmptyState(
        headline: '아직 저장한 음식이 없어요',
        message: '검색 결과에서 별을 누르면 여기에\u00A0모여요',
      );
    }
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
              headline: _purposeHeadline,
              // '음식 추가'로 여는 검색에는 별이 없다('+'다). 별은 식사를
              // 기록하는 검색에 있어 "식사를 기록할 때"라고 쓴다.
              message: '식사를 기록할 때 별을 눌러도\u00A0저장돼요',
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

  /// 저장한 음식이 있을 때: (탭이면 제목 줄) + 위에 고정되는 카테고리 줄 + 카드.
  ///
  /// 세로 스크롤에 controller 를 지정하지 않는다: 셸이 내려 주는
  /// `PrimaryScrollController`로 메뉴바를 다시 눌렀을 때 맨 위로 간다.
  Widget _buildList(double bottomInset) {
    // 식사를 기록하는 중에 연 화면은 거를 카테고리가 있을 때만 줄을 둔다.
    final showsBar = _inTab || _categories.isNotEmpty;
    final selected = _selected;
    final ids = selected?.itemIds.toSet();
    final items = ids == null
        ? _items
        : _items.where((e) => ids.contains(e.id)).toList();
    return CustomScrollView(
      slivers: [
        if (_inTab)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.xxs,
              AppSpacing.screenHorizontal,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: AppPageTitle(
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
              ),
            ),
          ),
        if (showsBar)
          PinnedHeaderSliver(
            // 밑으로 지나가는 카드가 비치지 않게 화면 바탕을 깐다.
            child: ColoredBox(
              color: AppColors.bgApp,
              child: MyDietCategoryBar(
                categories: _categories,
                selectedId: selected?.id,
                onSelected: _select,
                onCreate: _inTab ? _createCategory : null,
                onMenu: _inTab ? _openCategoryMenu : null,
              ),
            ),
          ),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: _buildEmptyCategory(selected!),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              showsBar ? AppSpacing.xs : AppSpacing.sm,
              AppSpacing.screenHorizontal,
              AppSpacing.sm + bottomInset,
            ),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
              itemBuilder: (context, index) {
                final item = items[index];
                return MyDietCard(
                  item: item,
                  onTap: () => _openDetail(item),
                  onMenu: (card) => _openItemMenu(item, card),
                  menuLabel: [
                    if (item.isEditable) '수정',
                    if (_inTab) '카테고리',
                    '삭제',
                  ].join('·'),
                );
              },
            ),
          ),
        // 화면보다 짧은 목록도 제목 줄만큼은 스크롤되게 모자란 만큼 채운다. 없으면
        // 내린 채로 음식이 적은 카테고리를 골랐을 때 알약 줄이 도로 내려온다.
        if (_inTab)
          SliverLayoutBuilder(
            builder: (context, constraints) => SliverToBoxAdapter(
              child: SizedBox(
                height: math.max(
                  0,
                  constraints.viewportMainAxisExtent +
                      _titleExtent -
                      constraints.precedingScrollExtent,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 담은 음식이 없는 카테고리(60-5). push 한 화면에는 고르는 버튼이 없어 어디서
  /// 담는지 알린다.
  Widget _buildEmptyCategory(MyDietCategory category) => _MyDietEmptyState(
    headline: '아직 담은 음식이 없어요',
    message: _inTab
        ? '저장한 음식을 골라 여기에 모아보세요'
        : '마이\u00A0식단 탭에서 음식을 골라 담을 수 있어요',
    action: _inTab
        ? FilledButton.icon(
            onPressed: () => _pickFoods(category),
            icon: const Icon(LucideIcons.listChecks, size: AppSizes.iconSm),
            label: const Text('음식 고르기'),
          )
        : null,
  );

  @override
  Widget build(BuildContext context) {
    // 아래 안전 영역. 탭에서는 내용 위에 뜬 하단 메뉴바와 기록 버튼의 높이다.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // 바탕은 다른 탭처럼 테마의 bgApp, 카드는 흰 면(bgSurface)이다.
    return Scaffold(
      // 탭: 고정 바 없이 제목을 본문 첫 줄에 두고 함께 스크롤한다(AppPageTitle).
      // 검색에서 push: 뒤로 가기가 있어야 하므로 고정 바를 둔다.
      appBar: _inTab
          ? null
          : AppBar(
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
          // 게스트인지는 그릴 때마다 읽는다. 다른 탭(설정)에서 로그인하고
          // 돌아오면 셸이 탭을 다시 그려 목록으로 바뀐다.
          child: AuthService.isGuest
              ? _buildGuestLock(bottomInset)
              : _items.isEmpty
              ? _buildEmpty(bottomInset)
              : _buildList(bottomInset),
        ),
      ),
    );
  }
}

/// 게스트 화면의 예시 카드 한 장. 보여 주기만 하므로 카드에 쓰는 값만 채운다.
MyDietItem _example(
  String name, {
  required String unitName,
  required double grams,
  required double kcal,
  required double carb,
  required double protein,
  required double fat,
}) => MyDietItem(
  id: 'example-$name',
  food: FoodItem.fromJson({
    'name': name,
    'rawServingSize': '${grams.round()}g',
    'servingAmount': grams,
    'servingUnit': 'g',
    'unitName': unitName,
    'kcal': kcal,
    'carb': carb,
    'protein': protein,
    'fat': fat,
  }),
);

/// 게스트 화면의 예시 카드 3장(Figma 28절 J-1).
final List<MyDietItem> _guestExamples = [
  _example(
    '닭가슴살 샐러드',
    unitName: '팩',
    grams: 210,
    kcal: 245,
    carb: 12,
    protein: 32,
    fat: 7,
  ),
  _example(
    '그릭요거트',
    unitName: '개',
    grams: 100,
    kcal: 95,
    carb: 6,
    protein: 10,
    fat: 3,
  ),
  _example(
    '삶은 계란',
    unitName: '개',
    grams: 55,
    kcal: 80,
    carb: 1,
    protein: 7,
    fat: 5,
  ),
];

/// 게스트 화면(Figma 28절 J-1·J-4): '예시' 꼬리표와 예시 카드 3장, 문구 두 줄,
/// 채운 '로그인하기'. 예시는 누를 수 없고 읽기 도구도 건너뛴다(아래 문구가
/// 무엇을 하는 곳인지 말한다).
/// 게스트 예시 카드 밑 세로 '⋮'. Lucide `ellipsisVertical`은 점이 작고 사이가
/// 좁아, 점 크기와 간격을 정해 직접 그린다.
class _MoreDots extends StatelessWidget {
  const _MoreDots();

  @override
  Widget build(BuildContext context) {
    const dot = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.textMuted,
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(dimension: AppSizes.moreDot),
    );
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        SizedBox(height: AppSizes.moreDotGap),
        dot,
        SizedBox(height: AppSizes.moreDotGap),
        dot,
      ],
    );
  }
}

/// 마이 식단을 왜 쓰는지 한 줄. 게스트 화면과 탭의 빈 상태가 같이 쓴다.
///
/// 줄바꿈은 [keepAll]이 띄어쓰기에서만 하고, 문장 가운데에 `\n`은 넣지
/// 않는다(DESIGN_RULES 8절). "바로 기록해요"는 줄 끝에 "기록해요"만 남지
/// 않게 줄바꿈 없는 띄어쓰기로 묶는다.
const String _purposeHeadline = '자주 먹는 음식을 모아두고 바로\u00A0기록해요';

/// 가운데 맞춘 제목 한 줄과 설명 한 줄. 게스트 화면과 빈 상태가 같은 모양을 쓴다.
class _MyDietIntro extends StatelessWidget {
  const _MyDietIntro({required this.headline, required this.message});

  final String headline;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          keepAll(headline),
          semanticsLabel: headline,
          textAlign: TextAlign.center,
          style: AppTextStyles.title.copyWith(
            color: AppColors.textStrong,
            height: AppLineHeight.normal,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          keepAll(message),
          semanticsLabel: message,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(
            color: AppColors.textSecondary,
            height: AppLineHeight.normal,
          ),
        ),
      ],
    );
  }
}

class _MyDietGuestLock extends StatelessWidget {
  const _MyDietGuestLock({required this.onLogin});

  final VoidCallback onLogin;

  /// "마이 식단"은 이름이라 줄바꿈 없는 띄어쓰기로 묶는다.
  static const String _message = '로그인하면 마이\u00A0식단을 쓸 수 있어요';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: IgnorePointer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: GreyTag('예시'),
                ),
                for (final item in _guestExamples) ...[
                  const SizedBox(height: AppSpacing.xs),
                  MyDietCard(
                    item: item,
                    onTap: null,
                    onMenu: null,
                    starred: true,
                  ),
                ],
                // 카드가 아래로 더 이어진다는 표시. 실제 목록이 아니라 예시라는
                // 것을 더 분명히 한다.
                const SizedBox(height: AppSpacing.xs),
                const Center(child: _MoreDots()),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const _MyDietIntro(headline: _purposeHeadline, message: _message),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          style: AppButtonStyles.primaryCta,
          onPressed: onLogin,
          child: const Text('로그인하기'),
        ),
      ],
    );
  }
}

/// 빈 상태(Figma 48절 가·나, 633:10): 제목, 채우는 방법 한 줄,
/// 채우는 버튼 하나. 글자를 키워 자리가 모자라면 스크롤한다.
class _MyDietEmptyState extends StatelessWidget {
  const _MyDietEmptyState({
    required this.headline,
    required this.message,
    this.action,
  });

  final String headline;
  final String message;

  /// 탭에서는 '음식 추가'. 검색에서 push 한 화면에는 없다.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MyDietIntro(headline: headline, message: message),
            if (action case final action?) ...[
              const SizedBox(height: AppSpacing.lg),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
