import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../flame_status.dart';
import '../theme/theme.dart';

part 'flame_badge.dart';
part 'flame_diner.dart';
part 'flame_record_day.dart';
part 'flame_study.dart';
part 'flame_tally.dart';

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
    this.prop,
    this.fixedBodySize = false,
    this.proportionalLines = false,
    this.costume,
  });

  final FlameState state;
  final double height;

  /// 비밀의 불꽃이 차림. 주면 [state]·[overPose]·[prop]은 보지 않고, 자라는 중
  /// 크기 고정 몸통([fixedBodySize]와 같은 크기·자리)에 차림을 그린다. 몸통
  /// 자리를 맞출 때는 [FlameState.growing]으로 센다. [onLightSurface]면 흰 소품이
  /// 바탕에 닿는 바깥 가장자리에 잉크 선을 두른다(Figma 42절 라).
  final FlameCostume? costume;

  /// 상태와 상관없이 더 드는 소품. 비우면 상태 소품(쿠션·깃발·달력)만.
  final FlameMascotProp? prop;

  /// 밝은 바탕(런치 화면·앱 시작 로딩 화면, 밝은 공유 이미지)에 놓일 때 켠다.
  /// 흰 소품을 얼굴과 같은 잉크색으로 그린다: 기록 전 Zzz, 달성 깃대·깃봉·깃발
  /// 테두리(흰 칸은 그대로). 어제 없음 달력은 흰 종이에 잉크 테두리를 두른다.
  /// 흰 소품은 남색 카드 위를 전제로 한 색이라 밝은 바탕에서는 보이지 않는다.
  final bool onLightSurface;

  /// 목표 넘음 모양. 비우면 [FlameOverPose.session](앱을 켤 때 정한 모양)을 쓴다.
  /// [fixedBodySize]를 켜면 보지 않는다.
  final FlameOverPose? overPose;

  /// 상태와 상관없이 몸통을 자라는 중 크기(0.80배)로 그린다(Figma 25절 '불꽃이 ·
  /// 크기 고정' 361:951). 공유 이미지와 그 꾸미기 고르기 칸처럼, 불꽃이를 바꿔도
  /// 배치가 흔들리면 안 되는 곳에 쓴다. 얼굴은 몸통과 함께(선 굵기까지) 키우거나
  /// 줄이고, 소품은 시안대로 옮기거나 키운다. 넘음은 안 2(기울어 굳음) 하나다.
  /// 홈 카드처럼 상태마다 크기가 달라야 하는 곳은 끈다.
  ///
  /// 소품은 시안 상자(136×120) 안에 들지만, 위젯은 몸통 가운데를 폭 가운데에
  /// 두므로 오른쪽 소품은 위젯 상자 밖으로 나간다(상자 높이 120 기준: 달력 4.2,
  /// 깃발 1.35). 위젯은 자르지 않으니 놓는 쪽이 그만큼 자리를 둔다.
  final bool fixedBodySize;

  /// 선(얼굴·소품 테두리)을 화면 최소 굵기(1.6px) 없이 시안 비율 그대로 긋는다.
  /// 작게 그리면 하한에 걸린 선만 굵어져 얼굴이 진해 보인다(높이 24면 입 선이
  /// 시안의 2.6배). 큰 그림을 줄여 보이는 자리 옆에 같은 그림을 작게 놓을 때
  /// 켠다(공유 이미지 꾸미기의 불꽃이 고르기 칸).
  final bool proportionalLines;

  /// 소품(쿠션·Zzz·깃발·달력)을 뺀 몸통의 세로 가운데가 상자 세로 가운데보다
  /// 얼마나 아래에 있는지(높이 [height]로 그렸을 때). 몸통은 상자 바닥에 붙어
  /// 있어 상자를 가운데에 두면 불꽃이가 낮아 보인다. 몸통을 가운데에 두려면
  /// 상자를 이만큼 올린다. 넘음은 안 1·2의 바탕 크기로 센다.
  ///
  /// 상태마다 크기가 다른 그림 기준이라 [fixedBodySize] 그림에는 맞지 않는다.
  /// 그 그림은 몸통이 늘 자라는 중 크기이므로 [FlameState.growing]으로 부른다
  /// (기록 전만 방석 위라 몸통이 9 높다).
  static double bodyCenterOffset(FlameState state, double height) {
    final body = _bodyFor(state);
    final center = body.bottom - body.scale * _bodyHeight / 2;
    return (center - _boxH / 2) * height / _boxH;
  }

  /// 시안 상자 비율(136×120).
  static const double aspectRatio = _boxW / _boxH;

  /// 위젯 상자 안에서 몸통 바닥 가운데의 자리(136×120 상자의 (68, 116)). 몸통
  /// 가운데(x 60)는 그린 폭의 가운데에 오므로 가로는 가운데다. 불꽃이를 돌리거나
  /// 키울 때 축으로 쓴다(사진 인식 분석 중 흔들기).
  static const Alignment bodyBottomAlignment = Alignment(
    0,
    _bodyBottom * 2 / _boxH - 1,
  );

  /// 불꽃이가 서 있는 바닥(몸통 아래끝, 기록 전은 방석 아래끝)이 상자 위에서
  /// 얼마나 내려와 있는지(높이 [height]로 그렸을 때). 크기 고정 그림도 같다.
  /// 여러 불꽃이나 옆 그림과 바닥을 맞출 때 상자를 이만큼 올린다(강제 업데이트
  /// 화면). 넘음은 몸통이 기울어 바닥이 한 줄로 떨어지지 않으니 맞추지 않는다.
  static double floorY(FlameState state, double height) =>
      (state == FlameState.beforeRecord ? _cushionBottom : _bodyBottom) *
      height /
      _boxH;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * aspectRatio, height),
        painter: FlameMascotPainter(
          state,
          overPose: overPose ?? FlameOverPose.session,
          onLightSurface: onLightSurface,
          prop: prop,
          fixedBodySize: fixedBodySize,
          proportionalLines: proportionalLines,
          costume: costume,
        ),
      ),
    );
  }
}

/// 결과 면(카드·입력칸) 뒤에 숨어 위로 빼꼼 내민 불꽃이. 인식이 잘 됐을 때
/// 결과 면 윗선에 걸친다(2026-12-16 사용자 요청, [TopEdgeOverlay]와 같이 쓴다).
///
/// 웃는 [FlameState.growing] 몸통·얼굴을 입 바로 아래에서 잘라 그리고, 두 손을
/// 그 잘린 선에 걸친다. 위젯 크기는 선 위로 보이는 부분([visibleHeight])뿐이고
/// 손은 바닥 아래로 넘쳐 그린다(그래서 아래 면 위에 손이 보인다). 장식이라
/// 읽기 도구와 누르기에서 빠진다.
class FlamePeek extends StatelessWidget {
  const FlamePeek({super.key, required this.height});

  /// 자르기 전 불꽃이 상자 높이([FlameMascot.height]와 같은 뜻).
  final double height;

  /// 면 윗선 위로 보이는 높이(꼭대기부터 잘린 선까지).
  static double visibleHeight(double height) =>
      (_peekCut - _peekTop) * height / _boxH;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: CustomPaint(
          size: Size(height * FlameMascot.aspectRatio, visibleHeight(height)),
          painter: const FlamePeekPainter(),
        ),
      ),
    );
  }
}

// 빼꼼 불꽃이는 growing 몸통(0.8배)의 꼭대기부터 입 아래(시안 y 104)까지 보인다.
final double _peekTop =
    _bodyBottom - _bodyFor(FlameState.growing).scale * _bodyHeight;
