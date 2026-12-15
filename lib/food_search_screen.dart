// import 'subscription_screen.dart'; // 결제 비활성화
import 'dart:async';
import 'dart:convert' show jsonDecode;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:keyboard_actions/keyboard_actions.dart';

// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'analytics_service.dart';
import 'firestore_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'food_merge.dart';
import 'food_search_warmup.dart';
import 'keyboard_actions_config.dart';
import 'models.dart';
import 'my_diet_screen.dart';
import 'nutrition_label_scan_screen.dart';
import 'nutrition_scan_quota.dart';
import 'responsive_content.dart';
import 'scan_source_widgets.dart';
import 'search_feedback_service.dart';
import 'support_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

const Duration _kSearchDebounce = Duration(milliseconds: 500);

/// `searchFood`가 배포된 리전(콘솔과 동일).
const String _kFirebaseFunctionsRegion = 'asia-northeast3';

const String _kSearchUserError =
    '식품 정보를 불러오지 못했어요.\n잠시 후 다시 시도해 주세요.';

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

// --- 음식 검색 화면 ---
class FoodSearchScreen extends StatefulWidget {
  final String mealName;
  final List<FoodRecord> initialFoods;

  const FoodSearchScreen({
    super.key,
    required this.mealName,
    this.initialFoods = const [],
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

  /// 지금 떠 있는 검색 결과와 그 검색어. 문의에 같이 보내려고 붙들어 둔다.
  /// 화면을 다시 그릴 일이 아니라 setState 없이 바꾼다.
  ({String query, List<FoodItem> items})? _shownResults;

  /// 이 화면에서 새로 추가한 음식 → 추가 경로(`AnalyticsService.logMethod*`).
  /// 저장하고 나갈 때 최종 목록에 남은 것만 경로별로 세어 Analytics 에 보낸다.
  /// 같은 내용의 음식도 따로 세야 하므로 identity 맵을 쓴다.
  final Map<FoodRecord, String> _addMethods = Map.identity();

  double? _tryParseGram(String raw) {
    final t = raw.trim().replaceAll(',', '.');
    if (t.isEmpty) return 0;
    final v = double.tryParse(t);
    if (v == null) return null;
    if (v.isNaN || v.isInfinite) return null;
    if (v < 0) return null;
    return v;
  }

  Future<void> _openDirectMemo() async {
    final record = await showModalBottomSheet<FoodRecord>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => _DirectMemoSheet(tryParseGram: _tryParseGram),
    );

    if (!mounted) return;
    if (record != null) {
      _addFood(record, method: AnalyticsService.logMethodManual);
    }
  }

  /// 검색 결과가 이상할 때 남기는 문의. 유형+메모를 받아 검색어·떠 있던 결과와
  /// 함께 서버에 남긴다([SearchFeedbackService]). 메일 앱은 열지 않는다.
  Future<void> _openSearchFeedbackSheet() async {
    final query = _searchCtrl.text.trim();
    final shown = _shownResults;
    // 검색어를 지웠거나 바꾼 뒤라면 떠 있던 결과는 이 문의와 상관없다.
    final shownResults =
        (query.isNotEmpty && shown != null && shown.query == query)
            ? shown.items
            : const <FoodItem>[];
    final toaster = AppToaster.of(context);
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => _SearchFeedbackSheet(
        onSend: (category, note) => SearchFeedbackService.submit(
          SearchFeedback(
            category: category,
            note: note,
            query: query,
            shownResults: shownResults,
          ),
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

  /// 영양성분표를 촬영해 탄·단·지를 인식하고, 확인 화면에서 수정 후 기록한다.
  Future<void> _openNutritionLabelScan() async {
    _searchFocus.unfocus();

    // 다이얼로그에서 남은 횟수를 보여주므로, 다 썼어도 다이얼로그는 그대로
    // 띄운다 — 소진 여부는 화면 안에서 실제로 막는다.
    final quota = await fetchNutritionScanQuotaStatus();
    if (!mounted) return;

    final source = await _pickNutritionScanSource(quota);
    if (source == null || !mounted) return;

    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => NutritionLabelScanScreen(initialSource: source),
      ),
    );

    if (!mounted) return;
    if (record != null) {
      _addFood(record, method: AnalyticsService.logMethodLabelScan);
    }
  }

  /// "사진 촬영"/"앨범에서 선택"을 고르는 다이얼로그. 남은 무료 횟수도
  /// 같이 보여준다. 취소하면 null.
  Future<ImageSource?> _pickNutritionScanSource(
    NutritionScanQuotaStatus quota,
  ) {
    return showDialog<ImageSource>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Padding(
          // 닫기 버튼 탭 영역(48)만큼 위 여백을 줄여 제목 위치를 유지한다.
          padding: const EdgeInsets.fromLTRB(22, 6, 14, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '이미지로 간편 기록하기',
                      style: TextStyle(
                        fontSize: AppFontSize.title,
                        fontWeight: AppFontWeight.heavy,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, size: 20),
                    color: Colors.black38,
                    tooltip: '닫기',
                  ),
                ],
              ),
              if (!quota.isExhausted) ...[
                const SizedBox(height: 8),
                ScanQuotaChip(quota: quota),
              ],
              const SizedBox(height: 20),
              if (quota.isExhausted)
                ScanQuotaExhaustedNotice(
                  onSubscribeTap: () {
                    Navigator.pop(ctx);
                    // 결제 비활성화로 구독 화면 이동 임시 제거
                    // if (!mounted) return;
                    // Navigator.push(
                    //   context,
                    //   MaterialPageRoute(
                    //     builder: (_) => const SubscriptionScreen(),
                    //   ),
                    // );
                  },
                )
              else ...[
                ScanSourceOption(
                  icon: Icons.photo_camera_outlined,
                  label: '사진 촬영',
                  description: '카메라로 바로 촬영해요',
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                const SizedBox(height: 10),
                ScanSourceOption(
                  icon: Icons.photo_library_outlined,
                  label: '앨범에서 선택',
                  description: '저장된 사진을 불러와요',
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
    showAppToast(
      context,
      '음식을 추가했어요',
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
      a.sourceLoggedAmount == b.sourceLoggedAmount;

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

  @override
  Widget build(BuildContext context) {
    final bool hasFoods = _recordedFoods.isNotEmpty;
    final bool showRecordedList = hasFoods && !_hasQuery && !_isSearchFocused;

    return Scaffold(
      backgroundColor: Colors.white,
      // 검색창 포커스 시에도 하단 '기록 완료' 버튼이 제자리에 남도록 한다.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios,
            color: Colors.black87,
            size: 20,
          ),
          onPressed: _discardAndLeave,
        ),
        title: Text(
          widget.mealName,
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.error_outline,
              color: Colors.black26,
              size: 20,
            ),
            tooltip: '검색 결과가 이상하면 알려주세요',
            onPressed: _openSearchFeedbackSheet,
          ),
        ],
      ),
      body: PopScope(
        canPop: _canLeaveFreely,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _discardAndLeave();
        },
        child: Stack(
          children: [
            ResponsiveContent(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 검색바 + 액션 버튼
                  Container(
                    color: AppColors.bgApp,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(color: AppColors.borderDefault),
                          ),
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocus,
                            textInputAction: TextInputAction.search,
                            style: const TextStyle(
                              fontSize: AppFontSize.body,
                              color: Colors.black87,
                            ),
                            decoration: InputDecoration(
                              hintText: '음식명을 검색하세요',
                              hintStyle: const TextStyle(
                                color: Colors.black38,
                                fontSize: AppFontSize.body,
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: Colors.black45,
                                size: 22,
                              ),
                              suffixIcon: _hasQuery
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.clear,
                                        color: Colors.black38,
                                        size: 20,
                                      ),
                                      onPressed: () => _searchCtrl.clear(),
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _MyDietButton(onPressed: _openMyDiet),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.end,
                              children: [
                                _SearchActionButton(
                                  label: '이미지로 기록',
                                  onPressed: _openNutritionLabelScan,
                                ),
                                _SearchActionButton(
                                  label: '직접 기록',
                                  onPressed: _openDirectMemo,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 영양 요약 (기록된 음식이 있을 때만; 목록과 동시에 표시)
                  if (showRecordedList)
                    _NutritionSummary(
                      totalKcal: _totalKcal,
                      carbPercent: _macroPercent(_carbKcal),
                      proteinPercent: _macroPercent(_proteinKcal),
                      fatPercent: _macroPercent(_fatKcal),
                    ),

                  // 검색 결과 / 기록 목록 / 빈 상태
                  Expanded(
                    child: _hasQuery
                        ? _SearchResults(
                            query: _searchCtrl.text,
                            onAdd: _addFood,
                            onResults: (query, items) => _shownResults =
                                (query: query, items: items),
                          )
                        : showRecordedList
                        ? _RecordedFoodList(
                            foods: _recordedFoods,
                            onDelete: _removeFood,
                            onTapFood: _openRecordedFoodDetail,
                          )
                        : const _EmptyState(),
                  ),

                  const SizedBox(height: 8),
                  // Center(child: AdBannerWidget(adUnitId: AdUnitIds.foodSearch)), // 광고 비활성화
                  const SizedBox(height: 8),

                  // 기록 완료 버튼 (검색 결과 목록이 아닐 때만 표시)
                  if (!_hasQuery)
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                            20, 12, 20, _buttonBottomGap),
                        // 토스트가 버튼 위치를 계산할 수 있게 높이를 토큰으로 고정한다.
                        child: SizedBox(
                          width: double.infinity,
                          height: AppSizes.primaryButtonHeight,
                          child: ElevatedButton(
                            onPressed: _completeAndLeave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.black,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                              padding: EdgeInsets.zero,
                            ),
                            child: const Text(
                              '기록 완료',
                              style: TextStyle(
                                fontSize: AppFontSize.body,
                                fontWeight: AppFontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 검색 화면 상단 액션 칩 (직접 기록 / 바코드 인식 / 이미지로 기록).
class _SearchActionButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _SearchActionButton({
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accentBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: AppFontSize.small,
          fontWeight: AppFontWeight.semibold,
        ),
      ),
    );
  }
}

/// 검색 화면 상단의 "마이 식단"(즐겨찾는 음식) 진입 버튼.
class _MyDietButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _MyDietButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(
        Icons.star_border_rounded,
        size: 18,
        color: AppColors.accentStar,
      ),
      label: const Text(
        '마이 식단',
        style: TextStyle(
          fontSize: AppFontSize.small,
          fontWeight: AppFontWeight.semibold,
          color: Colors.black87,
        ),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.borderDefault),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
    );
  }
}

/// 음식 카드에 붙는 별 아이콘 — 눌러서 "마이 식단"에 저장/삭제를 토글한다.
class _FavoriteStarButton extends StatefulWidget {
  final FoodItem food;

  /// 삭제(−) 아이콘 등 옆에 붙을 때 아이콘을 조금 작게 그린다. 탭 영역은
  /// 그대로 48 이다.
  final bool compact;

  const _FavoriteStarButton({required this.food, this.compact = false});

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

  void _toggle() {
    setState(() {
      if (_saved) {
        FirestoreService.removeFromMyDietMatching(widget.food);
        _saved = false;
      } else {
        FirestoreService.addToMyDiet(widget.food);
        _saved = true;
      }
    });
    showAppToast(
      context,
      _saved ? '마이 식단에 저장했어요' : '마이 식단에서 삭제했어요',
      kind: _saved ? AppToastKind.success : AppToastKind.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: _toggle,
      icon: Icon(
        _saved ? Icons.star_rounded : Icons.star_border_rounded,
        color: AppColors.accentStar,
        size: widget.compact ? 20 : 22,
      ),
      tooltip: _saved ? '마이 식단에서 삭제' : '마이 식단에 저장',
    );
  }
}

// --- 영양성분 요약 섹션 ---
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
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '총 ${totalKcal.toStringAsFixed(0)}kcal',
            style: const TextStyle(
              fontSize: AppFontSize.body,
              fontWeight: AppFontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          _MacroBar(
            label: '탄수화물',
            percent: carbPercent,
            color: AppColors.macroCarbOnLight,
          ),
          const SizedBox(height: 6),
          _MacroBar(
            label: '단백질',
            percent: proteinPercent,
            color: AppColors.macroProteinOnLight,
          ),
          const SizedBox(height: 6),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary),
            ),
            Text(
              '${percent.toStringAsFixed(0)}%',
              style: const TextStyle(fontSize: AppFontSize.small, color: AppColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Stack(
          children: [
            Container(
              height: 14,
              decoration: BoxDecoration(
                color: AppColors.borderSubtle,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            FractionallySizedBox(
              widthFactor: ratio,
              child: Container(
                height: 14,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DirectMemoSheet extends StatefulWidget {
  final double? Function(String raw) tryParseGram;

  const _DirectMemoSheet({required this.tryParseGram});

  @override
  State<_DirectMemoSheet> createState() => _DirectMemoSheetState();
}

class _DirectMemoSheetState extends State<_DirectMemoSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _carbCtrl;
  late final TextEditingController _proteinCtrl;
  late final TextEditingController _fatCtrl;
  late final TextEditingController _fiberCtrl;

  final FocusNode _nameFocus = FocusNode();
  final FocusNode _amountFocus = FocusNode();
  final FocusNode _carbFocus = FocusNode();
  final FocusNode _proteinFocus = FocusNode();
  final FocusNode _fatFocus = FocusNode();
  final FocusNode _fiberFocus = FocusNode();

  late final List<FocusNode> _focusNodes;

  bool get _hasFieldFocus => _focusNodes.any((n) => n.hasFocus);

  /// "기록 완료"를 눌렀는데 입력이 모자라거나 틀렸을 때 버튼 위에 보이는 문구.
  /// 고치기 시작하면 지운다.
  String? _error;

  /// [_error]를 띄운 때의 입력값. 컨트롤러는 커서만 움직여도 알리므로(틀린
  /// 칸으로 옮겨 줄 때도) 글자가 실제로 바뀌었는지는 이 값과 견줘서 안다.
  String _inputAtError = '';

  String get _inputSnapshot => _controllers.map((c) => c.text).join('\n');

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _amountCtrl = TextEditingController();
    _carbCtrl = TextEditingController();
    _proteinCtrl = TextEditingController();
    _fatCtrl = TextEditingController();
    _fiberCtrl = TextEditingController();
    _focusNodes = [
      _nameFocus,
      _amountFocus,
      _carbFocus,
      _proteinFocus,
      _fatFocus,
      _fiberFocus,
    ];
    for (final node in _focusNodes) {
      node.addListener(_onFocusChanged);
    }
    for (final ctrl in _controllers) {
      ctrl.addListener(_clearError);
    }
  }

  List<TextEditingController> get _controllers => [
    _nameCtrl,
    _amountCtrl,
    _carbCtrl,
    _proteinCtrl,
    _fatCtrl,
    _fiberCtrl,
  ];

  void _clearError() {
    if (_error == null || !mounted) return;
    if (_inputSnapshot == _inputAtError) return;
    setState(() => _error = null);
  }

  /// 틀린 곳을 알리고 그 칸으로 옮겨 준다.
  void _reject(String message, FocusNode field) {
    setState(() {
      _error = message;
      _inputAtError = _inputSnapshot;
    });
    field.requestFocus();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.removeListener(_onFocusChanged);
    }
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _carbCtrl.dispose();
    _proteinCtrl.dispose();
    _fatCtrl.dispose();
    _fiberCtrl.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    _carbFocus.dispose();
    _proteinFocus.dispose();
    _fatFocus.dispose();
    _fiberFocus.dispose();
    super.dispose();
  }

  void _submit() {
    if (!mounted) return;
    final name = _nameCtrl.text.trim();
    final amount = widget.tryParseGram(_amountCtrl.text);
    final carb = widget.tryParseGram(_carbCtrl.text);
    final protein = widget.tryParseGram(_proteinCtrl.text);
    final fat = widget.tryParseGram(_fatCtrl.text);
    final fiber = widget.tryParseGram(_fiberCtrl.text);

    // 예전에는 여기서 말없이 돌아가 버튼이 안 눌린 것처럼 보였다.
    if (name.isEmpty) {
      return _reject('음식명을 입력해 주세요', _nameFocus);
    }
    if (amount == null || amount <= 0) {
      return _reject('먹은 양을 숫자로 입력해 주세요', _amountFocus);
    }
    if (carb == null) {
      return _reject('탄수화물은 숫자로 입력해 주세요', _carbFocus);
    }
    if (protein == null) {
      return _reject('단백질은 숫자로 입력해 주세요', _proteinFocus);
    }
    if (fat == null) {
      return _reject('지방은 숫자로 입력해 주세요', _fatFocus);
    }
    if (fiber == null) {
      return _reject('식이섬유는 숫자로 입력해 주세요', _fiberFocus);
    }
    if ((carb + protein + fat) <= 0) {
      return _reject('탄수화물·단백질·지방 중 하나는 입력해 주세요', _carbFocus);
    }
    if (fiber > carb) {
      return _reject('식이섬유는 탄수화물보다 많을 수 없어요', _fiberFocus);
    }

    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      FoodRecord(
        name: name,
        carb: carb,
        protein: protein,
        fat: fat,
        fiber: fiber,
        sourceLoggedAmount: amount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    // 툴바 패딩은 포커스에 묶어 키보드 dismiss와 동시에 줄인다.
    // (viewInsets == 0이 된 뒤에 +45를 빼면 한 단계 더 떨어지는 느낌이 난다.)
    final barInset = _hasFieldFocus ? kKeyboardActionsBarHeight : 0.0;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: AnimatedPadding(
        // 올라올 때는 즉시, 내려갈 때만 툴바 dismiss와 맞춘다.
        duration: barInset > 0
            ? Duration.zero
            : const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: barInset),
        child: KeyboardActions(
          disableScroll: true,
          config: buildKeyboardActionsConfig(_focusNodes),
          child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.fillPlaceholder,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '직접 기록',
                          style: TextStyle(
                            fontSize: AppFontSize.headline,
                            fontWeight: AppFontWeight.heavy,
                            color: Colors.black87,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          '음식명과 영양 정보를 입력해 주세요',
                          style: TextStyle(
                            fontSize: AppFontSize.small,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 보이는 원(30)은 그대로 두고 탭 영역만 44 로 넓힌다.
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    customBorder: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: AppSizes.minTouchCompact,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: AppColors.bgApp,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _DirectMemoField(
                controller: _nameCtrl,
                focusNode: _nameFocus,
                label: '음식명',
                icon: Icons.restaurant_menu_rounded,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              _MacroField(
                controller: _amountCtrl,
                focusNode: _amountFocus,
                label: '먹은양',
                color: AppColors.textNeutral,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _MacroField(
                      controller: _carbCtrl,
                      focusNode: _carbFocus,
                      label: '탄수화물',
                      color: AppColors.macroCarbOnLight,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MacroField(
                      controller: _proteinCtrl,
                      focusNode: _proteinFocus,
                      label: '단백질',
                      color: AppColors.macroProteinOnLight,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MacroField(
                      controller: _fatCtrl,
                      focusNode: _fatFocus,
                      label: '지방',
                      color: AppColors.macroFatOnLight,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _MacroField(
                controller: _fiberCtrl,
                focusNode: _fiberFocus,
                label: '식이섬유',
                color: AppColors.macroFiber,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    keepAll(error),
                    semanticsLabel: error,
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textDanger,
                      fontWeight: AppFontWeight.semibold,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  child: const Text(
                    '기록 완료',
                    style: TextStyle(
                      fontSize: AppFontSize.body,
                      fontWeight: AppFontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }
}

/// "검색 결과가 이상해요" 문의 시트 — 유형 선택(필수) + 메모(선택).
class _SearchFeedbackSheet extends StatefulWidget {
  /// 고른 유형과 메모를 보낸다. 보냈으면 true.
  final Future<bool> Function(String category, String note) onSend;

  const _SearchFeedbackSheet({required this.onSend});

  @override
  State<_SearchFeedbackSheet> createState() => _SearchFeedbackSheetState();
}

class _SearchFeedbackSheetState extends State<_SearchFeedbackSheet> {
  static const _categories = [
    '브랜드/제조사가 이상해요',
    '영양성분이 틀린 것 같아요',
    '이름이 이상해요(오타 등)',
    '찾는 음식이 없어요',
    '기타',
  ];

  final _noteCtrl = TextEditingController();
  String? _selectedCategory;

  /// 보내는 중. 버튼은 글자·색을 그대로 두고 누름만 막는다.
  bool _sending = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  /// 보내는 동안 시트를 열어 둔다. 실패하면 적은 내용이 남아 있어 다시 보낼 수
  /// 있다. 보냈으면 true 로 닫고, 보냈다는 토스트는 호출부가 띄운다.
  Future<void> _submit() async {
    final category = _selectedCategory;
    if (category == null || _sending) return;
    setState(() => _sending = true);
    final sent = await widget.onSend(category, _noteCtrl.text.trim());
    if (!mounted) return;
    if (sent) {
      Navigator.pop(context, true);
      return;
    }
    setState(() => _sending = false);
    showAppToast(
      context,
      '문의를 보내지 못했어요. 잠시 후 다시 시도해 주세요',
      kind: AppToastKind.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.fillPlaceholder,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const Text(
                '검색 결과가 이상하신가요',
                style: TextStyle(fontSize: AppFontSize.title, fontWeight: AppFontWeight.bold),
              ),
              const SizedBox(height: 16),
              for (final category in _categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _SearchFeedbackCategoryRow(
                    label: category,
                    selected: _selectedCategory == category,
                    onTap: _sending
                        ? null
                        : () => setState(() => _selectedCategory = category),
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _noteCtrl,
                enabled: !_sending,
                minLines: 2,
                maxLines: 4,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(
                    SearchFeedback.maxNoteLength,
                  ),
                ],
                decoration: const InputDecoration(
                  hintText: '자세히 알려주시면 도움이 돼요 (선택)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed:
                    (_selectedCategory == null || _sending) ? null : _submit,
                style: _sending
                    ? AppButtonStyles.primaryCtaBusy
                    : AppButtonStyles.primaryCta,
                child: const Text('문의 보내기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 검색 결과 문의 시트의 유형 선택 한 줄 — 전부 같은 너비로 깔끔하게 정렬되도록
/// Wrap+ChoiceChip 대신 세로로 쌓는 카드 리스트로 구성한다.
class _SearchFeedbackCategoryRow extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _SearchFeedbackCategoryRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.bgSelected : AppColors.bgSubtle,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: selected
                ? AppColors.brandPrimary
                : AppColors.borderSubtle,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: AppFontSize.body,
                  color: Colors.black87,
                  fontWeight: selected ? AppFontWeight.semibold : AppFontWeight.regular,
                ),
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? AppColors.brandPrimary : AppColors.textDisabled,
            ),
          ],
        ),
      ),
    );
  }
}

/// 직접 기록 시트의 음식명 입력 필드 (아이콘 + 라벨).
class _DirectMemoField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final IconData icon;
  final TextInputAction textInputAction;

  const _DirectMemoField({
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.icon,
    required this.textInputAction,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: textInputAction,
      style: const TextStyle(fontSize: AppFontSize.body, fontWeight: AppFontWeight.semibold),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: AppFontSize.body),
        prefixIcon: Icon(icon, size: 21, color: Colors.black45),
        filled: true,
        fillColor: AppColors.bgFieldTint,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: const BorderSide(color: Colors.black87, width: 1.4),
        ),
      ),
    );
  }
}

/// 직접 기록 시트의 탄/단/지 입력 카드 (매크로 색상 강조).
class _MacroField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final Color color;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  const _MacroField({
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.color,
    required this.textInputAction,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // 흰 면용 탄수화물 색은 글자 대비(4.06:1)가 부족해 글자는
                  // 본문 색으로 두고 색은 점에만 쓴다.
                  style: const TextStyle(
                    fontSize: AppFontSize.small,
                    fontWeight: AppFontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            textInputAction: textInputAction,
            onSubmitted: onSubmitted,
            style: const TextStyle(
              fontSize: AppFontSize.title,
              fontWeight: AppFontWeight.bold,
              color: Colors.black87,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: '0',
              hintStyle: TextStyle(
                fontSize: AppFontSize.title,
                color: Colors.black26,
                fontWeight: AppFontWeight.semibold,
              ),
              suffixText: 'g',
              suffixStyle: TextStyle(
                fontSize: AppFontSize.caption,
                color: Colors.black38,
                fontWeight: AppFontWeight.semibold,
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }
}

// --- 기록된 음식 목록 ---
class _RecordedFoodList extends StatelessWidget {
  final List<FoodRecord> foods;
  final ValueChanged<int> onDelete;
  final ValueChanged<int> onTapFood;

  const _RecordedFoodList({
    required this.foods,
    required this.onDelete,
    required this.onTapFood,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      itemCount: foods.length,
      separatorBuilder: (_, i) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final food = foods[index];
        final unit =
            (food.sourceFoodItemJson?['servingUnit'] as String?) ?? 'g';
        final amount = food.sourceLoggedAmount;
        final amountPrefix =
            amount != null && amount > 0 ? '${_fmt(amount)}$unit · ' : '';
        final nutritionLine =
            '$amountPrefix${food.kcal.toStringAsFixed(0)} kcal  탄 ${food.carb.toStringAsFixed(0)}g  단 ${food.protein.toStringAsFixed(0)}g  지 ${food.fat.toStringAsFixed(0)}g';
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          decoration: BoxDecoration(
            color: AppColors.bgSubtle,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => onTapFood(index),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          food.name,
                          style: const TextStyle(
                            fontSize: AppFontSize.body,
                            fontWeight: AppFontWeight.semibold,
                            color: Colors.black87,
                          ),
                        ),
                        Text(
                          nutritionLine,
                          style: const TextStyle(
                            fontSize: AppFontSize.caption,
                            color: Colors.black38,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _FavoriteStarButton(
                food: FoodItem.fromFoodRecordAtLoggedAmount(food),
                compact: true,
              ),
              IconButton(
                onPressed: () => onDelete(index),
                icon: const Icon(
                  Icons.remove_circle_outline,
                  color: Colors.redAccent,
                  size: 20,
                ),
                tooltip: '삭제',
              ),
            ],
          ),
        );
      },
    );
  }
}

// --- 빈 상태 위젯 ---
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search, size: 56, color: AppColors.iconEmptyState),
          SizedBox(height: 14),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              '찾고있는 음식명을 검색해보세요!',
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

// --- 검색 결과 위젯 ---
class _SearchResults extends StatelessWidget {
  final String query;
  final OnFoodRecordAdd onAdd;
  final _OnSearchResults onResults;

  const _SearchResults({
    required this.query,
    required this.onAdd,
    required this.onResults,
  });

  @override
  Widget build(BuildContext context) {
    return _RemoteSearchResults(
      query: query,
      onAdd: onAdd,
      onResults: onResults,
    );
  }
}

/// 검색이 끝나 결과가 바뀔 때 알린다([query]는 앞뒤 공백을 뗀 검색어).
typedef _OnSearchResults = void Function(String query, List<FoodItem> items);

class _RemoteSearchResults extends StatefulWidget {
  final String query;
  final OnFoodRecordAdd onAdd;
  final _OnSearchResults onResults;

  const _RemoteSearchResults({
    required this.query,
    required this.onAdd,
    required this.onResults,
  });

  @override
  State<_RemoteSearchResults> createState() => _RemoteSearchResultsState();
}

class _RemoteSearchResultsState extends State<_RemoteSearchResults> {
  Timer? _debounce;
  bool _loading = false;
  String? _error;
  List<FoodItem> _results = const [];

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
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // 깨우기가 아직 진행 중이면 끝난 뒤에 보낸다. 지금 보내면 준비 안 된
      // 다른 인스턴스로 가서 더 오래 걸린다.
      await FoodSearchWarmup.whenSettled();
      if (!mounted) return;
      final fn = _firebaseFunctionsForSearch();
      final callable = fn.httpsCallable(
        'searchFood',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
      );
      final res = await callable.call({'query': q, 'searchQuery': q});
      final parsed = _parseSearchFoodPayload(res.data, q);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _results = parsed.items;
        _error = parsed.error;
      });
      widget.onResults(q, parsed.items);
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _results = const [];
        _error = _searchErrorForUser(
          '[${e.code}] ${e.message ?? '검색 중 오류가 발생했습니다.'}',
        );
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _results = const [];
        _error = _searchErrorForUser('검색 중 오류가 발생했습니다. $e\n$st');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () => _fetch(widget.query.trim()),
                    icon: const Icon(Icons.refresh, size: 18),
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

    if (_results.isEmpty) {
      return const Center(
        child: Text('검색 결과가 없어요', style: TextStyle(color: Colors.black45)),
      );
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
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm + bottomInset,
      ),
      itemCount: _results.length,
      separatorBuilder: (_, index) => const SizedBox(height: 8),
      itemBuilder: (ctx, index) {
        final item = _results[index];
        final n = _fmt;
        final servingLabel = item.servingLabel;
        final nutritionLine =
            '${n(item.kcal)}kcal · 탄 ${n(item.carb)}g · 단 ${n(item.protein)}g · 지 ${n(item.fat)}g';

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          decoration: BoxDecoration(
            color: AppColors.bgSubtle,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final record = await Navigator.push<FoodRecord>(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => FoodDetailScreen(food: item),
                      ),
                    );
                    if (record != null) {
                      widget.onAdd(record, clearSearch: true);
                    }
                  },
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.brand.isNotEmpty) ...[
                          Text(
                            item.brand,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: AppFontSize.caption,
                              fontWeight: AppFontWeight.semibold,
                              color: Colors.black45,
                            ),
                          ),
                          const SizedBox(height: 2),
                        ],
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AppFontSize.body,
                            fontWeight: AppFontWeight.semibold,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          servingLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AppFontSize.small,
                            color: Colors.black45,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          nutritionLine,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AppFontSize.caption,
                            color: Colors.black38,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _FavoriteStarButton(food: item, compact: true),
              IconButton(
                onPressed: () => widget.onAdd(
                  item.toRecord(item.servingAmount),
                  clearSearch: true,
                ),
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: AppColors.accentBlue,
                  size: 22,
                ),
                tooltip: '바로 추가',
              ),
            ],
          ),
        );
      },
    );
  }
}
