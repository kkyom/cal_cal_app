import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../flame_status.dart';
import '../theme/theme.dart';

/// 불꽃이 마스코트. Figma `불꽃이`(53:1592)의 136×120 상자 좌표를 그대로 옮겨
/// 받은 높이에 맞춰 같은 비율로 그린다(평면, 그라데이션·그림자 없음).
///
/// 몸통 가운데(x 60)가 상자 가운데에 오고, 달성 깃발은 상자 오른쪽으로 약간
/// 나갈 수 있다. 장식이라 접근성 트리에서는 뺀다(상태는 말풍선 글이 전한다).
class FlameMascot extends StatelessWidget {
  const FlameMascot({
    super.key,
    required this.state,
    required this.height,
    this.overPose,
    this.onLightSurface = false,
  });

  final FlameState state;
  final double height;

  /// 밝은 바탕(런치 화면·앱 시작 로딩 화면)에 놓일 때 켠다. 기록 전 불꽃이의
  /// Zzz를 흰색 대신 얼굴과 같은 잉크색으로 그린다. 흰 Zzz는 남색 카드 위를
  /// 전제로 한 색이라 밝은 바탕에서는 보이지 않는다.
  final bool onLightSurface;

  /// 목표 넘음 모양. 비우면 [FlameOverPose.session](앱을 켤 때 정한 모양)을 쓴다.
  final FlameOverPose? overPose;

  /// 소품(쿠션·Zzz·깃발·달력)을 뺀 몸통의 세로 가운데가 상자 세로 가운데보다
  /// 얼마나 아래에 있는지(높이 [height]로 그렸을 때). 몸통은 상자 바닥에 붙어
  /// 있어 상자를 가운데에 두면 불꽃이가 낮아 보인다. 몸통을 가운데에 두려면
  /// 상자를 이만큼 올린다. 넘음은 안 1·2의 바탕 크기로 센다.
  static double bodyCenterOffset(FlameState state, double height) {
    final body = _bodyFor(state);
    final center = body.bottom - body.scale * _bodyHeight / 2;
    return (center - _boxH / 2) * height / _boxH;
  }

  /// 시안 상자 비율(136×120).
  static const double aspectRatio = _boxW / _boxH;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * aspectRatio, height),
        painter: FlameMascotPainter(
          state,
          overPose: overPose ?? FlameOverPose.session,
          onLightSurface: onLightSurface,
        ),
      ),
    );
  }
}

/// 목표 넘음 불꽃이의 세 모양(Figma F7-0 101:2124). 같은 상태라도 앱을 켤
/// 때마다 모양이 달라 불꽃이가 매번 다르게 놀라는 것처럼 보이게 한다.
enum FlameOverPose {
  /// 안 1: 납작하게 찌그러짐(101:2020).
  squashed,

  /// 안 2: 위가 왼쪽으로 기울어 굳음(101:2031).
  tilted,

  /// 안 3: 아래가 부풀고 끝이 두 갈래(101:2044).
  puffed;

  static FlameOverPose? _session;

  /// 앱을 켠 뒤 처음 읽을 때 한 번 고르고, 앱이 꺼질 때까지 그대로 쓴다.
  /// 화면을 다시 그리거나 탭을 오갈 때 모양이 바뀌면 같은 불꽃이로 보이지
  /// 않아서다. 기기에 값을 남길 로컬 저장소가 없어 직전 모양은 기억하지 않는다.
  static FlameOverPose get session =>
      _session ??= values[math.Random().nextInt(values.length)];

  /// 테스트에서 이번 실행의 모양을 정하거나(값), 다시 고르게 한다(null).
  @visibleForTesting
  static set debugSession(FlameOverPose? pose) => _session = pose;
}

/// 주간 줄·캘린더용 Flame Mark(53:1609). 원 타일 + 얼굴 없는 불꽃.
class FlameMark extends StatelessWidget {
  const FlameMark({super.key, required this.kind, this.size = 28});

  final FlameMarkKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: FlameMarkPainter(kind),
      ),
    );
  }
}

const double _boxW = 136;
const double _boxH = 120;

// 목표 달성(1.0배) 몸통. 다른 상태는 이 path 를 바닥 가운데(60, 116) 기준으로 줄인다.
const double _bodyCenterX = 60;
const double _bodyBottom = 116;
const double _bodyHeight = 108;

