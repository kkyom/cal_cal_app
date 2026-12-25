import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// 크기 고정 불꽃이의 몸통을 Figma 25절('불꽃이 · 크기 고정' 361:951) 레이어 좌표와
// 맞대 본다. 얼굴·손·소품은 47절(626:3907) 그림이다. 좌표는 모두 136×120 시안 상자 기준이다.

/// 4배로 그려 픽셀로 잰다(시안 1 = 4px).
const int _k = 4;

/// 그림은 몸통 가운데(x 60)를 폭 가운데(68)에 두므로 픽셀은 x 가 8 밀려 있다.
/// 그래서 시안 상자 오른쪽 끝(136)은 위젯 상자 밖 144 에 온다.
const double _shiftX = 8;

/// 그린 그림의 픽셀(RGBA, 곱하지 않은 알파).
class _Pixels {
  _Pixels(this.data);

  final ByteData data;

  /// 위젯 상자(136)보다 넓게 찍어 상자 밖으로 나간 소품도 잰다.
  static const int width = 160 * _k;
  static const int height = 120 * _k;

  Color at(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  }

  /// 시안 좌표 한 점의 색.
  Color atBox(double x, double y) =>
      at(((x + _shiftX) * _k).floor(), (y * _k).floor());

  /// [hit]인 픽셀을 감싼 네모(시안 좌표). 없으면 null.
  Rect? bounds(bool Function(Color c) hit) {
    var minX = width, minY = height, maxX = -1, maxY = -1;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!hit(at(x, y))) continue;
        minX = math.min(minX, x);
        maxX = math.max(maxX, x);
        minY = math.min(minY, y);
        maxY = math.max(maxY, y);
      }
    }
    if (maxX < 0) return null;
    return Rect.fromLTRB(
      minX / _k - _shiftX,
      minY / _k,
      (maxX + 1) / _k - _shiftX,
      (maxY + 1) / _k,
    );
  }
}

/// 위젯 크기(136×120의 4배)로 그리고, 넓은 이미지로 찍는다.
Future<_Pixels> _paint(void Function(Canvas canvas, Size size) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder), const Size(136.0 * _k, 120.0 * _k));
  final image = await recorder.endRecording().toImage(
    _Pixels.width,
    _Pixels.height,
  );
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  image.dispose();
  return _Pixels(data!);
}

Future<_Pixels> _fixed(
  FlameState state, {
  bool onLight = false,
  FlameOverPose overPose = FlameOverPose.tilted,
}) => _paint(
  FlameMascotPainter(
    state,
    overPose: overPose,
    onLightSurface: onLight,
    fixedBodySize: true,
  ).paint,
);

bool _near(Color a, Color b) =>
    (a.r - b.r).abs() < 0.12 &&
    (a.g - b.g).abs() < 0.12 &&
    (a.b - b.b).abs() < 0.12;

/// 반 이상 칠해진 픽셀(가장자리 흐림을 빼고 잰다).
bool _opaque(Color c) => c.a >= 0.5;

bool _isBody(Color c) => _opaque(c) && _near(c, AppColors.flameBody);

/// 시안 '몸통·얼굴' 레이어의 몸통(0.80배, 73.28×86.4, 361:860 등). 왼쪽 위가 (0, 0).
const String _figmaBody =
    'M36.64 86.4C15.9067 86.4 0 72.92 0 54.6C0 42.16 5.88 33.8667 14.52 26.96'
    'C15.2133 34.56 18.6667 39.0533 24.2 40.7867C23.5067 26.2667 30.08 12.44 '
    '44.9333 0C44.24 12.44 52.5333 20.04 62.2133 29.0267C69.4667 35.9467 73.28 '
    '44.24 73.28 54.6C73.28 72.92 57.3733 86.4 36.64 86.4Z';

/// 시안 넘음 '몸통·얼굴'의 Tilt(66.087×93.0435, 361:923 안). 왼쪽 위가 (0, 0).
const String _figmaTilt =
    'M33.0435 93.0435C14.3374 93.0435 0 78.5288 0 58.8077C0 45.4074 5.30202 '
    '36.4739 13.0903 29.0293C13.7178 37.2136 16.8315 42.055 21.8198 43.9185'
    'C21.2002 28.2895 27.1218 13.4003 40.5259 0C39.8984 13.4003 47.3809 '
    '21.5847 56.1104 31.258C62.6595 38.7026 66.087 47.6361 66.087 58.8077'
    'C66.087 78.5288 51.7496 93.0435 33.0435 93.0435Z';

