part of 'flame_mascot.dart';

/// 그림표의 한 묶음: [count]일을 [body] 색 불꽃이로, 눈은 [eye] 색으로.
class FlameTallyGroup {
  const FlameTallyGroup({
    required this.count,
    required this.body,
    required this.eye,
  });

  final int count;
  final Color body;
  final Color eye;
}

/// 날마다 불꽃이 하나를 늘어놓은 그림표(불꽃이 리포트 기록한 날 카드, Figma 34절
/// 라 463:1910). [groups] 순서대로 그리고, 한 줄에 들지 않으면 다음 줄로 넘긴다.
///
/// 불꽃이는 [FlameMascot]의 몸통 path(자라는 중 몸통과 같은 모양)를 폭
/// [AppSizes.reportTallyWidth]로 줄여 그리고, 얼굴은 눈 두 점만 둔다. 글자 배율로
/// 키우지 않는다. 장식이라 읽기 도구에서 빠지니, 놓는 쪽이 묶음별 일수를 읽힌다.
class FlameTally extends StatelessWidget {
  const FlameTally({super.key, required this.groups});

  final List<FlameTallyGroup> groups;

  /// 불꽃이 하나의 크기(몸통 path 비율, 폭 23이면 높이 약 27.1).
  static Size get itemSize => const Size(
    AppSizes.reportTallyWidth,
    AppSizes.reportTallyWidth * _bodyHeight / _bodyWidth,
  );

  /// 폭 [width]에 한 줄로 드는 불꽃이 수(적어도 1).
  static int perRow(double width) => math.max(
    1,
    ((width + AppSizes.reportTallyGapX) /
            (AppSizes.reportTallyWidth + AppSizes.reportTallyGapX))
        .floor(),
  );

  @override
  Widget build(BuildContext context) {
    final total = groups.fold(0, (sum, g) => sum + g.count);
    if (total == 0) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = perRow(constraints.maxWidth);
          final rows = (total / columns).ceil();
          final item = itemSize;
          return CustomPaint(
            size: Size(
              constraints.maxWidth,
              rows * item.height + (rows - 1) * AppSizes.reportTallyGapY,
            ),
            painter: FlameTallyPainter(groups: groups, columns: columns),
          );
        },
      ),
    );
  }
}

// 눈 두 점: 폭·높이에 대한 비율(Figma 463:1911, 왼쪽 위 기준).
const double _tallyEyeDiameter = 0.121;
const double _tallyEyeLeftX = 0.296;
const double _tallyEyeRightX = 0.58;
const double _tallyEyeTopY = 0.627;

/// [FlameTally]의 그림. [columns]개씩 줄을 채운다.
class FlameTallyPainter extends CustomPainter {
  const FlameTallyPainter({required this.groups, required this.columns});

  final List<FlameTallyGroup> groups;
  final int columns;

  @override
  void paint(Canvas canvas, Size size) {
    final item = FlameTally.itemSize;
    final w = item.width, h = item.height;
    final scale = w / _bodyWidth;
    final d = w * _tallyEyeDiameter;
    final body = Paint();
    final eye = Paint();
    var i = 0;
    for (final g in groups) {
      body.color = g.body;
      eye.color = g.eye;
      for (var k = 0; k < g.count; k++, i++) {
        final origin = Offset(
          (i % columns) * (w + AppSizes.reportTallyGapX),
          (i ~/ columns) * (h + AppSizes.reportTallyGapY),
        );
        canvas.drawPath(_scaledBody(scale, origin + Offset(w / 2, h)), body);
        for (final x in const [_tallyEyeLeftX, _tallyEyeRightX]) {
          canvas.drawCircle(
            origin + Offset(w * x + d / 2, h * _tallyEyeTopY + d / 2),
            d / 2,
            eye,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(FlameTallyPainter old) {
    if (old.columns != columns || old.groups.length != groups.length) {
      return true;
    }
    for (var i = 0; i < groups.length; i++) {
      final a = old.groups[i], b = groups[i];
      if (a.count != b.count || a.body != b.body || a.eye != b.eye) return true;
    }
    return false;
  }
}
