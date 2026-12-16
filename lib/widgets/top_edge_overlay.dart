import 'package:flutter/widgets.dart';

/// [child]의 윗선에 [overlay]의 바닥을 맞춰 겹쳐 그린다. 결과 면 뒤에서
/// 빼꼼 내민 불꽃이([FlamePeek]) 자리다. 기본은 윗선 가운데이고, [alignment]·
/// [padding]으로 오른쪽 끝 등 다른 자리에 건다(온보딩 목표 점검의 탄수화물 카드).
///
/// 크기·누르기·읽기 도구는 [child] 그대로다. [overlay]는 [child] 위쪽 바깥에
/// 그려지므로 부모가 그 높이만큼 빈 곳을 둔다. [overlay]를 [child]보다 나중에
/// 그려서, 바닥 아래로 넘친 부분(불꽃이의 손)이 [child] 면 위에 보인다. 장식이라
/// 누르기를 막지 않는다.
class TopEdgeOverlay extends StatelessWidget {
  const TopEdgeOverlay({
    super.key,
    required this.overlay,
    required this.child,
    this.alignment = Alignment.topCenter,
    this.padding = EdgeInsets.zero,
  });

  final Widget overlay;
  final Widget child;

  /// 윗선 위에서 [overlay]를 둘 가로 자리. 세로는 늘 윗선에 바닥을 맞춘다.
  final AlignmentGeometry alignment;

  /// [child] 왼쪽·오른쪽 끝에서 [overlay]를 띄울 가로 여백. 세로 값은 쓰지 않는다.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final inset = padding.resolve(Directionality.maybeOf(context));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: inset.left,
          right: inset.right,
          top: 0,
          child: IgnorePointer(
            child: FractionalTranslation(
              translation: const Offset(0, -1),
              child: Align(
                alignment: alignment,
                heightFactor: 1,
                child: overlay,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
