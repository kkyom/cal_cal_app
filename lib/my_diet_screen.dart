import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'responsive_content.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

String _fmt(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  if ((v - v.round()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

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
enum _AddChoice { search, manual }

/// 카드 '⋯'·길게 누르기 메뉴에서 고른 것.
enum _ItemAction { edit, delete }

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

  /// 카드의 '⋯'를 누르거나 카드를 길게 누르면, 카드를 덮개 위 그 자리에 두고
  /// 바로 아래(자리가 모자라면 위)에 '수정'·'삭제'를 카드 오른쪽 끝에 맞춰
  /// 띄운다(Figma 20절 G).
  Future<void> _openItemMenu(MyDietItem item, Rect card) async {
    final action = await showAnchoredMenu<_ItemAction>(
      context,
      anchor: card,
      // 덮개 위에 그릴 모양. 눌리지 않으므로 동작은 비운다.
      anchorChild: _MyDietCard(item: item, onTap: () {}, onMenu: (_) {}),
      align: AnchoredMenuAlign.end,
      items: const [
        AnchoredMenuItem(
          icon: LucideIcons.pencil,
          label: '수정',
          value: _ItemAction.edit,
        ),
        AnchoredMenuItem(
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
      case _ItemAction.delete:
        await _delete(item);
    }
  }

  /// 음식 수정(Figma 20절 I). 직접 입력한 음식은 모든 칸을 채워 열고, 검색한
  /// 음식은 이름과 기준량만 고친다(영양은 1g(ml)당 값으로 다시 셈한다).
  /// 고친 결과가 다른 항목과 같은 음식이 되면 시트에서 막는다.
  Future<void> _edit(MyDietItem item) async {
    final toaster = AppToaster.of(context);
    final locked = !item.isManual;
    FoodItem edited(FoodRecord record) => locked
        ? item.food.withServing(
            name: record.name,
            amount: record.sourceLoggedAmount!,
          )
        : FoodItem.fromFoodRecordAtLoggedAmount(record);
    final result = await showFoodEntrySheet(
      context,
      DirectRecordSheet(
        title: '음식 수정',
        amountLabel: '기준량',
        submitLabel: '저장',
        initialFood: item.food,
        nutritionLocked: locked,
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

  @override
  Widget build(BuildContext context) {
    // 탭: 고정 바 없이 제목을 본문 첫 줄에 두고 함께 스크롤한다(AppPageTitle).
    // 검색에서 push: 뒤로 가기가 있어야 하므로 고정 바를 둔다.
    final titleRows = _inTab ? 1 : 0;
    // 아래 안전 영역. 탭에서는 내용 위에 뜬 하단 메뉴바와 기록 버튼의 높이다.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // 바탕은 다른 탭처럼 테마의 bgApp, 카드는 흰 면(bgSurface)이다.
    return Scaffold(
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
                    return _MyDietCard(
                      item: item,
                      onTap: () => _openDetail(item),
                      onMenu: (card) => _openItemMenu(item, card),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// 마이 식단 카드 한 장(Figma 20절 A, 45절 가-2): (브랜드 작게) /
/// 이름(직접 입력이면 꼬리표) / 기준량 + kcal / 탄단지(점 없이 간격으로
/// 가른다), 오른쪽 '⋯'. 브랜드가 없는 음식은 그 줄을 만들지 않는다. 카드를 누르면
/// [onTap](상세에서 양을 정해 기록), 길게 누르거나(햅틱) '⋯'를 누르면 [onMenu]에
/// 카드 자리(전역 좌표)를 넘긴다. [onMenu]가 null 이면(게스트 예시 카드) '⋯'를 두지 않는다.
class _MyDietCard extends StatelessWidget {
  const _MyDietCard({
    required this.item,
    required this.onTap,
    required this.onMenu,
    this.starred = false,
  });

  final MyDietItem item;
  final VoidCallback? onTap;
  final ValueChanged<Rect>? onMenu;

  /// 메뉴('⋯')가 없는 카드의 오른쪽 끝에 채운 별을 둔다. 게스트 예시 카드가
  /// "마이 식단에 저장한 음식"처럼 보이게 한다.
  final bool starred;

  void _openMenu(BuildContext context, {bool haptic = false}) {
    final onMenu = this.onMenu;
    final box = context.findRenderObject();
    if (onMenu == null || box is! RenderBox || !box.hasSize) return;
    if (haptic) unawaited(HapticFeedback.mediumImpact());
    onMenu(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final food = item.food;
    final hasMenu = onMenu != null;
    final hasStar = starred && !hasMenu;
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Row(
        children: [
          Expanded(
            // 읽기 도구에는 글자 묶음이 버튼 하나로 읽히고, '⋯'는 따로 읽힌다.
            child: MergeSemantics(
              child: Semantics(
                button: true,
                onLongPressHint: '메뉴 열기',
                child: InkWell(
                  onTap: onTap,
                  onLongPress: hasMenu
                      ? () => _openMenu(context, haptic: true)
                      : null,
                  borderRadius: hasMenu
                      ? const BorderRadius.horizontal(
                          left: Radius.circular(AppRadius.lg),
                        )
                      : BorderRadius.circular(AppRadius.lg),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      hasMenu
                          ? AppSpacing.xxs
                          : hasStar
                              ? AppSpacing.xs
                              : AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 이름이 같은 다른 회사 상품을 가른다.
                        if (food.brand.isNotEmpty) FoodBrandLine(food.brand),
                        // 이름이 길면 꼬리표는 다음 줄로 내려간다.
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xxs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              food.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.body.copyWith(
                                color: AppColors.textStrong,
                                fontWeight: AppFontWeight.bold,
                              ),
                            ),
                            if (item.isManual) const _GreyTag('직접 입력'),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        FoodServingKcalLine(
                          serving: food.servingLabel,
                          kcal: _fmt(food.kcal),
                          style: AppTextStyles.small,
                        ),
                        FoodMacroLine(
                          carb: _fmt(food.carb),
                          protein: _fmt(food.protein),
                          fat: _fmt(food.fat),
                          style: AppTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasMenu)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xxs),
              child: IconButton(
                onPressed: () => _openMenu(context),
                icon: const Icon(LucideIcons.ellipsis),
                iconSize: AppSizes.iconMd,
                color: AppColors.textSecondary,
                tooltip: '수정·삭제',
              ),
            ),
          if (hasStar)
            const Padding(
              padding: EdgeInsets.only(right: AppSpacing.md),
              // 채운 별이 있어야 해서 Lucide(선만 있음) 대신 Material 별을 쓴다
              // (검색 화면의 '저장됨' 별과 같다).
              child: Icon(
                Icons.star_rounded,
                size: AppSizes.iconMd,
                color: AppColors.accentStar,
              ),
            ),
        ],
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
                  child: _GreyTag('예시'),
                ),
                for (final item in _guestExamples) ...[
                  const SizedBox(height: AppSpacing.xs),
                  _MyDietCard(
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

/// 회색 꼬리표. 직접 입력한 음식의 이름 옆 '직접 입력'(Figma 20절 A)과 게스트
/// 예시 카드 위 '예시'(28절 J-1)가 같은 모양을 쓴다.
class _GreyTag extends StatelessWidget {
  const _GreyTag(this.label);

  final String label;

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
        label,
        maxLines: 1,
        style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}
