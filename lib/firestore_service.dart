import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'food_item.dart';
import 'home_widget_service.dart';
import 'models.dart';
import 'my_diet_category.dart';
import 'onboarding_screen.dart';

/// 이미 다른 사용자가 쓰고 있는 닉네임으로 [FirestoreService.updateNickname]을
/// 호출했을 때 던져진다.
class NicknameTakenException implements Exception {
  const NicknameTakenException();
}

/// 매크로 목표의 출처. 수동 편집 후에는 자동 재계산이 값을 덮지 않는다.
enum GoalsSource { auto, manual }

/// 월별 캘린더에 표시할 하루 목표 달성 정도.
/// [none]은 그날 기록이 없거나(끼니에 음식 없음), 저장 당시 목표 스냅샷이
/// 없는(이 기능 출시 이전 기록) 경우로, 점을 표시하지 않는다.
enum GoalAchievement { none, good, warn, bad }

/// 기록한 날 하루의 달성 정도. [goalKcal](저장 당시 목표 스냅샷)이 없으면
/// [GoalAchievement.none], 먹은 kcal 과의 차이가 ±100 이내면 good, ±300 이내면
/// warn, 그 밖이면 bad. 달력([FirestoreService.achievementForDate])과 불꽃이
/// 리포트가 같은 기준을 쓰도록 여기 하나만 둔다.
GoalAchievement goalAchievementFor({
  required double intakeKcal,
  required double? goalKcal,
}) {
  if (goalKcal == null) return GoalAchievement.none;
  final diff = (intakeKcal - goalKcal).abs();
  if (diff <= 100) return GoalAchievement.good;
  if (diff <= 300) return GoalAchievement.warn;
  return GoalAchievement.bad;
}

/// 불꽃이 도감 장부의 한 줄: 뱃지를 모은 날, 그 뒤 도감을 열어 보았는지([seen]),
/// 모았다고 알려 주었는지([told], 기록 탭의 새 불꽃이 시트).
typedef FlameDexRecord = ({DateTime earnedOn, bool seen, bool told});

/// 게스트 기록을 다른 계정으로 옮길 때 들고 가는 스냅샷.
///
/// 카카오 로그인(커스텀 토큰)이나 이미 가입된 소셜 계정으로의 로그인은 uid 가
/// 바뀌어 `linkWithCredential` 로 기록을 이어갈 수 없다. 그래서 로그인 전에
/// 게스트 기록을 메모리로 떠 두었다가, 새 계정이 비어 있으면 [FirestoreService.init]
/// 이 그 계정에 써 넣는다.
class GuestDataSnapshot {
  const GuestDataSnapshot({
    required this.sourceUid,
    required this.userFields,
    required this.mealDocs,
    required this.dataDocs,
  });

  final String sourceUid;

  /// 사용자 문서에서 옮길 필드(프로필·목표·알림 설정 등).
  final Map<String, dynamic> userFields;

  /// 날짜 키 → `meals/{날짜}` 문서 내용.
  final Map<String, Map<String, dynamic>> mealDocs;

  /// 문서 id → `data/{id}` 문서 내용(마이 식단·도감 장부).
  final Map<String, Map<String, dynamic>> dataDocs;

  bool get isEmpty =>
      userFields.isEmpty && mealDocs.isEmpty && dataDocs.isEmpty;
}

/// 사용자 문서에 있던 마이 식단(옛 위치)을 `data/myDiet`의 목록에 합친다.
/// 지금 목록을 앞에 두고, 옛 목록에서 같은 id 가 없는 것만 뒤에 붙인다.
/// 옛 버전 앱이 사용자 문서에 다시 더한 음식도 이렇게 합쳐진다.
List<Map<String, dynamic>> mergeLegacyMyDiet(
  List<Object?> current,
  List<Object?> legacy,
) {
  final out = [
    for (final e in current)
      if (e is Map) Map<String, dynamic>.from(e),
  ];
  final ids = {for (final e in out) e['id']};
  for (final e in legacy) {
    if (e is! Map) continue;
    if (ids.contains(e['id'])) continue;
    ids.add(e['id']);
    out.add(Map<String, dynamic>.from(e));
  }
  return out;
}

/// 사용자 문서에 있던 도감 장부(옛 위치)를 `data/flameDex` 장부에 합친다.
/// 같은 뱃지가 둘 다 있으면 지금 장부를 따른다.
Map<String, dynamic> mergeLegacyFlameDex(
  Map<String, dynamic>? current,
  Map<Object?, Object?> legacy,
) => {
  for (final e in legacy.entries)
    if (e.key is String) e.key! as String: e.value,
  ...?current,
};

/// [GuestDataSnapshot] 을 새 계정에 적용한 결과.
enum GuestImportOutcome {
  /// 새 계정이 비어 있어 게스트 기록을 옮겼다.
  imported,

  /// 새 계정에 이미 기록이 있어 그 기록을 쓰고, 게스트 기록은 옮기지 않았다.
  keptExisting,
}

/// 게스트에게 "로그인하고 백업하기" 배너를 보여줄지 판단한다.
///
/// 잃을 기록이 생긴 뒤([minRecordedDays]일 이상 기록)에만 보여주고, 닫으면
/// [snooze] 동안 숨기며, [maxDismissals]번 닫으면 더는 보여주지 않는다.
bool shouldShowBackupNudge({
  required bool isGuest,
  required int recordedDays,
  required int dismissCount,
  required DateTime? lastDismissedAt,
  required DateTime now,
  int minRecordedDays = 3,
  int maxDismissals = 3,
  Duration snooze = const Duration(days: 7),
}) {
  if (!isGuest) return false;
  if (recordedDays < minRecordedDays) return false;
  if (dismissCount >= maxDismissals) return false;
  if (lastDismissedAt == null) return true;
  return now.difference(lastDismissedAt) >= snooze;
}

/// `meals/{날짜}` 문서에 저장 시각(서버 시각)을 남기는 필드. 앱을 켤 때 이
/// 시각으로 "지난번 뒤에 바뀐 날"만 서버에서 받는다.
const String kMealUpdatedAtField = 'updatedAt';

/// 기기 캐시만 믿지 않고 서버에서 식단 기록 전체를 다시 읽는 간격. 캐시가
/// 일부 지워졌거나, 옛 버전 앱이 [kMealUpdatedAtField] 없이 쓴 기록이 있어도
/// 이 간격 안에 바로잡힌다.
const Duration kMealsFullSyncInterval = Duration(days: 7);

/// 바뀐 기록을 받을 때 기준 시각에서 앞으로 더 당겨 보는 여유. 경계에 걸친
/// 쓰기를 놓치지 않게 하며, 그만큼 겹쳐 받는 기록은 몇 개뿐이다.
const Duration kMealsWatchMargin = Duration(minutes: 10);

/// 이번에 앱을 켤 때 식단 기록 전체를 서버에서 다시 읽어야 하는지.
/// 이 기기에서 전체를 읽은 적이 없거나, [kMealsFullSyncInterval]이 지났거나,
/// 기기 시계가 그 시각보다 앞으로 돌아갔으면 전체를 읽는다.
bool mealsNeedFullSync({
  required DateTime? lastFullSyncAt,
  required DateTime now,
}) {
  if (lastFullSyncAt == null) return true;
  if (now.isBefore(lastFullSyncAt)) return true;
  return now.difference(lastFullSyncAt) >= kMealsFullSyncInterval;
}

/// 읽어 둔 식단 기록 다음부터 서버에서 지켜볼 기준 시각. 가장 늦은
/// [kMealUpdatedAtField]에서 [kMealsWatchMargin]을 뺀다. 저장 시각이 남은
/// 기록이 하나도 없으면 처음(1970년)부터 본다. 저장 시각이 아직 서버에서 정해지지
/// 않은(오프라인에서 쓴) 기록은 값이 null 이라 건너뛴다.
Timestamp mealsWatchFrom(Iterable<Map<String, dynamic>> docs) {
  DateTime? latest;
  for (final data in docs) {
    final stamp = data[kMealUpdatedAtField];
    if (stamp is! Timestamp) continue;
    final at = stamp.toDate();
    if (latest == null || at.isAfter(latest)) latest = at;
  }
  if (latest == null) return Timestamp.fromMillisecondsSinceEpoch(0);
  return Timestamp.fromDate(latest.subtract(kMealsWatchMargin));
}

/// Firestore 기반 데이터 레이어. [StorageService](구 Hive 버전)대체
///
/// 화면 코드는 대부분 동기 함수(`loadXxx`/`saveXxx`)를 그대로 호출할 수 있도록,
/// 로그인 직후 [init]에서 사용자 문서 + 식사 기록을 인메모리 캐시로 미리 읽어온 뒤
/// 그 캐시를 기준으로 값을 읽고, 쓰기는 캐시 갱신과 동시에 Firestore로 write-through한다.
/// 또한 사용자 문서/식사 컬렉션에 실시간 리스너를 걸어 다른 기기에서 생긴 변경을
/// [changes] 스트림으로 알려준다.
class FirestoreService {
  FirestoreService._();

