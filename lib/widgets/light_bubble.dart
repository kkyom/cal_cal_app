import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'keep_all.dart';

/// 흰 면 위 불꽃이 말풍선. 꼬리가 왼쪽(불꽃이)을 가리킨다.
///
/// 대시보드의 `FlameBubble`은 남색 카드 전용 색(`navyRaised`)이라 흰 면에는 이것을
/// 쓴다(바탕 `bgBubbleLight`). 알림 안내 창 머리와 기록 탭 달 요약 카드가 쓴다.
/// 말풍선을 불꽃이 오른쪽에 아래 맞춤으로 두면 꼬리가 얼굴을 가리킨다(불꽃이
/// 그림은 커질 자리를 위에 비워 둬 얼굴이 상자 아래쪽에 있다).
///
/// [reserve]의 문구가 있으면 그중 가장 큰 것만큼 자리를 잡는다(보이지 않게 그려
/// 둔다). 문구가 바뀌어도 말풍선 크기가 그대로여야 하는 곳에 쓴다.
class LightBubble extends StatelessWidget {
  const LightBubble(
    this.text, {
    super.key,
    this.reserve = const [],
    this.large = false,
  });

  final String text;
  final List<String> reserve;

  /// 글자를 한 단계 키운다(`body`). 불꽃이 리포트 한마디 카드처럼 불꽃이를 크게
  /// 그리는 곳에 쓴다.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: large ? AppFontSize.body : AppFontSize.small,
      fontWeight: AppFontWeight.semibold,
      color: AppColors.textPrimary,
    );
    final label = Text(keepAll(text), semanticsLabel: text, style: style);
    return CustomPaint(
      painter: const _LightBubblePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.bubbleTailHeight + AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
          AppSpacing.xs,
        ),
        child: reserve.isEmpty
            ? label
            : Stack(
                children: [
                  for (final r in reserve)
                    Visibility(
                      visible: false,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: Text(keepAll(r), style: style),
                    ),
                  label,
                ],
              ),
      ),
    );
  }
}

class _LightBubblePainter extends CustomPainter {
  const _LightBubblePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const r = AppRadius.lg;
    const tw = AppSizes.bubbleTailWidth;
    const th = AppSizes.bubbleTailHeight;
    final cy = size.height / 2;
    final body = Path()
      ..addRRect(
        RRect.fromLTRBR(
          th,
          0,
          size.width,
          size.height,
          const Radius.circular(r),
        ),
      );
    // 꼬리는 몸통에 1px 겹쳐 그려 합친다.
    final tail = Path()
      ..moveTo(th + 1, cy - tw / 2)
      ..lineTo(0, cy)
      ..lineTo(th + 1, cy + tw / 2)
      ..close();
    canvas.drawPath(
      Path.combine(PathOperation.union, body, tail),
      Paint()..color = AppColors.bgBubbleLight,
    );
  }

  @override
  bool shouldRepaint(_LightBubblePainter oldDelegate) => false;
}