final Path _body = parseSvgPath(
  'M60 116C34.08 116 14.21 99.15 14.21 76.26C14.21 60.7 21.55 50.34 32.35 41.7'
  'C33.22 51.2 37.54 56.82 44.45 58.98C43.58 40.83 51.79 23.55 70.37 8'
  'C69.5 23.55 79.87 33.06 91.97 44.29C101.04 52.93 105.79 63.3 105.79 76.26'
  'C105.79 99.15 85.92 116 60 116Z',
);

/// 목표 넘음 안 3 몸통(101:2044). 시안 상자 좌표 그대로라 변환 없이 그린다.
final Path _puffedBody = parseSvgPath(
  'M60 116C31 116 10 99.3333 10 74.3333C10 58.7083 17 48.2917 27 41'
  'C28 48.2917 32 52.4583 38 54.5417C37 39.9583 44 27.4583 56 16'
  'C56 23.2917 59 27.4583 63 28.5C64 24.3333 67 21.2083 71 19.125'
  'C69 29.5417 74 36.8333 86 46.2083C101 56.625 110 63.9167 110 74.3333'
  'C110 99.3333 89 116 60 116Z',
);

/// 상태별 몸통 크기 비율(높이 108 기준)과 바닥 위치.
({double scale, double bottom}) _bodyFor(FlameState state) => switch (state) {
  // 기록 전만 쿠션에 앉아 바닥이 107 이다.
  FlameState.beforeRecord => (scale: 0.46, bottom: 107),
  FlameState.started => (scale: 0.60, bottom: _bodyBottom),
  FlameState.growing => (scale: 0.80, bottom: _bodyBottom),
  FlameState.reached => (scale: 1.00, bottom: _bodyBottom),
  // 넘음 몸통은 모양마다 따로 그린다(_paintOver). 0.92배가 안 1·2 의 바탕이다.
  FlameState.over => (scale: _overScale, bottom: _bodyBottom),
  FlameState.missedYesterday => (scale: 0.42, bottom: _bodyBottom),
};

Path _scaledBody(double scale, Offset bottomCenter, {double? scaleY}) {
  final sy = scaleY ?? scale;
  // 열 우선 4×4: 바닥 가운데를 기준으로 줄인 뒤 [bottomCenter]로 옮긴다.
  return _body.transform(
    Float64List.fromList([
      scale, 0, 0, 0, //
      0, sy, 0, 0, //
      0, 0, 1, 0, //
      bottomCenter.dx - scale * _bodyCenterX,
      bottomCenter.dy - sy * _bodyBottom,
      0,
      1,
    ]),
  );
}

// 안 1·2 는 지금 넘음 몸통(0.92배)에 시안 비율을 한 번 더 곱한다.
const double _overScale = 0.92;

// 안 2 는 76×107 몸통을 -12° 돌려 놓았다. 돌린 뒤 바닥 가운데가 시안 상자의
// 이 점에 온다(Figma 회전 상자 9.71/-4.46, 96.59×120.46 에서 계산).
const Offset _tiltedBottomCenter = Offset(69.12, 108.10);
const double _tiltedAngle = -12 * math.pi / 180;

// --- 소품·얼굴 path (시안 좌표 그대로) ---

final Path _cushion = parseSvgPath(
  'M26 107C26 100.333 29.6667 97 37 97C52.3333 101 67.6667 101 83 97'
  'C90.3333 97 94 100.333 94 107C94 113.667 90.3333 117 83 117H37'
  'C29.6667 117 26 113.667 26 107Z',
);

final List<Path> _zzz = [
  parseSvgPath(
    'M80.533 65V63.986L83.796 59.228H80.897V57.72H86.175V58.747L82.912 63.492'
    'H86.292V65H80.533Z',
  ),
  parseSvgPath(
    'M92.656 52V50.752L96.672 44.896H93.104V43.04H99.6V44.304L95.584 50.144'
    'H99.744V52H92.656Z',
  ),
  parseSvgPath(
    'M106.82 36V34.44L111.84 27.12H107.38V24.8H115.5V26.38L110.48 33.68'
    'H115.68V36H106.82Z',
  ),
];

