import 'dart:ui' as ui;

import 'package:cal_cal_app/record_share_christmas.dart';
import 'package:cal_cal_app/record_share_drawing.dart';
import 'package:cal_cal_app/record_share_scenes.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/record_share_winter.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 공유 이미지 크리스마스 꾸밈 그림: SVG 경로 읽기, 카드 둘레 전구 줄, 카드 모서리
/// 잎 다발, 눈밭 장면, 고르기 칸 가랜드.

/// [painter]를 [size]로 그려 칠해진 점(알파 > 0)의 경계 상자, 칠한 칸 수, 칸마다
/// 칠했는지 묻는 함수를 돌려준다.
Future<(Rect, int, bool Function(int x, int y))> _ink(
  CustomPainter painter,
  Size size,
) async {
  final w = size.width.ceil(), h = size.height.ceil();
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(w, h);
  final data = (await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  image.dispose();
  var bounds = Rect.zero;
  var count = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (data.getUint8((y * w + x) * 4 + 3) == 0) continue;
      final px = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
      bounds = count == 0 ? px : bounds.expandToInclude(px);
      count++;
    }
  }
  return (
    bounds,
    count,
    (int x, int y) => data.getUint8((y * w + x) * 4 + 3) > 0,
  );
}

/// 둘레 전구 줄을 카드 바깥 여유까지 담아 그리는 페인터.
class _Padded extends CustomPainter {
  _Padded(this.inner, this.card);

  final CustomPainter inner;
  final Size card;
  static const double pad = 20;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(pad, pad);
    inner.paint(canvas, card);
  }

  @override
  bool shouldRepaint(_Padded oldDelegate) => true;
}

/// 붓질 함수 하나를 그리는 페인터.
class _Paint extends CustomPainter {
  _Paint(this.draw);

  final void Function(Canvas canvas) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas);

  @override
  bool shouldRepaint(_Paint oldDelegate) => true;
}

