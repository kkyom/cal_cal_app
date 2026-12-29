import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:keyboard_actions/keyboard_actions.dart';

import 'ai_scan_failure.dart';
import 'analytics_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'keyboard_actions_config.dart';
import 'models.dart';
import 'nutrition_label_ocr.dart';
import 'nutrition_scan_quota.dart';
import 'responsive_content.dart';
import 'scan_source_widgets.dart';
import 'support_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// `parseNutritionLabel` Cloud Function 리전.
const String _kFirebaseFunctionsRegion = 'asia-northeast3';

/// 업로드·비용 절감을 위한 촬영 리사이즈.
///
/// 즉석 촬영(카메라)은 갤러리 사진보다 흔들림·초점 영향을 더 받아
/// 작은 `kcal` 숫자가 리사이즈 후 뭉개지기 쉽다. Cloud Function 업로드
/// 상한(4MB, [MAX_IMAGE_BYTES] in functions/index.js)에는 여유가 있다.
///
/// Gemini 3 계열은 사진 크기와 상관없이 이미지 1장을 고정 토큰(기본
/// 약 1120)으로 처리하므로, maxWidth를 줄여도 Gemini 비용은 그대로다.
/// 1536은 업로드 크기를 줄이면서도 gemini-3.1-flash-lite에서 작은 kcal
/// 숫자 인식이 유지되는 값이다.
const int _kScanMaxWidth = 1536;
const int _kScanImageQuality = 90;

/// 서버(`parseNutritionLabel`)가 무료 일일 한도 초과로 거부했을 때
/// 일반 오류와 구분해 그대로 상위로 전달하기 위한 마커.
class _NutritionScanQuotaExceeded implements Exception {
  const _NutritionScanQuotaExceeded(this.message);

  final String message;
}

/// 영양성분표를 촬영해 탄·단·지를 인식하고, 사용자가 확인·수정한 뒤
/// [FoodRecord]로 반환하는 화면.
///
/// 인식은 Gemini(Cloud Function)로 한다. 실패하면 사진과 입력 폼을
/// 남겨 사용자가 값을 직접 입력하도록 유도한다.
class NutritionLabelScanScreen extends StatefulWidget {
  const NutritionLabelScanScreen({
    super.key,
    this.initialSource = ImageSource.camera,
    @visibleForTesting this.pickImage,
    @visibleForTesting this.recognize,
    @visibleForTesting this.quotaStream,
  });

  /// 화면 진입 시 바로 열 소스. 검색 화면에서 "사진 촬영"/"앨범에서 선택"
  /// 중 이미 골라서 넘어오므로, 여기서 다시 고르게 하지 않는다.
  final ImageSource initialSource;

  /// 테스트에서 카메라·앨범 대신 쓸 사진 선택 함수. null이면 [ImagePicker].
  final Future<XFile?> Function(ImageSource source)? pickImage;

  /// 테스트에서 Cloud Function 대신 쓸 인식 함수. null이면 Gemini 호출.
  final Future<NutritionLabelReading> Function(File file)? recognize;

  /// 테스트에서 Firestore 대신 쓸 "오늘 남은 횟수" 스트림을 만드는 함수.
  /// null이면 [nutritionScanQuotaStatusStream].
  final Stream<NutritionScanQuotaStatus>? Function()? quotaStream;

  @override
  State<NutritionLabelScanScreen> createState() =>
      _NutritionLabelScanScreenState();
}

class _NutritionLabelScanScreenState extends State<NutritionLabelScanScreen> {
  final ImagePicker _picker = ImagePicker();

  /// 하단 "다음" 버튼 아래 여백(안전 영역 위, 음식 검색 '기록 완료'와 같다).
  /// 토스트가 이 버튼을 비킬 때도 같은 값을 쓴다.
  static const double _buttonBottomGap = AppSpacing.lg;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _carbCtrl = TextEditingController();
  final TextEditingController _proteinCtrl = TextEditingController();
  final TextEditingController _fatCtrl = TextEditingController();
  final TextEditingController _kcalCtrl = TextEditingController();