  static const _defaultMealNames = ['아침', '점심', '저녁'];

  static String? _uid;
  static Map<String, dynamic> _userDoc = {};
  static Map<String, dynamic> _subscriptionDoc = {};
  static final Map<String, List<MealEntry>> _mealsCache = {};
  /// 날짜별 끼니 저장 시점의 목표 kcal 스냅샷. 월별 캘린더의 달성 여부 표시에 쓰인다.
  static final Map<String, double> _goalKcalCache = {};

  /// `data/myDiet` 문서(`{items: [...]}`). 없으면 빈 맵.
  static Map<String, dynamic> _myDietDoc = {};

  /// `data/myDietCategories` 문서(`{categories: [...]}`). 없으면 빈 맵.
  static Map<String, dynamic> _myDietCategoriesDoc = {};

  /// `data/flameDex` 문서(도감 장부). 문서가 없으면 null — 장부를 쓴 적 없는 계정.
  static Map<String, dynamic>? _flameDexDoc;

  static StreamSubscription? _userSub;
  static StreamSubscription? _mealsSub;
  static StreamSubscription? _subscriptionSub;
  static StreamSubscription? _dataSub;

  static final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  /// 다른 기기에서(또는 실시간 리스너를 통해) 데이터가 바뀌었을 때 발생하는 스트림.
  /// 화면에서 구독해 다시 그리면 다중 기기 동기화가 반영된다.
  static Stream<void> get changes => _changesController.stream;

  static bool get isReady => _uid != null;

  /// [init]이 내 정보를 끝까지 읽었는지. [isReady]는 읽는 동안에도 true 라,
  /// 읽은 내용에 따라 새로 쓰는 일(도감 장부 맞추기)은 이것을 본다.
  static bool get isLoaded => _loaded;
  static bool _loaded = false;

  /// 지금 불러와 있는 사용자. 기다렸다가 쓰는 작업이 그사이 계정이 바뀌었는지
  /// 확인할 때 쓴다.
  static String? get currentUid => _uid;

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _userRef(String uid) =>
      _db.collection('users').doc(uid);

  /// 사용자 문서 아래 `data` 컬렉션. 사용자 문서에는 기본 정보만 두고, 목록처럼
  /// 커지는 앱 데이터는 여기 문서 하나씩 둔다([_myDietDocId], [_flameDexDocId]).
  static CollectionReference<Map<String, dynamic>> _dataRef(String uid) =>
      _userRef(uid).collection('data');

  static const String _myDietDocId = 'myDiet';

  /// 마이 식단 문서에 함께 두지 않는다. 그 문서는 저장할 때마다 `{items: ...}`로
  /// 통째로 바뀌어서, 카테고리를 모르는 옛 버전 앱이 저장하면 지워진다.
  static const String _myDietCategoriesDocId = 'myDietCategories';
  static const String _flameDexDocId = 'flameDex';

  /// 예전에 마이 식단·도감 장부를 담던 사용자 문서 필드. 앱을 켤 때
  /// [_moveLegacyUserFields]가 `data` 문서로 옮기고 지운다.
  static const String _legacyMyDietField = 'myDiet';
  static const String _legacyFlameDexField = 'flameDex';

  /// 구독(Pro) 상태 문서. App Store Server API/Notifications를 처리하는
  /// Cloud Functions(Admin SDK)만 쓸 수 있다 — 클라이언트는 읽기 전용.
  static DocumentReference<Map<String, dynamic>> _subscriptionRef(
    String uid,
  ) => _db.collection('subscriptions').doc(uid);

