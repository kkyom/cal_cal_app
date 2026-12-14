import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

// import 'ad_banner_widget.dart'; // 광고 비활성화
import 'app_info_screen.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'goal_edit_screen.dart';
import 'guest_upgrade.dart';
import 'legal_policy_screen.dart';
import 'notification_settings_screen.dart';
import 'pro_access.dart';
import 'responsive_content.dart';
import 'support_screen.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 대시보드에서 진입하는 설정 화면. 로그아웃 / 회원 탈퇴를 제공한다.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onReplayGuide});

  /// "불꽃이 안내 다시 보기"를 눌렀을 때. 셸이 홈으로 옮겨 안내를 띄운다. 비우면
  /// 그 줄을 보이지 않는다.
  final VoidCallback? onReplayGuide;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  bool get _isGuest => AuthService.isGuest;

  String get _nickname {
    final name = FirestoreService.loadNickname();
    if (name != null && name.isNotEmpty) return name;
    if (_isGuest) return '게스트';
    return '닉네임 없음';
  }

  String get _email {
    if (_isGuest) return '로그인하고 기록을 백업하세요';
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

  /// 닉네임 수정 다이얼로그: 확인 시 중복확인 후 Auth displayName + Firestore
  /// nickname을 원자적으로 갱신한다(Cloud Function `updateNickname`).
  Future<void> _editNickname() async {
    if (_busy) return;
    final current = FirestoreService.loadNickname() ?? '';
    final saved = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _NicknameEditDialog(initialNickname: current),
    );
    if (saved == null || !mounted) return;
    if (saved.isEmpty || saved == current) return;

    setState(() => _busy = true);
    try {
      await FirestoreService.updateNickname(saved);
      if (mounted) setState(() {});
    } on NicknameTakenException {
      if (!mounted) return;
      showAppToast(context, '이미 사용 중인 닉네임이에요', kind: AppToastKind.error);
    } catch (e) {
      debugPrint('닉네임 수정 실패: $e');
      if (!mounted) return;
      showAppToast(
        context,
        '닉네임 수정에 실패했어요. 잠시 후 다시 시도해 주세요',
        kind: AppToastKind.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 로그아웃 확인 다이얼로그: 확인 시 세션을 종료하고 루트 화면으로 돌아간다.
  Future<void> _confirmSignOut() async {
    if (_busy) return;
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
  /// [runGuestUpgrade] 가 처리한다.
  Future<void> _startGuestUpgrade() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await runGuestUpgrade(context, source: 'settings');
    // 다른 계정으로 넘어간 경우 이 화면은 이미 걷혔다.
    if (!mounted || result == GuestUpgradeResult.switched) return;
    setState(() => _busy = false);
  }

  void _openLegalPolicy() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LegalPolicyScreen()),
    );
  }

  /// 목표 설정: 대시보드와 동일한 GoalEditScreen을 재사용해 탄단지 목표를 수정한다.
  Future<void> _openGoalEdit() async {
    if (_busy) return;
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

  void _openNotificationSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
    );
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

  /// 회원 탈퇴 확인 다이얼로그: 확인 시 계정·데이터를 삭제한다.
  Future<void> _confirmDeleteAccount() async {
    if (_busy) return;
    final confirmed = await showConfirmDialog(
      context,
      title: _isGuest ? '기록 삭제' : '회원 탈퇴',
      message: _isGuest
          ? '지금까지의 식단·목표 기록이 모두 삭제되며 되돌릴 수 없어요.\n정말 삭제하시겠어요?'
          : '탈퇴하면 계정과 식단·목표 데이터가 모두 삭제되며 되돌릴 수 없어요.\n정말 탈퇴하시겠어요?',
      confirmLabel: _isGuest ? '삭제' : '탈퇴',
      destructive: true,
    );
    if (!confirmed) return;
    if (!mounted) return;

    setState(() => _busy = true);
    try {
      await AuthService.deleteAccount();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      debugPrint('회원 탈퇴 실패: $e');
      if (!mounted) return;
      showAppToast(
        context,
        '회원 탈퇴에 실패했어요. 잠시 후 다시 시도해 주세요',
        kind: AppToastKind.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 설정 메뉴, 탈퇴 중 로딩 오버레이
  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          // 하단 메뉴바의 설정 탭으로만 열리므로 뒤로 가기 버튼과 고정 바를 두지 않는다.
          // 광고 비활성화로 배너 바 임시 제거
          // bottomNavigationBar: SafeArea(
          //   top: false,
          //   child: Padding(
          //     padding: const EdgeInsets.symmetric(vertical: 8),
          //     child: SizedBox(
          //       height: 50,
          //       child: Center(child: AdBannerWidget(adUnitId: AdUnitIds.settings)),
          //     ),
          //   ),
          // ),
          body: SafeArea(
            bottom: false,
            child: ResponsiveContent(
              child: ListView(
                children: [
                  // 고정 바 없이 제목을 본문 첫 줄에 두고 함께 스크롤한다(AppPageTitle).
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      AppSpacing.xxs,
                      AppSpacing.screenHorizontal,
                      0,
                    ),
                    child: AppPageTitle('설정'),
                  ),
                  // 닉네임 · 연동 이메일 · 소셜 로그인 제공자 아이콘.
                  _ProfileHeader(
                    nickname: _nickname,
                    email: _email,
                    authProvider: _authProvider,
                    isGuest: _isGuest,
                    onEditNickname: (_busy || _isGuest) ? null : _editNickname,
                  ),
                  const Divider(height: 1),
                  if (_isGuest) ...[
                    ListTile(
                      leading: const Icon(Icons.cloud_upload_outlined,
                          color: AppColors.brandPrimary),
                      title: const Text(
                        '로그인하고 기록 백업하기',
                        style: TextStyle(
                          color: AppColors.textStrong,
                          fontWeight: AppFontWeight.semibold,
                        ),
                      ),
                      subtitle: const Text(
                        '로그인하면 지금 기록이 그대로 유지돼요',
                        style: TextStyle(fontSize: AppFontSize.small),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy ? null : _startGuestUpgrade,
                    ),
                    const Divider(height: 1),
                  ],
                  ListTile(
                    leading: const Icon(
                      Icons.flag_outlined,
                      color: AppColors.brandPrimary,
                    ),
                    title: const Text(
                      '목표 설정',
                      style: TextStyle(color: AppColors.textStrong),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _openGoalEdit,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.notifications_outlined,
                      color: AppColors.brandPrimary,
                    ),
                    title: const Text(
                      '알림 설정',
                      style: TextStyle(color: AppColors.textStrong),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _openNotificationSettings,
                  ),
                  const Divider(height: 1),
                  if (widget.onReplayGuide != null) ...[
                    ListTile(
                      leading: const Icon(
                        LucideIcons.flame,
                        color: AppColors.brandPrimary,
                      ),
                      title: const Text(
                        '불꽃이 안내 다시 보기',
                        style: TextStyle(color: AppColors.textStrong),
                      ),
                      onTap: _busy ? null : widget.onReplayGuide,
                    ),
                    const Divider(height: 1),
                  ],
                  ListTile(
                    leading: const Icon(
                      Icons.help_outline,
                      color: AppColors.brandPrimary,
                    ),
                    title: const Text(
                      '문의 및 피드백',
                      style: TextStyle(color: AppColors.textStrong),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _openSupport,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.info_outline,
                      color: AppColors.brandPrimary,
                    ),
                    title: const Text(
                      '앱 정보',
                      style: TextStyle(color: AppColors.textStrong),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _openAppInfo,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.gavel_outlined,
                      color: AppColors.brandPrimary,
                    ),
                    title: const Text(
                      '이용 약관 및 정책',
                      style: TextStyle(color: AppColors.textStrong),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _openLegalPolicy,
                  ),
                  const Divider(height: 1),
                  // 결제가 꺼져 있어 구독 전용 화면을 기기에서 보려면 필요하다.
                  // 디버그 빌드에만 있고 앱을 끄면 꺼진다(pro_access.dart).
                  if (kDebugMode) ...[
                    ValueListenableBuilder<bool>(
                      valueListenable: debugProOverride,
                      builder: (context, on, _) => SwitchListTile(
                        secondary: const Icon(
                          LucideIcons.bug,
                          color: AppColors.brandPrimary,
                        ),
                        title: const Text(
                          '(디버그) 구독 상태로 보기',
                          style: TextStyle(color: AppColors.textStrong),
                        ),
                        activeThumbColor: AppColors.brandPrimary,
                        value: on,
                        onChanged: (v) => debugProOverride.value = v,
                      ),
                    ),
                    const Divider(height: 1),
                  ],
                  if (!_isGuest) ...[
                    ListTile(
                      leading: const Icon(Icons.logout, color: AppColors.brandPrimary),
                      title: const Text(
                        '로그아웃',
                        style: TextStyle(color: AppColors.textStrong),
                      ),
                      onTap: _busy ? null : _confirmSignOut,
                    ),
                    const Divider(height: 1),
                  ],
                  ListTile(
                    title: Text(
                      _isGuest ? '기록 삭제' : '회원 탈퇴',
                      style: const TextStyle(
                        color: AppColors.textFaint,
                        fontSize: AppFontSize.small,
                        fontWeight: AppFontWeight.regular,
                      ),
                    ),
                    onTap: _busy ? null : _confirmDeleteAccount,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_busy)
          const ModalBarrier(dismissible: false, color: AppColors.scrimLight),
        if (_busy)
          const Center(
            child: CircularProgressIndicator(color: AppColors.brandPrimary),
          ),
      ],
    );
  }
}

enum _NicknameCheckStatus { idle, checking, available, taken }

/// 닉네임 입력 다이얼로그. TextEditingController는 이 State에서 소유·해제하고,
/// 입력이 바뀔 때마다 디바운스 후 `nicknames/{normalized}` 인덱스를 읽어
/// 가벼운 실시간 중복 힌트를 보여준다. 최종 중복확인은 저장 시 Cloud Function이 한다.
class _NicknameEditDialog extends StatefulWidget {
  final String initialNickname;

  const _NicknameEditDialog({required this.initialNickname});

  @override
  State<_NicknameEditDialog> createState() => _NicknameEditDialogState();
}

class _NicknameEditDialogState extends State<_NicknameEditDialog> {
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
    setState(() => _status = _NicknameCheckStatus.checking);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      bool available;
      try {
        available = await FirestoreService.isNicknameAvailable(trimmed);
      } catch (_) {
        // 힌트 조회 실패는 무시한다. 실제 저장 시 서버가 다시 확인한다.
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

  void _submit() {
    if (!_canSubmit) return;
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '닉네임 수정',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _controller,
            hint: '닉네임을 입력하세요',
            autofocus: true,
            maxLength: 20,
            textInputAction: TextInputAction.done,
            onChanged: _onChanged,
            onSubmitted: (_) => _submit(),
          ),
          // 중복 확인 상태 줄. 높이를 고정해 상태가 바뀌어도 버튼이 움직이지 않는다.
          SizedBox(
            height: 28,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _NicknameStatusLabel(status: _status),
            ),
          ),
        ],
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
    );
  }
}

/// 닉네임 필드 아래 표시되는 실시간 중복확인 힌트.
class _NicknameStatusLabel extends StatelessWidget {
  final _NicknameCheckStatus status;

  const _NicknameStatusLabel({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case _NicknameCheckStatus.idle:
        return const SizedBox.shrink();
      case _NicknameCheckStatus.checking:
        return const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Row(
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black38,
                ),
              ),
              SizedBox(width: 6),
              Text(
                '중복 확인 중...',
                style: TextStyle(fontSize: AppFontSize.caption, color: AppColors.textTertiary),
              ),
            ],
          ),
        );
      case _NicknameCheckStatus.available:
        return const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Icon(Icons.check_circle, size: 14, color: Colors.green),
              SizedBox(width: 6),
              Text(
                '사용할 수 있는 닉네임이에요',
                style: TextStyle(fontSize: AppFontSize.caption, color: AppColors.statusSuccess),
              ),
            ],
          ),
        );
      case _NicknameCheckStatus.taken:
        return const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Icon(Icons.cancel, size: 14, color: Colors.redAccent),
              SizedBox(width: 6),
              Text(
                '이미 사용 중인 닉네임이에요',
                style: TextStyle(fontSize: AppFontSize.caption, color: AppColors.textDanger),
              ),
            ],
          ),
        );
    }
  }
}