  final FocusNode _nameFocus = FocusNode();
  final FocusNode _amountFocus = FocusNode();
  final FocusNode _carbFocus = FocusNode();
  final FocusNode _proteinFocus = FocusNode();
  final FocusNode _fatFocus = FocusNode();
  final FocusNode _kcalFocus = FocusNode();

  /// 키보드 "다음" 순서. 보이는 순서(제품명 → 기준량 · 열량 → 탄 · 단 · 지)와 같다.
  late final List<FocusNode> _focusNodes = [
    _nameFocus,
    _amountFocus,
    _kcalFocus,
    _carbFocus,
    _proteinFocus,
    _fatFocus,
  ];

  String _unit = 'g';
  String? _imagePath;

  /// [_imagePath] 사진을 찍었는지 앨범에서 골랐는지(Analytics 용).
  late ImageSource _imageSource = widget.initialSource;

  bool _busy = true;
  String? _error;

  /// 마지막 실패가 네트워크·서버 일시 오류라 같은 사진으로 재시도하면
  /// 복구될 수 있는 상태. true일 때만 "다시 시도" 버튼을 노출한다.
  bool _retriable = false;
  NutritionLabelReading _reading = NutritionLabelReading.empty;

  /// 오늘 무료 인식 횟수를 다 써서 서버가 거부한 상태. true면 재촬영·앨범
  /// 선택 버튼을 막아 더 이상 인식을 시도하지 않는다(직접 입력은 계속 가능).
  bool _quotaExceeded = false;

  /// 못 읽은 화면에서 "직접 입력하기"를 눌렀는지. 값을 하나라도 읽었거나 이게
  /// true 면 입력 칸과 '다음'을 보이고, 아니면 다시 촬영 · 앨범 버튼을 보인다.
  bool _manualEntry = false;

  /// 오늘 남은 횟수(사진 아래 줄). initState 에서 한 번 구독한다.
  StreamSubscription<NutritionScanQuotaStatus>? _quotaSub;
  NutritionScanQuotaStatus? _quota;

  /// 다시 촬영 시 이전 사진 경로도 남겨 두었다가 화면을 나갈 때 함께 지운다.
  final Set<String> _capturedImagePaths = {};

  /// 입력 칸 하나에라도 포커스가 있는지. 있으면 키보드 위 툴바(완료 · 위아래
  /// 화살표)가 본문 아래를 덮으므로 그만큼 본문을 줄인다. 그래야 칸을 누르거나
  /// 화살표로 옮겨 갈 때 칸이 툴바 위로 올라온다.
  bool _hasFieldFocus = false;

  void _onFieldFocusChanged() {
    final has = _focusNodes.any((n) => n.hasFocus);
    if (has != _hasFieldFocus) setState(() => _hasFieldFocus = has);
  }