/// 넘음 Tilt 를 -12° 돌린 상자(361:923)는 (16.27, 11.25)에서 83.988×104.751 이고,
/// Tilt 는 그 가운데를 축으로 돈다.
const Offset _tiltCenter = Offset(16.27 + 83.988 / 2, 11.25 + 104.751 / 2);

/// 시안 레이어를 그대로 시안 상자에 그린다(같은 4배·같은 가로 밀림).
Future<_Pixels> _figma(FlameState state) => _paint((canvas, size) {
  canvas.scale(_k.toDouble());
  canvas.translate(_shiftX, 0);
  final fill = Paint()..color = AppColors.flameBody;
  if (state == FlameState.over) {
    canvas.translate(_tiltCenter.dx, _tiltCenter.dy);
    canvas.rotate(-12 * math.pi / 180);
    canvas.translate(-66.087 / 2, -93.0435 / 2);
    canvas.drawPath(parseSvgPath(_figmaTilt), fill);
    return;
  }
  // 기록 전 레이어 361:848 은 (23.37, 20.6), 나머지는 (23.36, 29.6)에 있다.
  final top = state == FlameState.beforeRecord ? 20.6 : 29.6;
  canvas.translate(60 - 73.28 / 2, top);
  canvas.drawPath(parseSvgPath(_figmaBody), fill);
});