const double _peekCut = 104;

// 잘린 선에 걸친 두 손(몸통색 타원). 몸통 옆선(선 위치에서 x 31·89)에 반쯤 걸친다.
const double _peekHandWidth = 20;
const double _peekHandHeight = 14;
const List<double> _peekHandX = [29, 91];

class FlamePeekPainter extends CustomPainter {
  const FlamePeekPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 위젯 높이가 꼭대기~잘린 선이다. 몸통 가운데(60)를 폭 가운데에 둔다.
    final s = size.height / (_peekCut - _peekTop);
    canvas.save();
    canvas.translate(size.width / 2 - _bodyCenterX * s, -_peekTop * s);
    canvas.scale(s);

    final pens = _Pens(s);
    final body = pens.fill(AppColors.flameBody);
    final growing = _bodyFor(FlameState.growing);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, _boxW, _peekCut));
    canvas.drawPath(
      _scaledBody(growing.scale, Offset(_bodyCenterX, growing.bottom)),
      body,
    );
    _drawFace(canvas, _Face.growing, pens);
    canvas.restore();

    for (final x in _peekHandX) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, _peekCut),
          width: _peekHandWidth,
          height: _peekHandHeight,
        ),
        body,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlamePeekPainter oldDelegate) => false;
}

/// [FlameMascot]이 상태와 상관없이 드는 소품.
enum FlameMascotProp {
  /// 카메라. 밝은 바탕 전용(잉크색 몸체), [FlameState.growing] 몸통에 맞췄다.
  /// 사진 인식(영양성분표 분석·음식 분석)의 분석 중 화면(`ScanAnalyzingFlame`)에
  /// 쓴다(2026-12-16 사용자 결정). 실패 화면에는 두지 않는다.
  camera,

  /// 어두운 바탕(밤색) 전용 카메라. 흰 몸체·뷰파인더, 잉크 렌즈(렌즈 테와 렌즈를
  /// 합친 원), 흰 반짝임, 잉크 플래시. iOS 위젯의 카메라 불꽃이와 같은 그림이다
  /// (Figma 24절 24-1d 369:1005). 구독 화면 머리 블록에 쓴다(Figma 32절 2차 안).
  cameraOnDark,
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

/// 홈 '사진으로 기록' 배너의 아이콘(Figma 29절 B, 2026-12-16 사용자 확정).
/// 분석 중 화면에서 불꽃이가 드는 카메라([FlameMascotProp.camera])와 같은
/// 물건을 손 없이, 기울이지 않고 그린다. 밝은 바탕 전용(잉크 몸체). 옆 글자가
/// 뜻을 전하는 장식이라 읽기 도구에서 빠진다.
class FlameCameraIcon extends StatelessWidget {
  const FlameCameraIcon({super.key, this.width = AppSizes.photoBannerCamera});

  /// 카메라 폭. 높이는 [aspectRatio]로 정해진다.
  final double width;

  /// 폭 ÷ 높이(뷰파인더 혹 꼭대기부터 몸체 바닥까지).
  static double get aspectRatio => _cameraBounds.width / _cameraBounds.height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, width / aspectRatio),
        painter: const FlameCameraIconPainter(),
      ),
    );
  }
}

/// [FlameCameraIcon]을 그린다. 카메라 시안 단위(몸체 폭 34)를 칸 폭에 맞춘다.
class FlameCameraIconPainter extends CustomPainter {
  const FlameCameraIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _cameraBounds.width;
    canvas.save();
    canvas.scale(scale);
    canvas.translate(-_cameraBounds.left, -_cameraBounds.top);
    _drawCameraBody(canvas, _Pens(scale));
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameCameraIconPainter oldDelegate) => false;
}

/// 주간 줄·캘린더용 Flame Mark(53:1609). 원 타일 + 얼굴 없는 불꽃.
class FlameMark extends StatelessWidget {
  const FlameMark({
    super.key,
    required this.kind,
    this.size = 28,
    this.from,
    this.progress = 1,
  });

  final FlameMarkKind kind;
  final double size;

  /// 기록 직후 연출에서 바뀌기 전 표시. 비우면 [kind]를 그대로 그린다.
  final FlameMarkKind? from;

  /// [from]에서 [kind]까지 간 정도(곡선을 거친 값, 1을 조금 넘을 수 있다).
  final double progress;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: FlameMarkPainter(kind, from: from, t: progress),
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

// 곡선 7개. 4번째와 5번째 곡선이 끝점 (70.37, 8)에서 만난다.
const String _bodyData =
    'M60 116C34.08 116 14.21 99.15 14.21 76.26C14.21 60.7 21.55 50.34 32.35 41.7'
    'C33.22 51.2 37.54 56.82 44.45 58.98C43.58 40.83 51.79 23.55 70.37 8'
    'C69.5 23.55 79.87 33.06 91.97 44.29C101.04 52.93 105.79 63.3 105.79 76.26'
    'C105.79 99.15 85.92 116 60 116Z';

final Path _body = parseSvgPath(_bodyData);

// 곡선 9개. 4번째가 왼쪽 끝(56, 16), 5·6번째가 홈(63, 28.5)을 지나 오른쪽 끝(71, 19.125).
const String _puffedBodyData =
    'M60 116C31 116 10 99.3333 10 74.3333C10 58.7083 17 48.2917 27 41'
    'C28 48.2917 32 52.4583 38 54.5417C37 39.9583 44 27.4583 56 16'
    'C56 23.2917 59 27.4583 63 28.5C64 24.3333 67 21.2083 71 19.125'
    'C69 29.5417 74 36.8333 86 46.2083C101 56.625 110 63.9167 110 74.3333'
    'C110 99.3333 89 116 60 116Z';

/// 목표 넘음 안 3 몸통(101:2044). 시안 상자 좌표 그대로라 변환 없이 그린다.
final Path _puffedBody = parseSvgPath(_puffedBodyData);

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

// 안 1: 가로로 퍼지고 위에서 눌렸다.
const double _squashedScaleX = _overScale * 1.18;
const double _squashedScaleY = _overScale * 0.76;

// 안 2: 76×107 몸통.
const double _tiltedScaleX = _overScale * 0.90;
const double _tiltedScaleY = _overScale * 1.08;

// 안 2 는 76×107 몸통을 -12° 돌려 놓았다. 돌린 뒤 바닥 가운데가 시안 상자의
// 이 점에 온다(Figma 회전 상자 9.71/-4.46, 96.59×120.46 에서 계산).
const Offset _tiltedBottomCenter = Offset(69.12, 108.10);
const double _tiltedAngle = -12 * math.pi / 180;

// --- 크기 고정(Figma 25절 '불꽃이 · 크기 고정' 361:951) ---
//
// 상태마다 몸통·얼굴 묶음을 몸통 바닥 가운데 기준으로 [_fixedBodyScale] / 그
// 상태 배율만큼 키우거나 줄인다(기록 전은 방석 위 (60, 107), 나머지는 (60, 116)).
// 소품은 아래 값대로 옮기거나 키운다. 모든 변형이 시안 상자(136×120) 안에 든다.

/// 크기 고정 그림의 몸통 배율(자라는 중과 같다).
const double _fixedBodyScale = 0.80;

/// 기록 전 방석: 바닥 가운데 (60, 117) 기준 1.3배.
const double _fixedCushionScale = 1.3;
const Offset _cushionBottomCenter = Offset(_bodyCenterX, _cushionBottom);

/// 기록 전 Zzz: 키우지 않고 몸통 오른쪽 위로 옮긴다.
const Offset _fixedZzzShift = Offset(11.5, -20.8);

/// 달성 깃발: 키우지 않고 몸통 옆으로 내린다.
const Offset _fixedFlagShift = Offset(-6.4, 14.3);

/// 어제 없음 달력: 종이 왼쪽 아래(86, 116)를 기준으로 1.2배 키워 (101, 116)에
/// 둔다. [_calendarBottomLeft]는 [_drawCalendar]의 종이 자리이기도 하다.
const double _fixedCalendarScale = 1.2;
const Offset _calendarBottomLeft = Offset(86, 116);
const Offset _fixedCalendarBottomLeft = Offset(101, 116);

/// 기본 몸통(1.0배) 폭. path 의 가로 범위 14.21~105.79.
const double _bodyWidth = 91.58;

/// 안 2 몸통 76×107(시안 수치). 상태별 그림은 0.92배에 비율을 곱한 근사값
/// (75.8×107.3, [_tiltedScaleX]·[_tiltedScaleY])을 쓰지만, 크기 고정 그림은
/// 시안 좌표를 그대로 옮긴다. 묶음을 0.80/0.92배로 줄이면 시안의 66.09×93.04가 된다.
const double _fixedTiltedScaleX = 76 / _bodyWidth;
const double _fixedTiltedScaleY = 107 / _bodyHeight;

/// 밝은 바탕의 달력 흰 종이 테두리 두께(안쪽으로 그린다).
const double _lightPaperOutline = 1.5;

/// [anchor]를 그대로 두고 [k]배로 키우거나 줄인다.
void _scaleAbout(Canvas canvas, Offset anchor, double k) {
  canvas.translate(anchor.dx, anchor.dy);
  canvas.scale(k);
  canvas.translate(-anchor.dx, -anchor.dy);
}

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
// 자라는 중 두 눈. 돋보기 불꽃이는 오른쪽 눈만 그린다([FlameMagnifier]).
const Offset _growingEyeLeft = Offset(49.52, 88.21);
const Offset _growingEyeRight = Offset(70.3, 88.21);
const double _growingEyeRadius = 4.44;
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

/// 화면 배율에 맞춘 붓. 정지 그림과 전환 그림이 같은 굵기·색으로 그리게 한다.
class _Pens {
  _Pens(this.scale, {this.minStroke = defaultMinStroke})
    : ink = _fill(AppColors.flameInk);

