import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

import 'models.dart';
import 'nutrition_scan_quota.dart';

/// 홈(대시보드)에서 보고 있는 날짜. 하단 메뉴바 셸이 갖고 홈·캘린더 탭이 함께 쓴다.
///
/// 늘 날짜만(자정) 담는다. 시각이 섞이면 같은 날인데도 값이 달라져 리스너가
/// 쓸데없이 불리고 "같은 날" 비교가 어긋난다.
class SelectedDateNotifier extends ValueNotifier<DateTime> {
  SelectedDateNotifier(DateTime day) : super(dateOnly(day));

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  set value(DateTime newValue) => super.value = dateOnly(newValue);

  void goToToday() => value = DateTime.now();
}

/// 셸이 홈 탭에 시키는 일. 대시보드 State 가 구현해 [HomeTabController]에 붙인다.
/// 기록은 모두 홈이 보고 있는 날짜에 들어간다.
abstract interface class HomeTabActions {
  /// 음식 사진으로 기록한다.
  ///
  /// - 기록 버튼 메뉴의 "음식 촬영": 고른 [source](카메라)로 바로 간다.
  ///   메뉴가 미리 조회해 둔 남은 인식 횟수([quota])를 넘겨 다시 조회하지 않는다.
  ///   무료 횟수를 다 썼으면 [source]가 있어도 안내 시트가 뜬다.
  /// - 홈 화면 위젯의 사진 버튼: [source] 없이 부르면 촬영·앨범을 고르는 시트부터다.
  Future<void> openPhotoRecord({
    ImageSource? source,
    Future<NutritionScanQuotaStatus>? quota,
  });

  /// 기록 버튼 메뉴의 "영양성분표 촬영": 카메라로 성분표를 찍어 읽고, 상세에서
  /// 먹은 양을 정한 뒤 식사를 골라([recordFood]와 같은 시트) 기록한다. 무료 횟수를
  /// 다 썼으면 카메라 대신 안내 시트가 뜬다. [quota]는 [openPhotoRecord]와 같다.
  Future<void> openLabelRecord({Future<NutritionScanQuotaStatus>? quota});

  /// 기록 버튼 메뉴의 "앨범에서 선택": 영양성분표 / 음식 사진 중 무엇을 고를지
  /// 묻는 시트를 띄우고, 고른 종류로 앨범을 연다. 그 뒤는 [openLabelRecord]·
  /// [openPhotoRecord]와 같다. 무료 횟수를 다 썼으면 시트가 선택지 대신 안내만
  /// 보인다. [quota]는 [openPhotoRecord]와 같다.
  Future<void> openAlbumRecord({Future<NutritionScanQuotaStatus>? quota});

  /// 기록 버튼 메뉴의 "검색": 식사를 고르게 한 뒤 그 식사의 검색 화면을 연다.
  Future<void> openSearchRecord();

  /// 마이 식단 탭에서 고른 음식을 식사를 골라 기록한다.
  Future<void> recordFood(FoodRecord record, {required String method});

  /// 목표 계산(온보딩)을 연다. 불꽃이 안내가 목표 버튼을 짚고 있을 때 쓴다.
  Future<void> openGoalSetup();

  /// 설정 탭의 "목표 수정": 홈 카드의 "목표 수정"과 같은 화면을 열고 저장한다.
  /// 홈이 열어야 목표일 칸이 같이 보이고, 저장한 값이 홈 카드에도 바로 반영된다.
  /// 아직 목표를 정하지 않았으면 홈 카드처럼 목표 계산([openGoalSetup])을 연다.
  Future<void> openGoalEdit();

  /// 홈 칸을 다시 눌렀을 때 맨 위로 올린다. [animate]가 false면 바로 옮긴다
  /// (불꽃이 안내를 다시 볼 때. 안내가 짚을 자리를 곧바로 읽어야 한다).
  void scrollToTop({bool animate = true});
}

