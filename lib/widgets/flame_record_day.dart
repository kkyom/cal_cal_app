part of 'flame_mascot.dart';

// 도감 '기록한 날' 뱃지 그림(Figma 43절 589:2980, 시안 좌표 그대로).
//
// 모닥불이 단계마다 하나씩 는다: 7일 잔가지 → 15일 장작 둘 → 30일 장작 셋 →
// 60일 돌 화덕 → 100일 마시멜로와 불티 → 365일 열두 달 고리. 날 수는 뱃지 아래에
// 걸친 숫자 띠가 말한다. 좌표는 불꽃이 상자(136×120)와 같고, 뱃지 원은 그 좌표로
// 가운데 (60, 60), 반지름 109다.

/// 기록한 날 뱃지의 단계.
enum _RecordDayStage {
  twigs(bodyScale: 0.82, bodyBottom: 102),
  logs(bodyScale: 0.92, bodyBottom: 101),
  campfire(bodyScale: 1, bodyBottom: 99),
  hearth(bodyScale: 1, bodyBottom: 99),
  marshmallow(bodyScale: 1, bodyBottom: 99),
  year(bodyScale: 1, bodyBottom: 99);

  const _RecordDayStage({required this.bodyScale, required this.bodyBottom});

  /// 완성한 불꽃이(높이 108)에 대한 몸통 비율과 몸통 바닥의 자리. 못 모은 실루엣도
  /// 같은 값을 쓴다(테 안쪽 타일에 맞춰 전체가 조금 작을 뿐 비율은 같다).
  final double bodyScale;
  final double bodyBottom;

  static _RecordDayStage of(int days) => switch (days) {
    >= 365 => year,
    >= 100 => marshmallow,
    >= 60 => hearth,
    >= 30 => campfire,
    >= 15 => logs,
    _ => twigs,
  };

  /// 숫자 띠의 면과 숫자 색. 숫자는 띠와 같은 계열의 진한 색이고, 대비는 모두
  /// 4.5:1을 넘는다.
  (Color, Color) get bandColors => switch (this) {
    twigs || logs => (AppColors.flameBody, AppColors.flameInk),
    campfire => (AppColors.flameBandBronze, AppColors.onFlameBandBronze),
    hearth => (AppColors.flameCushion, AppColors.onFlameBandSilver),
    marshmallow => (AppColors.flameBandGold, AppColors.onFlameBandGold),
    year => (AppColors.flameProp, AppColors.onFlameBandYear),
  };
}

/// 이 그림의 선. [_Pens.line]의 화면 하한(1.6px)을 쓰지 않는다. 도감 크기(72)에서
/// 나뭇결과 나이테가 시안의 2.7배로 굵어져 장작을 덮기 때문이다.
Paint _recordDayLine(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..isAntiAlias = true;

void _drawRecordDay(Canvas canvas, _RecordDayStage stage, _Pens p) {
  switch (stage) {
    case _RecordDayStage.marshmallow:
      final spark = p.fill(AppColors.flameBandGold);
      for (final (at, radius) in _recordDaySparks) {
        canvas.drawCircle(at, radius, spark);
      }
    case _RecordDayStage.year:
      _drawYearRing(canvas, p);
    case _:
      break;
  }
  _drawRecordDayFlame(canvas, stage, p);
  switch (stage) {
    case _RecordDayStage.twigs:
      _drawTwigs(canvas);
    case _RecordDayStage.logs:
      _drawCrossedLogs(
        canvas,
        p,
        top: 98,
        back: AppColors.flameBark,
        backGrain: AppColors.flameBarkDeep,
        front: AppColors.flameWood,
        frontGrain: AppColors.flameWoodGrain,
      );
      _drawLogHand(canvas, p, const Offset(23, 92), -18);
      _drawLogHand(canvas, p, const Offset(97, 92), 18);
    case _RecordDayStage.campfire:
      _drawLogPile(canvas, p);
      _drawLogHand(canvas, p, _pileHandLeft, -18);
      _drawLogHand(canvas, p, _pileHandRight, 18);
    case _RecordDayStage.hearth:
      _drawHearth(canvas, p);
      _drawLogHand(canvas, p, _pileHandLeft, -18);
      _drawLogHand(canvas, p, _pileHandRight, 18);
    case _RecordDayStage.marshmallow || _RecordDayStage.year:
      _drawHearth(canvas, p);
      _drawMarshmallow(canvas, p);
      _drawLogHand(canvas, p, _pileHandLeft, -18);
      _drawLogHand(canvas, p, _pileHandRight, -32);
  }
}

/// 몸통과 얼굴. 얼굴 자리는 자라는 중(0.80배)에서 잰 값이라 몸통 비율에 맞춰
/// 바닥 가운데를 기준으로 키운다.
void _drawRecordDayFlame(Canvas canvas, _RecordDayStage stage, _Pens p) {
  canvas.save();
  canvas.translate(_bodyCenterX, stage.bodyBottom);
  canvas.scale(stage.bodyScale);
  canvas.drawPath(_scaledBody(1, Offset.zero), p.fill(AppColors.flameBody));
  canvas.scale(1 / _fixedBodyScale);
  final blush = p.fill(AppColors.flameBlush);
  for (final side in const [-1, 1]) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(side * 21.5, -24.6), width: 10, height: 7),
      blush,
    );
    canvas.drawCircle(Offset(side * 11, -29.5), 4.8, p.ink);
  }
  canvas.drawPath(_recordDayMouth, _recordDayLine(AppColors.flameInk, 3.1));
  canvas.restore();
}

