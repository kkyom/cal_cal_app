import 'dart:async';
import 'dart:convert' show jsonDecode;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'analytics_service.dart';
import 'auth_service.dart';
import 'direct_record_sheet.dart';
import 'firestore_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'food_merge.dart';
import 'food_photo_analysis_screen.dart';
import 'food_search_warmup.dart';
import 'guest_upgrade.dart';
import 'keyboard_dismiss.dart';
import 'models.dart';
import 'my_diet_category.dart';
import 'my_diet_screen.dart';
import 'number_text.dart';
import 'nutrition_label_scan_screen.dart';
import 'nutrition_scan_quota.dart';
import 'paywall_screen.dart';
import 'responsive_content.dart';
import 'scan_source_widgets.dart';
import 'search_feedback_service.dart';
import 'search_feedback_sheet.dart';
import 'support_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

part 'my_diet_search_screen.dart';

const Duration _kSearchDebounce = Duration(milliseconds: 500);

/// `searchFood`가 배포된 리전(콘솔과 동일).
const String _kFirebaseFunctionsRegion = 'asia-northeast3';

const String _kSearchUserError =
    '식품 정보를 불러오지 못했어요.\n잠시 후 다시 시도해주세요.';

typedef OnFoodRecordAdd = void Function(FoodRecord food, {bool clearSearch});

String _searchErrorForUser(String detail) {
  debugPrint('식품 검색 오류: $detail');
  return _kSearchUserError;
}

