import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'ai_scan_failure.dart';
import 'analytics_service.dart';
import 'food_detail_screen.dart';
import 'food_item.dart';
import 'food_photo_analysis.dart';
import 'models.dart';
import 'nutrition_scan_quota.dart';
import 'responsive_content.dart';
import 'scan_source_widgets.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 업로드 크기를 줄이면서 음식 형태는 충분히 보이는 크기.
/// (영양성분표 스캔과 같은 값. Gemini 3 계열은 이미지당 고정 토큰이라
/// 크기를 줄여도 Gemini 비용은 같다.)
const int _kPhotoMaxWidth = 1536;
const int _kPhotoImageQuality = 90;

/// 홈에서 "사진으로 기록"을 눌렀을 때 뜨는 촬영 방법 선택 시트. 검색 화면의
/// 사진으로 기록 시트에서 '음식 사진'을 고른 다음 단계와 같은 모양이다.
/// 취소하거나 무료 한도를 다 썼으면 null.
Future<ImageSource?> showFoodPhotoSourceSheet(
  BuildContext context,
  NutritionScanQuotaStatus quota,
) async {
  // 결제 비활성화: 구독 화면을 열 수 없어 "구독하기"는 두지 않는다.
  final choice = await showPhotoRecordSheet(
    context,
    quota: quota,
    only: PhotoRecordKind.foodPhoto,
    onWatchAd: closeSheetForPendingAdCharge,
  );
  return choice?.source;
}

/// [FoodPhotoAnalysisScreen]이 기록을 마치고 돌려주는 값.
class FoodPhotoLogResult {
  const FoodPhotoLogResult({required this.mealId, required this.foods});

  /// 기록할 식사의 [MealEntry.id].
  final String mealId;
  final List<FoodRecord> foods;
}

/// 음식 사진을 AI로 분석해 음식별 양·칼로리를 보여주고, 고른 식사에
/// 한 번에 기록하는 화면. 기록하면 [FoodPhotoLogResult]를 돌려준다.
class FoodPhotoAnalysisScreen extends StatefulWidget {
  const FoodPhotoAnalysisScreen({
    super.key,
    required this.initialSource,
    this.meals = const [],
    this.addToPendingList = false,
    @visibleForTesting this.pickImage,
    @visibleForTesting this.analyze,
    @visibleForTesting this.now,
    @visibleForTesting this.quotaStream,
  });

  final ImageSource initialSource;

  /// 기록할 수 있는 식사 목록(대시보드에서 보고 있는 날짜).
  /// [addToPendingList]가 false 면 비어 있으면 안 된다.
  final List<MealEntry> meals;

  /// 검색 화면에서 열었을 때 true. 식사는 이미 정해져 있어 고르는 칩을 두지 않고,
  /// 결과는 그 화면의 담은 목록에 들어간다([FoodPhotoLogResult.mealId]는 빈 값).
  final bool addToPendingList;

  /// 테스트에서 카메라·앨범 대신 쓸 사진 선택 함수. null이면 [ImagePicker].
  final Future<XFile?> Function(ImageSource source)? pickImage;

  /// 테스트에서 Cloud Function 대신 쓸 분석 함수. null이면 [analyzeFoodPhoto].
  final Future<FoodPhotoAnalysis> Function(File file)? analyze;

  /// 테스트에서 기본 식사 선택 시각을 고정하기 위한 시계. null이면 지금.
  final DateTime Function()? now;

  /// 테스트에서 Firestore 대신 쓸 "오늘 남은 횟수" 스트림을 만드는 함수.
  /// null이면 [nutritionScanQuotaStatusStream].
  final Stream<NutritionScanQuotaStatus>? Function()? quotaStream;

  @override
  State<FoodPhotoAnalysisScreen> createState() =>
      _FoodPhotoAnalysisScreenState();
}

/// 결과 목록의 한 줄. 상세 화면에서 양을 바꾸면 [amountLabel]도 바뀐다.
class _Entry {
  _Entry(this.record, this.amountLabel);

  FoodRecord record;
  String amountLabel;
}