  /// 화면에서 너무 가늘어지지 않도록 두는 선의 최소 굵기(px).
  static const double defaultMinStroke = 1.6;

  /// 시안 상자 1 이 화면에서 차지하는 픽셀.
  final double scale;
  final Paint ink;

  /// 선의 최소 굵기(px). 0 이면 시안 비율 그대로다.
  final double minStroke;

  double stroke(double w) => math.max(w, minStroke / scale);

  static Paint _fill(Color c) => Paint()
    ..color = c
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  Paint fill(Color c) => _fill(c);

  Paint line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke(w)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
}

/// 얼굴 종류. 넘음은 모양마다 얼굴이 다르다.
enum _Face {
  beforeRecord,
  started,
  growing,
  reached,
  squashed,
  tilted,
  puffed,
  missedYesterday,
}

_Face _faceOf(FlameState state, FlameOverPose pose) => switch (state) {
  FlameState.beforeRecord => _Face.beforeRecord,
  FlameState.started => _Face.started,
  FlameState.growing => _Face.growing,
  FlameState.reached => _Face.reached,
  FlameState.over => switch (pose) {
    FlameOverPose.squashed => _Face.squashed,
    FlameOverPose.tilted => _Face.tilted,
    FlameOverPose.puffed => _Face.puffed,
  },
  FlameState.missedYesterday => _Face.missedYesterday,
};

/// 얼굴 하나를 그 얼굴 상태의 몸통 자리(시안 좌표)에 그린다.
void _drawFace(Canvas canvas, _Face face, _Pens p) {
  final ink = p.ink;
  void overFace(Offset l, Offset r, double eye, Offset mouth, Size mouthSize) {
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

  switch (face) {
    case _Face.beforeRecord:
      final eye = p.line(AppColors.flameInk, 1.79);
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
    case _Face.started:
      canvas.drawCircle(const Offset(52.14, 95.16), 3.33, ink);
      canvas.drawCircle(const Offset(67.73, 95.16), 3.33, ink);
      canvas.drawPath(_startedMouth, p.line(AppColors.flameInk, 2.33));
    case _Face.growing:
      canvas.drawCircle(_growingEyeLeft, _growingEyeRadius, ink);
      canvas.drawCircle(_growingEyeRight, _growingEyeRadius, ink);
      canvas.drawPath(_growingMouth, p.line(AppColors.flameInk, 3.11));
    case _Face.reached:
      final line = p.line(AppColors.flameInk, 3.89);
      canvas.drawPath(_reachedEyeL, line);
      canvas.drawPath(_reachedEyeR, line);
      canvas.drawPath(_reachedMouth, line);
    case _Face.squashed:
      overFace(
        const Offset(51, 89),
        const Offset(69, 89),
        3,
        const Offset(60, 100),
        const Size(5, 6),
      );
    case _Face.tilted:
      canvas.save();
      canvas.translate(_tiltedBottomCenter.dx, _tiltedBottomCenter.dy);
      canvas.rotate(_tiltedAngle);
      // 여기부터 원점이 몸통 바닥 가운데다. 얼굴 좌표는 76×107 상자의
      // (38, 107)을 뺀 값이라 몸통과 함께 돈다.
      overFace(
        const Offset(-9, -32),
        const Offset(9, -32),
        2.75,
        const Offset(0, -19),
        const Size(4, 6),
      );
      canvas.restore();
    case _Face.puffed:
      overFace(
        const Offset(49, 76),
        const Offset(71, 76),
        6,
        const Offset(60, 94),
        const Size(7, 9),
      );
    case _Face.missedYesterday:
      canvas.drawCircle(const Offset(54.5, 101.41), 2.33, ink);
      canvas.drawCircle(const Offset(65.41, 101.41), 2.33, ink);
      canvas.drawPath(_missedMouth, p.line(AppColors.flameInk, 1.63));
  }
}

void _drawCushion(Canvas canvas, _Pens p) =>
    canvas.drawPath(_cushion, p.fill(AppColors.flameCushion));

/// [scatter] 0 이면 제자리, 1 이면 위로 흩어진 자리. [onLight]면 밝은 바탕용으로
/// 흰색 대신 잉크색으로 그린다(런치 화면·앱 시작 로딩 화면).
void _drawZzz(
  Canvas canvas,
  _Pens p, {
  double scatter = 0,
  bool onLight = false,
}) {
  final prop = onLight ? p.ink : p.fill(AppColors.flameProp);
  for (var i = 0; i < _zzz.length; i++) {
    if (scatter == 0) {
      canvas.drawPath(_zzz[i], prop);
      continue;
    }
    canvas.save();
    canvas.translate(_zzzScatter[i].dx * scatter, _zzzScatter[i].dy * scatter);
    canvas.drawPath(_zzz[i], prop);
    canvas.restore();
  }
}

/// [onLight]면 깃대·깃봉·테두리를 잉크색으로 그린다. 흰 칸은 그대로 흰색이다.
void _drawFlag(Canvas canvas, _Pens p, {bool onLight = false}) {
  final white = p.fill(AppColors.flameProp);
  final frame = onLight ? p.ink : white;
  canvas.drawPath(_flagPole, frame);
  canvas.drawPath(_flagKnob, frame);
  for (var i = 0; i < _flagCells.length; i++) {
    canvas.drawPath(_flagCells[i], _flagCellIsWhite(i) ? white : p.ink);
  }
  canvas.drawPath(
    _flagOutline,
    p.line(onLight ? AppColors.flameInk : AppColors.flameProp, 1.5),
  );
}

/// 흰 달력 한 장: 종이 + 머리 띠 + 고리 두 개. [onLight]면 흰 종이 안쪽에 잉크
/// 테두리(두께 [outline])를 두른다.
void _drawCalendar(
  Canvas canvas,
  _Pens p, {
  bool onLight = false,
  double outline = _lightPaperOutline,
}) {
  final paper = RRect.fromLTRBR(
    _calendarBottomLeft.dx,
    93,
    112,
    _calendarBottomLeft.dy,
    const Radius.circular(4),
  );
  canvas.drawRRect(paper, p.fill(AppColors.flameProp));
  if (onLight) {
    final line = p.line(AppColors.flameInk, outline);
    // 선 가운데를 굵기 반만큼 안으로 들여 바깥 크기가 그대로다.
    canvas.drawRRect(paper.deflate(line.strokeWidth / 2), line);
  }
  canvas.drawRect(const Rect.fromLTRB(86, 100, 112, 102), p.ink);
  for (final x in const [91.0, 104.0]) {
    canvas.drawRRect(
      RRect.fromLTRBR(x, 89, x + 3, 96, const Radius.circular(1.5)),
      p.ink,
    );
  }
}

/// 카메라가 차지하는 시안 단위 범위(원점 = 몸체 가운데). 왼쪽·오른쪽은 몸체
/// 끝, 위는 뷰파인더 혹 꼭대기, 아래는 몸체 바닥이다.
const Rect _cameraBounds = Rect.fromLTRB(-17, -14.5, 17, 11);

/// 카메라 한 대: 잉크색 몸체 + 위 뷰파인더 혹, 흰 렌즈 테 + 잉크 렌즈 + 흰
/// 반짝임, 흰 플래시 점. 원점이 몸체 가운데이고 기울이지 않는다. 불꽃이가 드는
/// 소품([_drawCamera])과 홈 배너 아이콘([FlameCameraIcon])이 같이 쓴다.
///
/// [onDark]면 어두운 바탕용으로 몸체가 흰색이다: 렌즈는 잉크 원 하나(테와 렌즈를
/// 합침), 플래시는 잉크 점이다([FlameMascotProp.cameraOnDark]).
void _drawCameraBody(Canvas canvas, _Pens p, {bool onDark = false}) {
  final ink = p.ink;
  final white = p.fill(AppColors.flameProp);
  final body = onDark ? white : ink;
  canvas.drawRRect(
    RRect.fromLTRBR(-11, -14.5, -1, -9, const Radius.circular(2)),
    body,
  );
  canvas.drawRRect(
    RRect.fromLTRBR(-17, -11, 17, 11, const Radius.circular(5)),
    body,
  );
  if (onDark) {
    canvas.drawCircle(const Offset(2, 0.5), 8, ink);
  } else {
    canvas.drawCircle(const Offset(2, 0.5), 8, white);
    canvas.drawCircle(const Offset(2, 0.5), 5, ink);
  }
  canvas.drawCircle(const Offset(3.8, -1.3), 1.6, white);
  canvas.drawCircle(const Offset(-12, -5.5), 1.6, onDark ? ink : white);
}

/// 카메라 소품: 몸통 오른쪽 아래 가장자리에 걸쳐 든 모양. [_drawCameraBody]를
/// 조금 기울여 들고 있는 느낌을 내고, 몸통색 손을 더한다. growing 몸통(0.8배,
/// 오른쪽 끝 x≈97)을 기준으로 둔다.
void _drawCamera(Canvas canvas, _Pens p, {bool onDark = false}) {
  canvas.save();
  canvas.translate(93, 101);
  canvas.rotate(-10 * math.pi / 180);
  // 여기부터 원점이 카메라 몸체 가운데다.
  _drawCameraBody(canvas, p, onDark: onDark);
  // 몸체 왼쪽 아래를 감싼 몸통색 손.
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(-16, 3), width: 9, height: 13),
    p.fill(AppColors.flameBody),
  );
  canvas.restore();
}