String _fmt(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  if ((v - v.round()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

List<Map<dynamic, dynamic>> _normalizeItemRows(dynamic items) {
  if (items == null) return const [];
  if (items is List) {
    return items
        .whereType<Map>()
        .map((e) => Map<dynamic, dynamic>.from(e))
        .toList();
  }
  if (items is Map) {
    final m = Map<dynamic, dynamic>.from(items);
    if (m.containsKey('item')) {
      final it = m['item'];
      if (it is List) {
        return it
            .whereType<Map>()
            .map((e) => Map<dynamic, dynamic>.from(e))
            .toList();
      }
      if (it is Map) {
        return [Map<dynamic, dynamic>.from(it)];
      }
      return const [];
    }
    return [m];
  }
  return const [];
}

bool _mapLooksLikeGoKrApi(Map<dynamic, dynamic> m) =>
    m.containsKey('I2790') ||
    m.containsKey('response') ||
    (m.containsKey('header') && m.containsKey('body'));

Map<dynamic, dynamic>? _unwrapCallablePayload(dynamic data) {
  dynamic d = data;
  if (d is String) {
    final s = d.trim();
    if (s.isEmpty) return null;
    try {
      d = jsonDecode(s);
    } catch (_) {
      return null;
    }
  }
  if (d is! Map) return null;
  Map<dynamic, dynamic> m = Map<dynamic, dynamic>.from(d);

  if (_mapLooksLikeGoKrApi(m)) return m;

  for (final wrap in ['data', 'result', 'payload']) {
    final inner = m[wrap];
    if (inner is Map) {
      final im = Map<dynamic, dynamic>.from(inner);
      if (_mapLooksLikeGoKrApi(im)) return im;
      final inner2 = im['data'];
      if (inner2 is Map) {
        final im2 = Map<dynamic, dynamic>.from(inner2);
        if (_mapLooksLikeGoKrApi(im2)) return im2;
      }
    }
  }

  for (final e in m.entries) {
    final lc = e.key.toString().toLowerCase();
    if (lc == 'response' && e.value is Map) {
      return {'response': e.value};
    }
    if (lc == 'i2790' && e.value is Map) {
      return {'I2790': e.value};
    }
  }

  if (m.containsKey('body') && m['body'] is Map) {
    final hdr = m['header'];
    return {
      'response': {
        'header': hdr is Map
            ? hdr
            : const {'resultCode': '00', 'resultMsg': ''},
        'body': m['body'],
      },
    };
  }

  return m;
}

({List<FoodItem> items, String? error}) _parseHeaderAndBodyMaps(
  Map<dynamic, dynamic> header,
  Map<dynamic, dynamic> body,
  String fallbackQuery,
) {
  final code = header['resultCode']?.toString() ?? '';
  if (code.isNotEmpty && code != '00' && code != '03') {
    final msg = header['resultMsg']?.toString() ?? '';
    return (
      items: const [],
      error: _searchErrorForUser(
        msg.isNotEmpty ? msg : '검색 결과를 불러올 수 없어요 ($code)',
      ),
    );
  }
  final b = Map<dynamic, dynamic>.from(body);
  final rows = <Map<dynamic, dynamic>>[
    ..._normalizeItemRows(b['items']),
    ..._normalizeItemRows(b['item']),
  ];
  final items = <FoodItem>[];
  for (final r in rows) {
    items.add(FoodItem.fromApiRow(r, fallbackQuery));
  }
  return (items: items, error: null);
}

({List<FoodItem> items, String? error}) _parseSearchFoodPayload(
  dynamic data,
  String fallbackQuery,
) {
  final root = _unwrapCallablePayload(data);
  if (root == null) {
    final hint = data == null
        ? 'null'
        : '${data.runtimeType}${data is String ? " (JSON 파싱 실패 가능)" : ""}';
    return (
      items: const [],
      error: _searchErrorForUser('응답 형식이 올바르지 않아요. ($hint)'),
    );
  }

  final i2790 = root['I2790'];
  if (i2790 is Map) {
    final block = Map<dynamic, dynamic>.from(i2790);
    final result = block['RESULT'];
    if (result is Map) {
      final code = result['CODE']?.toString();
      final msg = result['MSG']?.toString();
      if (code != null && code != 'INFO-000') {
        return (
          items: const [],
          error: _searchErrorForUser(
            (msg != null && msg.isNotEmpty)
                ? msg
                : '검색 결과를 불러올 수 없어요 ($code)',
          ),
        );
      }
    }
    final rowsDyn = block['row'];
    if (rowsDyn is! List) {
      return (items: const [], error: null);
    }
    final items = <FoodItem>[];
    for (final r in rowsDyn) {
      if (r is! Map) continue;
      items.add(
        FoodItem.fromApiRow(Map<dynamic, dynamic>.from(r), fallbackQuery),
      );
    }
    return (items: items, error: null);
  }

  final response = root['response'];
  if (response is Map) {
    final resp = Map<dynamic, dynamic>.from(response);
    final header = resp['header'];
    final body = resp['body'];
    if (header is Map && body is Map) {
      return _parseHeaderAndBodyMaps(
        Map<dynamic, dynamic>.from(header),
        Map<dynamic, dynamic>.from(body),
        fallbackQuery,
      );
    }
    if (body is Map) {
      return _parseHeaderAndBodyMaps(
        header is Map
            ? Map<dynamic, dynamic>.from(header)
            : const {'resultCode': '00', 'resultMsg': ''},
        Map<dynamic, dynamic>.from(body),
        fallbackQuery,
      );
    }
    return (
      items: const [],
      error: _searchErrorForUser('응답에 body가 없습니다.'),
    );
  }

  final h = root['header'];
  final b = root['body'];
  if (h is Map && b is Map) {
    return _parseHeaderAndBodyMaps(
      Map<dynamic, dynamic>.from(h),
      Map<dynamic, dynamic>.from(b),
      fallbackQuery,
    );
  }

  final keys = root.keys.map((k) => k.toString()).take(12).join(', ');
  return (
    items: const [],
    error: _searchErrorForUser(
      '지원하지 않는 응답 형식입니다. 최상위 키: ${keys.isEmpty ? "(없음)" : keys}',
    ),
  );
}

FirebaseFunctions _firebaseFunctionsForSearch() {
  final r = _kFirebaseFunctionsRegion.trim();
  if (r.isEmpty) return FirebaseFunctions.instance;
  return FirebaseFunctions.instanceFor(region: r);
}


/// 검색어 하나로 식품을 찾는다. 실패는 던지지 않고 사용자 문구([String] error)로
/// 돌려준다.
typedef FoodSearchRequest = Future<({List<FoodItem> items, String? error})>
    Function(String query);

Future<({List<FoodItem> items, String? error})> _searchRemote(
  String q,
) async {
  try {
    // 깨우기가 아직 진행 중이면 끝난 뒤에 보낸다. 지금 보내면 준비 안 된
    // 다른 인스턴스로 가서 더 오래 걸린다.
    await FoodSearchWarmup.whenSettled();
    final fn = _firebaseFunctionsForSearch();
    final callable = fn.httpsCallable(
      'searchFood',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
    );
    final res = await callable.call({'query': q, 'searchQuery': q});
    return _parseSearchFoodPayload(res.data, q);
  } on FirebaseFunctionsException catch (e) {
    return (
      items: const <FoodItem>[],
      error: _searchErrorForUser(
        '[${e.code}] ${e.message ?? '검색 중 오류가 발생했습니다.'}',
      ),
    );
  } catch (e, st) {
    return (
      items: const <FoodItem>[],
      error: _searchErrorForUser('검색 중 오류가 발생했습니다. $e\n$st'),
    );
  }
}

// --- 음식 검색 화면 ---
class FoodSearchScreen extends StatefulWidget {
  final String mealName;
  final List<FoodRecord> initialFoods;

  /// 테스트에서 Cloud Function 대신 쓸 검색 함수. null 이면 `searchFood`.
  final FoodSearchRequest? search;

  const FoodSearchScreen({
    super.key,
    required this.mealName,
    this.initialFoods = const [],
    @visibleForTesting this.search,
  });

  @override
  State<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends State<FoodSearchScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _hasQuery = false;
  bool _isSearchFocused = false;

  /// 하단 "기록 완료" 버튼 아래 여백(안전 영역 위). 토스트가 이 버튼을 비킬 때도
  /// 같은 값을 쓴다.
  static const double _buttonBottomGap = AppSpacing.lg;

  late final List<FoodRecord> _recordedFoods;

  /// 지금 떠 있는 검색 결과와 그 검색어. 문의에 같이 보내고, 앱바의 문의
  /// 아이콘을 결과가 있을 때만 보이는 데 쓴다.
  ({String query, List<FoodItem> items})? _shownResults;

  /// 이 화면에서 새로 추가한 음식 → 추가 경로(`AnalyticsService.logMethod*`).
  /// 저장하고 나갈 때 최종 목록에 남은 것만 경로별로 세어 Analytics 에 보낸다.
  /// 같은 내용의 음식도 따로 세야 하므로 identity 맵을 쓴다.
  final Map<FoodRecord, String> _addMethods = Map.identity();

  /// 지금 검색어로 떠 있는 결과. 검색어를 지웠거나 바꾼 뒤(새 검색 중)라면 빈
  /// 목록이다.
  List<FoodItem> get _currentResults {
    final query = _searchCtrl.text.trim();
    final shown = _shownResults;
    if (query.isEmpty || shown == null || shown.query != query) {
      return const <FoodItem>[];
    }
    return shown.items;
  }

  /// 직접 기록 시트. '마이 식단에도 저장'을 켰으면 담으면서 마이 식단에도
  /// 직접 입력한 음식으로 저장하고, 토스트는 그 한 번만 띄운다. 게스트에게는
  /// 스위치를 두지 않는다(Figma 28절 J-5, 시트 위에 로그인 시트를 또 올리지
  /// 않는다).
  Future<void> _openDirectMemo() async {
    _searchFocus.unfocus();
    final result = await showDirectRecordSheet(
      context,
      offerMyDietSave: !AuthService.isGuest,
    );
    if (!mounted || result == null) return;
    _addFood(
      result.record,
      method: AnalyticsService.logMethodManual,
      toast: !result.saveToMyDiet,
    );
    if (result.saveToMyDiet) {
      FirestoreService.addToMyDiet(
        FoodItem.fromFoodRecordAtLoggedAmount(result.record),
        source: MyDietSource.manual,
      );
      // 담은 목록의 별을 채운 별로 다시 그린다.
      setState(() {});
      _showAddedToast('마이 식단에도 저장했어요');
    }
  }

  /// 검색 결과가 이상할 때 남기는 문의. 유형+메모를 받아 검색어·떠 있던 결과와
  /// 함께 서버에 남긴다([SearchFeedbackService]). 메일 앱은 열지 않는다.
  Future<void> _openSearchFeedbackSheet({String? initialCategory}) async {
    _searchFocus.unfocus();
    final query = _searchCtrl.text.trim();
    final shownResults = _currentResults;
    final toaster = AppToaster.of(context);
    final sent = await showSearchFeedbackSheet(
      context,
      shownResultCount: shownResults.length,
      initialCategory: initialCategory,
      onSend: (category, note) => SearchFeedbackService.submit(
        SearchFeedback(
          category: category,
          note: note,
          query: query,
          shownResults: shownResults,
        ),
      ),
    );

    if (sent == true) {
      toaster.show('문의를 보냈어요', kind: AppToastKind.success);
    }
  }

  /// "마이 식단"(즐겨찾는 음식) 목록에서 골라 현재 식사에 추가한다.
  Future<void> _openMyDiet() async {
    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(builder: (_) => const MyDietScreen()),
    );
    if (!mounted) return;
    if (record != null) {
      _addFood(record, method: AnalyticsService.logMethodMyDiet);
    } else {
      // 마이 식단 화면에서 별 아이콘으로 삭제만 하고 돌아왔을 수 있으니,
      // 기록 목록의 별 아이콘 상태(저장 여부)를 다시 그려 동기화한다.
      setState(() {});
    }
  }

  /// 사진으로 기록: 영양성분표를 읽거나(확인 화면에서 고친 뒤 담는다) 음식 사진을
  /// 분석해(결과에서 고친 뒤 담는다) 담은 목록에 넣는다.
  Future<void> _openPhotoRecord() async {
    _searchFocus.unfocus();

    // 시트에서 남은 횟수를 보여주므로, 다 썼어도 시트는 그대로 띄운다 —
    // 다 썼으면 시트가 선택지 대신 안내를 보인다.
    final quota = await fetchNutritionScanQuotaStatus();
    if (!mounted) return;

    final choice = await showPhotoRecordSheet(
      context,
      quota: quota,
      onSubscribe: paywallFromSheet(context),
      onWatchAd: closeSheetForPendingAdCharge,
    );
    if (choice == null || !mounted) return;

    if (choice.kind == PhotoRecordKind.foodPhoto) {
      final result = await Navigator.push<FoodPhotoLogResult>(
        context,
        MaterialPageRoute(
          builder: (_) => FoodPhotoAnalysisScreen(
            initialSource: choice.source,
            addToPendingList: true,
          ),
        ),
      );
      if (!mounted || result == null || result.foods.isEmpty) return;
      for (final food in result.foods) {
        _addFood(food, method: AnalyticsService.logMethodPhotoAi, toast: false);
      }
      _showAddedToast(
        result.foods.length == 1
            ? '음식을 추가했어요'
            : '음식 ${result.foods.length}개를 추가했어요',
      );
      return;
    }

    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => NutritionLabelScanScreen(initialSource: choice.source),
      ),
    );

    if (!mounted) return;
    if (record != null) {
      _addFood(record, method: AnalyticsService.logMethodLabelScan);
    }
  }

  double get _totalKcal => _recordedFoods.fold(0, (sum, f) => sum + f.kcal);
  double get _carbKcal => _recordedFoods.fold(0, (sum, f) => sum + f.carb * 4);
  double get _proteinKcal =>
      _recordedFoods.fold(0, (sum, f) => sum + f.protein * 4);
  double get _fatKcal => _recordedFoods.fold(0, (sum, f) => sum + f.fat * 9);

  double _macroPercent(double macroKcal) {
    if (_totalKcal == 0) return 0;
    return (macroKcal / _totalKcal * 100).clamp(0, 100);
  }

  /// [method] 기본값은 검색 결과에서 추가한 경우(검색 결과 위젯이
  /// [OnFoodRecordAdd] 로 이 함수를 그대로 받아 쓴다).
  void _addFood(
    FoodRecord food, {
    bool clearSearch = true,
    String method = AnalyticsService.logMethodSearch,
    bool toast = true,
  }) {
    setState(() {
      // 같은 식품은 섭취량을 합친다(마이 식단 탭 기록과 같은 규칙).
      final result = addOrMergeFood(_recordedFoods, food);
      _recordedFoods
        ..clear()
        ..addAll(result.foods);
      // 같은 음식을 더 먹은 것도 이번 추가로 센다(마지막 추가 경로 기준).
      if (result.replaced case final old?) _addMethods.remove(old);
      _addMethods[result.added] = method;

      if (clearSearch) {
        _searchCtrl.clear();
        _searchFocus.unfocus();
      }
    });
    if (toast) _showAddedToast('음식을 추가했어요');
  }

  void _showAddedToast(String message) {
    showAppToast(
      context,
      message,
      kind: AppToastKind.success,
      // 검색어를 지우면 하단 "기록 완료" 버튼이 다시 나타나므로 그 위로 띄운다.
      // 위 setState 안의 clear() 가 리스너로 _hasQuery 를 바로 갱신해 지금 값이
      // 맞다. 키보드가 있으면 이 화면은 줄어들지 않아 버튼이 키보드 밑에
      // 가려지므로 더하지 않는다(키보드가 내려가면 토스트가 버튼 위로 내려온다).
      extraBottomInset:
          _hasQuery ? 0 : _buttonBottomGap + AppSizes.primaryButtonHeight,
      extraBottomInsetWithKeyboard: 0,
    );
  }

  void _removeFood(int index) {
    setState(() => _recordedFoods.removeAt(index));
  }

  bool _sameFood(FoodRecord a, FoodRecord b) =>
      a.name == b.name &&
      a.carb == b.carb &&
      a.protein == b.protein &&
      a.fat == b.fat &&
      a.fiber == b.fiber &&
      a.kcalOverride == b.kcalOverride &&
      a.sourceLoggedAmount == b.sourceLoggedAmount &&
      // 이름과 영양이 같은 다른 회사 상품으로 바꾼 것도 변경이다.
      a.sourceFoodItemJson?['foodCode'] == b.sourceFoodItemJson?['foodCode'];

  bool get _hasChanges {
    final initial = widget.initialFoods;
    if (initial.length != _recordedFoods.length) return true;
    for (var i = 0; i < initial.length; i++) {
      if (!_sameFood(initial[i], _recordedFoods[i])) return true;
    }
    return false;
  }

  /// 버릴 것이 없어 확인 없이 나가도 되는가(음식이 없거나 바뀐 게 없다).
  ///
  /// 이때만 [PopScope]가 나가기를 풀어 준다. 늘 막아 두면 iOS 의 왼쪽 끝
  /// 스와이프가 시작조차 되지 않는다(막힌 스와이프는 확인 창도 띄우지 못한다).
  bool get _canLeaveFreely => _recordedFoods.isEmpty || !_hasChanges;

  /// 뒤로가기 / 스와이프: 저장하지 않고 나간다.
  /// 음식이 없거나 변경이 없으면 바로 닫고, 변경이 있으면 확인한다.
  Future<void> _discardAndLeave() async {
    if (_canLeaveFreely) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final discard = await showConfirmDialog(
      context,
      title: '저장하지 않고 나갈까요?',
      message: '변경한 내용은 저장되지 않아요.',
      confirmLabel: '나가기',
      barrierDismissible: false,
    );
    if (discard && mounted) Navigator.pop(context);
  }

  void _completeAndLeave() {
    unawaited(
      AnalyticsService.logMealsLoggedByMethod(
        countAddedByMethod(_recordedFoods, _addMethods),
      ),
    );
    Navigator.pop(context, _recordedFoods);
  }

  Future<void> _openRecordedFoodDetail(int index) async {
    final old = _recordedFoods[index];
    final item = FoodItem.fromFoodRecord(old);
    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailScreen(
          food: item,
          initialInputAmount: old.sourceLoggedAmount,
          editing: true,
        ),
      ),
    );
    if (!mounted) return;
    if (record != null) {
      // 양만 고친 경우에도 원래 추가 경로를 그대로 이어받는다.
      final method = _addMethods.remove(old);
      if (method != null) _addMethods[record] = method;
      setState(() => _recordedFoods[index] = record);
    }
  }

  @override
  void initState() {
    super.initState();
    // 앱을 켠 지 오래됐으면 검색 함수가 다시 내려가 있을 수 있다.
    FoodSearchWarmup.trigger();
    _recordedFoods = List.from(widget.initialFoods);
    _searchCtrl.addListener(() {
      setState(() => _hasQuery = _searchCtrl.text.trim().isNotEmpty);
    });
    _searchFocus.addListener(() {
      setState(() => _isSearchFocused = _searchFocus.hasFocus);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// 앱바 오른쪽 문의 아이콘. 결과가 떠 있을 때만 보이고, 없을 때도 자리(48)는
  /// 남겨 제목이 가운데에서 밀리지 않게 한다.
  Widget _feedbackAction() {
    if (_currentResults.isEmpty) {
      return const SizedBox(width: AppSizes.minTouch);
    }
    return IconButton(
      onPressed: _openSearchFeedbackSheet,
      icon: const Icon(LucideIcons.messageCircleQuestion),
      iconSize: AppSizes.iconNav,
      color: AppColors.textSecondary,
      tooltip: '검색 결과가 이상하면 알려주세요',
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasFoods = _recordedFoods.isNotEmpty;
    final bool showRecordedList = hasFoods && !_hasQuery && !_isSearchFocused;

    return Scaffold(
      // 검색창 포커스 시에도 하단 '기록 완료' 버튼이 제자리에 남도록 한다.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: AppBackButton(onPressed: _discardAndLeave),
        title: Text(widget.mealName),
        centerTitle: true,
        actions: [_feedbackAction()],
      ),
      body: PopScope(
        canPop: _canLeaveFreely,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _discardAndLeave();
        },
        child: ResponsiveContent(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 검색창 + 기록 방법 알약
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  AppSpacing.xs,
                  AppSpacing.screenHorizontal,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SearchField(
                      controller: _searchCtrl,
                      focusNode: _searchFocus,
                      hasQuery: _hasQuery,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _openMyDiet,
                          style: AppButtonStyles.pillTonal,
                          child: const Text('마이 식단'),
                        ),
                        TextButton(
                          onPressed: _openPhotoRecord,
                          style: AppButtonStyles.pillTonal,
                          child: const Text('사진으로 기록'),
                        ),
                        TextButton(
                          onPressed: _openDirectMemo,
                          style: AppButtonStyles.pillTonal,
                          child: const Text('직접 기록'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 검색 결과 / 기록 목록 / 빈 상태
              Expanded(
                child: _hasQuery
                    ? _RemoteSearchResults(
                        query: _searchCtrl.text,
                        search: widget.search ?? _searchRemote,
                        onResults: (query, items) => setState(
                          () => _shownResults = (query: query, items: items),
                        ),
                        itemBuilder: (context, item) =>
                            _MealResultCard(item: item, onAdd: _addFood),
                        noResultsBuilder: (context, query) => _NoResults(
                          onDirectRecord: _openDirectMemo,
                          onReportMissing: () => _openSearchFeedbackSheet(
                            initialCategory: SearchFeedbackCategory.missing,
                          ),
                        ),
                      )
                    : showRecordedList
                        ? _RecordedFoodList(
                            foods: _recordedFoods,
                            summary: _NutritionSummary(
                              totalKcal: _totalKcal,
                              carbPercent: _macroPercent(_carbKcal),
                              proteinPercent: _macroPercent(_proteinKcal),
                              fatPercent: _macroPercent(_fatKcal),
                            ),
                            onDelete: _removeFood,
                            onTapFood: _openRecordedFoodDetail,
                          )
                        : const _EmptyState(),
              ),

              // Center(child: AdBannerWidget(adUnitId: AdUnitIds.foodSearch)), // 광고 비활성화

              // 기록 완료 버튼 (검색 결과 목록이 아닐 때만 표시)
              if (!_hasQuery)
                SafeArea(
                  top: false,
                  // 키보드가 올라오면 아래 안전 영역이 0이 된다. 그대로 두면
                  // 버튼이 그만큼 내려앉고, 위 칸이 늘어나 가운데 안내(돋보기·
                  // 문구)까지 덜컥 내려간다.
                  maintainBottomViewPadding: true,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      AppSpacing.sm,
                      AppSpacing.screenHorizontal,
                      _buttonBottomGap,
                    ),
                    // 토스트가 버튼 위치를 계산할 수 있게 높이를 토큰으로 고정한다.
                    child: SizedBox(
                      height: AppSizes.primaryButtonHeight,
                      child: FilledButton(
                        onPressed: _completeAndLeave,
                        style: AppButtonStyles.primaryCta,
                        child: const Text('기록 완료'),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 검색창: 높이 48 알약, 흰 면 + 옅은 테두리, 왼쪽 돋보기, 글자가 있으면 지우기.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hasQuery,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasQuery;

  /// 화면이 열리자마자 키보드를 올린다(마이 식단 '음식 검색').
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.searchFieldHeight),
      padding: const EdgeInsets.only(left: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.search,
            size: AppSizes.iconMd,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              textInputAction: TextInputAction.search,
              cursorColor: AppColors.brandPrimary,
              style: AppTextStyles.bodyStrong.copyWith(
                color: AppColors.textStrong,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: '음식명을 검색하세요',
                hintStyle: AppTextStyles.body.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          if (hasQuery)
            // 앱 전체의 [KeyboardDismissWrapper] 는 손가락이 닿는 순간 키보드를
            // 내린다. 감싸지 않으면 내려갔다가 아래 requestFocus 로 다시 올라와
            // 깜빡인다.
            KeepKeyboardOnTap(
              child: IconButton(
                // 지운 뒤 바로 다른 말을 치게 키보드를 올려 둔다. '검색'을
                // 누르거나 결과를 끌어 키보드가 내려가 있었어도 다시 올린다.
                onPressed: () {
                  controller.clear();
                  focusNode.requestFocus();
                },
                // 칠한 원 안에 흰 x(iOS 검색창 모양). 원은 직접 칠하고 x만
                // Lucide 로 둬서 옆 돋보기와 같은 아이콘 묶음을 쓴다.
                icon: Container(
                  width: AppSizes.searchClearCircle,
                  height: AppSizes.searchClearCircle,
                  decoration: const BoxDecoration(
                    color: AppColors.searchClearFill,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.x,
                    size: AppSizes.searchClearGlyph,
                    color: AppColors.onSearchClear,
                  ),
                ),
                tooltip: '검색어 지우기',
              ),
            )
          else
            const SizedBox(width: AppSpacing.md),
        ],
      ),
    );
  }
}

/// 흰 카드(모서리 16, 그림자 없음). 누를 수 있으면 [onTap].
class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child, this.onTap, this.padding});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return Material(
      color: AppColors.bgSurface,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(AppSpacing.md),
          child: child,
        ),
      ),
    );
  }
}