  @override
  void initState() {
    super.initState();
    for (final node in _focusNodes) {
      node.addListener(_onFieldFocusChanged);
    }
    _quotaSub = (widget.quotaStream ?? nutritionScanQuotaStatusStream)()
        ?.listen(
          (quota) {
            if (mounted) setState(() => _quota = quota);
          },
          // 횟수를 못 받아도 인식·입력은 그대로 된다. 줄만 비운다.
          onError: (Object e) => debugPrint('남은 횟수 구독 실패: $e'),
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scan(widget.initialSource, popIfCancelled: true);
    });
  }

  @override
  void dispose() {
    _quotaSub?.cancel();
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _carbCtrl.dispose();
    _proteinCtrl.dispose();
    _fatCtrl.dispose();
    _kcalCtrl.dispose();
    for (final node in _focusNodes) {
      node.dispose();
    }
    _deleteCapturedImages();
    super.dispose();
  }

  /// FoodRecord에는 이미지가 포함되지 않으므로, 이 화면을 벗어나면
  /// (기록 추가·뒤로가기 모두) 촬영 중 남긴 임시 사진 파일을 정리한다.
  void _deleteCapturedImages() {
    for (final path in _capturedImagePaths) {
      try {
        final file = File(path);
        if (file.existsSync()) file.deleteSync();
      } catch (e) {
        debugPrint('스캔 임시 이미지 삭제 실패: $e');
      }
    }
    _capturedImagePaths.clear();
  }

  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: _kFirebaseFunctionsRegion);

  // ── 촬영 · 인식 ─────────────────────────────────────────────

  Future<void> _scan(
    ImageSource source, {
    bool popIfCancelled = false,
  }) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _retriable = false;
    });

    final XFile? picked;
    try {
      final pick = widget.pickImage;
      picked = pick != null
          ? await pick(source)
          : await _picker.pickImage(
              source: source,
              maxWidth: _kScanMaxWidth.toDouble(),
              imageQuality: _kScanImageQuality,
            );
    } catch (e) {
      debugPrint('영양성분표 사진 선택 실패: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '카메라·사진 접근 권한을 확인해주세요.';
      });
      if (popIfCancelled && _imagePath == null) {
        popScanScreenIfCurrent(context);
      }
      return;
    }

    if (!mounted) return;
    if (picked == null) {
      setState(() => _busy = false);
      if (popIfCancelled && _imagePath == null) {
        popScanScreenIfCurrent(context);
      }
      return;
    }

    // 인식 실패해도 사진과 입력 폼은 남겨 직접 입력할 수 있게 한다.
    setState(() {
      _imagePath = picked!.path;
      _imageSource = source;
    });
    _capturedImagePaths.add(picked.path);

    // 네이티브 카메라에서 복귀한 직후 포커스/제스처 상태가 꼬일 수 있어 정리한다.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();

    await _recognizeAndApply(File(picked.path));
  }

  /// 마지막으로 찍은 사진으로 인식만 다시 시도한다. 네트워크 순단 등으로
  /// 실패했을 때 재촬영 없이 복구하는 용도.
  Future<void> _retryRecognition() async {
    final path = _imagePath;
    if (path == null || _busy || _quotaExceeded) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _retriable = false;
    });
    await _recognizeAndApply(File(path));
  }

  /// [file]을 Gemini로 인식해 폼에 반영한다. 실패해도 사진과 입력 폼은
  /// 그대로 두어 사용자가 값을 직접 입력할 수 있게 한다.
  Future<void> _recognizeAndApply(File file) async {
    try {
      final reading = await _recognizeLabel(file);
      // 화면이 "값을 인식하지 못했어요"를 띄우는 기준(_buildNotice)과 같다.
      if (!reading.hasAnyMacro) {
        AnalyticsService.logAiScanEmpty(
          feature: AnalyticsService.logMethodLabelScan,
          source: _imageSource.name,
        );
      }
      if (!mounted) return;
      setState(() {
        _reading = reading;
        _busy = false;
        _retriable = false;
        // 값을 하나도 못 읽은 것은 오류가 아니다(성분표가 아닌 사진 등). 안내는
        // _buildNotice 가 읽은 개수로 띄우고, 오류 신고는 두지 않는다.
        _error = null;
        _applyReading(reading);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        FocusManager.instance.primaryFocus?.unfocus();
      });
    } on _NutritionScanQuotaExceeded catch (e) {
      debugPrint('영양성분표 인식 한도 초과: ${e.message}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _retriable = false;
        _quotaExceeded = true;
        _reading = NutritionLabelReading.empty;
        _error = e.message;
      });
    } on FirebaseFunctionsException catch (e) {
      debugPrint('영양성분표 인식 실패(functions): ${e.code} / ${e.message}');
      final failure = _logFailure(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        // 서버·네트워크 일시 오류는 같은 사진으로 재시도하면 복구될 수 있다.
        // App Check 거부는 같은 기기에서 다시 보내도 대개 풀리지 않는다.
        _retriable = failure != AiScanFailure.appCheck;
        _reading = NutritionLabelReading.empty;
        _error = switch (failure) {
          AiScanFailure.appCheck => '지금은 성분표 인식을 쓸 수 없어요. 값을 직접 입력해주세요.',
          AiScanFailure.network => '인터넷 연결이 불안정해요. 연결을 확인하고 다시 시도해주세요.',
          _ => '지금은 인식이 원활하지 않아요. 잠시 후 다시 시도하거나 값을 직접 입력해주세요.',
        };
      });
    } on SocketException catch (e) {
      debugPrint('영양성분표 인식 실패(network): $e');
      _logFailure(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _retriable = true;
        _reading = NutritionLabelReading.empty;
        _error = '인터넷 연결이 불안정해요. 연결을 확인하고 다시 시도해주세요.';
      });
    } catch (e) {
      debugPrint('영양성분표 인식 실패: $e');
      _logFailure(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _retriable = false;
        _reading = NutritionLabelReading.empty;
        _error = '사진에서 값을 읽지 못했어요. 표가 화면에 꽉 차도록 다시 촬영하거나 직접 입력해주세요.';
      });
    }
  }

  /// 실패 까닭을 나눠 Analytics에 남기고 돌려준다.
  AiScanFailure _logFailure(Object error) {
    final failure = AiScanFailure.of(error);
    AnalyticsService.logAiScanFailed(
      feature: AnalyticsService.logMethodLabelScan,
      reason: failure.analyticsValue,
      code: error is FirebaseFunctionsException ? error.code : null,
    );
    return failure;
  }

  /// Gemini(Cloud Function)로 인식한다. 실패 시 예외를 그대로 던져
  /// [_recognizeAndApply]가 사진·입력 폼을 남긴 채 직접 입력을 안내하게 한다.
  ///
  /// Gemini가 탄단지는 읽었는데 kcal만 못 읽는 경우가 있어, 그럴 때는
  /// 탄단지로부터 역산한 kcal을 최후 수단으로 채운다.
  Future<NutritionLabelReading> _recognizeLabel(File file) async {
    final NutritionLabelReading gemini;
    try {
      gemini = await (widget.recognize ?? _recognizeWithGemini)(file);
    } on FirebaseFunctionsException catch (e) {
      // 무료 한도 초과는 일반 오류와 구분해 그대로 위로 전달한다 —
      // 안 그러면 사용자가 한도를 넘긴 줄 모르게 된다.
      if (e.code == 'resource-exhausted') {
        throw _NutritionScanQuotaExceeded(
          e.message?.trim().isNotEmpty == true
              ? e.message!
              : '오늘 무료 인식 횟수를 모두 사용했어요. 내일 다시 시도해주세요.',
        );
      }
      rethrow;
    }

    if (gemini.kcal == null) {
      final estimated = gemini.estimatedKcal;
      if (estimated != null) return gemini.copyWith(kcal: estimated);
    }
    return gemini;
  }

  Future<NutritionLabelReading> _recognizeWithGemini(File file) async {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw StateError('빈 이미지입니다.');
    }
    final mimeType = _mimeTypeForPath(file.path);
    final callable = _functions.httpsCallable(
      'parseNutritionLabel',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 55)),
    );
    final res = await callable.call({
      'imageBase64': base64Encode(bytes),
      'mimeType': mimeType,
    });

    final data = res.data;
    if (data is! Map) {
      throw StateError('인식 응답 형식이 올바르지 않습니다.');
    }
    final readingRaw = data['reading'];
    if (readingRaw is! Map) {
      throw StateError('인식 결과에 reading이 없습니다.');
    }
    return NutritionLabelReading.fromAiMap(readingRaw);
  }

  String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// 인식된 값만 채우고, 인식되지 않은 항목은 기존 입력을 유지한다.
  void _applyReading(NutritionLabelReading reading) {
    final name = reading.productName?.trim();
    if (name != null && name.isNotEmpty && _nameCtrl.text.trim().isEmpty) {
      _nameCtrl.text = name;
    }
    final basis = reading.basis;
    if (basis != null) {
      _amountCtrl.text = formatLabelNumber(basis.amount);
      _unit = basis.unit;
    } else if (_amountCtrl.text.trim().isEmpty) {
      _amountCtrl.text = '100';
    }
    _fill(_carbCtrl, reading.carb);
    _fill(_proteinCtrl, reading.protein);
    _fill(_fatCtrl, reading.fat);
    _fill(_kcalCtrl, reading.kcal);
  }

  void _fill(TextEditingController ctrl, double? value) {
    if (value == null) return;
    ctrl.text = formatLabelNumber(value);
  }

  // ── 저장 ───────────────────────────────────────────────────

  double? _parseNumber(String raw, {required bool allowZero}) {
    final text = raw.trim().replaceAll(',', '.');
    if (text.isEmpty) return allowZero ? 0 : null;
    final value = double.tryParse(text);
    if (value == null || value.isNaN || value.isInfinite) return null;
    if (value < 0) return null;
    if (!allowZero && value == 0) return null;
    return value;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    showAppToast(
      context,
      message,
      kind: AppToastKind.error,
      // 방금 누른 하단 버튼을 가리지 않게 그 위로 띄운다. 키보드가 올라오면
      // 버튼은 키보드 밑에 가려지므로 더하지 않는다.
      extraBottomInset: _buttonBottomGap + AppSizes.primaryButtonHeight,
      extraBottomInsetWithKeyboard: 0,
    );
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _showSnack('제품명을 입력해주세요');
      return;
    }

    final amount = _parseNumber(_amountCtrl.text, allowZero: false);
    if (amount == null) {
      _showSnack('기준량을 0보다 큰 숫자로 입력해주세요');
      return;
    }

    final carb = _parseNumber(_carbCtrl.text, allowZero: true);
    final protein = _parseNumber(_proteinCtrl.text, allowZero: true);
    final fat = _parseNumber(_fatCtrl.text, allowZero: true);
    if (carb == null || protein == null || fat == null) {
      _showSnack('탄수화물·단백질·지방은 0 이상의 숫자로 입력해주세요');
      return;
    }
    if ((carb + protein + fat) <= 0) {
      _showSnack('탄수화물·단백질·지방 중 하나 이상을 입력해주세요');
      return;
    }

    final kcalInput = _parseNumber(_kcalCtrl.text, allowZero: true);
    if (kcalInput == null) {
      _showSnack('열량은 0 이상의 숫자로 입력해주세요');
      return;
    }
    final kcal = kcalInput > 0 ? kcalInput : carb * 4 + protein * 4 + fat * 9;

    // 기준량 대비 1단위 값을 함께 저장해 두면, 상세 추가 화면에서 그램 수를
    // 바꿔도 비례 계산이 된다. 실제 먹은 양(그램 수)은 여기서 받지 않고
    // FoodDetailScreen에서 설정한다.
    final item = FoodItem.fromJson({
      'name': name,
      'rawServingSize': FoodItem.formatServingLabel(amount, _unit),
      'servingAmount': amount,
      'servingUnit': _unit,
      'kcal': kcal,
      'carb': carb,
      'protein': protein,
      'fat': fat,
      'fiber': 0.0,
      'kcalPerUnit': kcal / amount,
      'carbPerUnit': carb / amount,
      'proteinPerUnit': protein / amount,
      'fatPerUnit': fat / amount,
      'fiberPerUnit': 0.0,
    });

    FocusScope.of(context).unfocus();
    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(builder: (_) => FoodDetailScreen(food: item)),
    );
    if (!mounted) return;
    // 상세 화면에서 취소하면 이 화면(값 수정)으로 그대로 남는다.
    if (record != null) Navigator.pop(context, record);
  }

  // ── UI ────────────────────────────────────────────────────

  /// 입력 칸을 보일지. 값을 하나라도 읽었으면(다 읽음 · 일부만 읽음) 바로 보이고,
  /// 못 읽었으면 "직접 입력하기"를 눌러야 보인다(Figma 21절 A′ · B′).
  bool get _showForm => _manualEntry || _reading.hasAnyMacro;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 키보드가 필드를 가리지 않도록 하고, 스크롤은 폼의 ScrollView가 담당한다.
      // 하단 "다음" 버튼(bottomNavigationBar)은 키보드 밑에 남고 폼만 줄어든다.
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('영양성분표 분석'),
        centerTitle: true,
      ),
      bottomNavigationBar: _imagePath == null ? null : _buildBottomBar(),
      // 사진을 고르기 전(카메라·앨범이 떠 있는 동안)에는 아무것도 읽지 않으므로
      // 비워 둔다. 음식 분석 화면과 같다.
      body: _imagePath == null
          ? const SizedBox.shrink()
          : KeyboardActions(
              // 다른 화면과 같이 disableScroll: true.
              // false면 BottomAreaAvoider가 ScrollView를 한 겹 더 씌워
              // 카메라 복귀 후 필드 탭/입력이 먹통이 되는 경우가 있다.
              disableScroll: true,
              config: buildKeyboardActionsConfig(_focusNodes),
              child: AnimatedPadding(
                // 툴바가 덮는 만큼 본문을 줄인다. 올라올 때는 바로, 내려갈 때만
                // 툴바가 사라지는 움직임에 맞춘다(직접 기록 시트와 같다).
                duration: _hasFieldFocus
                    ? Duration.zero
                    : AppMotion.keyboardBarDismiss,
                curve: AppMotion.keyboardBarDismissCurve,
                padding: EdgeInsets.only(
                  bottom: _hasFieldFocus ? kKeyboardActionsBarHeight : 0,
                ),
                child: _buildBody(_imagePath!),
              ),
            ),
    );
  }

  /// 못 읽은 뒤 "직접 입력하기"로 연 빈 칸인지. 이때는 못 읽었다는 안내를 더
  /// 보이지 않는다(사용자가 이미 직접 넣기로 했다).
  bool get _hidesNotice => _manualEntry && !_reading.hasAnyMacro && !_busy;

  /// 값을 하나라도 읽었을 때(다 읽음 · 일부만 읽음) 첫 칸(제품명) 윗선에 빼꼼
  /// 불꽃이가 걸친다. 못 읽고 직접 입력하는 칸에는 두지 않는다.
  bool get _showsPeek => _reading.hasAnyMacro && !_busy;

  /// 사진 · 남은 횟수, 그 아래 입력 칸(보일 때), 끝에 안내.
  /// 묶음 사이 `xl`, 묶음 안 `sm`(Figma 21절 다듬은 안).
  Widget _buildBody(String path) {
    return ResponsiveContent(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.md,
              AppSpacing.screenHorizontal,
              AppSpacing.xl,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildPreview(path),
                  ScanQuotaUnderPhoto(quota: _quota),
                  // 불꽃이 머리는 남은 횟수 줄 가운데 빈 곳까지 올라온다. 그 줄이
                  // 없으면(로그인 전) 사진에 닿지 않게 조금 더 띄운다.
                  SizedBox(
                    height: _showsPeek && _quota == null
                        ? AppSpacing.xl + AppSpacing.md
                        : AppSpacing.xl,
                  ),
                  // 인식 중: 입력 칸·안내 대신 흔들리는 카메라 불꽃이와 단계 문구.
                  // 새 사진이면 첫 줄부터 다시 시작하도록 사진 경로를 키로 둔다.
                  if (_busy)
                    ScanAnalyzingFlame(
                      key: ValueKey(path),
                      lines: ScanAnalyzingFlame.labelLines,
                      step: AppMotion.scanCopyStepLabel,
                    )
                  else ...[
                    if (_showForm) _buildFields(),
                    if (!_hidesNotice) ...[
                      if (_showForm) const SizedBox(height: AppSpacing.xl),
                      _buildNotice(),
                      ..._buildNoticeActions(),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 제품명 / 기준량 · 열량 / 탄 · 단 · 지. 짧은 숫자를 표와 대조하며 고치는
  /// 칸이라 짝으로 한 줄에 둔다(DESIGN_RULES 11절 "입력칸").
  Widget _buildFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: '제품명',
          controller: _nameCtrl,
          focusNode: _nameFocus,
          textInputAction: TextInputAction.next,
          boxTopOverlay: _showsPeek
              ? const FlamePeek(height: AppSizes.scanResultPeekHeight)
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextFieldRow(
          children: [
            AppTextField(
              label: '기준량',
              suffix: _unit,
              controller: _amountCtrl,
              focusNode: _amountFocus,
              keyboardType: _decimalKeyboard,
              inputFormatters: _numberFormatters,
              textInputAction: TextInputAction.next,
            ),
            // 좁은 폭·큰 글자에서는 '자동 계산'과 단위가 한 칸에 다 들어가지 않아
            // 자리표시가 잘린다. 빈 칸에는 단위를 빼고 값이 들어오면 붙인다.
            ListenableBuilder(
              listenable: _kcalCtrl,
              builder: (context, _) => AppTextField(
                label: '열량',
                suffix: _kcalCtrl.text.isEmpty ? null : 'kcal',
                // 비우면 탄단지로 계산한다(_submit). 도움말 줄 대신 빈 칸에 적는다.
                hint: '자동 계산',
                controller: _kcalCtrl,
                focusNode: _kcalFocus,
                keyboardType: _decimalKeyboard,
                inputFormatters: _numberFormatters,
                textInputAction: TextInputAction.next,
              ),
            ),
          ],
        ),
        if (_reading.nutrientBasis != null ||
            _reading.totalContent != null) ...[
          const SizedBox(height: AppSpacing.xs),
          _buildScaleHint(),
        ],
        const SizedBox(height: AppSpacing.sm),
        AppTextFieldRow(
          children: [
            _macroField('탄수화물', AppColors.macroCarbOnLight, _carbCtrl,
                _carbFocus),
            _macroField('단백질', AppColors.macroProteinOnLight, _proteinCtrl,
                _proteinFocus),
            _macroField('지방', AppColors.macroFatOnLight, _fatCtrl, _fatFocus,
                last: true),
          ],
        ),
      ],
    );
  }

  Widget _macroField(
    String label,
    Color color,
    TextEditingController controller,
    FocusNode focusNode, {
    bool last = false,
  }) {
    return AppTextField(
      label: label,
      labelLeading: ScanMacroDot(color: color),
      suffix: 'g',
      controller: controller,
      focusNode: focusNode,
      keyboardType: _decimalKeyboard,
      inputFormatters: _numberFormatters,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      onSubmitted: last ? (_) => _submit() : null,
    );
  }

  /// 값을 읽었거나 직접 입력 중이면 '다음', 못 읽었으면 다시 촬영 · 앨범 버튼.
  /// 못 읽은 채 다시 인식하는 동안에는 비운다(누를 것이 없다).
  Widget? _buildBottomBar() {
    if (_showForm) return _buildSubmitBar();
    if (_busy) return null;
    final blocked = _quotaExceeded;
    return ScanRetakeBar(
      onCamera: blocked ? null : () => _scan(ImageSource.camera),
      onGallery: blocked ? null : () => _scan(ImageSource.gallery),
    );
  }

  /// 하단 고정 "다음" 버튼. 여기서는 기록하지 않고 먹은 양을 정하는 음식 상세로
  /// 넘어간다(상세의 '기록에 추가하기'가 기록한다). 인식 중에는 누를 수 없다.
  Widget _buildSubmitBar() {
    // ResponsiveContent 로 감싸지 않는다: 하단 자리는 화면 높이를 다 받으므로
    // 그 최소 높이 맞춤 때문에 버튼 줄이 화면을 덮는다.
    return SafeArea(
      top: false,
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
            onPressed: _busy ? null : _submit,
            style: AppButtonStyles.primaryCta,
            child: const Text('다음'),
          ),
        ),
      ),
    );
  }

  /// 고른 사진(1:1, 누르면 크게 보기). 음식 분석 화면과 같은 [ScanPhotoPreview].
  /// 인식 중에도 덮개 없이 그대로 둔다.
  Widget _buildPreview(String path) => ScanPhotoPreview(path: path);

  /// 아래 수치가 어느 양 기준인지. 회색 안내 문장에 기준(예: "100g 기준")만 굵게.
  /// 총 내용량은 안내가 아니라 값이라 늘 굵다.
  /// 총 내용량과 기준을 함께 알릴 때는 가운데점으로 잇지 않고 두 줄로 둔다:
  /// "총 내용량 400g" / "아래 수치는 **100g 기준**이에요".
  Widget _buildScaleHint() {
    final basis = _reading.nutrientBasis;
    final total = _reading.totalContent;
    final totalText = total == null
        ? null
        : '총 내용량 ${formatLabelNumber(total.amount)}${total.unit}';
    // 윗줄(총 내용량, 없으면 한 줄만) + (앞, 굵게, 뒤)
    String? top;
    final (String, String, String) parts;
    var isValue = false;
    if (_reading.isPerHundred) {
      top = totalText ?? '총 내용량은 인식되지 않았어요';
      parts = (
        '아래 수치는 ',
        basis == null ? '100 단위 기준' : '${basis.label} 기준',
        '이에요',
      );
    } else if (_reading.isPerPiece) {
      top = totalText;
      parts = (
        '아래 수치는 ',
        basis == null ? '1개 기준' : '${basis.display} 기준',
        '',
      );
    } else if (total != null) {
      isValue = true;
      parts = (
        '총 내용량 ',
        '${formatLabelNumber(total.amount)}${total.unit} 기준',
        '',
      );
    } else if (basis != null) {
      parts = ('', '${basis.display} 기준', '');
    } else {
      parts = ('표에 적힌 기준량을 확인해주세요', '', '');
    }
    final (lead, strong, tail) = parts;
    final plain = AppTextStyles.small.copyWith(
      height: AppLineHeight.normal,
      color: AppColors.textSecondary,
    );
    final info = plain.copyWith(fontWeight: AppFontWeight.bold);
    final basisLine = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: keepAll(lead)),
          TextSpan(
            text: keepAll(strong),
            style: const TextStyle(
              color: AppColors.textStrong,
              fontWeight: AppFontWeight.bold,
            ),
          ),
          TextSpan(text: keepAll(tail)),
        ],
      ),
      style: isValue ? info : plain,
      semanticsLabel: '$lead$strong$tail',
    );
    if (top == null) return basisLine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(keepAll(top), semanticsLabel: top, style: info),
        basisLine,
      ],
    );
  }

  Widget _buildNotice() {
    // 인식 중에는 부르지 않는다(_buildBody 가 불꽃이 로딩을 대신 둔다).
    final (message, tone) = switch ((_error, _reading.recognizedMacroCount)) {
      (final String e, _) => (e, ScanNoticeTone.error),
      (_, 3) => ('인식된 값이 표와 같은지 확인해주세요.', ScanNoticeTone.info),
      (_, 0) => (
        '값을 인식하지 못했어요. 표가 화면에 꽉 차도록 다시 촬영하거나 직접 입력해주세요.',
        ScanNoticeTone.error,
      ),
      _ => (
        '일부만 인식했어요. 비어있는 값을 채우고 나머지도 확인해주세요.',
        ScanNoticeTone.warning,
      ),
    };
    return ScanNotice(text: message, tone: tone);
  }

  /// 안내 아래 글자 버튼: 못 읽었으면 "직접 입력하기", 잠깐의 오류면 "다시 시도",
  /// 서버·네트워크 오류면 "오류 신고". 값을 못 읽은 것(성분표가 아닌 사진 등)은
  /// 오류가 아니라 오류 신고를 두지 않는다.
  List<Widget> _buildNoticeActions() {
    if (_busy) return const [];
    final reportable = !_quotaExceeded && _error != null;
    final actions = <Widget>[
      if (!_showForm)
        ScanNoticeAction(
          label: '직접 입력하기',
          onPressed: () => setState(() => _manualEntry = true),
        ),
      if (reportable && _retriable)
        ScanNoticeAction(label: '다시 시도', onPressed: _retryRecognition),
      if (reportable) const SupportReportButton(contextLabel: '영양성분표 스캔'),
    ];
    if (actions.isEmpty) return const [];
    return [
      const SizedBox(height: AppSpacing.xxs),
      ScanNoticeActions(children: actions),
    ];
  }
}

// ── 숫자 입력 ────────────────────────────────────────────────

const TextInputType _decimalKeyboard = TextInputType.numberWithOptions(
  decimal: true,
);

final List<TextInputFormatter> _numberFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
];