class FlameMascotPainter extends CustomPainter {
  FlameMascotPainter(
    this.state, {
    this.overPose = FlameOverPose.tilted,
    this.onLightSurface = false,
    this.prop,
    this.fixedBodySize = false,
    this.proportionalLines = false,
    this.costume,
  });

  /// 상태와 상관없이 더 그리는 소품.
  final FlameMascotProp? prop;

  final FlameState state;

  /// [state]가 [FlameState.over]일 때만 쓴다. [fixedBodySize]면 보지 않는다.
  final FlameOverPose overPose;

  /// 밝은 바탕용. 흰 소품(Zzz·깃발 틀)을 잉크색으로, 달력에 잉크 테두리를 그린다.
  final bool onLightSurface;

  /// 몸통을 자라는 중 크기로 고정한다([FlameMascot.fixedBodySize]).
  final bool fixedBodySize;

  /// 선 최소 굵기 없이 그린다([FlameMascot.proportionalLines]).
  final bool proportionalLines;

  /// 상태 그림 대신 그리는 차림([FlameMascot.costume]).
  final FlameCostume? costume;

  /// 시안 상자 1 이 화면 [s]px 인 붓.
  _Pens _pens(double s) =>
      _Pens(s, minStroke: proportionalLines ? 0 : _Pens.defaultMinStroke);

  // 넘음 세 모양. 시안에서 "헐" 글자 소품과 놀람 선은 빼고 몸통·얼굴만 옮겼다.
  void _paintOver(Canvas canvas, Paint body, _Pens pens) {
    switch (overPose) {
      case FlameOverPose.squashed:
        canvas.drawPath(
          _scaledBody(
            _squashedScaleX,
            const Offset(_bodyCenterX, _bodyBottom),
            scaleY: _squashedScaleY,
          ),
          body,
        );
      case FlameOverPose.tilted:
        _drawTiltedBody(canvas, body, _tiltedScaleX, _tiltedScaleY);
      case FlameOverPose.puffed:
        canvas.drawPath(_puffedBody, body);
    }
    _drawFace(canvas, _faceOf(FlameState.over, overPose), pens);
  }

  /// 안 2 몸통: 바닥 가운데를 [_tiltedBottomCenter]에 두고 기울인다.
  static void _drawTiltedBody(
    Canvas canvas,
    Paint body,
    double scaleX,
    double scaleY,
  ) {
    canvas.save();
    canvas.translate(_tiltedBottomCenter.dx, _tiltedBottomCenter.dy);
    canvas.rotate(_tiltedAngle);
    // 여기부터 원점이 몸통 바닥 가운데다.
    canvas.drawPath(_scaledBody(scaleX, Offset.zero, scaleY: scaleY), body);
    canvas.restore();
  }