/// 음식 카드에 붙는 별 아이콘 — 눌러서 "마이 식단"에 저장/삭제를 토글한다.
class _FavoriteStarButton extends StatefulWidget {
  final FoodItem food;

  const _FavoriteStarButton({required this.food});

  @override
  State<_FavoriteStarButton> createState() => _FavoriteStarButtonState();
}

class _FavoriteStarButtonState extends State<_FavoriteStarButton> {
  late bool _saved;

  @override
  void initState() {
    super.initState();
    _saved = FirestoreService.isInMyDiet(widget.food);
  }

  @override
  void didUpdateWidget(covariant _FavoriteStarButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.food != widget.food) {
      _saved = FirestoreService.isInMyDiet(widget.food);
    }
  }

  Future<void> _toggle() async {
    // 게스트는 마이 식단을 쓰지 못한다(Figma 28절 J-3). 저장하지 않고 로그인
    // 시트를 띄우고, 이 자리에서 계정을 이으면(같은 uid) 누른 음식을 저장한다.
    // 다른 계정으로 넘어가면 화면이 루트까지 걷히므로 저장하지 않는다.
    if (AuthService.isGuest) {
      final result =
          await runMyDietGuestUpgrade(context, source: 'my_diet_star');
      if (!mounted || result != GuestUpgradeResult.linked) return;
      FirestoreService.addToMyDiet(widget.food);
      setState(() => _saved = true);
      showAppToast(context, '마이 식단에 저장했어요', kind: AppToastKind.success);
      return;
    }
    final saving = !_saved;
    if (saving) {
      FirestoreService.addToMyDiet(widget.food);
    } else {
      FirestoreService.removeFromMyDietMatching(widget.food);
    }
    // 식품코드가 없는 예전 기록은 하나만 빠지므로, 같은 음식이 더 있으면 별이
    // 켜진 채로 남는다.
    setState(() => _saved = FirestoreService.isInMyDiet(widget.food));
    showAppToast(
      context,
      saving ? '마이 식단에 저장했어요' : '마이 식단에서 삭제했어요',
      kind: saving ? AppToastKind.success : AppToastKind.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 채운 별(저장됨)이 있어야 해서 Lucide(선만 있음) 대신 Material 별을 쓴다.
    return IconButton(
      onPressed: _toggle,
      icon: Icon(_saved ? Icons.star_rounded : Icons.star_border_rounded),
      iconSize: AppSizes.iconMd,
      color: AppColors.accentStar,
      tooltip: _saved ? '마이 식단에서 삭제' : '마이 식단에 저장',
    );
  }
}

