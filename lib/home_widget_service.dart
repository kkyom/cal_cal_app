import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'calorie_dashboard.dart' show MacroData;
import 'firestore_service.dart';
import 'flame_status.dart';
import 'models.dart';

/// 홈 화면·잠금 화면 위젯(iOS WidgetKit)에 넘기는 "오늘" 요약.
///
/// 대시보드 카드와 같은 숫자가 보이도록 [MacroData] 로 계산한다.
/// 먹은 kcal 과 불꽃이 상태 모두 음식별 kcal 합([MealEntry.kcal])이 기준이다.
@immutable
class HomeWidgetSnapshot {
  const HomeWidgetSnapshot({
    required this.dateKey,
    required this.goalKcal,
    required this.intakeKcal,
    required this.remainKcal,
    required this.overKcal,
    required this.carb,
    required this.protein,
    required this.fat,
    required this.carbGoal,
    required this.proteinGoal,
    required this.fatGoal,
    required this.hasRecord,
    required this.flameState,
    required this.flameLine,
  });

  /// [FirestoreService.dateStorageKey] 형식(`yyyy-MM-dd`, 기기 로컬 날짜).
  /// 위젯은 이 날짜가 오늘이 아니면 섭취를 0으로 보고 목표 전체를 남은 칼로리로 보여준다.
  final String dateKey;
  final int goalKcal;
  final int intakeKcal;
  final int remainKcal;
  final int overKcal;
  final double carb;
  final double protein;
  final double fat;
  final double carbGoal;
  final double proteinGoal;
  final double fatGoal;

  /// 음식이 하나라도 기록됐는지. 없으면 위젯은 시간대별 장면(기다림·관찰·꺼져 감)을 그린다.
  final bool hasRecord;

  /// 대시보드 카드와 같은 기준([flameStateFor])으로 고른 불꽃이 상태.
  final FlameState flameState;

  /// 중간 위젯 불꽃이 한마디. 상태의 후보 1이다.
  final String flameLine;

  /// [date] 하루의 식사와 현재 목표로 요약을 만든다.
  factory HomeWidgetSnapshot.fromMeals({
    required DateTime date,
    required List<MealEntry> meals,
    required double carbGoal,
    required double proteinGoal,
    required double fatGoal,
  }) {
    double sum(double Function(FoodRecord f) pick) => meals.fold<double>(
      0,
      (total, m) => total + m.foods.fold<double>(0, (s, f) => s + pick(f)),
    );
    final carb = sum((f) => f.carb);
    final protein = sum((f) => f.protein);
    final fat = sum((f) => f.fat);
    // 대시보드의 `_totalKcal` 과 같은 계산.
    final goalKcal = (carbGoal * 4 + proteinGoal * 4 + fatGoal * 9).round();
    final data = MacroData(
      carb: carb,
      protein: protein,
      fat: fat,
      intakeKcal: meals.fold<double>(0, (total, m) => total + m.kcal),
      totalKcal: goalKcal,
    );
    final hasRecord = meals.any((m) => m.foods.isNotEmpty);
    // 위젯은 기록 없는 날을 시간대 장면으로 그려 "어제도 없음"을 따로 보지 않는다.
    final flameState = flameStateFor(
      hasRecord: hasRecord,
      intakeKcal: data.intakeKcal,
      goalKcal: goalKcal.toDouble(),
      yesterdayHasRecord: true,
    );
    return HomeWidgetSnapshot(
      dateKey: FirestoreService.dateStorageKey(date),
      goalKcal: goalKcal,
      intakeKcal: data.intakeKcal.round(),
      remainKcal: data.remainKcal.round(),
      overKcal: data.overKcal.round(),
      carb: carb,
      protein: protein,
      fat: fat,
      carbGoal: carbGoal,
      proteinGoal: proteinGoal,
      fatGoal: fatGoal,
      hasRecord: hasRecord,
      flameState: flameState,
      flameLine: flameBubbleCopies[flameState]!.first,
    );
  }