/// 불꽃이 안내가 짚는 홈 안의 자리. 셸이 만들어 홈에 넘기고, 홈은 해당 위젯에
/// 키를 단다. 화면에 없는 것(목표를 이미 정한 계정의 목표 버튼)은 키가 붙지 않아
/// 안내가 그 단계를 건너뛴다.
class HomeGuideTargets {
  /// 주간 줄.
  final GlobalKey weekStrip = GlobalKey(debugLabel: 'guide-week-strip');

  /// 목표 없는 카드의 "내 목표 계산하기" 버튼.
  final GlobalKey goalButton = GlobalKey(debugLabel: 'guide-goal-button');
}

/// 셸과 대시보드를 잇는다. 대시보드가 만들어지면 [attach], 사라지면 [detach] 한다.
class HomeTabController {
  HomeTabActions? _actions;

  HomeTabActions? get actions => _actions;

  void attach(HomeTabActions actions) => _actions = actions;

  void detach(HomeTabActions actions) {
    if (identical(_actions, actions)) _actions = null;
  }
}

/// 홈 위에 떠도 홈을 "떠난" 것으로 치지 않는 창에 붙이는 route 이름.
/// 대화창(`showDialog` 계열)은 이름 없이도 그렇게 본다. 대화창만 여는 작은
/// 시트(식사 메뉴)처럼, 화면으로 이어지지 않는 창에 붙인다.
const String homeQuietRouteName = 'home-quiet';

/// 홈 위에 떠도 홈을 가린 것으로 치지 않는 창인지([HomeVisibility]). 대화창·
/// 날짜·시각 고르는 창은 모두 [RawDialogRoute]다.
bool isHomeQuietRoute(Route<dynamic> route) =>
    route is RawDialogRoute || route.settings.name == homeQuietRouteName;

/// 앱 루트 Navigator 에 쌓인 route. [HomeReturnWatcher]가 홈을 가린 것이
/// 대화창뿐인지 알려고 쓴다(`isCurrent`만으로는 대화창과 시트를 가를 수 없다).
class AppRouteStack extends NavigatorObserver with ChangeNotifier {
  final List<Route<dynamic>> _routes = [];

  /// [route] 위에 [isHomeQuietRoute]가 아닌 route 가 있는지. [route]가 이 스택에
  /// 없으면(관찰자를 붙이지 않은 Navigator) null.
  bool? isCoveredByScreen(Route<dynamic> route) {
    final i = _routes.indexOf(route);
    if (i < 0) return null;
    return _routes.skip(i + 1).any((r) => !isHomeQuietRoute(r));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    notifyListeners();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    notifyListeners();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    notifyListeners();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      _routes[i] = newRoute;
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
    notifyListeners();
  }
}

/// 앱의 [MaterialApp.navigatorObservers]에 넣는 하나뿐인 관찰자.
final AppRouteStack appRouteStack = AppRouteStack();

/// 셸이 탭마다 씌워, 그 탭이 지금 하단 메뉴바에서 골라져 있는지 알린다.
///
/// 셸은 고르지 않은 탭을 [TickerMode]로도 끄지만, [TickerMode]는 탭 위를 덮은
/// 화면으로도 꺼져서 "다른 탭에 갔다 왔다"와 "홈에서 연 화면이 닫혔다"를 가를
/// 수 없다. 그래서 탭 고름만 따로 내려 준다.
class MainTabActive extends InheritedWidget {
  const MainTabActive({
    super.key,
    required this.active,
    this.covered = false,
    required super.child,
  });

  final bool active;

  /// 셸이 탭 위에 펼친 층(기록 메뉴, 불꽃이 안내)이 있는지. 이 층은 route 가 아니라
  /// `ModalRoute.isCurrent`로는 알 수 없다.
  final bool covered;

  /// 위에 셸이 없으면 null.
  static bool? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MainTabActive>()?.active;