// --- 영양성분 요약 카드 ---
class _NutritionSummary extends StatelessWidget {
  final double totalKcal;
  final double carbPercent;
  final double proteinPercent;
  final double fatPercent;

  const _NutritionSummary({
    required this.totalKcal,
    required this.carbPercent,
    required this.proteinPercent,
    required this.fatPercent,
  });

  @override
  Widget build(BuildContext context) {
    return _WhiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '총 ${kcalNumber(totalKcal)} kcal',
            style: AppTextStyles.title.copyWith(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _MacroBar(
            label: '탄수화물',
            percent: carbPercent,
            color: AppColors.macroCarbOnLight,
          ),
          const SizedBox(height: AppSpacing.xs),
          _MacroBar(
            label: '단백질',
            percent: proteinPercent,
            color: AppColors.macroProteinOnLight,
          ),
          const SizedBox(height: AppSpacing.xs),
          _MacroBar(
            label: '지방',
            percent: fatPercent,
            color: AppColors.macroFatOnLight,
          ),
        ],
      ),
    );
  }
}

// --- 매크로 바 ---
class _MacroBar extends StatelessWidget {
  final String label;
  final double percent;
  final Color color;

  const _MacroBar({
    required this.label,
    required this.percent,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final double ratio = (percent / 100).clamp(0.0, 1.0);
    final labelStyle = AppTextStyles.small.copyWith(
      color: AppColors.textSecondary,
      fontWeight: AppFontWeight.bold,
    );
    final radius = BorderRadius.circular(AppRadius.pill);

    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: labelStyle),
              Text('${percent.toStringAsFixed(0)}%', style: labelStyle),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Container(
            height: AppSizes.macroBarHeight,
            decoration: BoxDecoration(
              color: AppColors.barTrackLight,
              borderRadius: radius,
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: ratio,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, borderRadius: radius),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- 담은 음식 목록 (요약 카드 + 음식 카드) ---
class _RecordedFoodList extends StatelessWidget {
  final List<FoodRecord> foods;
  final Widget summary;
  final ValueChanged<int> onDelete;
  final ValueChanged<int> onTapFood;

  const _RecordedFoodList({
    required this.foods,
    required this.summary,
    required this.onDelete,
    required this.onTapFood,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        0,
        AppSpacing.screenHorizontal,
        AppSpacing.sm,
      ),
      itemCount: foods.length + 1,
      separatorBuilder: (_, i) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (_, i) {
        if (i == 0) return summary;
        final index = i - 1;
        final food = foods[index];
        final amount = food.sourceLoggedAmount;
        final amountLabel = amount != null && amount > 0
            ? FoodItem.fromFoodRecord(food).loggedLabel(amount)
            : '';
        return _WhiteCard(
          onTap: () => onTapFood(index),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xxs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: _FoodLines(
                  // 직접 기록처럼 음식 정보가 없는 기록에는 브랜드가 없다.
                  brand:
                      (food.sourceFoodItemJson?['brand'] ?? '').toString(),
                  name: food.name,
                  serving: amountLabel,
                  kcal: kcalNumber(food.kcal),
                  carb: food.carb,
                  protein: food.protein,
                  fat: food.fat,
                ),
              ),
              _FavoriteStarButton(food: FoodItem.forMyDiet(food)),
              IconButton(
                onPressed: () => onDelete(index),
                icon: const Icon(LucideIcons.trash2),
                iconSize: AppSizes.iconMd,
                color: AppColors.textDanger,
                tooltip: '삭제',
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 음식 카드의 글자 묶음: (브랜드 작게) / 이름 굵게 / 기준량 + kcal / 탄단지.
/// 기준량 줄은 `small`, 탄단지 줄은 `caption`이고 값은 간격으로 가른다
/// ([FoodServingKcalLine]·[FoodMacroLine], 마이 식단 카드와 같은 구조).
class _FoodLines extends StatelessWidget {
  const _FoodLines({
    required this.name,
    required this.serving,
    required this.kcal,
    required this.carb,
    required this.protein,
    required this.fat,
    this.brand = '',
    this.badge = '',
  });

  final String brand;
  final String name;

  /// 서버가 정한 뱃지 글자([FoodItem.recordBadge]). 검색 결과에만 있다.
  final String badge;

  /// 기준량(또는 담은 양) 글자. 비면 kcal 만 둔다.
  final String serving;

  /// 단위 없이 다 만든 kcal 숫자.
  final String kcal;
  final double carb;
  final double protein;
  final double fat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (brand.isNotEmpty) FoodBrandLine(brand),
        // 이름이 길면 뱃지는 다음 줄로 내려간다(마이 식단 '직접 입력' 꼬리표와
        // 같다).
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textStrong,
                fontWeight: AppFontWeight.bold,
              ),
            ),
            if (badge.isNotEmpty) FoodRecordBadge(badge),
          ],
        ),
        FoodServingKcalLine(
          serving: serving,
          kcal: kcal,
          style: AppTextStyles.small,
        ),
        FoodMacroLine(
          carb: _fmt(carb),
          protein: _fmt(protein),
          fat: _fmt(fat),
          style: AppTextStyles.caption,
        ),
      ],
    );
  }
}

