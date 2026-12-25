import 'package:cal_cal_app/flame_status.dart';
import 'package:cal_cal_app/record_share_style.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/flame_mascot.dart' show FlameCostume;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 공유 이미지 꾸밈: 바탕색 여덟과 고른 값 기억하기.

void main() {
  group('바탕색', () {
    test('고르기 칸 순서는 밤 · 겨울 초록 · 겨울 버건디 · 겨울 파랑 · 새벽 보라 · 분홍 · 민트 · 하늘', () {
      expect(RecordSharePalette.values.map((p) => p.label), [
        '밤',
        '겨울 초록',
        '겨울 버건디',
        '겨울 파랑',
        '새벽 보라',
        '분홍',
        '민트',
        '하늘',
      ]);
    });

    test('밤은 지금까지의 공유 이미지 색 그대로다', () {
      const night = RecordSharePalette.night;
      expect(night.background, AppColors.flameNight);
      expect(night.bubble, AppColors.navyRaised);
      expect(night.onBubble, AppColors.textOnDark);
      expect(night.appName, AppColors.textOnDarkMuted);
      expect(night.isLight, isFalse);
    });

    test('짙은 겨울 바탕은 바탕을 섞은 말풍선에 흰 글자다', () {
      for (final p in [
        RecordSharePalette.winterGreen,
        RecordSharePalette.winterBurgundy,
      ]) {
        expect(p.isLight, isFalse, reason: p.label);
        expect(p.onBubble, AppColors.textOnDark, reason: p.label);
        expect(p.bubble, isNot(p.background), reason: p.label);
      }
      // Figma 20절 마-2·마-3 값.
      expect(RecordSharePalette.winterGreen.background.toARGB32(), 0xFF1F4B40);
      expect(RecordSharePalette.winterGreen.bubble.toARGB32(), 0xFF577870);
      expect(RecordSharePalette.winterGreen.appName.toARGB32(), 0xFFBCC9C6);
      expect(
        RecordSharePalette.winterBurgundy.background.toARGB32(),
        0xFF7A1F2E,
      );
      expect(RecordSharePalette.winterBurgundy.bubble.toARGB32(), 0xFF9B5762);
      expect(RecordSharePalette.winterBurgundy.appName.toARGB32(), 0xFFDAC0C4);
    });

    test('겨울 꾸밈 색은 겨울 초록·버건디에만 있고 Figma 20절 값이다', () {
      for (final p in RecordSharePalette.values) {
        final winter =
            p == RecordSharePalette.winterGreen ||
            p == RecordSharePalette.winterBurgundy;
        expect(p.winter != null, winter, reason: p.label);
      }
      // 마-2(초록)·마-3(버건디)의 열매 두 색과 바닥 눈 뒤 언덕.
      for (final (p, berry, berryLight, hill) in [
        (RecordSharePalette.winterGreen, 0xFFE0524A, 0xFFEE6A5E, 0xFFCFE3DA),
        (RecordSharePalette.winterBurgundy, 0xFFFF4F45, 0xFFFF7468, 0xFFE7D7D9),
      ]) {
        expect(p.winter!.berry.toARGB32(), berry, reason: p.label);
        expect(p.winter!.berryLight.toARGB32(), berryLight, reason: p.label);
        expect(p.winter!.hill.toARGB32(), hill, reason: p.label);
      }
    });

    test('겨울 파랑·새벽 보라는 짙은 바탕에 흰 말풍선·남색 글자다(Figma 44·46절)', () {
      for (final (p, background, name) in [
        (RecordSharePalette.winterBlue, 0xFF386896, 0xFFE3ECF4),
        (RecordSharePalette.dawnViolet, 0xFF51438A, 0xFFFFFFFF),
      ]) {
        expect(p.isLight, isFalse, reason: p.label);
        expect(p.background.toARGB32(), background, reason: p.label);
        expect(p.bubble, AppColors.bgSurface, reason: p.label);
        expect(p.onBubble, AppColors.shareInkOnLight, reason: p.label);
        expect(p.appName.toARGB32(), name, reason: p.label);
      }
    });

    test('계절 그림은 켜져 있고 그 바탕일 때만, 2027 그림은 2026년 12월부터 2027년 달까지만 '
        '그린다', () {
      const all = {...RecordShareArt.values};
      final august = DateTime(2026, 8);
      final arts = {
        RecordSharePalette.winterGreen: RecordShareArt.winter,
        RecordSharePalette.winterBurgundy: RecordShareArt.winter,
        RecordSharePalette.winterBlue: RecordShareArt.snowDay,
      };
      for (final p in RecordSharePalette.values) {
        expect(p.artFor(all, august), arts[p], reason: p.label);
        expect(p.artFor(const {}, august), isNull, reason: p.label);
      }
      const dawn = RecordSharePalette.dawnViolet;
      for (final (month, drawn) in [
        (DateTime(2025, 12), false),
        (DateTime(2026, 11), false),
        (DateTime(2026, 12), true),
        (DateTime(2027), true),
        (DateTime(2027, 12), true),
        (DateTime(2028), false),
      ]) {
        expect(
          dawn.artFor(all, month),
          drawn ? RecordShareArt.newYear2027 : null,
          reason: '$month',
        );
      }
      expect(
        dawn.artFor(const {RecordShareArt.winter}, DateTime(2027)),
        isNull,
      );
    });

    test('맛보기 여섯은 철이 지나면 빠지는 그림 바탕을 뺀 순서 그대로다', () {
      expect(RecordSharePalette.samples, [
        for (final p in RecordSharePalette.values)
          if (p != RecordSharePalette.winterBlue &&
              p != RecordSharePalette.dawnViolet)
            p,
      ]);
    });

    test('밝은 바탕은 흰 말풍선에 남색 글자·앱 이름이다', () {
      for (final (p, argb) in [
        (RecordSharePalette.pink, 0xFFFFC7D6),
        (RecordSharePalette.mint, 0xFFCEEFDF),
        (RecordSharePalette.sky, 0xFFC5E4F7),
      ]) {
        expect(p.isLight, isTrue, reason: p.label);
        expect(p.background.toARGB32(), argb, reason: p.label);
        expect(p.bubble, AppColors.bgSurface, reason: p.label);
        expect(p.onBubble.toARGB32(), 0xFF26335F, reason: p.label);
        expect(p.appName.toARGB32(), 0xFF26335F, reason: p.label);
      }
    });
  });

  group('꾸밈 값', () {
    test('기본은 밤 + 자라는 중', () {
      expect(
        RecordShareStyle.standard,
        const RecordShareStyle(
          palette: RecordSharePalette.night,
          flame: FlameState.growing,
        ),
      );
    });

    test('withPalette 는 바탕색만, withFlame 은 불꽃이만 바꾼다', () {
      const style = RecordShareStyle(
        palette: RecordSharePalette.mint,
        flame: FlameState.reached,
      );
      expect(
        style.withFlame(FlameState.over),
        const RecordShareStyle(
          palette: RecordSharePalette.mint,
          flame: FlameState.over,
        ),
      );
      expect(
        style.withPalette(RecordSharePalette.sky),
        const RecordShareStyle(
          palette: RecordSharePalette.sky,
          flame: FlameState.reached,
        ),
      );
      // 차림을 입히면 자라는 중 몸통이고, 상태를 고르면 차림을 벗는다.
      final santa = style.withFlame(FlameState.over, FlameCostume.santa);
      expect(
        santa,
        const RecordShareStyle(
          palette: RecordSharePalette.mint,
          costume: FlameCostume.santa,
        ),
      );
      expect(santa.flame, FlameState.growing);
      expect(santa.withFlame(FlameState.growing).costume, isNull);
      expect(
        santa.withPalette(RecordSharePalette.pink).costume,
        FlameCostume.santa,
      );
      expect(
        const RecordShareStyle().withFlameOf(santa),
        const RecordShareStyle(costume: FlameCostume.santa),
      );
      expect(
        santa.sameFlame(const RecordShareStyle(costume: FlameCostume.santa)),
        isTrue,
      );
      expect(santa.sameFlame(const RecordShareStyle()), isFalse);
    });

    test('무료로 공유하는 것은 밤 바탕의 자라는 중과 기본 불꽃이뿐이다', () {
      final free = [
        for (final palette in RecordSharePalette.values) ...[
          for (final flame in FlameState.values)
            RecordShareStyle(palette: palette, flame: flame),
          for (final costume in FlameCostume.values)
            RecordShareStyle(palette: palette, costume: costume),
        ],
      ].where((style) => style.isFree);
      expect(free, [
        RecordShareStyle.standard,
        const RecordShareStyle(costume: FlameCostume.plain),
      ]);
    });

    test('모든 바탕 × 불꽃이를 글자로 저장했다가 그대로 읽는다', () {
      for (final palette in RecordSharePalette.values) {
        for (final flame in FlameState.values) {
          final style = RecordShareStyle(palette: palette, flame: flame);
          expect(decodeRecordShareStyle(encodeRecordShareStyle(style)), style);
        }
        for (final costume in FlameCostume.values) {
          final style = RecordShareStyle(palette: palette, costume: costume);
          expect(decodeRecordShareStyle(encodeRecordShareStyle(style)), style);
        }
      }
      // 차림을 입은 불꽃이는 상태 대신 차림 이름으로 저장한다.
      expect(
        encodeRecordShareStyle(
          const RecordShareStyle(costume: FlameCostume.snow),
        ),
        'night,snow',
      );
      expect(
        encodeRecordShareStyle(
          const RecordShareStyle(
            palette: RecordSharePalette.pink,
            flame: FlameState.reached,
          ),
        ),
        'pink,reached',
      );
    });

    test('없거나 모르는 이름은 그 칸만 기본값으로 읽는다', () {
      expect(decodeRecordShareStyle(null), RecordShareStyle.standard);
      expect(decodeRecordShareStyle(''), RecordShareStyle.standard);
      expect(
        decodeRecordShareStyle('butter,reached').palette,
        RecordSharePalette.night,
      );
      expect(
        decodeRecordShareStyle('butter,reached').flame,
        FlameState.reached,
      );
      expect(
        decodeRecordShareStyle('sky,rudolph'),
        const RecordShareStyle(palette: RecordSharePalette.sky),
      );
      expect(decodeRecordShareStyle('mint').palette, RecordSharePalette.mint);
    });
  });

  group('기억하기', () {
    test('처음에는 기본값이고, 저장하면 다음에 그 값을 읽는다', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await loadRecordShareStyle('u1'), RecordShareStyle.standard);

      const picked = RecordShareStyle(
        palette: RecordSharePalette.winterGreen,
        flame: FlameState.beforeRecord,
      );
      await saveRecordShareStyle('u1', picked);
      expect(await loadRecordShareStyle('u1'), picked);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(recordShareStylePrefKey('u1')),
        'winterGreen,beforeRecord',
      );
    });

    test('계정마다 따로 기억한다', () async {
      SharedPreferences.setMockInitialValues({});
      const a = RecordShareStyle(palette: RecordSharePalette.pink);
      const b = RecordShareStyle(flame: FlameState.missedYesterday);
      await saveRecordShareStyle('a', a);
      await saveRecordShareStyle('b', b);
      expect(await loadRecordShareStyle('a'), a);
      expect(await loadRecordShareStyle('b'), b);
      expect(await loadRecordShareStyle('c'), RecordShareStyle.standard);
    });
  });
}