  /// Firebase Auth 세션에서 소셜 로그인 제공자 저장
  /// 반환값: `google` / `apple` / `kakao` / null
  static String? resolveAuthProvider() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    if (user.uid.startsWith('kakao:')) return 'kakao';
    for (final p in user.providerData) {
      switch (p.providerId) {
        case 'google.com':
          return 'google';
        case 'apple.com':
          return 'apple';
      }
    }
    return null;
  }

  // --- 초기화 / 해제 ---

  /// 콜드 스타트 직후엔 App Check 토큰이 준비되기 전이라 첫 get()이
  /// permission-denied / unavailable 로 실패할 수 있다. 여기서 사용자 문서를
  /// 못 읽으면 온보딩 완료 여부를 알 수 없어 사용자가 온보딩 화면으로
  /// 되돌아가므로, 짧게 재시도하고 그래도 안 되면 로컬 캐시라도 읽는다.
  static Future<DocumentSnapshot<Map<String, dynamic>>> _getUserDocResilient(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    Object? lastErr;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        return await ref.get();
      } catch (e) {
        lastErr = e;
        debugPrint('FirestoreService: 사용자 문서 get 실패 ($attempt/3): $e');
        await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
      }
    }
    try {
      final cached = await ref.get(const GetOptions(source: Source.cache));
      debugPrint('FirestoreService: 서버 실패 → 로컬 캐시에서 사용자 문서 로드');
      return cached;
    } catch (_) {
      throw lastErr ?? StateError('사용자 문서를 불러오지 못했습니다.');
    }
  }

  /// 이 기기에서 그 사용자의 식단 기록 전체를 서버에서 마지막으로 읽은 시각
  /// (SharedPreferences, 사용자마다 따로).
  static const String _mealsFullSyncPrefPrefix = 'mealsFullSyncAt.';

  /// 식단 기록 전체를 읽어 온다. 서버에서 전체를 읽는 건 [mealsNeedFullSync]일
  /// 때뿐이고, 그 밖에는 기기 캐시에서 읽는다(서버 읽기 없음). 캐시 다음에 바뀐
  /// 기록은 [init]의 리스너가 [mealsWatchFrom]부터 받아 온다.
  ///
  /// 캐시가 비어 있으면 믿지 않고 서버에서 읽는다. 서버에서 읽었는데 오프라인이라
  /// 캐시 결과가 왔으면 전체를 읽은 것으로 치지 않는다.
  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _loadMeals(
    String uid,
    CollectionReference<Map<String, dynamic>> meals,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final prefKey = '$_mealsFullSyncPrefPrefix$uid';
    final lastMs = prefs.getInt(prefKey);
    final now = DateTime.now();
    final needFull = mealsNeedFullSync(
      lastFullSyncAt:
          lastMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastMs),
      now: now,
    );
    if (!needFull) {
      final cached = await meals.get(const GetOptions(source: Source.cache));
      if (cached.docs.isNotEmpty) return cached.docs;
    }
    final snap = await meals.get();
    if (!snap.metadata.isFromCache) {
      await prefs.setInt(prefKey, now.millisecondsSinceEpoch);
    }
    return snap.docs;
  }

  /// 식단 기록 문서 하나를 캐시에 넣는다(목표 스냅샷이 없으면 지운다).
  static void _putMealDoc(String key, Map<String, dynamic> data) {
    _mealsCache[key] = _decodeMeals(data);
    final goalKcal = _decodeGoalKcal(data);
    if (goalKcal != null) {
      _goalKcalCache[key] = goalKcal;
    } else {
      _goalKcalCache.remove(key);
    }
  }

  /// 로그인 직후 호출. 사용자 문서와 식사 기록을 모두 읽어와 캐시를 채우고,
  /// 이후 변경 사항을 실시간으로 반영하는 리스너를 등록한다.
  ///
  /// 식사 기록은 대개 기기 캐시에서 읽고, 서버에서는 지난번 뒤에 바뀐 날만
  /// 받는다([_loadMeals]). 기록이 쌓여도 앱을 켤 때의 서버 읽기가 늘지 않는다.
  static Future<void> init(String uid) async {
    await dispose();
    _uid = uid;
    final ref = _userRef(uid);
    final mealsRef = ref.collection('meals');
    final authProvider = resolveAuthProvider();

    final authNickname =
        FirebaseAuth.instance.currentUser?.displayName?.trim();
    final hasAuthNickname =
        authNickname != null && authNickname.isNotEmpty;

    // 식사 기록·구독 정보는 사용자 문서를 기다릴 필요가 없다(보안 규칙은 uid 만
    // 본다). 차례로 읽으면 서버 왕복이 세 번 쌓여 첫 화면이 그만큼 늦어지므로,
    // 먼저 보내 두고 사용자 문서를 처리한 뒤 결과를 받는다. ignore() 는 사용자
    // 문서 단계가 먼저 실패해 아래 await 까지 못 갈 때 이 둘의 오류가 "처리 안 된
    // 오류"로 따로 보고되지 않게 할 뿐, 아래 await 은 오류를 그대로 받는다.
    final mealsRead = _loadMeals(uid, mealsRef)..ignore();
    final subRead = _subscriptionRef(uid).get()..ignore();
    // 마이 식단·도감 장부(`data` 문서들)도 같은 까닭으로 먼저 보낸다.
    final dataRead = _dataRef(uid).get()..ignore();

    final snap = await _getUserDocResilient(ref);
    if (!snap.exists) {
      final created = <String, dynamic>{
        'onboardingCompleted': false,
        'createdAt': FieldValue.serverTimestamp(),
        'authProvider': ?authProvider,
        if (hasAuthNickname) 'nickname': authNickname,
      };
      await ref.set(created);
      _userDoc = {
        'onboardingCompleted': false,
        'authProvider': ?authProvider,
        if (hasAuthNickname) 'nickname': authNickname,
      };
    } else {
      _userDoc = snap.data() ?? {};
      final patch = <String, dynamic>{};
      if (authProvider != null && _userDoc['authProvider'] != authProvider) {
        patch['authProvider'] = authProvider;
      }
      final storedNickname = (_userDoc['nickname'] as String?)?.trim();
      if ((storedNickname == null || storedNickname.isEmpty) &&
          hasAuthNickname) {
        patch['nickname'] = authNickname;
      }
      if (patch.isNotEmpty) {
        _userDoc = {..._userDoc, ...patch};
        await ref.set(patch, SetOptions(merge: true));
      }
    }

    // 먼저 보낸 두 읽기는 콜드 스타트 직후 App Check 토큰이 준비되기 전에 나가
    // 실패할 수 있다(사용자 문서 읽기가 재시도하는 이유와 같다). 사용자 문서를
    // 읽어 낸 지금은 토큰이 준비됐을 것이므로 실패했으면 한 번 더 읽는다. 그래도
    // 실패하면 init 이 실패하고 호출부(부트스트랩)가 처음부터 다시 시도한다.
    final mealDocs = await mealsRead.catchError(
      (Object _) => _loadMeals(uid, mealsRef),
    );
    for (final doc in mealDocs) {
      _putMealDoc(doc.id, doc.data());
    }
    final mealsWatchStart = mealsWatchFrom(mealDocs.map((d) => d.data()));

    final subSnap = await subRead.catchError(
      (Object _) => _subscriptionRef(uid).get(),
    );
    _subscriptionDoc = subSnap.data() ?? {};

    final dataSnap = await dataRead.catchError(
      (Object _) => _dataRef(uid).get(),
    );
    for (final doc in dataSnap.docs) {
      _putDataDoc(doc.id, doc.data());
    }
    await _moveLegacyUserFields(uid, ref);

    await _applyPendingImport(uid, ref);
    _loaded = true;

    _userSub = ref.snapshots().listen(
      (doc) {
        _userDoc = doc.data() ?? {};
        _changesController.add(null);
      },
      onError: (Object e) {
        debugPrint('FirestoreService: 사용자 문서 listen 오류: $e');
      },
    );
    // 전체 기록이 아니라 읽어 둔 기록 다음에 바뀐 날만 지켜본다. 첫 결과가 곧
    // "지난번 뒤에 다른 기기에서 바뀐 기록"이다. 저장 시각은 늘기만 하므로 한 번
    // 걸린 날이 조건에서 빠지는 일은 없다.
    _mealsSub = mealsRef
        .where(kMealUpdatedAtField, isGreaterThanOrEqualTo: mealsWatchStart)
        .snapshots()
        .listen(
      (qs) {
        for (final change in qs.docChanges) {
          // 조건에서 빠진 날(옛 버전 앱이 저장 시각 없이 다시 쓴 날 등)은 마지막
          // 내용을 그대로 둔다. 다음 전체 읽기 때 바로잡힌다.
          if (change.type == DocumentChangeType.removed) continue;
          _putMealDoc(change.doc.id, change.doc.data() ?? {});
        }
        _changesController.add(null);
      },
      onError: (Object e) {
        debugPrint('FirestoreService: 식사 기록 listen 오류: $e');
      },
    );

    _subscriptionSub = _subscriptionRef(uid).snapshots().listen(
      (doc) {
        _subscriptionDoc = doc.data() ?? {};
        _changesController.add(null);
      },
      onError: (Object e) {
        debugPrint('FirestoreService: 구독 상태 listen 오류: $e');
      },
    );

    _dataSub = _dataRef(uid).snapshots().listen(
      (qs) {
        for (final change in qs.docChanges) {
          final data = change.type == DocumentChangeType.removed
              ? null
              : change.doc.data();
          _putDataDoc(change.doc.id, data);
        }
        _changesController.add(null);
      },
      onError: (Object e) {
        debugPrint('FirestoreService: data 문서 listen 오류: $e');
      },
    );

    // 홈 화면 위젯을 이 사용자의 오늘 기록으로 맞춘다.
    HomeWidgetService.requestUpdate();
  }

  /// 로그아웃 시 캐시와 리스너를 모두 정리한다.
  static Future<void> dispose() async {
    _loaded = false;
    // 로그인돼 있던 사용자를 정리할 때만 위젯을 비운다(콜드 스타트의 init 에서
    // 부르는 dispose 는 비울 대상이 없다).
    if (_uid != null) unawaited(HomeWidgetService.clear());
    await _userSub?.cancel();
    await _mealsSub?.cancel();
    await _subscriptionSub?.cancel();
    await _dataSub?.cancel();
    _userSub = null;
    _mealsSub = null;
    _subscriptionSub = null;
    _dataSub = null;
    _uid = null;
    _userDoc = {};
    _subscriptionDoc = {};
    _myDietDoc = {};
    _myDietCategoriesDoc = {};
    _flameDexDoc = null;
    _mealsCache.clear();
    _goalKcalCache.clear();
  }

  // --- data 문서(마이 식단·도감 장부) ---

  /// `data/{id}` 문서 하나를 캐시에 넣는다. [data]가 null 이면 문서가 없다.
  static void _putDataDoc(String id, Map<String, dynamic>? data) {
    switch (id) {
      case _myDietDocId:
        _myDietDoc = data ?? {};
      case _myDietCategoriesDocId:
        _myDietCategoriesDoc = data ?? {};
      case _flameDexDocId:
        _flameDexDoc = data;
    }
  }

  /// `data/{id}` 문서에 쓴다. 로그인 전(테스트 포함)에는 캐시만 바꾼다.
  static void _writeDataDoc(
    String id,
    Map<String, dynamic> data, {
    bool merge = false,
  }) {
    final uid = _uid;
    if (uid == null) return;
    _dataRef(uid)
        .doc(id)
        .set(data, SetOptions(merge: merge))
        .catchError((Object e) {
          debugPrint('FirestoreService: data/$id 저장 실패: $e');
        });
  }

  /// 사용자 문서에 남은 옛 마이 식단·도감 장부를 `data` 문서로 옮기고 필드를
  /// 지운다. 옮기는 쓰기와 지우는 쓰기는 한 번에(배치) 한다.
  ///
  /// 옛 버전 앱은 계속 사용자 문서에 쓰므로, 그 필드가 다시 생기면 다음에 켤 때
  /// 또 합친다([mergeLegacyMyDiet], [mergeLegacyFlameDex]). 옮기기에 실패해도
  /// 앱은 그대로 쓰고(합친 내용을 캐시에 둔다) 다음에 켤 때 다시 옮긴다.
  ///
  /// 오프라인이면 커밋이 서버 응답까지 끝나지 않으므로 5초만 기다린다. 쓰기는
  /// 기기 캐시에 먼저 들어가 있다가 연결되면 나간다.
  static Future<void> _moveLegacyUserFields(
    String uid,
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final legacyDiet = _userDoc[_legacyMyDietField];
    final legacyDex = _userDoc[_legacyFlameDexField];
    if (legacyDiet == null && legacyDex == null) return;

    final batch = _db.batch();
    final dataRef = _dataRef(uid);
    if (legacyDiet is List) {
      final current = _myDietDoc['items'];
      _myDietDoc = {
        'items': mergeLegacyMyDiet(
          current is List ? current : const [],
          legacyDiet,
        ),
      };
      batch.set(dataRef.doc(_myDietDocId), _myDietDoc);
    }
    if (legacyDex is Map) {
      _flameDexDoc = mergeLegacyFlameDex(_flameDexDoc, legacyDex);
      batch.set(dataRef.doc(_flameDexDocId), _flameDexDoc!);
    }
    batch.update(ref, {
      _legacyMyDietField: FieldValue.delete(),
      _legacyFlameDexField: FieldValue.delete(),
    });
    _userDoc = {..._userDoc}
      ..remove(_legacyMyDietField)
      ..remove(_legacyFlameDexField);
    try {
      await batch.commit().timeout(const Duration(seconds: 5));
    } catch (e) {
      // 문서가 없어 update가 실패하면 서버 오류 글에 문서 경로(uid)가 들어올 수 있어
      // 글은 빼고 코드만 남긴다.
      final reason = e is FirebaseException ? e.code : e.runtimeType;
      debugPrint('FirestoreService: 옛 필드 옮기기 끝을 못 봄(다음에 다시): $reason');
    }
  }

  // --- 게스트 기록 이전 ---

  /// 사용자 문서에서 새 계정으로 옮기는 필드. 닉네임·FCM 토큰·로그인 수단처럼
  /// 계정에 묶인 값은 옮기지 않는다.
  static const List<String> _migratableUserFields = [
    'profile',
    'goals',
    'goalDateIso',
    'onboardingCompleted',
    _photoAiIntroKey,
    _homeGuideSeenKey,
    _widgetGuideSeenKey,
    'reminderPromptSeen',
    'reminderPromptLaterAt',
    'reminderPromptRetried',
    'dailyReminderEnabled',
    'habitReminders',
  ];

  static GuestDataSnapshot? _pendingImport;
  static GuestImportOutcome? _lastImportOutcome;

  /// 지금 로그인된(게스트) 사용자의 기록을 메모리 스냅샷으로 떠 둔다.
  /// 세션이 없으면 null.
  static GuestDataSnapshot? exportForMigration() {
    final uid = _uid;
    if (uid == null) return null;
    final userFields = <String, dynamic>{
      for (final key in _migratableUserFields)
        if (_userDoc[key] != null) key: _userDoc[key],
    };
    final mealDocs = <String, Map<String, dynamic>>{};
    _mealsCache.forEach((key, meals) {
      if (meals.isEmpty) return;
      final goalKcal = _goalKcalCache[key];
      mealDocs[key] = {
        'entries': meals.map((m) => m.toMap()).toList(),
        'goalKcal': ?goalKcal,
      };
    });
    final flameDex = _flameDexDoc;
    return GuestDataSnapshot(
      sourceUid: uid,
      userFields: userFields,
      mealDocs: mealDocs,
      dataDocs: {
        if (_myDietDoc.isNotEmpty) _myDietDocId: {..._myDietDoc},
        if (flameDex != null) _flameDexDocId: {...flameDex},
      },
    );
  }

  /// 다음 [init] 에서 새 계정에 적용할 스냅샷을 걸어 둔다. uid 가 바뀌는
  /// 로그인 직전에 부르고, 로그인이 실패하면 null 로 되돌린다.
  static void setPendingImport(GuestDataSnapshot? snapshot) {
    _pendingImport = snapshot;
  }

  /// 직전 계정 전환에서 게스트 기록이 어떻게 처리됐는지 한 번만 꺼내 본다.
  static GuestImportOutcome? takeImportOutcome() {
    final outcome = _lastImportOutcome;
    _lastImportOutcome = null;
    return outcome;
  }

  /// 걸어 둔 스냅샷을 방금 읽어 온 계정에 적용한다. 그 계정에 이미 기록이
  /// 있으면(온보딩 완료 또는 식단 기록 존재) 덮어쓰지 않는다.
  ///
  /// 쓰기가 실패하면 예외를 던지고 스냅샷은 그대로 둔다 — 부트스트랩이 [init]
  /// 을 재시도할 때 다시 적용된다.
  static Future<void> _applyPendingImport(
    String uid,
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final pending = _pendingImport;
    if (pending == null) return;
    if (pending.sourceUid == uid || pending.isEmpty) {
      _pendingImport = null;
      return;
    }
    if (loadOnboardingCompleted() || hasAnyRecord()) {
      _pendingImport = null;
      _lastImportOutcome = GuestImportOutcome.keptExisting;
      return;
    }

    var batch = _db.batch();
    var ops = 0;
    if (pending.userFields.isNotEmpty) {
      batch.set(ref, pending.userFields, SetOptions(merge: true));
      ops++;
    }
    // 마이 식단·도감 장부는 받는 계정에 이미 있던 것과 합친다(게스트 쪽이 앞).
    // 받는 계정은 기록이 없는 계정이라 대개 비어 있다.
    final dataDocs = <String, Map<String, dynamic>>{};
    pending.dataDocs.forEach((id, data) {
      switch (id) {
        case _myDietDocId:
          final guest = data['items'];
          final current = _myDietDoc['items'];
          dataDocs[id] = {
            'items': mergeLegacyMyDiet(
              guest is List ? guest : const [],
              current is List ? current : const [],
            ),
          };
        case _flameDexDocId:
          dataDocs[id] = mergeLegacyFlameDex(data, _flameDexDoc ?? const {});
      }
    });
    for (final entry in dataDocs.entries) {
      batch.set(_dataRef(uid).doc(entry.key), entry.value);
      ops++;
    }
    for (final entry in pending.mealDocs.entries) {
      batch.set(ref.collection('meals').doc(entry.key), {
        ...entry.value,
        kMealUpdatedAtField: FieldValue.serverTimestamp(),
      });
      ops++;
      if (ops >= 400) {
        await batch.commit();
        batch = _db.batch();
        ops = 0;
      }
    }
    if (ops > 0) await batch.commit();

    _userDoc = {..._userDoc, ...pending.userFields};
    dataDocs.forEach(_putDataDoc);
    pending.mealDocs.forEach(_putMealDoc);
    _pendingImport = null;
    _lastImportOutcome = GuestImportOutcome.imported;
    debugPrint('FirestoreService: 게스트 기록 ${pending.mealDocs.length}일치 이전 완료');
  }

  /// 다른 계정으로 넘어가기 직전, 남겨질 게스트 문서에서 이 기기의 리마인더
  /// 수신을 끊는다(안 그러면 버려진 게스트 문서로도 푸시가 온다). best-effort.
  static Future<void> detachDeviceForMigration() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _userRef(uid)
          .set({
            'dailyReminderEnabled': false,
            'fcmTokens': FieldValue.delete(),
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('FirestoreService: 게스트 기기 분리 실패(무시): $e');
    }
  }

  static void _writeUser(Map<String, dynamic> patch) {
    final uid = _uid;
    if (uid == null) return;
    _userRef(
      uid,
    ).set(patch, SetOptions(merge: true)).catchError((Object e) {
      debugPrint('FirestoreService: 사용자 문서 저장 실패: $e');
    });
  }

  static List<MealEntry> _decodeMeals(Map<String, dynamic> data) {
    final raw = data['entries'] as List? ?? const [];
    return raw.map((e) => MealEntry.fromMap(e as Map)).toList();
  }

  static double? _decodeGoalKcal(Map<String, dynamic> data) =>
      (data['goalKcal'] as num?)?.toDouble();

  static List<MealEntry> _defaultMealsForDay() => _defaultMealNames
      .map((n) => MealEntry(name: n, isFixed: true))
      .toList();

  // --- 식사 목록 (날짜별) ---

  static String dateStorageKey(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static List<MealEntry> loadMealsForDate(DateTime date) {
    final key = dateStorageKey(date);
    final cached = _mealsCache[key];
    if (cached == null || cached.isEmpty) return _defaultMealsForDay();
    return cached;
  }

  /// [goalKcal]은 저장 시점에 적용 중이던 목표 총 kcal 스냅샷.
  /// 월별 캘린더에서 그날의 달성 여부를 판단할 때, "지금" 목표가 아니라
  /// 기록 당시 목표와 비교하기 위해 함께 저장한다. 아직 목표를 정하지 않은
  /// 사용자는 null 을 넘긴다(그날은 캘린더에 달성 여부 점을 찍지 않는다).
  static void saveMealsForDate(
    DateTime date,
    List<MealEntry> meals, {
    required double? goalKcal,
  }) {
    final key = dateStorageKey(date);
    _mealsCache[key] = meals;
    if (goalKcal != null) {
      _goalKcalCache[key] = goalKcal;
    } else {
      _goalKcalCache.remove(key);
    }
    HomeWidgetService.requestUpdate();
    final uid = _uid;
    if (uid == null) return;
    _userRef(uid)
        .collection('meals')
        .doc(key)
        .set({
          'entries': meals.map((m) => m.toMap()).toList(),
          'goalKcal': ?goalKcal,
          kMealUpdatedAtField: FieldValue.serverTimestamp(),
        })
        .catchError((Object e) {
          debugPrint('FirestoreService: 식사 기록 저장 실패: $e');
        });
  }

  // --- 월별 캘린더 달성 여부 ---

  static double _intakeKcalForKey(String key) {
    final meals = _mealsCache[key];
    if (meals == null) return 0;
    return meals.fold<double>(
      0,
      (total, m) => total + m.foods.fold(0.0, (s, f) => s + f.kcal),
    );
  }

  /// 그날 음식별 kcal 합. 달성 판정([achievementForDate])과 같은 기준이다.
  static double intakeKcalForDate(DateTime date) =>
      _intakeKcalForKey(dateStorageKey(date));

  /// 그날 저장할 때 남긴 목표 kcal 스냅샷. 없으면 null.
  static double? goalKcalSnapshotForDate(DateTime date) =>
      _goalKcalCache[dateStorageKey(date)];

  static bool hasRecordForDate(DateTime date) {
    final meals = _mealsCache[dateStorageKey(date)];
    if (meals == null) return false;
    return meals.any((m) => m.foods.isNotEmpty);
  }

  /// 음식이 하나라도 기록된 날(시각을 뗀 날짜). 앞날에 적어 둔 기록도 들어 있다.
  static Set<DateTime> recordedDays() => {
    for (final e in _mealsCache.entries)
      if (e.value.any((m) => m.foods.isNotEmpty))
        ?DateTime.tryParse(e.key),
  };

  /// 음식이 하나라도 기록된 날의 수.
  static int recordedDayCount() => _mealsCache.values
      .where((meals) => meals.any((m) => m.foods.isNotEmpty))
      .length;

  /// 지금까지 음식을 한 번이라도 기록했는지.
  static bool hasAnyRecord() =>
      _mealsCache.values.any((meals) => meals.any((m) => m.foods.isNotEmpty));

  /// 그날 기록이 없거나 목표 스냅샷이 없으면 [GoalAchievement.none].
  /// 실제 섭취 kcal과 저장 당시 목표 kcal의 차이가 ±100 이내면 [good],
  /// ±300 이내면 [warn], 그 밖이면 [bad].
  static GoalAchievement achievementForDate(DateTime date) {
    if (!hasRecordForDate(date)) return GoalAchievement.none;
    final key = dateStorageKey(date);
    return goalAchievementFor(
      intakeKcal: _intakeKcalForKey(key),
      goalKcal: _goalKcalCache[key],
    );
  }

  // --- 마이 식단 (자주 먹는 음식 즐겨찾기) ---

  /// `data/myDiet` 문서의 `items` 목록. 목록 통째로 쓰므로(배열은 병합되지 않는다)
  /// 문서 하나에 목록 하나만 둔다.
  static List<MyDietItem> loadMyDiet() {
    final raw = _myDietDoc['items'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => MyDietItem.fromMap(e)).toList();
  }

  static void _writeMyDiet(List<MyDietItem> items) {
    _myDietDoc = {'items': items.map((e) => e.toMap()).toList()};
    _writeDataDoc(_myDietDocId, _myDietDoc);
  }

  /// 같은 음식([FoodItem.isSameFood])이 이미 있는가. [exceptId]는 고치는 중인
  /// 그 항목이라 빼고 본다.
  static bool isInMyDiet(FoodItem item, {String? exceptId}) => loadMyDiet().any(
        (e) => e.id != exceptId && e.food.isSameFood(item),
      );

  /// 이미 저장된 음식이면 아무 것도 하지 않는다(중복 방지). 새로 넣었으면 true.
  static bool addToMyDiet(
    FoodItem item, {
    MyDietSource source = MyDietSource.search,
  }) {
    final items = loadMyDiet();
    if (items.any((e) => e.food.isSameFood(item))) return false;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    _writeMyDiet([...items, MyDietItem(id: id, food: item, source: source)]);
    return true;
  }

  /// [item]과 같은 음식을 뺀다. [item]에 식품코드가 없으면(예전 기록) 이름과
  /// 영양이 같은 여러 회사 상품이 걸릴 수 있어 처음 것 하나만 뺀다.
  static void removeFromMyDietMatching(FoodItem item) {
    final items = loadMyDiet();
    if (item.foodCode.isEmpty) {
      final index = items.indexWhere((e) => e.food.isSameFood(item));
      if (index < 0) return;
      final removed = items.removeAt(index);
      _dropFromMyDietCategories({removed.id});
    } else {
      final removed = {
        for (final e in items)
          if (e.food.isSameFood(item)) e.id,
      };
      items.removeWhere((e) => removed.contains(e.id));
      _dropFromMyDietCategories(removed);
    }
    _writeMyDiet(items);
  }

  /// [id] 항목의 음식만 [food]로 바꾼다(자리·들어온 길은 그대로). 없으면 false.
  /// 같은 음식이 둘이 되지 않게 하는 검사는 부르는 쪽(고치기 시트)이 한다.
  static bool updateMyDietItem(String id, FoodItem food) {
    final items = loadMyDiet();
    final index = items.indexWhere((e) => e.id == id);
    if (index < 0) return false;
    final old = items[index];
    items[index] = MyDietItem(id: old.id, food: food, source: old.source);
    _writeMyDiet(items);
    return true;
  }

  static void removeFromMyDietById(String id) {
    final items = loadMyDiet()..removeWhere((e) => e.id == id);
    _dropFromMyDietCategories({id});
    _writeMyDiet(items);
  }

  // --- 마이 식단 카테고리 ---

  /// `data/myDietCategories` 문서의 `categories` 목록. 목록 순서가 화면 순서다.
  static List<MyDietCategory> loadMyDietCategories() {
    final raw = _myDietCategoriesDoc['categories'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map(MyDietCategory.fromMap).toList();
  }

  static void _writeMyDietCategories(List<MyDietCategory> categories) {
    _myDietCategoriesDoc = {
      'categories': categories.map((e) => e.toMap()).toList(),
    };
    _writeDataDoc(_myDietCategoriesDocId, _myDietCategoriesDoc);
  }

  /// 맨 뒤에 새로 만든다. 이미 [maxMyDietCategories]개면 null. 이름 검사
  /// ([myDietCategoryNameError])는 부르는 쪽(만들기 시트)이 한다.
  static MyDietCategory? addMyDietCategory({
    required String name,
    String? emoji,
    List<String> itemIds = const [],
  }) {
    final categories = loadMyDietCategories();
    if (categories.length >= maxMyDietCategories) return null;
    final category = MyDietCategory(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      emoji: emoji,
      itemIds: itemIds,
    );
    _writeMyDietCategories([...categories, category]);
    return category;
  }

  /// [id] 카테고리를 [change]한 것으로 바꾼다. 없으면(다른 기기에서 지웠으면) null.
  static MyDietCategory? _updateMyDietCategory(
    String id,
    MyDietCategory Function(MyDietCategory old) change,
  ) {
    final categories = loadMyDietCategories();
    final index = categories.indexWhere((e) => e.id == id);
    if (index < 0) return null;
    final updated = categories[index] = change(categories[index]);
    _writeMyDietCategories(categories);
    return updated;
  }

  /// 이름과 이모지를 바꾼다. 담은 음식과 자리는 그대로다. 없으면 null.
  static MyDietCategory? editMyDietCategory(
    String id, {
    required String name,
    String? emoji,
  }) => _updateMyDietCategory(
    id,
    (old) => MyDietCategory(
      id: old.id,
      name: name,
      emoji: emoji,
      itemIds: old.itemIds,
    ),
  );

  /// 카테고리만 지운다. 담은 음식은 마이 식단에 남는다.
  static void removeMyDietCategory(String id) => _writeMyDietCategories(
    loadMyDietCategories()..removeWhere((e) => e.id == id),
  );

  /// [ids] 순서로 늘어놓는다. [ids]에 없는 카테고리(그사이 다른 기기에서 만든
  /// 것)는 맨 뒤에 둔다.
  static void reorderMyDietCategories(List<String> ids) {
    final categories = loadMyDietCategories();
    _writeMyDietCategories([
      for (final id in ids) ...categories.where((e) => e.id == id),
      ...categories.where((e) => !ids.contains(e.id)),
    ]);
  }

  /// 고르는 화면에 보인 음식([shown]) 가운데 [chosen]만 담은 것으로 바꾼다.
  /// 보이지 않은 id(마이 식단에 아직 없는 것, 화면을 연 사이 다른 기기에서 담은
  /// 것)는 사용자가 뺀 것이 아니므로 그대로 둔다. 카테고리가 없으면 false.
  static bool setMyDietCategoryItems(
    String id, {
    required Set<String> shown,
    required Set<String> chosen,
  }) {
    final updated = _updateMyDietCategory(
      id,
      (old) => old.withItemIds([
        ...old.itemIds.where((e) => !shown.contains(e)),
        ...chosen,
      ]),
    );
    return updated != null;
  }

  /// 음식 하나([itemId])를 [added] 카테고리에 담고 [removed]에서 뺀다. 나머지
  /// 카테고리는 건드리지 않는다: 고르는 시트를 연 사이 다른 기기에서 만들어 담은
  /// 카테고리가 있을 수 있다.
  static void changeCategoriesOfMyDietItem(
    String itemId, {
    required Set<String> added,
    required Set<String> removed,
  }) {
    if (added.isEmpty && removed.isEmpty) return;
    _writeMyDietCategories([
      for (final e in loadMyDietCategories())
        if (added.contains(e.id) || removed.contains(e.id))
          e.withItemIds([
            ...e.itemIds.where((id) => id != itemId),
            if (added.contains(e.id)) itemId,
          ])
        else
          e,
    ]);
  }

  /// 마이 식단에 저장한, [food]와 같은 음식을 [id] 카테고리에 담는다. 저장한 적
  /// 없는 음식이거나 카테고리가 없으면 false.
  static bool addToMyDietCategory(String id, FoodItem food) {
    final item = loadMyDiet()
        .where((e) => e.food.isSameFood(food))
        .firstOrNull;
    if (item == null) return false;
    final updated = _updateMyDietCategory(
      id,
      (old) => old.itemIds.contains(item.id)
          ? old
          : old.withItemIds([...old.itemIds, item.id]),
    );
    return updated != null;
  }

  /// [food]와 같은 음식을 [id] 카테고리에서만 뺀다. 마이 식단에는 남는다.
  static void removeFromMyDietCategory(String id, FoodItem food) {
    final same = {
      for (final e in loadMyDiet())
        if (e.food.isSameFood(food)) e.id,
    };
    _updateMyDietCategory(
      id,
      (old) => old.withItemIds(
        old.itemIds.where((e) => !same.contains(e)).toList(),
      ),
    );
  }

  /// 마이 식단에서 지운 음식을 카테고리에서도 뺀다. 담은 곳이 없으면 쓰지 않는다.
  static void _dropFromMyDietCategories(Set<String> itemIds) {
    final categories = loadMyDietCategories();
    if (!categories.any((e) => e.itemIds.any(itemIds.contains))) return;
    _writeMyDietCategories([
      for (final e in categories)
        e.withItemIds(e.itemIds.where((id) => !itemIds.contains(id)).toList()),
    ]);
  }

  // --- 목표 수치 ---

  /// 매크로 목표가 프로필 기반 자동 계산인지, 사용자가 직접 수정한 값인지.
  /// 수동(`manual`)이면 대시보드가 동기화 때 자동 재계산으로 덮어쓰지 않는다.
  static GoalsSource loadGoalsSource() {
    final raw = _goals?['source'] as String?;
    if (raw == GoalsSource.manual.name) return GoalsSource.manual;
    // 필드가 없거나 알 수 없으면 auto — 온보딩 직후·동적 목표 유지가 기본.
    return GoalsSource.auto;
  }

  static Map<String, dynamic>? get _goals =>
      _userDoc['goals'] as Map<String, dynamic>?;

  static double loadCarbGoal() =>
      (_goals?['carbGoal'] as num?)?.toDouble() ?? 410.0;

  static double loadProteinGoal() =>
      (_goals?['proteinGoal'] as num?)?.toDouble() ?? 140.0;

  static double loadFatGoal() =>
      (_goals?['fatGoal'] as num?)?.toDouble() ?? 70.0;

  static void saveGoals({
    required double carb,
    required double protein,
    required double fat,
    required GoalsSource source,
  }) {
    final goals = {
      'carbGoal': carb,
      'proteinGoal': protein,
      'fatGoal': fat,
      'source': source.name,
    };
    _userDoc = {..._userDoc, 'goals': goals};
    _writeUser({'goals': goals});
    HomeWidgetService.requestUpdate();
  }

  // --- 알림 설정 ---

  /// 설정 > 알림 설정의 "식사 기록 리마인더"(매일 낮 12시 반·저녁 6시 반
  /// 고정) on/off. 로컬이 아니라 서버(Cloud Functions 예약 함수)가 이 값을 보고
  /// 그 끼니를 기록했는지 직접 확인한 뒤 FCM 푸시를 보낸다.
  static bool loadDailyReminderEnabled() =>
      _userDoc['dailyReminderEnabled'] as bool? ?? false;

  static void saveDailyReminderEnabled(bool enabled) {
    _userDoc = {..._userDoc, 'dailyReminderEnabled': enabled};
    _writeUser({'dailyReminderEnabled': enabled});
  }

  /// 식사 기록 리마인더 푸시를 받을 기기의 FCM 토큰 목록(멀티 기기 지원).
  /// 로컬 캐시([_userDoc])는 서버 전용 필드라 굳이 갱신하지 않는다.
  static void addFcmToken(String token) {
    final uid = _uid;
    if (uid == null) return;
    _userRef(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true)).catchError((Object e) {
      debugPrint('FirestoreService: FCM 토큰 저장 실패: $e');
    });
  }

  /// 서버에 반영되면 끝난다. 오프라인이면 끝나지 않으므로 기다릴 때는 시간을
  /// 정해 둔다.
  static Future<void> removeFcmToken(String token) async {
    final uid = _uid;
    if (uid == null) return;
    await _userRef(uid).set({
      'fcmTokens': FieldValue.arrayRemove([token]),
    }, SetOptions(merge: true)).catchError((Object e) {
      debugPrint('FirestoreService: FCM 토큰 삭제 실패: $e');
    });
  }

  /// 나만의 습관 알림 목록(이모지·이름·시간·요일을 직접 정하는 리마인더 여러 개).
  static List<HabitReminder> loadHabitReminders() {
    final raw = _userDoc['habitReminders'] as List?;
    if (raw == null) return const [];
    return raw.map((e) => HabitReminder.fromMap(e as Map)).toList();
  }

  static void saveHabitReminders(List<HabitReminder> reminders) {
    final list = reminders.map((r) => r.toMap()).toList();
    _userDoc = {..._userDoc, 'habitReminders': list};
    _writeUser({'habitReminders': list});
  }

  // --- 온보딩 ---

  static bool loadOnboardingCompleted() =>
      _userDoc['onboardingCompleted'] as bool? ?? false;

  /// 테스트에서 로그인 없이 사용자 문서를 채운다(목표가 있는 대시보드 등).
  /// 식사 캐시와 `data` 문서(마이 식단·도감 장부)도 비운다. 마이 식단은
  /// [myDietDoc]으로, 그 카테고리는 [myDietCategoriesDoc]으로 채울 수 있다(예전
  /// 모양 문서 읽기 등). 구독 문서
  /// (`subscriptions/{uid}`)는 [subscriptionDoc]으로 바꿔 끼운다. 서버에는
  /// 아무것도 쓰지 않는다.
  @visibleForTesting
  static void debugReset({
    Map<String, dynamic> userDoc = const {},
    Map<String, dynamic> myDietDoc = const {},
    Map<String, dynamic> myDietCategoriesDoc = const {},
    Map<String, dynamic> subscriptionDoc = const {},
  }) {
    _userDoc = {...userDoc};
    _myDietDoc = {...myDietDoc};
    _myDietCategoriesDoc = {...myDietCategoriesDoc};
    _subscriptionDoc = {...subscriptionDoc};
    _flameDexDoc = null;
    _mealsCache.clear();
    _goalKcalCache.clear();
  }

  // --- 게스트 백업 안내 배너 ---

  static int loadBackupNudgeDismissCount() =>
      (_userDoc['backupNudgeDismissCount'] as num?)?.toInt() ?? 0;

  static DateTime? loadBackupNudgeDismissedAt() {
    final iso = _userDoc['backupNudgeDismissedAtIso'] as String?;
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  /// 백업 안내 배너를 닫았다. 닫은 횟수와 시각을 남겨 한동안 다시 띄우지 않는다.
  static void dismissBackupNudge() {
    final patch = <String, dynamic>{
      'backupNudgeDismissCount': loadBackupNudgeDismissCount() + 1,
      'backupNudgeDismissedAtIso': DateTime.now().toIso8601String(),
    };
    _userDoc = {..._userDoc, ...patch};
    _writeUser(patch);
  }

  // --- 불꽃이 도감 ---

  // 도감 장부는 `data/flameDex` 문서다: 뱃지 id →
  // `{at: 모은 날, seen: 도감에서 보았는지, told: 모았다고 알렸는지}`.
  // 조건은 기록에서(산타만 앱을 연 달로) 계산하지만(`lib/flame_dex.dart`),
  // 모은 사실은 여기 남겨 기록을 지우거나 철이 지나도 사라지지 않는다.

  /// 장부가 있다는 표시로 함께 쓰는 키. 모은 것이 없어도 이 키 하나는 넣어
  /// 문서가 생기게 한다.
  static const String _flameDexVersionKey = '_v';

  static Map<String, dynamic> get _flameDexRaw => _flameDexDoc ?? const {};

  /// 도감 장부를 한 번이라도 쓴 계정인지. 아니면 지난 기록을 소급해 채운다.
  static bool hasFlameDexLedger() => _flameDexDoc != null;

  static Map<String, FlameDexRecord> loadFlameDex() {
    final out = <String, FlameDexRecord>{};
    _flameDexRaw.forEach((id, value) {
      if (value is! Map) return;
      final at = DateTime.tryParse(value['at'] as String? ?? '');
      if (at == null) return;
      out[id] = (
        earnedOn: at,
        seen: value['seen'] as bool? ?? false,
        told: value['told'] as bool? ?? false,
      );
    });
    return out;
  }

  /// 장부를 서버에서 다시 읽는다. 백그라운드에 있던 동안 다른 기기가 적은 것은
  /// 리스너로 늦게 오므로, 그 전에 새로 적으면 모은 날과 본 표시를 덮는다.
  /// 최신 장부를 얻었을 때만 true.
  static Future<bool> refreshFlameDex() async {
    final uid = _uid;
    if (uid == null || !_loaded) return false;
    try {
      final snap = await _dataRef(
        uid,
      ).doc(_flameDexDocId).get(const GetOptions(source: Source.server));
      // 기다리는 사이 계정이 바뀌었거나 다시 읽는 중이면 버린다.
      if (_uid != uid || !_loaded) return false;
      if (snap.exists) _flameDexDoc = snap.data();
      return hasFlameDexLedger();
    } catch (e) {
      debugPrint('FirestoreService: 도감 장부 다시 읽기 실패: $e');
      return false;
    }
  }

  /// [ids] 뱃지를 [on] 날짜에 모았다고 적는다. 비어 있어도 장부 표시는 남긴다.
  static void addFlameDexEarned(List<String> ids, {required DateTime on}) {
    _patchFlameDex({
      _flameDexVersionKey: 1,
      for (final id in ids)
        id: {'at': dateStorageKey(on), 'seen': false, 'told': false},
    });
  }

  /// 도감을 열었다. 새로 모은 표시를 모두 지운다. 도감에서 직접 보았으니 따로
  /// 알릴 것도 없다.
  static void markFlameDexSeen() {
    final patch = <String, dynamic>{};
    _flameDexRaw.forEach((id, value) {
      if (value is Map && (value['seen'] != true || value['told'] != true)) {
        patch[id] = {
          ...Map<String, dynamic>.from(value),
          'seen': true,
          'told': true,
        };
      }
    });
    if (patch.isNotEmpty) _patchFlameDex(patch);
  }

  /// [ids] 뱃지를 모았다고 알렸다(새 불꽃이 시트). 도감의 새 표시는 그대로 둔다.
  static void markFlameDexTold(Iterable<String> ids) {
    final raw = _flameDexRaw;
    final patch = <String, dynamic>{};
    for (final id in ids) {
      final value = raw[id];
      if (value is Map && value['told'] != true) {
        patch[id] = {...Map<String, dynamic>.from(value), 'told': true};
      }
    }
    if (patch.isNotEmpty) _patchFlameDex(patch);
  }

  /// 바뀐 뱃지만 병합 저장한다. 문서 전체를 덮지 않아야 다른 기기가 그사이 적은
  /// 뱃지가 남는다.
  static void _patchFlameDex(Map<String, dynamic> patch) {
    _flameDexDoc = {..._flameDexRaw, ...patch};
    _writeDataDoc(_flameDexDocId, patch, merge: true);
  }

  // --- 불꽃이 안내(첫 홈) ---

  static const String _homeGuideSeenKey = 'homeGuideSeen';

  /// 첫 홈의 불꽃이 안내를 본 적이 있는지. 안내가 뜨는 순간 저장한다.
  static bool loadHomeGuideSeen() =>
      _userDoc[_homeGuideSeenKey] as bool? ?? false;

  static Future<void> markHomeGuideSeen() async {
    if (loadHomeGuideSeen()) return;
    _userDoc = {..._userDoc, _homeGuideSeenKey: true};
    final uid = _uid;
    if (uid == null) return;
    try {
      await _userRef(uid).set(
        {_homeGuideSeenKey: true},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('FirestoreService: 불꽃이 안내 상태 저장 실패: $e');
    }
  }

  // --- 위젯 안내 ---

  static const String _widgetGuideSeenKey = 'widgetGuideSeen';

  /// 홈 화면 위젯 안내를 본 적이 있는지. 안내가 뜨는 순간 저장한다.
  static bool loadWidgetGuideSeen() =>
      _userDoc[_widgetGuideSeenKey] as bool? ?? false;

  static Future<void> markWidgetGuideSeen() async {
    if (loadWidgetGuideSeen()) return;
    _userDoc = {..._userDoc, _widgetGuideSeenKey: true};
    final uid = _uid;
    if (uid == null) return;
    try {
      await _userRef(uid).set(
        {_widgetGuideSeenKey: true},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('FirestoreService: 위젯 안내 상태 저장 실패: $e');
    }
  }

  // --- 사진 AI 기록 안내 배너 ---

  /// 사진 AI 안내 완료 여부를 저장하는 사용자 문서 필드.
  /// 영양성분표 인식 이력과 무관하게 모든 사용자가 사진 AI를 처음 쓰는 것으로
  /// 보도록, 이전 테스트 중 기록된 `photoAiIntroDone` 대신 새 키를 쓴다.
  static const String _photoAiIntroKey = 'photoAiIntroDoneV2';

  /// 홈의 "사진으로 기록" 배너를 닫았거나 사진으로 한 번 기록했는지.
  /// true면 배너 대신 우하단 플로팅 버튼만 보여준다.
  static bool loadPhotoAiIntroDone() =>
      _userDoc[_photoAiIntroKey] as bool? ?? false;

  static Future<void> markPhotoAiIntroDone() async {
    if (loadPhotoAiIntroDone()) return;
    _userDoc = {..._userDoc, _photoAiIntroKey: true};
    final uid = _uid;
    if (uid == null) return;
    try {
      await _userRef(uid).set(
        {_photoAiIntroKey: true},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('FirestoreService: 사진 AI 안내 상태 저장 실패: $e');
    }
  }

  // --- 식사 기록 리마인더 동의 화면 ---

  static bool loadReminderPromptSeen() =>
      _userDoc['reminderPromptSeen'] as bool? ?? false;

  /// 식사 기록 리마인더 알림 동의 화면을 봤다고 표시한다. 다시 안 뜨는 게
  /// 중요하므로(앱을 곧바로 종료해도) 서버 반영까지 기다린다.
  static Future<void> markReminderPromptSeen() async {
    _userDoc = {..._userDoc, 'reminderPromptSeen': true};
    final uid = _uid;
    if (uid == null) return;
    await _userRef(uid).set(
      {'reminderPromptSeen': true},
      SetOptions(merge: true),
    );
  }

  /// 첫 안내에서 "나중에"를 고른 때. 이때부터 7일 뒤 기록할 때 한 번 더 묻는다.
  /// 이 값이 생기기 전에 안내를 본 계정은 null 이라 다시 묻지 않는다.
  static DateTime? loadReminderPromptLaterAt() {
    final ms = _userDoc['reminderPromptLaterAt'] as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  static void saveReminderPromptLaterAt(DateTime at) {
    final ms = at.millisecondsSinceEpoch;
    _userDoc = {..._userDoc, 'reminderPromptLaterAt': ms};
    _writeUser({'reminderPromptLaterAt': ms});
  }

  /// 한 번 더 묻기를 했는지. 그 뒤로는 앱이 먼저 묻지 않는다.
  static bool loadReminderPromptRetried() =>
      _userDoc['reminderPromptRetried'] as bool? ?? false;

  /// [markReminderPromptSeen]과 같은 까닭으로 서버 반영까지 기다린다.
  static Future<void> markReminderPromptRetried() async {
    _userDoc = {..._userDoc, 'reminderPromptRetried': true};
    final uid = _uid;
    if (uid == null) return;
    await _userRef(uid).set(
      {'reminderPromptRetried': true},
      SetOptions(merge: true),
    );
  }

  /// 온보딩 완료 시 프로필·목표·목표일·완료 플래그를 **한 번의 쓰기로** 저장하고
  /// 서버 반영까지 기다린다.
  ///
  /// 개별 fire-and-forget 저장으로 나누면 (1) 앱이 곧바로 종료될 때 일부만
  /// 반영돼 "온보딩은 끝났는데 프로필이 없는" 상태가 되거나 (2) 아예 아무것도
  /// 안 써진 채 다음 실행에서 온보딩이 다시 뜬다. 실패는 삼키지 않고 던져서
  /// 호출부가 재시도 UI를 띄우게 한다.
  static Future<void> completeOnboarding({
    required OnboardingResult profile,
    required double carbGoal,
    required double proteinGoal,
    required double fatGoal,
    required DateTime goalDate,
  }) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('로그인 상태가 아니라 온보딩을 저장할 수 없습니다.');
    }

    final profileMap = <String, dynamic>{
      'gender': profile.gender.name,
      'ageYears': profile.ageYears,
      'heightCm': profile.heightCm,
      'currentWeightKg': profile.startWeightKg,
      'goalWeightKg': profile.goalWeightKg,
      'activity': profile.activity.name,
      'purpose': profile.purpose.name,
    };
    final goalsMap = <String, dynamic>{
      'carbGoal': carbGoal,
      'proteinGoal': proteinGoal,
      'fatGoal': fatGoal,
      'source': GoalsSource.auto.name,
    };
    final goalDateIso = DateTime(
      goalDate.year,
      goalDate.month,
      goalDate.day,
    ).toIso8601String();

    final patch = <String, dynamic>{
      'profile': profileMap,
      'goals': goalsMap,
      'goalDateIso': goalDateIso,
      'onboardingCompleted': true,
    };

    await _userRef(uid).set(patch, SetOptions(merge: true));
    _userDoc = {..._userDoc, ...patch};
  }

  // --- 목표 날짜 ---

  static DateTime? loadGoalDate() {
    final iso = _userDoc['goalDateIso'] as String?;
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  static void saveGoalDate(DateTime date) {
    final iso = DateTime(
      date.year,
      date.month,
      date.day,
    ).toIso8601String();
    _userDoc = {..._userDoc, 'goalDateIso': iso};
    _writeUser({'goalDateIso': iso});
  }

  // --- 닉네임 ---

  static String? loadNickname() {
    final stored = (_userDoc['nickname'] as String?)?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    final authName =
        FirebaseAuth.instance.currentUser?.displayName?.trim();
    if (authName != null && authName.isNotEmpty) return authName;
    return null;
  }

  static void saveNickname(String nickname) {
    final trimmed = nickname.trim();
    if (trimmed.isEmpty) return;
    _userDoc = {..._userDoc, 'nickname': trimmed};
    _writeUser({'nickname': trimmed});
  }

  /// Apple 로그인은 최초 인증 시에만 이름을 내려주므로, [AuthService]가 로그인
  /// 성공 직후 그 이름으로 이 함수를 호출해 닉네임을 미리 채워둔다.
  ///
  /// [init]이 로그인 상태 변화를 감지해 먼저 실행되는 타이밍(authStateChanges
  /// 리스너와의 경쟁 상태)에 영향받지 않도록, 캐시(`_userDoc`)가 아니라
  /// Firestore 문서를 직접 읽고 쓴다. 이미 닉네임이 있으면(사용자가 직접
  /// 정했거나 이미 채워진 경우) 덮어쓰지 않는다.
  static Future<void> seedNicknameIfMissing(
    String uid,
    String nickname,
  ) async {
    final trimmed = nickname.trim();
    if (trimmed.isEmpty) return;
    final ref = _userRef(uid);
    final snap = await ref.get();
    final existing = (snap.data()?['nickname'] as String?)?.trim();
    if (existing != null && existing.isNotEmpty) return;
    await ref.set({'nickname': trimmed}, SetOptions(merge: true));
  }

  /// 중복확인용 정규화: 트림 + 소문자 + 공백 제거.
  /// Cloud Function(`updateNickname`)의 정규화 로직과 반드시 동일하게 맞춘다.
  static String _normalizeNickname(String nickname) {
    return nickname.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
  }

  /// 타이핑 중 보여줄 가벼운 실시간 중복 힌트. `nicknames/{normalized}` 인덱스
  /// 문서를 직접 읽어 확인하며, 최종 저장 시의 원자적 중복확인을 대체하지 않는다.
  static Future<bool> isNicknameAvailable(String nickname) async {
    final normalized = _normalizeNickname(nickname);
    if (normalized.isEmpty) return false;
    final doc = await _db.collection('nicknames').doc(normalized).get();
    if (!doc.exists) return true;
    return doc.data()?['uid'] == _uid;
  }

  /// 닉네임을 서버(Cloud Function `updateNickname`)를 통해 원자적으로 갱신한다.
  /// 이미 다른 사용자가 쓰는 닉네임이면 [NicknameTakenException]을 던진다.
  static Future<void> updateNickname(String nickname) async {
    final trimmed = nickname.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('닉네임을 입력해주세요.');
    }
    final callable = FirebaseFunctions.instanceFor(
      region: 'asia-northeast3',
    ).httpsCallable('updateNickname');
    try {
      await callable.call({'nickname': trimmed});
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'already-exists') {
        throw const NicknameTakenException();
      }
      rethrow;
    }
    _userDoc = {..._userDoc, 'nickname': trimmed};
    // 서버가 바꾼 인증 이름(displayName)을 이 기기 사용자 정보에 받아 온다. 한
    // 번 더 왕복이라 기다리지 않는다. 화면은 위 사용자 문서 값을 읽는다.
    unawaited(
      FirebaseAuth.instance.currentUser?.reload().catchError((Object e) {
        debugPrint('닉네임 저장 뒤 사용자 정보 새로 읽기 실패: $e');
      }),
    );
  }

  // --- 사용자 프로필(온보딩 입력) ---
  // 프로필 저장은 completeOnboarding()에서 목표·완료 플래그와 함께 원자적으로 처리한다.

  static Map<String, dynamic>? get _profile =>
      _userDoc['profile'] as Map<String, dynamic>?;

  static OnboardingGender? loadGender() {
    final s = _profile?['gender'] as String?;
    if (s == null) return null;
    for (final v in OnboardingGender.values) {
      if (v.name == s) return v;
    }
    return null;
  }

  static int? loadAgeYears() => (_profile?['ageYears'] as num?)?.toInt();

  static double? loadHeightCm() =>
      (_profile?['heightCm'] as num?)?.toDouble();

  static double? loadCurrentWeightKg() =>
      (_profile?['currentWeightKg'] as num?)?.toDouble();

  static double? loadGoalWeightKg() =>
      (_profile?['goalWeightKg'] as num?)?.toDouble();

  static OnboardingActivity? loadActivity() {
    final s = _profile?['activity'] as String?;
    if (s == null) return null;
    for (final v in OnboardingActivity.values) {
      if (v.name == s) return v;
    }
    return null;
  }

  static OnboardingPurpose? loadPurpose() {
    final s = _profile?['purpose'] as String?;
    if (s == null) return null;
    for (final v in OnboardingPurpose.values) {
      if (v.name == s) return v;
    }
    return null;
  }

  // --- 구독(Pro) 상태 ---
  //
  // subscriptions/{uid} 문서는 App Store Server API/Notifications를 처리하는
  // Cloud Functions(Admin SDK)만 쓴다. 여기엔 일부러 saveXxx를 두지 않는다 —
  // 클라이언트가 자신의 구독 상태를 직접 켤 수 있는 경로를 만들지 않기 위함.

  static String? loadAppAccountToken() =>
      _userDoc['appAccountToken'] as String?;

  /// StoreKit2 구매 요청에 실어 보낼 appAccountToken을 준비한다. 이미
  /// 발급되어 있으면 그대로 반환하고(멱등), 없으면 Cloud Function
  /// (`getOrCreateAppAccountToken`, Admin SDK)을 통해 새로 발급받는다.
  /// 클라이언트가 이 값을 직접 만들어 쓰지 않는 이유는 users/{uid}의
  /// appAccountToken 필드가 rules에서 클라이언트 쓰기를 막아뒀기 때문이다.
  static Future<String> ensureAppAccountToken() async {
    final cached = loadAppAccountToken();
    if (cached != null && cached.isNotEmpty) return cached;

    final callable = FirebaseFunctions.instanceFor(
      region: 'asia-northeast3',
    ).httpsCallable('getOrCreateAppAccountToken');
    final result = await callable.call<Map<String, dynamic>>();
    final token = result.data['appAccountToken'] as String;
    _userDoc = {..._userDoc, 'appAccountToken': token};
    return token;
  }

  static bool loadIsPro() => _subscriptionDoc['isPro'] as bool? ?? false;

  /// 구독 문서의 상품 ID(`com.kyom.calCalApp.pro_6months` 등). 구독 화면이 쓰고 있는
  /// 상품 카드에 '이용 중'을 붙이는 데 쓴다. 없으면 null.
  static String? loadProProductId() => _subscriptionDoc['productId'] as String?;

  static DateTime? loadProExpiresAt() {
    final ts = _subscriptionDoc['expiresAt'];
    if (ts is Timestamp) return ts.toDate();
    return null;
  }
}