  /// 지금 [covered]인지. 창을 띄우기 직전처럼 한 번 물을 때 쓴다. 메뉴를 여닫을
  /// 때마다 탭이 다시 그려지지 않도록 바뀜을 알리지는 않는다.
  static bool isCovered(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MainTabActive>()?.covered ?? false;

  @override
  bool updateShouldNotify(MainTabActive oldWidget) =>
      active != oldWidget.active;
}

/// 다른 탭에 갔다가 홈 탭으로 돌아온 순간에 [onReturn]을 부르고, 이어서
/// [builder]로 다시 그린다. 탭은 셸이 씌운 [MainTabActive]로 알고, 그것이 없으면
/// 부르지 않는다. 홈에서 연 화면·시트·대화창이 닫힐 때는 부르지 않는다.
///
/// [builder]가 만든 위젯 아래에서는 [HomeVisibility.maybeOf]로 지금 홈이
/// 보이는지 읽을 수 있다(기록 직후 연출이 시작할 때를 고른다). 보임은 홈 탭이
/// 켜져 있고 화면·시트에 덮이지 않은 것이다. 대화창처럼 [isHomeQuietRoute]인
/// 창은 덮은 것으로 치지 않는다.
///
/// 셸은 보이지 않는 탭을 [TickerMode]로 끄고, [AppRouteStack]은 홈 위에 쌓인
/// route 를 안다. 둘 다 빌드 때만 계산하므로 다시 그려지기만 하거나 앱이
/// 백그라운드에서 돌아올 때는 바뀌지 않는다. 화면이 닫히자마자 다른 화면이
/// 열리는(시트 → 검색) 경우는 한 프레임 안에서 끝나 보임이 켜지지 않는다.
class HomeReturnWatcher extends StatefulWidget {
  const HomeReturnWatcher({
    super.key,
    required this.onReturn,
    required this.builder,
    this.routes,
  });

  /// 상태를 바꾸지 말고 표시만 남긴다. 바로 뒤 [builder]가 그 표시를 읽는다.
  final VoidCallback onReturn;
  final WidgetBuilder builder;

  /// 비우면 [appRouteStack]. 이 관찰자가 붙지 않은 Navigator 에서는 대화창도
  /// 화면처럼 홈을 덮은 것으로 본다(홈 route 가 current 인지만 본다).
  final AppRouteStack? routes;

  @override
  State<HomeReturnWatcher> createState() => _HomeReturnWatcherState();
}

class _HomeReturnWatcherState extends State<HomeReturnWatcher> {
  /// 지난 빌드 때 홈 탭이 골라져 있었는지. 셸 밖이면 null.
  bool? _tabActive;

  AppRouteStack get _routes => widget.routes ?? appRouteStack;

  @override
  void initState() {
    super.initState();
    _routes.addListener(_onRoutesChanged);
  }

  @override
  void didUpdateWidget(HomeReturnWatcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.routes ?? appRouteStack;
    if (!identical(old, _routes)) {
      old.removeListener(_onRoutesChanged);
      _routes.addListener(_onRoutesChanged);
    }
  }

  @override
  void dispose() {
    _routes.removeListener(_onRoutesChanged);
    super.dispose();
  }

  // route 가 바뀐 프레임에 다시 빌드해 보임 여부를 계산한다. 같은 프레임 안의
  // 닫기 + 열기는 한 번의 빌드로 합쳐진다.
  void _onRoutesChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabActive = MainTabActive.maybeOf(context);
    if (_tabActive == false && tabActive == true) widget.onReturn();
    _tabActive = tabActive;

    final route = ModalRoute.of(context);
    final covered = route == null
        ? false
        : (_routes.isCoveredByScreen(route) ?? !route.isCurrent);
    final visible = TickerMode.valuesOf(context).enabled && !covered;
    return HomeVisibility(visible: visible, child: widget.builder(context));
  }
}

/// [HomeReturnWatcher]가 계산한 "홈이 지금 보이는가"(탭이 켜져 있고 화면에
/// 덮이지 않음, 대화창은 덮은 것으로 치지 않음). 빌드 때만 다시 계산한다.
class HomeVisibility extends InheritedWidget {
  const HomeVisibility({
    super.key,
    required this.visible,
    required super.child,
  });

  final bool visible;

  /// 위에 [HomeReturnWatcher]가 없으면 null.
  static bool? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeVisibility>()?.visible;

  @override
  bool updateShouldNotify(HomeVisibility oldWidget) =>
      visible != oldWidget.visible;
}
