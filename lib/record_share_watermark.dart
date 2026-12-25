import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'app_identity.dart';
import 'theme/theme.dart';

/// 무료 사용자가 꾸며본 공유 이미지에 까는 사선 워터마크(Figma 50절 나, 640:4292).
///
/// [child] 아래에 앱 이름을 기울여 여러 줄 깐다. 바탕과 흰 달력 카드가 색이 달라
/// 둘을 따로 감싸고, 안쪽 것은 가장 바깥 것의 좌표로 그려 사선이 끊기지 않게
/// 잇는다(카드 자리와 크기는 달의 주 수와 계절 그림에 따라 바뀐다).
class RecordShareWatermark extends SingleChildRenderObjectWidget {
  const RecordShareWatermark({
    super.key,
    required this.color,
    this.radius = 0,
    super.child,
  });

  final Color color;

  /// 감싼 면의 모서리. 글자가 둥근 모서리 밖으로 나가지 않게 자른다.
  final double radius;

  TextStyle _style(BuildContext context) =>
      DefaultTextStyle.of(context).style.merge(
        AppTextStyles.headline.copyWith(
          color: color,
          fontWeight: AppFontWeight.bold,
        ),
      );

  @override
  RenderRecordShareWatermark createRenderObject(BuildContext context) =>
      RenderRecordShareWatermark(style: _style(context), radius: radius);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderRecordShareWatermark renderObject,
  ) {
    renderObject
      ..style = _style(context)
      ..radius = radius;
  }
}

class RenderRecordShareWatermark extends RenderProxyBox {
  RenderRecordShareWatermark({required TextStyle style, required double radius})
    : _style = style,
      _radius = radius;

  /// 글자가 오른쪽 위로 올라가는 각도(30도).
  static const double _angle = -math.pi / 6;

  TextStyle _style;
  set style(TextStyle value) {
    if (value == _style) return;
    _style = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  /// 무늬의 기준: 나를 감싼 워터마크 가운데 가장 바깥 것. 없으면 나.
  RenderRecordShareWatermark get _root {
    var root = this;
    for (RenderObject? node = parent; node != null; node = node.parent) {
      if (node is RenderRecordShareWatermark) root = node;
    }
    return root;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final root = _root;
    final fromRoot = Matrix4.tryInvert(getTransformTo(root));
    if (fromRoot != null) {
      final canvas = context.canvas;
      canvas
        ..save()
        ..translate(offset.dx, offset.dy)
        ..clipRRect(
          RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(_radius)),
        )
        ..transform(fromRoot.storage);
      _paintLines(canvas, root.size);
      canvas.restore();
    }
    super.paint(context, offset);
  }

  /// [size] 가운데를 지나는 줄에서 위아래로 줄을 깐다. 한 줄씩 반 칸 엇갈려 이미지
  /// 일부만 잘라내도 이름이 남는다.
  void _paintLines(Canvas canvas, Size size) {
    final text = TextPainter(
      text: TextSpan(text: '$appName: $appTagline', style: _style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final pitch = text.width + AppSizes.shareWatermarkTextGap;
    final reach = size.bottomRight(Offset.zero).distance / 2;
    final rows = (reach / AppSizes.shareWatermarkLineGap).ceil();
    final columns = (reach / pitch).ceil() + 1;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(_angle);
    for (var row = -rows; row <= rows; row++) {
      final shift = row.isOdd ? pitch / 2 : 0.0;
      for (var column = -columns; column <= columns; column++) {
        text.paint(
          canvas,
          Offset(
            column * pitch + shift - text.width / 2,
            row * AppSizes.shareWatermarkLineGap - text.height / 2,
          ),
        );
      }
    }
    text.dispose();
  }
}