final Path _reachedEyeL = parseSvgPath(
  'M40.48 85.06C44.76 78.8333 49.04 78.8333 53.32 85.06',
);
final Path _reachedEyeR = parseSvgPath(
  'M66.46 85.06C70.74 78.8333 75.02 78.8333 79.3 85.06',
);
final Path _reachedMouth = parseSvgPath(
  'M52.15 92.94C56.53 99.65 63.54 99.65 67.92 92.94',
);
final Path _startedMouth = parseSvgPath(
  'M58.09 103.39C59.32 104.62 60.72 104.62 61.95 103.39',
);
final Path _growingMouth = parseSvgPath(
  'M55.82 98.72C58.59 101.25 61.35 101.25 64.12 98.72',
);
final Path _missedMouth = parseSvgPath(
  'M58.67 107.17C59.52 108.03 60.51 108.03 61.36 107.17',
);

final Path _flagPole = parseSvgPath(
  'M113 6.54545C113 6.24421 112.328 6 111.5 6C110.672 6 110 6.24421 110 6.54545'
  'V45.4545C110 45.7558 110.672 46 111.5 46C112.328 46 113 45.7558 113 45.4545'
  'V6.54545Z',
);
final Path _flagKnob = parseSvgPath(
  'M111.5 7.8C113.046 7.8 114.3 6.5464 114.3 5C114.3 3.4536 113.046 2.2 111.5 2.2'
  'C109.954 2.2 108.7 3.4536 108.7 5C108.7 6.5464 109.954 7.8 111.5 7.8Z',
);

/// 4×3 물결 체크무늬. 짝수 칸은 흰색, 홀수 칸은 잉크.
final List<Path> _flagCells = [
  'M113 7L114.83 8.1L116.67 8.88L118.5 9.1V14.77L116.67 14.55L114.83 13.77L113 12.67V7Z',
  'M118.5 9.1L120.33 8.68L122.17 7.7L124 6.4V12.07L122.17 13.37L120.33 14.35L118.5 14.77V9.1Z',
  'M124 6.4L125.83 5.1L127.67 4.12L129.5 3.7V9.37L127.67 9.79L125.83 10.77L124 12.07V6.4Z',
  'M129.5 3.7L131.33 3.92L133.17 4.7L135 5.8V11.47L133.17 10.37L131.33 9.59L129.5 9.37V3.7Z',
  'M113 12.67L114.83 13.77L116.67 14.55L118.5 14.77V20.43L116.67 20.21L114.83 19.43L113 18.33V12.67Z',
  'M118.5 14.77L120.33 14.35L122.17 13.37L124 12.07V17.73L122.17 19.03L120.33 20.01L118.5 20.43V14.77Z',
  'M124 12.07L125.83 10.77L127.67 9.79L129.5 9.37V15.03L127.67 15.45L125.83 16.43L124 17.73V12.07Z',
  'M129.5 9.37L131.33 9.59L133.17 10.37L135 11.47V17.13L133.17 16.03L131.33 15.25L129.5 15.03V9.37Z',
  'M113 18.33L114.83 19.43L116.67 20.21L118.5 20.43V26.1L116.67 25.88L114.83 25.1L113 24V18.33Z',
  'M118.5 20.43L120.33 20.01L122.17 19.03L124 17.73V23.4L122.17 24.7L120.33 25.68L118.5 26.1V20.43Z',
  'M124 17.73L125.83 16.43L127.67 15.45L129.5 15.03V20.7L127.67 21.12L125.83 22.1L124 23.4V17.73Z',
  'M129.5 15.03L131.33 15.25L133.17 16.03L135 17.13V22.8L133.17 21.7L131.33 20.92L129.5 20.7V15.03Z',
].map(parseSvgPath).toList();

/// 칸 순서가 행 단위(4칸씩)라 (행 + 열)이 짝수인 칸이 흰색이다.
bool _flagCellIsWhite(int i) => (i ~/ 4 + i % 4).isEven;

final Path _flagOutline = parseSvgPath(
  'M113 7L114.83 8.1L116.67 8.88L118.5 9.1L120.33 8.68L122.17 7.7L124 6.4'
  'L125.83 5.1L127.67 4.12L129.5 3.7L131.33 3.92L133.17 4.7L135 5.8V22.8'
  'L133.17 21.7L131.33 20.92L129.5 20.7L127.67 21.12L125.83 22.1L124 23.4'
  'L122.17 24.7L120.33 25.68L118.5 26.1L116.67 25.88L114.83 25.1L113 24V7Z',
);

class FlameMascotPainter extends CustomPainter {
  FlameMascotPainter(
    this.state, {
    this.overPose = FlameOverPose.tilted,
    this.onLightSurface = false,
  });

