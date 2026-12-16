import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_identity.dart';
import 'app_remote_config.dart';
import 'flame_status.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 업데이트가 필요할 때 화면에 보여 줄 정보.
class ForceUpdateInfo {
  const ForceUpdateInfo({required this.storeUrl, required this.message});

  final String storeUrl;
  final String message;
}

/// Remote Config 의 최소 버전과 현재 앱 버전을 비교한다.
///
/// Remote Config 는 Firestore 와 달리 OS 인증서 저장소를 쓰는 일반 HTTPS 라서,
/// Firestore 보안 이슈가 있는 예전 빌드에서도 이 확인은 정상 동작한다.
class ForceUpdateService {
  ForceUpdateService._();

  /// 서버에서 새 값을 받아(최대 6초) 판단한다. 업데이트가 필요하면 정보를,
  /// 아니면 null 을 돌려준다.
  ///
  /// 가져오기에 실패하면 마지막으로 받아 둔 값으로 판단하고, 그것도 없으면
  /// 앱을 막지 않는다(Remote Config 장애로 모든 사용자가 갇히지 않게).
  static Future<ForceUpdateInfo?> check() => _check(fetch: true);

  /// 네트워크를 기다리지 않고, 기기에 받아 둔 값만으로 바로 판단한다. 앱을 켤
  /// 때 첫 화면을 막지 않으려고 쓴다. 새 값은 [check]가 뒤에서 받는다.
  static Future<ForceUpdateInfo?> checkCached() => _check(fetch: false);

  static Future<ForceUpdateInfo?> _check({required bool fetch}) async {
    if (kIsWeb) return null;
    final String minKey;
    final String urlKey;
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        minKey = ForceUpdateKeys.minVersionIos;
        urlKey = ForceUpdateKeys.storeUrlIos;
      case TargetPlatform.android:
        minKey = ForceUpdateKeys.minVersionAndroid;
        urlKey = ForceUpdateKeys.storeUrlAndroid;
      default:
        return null;
    }

    try {
      final rc = FirebaseRemoteConfig.instance;
      try {
        await AppRemoteConfig.ensureSetup(rc);
        if (fetch) {
          await rc.fetchAndActivate().timeout(const Duration(seconds: 6));
        } else {
          // 지난번에 받아 두고 아직 적용하지 않은 값이 있으면 적용한다(기기 안 작업).
          await rc.activate();
        }
      } catch (e) {
        AppRemoteConfig.resetSetup();
        debugPrint('강제 업데이트: Remote Config 준비 실패(저장된 값 사용): $e');
      }

      final minVersion = rc.getString(minKey).trim();
      if (minVersion.isEmpty) return null;

      final current = (await PackageInfo.fromPlatform()).version;
      if (!isVersionLower(current, minVersion)) return null;

      return ForceUpdateInfo(
        storeUrl: rc.getString(urlKey).trim(),
        message: rc.getString(ForceUpdateKeys.message).trim(),
      );
    } catch (e) {
      debugPrint('강제 업데이트: 확인 실패(통과): $e');
      return null;
    }
  }
}

/// [current] 가 [minimum] 보다 낮은 버전이면 true.
///
/// `1.2.3`, `1.2.3+7` 같은 형식을 숫자 단위로 비교한다. 읽을 수 없는 조각은
/// 0 으로 본다.
@visibleForTesting
bool isVersionLower(String current, String minimum) {
  List<int> parse(String v) => v
      .split('+')
      .first
      .split('-')
      .first
      .split('.')
      .map((p) => int.tryParse(p.trim()) ?? 0)
      .toList();

  final a = parse(current);
  final b = parse(minimum);
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}