final Path _recordDayMouth = parseSvgPath(
  'M-4.6 -19.8C-1.6 -16.8 1.6 -16.8 4.6 -19.8',
);

void _drawTwigs(Canvas canvas) {
  for (final (color, from, to, branchFrom, branchTo) in const [
    (
      AppColors.flameBark,
      Offset(26, 98),
      Offset(94, 113),
      Offset(38, 100.6),
      Offset(32, 90),
    ),
    (
      AppColors.flameWood,
      Offset(26, 113),
      Offset(94, 98),
      Offset(80, 101),
      Offset(87, 90),
    ),
  ]) {
    canvas.drawLine(from, to, _recordDayLine(color, 7));
    canvas.drawLine(branchFrom, branchTo, _recordDayLine(color, 5));
  }
}

const double _logGrainWidth = 1.8;

/// 엇갈린 장작 둘. [top]은 위로 올라간 끝의 가운데 높이다. 낮은 쪽 끝에 나이테가
/// 보인다.
void _drawCrossedLogs(
  Canvas canvas,
  _Pens p, {
  required double top,
  required Color back,
  required Color backGrain,
  required Color front,
  required Color frontGrain,
}) {
  final low = top + 14;
  canvas.drawLine(Offset(22, top), Offset(98, low), _recordDayLine(back, 16));
  canvas.drawLine(
    Offset(74, low - 7.5),
    Offset(86, low - 5.3),
    _recordDayLine(backGrain, _logGrainWidth),
  );
  _drawLogEnd(canvas, p, Offset(98, low), 5.6);

  final grain = _recordDayLine(frontGrain, _logGrainWidth);
  canvas.drawLine(Offset(22, low), Offset(98, top), _recordDayLine(front, 16));
  canvas.drawLine(Offset(34, low - 5.6), Offset(46, low - 7.8), grain);
  canvas.drawLine(Offset(72, top + 8.6), Offset(82, top + 6.8), grain);
  _drawLogEnd(canvas, p, Offset(22, low), 5.6);
}

/// 장작의 잘린 면: 크림색 원에 나이테 하나.
void _drawLogEnd(Canvas canvas, _Pens p, Offset at, double radius) {
  canvas.drawCircle(at, radius, p.fill(AppColors.flameWoodCut));
  canvas.drawCircle(
    at,
    radius * 0.42,
    _recordDayLine(AppColors.flameWood, 1.6),
  );
}

/// 장작 셋: 엇갈린 둘 앞에 하나를 가로로 눕힌다.
void _drawLogPile(Canvas canvas, _Pens p) {
  _drawCrossedLogs(
    canvas,
    p,
    top: 94,
    back: AppColors.flameBarkDeep,
    backGrain: AppColors.flameBarkGrain,
    front: AppColors.flameBark,
    frontGrain: AppColors.flameBarkDeep,
  );
  final grain = _recordDayLine(AppColors.flameWoodGrain, _logGrainWidth);
  canvas.drawLine(
    const Offset(34, 113),
    const Offset(86, 113),
    _recordDayLine(AppColors.flameWood, 15),
  );
  canvas.drawLine(const Offset(42, 110.4), const Offset(54, 110.4), grain);
  canvas.drawLine(const Offset(60, 115.6), const Offset(70, 115.6), grain);
  _drawLogEnd(canvas, p, const Offset(86, 113), 5.2);
}

/// 돌 화덕: 장작 셋의 양옆 뒤에 큰 돌, 앞에 작은 돌.
void _drawHearth(Canvas canvas, _Pens p) {
  void stone(double x, double y, double w, double h, Color color) =>
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        p.fill(color),
      );
  stone(6, 106, 27, 21, AppColors.flameScene);
  stone(114, 106, 27, 21, AppColors.flameScene);
  _drawLogPile(canvas, p);
  stone(20, 116, 23, 15, AppColors.flameCushion);
  stone(100, 116, 23, 15, AppColors.flameCushion);
}

const Offset _pileHandLeft = Offset(20, 88);
const Offset _pileHandRight = Offset(100, 88);

/// 장작 위에 걸친 손. 몸통색 타원이다([FlamePeek]의 손과 같은 문법).
void _drawLogHand(Canvas canvas, _Pens p, Offset at, double degrees) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(degrees * math.pi / 180);
  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: 18, height: 13),
    p.fill(AppColors.flameBody),
  );
  canvas.restore();
}