  /// 크기 고정 그림(Figma 25절 361:951). 시안 층 순서대로 소품을 먼저, 몸통·얼굴을
  /// 위에 그린다(둘은 겹치지 않는다). [s]는 시안 상자 1 의 화면 픽셀이다.
  void _paintFixed(Canvas canvas, double s) {
    final props = _pens(s);
    switch (state) {
      case FlameState.beforeRecord:
        canvas.save();
        _scaleAbout(canvas, _cushionBottomCenter, _fixedCushionScale);
        _drawCushion(canvas, props);
        canvas.restore();
        canvas.save();
        canvas.translate(_fixedZzzShift.dx, _fixedZzzShift.dy);
        _drawZzz(canvas, props, onLight: onLightSurface);
        canvas.restore();
      case FlameState.reached:
        canvas.save();
        canvas.translate(_fixedFlagShift.dx, _fixedFlagShift.dy);
        _drawFlag(canvas, props, onLight: onLightSurface);
        canvas.restore();
      case FlameState.missedYesterday:
        canvas.save();
        canvas.translate(
          _fixedCalendarBottomLeft.dx - _calendarBottomLeft.dx,
          _fixedCalendarBottomLeft.dy - _calendarBottomLeft.dy,
        );
        _scaleAbout(canvas, _calendarBottomLeft, _fixedCalendarScale);
        // 테두리는 키운 뒤 두께가 1.5 가 되게 줄여 넘긴다.
        _drawCalendar(
          canvas,
          _pens(s * _fixedCalendarScale),
          onLight: onLightSurface,
          outline: _lightPaperOutline / _fixedCalendarScale,
        );
        canvas.restore();
      case FlameState.started || FlameState.growing || FlameState.over:
        break;
    }

    // 몸통·얼굴 묶음을 바닥 가운데 기준으로 함께 키우거나 줄인다. 넘음은 안 1·2 의
    // 바탕 배율(0.92)에서 줄인다.
    final body = _bodyFor(state);
    final k = _fixedBodyScale / body.scale;
    canvas.save();
    _scaleAbout(canvas, Offset(_bodyCenterX, body.bottom), k);
    // 화면에서 잰 최소 선 굵기가 줄인 뒤에도 맞도록 붓도 같은 배율로 만든다.
    final pens = _pens(s * k);
    final fill = pens.fill(AppColors.flameBody);
    if (state == FlameState.over) {
      _drawTiltedBody(canvas, fill, _fixedTiltedScaleX, _fixedTiltedScaleY);
      _drawFace(canvas, _Face.tilted, pens);
    } else {
      canvas.drawPath(
        _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
        fill,
      );
      _drawFace(canvas, _faceOf(state, overPose), pens);
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 한 배율로 맞추고 몸통 가운데(60)를 그린 폭의 가운데에 둔다.
    final s = size.height / _boxH;
    canvas.save();
    canvas.translate(size.width / 2 - _bodyCenterX * s, 0);
    canvas.scale(s);

    final costume = this.costume;
    if (costume != null) {
      _drawCostume(canvas, costume, _pens(s), onLight: onLightSurface);
      canvas.restore();
      return;
    }

    if (fixedBodySize) {
      _paintFixed(canvas, s);
      _paintProp(canvas, _pens(s));
      canvas.restore();
      return;
    }

    final pens = _pens(s);
    final body = _bodyFor(state);

    if (state == FlameState.beforeRecord) _drawCushion(canvas, pens);
    if (state == FlameState.over) {
      // 넘음 몸통은 모양마다 따로 그린다.
      _paintOver(canvas, pens.fill(AppColors.flameBody), pens);
    } else {
      canvas.drawPath(
        _scaledBody(body.scale, Offset(_bodyCenterX, body.bottom)),
        pens.fill(AppColors.flameBody),
      );
      _drawFace(canvas, _faceOf(state, overPose), pens);
    }

    switch (state) {
      case FlameState.beforeRecord:
        _drawZzz(canvas, pens, onLight: onLightSurface);
      case FlameState.reached:
        _drawFlag(canvas, pens, onLight: onLightSurface);
      case FlameState.missedYesterday:
        _drawCalendar(canvas, pens, onLight: onLightSurface);
      case FlameState.started || FlameState.growing || FlameState.over:
        break;
    }
    _paintProp(canvas, pens);
    canvas.restore();
  }

  /// 상태와 상관없이 드는 소품. 자라는 중 몸통(바닥 116, 0.80배)에 맞춰 두었다.
  /// 크기 고정 그림에서도 바닥이 116 인 상태(기록 전·넘음 빼고)에만 맞는다.
  void _paintProp(Canvas canvas, _Pens pens) {
    switch (prop) {
      case FlameMascotProp.camera:
        _drawCamera(canvas, pens);
      case FlameMascotProp.cameraOnDark:
        _drawCamera(canvas, pens, onDark: true);
      case null:
        break;
    }
  }

  @override
  bool shouldRepaint(FlameMascotPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.overPose != overPose ||
      oldDelegate.onLightSurface != onLightSurface ||
      oldDelegate.prop != prop ||
      oldDelegate.fixedBodySize != fixedBodySize ||
      oldDelegate.proportionalLines != proportionalLines ||
      oldDelegate.costume != costume;
}

// --- 기록 직후 연출: 상태 사이 보간 ---

/// 몸통 변형. 기본 몸통(달성 1.0배)을 바닥 가운데(60, 116) 기준으로 가로·세로
/// 배율만큼 줄이고 [angle]만큼 돌려 바닥 가운데를 [bottom]에 둔다. [puff]는
/// 안 3 몸통 쪽으로 바뀐 정도(0 기본 몸통, 1 안 3 몸통).
typedef _BodyPose = ({
  double scaleX,
  double scaleY,
  double angle,
  Offset bottom,
  double puff,
});

_BodyPose _poseOf(_Face face) {
  _BodyPose plain(FlameState state) {
    final b = _bodyFor(state);
    return (
      scaleX: b.scale,
      scaleY: b.scale,
      angle: 0,
      bottom: Offset(_bodyCenterX, b.bottom),
      puff: 0,
    );
  }

  const base = Offset(_bodyCenterX, _bodyBottom);
  return switch (face) {
    _Face.beforeRecord => plain(FlameState.beforeRecord),
    _Face.started => plain(FlameState.started),
    _Face.growing => plain(FlameState.growing),
    _Face.reached => plain(FlameState.reached),
    _Face.missedYesterday => plain(FlameState.missedYesterday),
    _Face.squashed => (
      scaleX: _squashedScaleX,
      scaleY: _squashedScaleY,
      angle: 0,
      bottom: base,
      puff: 0,
    ),
    _Face.tilted => (
      scaleX: _tiltedScaleX,
      scaleY: _tiltedScaleY,
      angle: _tiltedAngle,
      bottom: _tiltedBottomCenter,
      puff: 0,
    ),
    // 안 3 몸통은 시안 좌표 그대로라 변형이 없다.
    _Face.puffed => (scaleX: 1, scaleY: 1, angle: 0, bottom: base, puff: 1),
  };
}

/// 불꽃이 한 장면을 숫자로 둔 것. 상태 사이를 이 값끼리 보간해 그린다
/// ([FlameMascotMorph], [FlameMascotLookPainter]).
@immutable
class FlameMascotLook {
  const FlameMascotLook._({
    required _BodyPose pose,
    required Map<_Face, double> faces,
    this.cushion = 0,
    this.zzz = 0,
    this.flag = 0,
    this.calendar = 0,
    this.state,
    this.overPose,
  }) : _pose = pose,
       _faces = faces;

  /// [state]의 정지 그림과 같은 장면. [overPose]는 넘음일 때만 쓴다.
  factory FlameMascotLook.of(
    FlameState state, {
    required FlameOverPose overPose,
  }) {
    final face = _faceOf(state, overPose);
    final asleep = state == FlameState.beforeRecord ? 1.0 : 0.0;
    return FlameMascotLook._(
      pose: _poseOf(face),
      faces: {face: 1},
      cushion: asleep,
      zzz: asleep,
      flag: state == FlameState.reached ? 1 : 0,
      calendar: state == FlameState.missedYesterday ? 1 : 0,
      state: state,
      overPose: state == FlameState.over ? overPose : null,
    );
  }

  final _BodyPose _pose;

  /// 얼굴별 불투명도. 바뀌는 동안 이전 얼굴과 새 얼굴이 겹친다.
  final Map<_Face, double> _faces;

  /// 소품이 제자리에 다 보이면 1, 없으면 0. 쿠션은 꺼지고, Zzz 는 위로
  /// 흩어지고, 깃발은 깃대 밑동에서 솟거나 내려가고, 달력은 작아지며 사라진다.
  final double cushion;
  final double zzz;
  final double flag;
  final double calendar;

  /// 정지 그림과 똑같은 장면이면 그 상태와 넘음 모양. 바뀌는 중이면 null.
  final FlameState? state;
  final FlameOverPose? overPose;

  double get scaleX => _pose.scaleX;
  double get scaleY => _pose.scaleY;
  double get angle => _pose.angle;
  Offset get bottom => _pose.bottom;
  double get puff => _pose.puff;

  /// [other]와 같은 정지 장면인지.
  bool isStillAs(FlameMascotLook other) =>
      state != null && state == other.state && overPose == other.overPose;

  /// 부분마다 다른 진행값으로 [a]에서 [b]로 옮긴 장면. 진행값은 곡선을 거친
  /// 값이라 1을 조금 넘을 수 있다(넘쳤다 돌아옴).
  static FlameMascotLook _mix(
    FlameMascotLook a,
    FlameMascotLook b, {
    required double body,
    required double angle,
    required double faceOut,
    required double faceIn,
    required double propOut,
    required double propIn,
    required double flagOut,
    required double flagIn,
    double gulp = 1,
  }) {
    double lerp(double x, double y, double t) => x + (y - x) * t;
    double prop(double x, double y) => lerp(x, y, y < x ? propOut : propIn);
    final faces = <_Face, double>{};
    for (final face in {...a._faces.keys, ...b._faces.keys}) {
      final x = a._faces[face] ?? 0;
      final y = b._faces[face] ?? 0;
      final w = lerp(x, y, y < x ? faceOut : faceIn).clamp(0.0, 1.0);
      if (w > 0) faces[face] = w;
    }
    return FlameMascotLook._(
      pose: (
        scaleX: lerp(a.scaleX, b.scaleX, body),
        scaleY: lerp(a.scaleY, b.scaleY, body) * gulp,
        angle: lerp(a.angle, b.angle, angle),
        bottom: Offset(
          lerp(a.bottom.dx, b.bottom.dx, body),
          lerp(a.bottom.dy, b.bottom.dy, body),
        ),
        puff: lerp(a.puff, b.puff, body),
      ),
      faces: faces,
      cushion: prop(a.cushion, b.cushion),
      zzz: prop(a.zzz, b.zzz),
      calendar: prop(a.calendar, b.calendar),
      flag: lerp(a.flag, b.flag, b.flag < a.flag ? flagOut : flagIn),
    );
  }
}

/// 불꽃이 전환의 움직임.
enum FlameMascotMotion {
  /// 전체 연출. 커질 때 살짝 넘쳤다 돌아오고, 달성은 몸이 다 큰 뒤 깃발이 솟는다.
  grow,

  /// 조용한 연출(값이 줄 때). 모두 한꺼번에, 넘치지 않게 옮긴다.
  quiet,

  /// 상태가 그대로인 기록. 바닥 가운데를 기준으로 한 번 꿀꺽한다.
  gulp,
}

/// [from] 장면에서 [to] 장면으로 가는 불꽃이 전환. 단계를 건너뛰거나 거꾸로
/// 가는 전환도 중간 상태를 거치지 않고 바로 간다. 얼굴은 사라지고 나타나되
/// 몸통 변형을 따라가고, 소품은 저마다의 방식으로 들고 난다.
@immutable
class FlameMascotMorph {
  const FlameMascotMorph({
    required this.from,
    required this.to,
    this.motion = FlameMascotMotion.grow,
  });

  final FlameMascotLook from;
  final FlameMascotLook to;
  final FlameMascotMotion motion;

  /// 깃발이 새로 솟는 전환(달성이 됨).
  bool get raisesFlag => to.flag > from.flag;

  /// 전체 연출에서 달성이 되면, 깃발이 꽂히는 순간 몸에서 불티가 튄다.
  bool get sparks => motion == FlameMascotMotion.grow && raisesFlag;

  /// 몸통·얼굴·소품이 [to]에 닿는 순간. 달성이 되면 깃발이 꽂히는 순간이다
  /// (달성 햅틱·주간 칸 팝이 이때 온다).
  Duration get settledAt => switch (motion) {
    FlameMascotMotion.gulp => AppMotion.gulp,
    FlameMascotMotion.quiet => AppMotion.quiet,
    FlameMascotMotion.grow =>
      raisesFlag
          ? AppMotion.mascotMorph + AppMotion.flagRise
          : AppMotion.mascotMorph,
  };

  /// 전환 전체 길이(불티가 사라지기까지). 연출 시간표가 이 길이만큼 불꽃이
  /// 구간을 잡는다.
  Duration get duration => sparks ? settledAt + AppMotion.sparks : settledAt;

  /// [t](0~1, 전체 길이 기준)에 [to]에 닿았는지.
  bool settledBy(double t) =>
      t >= 1 || t * duration.inMicroseconds >= settledAt.inMicroseconds;

  /// [t](0~1, 전체 길이 기준)의 불티 진행값. 불티가 없거나 아직이면 0,
  /// 다 사라졌으면 1.
  double sparksAt(double t) {
    if (!sparks) return 0;
    final total = duration.inMicroseconds;
    return ((t.clamp(0.0, 1.0) * total - settledAt.inMicroseconds) /
            AppMotion.sparks.inMicroseconds)
        .clamp(0.0, 1.0);
  }

  /// [t](0~1, 전체 길이 기준)의 장면. [to]에 닿은 뒤로는 [to] 그대로다.
  FlameMascotLook lookAt(double t) {
    final p = t.clamp(0.0, 1.0);
    if (p > 0 && settledBy(p)) return to;
    switch (motion) {
      case FlameMascotMotion.quiet:
        final e = AppMotion.settle.transform(p);
        return FlameMascotLook._mix(
          from,
          to,
          body: e,
          angle: e,
          faceOut: e,
          faceIn: e,
          propOut: e,
          propIn: e,
          flagOut: e,
          flagIn: e,
        );
      case FlameMascotMotion.gulp:
        final e = AppMotion.settle.transform(p);
        return FlameMascotLook._mix(
          from,
          to,
          body: e,
          angle: e,
          faceOut: e,
          faceIn: e,
          propOut: e,
          propIn: e,
          flagOut: e,
          flagIn: e,
          gulp: _gulpScale(p),
        );
      case FlameMascotMotion.grow:
        final total = duration.inMicroseconds;
        double window(Duration start, Duration length) =>
            ((p * total - start.inMicroseconds) / length.inMicroseconds).clamp(
              0.0,
              1.0,
            );
        // 달성에서 벗어나면 깃발부터 내리고 몸통을 바꾼다.
        final bodyStart = to.flag < from.flag
            ? AppMotion.flagLower
            : Duration.zero;
        final bt = window(bodyStart, AppMotion.mascotMorph - bodyStart);
        final faceIn = bodyStart + AppMotion.mascotFaceFade ~/ 2;
        return FlameMascotLook._mix(
          from,
          to,
          body: AppMotion.grow.transform(bt),
          angle: AppMotion.wobble.transform(bt),
          faceOut: AppMotion.fadeOut.transform(
            window(bodyStart, AppMotion.mascotFaceFade),
          ),
          faceIn: AppMotion.fadeIn.transform(
            window(faceIn, AppMotion.mascotFaceFade),
          ),
          propOut: AppMotion.fadeOut.transform(
            window(bodyStart, AppMotion.mascotPropOut),
          ),
          propIn: AppMotion.fadeIn.transform(bt),
          flagOut: AppMotion.fadeOut.transform(
            window(Duration.zero, AppMotion.flagLower),
          ),
          // 몸이 다 큰 뒤 깃대 밑동에서 솟아 꽂힌다.
          flagIn: AppMotion.grow.transform(
            window(AppMotion.mascotMorph, AppMotion.flagRise),
          ),
        );
    }
  }

  // 세로 1 → 눌림 → 늘어남 → 1, 세 구간을 같은 길이로.
  static double _gulpScale(double t) {
    const keys = [1.0, AppMotion.gulpSquash, AppMotion.gulpStretch, 1.0];
    final x = t * (keys.length - 1);
    final i = x.floor().clamp(0, keys.length - 2);
    final f = AppMotion.gulpStep.transform((x - i).clamp(0.0, 1.0));
    return keys[i] + (keys[i + 1] - keys[i]) * f;
  }
}

/// [FlameMascotMorph]의 한 순간. 진행값 0·1 에서는 정지 그림([FlameMascotPainter])을
/// 그대로 그려, 연출 전후로 모양이 달라지지 않는다. 장식이라 읽기 도구에서 뺀다.
class FlameMascotMorphView extends StatelessWidget {
  const FlameMascotMorphView({
    super.key,
    required this.morph,
    required this.progress,
    required this.height,
  });

  final FlameMascotMorph morph;

  /// 0~1(곡선 전). 곡선은 [FlameMascotMorph]가 부분마다 입힌다.
  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final still = progress <= 0
        ? morph.from
        : morph.settledBy(progress)
        ? morph.to
        : null;
    final stillState = still?.state;
    final CustomPainter painter = stillState != null
        ? FlameMascotPainter(
            stillState,
            overPose: still?.overPose ?? FlameOverPose.tilted,
          )
        : FlameMascotLookPainter(morph.lookAt(progress));
    final sparks = morph.sparksAt(progress);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * FlameMascot.aspectRatio, height),
        painter: painter,
        // 불티는 상자 밖으로 넘쳐 그린다(레이아웃 크기는 그대로, 잘리지 않는다).
        foregroundPainter: sparks > 0 && sparks < 1
            ? FlameSparksPainter(sparks)
            : null,
      ),
    );
  }
}