void main() {
  group('parseSvgPath', () {
    test('M·L·H·V·Z 로 닫힌 네모를 그린다(M 뒤 좌표 쌍은 선)', () {
      final path = parseSvgPath('M10 20 30 20V50H10Z');
      expect(path.getBounds(), const Rect.fromLTRB(10, 20, 30, 50));
      expect(path.contains(const Offset(20, 35)), isTrue);
      expect(path.contains(const Offset(35, 35)), isFalse);
    });

    test('C 는 세 점 곡선이다', () {
      final path = parseSvgPath('M0 0C0 -10 10 -10 10 0Z');
      // 곡선 꼭대기(t=0.5)는 -7.5: 그 바로 아래는 안, 바로 위는 밖이다.
      expect(path.contains(const Offset(5, -7.3)), isTrue);
      expect(path.contains(const Offset(5, -7.7)), isFalse);
      expect(path.contains(const Offset(5, 0.5)), isFalse);
    });

    test('음수·소수점으로 시작하는 수(.5-.5)도 읽는다', () {
      final path = parseSvgPath('M.5-.5H10V-2.5Z');
      expect(path.getBounds(), const Rect.fromLTRB(0.5, -2.5, 10, -0.5));
    });

    test('Z 로 닫으면 현재 위치가 조각 시작점으로 돌아간다', () {
      // 닫은 뒤 H 는 시작점(0, 0)의 높이에서 가로로 긋는다(닫기 전 마지막 점
      // (10, 10)의 높이가 아니다).
      final last = parseSvgPath('M0 0H10V10ZH20').computeMetrics().last;
      expect(
        last.getTangentForOffset(last.length)!.position,
        const Offset(20, 0),
      );
    });

    test('여러 조각을 이어 붙인 경로도 하나로 읽는다', () {
      final path = parseSvgPath(
        'M0 0H10V10H0Z'
        'M20 0H30V10H20Z',
      );
      expect(path.contains(const Offset(5, 5)), isTrue);
      expect(path.contains(const Offset(25, 5)), isTrue);
      expect(path.contains(const Offset(15, 5)), isFalse);
    });

    test('지원하지 않는 명령(상대 좌표 소문자 포함)은 잘못 그리지 않고 오류를 낸다', () {
      for (final d in ['M0 0l10 10', 'M0 0Q1 1 2 2', 'M0 0A1 1 0 0 1 2 2']) {
        expect(() => parseSvgPath(d), throwsFormatException, reason: d);
      }
    });
  });

  group('카드 둘레 전구 줄', () {
    // 시안 카드(Figma 바-1 353:1705). 앱 달력의 5주(높이 322)와 6주(364) 사이다.
    const draft = Size(268.63, 342.07);
    const radius = 20.66;

    test('시안 카드 둘레에는 Figma 처럼 전구 40개, 낮은 카드는 간격을 지켜 줄인다', () {
      expect(RecordShareBulbStringPainter.bulbCount(draft, radius), 40);
      final shorter = RecordShareBulbStringPainter.bulbCount(
        const Size(268.63, 290),
        radius,
      );
      expect(shorter, lessThan(40));
      // 둘레가 52 줄면 전구도 52 / 29.65 ≈ 2개 가까이 준다.
      expect(shorter, inInclusiveRange(36, 38));
      // 아주 작아도 네 귀퉁이 몫은 남는다.
      expect(RecordShareBulbStringPainter.bulbCount(const Size(10, 10), 5), 4);
    });

    test('카드 바깥 reach(약 14)까지만 그리고 카드 안쪽은 비운다', () async {
      const painter = RecordShareBulbStringPainter(radius: radius);
      final canvasSize = Size(
        draft.width + _Padded.pad * 2,
        draft.height + _Padded.pad * 2,
      );
      final (bounds, count, painted) = await _ink(
        _Padded(painter, draft),
        canvasSize,
      );
      expect(count, greaterThan(0));
      expect(RecordShareBulbStringPainter.reach, moreOrLessEquals(14));
      final card = Offset(_Padded.pad, _Padded.pad) & draft;
      final outer = card.inflate(RecordShareBulbStringPainter.reach + 1);
      expect(outer.contains(bounds.topLeft), isTrue, reason: '$bounds');
      expect(
        outer.contains(bounds.bottomRight - const Offset(1, 1)),
        isTrue,
        reason: '$bounds',
      );
      // 전구가 위·아래·양옆으로 고루 나가 있다.
      expect(bounds.top, lessThan(card.top - 10));
      expect(bounds.bottom, greaterThan(card.bottom + 10));
      expect(bounds.left, lessThan(card.left - 10));
      expect(bounds.right, greaterThan(card.right + 10));
      // 카드 안쪽(가장자리에서 1 안으로 들어온 곳)은 칠하지 않는다.
      final inner = card.deflate(1);
      for (var y = inner.top.ceil(); y < inner.bottom.floor(); y += 3) {
        for (var x = inner.left.ceil(); x < inner.right.floor(); x += 3) {
          final p = Offset(x + 0.5, y + 0.5);
          // 둥근 모서리 바깥 자리는 뺀다.
          if (!(RRect.fromRectAndRadius(
            inner,
            const Radius.circular(radius - 1),
          )).contains(p)) {
            continue;
          }
          expect(painted(x, y), isFalse, reason: '$p');
        }
      }
    });
  });

  group('크리스마스 장면', () {
    final green = RecordSharePalette.winterGreen.winter!;
    final burgundy = RecordSharePalette.winterBurgundy.winter!;

    test('모서리 잎 다발은 카드 높이와 상관없이 오른쪽 위에 붙고 머리 글자를 비켜 간다', () async {
      for (final height in [290.0, 342.0, 364.0]) {
        final card = Size(268.63, height);
        final (bounds, count, _) = await _ink(
          _Padded(RecordShareCornerSprigPainter(green), card),
          Size(card.width + _Padded.pad * 2, card.height + _Padded.pad * 2),
        );
        expect(count, greaterThan(0));
        final ink = bounds.shift(const Offset(-_Padded.pad, -_Padded.pad));
        // 카드 밖으로는 전구 줄(14)보다 덜 나간다.
        expect(ink.top, greaterThan(-14), reason: '$height');
        expect(ink.right, lessThan(card.width + 14), reason: '$height');
        // 달 이름·기록한 날은 카드 왼쪽 약 140까지, 요일 줄은 위에서 60쯤부터다.
        expect(ink.left, greaterThan(200), reason: '$height');
        expect(ink.bottom, lessThan(56), reason: '$height');
      }
    });

    test('눈밭 주인공은 이미지 안에 들고 앱 이름 자리(가운데)를 비운다', () async {
      for (final colors in [green, burgundy]) {
        for (final (story, size, top, nameBottom) in [
          (true, const Size(360, 640), 533.0, 562),
          (false, const Size(360, 450), 379.0, 413),
        ]) {
          final reason = '${colors.scene.name} $story';
          final (bounds, count, painted) = await _ink(
            _Paint((canvas) {
              paintShareWinterTrees(canvas, colors, story: story);
              paintShareWinterFigures(canvas, colors, story: story);
              paintShareWinterForeground(canvas, colors, story: story);
            }),
            size,
          );
          expect(count, greaterThan(0), reason: reason);
          // 6주 달의 달력 카드(스토리용)와 모서리 전구(게시물용 약 372)보다 아래다.
          expect(bounds.top, greaterThanOrEqualTo(top), reason: reason);
          // 앱 이름(폭 136, 가운데)이 가장 낮게 놓이는 6주 달의 글자 아래끝까지.
          for (var y = top.ceil(); y < nameBottom; y++) {
            for (var x = 112; x < 248; x++) {
              if (!painted(x, y)) continue;
              fail('$reason: 앱 이름 자리 ($x, $y)를 칠했다');
            }
          }
        }
      }
    });

    test('눈밭 주인공은 이미지 가장자리에 잘리지 않는다', () async {
      // 뒤 나무는 일부러 옆으로 걸치므로 뺀다. 여유를 둔 판에 그려 넘친 곳을 본다.
      const pad = 40.0;
      for (final colors in [green, burgundy]) {
        for (final (story, size) in [
          (true, const Size(360, 640)),
          (false, const Size(360, 450)),
        ]) {
          final (bounds, _, _) = await _ink(
            _Paint((canvas) {
              canvas.translate(pad, pad);
              paintShareWinterFigures(canvas, colors, story: story);
              paintShareWinterForeground(canvas, colors, story: story);
            }),
            Size(size.width + pad * 2, size.height + pad * 2),
          );
          final ink = bounds.shift(const Offset(-pad, -pad));
          final reason = '${colors.scene.name} $story $ink';
          expect(ink.left, greaterThan(0), reason: reason);
          expect(ink.right, lessThan(size.width), reason: reason);
          expect(ink.bottom, lessThan(size.height), reason: reason);
        }
      }
    });

    test('두 바탕의 장면이 다르다', () {
      expect(green.scene, RecordShareWinterScene.deerAndTree);
      expect(burgundy.scene, RecordShareWinterScene.gingerbread);
    });
  });

  test('고르기 칸 가랜드는 원 안에만 그리고 바탕마다 열매 색이 다르다', () async {
    const size = Size.square(AppSizes.sharePickerSwatch);
    for (final palette in [
      RecordSharePalette.winterGreen,
      RecordSharePalette.winterBurgundy,
    ]) {
      final painter = RecordShareGarlandSwatchPainter(palette.winter!);
      final (_, count, painted) = await _ink(painter, size);
      expect(count, greaterThan(0));
      // 가운데 열매 둘과 양옆 전구, 아래 눈송이.
      for (final (x, y) in [(15, 17), (20, 17), (7, 13), (28, 13), (18, 30)]) {
        expect(painted(x, y), isTrue, reason: '${palette.label} ($x, $y)');
      }
      // 원 밖 네 귀퉁이와 가랜드 위 빈자리는 비운다.
      for (final (x, y) in [(1, 1), (34, 1), (1, 34), (34, 34), (18, 3)]) {
        expect(painted(x, y), isFalse, reason: '${palette.label} ($x, $y)');
      }
    }
    expect(
      RecordShareGarlandSwatchPainter(
        RecordSharePalette.winterGreen.winter!,
      ).shouldRepaint(
        RecordShareGarlandSwatchPainter(
          RecordSharePalette.winterBurgundy.winter!,
        ),
      ),
      isTrue,
    );
  });
}