  /// App Group UserDefaults 에 저장할 키·값. 키 이름은 Swift 쪽
  /// `ios/CalCalWidget/WidgetData.swift` 의 `Keys` 와 반드시 같아야 한다.
  Map<String, Object> toWidgetData() => {
    HomeWidgetKeys.signedIn: true,
    HomeWidgetKeys.dateKey: dateKey,
    HomeWidgetKeys.goalKcal: goalKcal,
    HomeWidgetKeys.intakeKcal: intakeKcal,
    HomeWidgetKeys.remainKcal: remainKcal,
    HomeWidgetKeys.overKcal: overKcal,
    HomeWidgetKeys.carb: carb,
    HomeWidgetKeys.protein: protein,
    HomeWidgetKeys.fat: fat,
    HomeWidgetKeys.carbGoal: carbGoal,
    HomeWidgetKeys.proteinGoal: proteinGoal,
    HomeWidgetKeys.fatGoal: fatGoal,
    HomeWidgetKeys.hasRecord: hasRecord,
    HomeWidgetKeys.flameState: flameState.name,
    HomeWidgetKeys.flameLine: flameLine,
  };
}

/// Dart ↔ Swift 가 공유하는 UserDefaults 키.
abstract final class HomeWidgetKeys {
  static const signedIn = 'cc_signed_in';
  static const dateKey = 'cc_date';
  static const goalKcal = 'cc_goal_kcal';
  static const intakeKcal = 'cc_intake_kcal';
  static const remainKcal = 'cc_remain_kcal';
  static const overKcal = 'cc_over_kcal';
  static const carb = 'cc_carb';
  static const protein = 'cc_protein';
  static const fat = 'cc_fat';
  static const carbGoal = 'cc_carb_goal';
  static const proteinGoal = 'cc_protein_goal';
  static const fatGoal = 'cc_fat_goal';
  static const hasRecord = 'cc_has_record';

  /// [FlameState.name] (`started`, `over` 등).
  static const flameState = 'cc_flame_state';
  static const flameLine = 'cc_flame_line';
}

/// 위젯을 눌러 앱이 열렸을 때 할 일.
enum HomeWidgetAction {
  /// 사진 AI 기록을 바로 시작 (`calcal://photo?homeWidget`).
  openPhoto,

  /// 대시보드(오늘)를 연다 (`calcal://today?homeWidget`).
  openToday,
}

/// iOS 홈 화면 위젯 연동.
///
/// * 데이터: [FirestoreService] 가 식사·목표를 저장하거나 다른 기기 변경을 받을 때
///   [requestUpdate] 를 불러, 오늘 요약을 App Group 에 쓰고 위젯을 다시 그리게 한다.
///   보고 있는 날짜(대시보드의 `_selectedDate`)와 상관없이 항상 "오늘"을 보낸다.
/// * 탭: 위젯 링크는 `calcal://<host>?homeWidget` 형식이다. `homeWidget` 쿼리가
///   있어야 home_widget 플러그인이 가로채 [actions] 로 넘겨준다.
/// * 위젯은 부가 기능이라 모든 오류를 삼킨다. iOS 외 플랫폼에서는 아무것도 하지 않는다.
class HomeWidgetService {
  HomeWidgetService._();

  /// Runner·위젯 익스텐션 entitlements 의 App Group 과 같아야 한다.
  static const appGroupId = 'group.com.kyom.calCalApp';

  /// Swift `Widget.kind` 와 같아야 한다.
  static const remainingWidgetKind = 'CalCalRemainingWidget';
  static const macroWidgetKind = 'CalCalMacroWidget';

  /// 오늘 요약을 읽는 위젯. 저장할 때마다 모두 다시 그린다.
  static const _dataWidgetKinds = [remainingWidgetKind, macroWidgetKind];

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool _ready = false;
  static Timer? _debounce;
  static bool _initialActionTaken = false;

  /// 앱 시작 시 한 번. App Group 을 지정해야 이후 저장이 위젯과 공유된다.
  static Future<void> init() async {
    if (!_supported) return;
    try {
      await HomeWidget.setAppGroupId(appGroupId);
      _ready = true;
      // 다른 기기에서 바뀐 기록·목표도 위젯에 반영한다. 이 기기의 저장은
      // FirestoreService 의 save 함수가 직접 requestUpdate 를 부른다.
      FirestoreService.changes.listen((_) => requestUpdate());
    } catch (e) {
      debugPrint('HomeWidget: App Group 설정 실패(무시): $e');
    }
  }