/// 달성 불티 한 점. [angle]은 화면 좌표 기준 도(위가 음수 y)라 모두 위쪽을 향한다.
typedef _Spark = ({double angle, double distance, double radius, bool white});

// 불티가 튀어 나가는 출발점(몸 안쪽, 시안 상자 좌표). 주황 점은 몸과 같은
// 색이라 몸 밖으로 나올 때부터 보인다.
const Offset _sparkOrigin = Offset(60, 46);

// 위쪽 부채꼴 9점. 난수가 아니라 고정 표라 매번 같은 그림이다.
const List<_Spark> _sparks = [
  (angle: -150, distance: 58, radius: 4.2, white: false),
  (angle: -128, distance: 72, radius: 3.2, white: true),
  (angle: -108, distance: 62, radius: 4.6, white: false),
  (angle: -92, distance: 78, radius: 3.4, white: true),
  (angle: -78, distance: 60, radius: 4.0, white: false),
  (angle: -60, distance: 74, radius: 3.2, white: true),
  (angle: -42, distance: 64, radius: 4.4, white: false),
  (angle: -24, distance: 54, radius: 3.4, white: true),
  (angle: -100, distance: 44, radius: 3.0, white: false),
];

/// 달성이 되는 순간 불꽃이 몸에서 위로 튀는 평면 점(불꽃이 색 두 가지만).
/// [FlameMascotPainter]와 같은 상자 좌표로 그리고, 상자 밖으로 넘쳐도 자르지
/// 않는다. 화면 전체 색종이·폭죽은 쓰지 않는다.
class FlameSparksPainter extends CustomPainter {
  FlameSparksPainter(this.progress);