// --- 검색 전 안내 ---
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    const message = '찾고 있는 음식명을 검색해보세요';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.search,
              size: AppSizes.emptyStateIcon,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              keepAll(message),
              semanticsLabel: message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 검색이 끝나 결과가 바뀔 때 알린다([query]는 앞뒤 공백을 뗀 검색어).
typedef _OnSearchResults = void Function(String query, List<FoodItem> items);

// --- 검색 결과 ---
/// 검색어로 식품을 찾아 보인다: 디바운스, 늦게 온 결과 버리기, 검색 중 틀,
/// 오류·다시 시도. 결과 한 줄과 결과 없음은 쓰는 화면이 그린다(식사에 담기 /
/// 마이 식단에 추가).
class _RemoteSearchResults extends StatefulWidget {
  final String query;
  final FoodSearchRequest search;
  final _OnSearchResults? onResults;
  final Widget Function(BuildContext context, FoodItem item) itemBuilder;

  /// [query]는 앞뒤 공백을 뗀 검색어.
  final Widget Function(BuildContext context, String query) noResultsBuilder;

  const _RemoteSearchResults({
    required this.query,
    required this.search,
    required this.itemBuilder,
    required this.noResultsBuilder,
    this.onResults,
  });

  @override
  State<_RemoteSearchResults> createState() => _RemoteSearchResultsState();
}