void main() {
  group('크기 고정 불꽃이(Figma 25절 361:951)', () {
    test('몸통은 여섯 상태 모두 시안 레이어와 같은 자리·크기다', () async {
      for (final state in FlameState.values) {
        final ours = await _fixed(state);
        final figma = await _figma(state);
        // 시안 레이어는 몸통만 칠했으므로, 몸통 위의 얼굴(잉크·볼터치)은
        // 몸통으로 친다. 몸통 밖의 몸통색은 손이라 세지 않는다.
        var bodyPixels = 0, mismatch = 0;
        for (var y = 0; y < _Pixels.height; y++) {
          for (var x = 0; x < _Pixels.width; x++) {
            final c = ours.at(x, y);
            final figmaBody = _isBody(figma.at(x, y));
            if (figmaBody) bodyPixels++;
            final filled =
                _isBody(c) ||
                (_opaque(c) &&
                    (_near(c, AppColors.flameInk) ||
                        _near(c, AppColors.flameBlush)));
            if (figmaBody && !filled) mismatch++;
          }
        }
        expect(bodyPixels, greaterThan(50000), reason: '$state');
        // 테두리 흐림 차이만 남는다(몸통이 0.25 만 밀려도 1.5% 넘게 어긋난다).
        expect(mismatch / bodyPixels, lessThan(0.01), reason: '$state');
        final b = ours.bounds(_isBody)!;
        final f = figma.bounds(_isBody)!;
        expect(b.top, closeTo(f.top, 0.26), reason: '$state top');
        // 손이 몸통 옆으로 나온 상태는 좌우를 재지 않는다.
        if (const {FlameState.beforeRecord, FlameState.over}.contains(state)) {
          expect(b.left, closeTo(f.left, 0.26), reason: '$state left');
          expect(b.right, closeTo(f.right, 0.26), reason: '$state right');
        }
        expect(b.bottom, closeTo(f.bottom, 0.26), reason: '$state bottom');
      }
    });

    test('몸통 바닥: 기록 전은 베개 위 107, 나머지는 116', () async {
      for (final state in FlameState.values) {
        if (state == FlameState.over) continue;
        final b = (await _fixed(state)).bounds(_isBody)!;
        expect(
          b.bottom,
          closeTo(state == FlameState.beforeRecord ? 107 : 116, 0.26),
          reason: '$state',
        );
        expect(b.height, closeTo(86.4, 0.3), reason: '$state');
      }
    });

    test('소품까지 모두 136×120 상자 안에 들고, 손과 소품은 정한 자리에 있다', () async {
      // 4배로 그려 잰 값(손과 소품까지 합친 범위).
      final expected = {
        // 베개 왼쪽 아래 ~ 큰 Z 오른쪽 위.
        FlameState.beforeRecord: const Rect.fromLTRB(9, 0.25, 134.25, 119.25),
        // 왼손 ~ 오른손에 든 성냥 머리.
        FlameState.started: const Rect.fromLTRB(11, 29.75, 121.25, 116),
        // 벌린 두 손.
        FlameState.growing: const Rect.fromLTRB(13, 29.75, 107, 116),
        // 왼손 ~ 깃발.
        FlameState.reached: const Rect.fromLTRB(14.25, 24.75, 121.5, 116),
        // 손 흔드는 선 ~ 달력.
        FlameState.missedYesterday: const Rect.fromLTRB(2, 29.75, 135, 117.5),
      };
      for (final MapEntry(key: state, value: want) in expected.entries) {
        final b = (await _fixed(state)).bounds(_opaque)!;
        expect(b.left, closeTo(want.left, 0.3), reason: '$state left');
        expect(b.top, closeTo(want.top, 0.3), reason: '$state top');
        expect(b.right, closeTo(want.right, 0.3), reason: '$state right');
        expect(b.bottom, closeTo(want.bottom, 0.3), reason: '$state bottom');
      }
      // 시안 상자(0~136 × 0~120) 안에 든다. 위젯 상자는 몸통 가운데에 맞춰
      // 8 왼쪽에 있으므로, 달력은 위젯 상자 오른쪽으로 7 나간다.
      for (final state in FlameState.values) {
        for (final onLight in [false, true]) {
          final b = (await _fixed(state, onLight: onLight)).bounds(_opaque)!;
          expect(b.left, greaterThanOrEqualTo(0), reason: '$state');
          expect(b.top, greaterThanOrEqualTo(0), reason: '$state');
          expect(b.right, lessThanOrEqualTo(136), reason: '$state');
          expect(b.bottom, lessThanOrEqualTo(120), reason: '$state');
        }
      }
    });

    test('얼굴도 몸통과 함께 옮겨지고 선 굵기도 함께 바뀐다', () async {
      // 기록 전 왼눈: 가운데 (47.9, 78.5)인 가로선, 굵기 3.6.
      final before = await _fixed(FlameState.beforeRecord);
      expect(before.atBox(47.9, 78.5), AppColors.flameInk);
      expect(before.atBox(47.9, 78.5 - 1.4), AppColors.flameInk);
      expect(before.atBox(47.9, 78.5 + 1.4), AppColors.flameInk);
      expect(before.atBox(47.9, 78.5 - 2.4), AppColors.flameBody);
      expect(before.atBox(47.9, 78.5 + 2.4), AppColors.flameBody);
      // 기록 시작·자라는 중·어제 없음 왼눈 안쪽.
      for (final state in [
        FlameState.started,
        FlameState.growing,
        FlameState.missedYesterday,
      ]) {
        expect(
          (await _fixed(state)).atBox(48.8, 86),
          AppColors.flameInk,
          reason: '$state',
        );
      }
      // 넘음 왼눈(Tilt 안 (25.22, 65.22))을 시안 상자로 옮긴 자리.
      const angle = -12 * math.pi / 180;
      const local = Offset(25.2172 - 66.087 / 2, 65.2174 - 93.0435 / 2);
      final eye =
          _tiltCenter +
          Offset(
            local.dx * math.cos(angle) - local.dy * math.sin(angle),
            local.dx * math.sin(angle) + local.dy * math.cos(angle),
          );
      expect(
        (await _fixed(FlameState.over)).atBox(eye.dx, eye.dy),
        AppColors.flameInk,
      );
    });

    test('어두운 바탕은 흰 소품, 밝은 바탕은 잉크 소품(흰 칸·흰 종이는 그대로)', () async {
      Future<Color> sample(
        FlameState s,
        Offset at, {
        required bool light,
      }) async => (await _fixed(s, onLight: light)).atBox(at.dx, at.dy);

      // 큰 Z 윗줄 가운데.
      const zzz = Offset(126, 2);
      // 깃발과 손 사이의 깃대.
      const pole = Offset(101.6, 55.2);
      // 깃발 첫 칸(흰 칸).
      const whiteCell = Offset(104, 30.56);
      // 달력 종이 오른쪽 테두리 가운데, 불꽃 옆 흰 종이.
      const paperEdge = Offset(132, 104.7);
      const paperMiddle = Offset(126.4, 104.1);

      for (final (state, at) in [
        (FlameState.beforeRecord, zzz),
        (FlameState.reached, pole),
        (FlameState.missedYesterday, paperEdge),
      ]) {
        expect(
          await sample(state, at, light: false),
          AppColors.flameProp,
          reason: '$state 어두움',
        );
        expect(
          await sample(state, at, light: true),
          AppColors.flameInk,
          reason: '$state 밝음',
        );
      }
      for (final light in [false, true]) {
        expect(
          await sample(FlameState.reached, whiteCell, light: light),
          AppColors.flameProp,
        );
        expect(
          await sample(FlameState.missedYesterday, paperMiddle, light: light),
          AppColors.flameProp,
        );
      }
    });

    test('자라는 중은 원래 그림 그대로다', () async {
      final fixed = await _fixed(FlameState.growing);
      final plain = await _paint(FlameMascotPainter(FlameState.growing).paint);
      expect(fixed.data.buffer.asUint8List(), plain.data.buffer.asUint8List());
    });

    test('넘음은 넘음 모양과 상관없이 안 2 하나로 그린다', () async {
      final tilted = await _fixed(FlameState.over);
      for (final pose in FlameOverPose.values) {
        final other = await _fixed(FlameState.over, overPose: pose);
        expect(
          other.data.buffer.asUint8List(),
          tilted.data.buffer.asUint8List(),
          reason: '$pose',
        );
      }
    });

    test('크기 고정을 끄면 달성은 원래대로 1.0배이고, 켜고 끄면 다시 그린다', () async {
      final reached = await _paint(
        FlameMascotPainter(FlameState.reached).paint,
      );
      // 달성 몸통은 1.0배(108 높이)다.
      expect(reached.bounds(_isBody)!.height, closeTo(108, 0.3));
      expect(
        FlameMascotPainter(
          FlameState.reached,
          fixedBodySize: true,
        ).shouldRepaint(FlameMascotPainter(FlameState.reached)),
        isTrue,
      );
    });

    test('크기 고정을 꺼도 밝은 바탕이면 깃발 틀·달력 테두리가 잉크색이다', () async {
      Future<Color> sample(
        FlameState s,
        Offset at, {
        required bool light,
      }) async => (await _paint(
        FlameMascotPainter(s, onLightSurface: light).paint,
      )).atBox(at.dx, at.dy);

      // 원래 그림의 깃대와 첫 칸(흰 칸), 달력 종이 오른쪽 테두리와 불꽃 옆.
      const pole = Offset(112, 50);
      const whiteCell = Offset(115, 9.2);
      const paperEdge = Offset(117.27, 105.75);
      const paperMiddle = Offset(112.19, 105.2);

      for (final (state, at) in [
        (FlameState.reached, pole),
        (FlameState.missedYesterday, paperEdge),
      ]) {
        expect(
          await sample(state, at, light: false),
          AppColors.flameProp,
          reason: '$state 어두움',
        );
        expect(
          await sample(state, at, light: true),
          AppColors.flameInk,
          reason: '$state 밝음',
        );
      }
      for (final light in [false, true]) {
        expect(
          await sample(FlameState.reached, whiteCell, light: light),
          AppColors.flameProp,
        );
        expect(
          await sample(FlameState.missedYesterday, paperMiddle, light: light),
          AppColors.flameProp,
        );
      }
    });

    testWidgets('위젯은 6상태 × 두 바탕 × 여러 크기를 예외 없이, 비율 그대로 그린다', (tester) async {
      for (final h in const [16.0, 40.0, 70.0, 300.0]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: Wrap(
                children: [
                  for (final light in [false, true])
                    for (final s in FlameState.values)
                      FlameMascot(
                        state: s,
                        height: h,
                        onLightSurface: light,
                        fixedBodySize: true,
                      ),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final painters = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((c) => c.painter)
            .whereType<FlameMascotPainter>();
        expect(painters, hasLength(12));
        expect(painters.every((p) => p.fixedBodySize), isTrue);
        for (final e in find.byType(FlameMascot).evaluate()) {
          final size = tester.getSize(find.byWidget(e.widget));
          expect(size.height, closeTo(h, 0.01));
          expect(size.width / size.height, closeTo(136 / 120, 0.001));
        }
      }
    });
  });
}