/// 최소 버전보다 낮은 앱이면 본문 대신 업데이트 화면을 보여 준다.
///
/// 앱을 켤 때는 서버 값을 [startWait]까지만 기다린다. 보통 그 안에 와서
/// 업데이트가 필요한 빌드는 본문(AuthGate·Firestore)보다 먼저 막힌다. 넘으면
/// 기기에 받아 둔 값으로 들여보내고, 서버 값이 오는 대로 다시 판단한다.
/// 백그라운드에서 돌아올 때마다 서버 값으로 다시 확인한다.
///
/// 본문을 보여 준 뒤에 업데이트가 필요해지면, 그사이 연 화면·대화창 밑에
/// 업데이트 화면이 깔리지 않도록 첫 화면까지 닫는다.
class ForceUpdateGate extends StatefulWidget {
  const ForceUpdateGate({
    super.key,
    required this.child,
    this.checkFresh,
    this.checkCached,
  });

  final Widget child;

  /// 테스트에서 서버 확인 대신 쓸 함수. null 이면 [ForceUpdateService.check].
  final Future<ForceUpdateInfo?> Function()? checkFresh;

  /// 테스트에서 받아 둔 값 확인 대신 쓸 함수. null 이면
  /// [ForceUpdateService.checkCached].
  final Future<ForceUpdateInfo?> Function()? checkCached;

  /// 앱을 켤 때 서버 값을 기다리는 최대 시간. 원래는 최대 6초를 다 기다려 첫
  /// 화면이 늦었고, 안 기다리면 막아야 할 빌드가 Firestore 를 먼저 쓴다.
  static const Duration startWait = Duration(milliseconds: 1500);

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate>
    with WidgetsBindingObserver {
  bool _checking = true;

  /// 서버 확인이 진행 중이면 true. 시작 확인은 끝까지(늦은 서버 값까지) 잡고
  /// 있어서, 그사이 복귀 확인이 겹쳐 결과 순서가 뒤섞이지 않는다.
  bool _inFlight = false;
  ForceUpdateInfo? _update;

  Future<ForceUpdateInfo?> _fresh() =>
      (widget.checkFresh ?? ForceUpdateService.check)();

  Future<ForceUpdateInfo?> _cached() =>
      (widget.checkCached ?? ForceUpdateService.checkCached)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    _inFlight = true;
    try {
      final fresh = _fresh();
      try {
        _apply(await fresh.timeout(ForceUpdateGate.startWait));
        return;
      } on TimeoutException {
        _apply(await _cached());
      }
      // 받아 둔 값을 읽는 사이 서버 값이 이미 왔다면 이 await 은 바로 이어져,
      // 옛 값은 한 프레임도 그려지지 않고 서버 값으로 바뀐다.
      _apply(await fresh);
    } finally {
      _inFlight = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      _apply(await _fresh());
    } finally {
      _inFlight = false;
    }
  }

  void _apply(ForceUpdateInfo? update) {
    if (!mounted) return;
    final showingChild = !_checking && _update == null;
    setState(() {
      _update = update;
      _checking = false;
    });
    if (update != null && showingChild) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) return const AppLoadingScreen();
    final update = _update;
    if (update != null) return ForceUpdateScreen(info: update);
    return widget.child;
  }
}

/// 업데이트 전에는 앱을 쓸 수 없게 막는 전체 화면.
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key, required this.info});

  final ForceUpdateInfo info;

  static const String _defaultMessage =
      '더 안전하게 쓰실 수 있도록 새 버전이 나왔어요.\n업데이트 후 계속 이용해 주세요.';

  Future<void> _openStore(BuildContext context) async {
    var opened = false;
    final uri = Uri.tryParse(info.storeUrl);
    if (info.storeUrl.isNotEmpty && uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (e) {
        debugPrint('강제 업데이트: 스토어 열기 실패: $e');
      }
    }
    if (!opened && context.mounted) {
      showAppToast(context, '스토어에서 \'$appName\'을 검색해 업데이트해 주세요');
    }
  }

  @override
  Widget build(BuildContext context) {
    // 콘솔 입력칸은 한 줄이라 줄바꿈을 `\n` 글자로 적을 수 있게 한다.
    final message = info.message.isEmpty
        ? _defaultMessage
        : info.message.replaceAll(r'\n', '\n');

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _ForceUpdateArt(),
                    const SizedBox(height: 20),
                    const Text(
                      '업데이트가 필요해요',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontSize.display,
                        fontWeight: AppFontWeight.heavy,
                        color: AppColors.textInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontSize.small,
                        height: 1.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.brandPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          minimumSize: const Size.fromHeight(
                            AppSizes.primaryButtonHeight,
                          ),
                        ),
                        onPressed: () => _openStore(context),
                        child: const Text(
                          '업데이트하기',
                          style: TextStyle(
                            fontSize: AppFontSize.body,
                            fontWeight: AppFontWeight.bold,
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
      ),
    );
  }
}