/// 설정 상단: 닉네임 · 연동 이메일 · 소셜 로그인 제공자 아이콘.
class _ProfileHeader extends StatelessWidget {
  final String nickname;
  final String email;
  final String? authProvider;
  final bool isGuest;
  final VoidCallback? onEditNickname;

  const _ProfileHeader({
    required this.nickname,
    required this.email,
    required this.authProvider,
    this.isGuest = false,
    this.onEditNickname,
  });

  @override
  Widget build(BuildContext context) {
    final initial = !isGuest && nickname.isNotEmpty && nickname != '닉네임 없음'
        ? nickname.substring(0, 1)
        : '?';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.brandPrimary12,
            foregroundColor: AppColors.brandPrimary,
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: AppFontSize.display,
                fontWeight: AppFontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        nickname,
                        style: const TextStyle(
                          fontSize: AppFontSize.title,
                          fontWeight: AppFontWeight.bold,
                          color: Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!isGuest)
                      IconButton(
                        onPressed: onEditNickname,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        color: AppColors.brandPrimary,
                        tooltip: '닉네임 수정',
                      ),
                  ],
                ),
                Row(
                  children: [
                    _AuthProviderIcon(provider: authProvider),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        email,
                        style: const TextStyle(
                          fontSize: AppFontSize.small,
                          color: Colors.black54,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// google / apple / kakao 브랜드 아이콘.
class _AuthProviderIcon extends StatelessWidget {
  final String? provider;

  const _AuthProviderIcon({required this.provider});

  @override
  Widget build(BuildContext context) {
    switch (provider) {
      case 'google':
        return const _ProviderBadge(
          backgroundColor: Colors.white,
          borderColor: AppColors.borderStrong,
          child: GoogleLogo(size: AppSizes.providerBadgeLogo),
        );
      case 'apple':
        return const _ProviderBadge(
          backgroundColor: Colors.black,
          child: Icon(Icons.apple, size: 14, color: Colors.white),
        );
      case 'kakao':
        return const _ProviderBadge(
          backgroundColor: AppColors.kakaoYellow,
          child: Icon(
            Icons.chat_bubble_rounded,
            size: 12,
            color: Colors.black87,
          ),
        );
      default:
        return const _ProviderBadge(
          backgroundColor: AppColors.bgBadgeNeutral,
          child: Icon(Icons.person_outline, size: 14, color: Colors.black45),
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
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1)
            : null,
      ),
      child: child,
    );
  }
}