  /// 0(깃발이 꽂히는 순간) ~ 1(다 사라짐).
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0 || p >= 1) return;
    final s = size.height / _boxH;
    canvas.save();
    canvas.translate(size.width / 2 - _bodyCenterX * s, 0);
    canvas.scale(s);
    final spread = AppMotion.sparkSpread.transform(p);
    final fall = AppMotion.sparkFall * p * p;
    final radius = 1 - AppMotion.sparkShrink * p;
    final orange = Paint()..color = AppColors.flameBody;
    final white = Paint()..color = AppColors.flameProp;
    _faded(canvas, 1 - p * p, () {
      for (final spark in _sparks) {
        final a = spark.angle * math.pi / 180;
        canvas.drawCircle(
          _sparkOrigin +
              Offset(math.cos(a), math.sin(a)) * (spark.distance * spread) +
              Offset(0, fall),
          spark.radius * radius,
          spark.white ? white : orange,
        );
      }
    });
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameSparksPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// Zzz 셋이 위로 흩어지는 거리(시안 상자 좌표). 위의 것일수록 멀리 간다.
const List<Offset> _zzzScatter = [
  Offset(3, -12),
  Offset(6, -18),
  Offset(9, -24),
];

// 쿠션 바닥(꺼질 때 이 선으로 내려앉는다), 깃대 밑동, 달력 바닥 가운데.
const double _cushionBottom = 117;
const Offset _flagBase = Offset(111.5, 46);
const Offset _calendarBase = Offset(99, 116);

/// 달력이 사라질 때 이 크기까지 작아진다.
const double _calendarMinScale = 0.8;

// 얼굴·소품이 겹쳐 사라질 때 쓰는 레이어 범위. 넘쳤다 돌아오는 움직임까지 담는다.
const Rect _fadeBounds = Rect.fromLTRB(-_boxW, -_boxH, _boxW * 2, _boxH * 2);

/// 연출 중 나타나고 사라지는 얼굴·소품의 불투명도. 정해 둔 반투명 색이 아니라
/// 움직임이라 레이어 하나를 통째로 이 값으로 덮는다(겹친 칸이 진해지지 않게).
/// saveLayer 는 paint 색의 알파만 쓴다. [bounds]는 지금 좌표계에서 레이어가
/// 덮는 범위다(기본은 136×120 상자 둘레).
void _faded(
  Canvas canvas,
  double opacity,
  VoidCallback draw, {
  Rect bounds = _fadeBounds,
}) {
  final o = opacity.clamp(0.0, 1.0);
  if (o <= 0) return;
  if (o >= 1) {
    draw();
    return;
  }
  canvas.saveLayer(
    bounds,
    Paint()..color = AppColors.flameInk.withAlpha((o * 255).round()),
  );
  draw();
  canvas.restore();
}

/// [_BodyPose]대로 기본 몸통 좌표를 시안 상자 좌표로 옮긴다.
void _applyPose(Canvas canvas, _BodyPose pose) {
  canvas.translate(pose.bottom.dx, pose.bottom.dy);
  if (pose.angle != 0) canvas.rotate(pose.angle);
  canvas.scale(pose.scaleX, pose.scaleY);
  canvas.translate(-_bodyCenterX, -_bodyBottom);
}

