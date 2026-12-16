import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'app_info_screen.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'goal_edit_screen.dart';
import 'guest_upgrade.dart';
import 'keyboard_dismiss.dart';
import 'legal_document.dart';
import 'legal_document_screen.dart';
import 'models.dart';
import 'nickname_update.dart';
import 'notification_settings_screen.dart';
import 'paywall_screen.dart';
import 'pro_access.dart';
import 'responsive_content.dart';
import 'subscription_service.dart';
import 'support_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 설정 첫 화면 알림 카드의 상태 요약 한 줄. 하루 기록 리마인더가 켜졌는지와
/// 켜진 내 알림(요일이 하나라도 있는 것) 수를 가운뎃점으로 잇는다.
String notificationSummary({
  required bool dailyReminderEnabled,
  required List<HabitReminder> habitReminders,
}) {
  final habitCount =
      habitReminders.where((r) => r.enabled && r.weekdays.isNotEmpty).length;
  final parts = [
    if (dailyReminderEnabled) '저녁 8시 리마인더',
    if (habitCount > 0) '내 알림 $habitCount개',
  ];
  return parts.isEmpty ? '알림이 모두 꺼져있어요' : parts.join(' · ');
}

/// 하단 메뉴바의 설정 탭. 위에서부터 계정 카드(게스트면 로그인 권유, 로그인이면
/// 닉네임·로그인 수단), 알림 카드(상태 요약), 흰 카드 묶음 둘(목표·안내 /
/// 문의·약관·앱 정보), 맨 아래 계정 관리 글자 버튼(로그아웃·회원 탈퇴, 게스트는
/// 기록 삭제)을 둔다.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onReplayGuide});

  /// "불꽃이 안내 다시 보기"를 눌렀을 때. 셸이 홈으로 옮겨 안내를 띄운다. 비우면
  /// 그 줄을 보이지 않는다.
  final VoidCallback? onReplayGuide;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// 게스트 전환·탈퇴가 두 번 시작되지 않게 막는다. 화면에는 아무것도 띄우지
  /// 않는다(게스트 전환은 시트와 계정 창이, 탈퇴는 로딩 화면이 화면을 덮는다).
  bool _upgrading = false;
  bool _deleting = false;

  /// 탭은 계속 살아 있으므로, 다른 기기에서 바뀐 알림·닉네임을 실시간 리스너
  /// 알림을 받아 다시 그린다(마이 식단 탭과 같은 방식).
  StreamSubscription<void>? _changesSub;

  /// 닉네임 바꾸기. 새 닉네임을 바로 보이고 저장은 뒤에서 차례로 한다.
  late final NicknameUpdater _nicknameUpdater = NicknameUpdater(
    onChanged: () {
      if (mounted) setState(() {});
    },
  );

  @override
  void initState() {
    super.initState();
    _changesSub = FirestoreService.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    super.dispose();
  }

  String get _notificationSummary => notificationSummary(
        dailyReminderEnabled: FirestoreService.loadDailyReminderEnabled(),
        habitReminders: FirestoreService.loadHabitReminders(),
      );

  bool get _isGuest => AuthService.isGuest;

  /// 지금 보일 닉네임: 저장을 기다리는 새 닉네임이 있으면 그것, 없으면 저장된 값.
  String? get _currentNickname =>
      _nicknameUpdater.pending ?? FirestoreService.loadNickname();

  String get _nickname {
    final name = _currentNickname;
    if (name != null && name.isNotEmpty) return name;
    return '닉네임 없음';
  }

  String get _email {
    final user = AuthService.currentUser;
    if (user == null) return '이메일 없음';
    var email = user.email?.trim();
    if (email == null || email.isEmpty) {
      for (final p in user.providerData) {
        final providerEmail = p.email?.trim();
        if (providerEmail != null && providerEmail.isNotEmpty) {
          email = providerEmail;
          break;
        }
      }
    }
    if (email == null || email.isEmpty) return '이메일 없음';
    // Apple이 발급하는 임의 문자열 릴레이 주소(예: c6t2kwm2jc@privaterelay.appleid.com)는
    // 사용자에게 의미가 없으니 원문 대신 안내 문구로 보여준다.
    if (email.toLowerCase().endsWith('@privaterelay.appleid.com')) {
      return 'Apple 비공개 이메일 사용 중';
    }
    return email;
  }

  String? get _authProvider => FirestoreService.resolveAuthProvider();

  /// 닉네임 수정 대화창. 창은 저장을 기다리지 않고 닫히며, 새 닉네임은 계정
  /// 카드에 바로 보인다. 저장(Cloud Function `updateNickname`: 중복 확인 +
  /// Auth displayName·Firestore nickname 갱신)은 뒤에서 하고, 실패하면 원래
  /// 닉네임으로 돌아가며 토스트로 알린다. 토스트는 앱 맨 위 오버레이에 띄우므로
  /// 그새 다른 탭·화면으로 가도 보인다.
  Future<void> _editNickname() async {
    final nickname = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => NicknameEditDialog(
        initialNickname: _currentNickname ?? '',
      ),
    );
    if (nickname == null || !mounted) return;
    final toaster = AppToaster.of(context);
    unawaited(
      _nicknameUpdater.update(
        nickname,
        onFailed: (error) {
          debugPrint('닉네임 저장 실패: $error');
          toaster.show(
            nicknameSaveFailedMessage(error),
            kind: AppToastKind.error,
          );
        },
      ),
    );
  }

  /// 로그아웃 확인 다이얼로그: 확인 시 세션을 종료하고 루트 화면으로 돌아간다.
  Future<void> _confirmSignOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: '로그아웃',
      message: '로그아웃할까요?',
      confirmLabel: '로그아웃',
    );
    if (!confirmed) return;
    await AuthService.signOut();
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// 게스트 → 로그인 전환 진입점. 수단 선택부터 연결·기록 이전까지
  /// [runGuestUpgrade] 가 처리하고, 그동안 화면을 막는 것도 그쪽이 한다.
  Future<void> _startGuestUpgrade() async {
    if (_upgrading) return;
    _upgrading = true;
    final result = await runGuestUpgrade(context, source: 'settings');
    _upgrading = false;
    // 다른 계정으로 넘어간 경우 이 화면은 이미 걷혔다.
    if (!mounted || result == GuestUpgradeResult.switched) return;
    setState(() {});
  }

  /// 목표 설정: 대시보드와 동일한 GoalEditScreen을 재사용해 탄단지 목표를 수정한다.
  Future<void> _openGoalEdit() async {
    final result = await Navigator.of(context).push<GoalData>(
      MaterialPageRoute(
        builder: (_) => GoalEditScreen(
          initial: GoalData(
            carb: FirestoreService.loadCarbGoal(),
            protein: FirestoreService.loadProteinGoal(),
            fat: FirestoreService.loadFatGoal(),
          ),
        ),
      ),
    );
    if (result == null) return;
    FirestoreService.saveGoals(
      carb: result.carb,
      protein: result.protein,
      fat: result.fat,
      source: GoalsSource.manual,
    );
  }

  /// 알림 설정에서 돌아오면 알림 카드 요약을 바로 맞춘다.
  Future<void> _openNotificationSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
    );
    if (mounted) setState(() {});
  }

  void _openAppInfo() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AppInfoScreen()),
    );
  }

  void _openSupport() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SupportScreen()),
    );
  }

  /// 회원 탈퇴(게스트는 기록 삭제) 확인 창. 확정하면 로딩 화면을 덮고 계정·
  /// 데이터를 지운다. 성공하면 첫 화면까지 걷고, 실패하면 로딩 화면만 걷어
  /// 오류 토스트를 띄운다.
  Future<void> _confirmDeleteAccount() async {
    if (_deleting) return;
    final guest = _isGuest;
    final confirmed = await showConfirmDialog(
      context,
      title: guest ? '기록 삭제' : '회원 탈퇴',
      message: guest
          ? '지금까지의 식단·목표 기록이 모두 삭제되며 되돌릴 수 없어요.\n정말 삭제하시겠어요?'
          : '탈퇴하면 계정과 식단·목표 데이터가 모두 삭제되며 되돌릴 수 없어요.\n정말 탈퇴하시겠어요?',
      confirmLabel: guest ? '삭제' : '탈퇴',
      destructive: true,
    );
    if (!confirmed || !mounted || _deleting) return;

    _deleting = true;
    final navigator = Navigator.of(context, rootNavigator: true);
    final toaster = AppToaster.of(context);
    final loading = appLoadingRoute();
    unawaited(navigator.push(loading));
    try {
      await AuthService.deleteAccount();
      // 로그아웃된 AuthGate 가 첫 화면을 그리고 있다. 로딩 화면까지 걷는다.
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      debugPrint('회원 탈퇴 실패: $e');
      if (loading.isActive) navigator.removeRoute(loading);
      toaster.show(
        guest
            ? '기록을 삭제하지 못했어요. 잠시 후 다시 시도해주세요'
            : '회원 탈퇴에 실패했어요. 잠시 후 다시 시도해주세요',
        kind: AppToastKind.error,
      );
    } finally {
      _deleting = false;
    }
  }

  /// 구독 줄. 무료(게스트 포함)는 혜택 요약을 보이고 페이월을 연다. 구독 중이면
  /// 기간("6개월 구독 중")을 보이고 App Store 구독 관리를 연다. 만료일은 자동
  /// 갱신 여부를 몰라 적지 않는다.
  Widget _subscriptionRow() {
    if (!isProUser()) {
      return SettingsRow(
        icon: LucideIcons.crown,
        title: '먹든말든 구독',
        subtitle: '사진 무제한 · 리포트 · 꾸미기',
        onTap: () => openPaywall(context),
      );
    }
    final productId = FirestoreService.loadProProductId();
    final plan = productId == null
        ? null
        : SubscriptionPlan.fromProductId(productId);
    return SettingsRow(
      icon: LucideIcons.crown,
      title: '먹든말든 구독',
      subtitle: plan == null ? '구독 중' : '${plan.months}개월 구독 중',
      onTap: _openManageSubscriptions,
    );
  }

  /// App Store 구독 관리(해지·기간 바꾸기). 열지 못하면 iPhone 설정 경로를 알린다.
  Future<void> _openManageSubscriptions() async {
    final toaster = AppToaster.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(kManageSubscriptionsUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('구독 관리 열기 실패: $e');
    }
    if (!opened) {
      toaster.show('iPhone 설정 > 내 이름 > 구독에서 관리할 수 있어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final guest = _isGuest;
    final onReplayGuide = widget.onReplayGuide;
    return Scaffold(
      // 하단 메뉴바의 설정 탭으로만 열리므로 뒤로 가기 버튼과 고정 바를 두지 않는다.
      // 광고 비활성화로 배너 바 임시 제거(예전 bottomNavigationBar 의 AdBannerWidget).
      body: SafeArea(
        bottom: false,
        child: ResponsiveContent(
          // controller 를 두지 않는다: 셸이 내려 주는 PrimaryScrollController 로
          // 메뉴바 설정 칸을 다시 누르면 맨 위로 올라간다.
          child: ListView(
            padding: SettingsGroup.listPadding(context),
            children: [
              // 고정 바 없이 제목을 본문 첫 줄에 두고 함께 스크롤한다(AppPageTitle).
              const AppPageTitle('설정'),
              if (guest)
                _GuestAccountCard(onLogin: _startGuestUpgrade)
              else
                _AccountCard(
                  nickname: _nickname,
                  email: _email,
                  authProvider: _authProvider,
                  onEditNickname: _editNickname,
                ),
              const SizedBox(height: AppSpacing.sm),
              // 알림은 자주 확인하는 상태라 묶음에 넣지 않고 단독 카드로 올린다.
              SettingsGroup(
                children: [
                  SettingsRow(
                    icon: LucideIcons.bell,
                    title: '알림',
                    subtitle: _notificationSummary,
                    onTap: _openNotificationSettings,
                  ),
                ],
              ),
              // 구독 줄(Figma 33절 나·다). 구독을 열 수 없는 기기(Android)는 없다.
              if (paywallAvailable()) ...[
                const SizedBox(height: AppSpacing.sm),
                ValueListenableBuilder<bool>(
                  valueListenable: debugProOverride,
                  builder: (context, _, _) => SettingsGroup(
                    children: [_subscriptionRow()],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              SettingsGroup(
                children: [
                  SettingsRow(
                    icon: LucideIcons.target,
                    title: '목표 설정',
                    onTap: _openGoalEdit,
                  ),
                  if (onReplayGuide != null)
                    SettingsRow(
                      icon: LucideIcons.flame,
                      title: '불꽃이 안내 다시 보기',
                      showChevron: false,
                      onTap: onReplayGuide,
                    ),
                ],
              ),
              // 결제가 꺼져 있어 구독 전용 화면을 기기에서 보려면 필요하다.
              // 디버그 빌드에만 있고 앱을 끄면 꺼진다(pro_access.dart).
              if (kDebugMode) ...[
                const SizedBox(height: AppSpacing.sm),
                ValueListenableBuilder<bool>(
                  valueListenable: debugProOverride,
                  builder: (context, on, _) => SettingsGroup(
                    children: [
                      SettingsRow(
                        icon: LucideIcons.bug,
                        title: '(디버그) 구독 상태로 보기',
                        value: on ? '켬' : '끔',
                        showChevron: false,
                        onTap: () => debugProOverride.value = !on,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              SettingsGroup(
                children: [
                  SettingsRow(
                    icon: LucideIcons.messageCircle,
                    title: '문의 및 피드백',
                    onTap: _openSupport,
                  ),
                  SettingsRow(
                    icon: LucideIcons.fileText,
                    title: '이용약관',
                    onTap: () => openLegalDocument(context, LegalDocument.terms),
                  ),
                  SettingsRow(
                    icon: LucideIcons.shieldCheck,
                    title: '개인정보 처리방침',
                    onTap: () => openLegalDocument(context, LegalDocument.privacy),
                  ),
                  SettingsRow(
                    icon: LucideIcons.info,
                    title: '앱 정보',
                    onTap: _openAppInfo,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _AccountActions(
                isGuest: guest,
                onSignOut: _confirmSignOut,
                onDelete: _confirmDeleteAccount,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 맨 아래 계정 관리 글자 버튼. 자주 쓰지 않고 되돌리기 어려운 동작이라 메뉴
/// 묶음 밖에 작고 흐린 글자로 둔다. 게스트는 "기록 삭제" 하나, 로그인은
/// "로그아웃 | 회원 탈퇴".
class _AccountActions extends StatelessWidget {
  const _AccountActions({
    required this.isGuest,
    required this.onSignOut,
    required this.onDelete,
  });

  final bool isGuest;
  final VoidCallback onSignOut;
  final VoidCallback onDelete;

  static final ButtonStyle _style = TextButton.styleFrom(
    foregroundColor: AppColors.textSecondary,
    minimumSize: const Size(AppSizes.minTouch, AppSizes.minTouch),
    textStyle: AppTextStyles.small.copyWith(
      fontWeight: AppFontWeight.regular,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (isGuest) {
      return Center(
        child: TextButton(
          style: _style,
          onPressed: onDelete,
          child: const Text('기록 삭제'),
        ),
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: TextButton(
            style: _style,
            onPressed: onSignOut,
            child: const Text('로그아웃'),
          ),
        ),
        const SizedBox(
          width: 1,
          height: AppSpacing.sm,
          child: ColoredBox(color: AppColors.textMuted),
        ),
        Flexible(
          child: TextButton(
            style: _style,
            onPressed: onDelete,
            child: const Text('회원 탈퇴'),
          ),
        ),
      ],
    );
  }
}

/// 게스트 계정 카드: 지금 상태와 로그인 권유 하나. 로그인 권유 문구는 이 카드에만
/// 둔다(예전에는 프로필 부제와 별도 행에 같은 말이 두 번 나왔다).
class _GuestAccountCard extends StatelessWidget {
  const _GuestAccountCard({required this.onLogin});

  final VoidCallback onLogin;

  static const String _title = '게스트로 쓰는 중';
  static const String _message = '로그인하면 지금 기록이 그대로 유지돼요';
  static const String _action = '로그인하고 기록 백업하기';

  @override
  Widget build(BuildContext context) {
    return _CardSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            keepAll(_title),
            semanticsLabel: _title,
            // 로그인 계정 카드의 닉네임과 같은 크기(18)로 두어, 계정 카드의 제목이
            // 아래 메뉴 행 제목(16)보다 한 단계 위로 읽히게 한다.
            style: AppTextStyles.title.copyWith(color: AppColors.textStrong),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            keepAll(_message),
            semanticsLabel: _message,
            style: AppTextStyles.small.copyWith(
              color: AppColors.textSecondary,
              height: AppLineHeight.normal,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // 스타일 없는 FilledButton 은 머티리얼 기본 알약 모양이라 앱의 다른 주요
          // 버튼(모서리 AppRadius.lg)과 따로 논다. 웰컴 "로그인하기"와 같은 로그인
          // 동작이라 같은 밤색 주 버튼을 쓴다(2026-12-16 사용자 결정).
          FilledButton(
            onPressed: onLogin,
            style: AppButtonStyles.primaryCtaNight,
            child: Text(
              keepAll(_action),
              semanticsLabel: _action,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

/// 로그인 계정 카드: 닉네임과 수정 버튼, 로그인 수단 배지와 이메일.
class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.nickname,
    required this.email,
    required this.authProvider,
    required this.onEditNickname,
  });

  final String nickname;
  final String email;
  final String? authProvider;
  final VoidCallback onEditNickname;

  @override
  Widget build(BuildContext context) {
    return _CardSurface(
      // 닉네임 줄은 연필 버튼의 탭 영역(48)만큼 높아서 위 여백을 줄여, 닉네임
      // 글자가 카드 위에서 다른 카드의 안쪽 여백(16)쯤에 오게 한다.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xxs,
        AppSpacing.xxs,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  nickname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(
                    color: AppColors.textStrong,
                  ),
                ),
              ),
              IconButton(
                onPressed: onEditNickname,
                icon: const Icon(LucideIcons.pencil, size: AppSizes.iconSm),
                color: AppColors.brandPrimary,
                tooltip: '닉네임 수정',
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: Row(
              children: [
                _AuthProviderBadge(provider: authProvider),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 설정 첫 화면의 계정 카드 면. 아래 묶음(`SettingsGroup`)과 같은 흰 카드다.
class _CardSurface extends StatelessWidget {
  const _CardSurface({required this.padding, required this.child});

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: child,
    );
  }
}

enum _NicknameCheckStatus { idle, checking, available, taken }

/// 닉네임 입력 대화창. TextEditingController는 이 State에서 소유·해제하고,
/// 입력이 바뀔 때마다 디바운스 후 `nicknames/{normalized}` 인덱스를 읽어
/// 가벼운 실시간 중복 힌트를 보여준다. 최종 중복확인은 저장 시 Cloud Function이 한다.
///
/// 저장을 누르면('완료' 키 포함) 서버를 기다리지 않고 새 닉네임을 돌려주며
/// 바로 닫힌다. 저장은 부른 쪽이 뒤에서 한다(`NicknameUpdater`). 같은 닉네임이거나
/// 취소하면 null 이다.
///
/// 키보드와 창은 함께 닫힌다. 키보드가 먼저 내려가던 길은 둘이다: '완료' 키는
/// 입력칸 기본 동작이 포커스를 놓고([onEditingComplete] 를 넘겨 막는다), '저장'
/// 버튼은 앱 전체의 [KeyboardDismissWrapper] 가 손가락이 닿는 순간 포커스를
/// 놓는다([KeepKeyboardOnTap] 으로 막는다).
class NicknameEditDialog extends StatefulWidget {
  final String initialNickname;

  /// 입력 중 중복 힌트(기본: [FirestoreService.isNicknameAvailable]). 테스트에서
  /// 바꿔 넣는다.
  final Future<bool> Function(String nickname)? checkAvailable;

  const NicknameEditDialog({
    super.key,
    required this.initialNickname,
    @visibleForTesting this.checkAvailable,
  });

  @override
  State<NicknameEditDialog> createState() => _NicknameEditDialogState();
}

class _NicknameEditDialogState extends State<NicknameEditDialog> {
  static const String _takenMessage = '이미 사용 중인 닉네임이에요';
  static const String _availableMessage = '사용할 수 있는 닉네임이에요';

  late final TextEditingController _controller;
  Timer? _debounce;
  _NicknameCheckStatus _status = _NicknameCheckStatus.idle;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNickname);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _controller.text.trim().isNotEmpty &&
      _status != _NicknameCheckStatus.checking &&
      _status != _NicknameCheckStatus.taken;

  void _onChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == widget.initialNickname.trim()) {
      setState(() => _status = _NicknameCheckStatus.idle);
      return;
    }
    // 확인 중에는 아무것도 띄우지 않는다(1초 안에 끝나는 기다림). 저장만 막는다.
    setState(() => _status = _NicknameCheckStatus.checking);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      bool available;
      try {
        available = await (widget.checkAvailable ??
            FirestoreService.isNicknameAvailable)(trimmed);
      } catch (_) {
        // 힌트 조회 실패는 무시한다. 뒤에서 저장할 때 서버가 다시 확인한다.
        if (mounted && _controller.text.trim() == trimmed) {
          setState(() => _status = _NicknameCheckStatus.idle);
        }
        return;
      }
      if (!mounted || _controller.text.trim() != trimmed) return;
      setState(() {
        _status = available
            ? _NicknameCheckStatus.available
            : _NicknameCheckStatus.taken;
      });
    });
  }

  /// 서버를 기다리지 않고 닫는다. 확인 중이거나 이미 쓰는 닉네임이면 막는다.
  void _submit() {
    if (!_canSubmit) return;
    final nickname = _controller.text.trim();
    _debounce?.cancel();
    Navigator.pop(
      context,
      nickname == widget.initialNickname.trim() ? null : nickname,
    );
  }

  @override
  Widget build(BuildContext context) {
    final error =
        _status == _NicknameCheckStatus.taken ? _takenMessage : null;
    // 창 안(저장·취소 버튼 포함)을 눌러도 키보드를 내리지 않는다. 키보드는 창이
    // 닫힐 때 함께 내려간다.
    return KeepKeyboardOnTap(
      child: AppDialog(
        title: '닉네임 수정',
        content: AppTextField(
          controller: _controller,
          hint: '닉네임을 입력하세요',
          autofocus: true,
          maxLength: 20,
          textInputAction: TextInputAction.done,
          onChanged: _onChanged,
          // '완료' 키: 포커스를 놓지 않고(키보드를 남긴 채) 저장 버튼과 같이
          // 닫는다. 저장할 수 없으면 키보드가 그대로 남는다.
          onEditingComplete: _submit,
          errorText: error,
          // 결과 줄 자리를 늘 비워 둔다. 빈 글자도 한 줄 높이(글자 배율을
          // 따른다)를 차지해서, 결과가 나타나도 버튼이 밀리지 않는다.
          helperText:
              _status == _NicknameCheckStatus.available ? _availableMessage : '',
        ),
        actions: [
          AppDialogAction(
            label: '취소',
            variant: AppDialogActionVariant.neutral,
            onPressed: () => Navigator.pop(context),
          ),
          AppDialogAction(
            label: '저장',
            onPressed: _canSubmit ? _submit : null,
          ),
        ],
      ),
    );
  }
}

/// 계정 카드의 로그인 수단 배지(google / apple / kakao). 색은 로그인 버튼
/// (`SocialLoginButton`)과 같은 브랜드 토큰이다. Apple·카카오 기호는 브랜드
/// 표시라 Lucide 에 없어 로그인 버튼과 같은 Material 기호를 쓴다.
class _AuthProviderBadge extends StatelessWidget {
  final String? provider;

  const _AuthProviderBadge({required this.provider});

  @override
  Widget build(BuildContext context) {
    switch (provider) {
      case 'google':
        return const _ProviderBadge(
          backgroundColor: AppColors.bgSurface,
          borderColor: AppColors.borderStrong,
          child: GoogleLogo(size: AppSizes.providerBadgeLogo),
        );
      case 'apple':
        return const _ProviderBadge(
          backgroundColor: AppColors.appleBlack,
          child: Icon(
            Icons.apple,
            size: AppSizes.providerBadgeLogo,
            color: AppColors.textOnDark,
          ),
        );
      case 'kakao':
        return const _ProviderBadge(
          backgroundColor: AppColors.kakaoYellow,
          child: Icon(
            Icons.chat_bubble_rounded,
            size: AppSizes.providerBadgeLogo,
            color: AppColors.textPrimary,
          ),
        );
      default:
        return const _ProviderBadge(
          backgroundColor: AppColors.bgBadgeNeutral,
          child: Icon(
            LucideIcons.user,
            size: AppSizes.providerBadgeLogo,
            color: AppColors.textSecondary,
          ),
        );
    }
  }
}

class _ProviderBadge extends StatelessWidget {
  final Color backgroundColor;
  final Color? borderColor;
  final Widget child;

  const _ProviderBadge({
    required this.backgroundColor,
    required this.child,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = this.borderColor;
    return Container(
      width: AppSizes.providerBadge,
      height: AppSizes.providerBadge,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: borderColor != null ? Border.all(color: borderColor) : null,
      ),
      child: child,
    );
  }
}
