import 'package:flutter/material.dart';

import '../number_text.dart';
import '../theme/theme.dart';

/// 음식 카드의 브랜드 줄: 이름 바로 위에 작은 회색 글자 한 줄로 두고, 길면
/// 말줄임한다. 검색 결과와 마이 식단 카드가 같이 쓴다(Figma 45절 가).
///
/// 브랜드가 없는 음식(원재료, 일반 음식, 직접 입력)에는 호출부가 두지 않는다.
class FoodBrandLine extends StatelessWidget {
  const FoodBrandLine(this.brand, {super.key});

  final String brand;

  @override
  Widget build(BuildContext context) {
    return Text(
      brand,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.caption.copyWith(
        color: AppColors.textSecondary,
        fontWeight: AppFontWeight.bold,
      ),
    );
  }
}

/// 검색 결과 카드의 음식 이름 오른쪽 '많이 기록한 음식' 꼬리표: 옅은 브랜드
/// 면에 브랜드 색 글자. 모양은 다른 꼬리표('자동 계산', '직접 입력')와 같다.
///
/// 글자는 서버가 보낸 그대로 쓴다. 나중에 '1만회 이상 기록'처럼 바뀌어도 앱을
/// 고치지 않는다. 뱃지가 없는 음식에는 호출부가 두지 않는다.
class FoodRecordBadge extends StatelessWidget {
  const FoodRecordBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs / 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.brandPrimaryTint,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption.copyWith(
          color: AppColors.brandPrimary,
          fontWeight: AppFontWeight.bold,
        ),
      ),
    );
  }
}

/// 음식 카드의 기준량·kcal 줄: 기준량(회색) 옆 `sm`(12) 간격에 'N kcal'(진한
/// 색). 둘 다 `bold`라 색으로 가른다. 가운데점(·)으로 값을 가르지 않는다
/// (2026-12-18 사용자 결정).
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
    final style = this.style.copyWith(fontWeight: AppFontWeight.bold);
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
          style: style.copyWith(color: AppColors.textPrimary),
        ),
      ],
    );
  }
}

/// 음식 카드의 탄단지 줄: '탄 5g   단 19g   지 4g'. 라벨은 회색, 값은 진한
/// 색이고 묶음 사이는 `sm`(12) 간격이다. 가운데점(·)을 쓰지 않는다.
///
/// 한 줄에 안 들어가면 '탄 70.6g' 같은 묶음이 통째로 다음 줄로 내려간다(묶음
/// 안에서 끊기지 않는다). 글자 크기는 [style]이 정하고 색·굵기는 여기서 덧입힌다.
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
    // 조각에는 색만 준다. 굵기까지 주면 기기의 '굵은 텍스트'가 닿지 않는다.
    const label = TextStyle(color: AppColors.textSecondary);
    const value = TextStyle(color: AppColors.textPrimary);
    Widget group(String name, String grams) => Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$name ', style: label),
          TextSpan(text: '${grams}g', style: value),
        ],
      ),
      style: style.copyWith(fontWeight: AppFontWeight.bold),
      maxLines: 1,
      softWrap: false,
    );
    return Wrap(
      spacing: AppSpacing.sm,
      children: [group('탄', carb), group('단', protein), group('지', fat)],
    );
  }
}
