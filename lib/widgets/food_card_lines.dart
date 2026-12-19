import 'package:flutter/material.dart';

import '../number_text.dart';
import '../theme/theme.dart';

/// 음식 카드의 기준량·kcal 줄: 기준량(회색) 옆 `sm`(12) 간격에 'N kcal'(진한
/// 색, `semibold`). 가운데점(·)으로 값을 가르지 않는다(2026-12-18 사용자 결정).
///
/// [serving]이 비면 kcal 만 둔다. 한 줄에 안 들어가면 kcal 이 통째로 다음 줄로
/// 내려간다. 글자 크기는 [style]이 정하고 색·굵기는 여기서 덧입힌다.
class FoodServingKcalLine extends StatelessWidget {
  const FoodServingKcalLine({
    super.key,
    required this.serving,
    required this.kcal,
    required this.style,
  });

  /// '1개(100g)'처럼 다 만든 기준량 글자.
  final String serving;

  /// 단위 없이 다 만든 숫자('135'). 천 단위 쉼표를 넣고('1,240') 뒤에 ' kcal'을
  /// 붙인다.
  final String kcal;

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        if (serving.isNotEmpty)
          Text(
            serving,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(color: AppColors.textSecondary),
          ),
        Text(
          '${groupThousands(kcal)} kcal',
          maxLines: 1,
          style: style.copyWith(
            color: AppColors.textPrimary,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
      ],
    );
  }
}

/// 음식 카드의 탄단지 줄: '탄 5g   단 19g   지 4g'. 라벨은 회색, 값은 진한
/// 색이고 묶음 사이는 `sm`(12) 간격이다. 가운데점(·)을 쓰지 않는다.
///
/// 한 줄에 안 들어가면 '탄 70.6g' 같은 묶음이 통째로 다음 줄로 내려간다(묶음
/// 안에서 끊기지 않는다).
class FoodMacroLine extends StatelessWidget {
  const FoodMacroLine({
    super.key,
    required this.carb,
    required this.protein,
    required this.fat,
    required this.style,
  });

  /// 단위 없이 다 만든 g 숫자('70.6'). 뒤에 'g'를 붙인다.
  final String carb;
  final String protein;
  final String fat;

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final label = style.copyWith(color: AppColors.textSecondary);
    final value = style.copyWith(color: AppColors.textPrimary);
    Widget group(String name, String grams) => Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$name ', style: label),
          TextSpan(text: '${grams}g', style: value),
        ],
      ),
      maxLines: 1,
      softWrap: false,
    );
    return Wrap(
      spacing: AppSpacing.sm,
      children: [group('탄', carb), group('단', protein), group('지', fat)],
    );
  }
}
