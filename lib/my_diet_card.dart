import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'food_item.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

String _fmt(double v) {
  if (v.isNaN || v.isInfinite) return '0';
  if ((v - v.round()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

/// 마이 식단 카드 한 장(Figma 20절 A, 45절 가-2): (브랜드 작게) /
/// 이름(직접 입력·사진 분석이면 꼬리표) / 기준량 + kcal / 탄단지(점 없이 간격으로
/// 가른다), 오른쪽 '⋯'. 브랜드가 없는 음식은 그 줄을 만들지 않는다. 카드를 누르면
/// [onTap](상세에서 양을 정해 기록), 길게 누르거나(햅틱) '⋯'를 누르면 [onMenu]에
/// 카드 자리(전역 좌표)를 넘긴다. [onMenu]가 null 이면(게스트 예시 카드) '⋯'를 두지 않는다.
///
/// [checked]를 주면 '⋯' 대신 체크 원을 두고, 카드 어디를 눌러도 [onTap](고르기·
/// 풀기)이다(카테고리에 담을 음식 고르기, Figma 60절 60-7).
class MyDietCard extends StatelessWidget {
  const MyDietCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onMenu,
    this.menuLabel = '메뉴',
    this.starred = false,
    this.checked,
  }) : assert(checked == null || (onMenu == null && !starred));

  final MyDietItem item;
  final VoidCallback? onTap;
  final ValueChanged<Rect>? onMenu;

  /// '⋯'의 읽기 이름. 메뉴에 든 동작을 적는다.
  final String menuLabel;

  /// 여럿 고르기에서 골랐는지. null 이면 고르는 카드가 아니다.
  final bool? checked;

  /// 메뉴('⋯')가 없는 카드의 오른쪽 끝에 채운 별을 둔다. 게스트 예시 카드가
  /// "마이 식단에 저장한 음식"처럼 보이게 한다.
  final bool starred;

  void _openMenu(BuildContext context, {bool haptic = false}) {
    final onMenu = this.onMenu;
    final box = context.findRenderObject();
    if (onMenu == null || box is! RenderBox || !box.hasSize) return;
    if (haptic) unawaited(HapticFeedback.mediumImpact());
    onMenu(box.localToGlobal(Offset.zero) & box.size);
  }

  /// 고르는 카드면 글자 묶음 오른쪽에 체크 원을 둔다. 원까지 카드 하나로 눌리고
  /// 읽힌다.
  static Widget _withCheck(bool? checked, Widget lines) {
    if (checked == null) return lines;
    return Row(
      children: [
        Expanded(child: lines),
        const SizedBox(width: AppSpacing.sm),
        AppCheckCircle(checked: checked),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final food = item.food;
    final hasMenu = onMenu != null;
    final hasStar = starred && !hasMenu;
    final checked = this.checked;
    return Material(
      color: AppColors.bgSurface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Row(
        children: [
          Expanded(
            // 읽기 도구에는 글자 묶음이 버튼 하나로 읽히고, '⋯'는 따로 읽힌다.
            child: MergeSemantics(
              child: Semantics(
                button: checked == null,
                checked: checked,
                onLongPressHint: checked == null ? '메뉴 열기' : null,
                child: InkWell(
                  onTap: onTap,
                  onLongPress: hasMenu
                      ? () => _openMenu(context, haptic: true)
                      : null,
                  borderRadius: hasMenu
                      ? const BorderRadius.horizontal(
                          left: Radius.circular(AppRadius.lg),
                        )
                      : BorderRadius.circular(AppRadius.lg),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      hasMenu
                          ? AppSpacing.xxs
                          : hasStar
                          ? AppSpacing.xs
                          : AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    child: _withCheck(
                      checked,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 이름이 같은 다른 회사 상품을 가른다.
                          if (food.brand.isNotEmpty) FoodBrandLine(food.brand),
                          // 이름이 길면 꼬리표는 다음 줄로 내려간다.
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xxs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                food.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.body.copyWith(
                                  color: AppColors.textStrong,
                                  fontWeight: AppFontWeight.bold,
                                ),
                              ),
                              if (item.isManual)
                                const GreyTag('직접 입력')
                              else if (food.isFromPhoto)
                                const GreyTag('사진 분석'),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          FoodServingKcalLine(
                            serving: food.servingLabel,
                            kcal: _fmt(food.kcal),
                            style: AppTextStyles.small,
                          ),
                          FoodMacroLine(
                            carb: _fmt(food.carb),
                            protein: _fmt(food.protein),
                            fat: _fmt(food.fat),
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasMenu)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xxs),
              child: IconButton(
                onPressed: () => _openMenu(context),
                icon: const Icon(LucideIcons.ellipsis),
                iconSize: AppSizes.iconMd,
                color: AppColors.textSecondary,
                tooltip: menuLabel,
              ),
            ),
          if (hasStar)
            const Padding(
              padding: EdgeInsets.only(right: AppSpacing.md),
              // 채운 별이 있어야 해서 Lucide(선만 있음) 대신 Material 별을 쓴다
              // (검색 화면의 '저장됨' 별과 같다).
              child: Icon(
                Icons.star_rounded,
                size: AppSizes.iconMd,
                color: AppColors.accentStar,
              ),
            ),
        ],
      ),
    );
  }
}

/// 회색 꼬리표. 직접 입력한 음식의 이름 옆 '직접 입력'(Figma 20절 A), 사진으로
/// 분석한 음식의 '사진 분석'(2026-12-29 사용자 결정), 게스트
/// 예시 카드 위 '예시'(28절 J-1)가 같은 모양을 쓴다.
class GreyTag extends StatelessWidget {
  const GreyTag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs / 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.tagNeutral,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: AppTextStyles.caption.copyWith(
          color: AppColors.textSecondary,
          fontWeight: AppFontWeight.bold,
        ),
      ),
    );
  }
}