  final FlameState state;

  /// [state]가 [FlameState.over]일 때만 쓴다.
  final FlameOverPose overPose;

  /// 밝은 바탕용. [FlameState.beforeRecord]의 Zzz를 잉크색으로 그린다.
  final bool onLightSurface;

  // 넘음 세 모양. 시안에서 "헐" 글자 소품과 놀람 선은 빼고 몸통·얼굴만 옮겼다.
  void _paintOver(Canvas canvas, Paint body, Paint ink) {
    void face(Offset l, Offset r, double eye, Offset mouth, Size mouthSize) {
      canvas.drawCircle(l, eye, ink);
      canvas.drawCircle(r, eye, ink);
      canvas.drawOval(
        Rect.fromCenter(
          center: mouth,
          width: mouthSize.width,
          height: mouthSize.height,
        ),
        ink,
      );
    }

    switch (overPose) {
      case FlameOverPose.squashed:
        canvas.drawPath(
          _scaledBody(
            _overScale * 1.18,
            const Offset(_bodyCenterX, _bodyBottom),
            scaleY: _overScale * 0.76,
          ),
          body,
        );
        face(
          const Offset(51, 89),
          const Offset(69, 89),
          3,
          const Offset(60, 100),
          const Size(5, 6),
        );
      case FlameOverPose.tilted:
        canvas.save();
        canvas.translate(_tiltedBottomCenter.dx, _tiltedBottomCenter.dy);
        canvas.rotate(_tiltedAngle);
        // 여기부터 원점이 몸통 바닥 가운데다. 얼굴 좌표는 76×107 상자의
        // (38, 107)을 뺀 값이라 몸통과 함께 돈다.
        canvas.drawPath(
          _scaledBody(
            _overScale * 0.90,
            Offset.zero,
            scaleY: _overScale * 1.08,
          ),
          body,
        );
        face(
          const Offset(-9, -32),
          const Offset(9, -32),
          2.75,
          const Offset(0, -19),
          const Size(4, 6),
        );
        canvas.restore();
      case FlameOverPose.puffed:
        canvas.drawPath(_puffedBody, body);
        face(
          const Offset(49, 76),
          const Offset(71, 76),
          6,
          const Offset(60, 94),
          const Size(7, 9),
        );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 한 배율로 맞추고 몸통 가운데(60)를 그린 폭의 가운데에 둔다.
    final s = size.height / _boxH;
    canvas.save();
    canvas.translate(size.width / 2 - _bodyCenterX * s, 0);
    canvas.scale(s);

    // 화면에서 너무 가늘어지지 않도록 선은 최소 1.6px.
    double stroke(double w) => math.max(w, 1.6 / s);
    Paint fill(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke(w)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final ink = fill(AppColors.flameInk);
    final body = _bodyFor(state);

    if (state == FlameState.beforeRecord) {
      canvas.drawPath(_cushion, fill(AppColors.flameCushion));
    }
    if (state != FlameState.over) {
      canvas.drawPath(
        _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
        fill(AppColors.flameBody),
      );
    }

    switch (state) {
      case FlameState.beforeRecord:
        final eye = line(AppColors.flameInk, 1.79);
        canvas.drawLine(
          const Offset(51.29, 91.69),
          const Offset(56.66, 91.69),
          eye,
        );
        canvas.drawLine(
          const Offset(63.24, 91.69),
          const Offset(68.61, 91.69),
          eye,
        );
        final zzz = onLightSurface ? ink : fill(AppColors.flameProp);
        for (final z in _zzz) {
          canvas.drawPath(z, zzz);
        }
      case FlameState.started:
        canvas.drawCircle(const Offset(52.14, 95.16), 3.33, ink);
        canvas.drawCircle(const Offset(67.73, 95.16), 3.33, ink);
        canvas.drawPath(_startedMouth, line(AppColors.flameInk, 2.33));
      case FlameState.growing:
        canvas.drawCircle(const Offset(49.52, 88.21), 4.44, ink);
        canvas.drawCircle(const Offset(70.3, 88.21), 4.44, ink);
        canvas.drawPath(_growingMouth, line(AppColors.flameInk, 3.11));
      case FlameState.reached:
        final face = line(AppColors.flameInk, 3.89);
        canvas.drawPath(_reachedEyeL, face);
        canvas.drawPath(_reachedEyeR, face);
        canvas.drawPath(_reachedMouth, face);
        final prop = fill(AppColors.flameProp);
        canvas.drawPath(_flagPole, prop);
        canvas.drawPath(_flagKnob, prop);
        for (var i = 0; i < _flagCells.length; i++) {
          canvas.drawPath(_flagCells[i], _flagCellIsWhite(i) ? prop : ink);
        }
        canvas.drawPath(_flagOutline, line(AppColors.flameProp, 1.5));
      case FlameState.over:
        // 몸통은 위에서 그리지 않고 모양마다 따로 그린다.
        _paintOver(canvas, fill(AppColors.flameBody), ink);
      case FlameState.missedYesterday:
        canvas.drawCircle(const Offset(54.5, 101.41), 2.33, ink);
        canvas.drawCircle(const Offset(65.41, 101.41), 2.33, ink);
        canvas.drawPath(_missedMouth, line(AppColors.flameInk, 1.63));
        // 흰 달력 한 장: 종이 + 머리 띠 + 고리 두 개.
        canvas.drawRRect(
          RRect.fromLTRBR(86, 93, 112, 116, const Radius.circular(4)),
          fill(AppColors.flameProp),
        );
        canvas.drawRect(const Rect.fromLTRB(86, 100, 112, 102), ink);
        for (final x in const [91.0, 104.0]) {
          canvas.drawRRect(
            RRect.fromLTRBR(x, 89, x + 3, 96, const Radius.circular(1.5)),
            ink,
          );
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameMascotPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.overPose != overPose ||
      oldDelegate.onLightSurface != onLightSurface;
}

class FlameMarkPainter extends CustomPainter {
  FlameMarkPainter(this.kind);

  final FlameMarkKind kind;

  // 28 상자 기준 불꽃 높이(시안 값).
  static double? _flameHeight(FlameMarkKind kind) => switch (kind) {
    FlameMarkKind.big => 18,
    FlameMarkKind.small => 12,
    FlameMarkKind.ember => 7,
    FlameMarkKind.empty || FlameMarkKind.blank => null,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 28;
    canvas.save();
    canvas.translate((size.width - 28 * s) / 2, (size.height - 28 * s) / 2);
    canvas.scale(s);
    final lit = kind != FlameMarkKind.empty && kind != FlameMarkKind.blank;
    canvas.drawCircle(
      const Offset(14, 14),
      14,
      Paint()..color = lit ? AppColors.flameNight : AppColors.flameEmptyTile,
    );
    final h = _flameHeight(kind);
    if (h != null) {
      canvas.drawPath(
        _scaledBody(h / _bodyHeight, Offset(14, 14 + h / 2)),
        Paint()..color = AppColors.flameBody,
      );
    } else if (kind == FlameMarkKind.empty) {
      canvas.drawCircle(
        const Offset(14, 14),
        3,
        Paint()..color = AppColors.flameEmptyDot,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameMarkPainter oldDelegate) => oldDelegate.kind != kind;
}

/// Figma 가 내보낸 절대 좌표 path(M·L·H·V·C·Z)만 읽는 작은 해석기.
/// 시안 좌표를 손으로 옮기다 틀리지 않도록 문자열을 그대로 붙여 쓴다.
Path parseSvgPath(String d) {
  final tokens = RegExp(
    r'[MLHVCZ]|-?\d*\.?\d+(?:e-?\d+)?',
  ).allMatches(d).map((m) => m.group(0)!).toList();
  final path = Path();
  var i = 0;
  var cmd = '';
  var x = 0.0, y = 0.0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final t = tokens[i];
    if (RegExp(r'^[MLHVCZ]$').hasMatch(t)) {
      cmd = t;
      i++;
      if (cmd == 'Z') {
        path.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        x = next();
        y = next();
        path.moveTo(x, y);
        cmd = 'L'; // M 뒤의 좌표 쌍은 L 로 읽는다.
      case 'L':
        x = next();
        y = next();
        path.lineTo(x, y);
      case 'H':
        x = next();
        path.lineTo(x, y);
      case 'V':
        y = next();
        path.lineTo(x, y);
      case 'C':
        final x1 = next(), y1 = next(), x2 = next(), y2 = next();
        x = next();
        y = next();
        path.cubicTo(x1, y1, x2, y2, x, y);
      default:
        throw FormatException('지원하지 않는 path 명령: $cmd', d);
    }
  }
  return path;
}
