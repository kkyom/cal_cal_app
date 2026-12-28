import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'theme/theme.dart';

/// 이모지 고르기의 묶음(Figma 60절 60-12). 한 묶음은 한 줄(6개)이다.
///
/// 글자 모양이 기본인 것(해 U+2600, 하트 U+2764)은 기기에 따라 흑백 글자로
/// 그려져 넣지 않는다. 대신 🌞·💛을 쓴다.
const List<(String, List<String>)> myDietEmojiGroups = [
  ('끼니', ['🍳', '🍱', '🍽️', '🌞', '🌙', '☕️']),
  ('밥, 면, 빵', ['🍚', '🍙', '🍜', '🍝', '🍞', '🥪']),
  ('고기, 생선, 달걀', ['🍗', '🥩', '🍖', '🐟', '🍤', '🥚']),
  ('채소, 과일', ['🥗', '🥦', '🍠', '🍎', '🍌', '🍓']),
  ('간식, 음료', ['🍩', '🍪', '🍫', '🍦', '🥛', '🥤']),
  ('운동, 목표', ['💪', '🏃', '🔥', '🎯', '⭐️', '💛']),
];

/// 카테고리 이모지 그림. 고르지 않았으면([emoji]가 null) 같은 크기의 옅은 폴더다.
///
/// 글자가 아니라 그림이라 글자 배율을 따르지 않고 읽기 도구도 건너뛴다(옆의
/// 카테고리 이름이 읽힌다).
class MyDietCategoryEmoji extends StatelessWidget {
  const MyDietCategoryEmoji(this.emoji, {super.key, required this.size});

  final String? emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    final emoji = this.emoji;
    if (emoji == null) {
      return Icon(LucideIcons.folder, size: size, color: AppColors.textMuted);
    }
    return ExcludeSemantics(
      child: Text(
        emoji,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size),
      ),
    );
  }
}
