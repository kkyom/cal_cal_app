import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/theme.dart';

/// 여럿 고르기 줄·카드 오른쪽 끝의 체크 원(Figma 60절 60-7·60-9). 고르면 남색 면 +
/// 흰 체크, 아니면 테두리만. 그림만 그린다: 누름과 읽기(`checked`)는 줄 전체가 맡는다.
class AppCheckCircle extends StatelessWidget {
  const AppCheckCircle({super.key, required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.checkCircle,
      height: AppSizes.checkCircle,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? AppColors.brandPrimary : null,
        border: checked
            ? null
            : Border.all(
                color: AppColors.borderDefault,
                width: AppSizes.checkCircleBorder,
              ),
      ),
      child: checked
          ? const Icon(
              LucideIcons.check,
              size: AppSizes.iconXs,
              color: AppColors.textOnDark,
            )
          : null,
    );
  }
}