class _RemoteSearchResultsState extends State<_RemoteSearchResults> {
  Timer? _debounce;
  bool _loading = false;
  String? _error;
  List<FoodItem> _results = const [];

  /// 지금 떠 있는 [_results]·[_error]의 검색어.
  String _resultQuery = '';

  @override
  void initState() {
    super.initState();
    _scheduleFetch();
  }

  @override
  void didUpdateWidget(covariant _RemoteSearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query.trim() != widget.query.trim()) {
      _scheduleFetch();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _scheduleFetch() {
    _debounce?.cancel();
    final q = widget.query.trim();
    _debounce = Timer(_kSearchDebounce, () {
      _fetch(q);
    });
  }

  Future<void> _fetch(String q) async {
    if (!mounted) return;
    if (q.isEmpty) {
      setState(() {
        _loading = false;
        _error = null;
        _results = const [];
        _resultQuery = q;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final parsed = await widget.search(q);
    // 그사이 검색어가 바뀌었으면 늦게 온 결과는 버린다(새 검색이 이어 온다).
    if (!mounted || q != widget.query.trim()) return;
    setState(() {
      _loading = false;
      _results = parsed.items;
      _error = parsed.error;
      _resultQuery = q;
    });
    if (parsed.error == null) widget.onResults?.call(q, parsed.items);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _SearchSkeleton();

    if (_error case final error?) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenHorizontal,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                keepAll(error),
                semanticsLabel: error,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.textSecondary,
                  height: AppLineHeight.relaxed,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () => _fetch(widget.query.trim()),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.brandPrimary,
                    ),
                    icon: const Icon(
                      LucideIcons.rotateCw,
                      size: AppSizes.iconSm,
                    ),
                    label: const Text('다시 시도'),
                  ),
                  const SupportReportButton(contextLabel: '음식 검색'),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // 디바운스를 기다리는 동안(첫 검색 전)에는 아무것도 띄우지 않는다.
    if (_resultQuery.isEmpty) return const SizedBox.shrink();

    if (_results.isEmpty) {
      return widget.noResultsBuilder(context, _resultQuery);
    }

    // 이 화면은 키보드가 올라와도 줄어들지 않아(하단 버튼을 제자리에 두려고)
    // 목록 끝이 키보드 밑에 깔린다. 키보드만큼 아래 여백을 더해 끝까지 올릴 수
    // 있게 한다. 키보드가 없으면 홈 표시줄만큼 띄운다.
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom > media.padding.bottom
        ? media.viewInsets.bottom
        : media.padding.bottom;

    return ListView.separated(
      // 목록을 끌면 키보드를 내린다. 앱 전체의 "빈 곳을 누르면 내리기"는 키보드
      // 바로 위 띠(다른 화면의 키보드 완료 바 자리)를 건너뛰어, 그 자리에서
      // 시작한 짧은 스크롤로는 키보드가 내려가지 않았다.
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        0,
        AppSpacing.screenHorizontal,
        AppSpacing.sm + bottomInset,
      ),
      itemCount: _results.length,
      separatorBuilder: (_, index) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (ctx, index) => widget.itemBuilder(ctx, _results[index]),
    );
  }
}

/// 식사 기록 검색 결과 한 줄: 누르면 상세에서 양을 정해 담고, 별로 마이 식단에
/// 저장·삭제, 원 안 더하기로 기준량 그대로 바로 담는다.
class _MealResultCard extends StatelessWidget {
  const _MealResultCard({required this.item, required this.onAdd});