/// 맨 위 그림: 가운데 폰 아이콘과 그 둘레의 불꽃이 셋(Figma 27절 '불꽃이 가'
/// 383:67, 2026-12-16 사용자 확정). 왼쪽 바깥부터 졸린(기록 전)·자라는(자라는
/// 중) 불꽃이, 오른쪽에 완성한(목표 달성) 불꽃이다. 셋이 같은 기준으로 견줘
/// 보이게 크기 고정 그림을 쓰고, 소품(방석·Zzz·깃발)은 밝은 바탕용 잉크색이다.
/// 폰 그림과 불꽃이(졸린 불꽃이는 방석)의 아래끝을 그림 상자 아래끝에 맞춰
/// 같은 바닥에 선 것처럼 둔다. 장식이라 읽기 도구에서 빠진다(제목이 전한다).
class _ForceUpdateArt extends StatelessWidget {
  const _ForceUpdateArt();

  // 폰 가운데에서 각 불꽃이 몸통 가운데까지의 가로 거리. 폰 그림 양옆과 불꽃이
  // 몸통 사이를 10 띄우고, 졸린 불꽃이는 Zzz가 자라는 불꽃이에 닿지 않게 둔다.
  static const double _sleepyX = -91;
  static const double _growingX = -47;
  static const double _reachedX = 46;

  // system_update_rounded 글리프는 24 칸에서 아래끝이 23 이다(위아래 1 여백).
  static const double _glyphBottom = 23 / 24;

  static Widget _flame(FlameState state, double height, double centerX) {
    return Positioned(
      // 불꽃이 위젯은 몸통 가운데를 폭 가운데에 둔다.
      left:
          AppSizes.forceUpdateArtWidth / 2 +
          centerX -
          height * FlameMascot.aspectRatio / 2,
      top: AppSizes.forceUpdateArtHeight - FlameMascot.floorY(state, height),
      child: FlameMascot(
        state: state,
        height: height,
        fixedBodySize: true,
        onLightSurface: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppSizes.forceUpdateArtWidth,
      height: AppSizes.forceUpdateArtHeight,
      child: Stack(
        // 졸린 불꽃이 상자의 빈 왼쪽과 깃발이 그림 자리 밖으로 조금 나간다.
        clipBehavior: Clip.none,
        children: [
          _flame(
            FlameState.beforeRecord,
            AppSizes.forceUpdateFlameSleepy,
            _sleepyX,
          ),
          _flame(
            FlameState.growing,
            AppSizes.forceUpdateFlameGrowing,
            _growingX,
          ),
          const Positioned(
            left: (AppSizes.forceUpdateArtWidth - AppSizes.forceUpdateIcon) / 2,
            top:
                AppSizes.forceUpdateArtHeight -
                AppSizes.forceUpdateIcon * _glyphBottom,
            child: Icon(
              Icons.system_update_rounded,
              size: AppSizes.forceUpdateIcon,
              color: AppColors.brandPrimary,
            ),
          ),
          _flame(
            FlameState.reached,
            AppSizes.forceUpdateFlameReached,
            _reachedX,
          ),
        ],
      ),
    );
  }
}