  /// 오늘 요약을 위젯에 다시 보낸다. 저장이 연달아 일어나도 한 번만 보내도록 모은다.
  static void requestUpdate() {
    if (!_ready) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_pushToday());
    });
  }

  static Future<void> _pushToday() async {
    if (!FirestoreService.isReady) {
      await clear();
      return;
    }
    final snapshot = HomeWidgetSnapshot.fromMeals(
      date: DateTime.now(),
      meals: FirestoreService.loadMealsForDate(DateTime.now()),
      carbGoal: FirestoreService.loadCarbGoal(),
      proteinGoal: FirestoreService.loadProteinGoal(),
      fatGoal: FirestoreService.loadFatGoal(),
    );
    await _write(snapshot.toWidgetData());
  }

  /// 로그아웃·탈퇴 시 이전 사용자의 숫자가 홈 화면에 남지 않도록 비운다.
  static Future<void> clear() async {
    if (!_ready) return;
    _debounce?.cancel();
    await _write({HomeWidgetKeys.signedIn: false});
  }

  static Future<void> _write(Map<String, Object> data) async {
    try {
      for (final entry in data.entries) {
        await HomeWidget.saveWidgetData<Object>(entry.key, entry.value);
      }
      for (final kind in _dataWidgetKinds) {
        await HomeWidget.updateWidget(iOSName: kind);
      }
    } catch (e) {
      debugPrint('HomeWidget: 위젯 갱신 실패(무시): $e');
    }
  }

  static int? _iosMajorVersion;

  /// 테스트에서 iOS 버전을 정한다. null 이면 기기에서 읽는다.
  @visibleForTesting
  static set debugIosMajorVersion(int? version) => _iosMajorVersion = version;

  /// iOS 큰 버전(예: 18). iOS가 아니거나 읽지 못하면 null.
  static Future<int?> iosMajorVersion() async {
    if (_iosMajorVersion != null) return _iosMajorVersion;
    if (!_supported) return null;
    try {
      final info = await DeviceInfoPlugin().iosInfo;
      return _iosMajorVersion = int.tryParse(
        info.systemVersion.split('.').first,
      );
    } catch (e) {
      debugPrint('HomeWidget: iOS 버전 확인 실패(무시): $e');
      return null;
    }
  }

  /// 홈 화면이나 잠금 화면에 우리 위젯을 하나라도 추가했는지. 읽지 못하면 null.
  static Future<bool?> hasInstalledWidget() async {
    try {
      return (await HomeWidget.getInstalledWidgets()).isNotEmpty;
    } catch (e) {
      debugPrint('HomeWidget: 추가한 위젯 확인 실패(무시): $e');
      return null;
    }
  }

  /// 위젯 링크 → 할 일. `homeWidget` 쿼리가 없는 링크는 위젯 탭이 아니다.
  @visibleForTesting
  static HomeWidgetAction? actionFromUri(Uri? uri) {
    if (uri == null || !uri.queryParameters.containsKey('homeWidget')) {
      return null;
    }
    return uri.host == 'photo'
        ? HomeWidgetAction.openPhoto
        : HomeWidgetAction.openToday;
  }

  /// 위젯을 눌러 앱이 처음 실행됐다면 그 동작을 한 번만 돌려준다.
  /// 플러그인은 프로세스가 살아 있는 동안 같은 링크를 계속 돌려주므로, 대시보드가
  /// 다시 만들어져도(로그아웃 후 재로그인 등) 같은 동작이 반복되지 않게 막는다.
  static Future<HomeWidgetAction?> takeInitialAction() async {
    if (!_supported || _initialActionTaken) return null;
    _initialActionTaken = true;
    try {
      return actionFromUri(await HomeWidget.initiallyLaunchedFromHomeWidget());
    } catch (e) {
      debugPrint('HomeWidget: 실행 링크 확인 실패(무시): $e');
      return null;
    }
  }

  /// 앱이 이미 실행 중일 때 위젯을 누르면 들어오는 동작.
  static Stream<HomeWidgetAction> get actions {
    if (!_supported) return const Stream.empty();
    return HomeWidget.widgetClicked
        .map(actionFromUri)
        .where((a) => a != null)
        .cast<HomeWidgetAction>();
  }
}
