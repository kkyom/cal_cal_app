import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// [MenuPill] 의 색 묶음. [danger] 는 되돌리기 어려운 동작(삭제)이다.
enum MenuPillTone { normal, danger }

/// 덮개 위에 뜨는 메뉴의 선택지 한 줄: 흰 알약 안에 원 아이콘 + 이름.
///
/// 기록 버튼 메뉴(`RecordMenu`)와 홈 식사 메뉴(`showMealMenu`)가 쓴다.
/// [floating] 이면 옅은 그림자(`AppShadows.floatingBar`)를 더한다. 그림자는
/// 기록 메뉴에만 허용된 예외라(디자인 규칙 0절 5) 다른 메뉴는 1px 선만 둔다.
class MenuPill extends StatelessWidget {
  const MenuPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone = MenuPillTone.normal,
    this.floating = false,
    this.iconColor = AppColors.brandPrimary,
    this.iconFace = AppColors.brandPrimaryTint,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final MenuPillTone tone;
  final bool floating;

  /// 원 아이콘의 아이콘색과 면색. [MenuPillTone.danger] 이면 쓰지 않는다.
  final Color iconColor;
  final Color iconFace;

  @override
  Widget build(BuildContext context) {
    final danger = tone == MenuPillTone.danger;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: AppColors.divider),
            boxShadow: floating ? AppShadows.floatingBar : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSizes.recordMenuItemMinHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xs,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: AppSizes.recordMenuIcon,
                        height: AppSizes.recordMenuIcon,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: danger ? AppColors.bgNeutralButton : iconFace,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: AppSizes.iconMd,
                          color: danger ? AppColors.textDanger : iconColor,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyStrong.copyWith(
                            color: danger
                                ? AppColors.textDanger
                                : AppColors.textStrong,
                            fontWeight: AppFontWeight.heavy,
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
      ),
    );
  }
}
