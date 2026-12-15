import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 앱 공용 스위치. 켜짐은 [AppColors.brandPrimary] 트랙, 꺼짐은
/// [AppColors.switchTrackOff] 트랙이고 손잡이는 둘 다 흰색·같은 크기다. 테두리는
/// 없다. 탭 영역은 48(머티리얼 기본 `padded`).
///
/// [onChanged]가 null 이면 누를 수 없지만 모양은 그대로다. 이 앱에서 스위치를
/// 못 누르는 때는 방금 바꾼 값을 저장하는 중뿐이라, 옅게 바꾸면 "안 눌렸나"
/// 하고 다시 누르게 된다(`docs/DESIGN_RULES.md` 11절 "버튼 상태"의 처리 중).
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// 상태와 상관없이 같은 크기의 손잡이를 그리게 하는 빈 아이콘. M3 스위치는
  /// 아이콘이 없으면 꺼진 손잡이를 작게 그린다.
  static const WidgetStateProperty<Icon> _sameSizeThumb =
      WidgetStatePropertyAll(Icon(null));

  static const WidgetStateProperty<Color> _thumbColor = WidgetStatePropertyAll(
    AppColors.bgSurface,
  );

  /// 꺼짐(disabled)을 보지 않고 켜짐·꺼짐(selected)만 본다.
  static final WidgetStateProperty<Color> _trackColor =
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AppColors.brandPrimary
            : AppColors.switchTrackOff,
      );

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      thumbIcon: _sameSizeThumb,
      thumbColor: _thumbColor,
      trackColor: _trackColor,
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }
}