const Offset _marshmallowCenter = Offset(121, 42);

/// 마시멜로의 구워진 윗면(가운데 [_marshmallowCenter], 기울이기 전). 아랫선이 녹아
/// 흐른다.
final Path _marshmallowToast = parseSvgPath(
  'M110 38V36.5C110 32.4 113.4 29 117.5 29H124.5C128.6 29 132 32.4 132 36.5V38'
  'C128 41.5 125 36 121 38.5C117 41 114 35.5 110 38Z',
);

/// 오른손에 든 꼬치와 마시멜로.
void _drawMarshmallow(Canvas canvas, _Pens p) {
  canvas.drawLine(
    const Offset(99, 91),
    _marshmallowCenter,
    _recordDayLine(AppColors.flameWood, 4.5),
  );
  canvas.save();
  canvas.translate(_marshmallowCenter.dx, _marshmallowCenter.dy);
  canvas.rotate(24 * math.pi / 180);
  canvas.translate(-_marshmallowCenter.dx, -_marshmallowCenter.dy);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(110, 29, 22, 24),
      const Radius.circular(7.5),
    ),
    p.fill(AppColors.flameProp),
  );
  canvas.drawPath(_marshmallowToast, p.fill(AppColors.flameToast));
  canvas.restore();
}

/// 100일의 불티(가운데, 반지름).
const List<(Offset, double)> _recordDaySparks = [
  (Offset(16, 2), 3.5),
  (Offset(4, 30), 2.5),
  (Offset(36, -22), 2.5),
  (Offset(92, -20), 3.5),
];

/// 365일의 고리: 열두 달을 뜻하는 꼬마 불꽃 여섯과 불티 여섯이 번갈아, 왼쪽 아래
/// (198도)에서 위를 지나 오른쪽 아래(-18도)까지 놓인다.
void _drawYearRing(Canvas canvas, _Pens p) {
  const months = 12;
  const radius = 92.0;
  const miniScale = 0.15;
  final flame = p.fill(AppColors.flameBody);
  final spark = p.fill(AppColors.flameBandGold);
  for (var i = 0; i < months; i++) {
    final angle = (198 - i * 216 / (months - 1)) * math.pi / 180;
    final at = Offset(
      _bodyCenterX + radius * math.cos(angle),
      _boxH / 2 - radius * math.sin(angle),
    );
    if (i.isEven) {
      // 몸통 세로 가운데(바닥에서 54 위)가 고리 위에 온다.
      canvas.drawPath(
        _scaledBody(miniScale, at.translate(0, _bodyHeight / 2 * miniScale)),
        flame,
      );
    } else {
      canvas.drawCircle(at, 3.5, spark);
    }
  }
}

const double _bandTop = 128;
const double _bandHeight = 50;
const double _bandDigitSize = 38;
const double _bandRimWidth = 3;

/// 숫자 높이 ÷ 글자 크기. 시스템 글꼴(San Francisco)과 시안 글꼴이 0.70~0.73이다.
const double _digitHeight = 0.71;

/// 뱃지 아래에 걸친 숫자 띠. 원 아래로 9쯤(72 크기에서 3) 넘친다. 그림의 일부라
/// 기기 글자 크기 설정을 따르지 않는다. 날 수는 뱃지 이름이 읽어 준다.
void _drawDayBand(
  Canvas canvas,
  _Pens p, {
  required int days,
  required bool earned,
  required String? fontFamily,
}) {
  final (face, digits) = earned
      ? _RecordDayStage.of(days).bandColors
      : (AppColors.flameEmptyDot, AppColors.flameNight);
  final text = '$days';
  final band = Rect.fromLTWH(
    _bodyCenterX - _bandWidth(text) / 2,
    _bandTop,
    _bandWidth(text),
    _bandHeight,
  );
  RRect pill(Rect rect) =>
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
  canvas.drawRRect(pill(band), p.fill(face));
  if (earned && _RecordDayStage.of(days) == _RecordDayStage.year) {
    canvas.drawRRect(
      pill(band.deflate(_bandRimWidth / 2)),
      _recordDayLine(AppColors.flameBandGold, _bandRimWidth),
    );
  }
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: _bandDigitSize,
        fontWeight: AppFontWeight.bold,
        color: digits,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  // 줄 상자는 글꼴마다 위아래 여백이 달라, 숫자 높이로 띠 가운데에 맞춘다.
  final baseline = painter.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  painter.paint(
    canvas,
    Offset(
      band.center.dx - painter.width / 2,
      band.center.dy + _bandDigitSize * _digitHeight / 2 - baseline,
    ),
  );
  painter.dispose();
}

double _bandWidth(String digits) => switch (digits.length) {
  1 => 62,
  2 => 82,
  _ => 104,
};