  final FoodItem item;
  final OnFoodRecordAdd onAdd;

  @override
  Widget build(BuildContext context) {
    return _WhiteCard(
      onTap: () async {
        final record = await Navigator.push<FoodRecord>(
          context,
          MaterialPageRoute(builder: (_) => FoodDetailScreen(food: item)),
        );
        if (record != null) {
          onAdd(record, clearSearch: true);
        }
      },
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xxs,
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
              badge: item.recordBadge,
            ),
          ),
          _FavoriteStarButton(food: item),
          IconButton(
            onPressed: () => onAdd(
              item.toRecord(item.servingAmount),
              clearSearch: true,
            ),
            icon: const Icon(LucideIcons.circlePlus),
            iconSize: AppSizes.iconNav,
            color: AppColors.brandPrimary,
            tooltip: '바로 추가',
          ),
        ],
      ),
    );
  }
}

/// 검색 중: 결과 카드 모양의 틀 4장(Figma 19절 C). 움직이지 않는다.
class _SearchSkeleton extends StatelessWidget {
  const _SearchSkeleton();

  /// 카드마다 이름 막대 폭(카드 안쪽 폭에 대한 비율). 같은 길이가 줄지어 서면
  /// 틀이 아니라 무늬로 보여 조금씩 다르게 둔다.
  static const List<double> _titleWidths = [0.52, 0.38, 0.59, 0.45];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '검색하는 중',
      liveRegion: true,
      child: ExcludeSemantics(
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenHorizontal,
          ),
          itemCount: _titleWidths.length,
          separatorBuilder: (_, i) => const SizedBox(height: AppSpacing.xs),
          itemBuilder: (_, i) => _WhiteCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SkeletonBar(
                  widthFactor: _titleWidths[i],
                  height: AppSizes.skeletonTitleHeight,
                ),
                const SizedBox(height: AppSizes.skeletonGap),
                const _SkeletonBar(
                  widthFactor: 0.28,
                  height: AppSizes.skeletonLineHeight,
                ),
                const SizedBox(height: AppSizes.skeletonGap),
                const _SkeletonBar(
                  widthFactor: 0.66,
                  height: AppSizes.skeletonLineHeight,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({required this.widthFactor, required this.height});

  final double widthFactor;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: AppColors.skeletonFill,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
      ),
    );
  }
}

/// 결과 없음(Figma 19절 D): 결과가 없다는 한 줄 → 직접 기록 → 없다고 알리기.
class _NoResults extends StatelessWidget {
  const _NoResults({
    required this.onDirectRecord,
    required this.onReportMissing,
  });

  final VoidCallback onDirectRecord;
  final VoidCallback onReportMissing;

  @override
  Widget build(BuildContext context) {
    const title = '검색 결과가 없어요';
    const guide = '영양 정보를 알면 직접 기록할 수 있어요';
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
              keepAll(title),
              semanticsLabel: title,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textStrong,
                fontWeight: AppFontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              keepAll(guide),
              semanticsLabel: guide,
              textAlign: TextAlign.center,
              style: AppTextStyles.small.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextButton(
              onPressed: onDirectRecord,
              style: AppButtonStyles.pillTonal,
              child: const Text('직접 기록'),
            ),
            const SizedBox(height: AppSpacing.xxs),
            TextButton(
              onPressed: onReportMissing,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.brandPrimary,
                textStyle: AppTextStyles.small.copyWith(
                  fontWeight: AppFontWeight.bold,
                ),
              ),
              child: const Text('찾는 음식이 없다고 알려주기'),
            ),
          ],
        ),
      ),
    );
  }
}