class _FoodPhotoAnalysisScreenState extends State<FoodPhotoAnalysisScreen> {
  final ImagePicker _picker = ImagePicker();

  String? _imagePath;
  bool _busy = false;
  String? _error;
  bool _retriable = false;
  bool _quotaExceeded = false;

  /// 인식된 음식을 사용자가 모두 지웠는지. "음식을 못 찾음"과 구분해 안내한다.
  bool _removedAll = false;

  /// 분석이 끝나면 채워진다. 음식을 못 찾았으면 빈 목록.
  List<_Entry>? _entries;
  late String _selectedMealId;

  /// 다시 촬영한 사진까지 모두 기억했다가 화면을 나갈 때 지운다.
  final Set<String> _capturedImagePaths = {};

  /// 오늘 남은 횟수(사진 아래 줄). initState 에서 한 번 구독한다.
  StreamSubscription<NutritionScanQuotaStatus>? _quotaSub;
  NutritionScanQuotaStatus? _quota;

  @override
  void initState() {
    super.initState();
    _quotaSub = (widget.quotaStream ?? nutritionScanQuotaStatusStream)()
        ?.listen(
          (quota) {
            if (mounted) setState(() => _quota = quota);
          },
          // 횟수를 못 받아도 분석은 그대로 된다. 줄만 비운다.
          onError: (Object e) => debugPrint('남은 횟수 구독 실패: $e'),
        );
    _selectedMealId = widget.addToPendingList ? '' : _defaultMealId();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pickAndAnalyze(widget.initialSource, popIfCancelled: true);
    });
  }

  @override
  void dispose() {
    _quotaSub?.cancel();
    for (final path in _capturedImagePaths) {
      try {
        final file = File(path);
        if (file.existsSync()) file.deleteSync();
      } catch (e) {
        debugPrint('음식 사진 임시 파일 삭제 실패: $e');
      }
    }
    super.dispose();
  }

  /// 지금 시각에 맞는 고정 식사(아침/점심/저녁)를 기본으로 고른다.
  String _defaultMealId() {
    final hour = (widget.now ?? DateTime.now)().hour;
    final name = hour < 10
        ? '아침'
        : hour < 15
        ? '점심'
        : '저녁';
    final match = widget.meals.where((m) => m.isFixed && m.name == name);
    if (match.isNotEmpty) return match.first.id;
    return widget.meals.first.id;
  }

  MealEntry get _selectedMeal => widget.meals.firstWhere(
    (m) => m.id == _selectedMealId,
    orElse: () => widget.meals.first,
  );

  // ── 촬영 · 분석 ─────────────────────────────────────────────

  Future<void> _pickAndAnalyze(
    ImageSource source, {
    bool popIfCancelled = false,
  }) async {
    final XFile? picked;
    try {
      final pick = widget.pickImage;
      picked = pick != null
          ? await pick(source)
          : await _picker.pickImage(
              source: source,
              maxWidth: _kPhotoMaxWidth.toDouble(),
              imageQuality: _kPhotoImageQuality,
            );
    } catch (e) {
      debugPrint('음식 사진 선택 실패: $e');
      if (!mounted) return;
      if (popIfCancelled && _imagePath == null) {
        Navigator.pop(context);
        return;
      }
      setState(() => _error = '카메라·사진 접근 권한을 확인해주세요.');
      return;
    }

    if (!mounted) return;
    if (picked == null) {
      if (popIfCancelled && _imagePath == null) Navigator.pop(context);
      return;
    }

    _capturedImagePaths.add(picked.path);
    setState(() {
      _imagePath = picked!.path;
      _entries = null;
    });
    await _analyze();
  }

  Future<void> _analyze() async {
    final path = _imagePath;
    if (path == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _retriable = false;
    });

    try {
      final analysis = await (widget.analyze ?? analyzeFoodPhoto)(File(path));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _entries = [
          for (final f in analysis.foods) _Entry(f.toRecord(), f.amountLabel),
        ];
        _removedAll = false;
      });
    } on FoodPhotoQuotaExceeded catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _quotaExceeded = true;
        _error = e.message;
      });
    } on FirebaseFunctionsException catch (e) {
      debugPrint('음식 사진 분석 실패(functions): ${e.code} / ${e.message}');
      final failure = _logFailure(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        // App Check 거부는 같은 기기에서 다시 보내도 대개 풀리지 않는다.
        _retriable = failure != AiScanFailure.appCheck;
        _error = switch (failure) {
          AiScanFailure.appCheck => '지금은 사진 분석을 쓸 수 없어요. 음식 검색으로 기록해주세요.',
          AiScanFailure.network => '인터넷 연결이 불안정해요. 연결을 확인하고 다시 시도해주세요.',
          _ => '지금은 분석이 원활하지 않아요. 잠시 후 다시 시도해주세요.',
        };
      });
    } on SocketException catch (e) {
      debugPrint('음식 사진 분석 실패(network): $e');
      _logFailure(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _retriable = true;
        _error = '인터넷 연결이 불안정해요. 연결을 확인하고 다시 시도해주세요.';
      });
    } catch (e) {
      debugPrint('음식 사진 분석 실패: $e');
      _logFailure(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _retriable = true;
        _error = '사진을 분석하지 못했어요. 다시 시도하거나 다른 사진을 골라주세요.';
      });
    }
  }

  /// 실패 까닭을 나눠 Analytics에 남기고 돌려준다.
  AiScanFailure _logFailure(Object error) {
    final failure = AiScanFailure.of(error);
    AnalyticsService.logAiScanFailed(
      feature: AnalyticsService.logMethodPhotoAi,
      reason: failure.analyticsValue,
      code: error is FirebaseFunctionsException ? error.code : null,
    );
    return failure;
  }

  // ── 결과 편집 · 기록 ──────────────────────────────────────────

  Future<void> _editEntry(int index) async {
    final entry = _entries![index];
    final record = await Navigator.push<FoodRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailScreen(
          food: FoodItem.fromFoodRecord(entry.record),
          initialInputAmount: entry.record.sourceLoggedAmount,
          editing: true,
        ),
      ),
    );
    if (!mounted || record == null) return;
    setState(() {
      final amount = record.sourceLoggedAmount;
      entry.record = record;
      if (amount != null) entry.amountLabel = '${_fmt(amount)}g';
    });
  }

  void _removeEntry(int index) {
    setState(() {
      _entries!.removeAt(index);
      if (_entries!.isEmpty) _removedAll = true;
    });
  }

  void _submit() {
    final entries = _entries;
    if (entries == null || entries.isEmpty) return;
    Navigator.pop(
      context,
      FoodPhotoLogResult(
        mealId: widget.addToPendingList ? '' : _selectedMeal.id,
        foods: [for (final e in entries) e.record],
      ),
    );
  }

  static String _fmt(double v) => v.round().toString();

  // ── UI ────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final entries = _busy || _error != null ? null : _entries;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(LucideIcons.chevronLeft),
          iconSize: AppSizes.iconNav,
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        ),
        title: const Text('음식 분석'),
        centerTitle: true,
      ),
      bottomNavigationBar: _showsRetake
          // 분석 실패 · 음식 없음: 다시 촬영(주요) · 앨범에서 선택(보조).
          ? ScanRetakeBar(
              onCamera: _quotaExceeded
                  ? null
                  : () => _pickAndAnalyze(ImageSource.camera),
              onGallery: _quotaExceeded
                  ? null
                  : () => _pickAndAnalyze(ImageSource.gallery),
            )
          : entries != null && entries.isNotEmpty
          ? _buildBottomBar(entries)
          : null,
      body: _imagePath == null
          ? const SizedBox.shrink()
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    AppSpacing.md,
                    AppSpacing.screenHorizontal,
                    AppSpacing.xl,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: ResponsiveContent(
                      maxWidth: 420,
                      child: _busy
                          ? _buildAnalyzing()
                          : _error != null
                          ? _buildError()
                          : entries == null
                          ? const SizedBox.shrink()
                          : entries.isEmpty
                          ? _buildNoFood()
                          : _buildResult(entries),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// 고른 사진(1:1, 누르면 크게 보기). 영양성분표 분석 화면과 같은 [ScanPhotoPreview].
  /// [dimmed]·[overlay]는 분석 중 화면만 쓴다.
  Widget _photo({bool dimmed = false, Widget? overlay}) {
    return ScanPhotoPreview(
      path: _imagePath!,
      overlay: dimmed || overlay != null
          ? Stack(
              fit: StackFit.expand,
              children: [
                if (dimmed) Container(color: Colors.black.withValues(alpha: 0.45)),
                ?overlay,
              ],
            )
          : null,
    );
  }

  Widget _buildAnalyzing() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _photo(
          dimmed: true,
          overlay: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome, color: Colors.white, size: 36),
                SizedBox(height: 8),
                Text(
                  'AI가 음식을 분석하고 있어요',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: AppFontSize.body,
                    fontWeight: AppFontWeight.semibold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '보통 5초 정도 걸려요',
                  style: TextStyle(color: AppColors.textOnDarkMuted, fontSize: AppFontSize.small),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            minHeight: 6,
            color: AppColors.brandPrimary,
            backgroundColor: Colors.black.withValues(alpha: 0.08),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '사진 속 음식 종류와 양을 추정하고 있어요',
          style: TextStyle(
            fontSize: AppFontSize.small,
            fontWeight: AppFontWeight.semibold,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: Colors.black45,
              minimumSize: const Size(64, 44),
            ),
            child: const Text('취소'),
          ),
        ),
      ],
    );
  }

  /// 분석이 끝났는데 기록할 음식이 없는지(실패 · 음식 없음 · 모두 지움). 이때는
  /// 하단에 다시 촬영 · 앨범 버튼을 붙인다. 불꽃이는 두지 않는다(2026-12-16 사용자
  /// 결정: 빈 자리가 화면 아래로 밀려 내려야 보였다).
  bool get _showsRetake =>
      _imagePath != null &&
      !_busy &&
      (_error != null || (_entries?.isEmpty ?? false));

  /// 사진과 그 바로 아래 오늘 남은 횟수(Figma 21절 C′ · D′).
  Widget _photoWithQuota() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _photo(),
        ScanQuotaUnderPhoto(quota: _quota),
      ],
    );
  }

  Widget _buildError() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _photoWithQuota(),
        const SizedBox(height: AppSpacing.xl),
        ScanNotice(text: _error!, tone: ScanNoticeTone.error),
        if (_retriable && !_quotaExceeded) ...[
          const SizedBox(height: AppSpacing.xxs),
          ScanNoticeActions(
            children: [
              ScanNoticeAction(label: '다시 시도', onPressed: _analyze),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildNoFood() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _photoWithQuota(),
        const SizedBox(height: AppSpacing.xl),
        // 못 찾음은 영양성분표 못 읽음과 같은 빨강 안내다. 모두 지움은 사용자가
        // 한 일이라 오류가 아니므로 남색 그대로 둔다.
        _removedAll
            ? const ScanNotice(
                icon: LucideIcons.utensilsCrossed,
                text: '기록할 음식을 모두 지웠어요. 다시 찍거나 뒤로 가서 취소해주세요.',
              )
            : const ScanNotice(
                tone: ScanNoticeTone.error,
                text: '사진에서 음식을 찾지 못했어요. 음식이 잘 보이게 다시 찍어주세요.',
              ),
      ],
    );
  }

  /// 묶음 사이 `xl`, 사진 · 요약 사이와 목록 · 안내 사이 `md`, 목록 안 `xs`
  /// (Figma 21절 C′).
  Widget _buildResult(List<_Entry> entries) {
    final records = [for (final e in entries) e.record];
    double sum(double Function(FoodRecord r) f) =>
        records.fold(0, (s, r) => s + f(r));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _photoWithQuota(),
        // 요약 카드 윗선에 빼꼼 불꽃이가 걸친다. 머리는 남은 횟수 줄 가운데 빈
        // 곳에 들어가고, 그 줄이 없으면(로그인 전) 머리 높이만큼 비운다.
        SizedBox(
          height: _quota == null
              ? FlamePeek.visibleHeight(AppSizes.scanResultPeekHeight) +
                    AppSpacing.sm
              : AppSpacing.xl,
        ),
        TopEdgeOverlay(
          overlay: const FlamePeek(height: AppSizes.scanResultPeekHeight),
          child: _SummaryCard(
            kcal: sum((r) => r.kcal),
            carb: sum((r) => r.netCarb),
            protein: sum((r) => r.protein),
            fat: sum((r) => r.fat),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          '인식된 음식 ${entries.length}개',
          style: AppTextStyles.body.copyWith(
            fontWeight: AppFontWeight.bold,
            color: AppColors.textStrong,
          ),
        ),
        for (var i = 0; i < entries.length; i++) ...[
          const SizedBox(height: AppSpacing.xs),
          Dismissible(
            key: ObjectKey(entries[i]),
            direction: DismissDirection.endToStart,
            onDismissed: (_) => _removeEntry(i),
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.statusOver,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: const Icon(
                LucideIcons.trash2,
                size: AppSizes.iconMd,
                color: AppColors.textOnDark,
              ),
            ),
            child: _FoodResultTile(
              entry: entries[i],
              onEdit: () => _editEntry(i),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        const ScanNotice(
          icon: LucideIcons.circleCheck,
          text: 'AI 사진 분석 완료! 음식을 누르면 양을 바꾸고, 왼쪽으로 밀면 빠져요.',
        ),
        if (!widget.addToPendingList) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            '어느 식사에 기록할까요?',
            style: AppTextStyles.body.copyWith(
              fontWeight: AppFontWeight.bold,
              color: AppColors.textStrong,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          // 식사가 많으면(간식 2·3 …) 다음 줄로 내린다. 좌우로 밀지 않는다.
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final meal in widget.meals)
                _MealChip(
                  label: meal.name,
                  selected: meal.id == _selectedMeal.id,
                  onTap: () => setState(() => _selectedMealId = meal.id),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildBottomBar(List<_Entry> entries) {
    final kcal = entries.fold<double>(0, (s, e) => s + e.record.kcal);
    // 음식 검색 '기록 완료'와 같은 자리: 바 면 없이 화면 바탕 위에 둔다.
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.sm,
          AppSpacing.screenHorizontal,
          AppSpacing.lg,
        ),
        child: SizedBox(
          height: AppSizes.primaryButtonHeight,
          child: FilledButton(
            onPressed: _submit,
            // 기록으로 이어지는 핵심 동작은 밤색(primaryCtaNight).
            style: AppButtonStyles.primaryCtaNight,
            child: Text(
              widget.addToPendingList
                  ? '기록에 추가하기 · ${_fmt(kcal)} kcal'
                  : '${_selectedMeal.name}에 기록하기 · ${_fmt(kcal)} kcal',
            ),
          ),
        ),
      ),
    );
  }
}

/// 숫자(굵게) + 단위(회색) 한 덩이. "616 kcal", "77g".
TextSpan _numberUnit(
  String number,
  String unit, {
  required double numberSize,
  required double unitSize,
}) {
  return TextSpan(
    children: [
      TextSpan(
        text: number,
        style: TextStyle(
          fontSize: numberSize,
          fontWeight: AppFontWeight.bold,
          color: AppColors.textStrong,
        ),
      ),
      TextSpan(
        text: unit,
        style: TextStyle(
          fontSize: unitSize,
          fontWeight: AppFontWeight.regular,
          color: AppColors.textSecondary,
        ),
      ),
    ],
  );
}

/// 결과 맨 위 요약: 예상 칼로리와 탄단지 비율 막대 + 점 범례(Figma 21절 C′).
/// 범례는 "탄수화물 77g"처럼 이름을 줄이지 않고 다 쓴다(2026-12-16 사용자 결정).
/// 막대 몫은 kcal 기준(탄·단 4, 지 9)이라 칼로리 숫자와 같은 것을 나눠 보인다.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.kcal,
    required this.carb,
    required this.protein,
    required this.fat,
  });

  final double kcal;
  final double carb;
  final double protein;
  final double fat;

  static String _fmt(double v) => v.round().toString();

  @override
  Widget build(BuildContext context) {
    final parts = [
      ('탄수화물', carb, carb * 4, AppColors.macroCarbOnLight),
      ('단백질', protein, protein * 4, AppColors.macroProteinOnLight),
      ('지방', fat, fat * 9, AppColors.macroFatOnLight),
    ];
    // 막대 몫. 반올림 뒤 0인 몫은 빼서 틈만 남지 않게 한다.
    final flexes = [for (final p in parts) (p.$3 * 10).round()];
    final hasBar = flexes.any((f) => f > 0);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '이 사진의 예상 칼로리',
            style: AppTextStyles.small.copyWith(
              fontWeight: AppFontWeight.bold,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text.rich(
            _numberUnit(
              _fmt(kcal),
              ' kcal',
              numberSize: AppFontSize.hero,
              unitSize: AppFontSize.headline,
            ),
          ),
          if (hasBar) ...[
            const SizedBox(height: AppSpacing.sm),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  AppSizes.compositionBarHeight / 2,
                ),
                child: SizedBox(
                  height: AppSizes.compositionBarHeight,
                  child: Row(
                    children: [
                      for (var i = 0; i < parts.length; i++)
                        if (flexes[i] > 0)
                          Expanded(
                            flex: flexes[i],
                            child: Container(
                              color: parts[i].$4,
                              // 몫 사이 틈은 카드 면(흰색)으로 둔다.
                              margin: EdgeInsets.only(
                                left: flexes.take(i).any((f) => f > 0)
                                    ? AppSizes.reportBarGap
                                    : 0,
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              for (final p in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScanMacroDot(color: p.$4),
                    const SizedBox(width: AppSpacing.xs),
                    // 탄수화물 색은 글자 대비가 부족해 글자는 글자색으로 둔다.
                    Text.rich(
                      TextSpan(
                        text: '${p.$1} ',
                        style: AppTextStyles.small.copyWith(
                          color: AppColors.textSecondary,
                        ),
                        children: [
                          _numberUnit(
                            _fmt(p.$2),
                            'g',
                            numberSize: AppFontSize.small,
                            unitSize: AppFontSize.small,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 분석 결과의 음식 한 줄(이름·양·탄단지·kcal·수정 버튼).
class _FoodResultTile extends StatelessWidget {
  const _FoodResultTile({required this.entry, required this.onEdit});

  final _Entry entry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final r = entry.record;
    String g(double v) => v.round().toString();
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onEdit,
        child: Padding(
          // 오른쪽은 연필 버튼의 탭 영역(48)이 여백을 대신한다.
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xxs,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: AppFontWeight.bold,
                        color: AppColors.textStrong,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      entry.amountLabel,
                      style: AppTextStyles.small.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                    Text(
                      '탄 ${g(r.netCarb)}g · 단 ${g(r.protein)}g · 지 ${g(r.fat)}g',
                      style: AppTextStyles.small.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Text.rich(
                _numberUnit(
                  g(r.kcal),
                  ' kcal',
                  numberSize: AppFontSize.body,
                  unitSize: AppFontSize.small,
                ),
              ),
              IconButton(
                onPressed: onEdit,
                icon: const Icon(LucideIcons.pencil),
                iconSize: AppSizes.iconSm,
                color: AppColors.textTertiary,
                tooltip: '양 수정',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 어느 식사에 기록할지 고르는 단일 선택 칩(높이 44, 칩이 여러 줄로 놓여
/// 탭 영역 하한을 `minTouchCompact`로 둔다).
class _MealChip extends StatelessWidget {
  const _MealChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.brandPrimary : AppColors.bgSurface,
        shape: StadiumBorder(
          side: selected
              ? BorderSide.none
              : const BorderSide(color: AppColors.borderChip),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.minTouchCompact,
              minWidth: AppSizes.minTouch,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: selected ? AppFontWeight.bold : AppFontWeight.semibold,
                    color: selected ? AppColors.textOnDark : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
