import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 로그인 수단.
enum SocialLoginProvider { google, apple, kakao }

/// Google·Apple·카카오 로그인 버튼. 로그인 시트와 게스트 전환 시트가 같이 쓴다.
///
/// 아이콘은 버튼 왼쪽 같은 자리(폭 [AppSizes.iconMd] 칸)에, 글자는 버튼 가운데에
/// 둔다. 아이콘과 글자를 한 묶음으로 가운데 정렬하면 글자 길이마다 아이콘이
/// 다른 자리에 와서, 버튼을 쌓았을 때 아이콘 줄이 어긋난다.
///
/// 면 색은 각 서비스 가이드 색이라 처리 중·다른 버튼 처리 중에도 바꾸지 않는다
/// (`docs/DESIGN_RULES.md` 11절 "버튼 상태"의 로그인 버튼 예외).
class SocialLoginButton extends StatelessWidget {
  const SocialLoginButton({
    super.key,
    required this.provider,
    required this.onPressed,
    this.busy = false,
  });

  final SocialLoginProvider provider;

  /// null이면 누를 수 없다(다른 버튼이 처리 중). 색은 그대로다.
  final VoidCallback? onPressed;

  /// 이 버튼으로 로그인하는 중. 글자 대신 스피너를 보이고 누름을 막는다.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final look = _SocialLook.of(provider);
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: look.background,
        foregroundColor: look.foreground,
        disabledBackgroundColor: look.background,
        disabledForegroundColor: look.foreground,
        minimumSize: const Size.fromHeight(AppSizes.primaryButtonHeight),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: look.border == null
              ? BorderSide.none
              : BorderSide(color: look.border!),
        ),
        textStyle: const TextStyle(
          fontSize: AppFontSize.body,
          fontWeight: AppFontWeight.bold,
        ),
      ),
      child: busy
          ? SizedBox.square(
              dimension: AppSizes.iconSm,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: look.foreground,
              ),
            )
          : Row(
              children: [
                SizedBox.square(
                  dimension: AppSizes.iconMd,
                  child: Center(child: look.icon),
                ),
                Expanded(
                  child: Text(
                    look.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // 왼쪽 아이콘 칸과 같은 폭을 비워 글자를 버튼 한가운데에 둔다.
                const SizedBox(width: AppSizes.iconMd),
              ],
            ),
    );
  }
}

class _SocialLook {
  const _SocialLook({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    this.border,
  });

  final String label;
  final Widget icon;
  final Color background;
  final Color foreground;
  final Color? border;

  static _SocialLook of(SocialLoginProvider provider) {
    switch (provider) {
      case SocialLoginProvider.google:
        return const _SocialLook(
          label: 'Google로 로그인',
          icon: GoogleLogo(size: AppSizes.iconSm),
          background: AppColors.bgSurface,
          foreground: AppColors.textPrimary,
          border: AppColors.borderStrong,
        );
      case SocialLoginProvider.apple:
        return const _SocialLook(
          label: 'Apple로 로그인',
          icon: Icon(Icons.apple, size: AppSizes.iconMd),
          background: AppColors.appleBlack,
          foreground: AppColors.textOnDark,
        );
      case SocialLoginProvider.kakao:
        return const _SocialLook(
          label: '카카오로 로그인',
          icon: Icon(Icons.chat_bubble_rounded, size: AppSizes.iconSm),
          background: AppColors.kakaoYellow,
          foreground: AppColors.textPrimary,
        );
    }
  }
}

/// Google 4색 "G" 로고. Google 로그인 가이드의 48×48 원본 경로를 [size]에
/// 맞춰 그린다. 장식이라 읽기 도구에서 빠진다(옆 글자가 "Google"을 말한다).
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: const _GoogleLogoPainter(),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final paint = Paint()..isAntiAlias = true;

    // 빨강: 위쪽 호.
    canvas.drawPath(
      Path()
        ..moveTo(24, 9.5)
        ..relativeCubicTo(3.54, 0, 6.71, 1.22, 9.21, 3.6)
        ..relativeLineTo(6.85, -6.85)
        ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
        ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
        ..relativeLineTo(7.98, 6.19)
        ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
        ..close(),
      paint..color = AppColors.googleRed,
    );

    // 파랑: 오른쪽 호와 가로 막대.
    canvas.drawPath(
      Path()
        ..moveTo(46.98, 24.55)
        ..relativeCubicTo(0, -1.57, -0.15, -3.09, -0.38, -4.55)
        ..lineTo(24, 20)
        ..relativeLineTo(0, 9.02)
        ..relativeLineTo(12.94, 0)
        ..relativeCubicTo(-0.58, 2.96, -2.26, 5.48, -4.78, 7.18)
        ..relativeLineTo(7.73, 6)
        ..relativeCubicTo(4.51, -4.18, 7.09, -10.36, 7.09, -17.65)
        ..close(),
      paint..color = AppColors.googleBlue,
    );

    // 노랑: 왼쪽 호.
    canvas.drawPath(
      Path()
        ..moveTo(10.53, 28.59)
        ..relativeCubicTo(-0.48, -1.45, -0.76, -2.99, -0.76, -4.59)
        // 원본의 s(이어 그리는 곡선): 첫 조절점은 앞 곡선 둘째 조절점의 대칭.
        ..relativeCubicTo(0, -1.6, 0.27, -3.14, 0.76, -4.59)
        ..relativeLineTo(-7.98, -6.19)
        ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
        ..relativeCubicTo(0, 3.88, 0.92, 7.54, 2.56, 10.78)
        ..relativeLineTo(7.97, -6.19)
        ..close(),
      paint..color = AppColors.googleYellow,
    );

    // 초록: 아래쪽 호.
    canvas.drawPath(
      Path()
        ..moveTo(24, 48)
        ..relativeCubicTo(6.48, 0, 11.93, -2.13, 15.89, -5.81)
        ..relativeLineTo(-7.73, -6)
        ..relativeCubicTo(-2.15, 1.45, -4.92, 2.3, -8.16, 2.3)
        ..relativeCubicTo(-6.26, 0, -11.57, -4.22, -13.47, -9.91)
        ..relativeLineTo(-7.98, 6.19)
        ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
        ..close(),
      paint..color = AppColors.googleGreen,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoogleLogoPainter oldDelegate) => false;
}