/// [home] 몸통에 맞춰 그린 얼굴이 [now] 몸통을 따라가게 한다.
/// (now 변형) · (home 변형)⁻¹ = 이동·회전·배율비·역회전·역이동.
void _follow(Canvas canvas, _BodyPose now, _BodyPose home) {
  if (now == home) return;
  canvas.translate(now.bottom.dx, now.bottom.dy);
  if (now.angle != 0) canvas.rotate(now.angle);
  canvas.scale(now.scaleX / home.scaleX, now.scaleY / home.scaleY);
  if (home.angle != 0) canvas.rotate(-home.angle);
  canvas.translate(-home.bottom.dx, -home.bottom.dy);
}

/// 경로의 좌표만 순서대로(M 다음 C 마다 6개).
List<double> _numbersOf(String d) => RegExp(
  r'-?\d*\.?\d+',
).allMatches(d).map((m) => double.parse(m.group(0)!)).toList();

/// 기본 몸통에 끝점 (70.37, 8)에서 길이 0인 곡선 둘을 넣어 안 3 몸통과 같은
/// 9개로 맞춘 좌표. 기본 4번째 ↔ 안 3 4번째, 길이 0 둘 ↔ 안 3 5·6번째,
/// 기본 5·6·7번째 ↔ 안 3 7·8·9번째로 짝지어 끝이 둘로 갈라지게 한다.
final List<double> _bodyPoints9 = () {
  final n = _numbersOf(_bodyData);
  final tip = n.sublist(24, 26);
  return [
    ...n.sublist(0, 26),
    for (var i = 0; i < 6; i++) ...tip,
    ...n.sublist(26),
  ];
}();

final List<double> _puffedPoints9 = _numbersOf(_puffedBodyData);

/// [puff]만큼 안 3 몸통 쪽으로 옮긴 몸통(시안 상자 좌표).
Path _bodyPathFor(double puff) {
  if (puff == 0) return _body;
  if (puff == 1) return _puffedBody;
  final a = _bodyPoints9;
  final b = _puffedPoints9;
  assert(a.length == b.length);
  double at(int i) => a[i] + (b[i] - a[i]) * puff;
  final path = Path()..moveTo(at(0), at(1));
  for (var i = 2; i + 5 < a.length; i += 6) {
    path.cubicTo(at(i), at(i + 1), at(i + 2), at(i + 3), at(i + 4), at(i + 5));
  }
  return path..close();
}

/// [FlameMascotLook] 한 장면을 그린다. 정지 장면이면 [FlameMascotPainter]와
/// 같은 순서·붓으로 그린다.
class FlameMascotLookPainter extends CustomPainter {
  FlameMascotLookPainter(this.look);

  final FlameMascotLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / _boxH;
    canvas.save();
    canvas.translate(size.width / 2 - _bodyCenterX * s, 0);
    canvas.scale(s);
    final pens = _Pens(s);
    final l = look;

    // 쿠션은 꺼지며 바닥으로 내려앉고, 반쯤 꺼진 뒤부터 사라진다.
    if (l.cushion > 0) {
      _faded(canvas, l.cushion * 2, () {
        canvas.save();
        canvas.translate(0, _cushionBottom);
        canvas.scale(1, l.cushion);
        canvas.translate(0, -_cushionBottom);
        _drawCushion(canvas, pens);
        canvas.restore();
      });
    }

    canvas.save();
    _applyPose(canvas, l._pose);
    canvas.drawPath(_bodyPathFor(l.puff), pens.fill(AppColors.flameBody));
    canvas.restore();

    l._faces.forEach((face, weight) {
      _faded(canvas, weight, () {
        canvas.save();
        _follow(canvas, l._pose, _poseOf(face));
        _drawFace(canvas, face, pens);
        canvas.restore();
      });
    });

    if (l.zzz > 0) {
      _faded(canvas, l.zzz, () => _drawZzz(canvas, pens, scatter: 1 - l.zzz));
    }

    // 깃발은 깃대 밑동을 기준으로 세로로 솟고(넘치면 더 솟았다 꽂힌다) 내려간다.
    if (l.flag > 0) {
      _faded(canvas, l.flag * 3, () {
        canvas.save();
        canvas.translate(_flagBase.dx, _flagBase.dy);
        canvas.scale(1, l.flag);
        canvas.translate(-_flagBase.dx, -_flagBase.dy);
        _drawFlag(canvas, pens);
        canvas.restore();
      });
    }

    if (l.calendar > 0) {
      _faded(canvas, l.calendar, () {
        final k = _calendarMinScale + (1 - _calendarMinScale) * l.calendar;
        canvas.save();
        canvas.translate(_calendarBase.dx, _calendarBase.dy);
        canvas.scale(k);
        canvas.translate(-_calendarBase.dx, -_calendarBase.dy);
        _drawCalendar(canvas, pens);
        canvas.restore();
      });
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameMascotLookPainter oldDelegate) =>
      !identical(oldDelegate.look, look);
}

class FlameMarkPainter extends CustomPainter {
  FlameMarkPainter(this.kind, {this.from, this.t = 1});

  final FlameMarkKind kind;

  /// 바뀌기 전 표시. 있으면 [t](곡선을 거친 진행값, 1을 조금 넘을 수 있다)만큼
  /// [kind] 쪽으로 불꽃 높이·타일 색·빈 점을 옮겨 그린다.
  final FlameMarkKind? from;
  final double t;

  // 28 상자 기준 불꽃 높이(시안 값).
  static double? _flameHeight(FlameMarkKind kind) => switch (kind) {
    FlameMarkKind.big => 18,
    FlameMarkKind.small => 12,
    FlameMarkKind.ember => 7,
    FlameMarkKind.empty || FlameMarkKind.blank => null,
  };

  static bool _lit(FlameMarkKind kind) =>
      kind != FlameMarkKind.empty && kind != FlameMarkKind.blank;

  static Color _tile(FlameMarkKind kind) =>
      _lit(kind) ? AppColors.flameNight : AppColors.flameEmptyTile;

  static const double _emptyDotRadius = 3;

  static double _dot(FlameMarkKind kind) =>
      kind == FlameMarkKind.empty ? _emptyDotRadius : 0;

  void _drawFlame(Canvas canvas, double h) => canvas.drawPath(
    _scaledBody(h / _bodyHeight, Offset(14, 14 + h / 2)),
    Paint()..color = AppColors.flameBody,
  );

  void _drawDot(Canvas canvas, double r) => canvas.drawCircle(
    const Offset(14, 14),
    r,
    Paint()..color = AppColors.flameEmptyDot,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 28;
    canvas.save();
    canvas.translate((size.width - 28 * s) / 2, (size.height - 28 * s) / 2);
    canvas.scale(s);
    final from = this.from;
    if (from == null) {
      canvas.drawCircle(const Offset(14, 14), 14, Paint()..color = _tile(kind));
      final h = _flameHeight(kind);
      if (h != null) {
        _drawFlame(canvas, h);
      } else if (kind == FlameMarkKind.empty) {
        _drawDot(canvas, _emptyDotRadius);
      }
    } else {
      // 같은 path 를 줄인 불꽃 높이와 평면 타일 색만 옮긴다.
      final c = t.clamp(0.0, 1.0);
      canvas.drawCircle(
        const Offset(14, 14),
        14,
        Paint()..color = Color.lerp(_tile(from), _tile(kind), c)!,
      );
      final h0 = _flameHeight(from) ?? 0;
      final h = h0 + ((_flameHeight(kind) ?? 0) - h0) * t;
      if (h > 0) _drawFlame(canvas, h);
      final r = _dot(from) + (_dot(kind) - _dot(from)) * c;
      if (r > 0) _drawDot(canvas, r);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlameMarkPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.from != from ||
      oldDelegate.t != t;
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
