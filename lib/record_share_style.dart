import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flame_status.dart';
import 'theme/theme.dart';
import 'widgets/flame_mascot.dart' show FlameCostume;

/// 바탕색에 얹는 계절 그림(구독 전용). 저마다 Remote Config 키로 켜고 끈다
/// (`AppConfigKeys`). 꺼져 있으면 그 바탕은 무늬 없는 색이다.
enum RecordShareArt {
  /// 가랜드·전구·눈(겨울 초록·버건디, Figma 20절). 크리스마스 느낌이라 연말에만.
  winter,

  /// 눈 온 날(겨울 파랑, Figma 44절). 크리스마스가 지나도 겨울 내내.
  snowDay,

  /// 2027 새해(새벽 보라, Figma 46절). 그림에 연도가 있어 2027년 달과, 새해를
  /// 맞이하는 2026년 12월에만 그린다.
  newYear2027;

  /// [month] 달의 공유 이미지에 그려도 되는지.
  bool fits(DateTime month) =>
      this != newYear2027 ||
      month.year == 2027 ||
      (month.year == 2026 && month.month == DateTime.december);
}

/// 공유 이미지 바탕색(Figma 20절 291:902). 순서는 미리보기 시트 고르기 칸의
/// 위→아래다. 밤(기본)은 누구나 공유하고 나머지는 구독자가
/// 공유한다(무료 사용자는 미리보기에서만 입혀본다).
enum RecordSharePalette {
  night(
    '밤',
    AppColors.flameNight,
    bubble: AppColors.navyRaised,
    onBubble: AppColors.textOnDark,
    appName: AppColors.textOnDarkMuted,
  ),
  winterGreen(
    '겨울 초록',
    AppColors.shareWinterGreen,
    bubble: AppColors.shareWinterGreenBubble,
    onBubble: AppColors.textOnDark,
    appName: AppColors.shareWinterGreenName,
    winter: RecordShareWinterColors(
      berry: AppColors.shareWinterBerryOnGreen,
      berryLight: AppColors.shareWinterBerryLightOnGreen,
      hill: AppColors.shareWinterHillOnGreen,
      scene: RecordShareWinterScene.deerAndTree,
    ),
    art: RecordShareArt.winter,
  ),
  winterBurgundy(
    '겨울 버건디',
    AppColors.shareWinterBurgundy,
    bubble: AppColors.shareWinterBurgundyBubble,
    onBubble: AppColors.textOnDark,
    appName: AppColors.shareWinterBurgundyName,
    winter: RecordShareWinterColors(
      berry: AppColors.shareWinterBerryOnBurgundy,
      berryLight: AppColors.shareWinterBerryLightOnBurgundy,
      hill: AppColors.shareWinterHillOnBurgundy,
      scene: RecordShareWinterScene.gingerbread,
    ),
    art: RecordShareArt.winter,
  ),
  winterBlue(
    '겨울 파랑',
    AppColors.shareWinterBlue,
    bubble: AppColors.bgSurface,
    onBubble: AppColors.shareInkOnLight,
    appName: AppColors.shareWinterBlueName,
    art: RecordShareArt.snowDay,
  ),
  dawnViolet(
    '새벽 보라',
    AppColors.shareDawnViolet,
    bubble: AppColors.bgSurface,
    onBubble: AppColors.shareInkOnLight,
    appName: AppColors.textOnDark,
    art: RecordShareArt.newYear2027,
  ),
  pink(
    '분홍',
    AppColors.sharePink,
    bubble: AppColors.bgSurface,
    onBubble: AppColors.shareInkOnLight,
    appName: AppColors.shareInkOnLight,
    isLight: true,
  ),
  mint(
    '민트',
    AppColors.shareMint,
    bubble: AppColors.bgSurface,
    onBubble: AppColors.shareInkOnLight,
    appName: AppColors.shareInkOnLight,
    isLight: true,
  ),
  sky(
    '하늘',
    AppColors.shareSky,
    bubble: AppColors.bgSurface,
    onBubble: AppColors.shareInkOnLight,
    appName: AppColors.shareInkOnLight,
    isLight: true,
  );

  const RecordSharePalette(
    this.label,
    this.background, {
    required this.bubble,
    required this.onBubble,
    required this.appName,
    this.isLight = false,
    this.winter,
    this.art,
  });

  /// 칸을 다 보일 수 없는 맛보기(구독 화면의 예시)에 놓는 여섯.
  /// 철이 지나면 빠지는 그림보다 늘 쓰는 색을 보인다.
  static const List<RecordSharePalette> samples = [
    night,
    winterGreen,
    winterBurgundy,
    pink,
    mint,
    sky,
  ];

  /// 고르기 칸을 읽기 도구에 읽힐 때 쓰는 이름.
  final String label;

  /// 이미지 바탕.
  final Color background;

  /// 불꽃이 옆 말풍선 면과 그 글자.
  final Color bubble;
  final Color onBubble;

  /// 맨 아래 앱 이름 줄.
  final Color appName;

  /// 밝은 바탕. 흰 소품이 보이지 않아 불꽃이 소품을 잉크로 그리고
  /// (`FlameMascot.onLightSurface`), 고르기 칸의 색 원에 옅은 테를 두른다.
  final bool isLight;

  /// 가랜드·전구 꾸밈([RecordShareArt.winter]) 색. 겨울 초록·버건디만 있다.
  final RecordShareWinterColors? winter;

  /// 이 바탕에 얹는 계절 그림. 없으면 늘 무늬 없는 색이다.
  final RecordShareArt? art;

  /// [month] 달의 이미지에 실제로 그릴 그림. 켠 그림([arts])에 없거나 그 달에
  /// 맞지 않으면 null(무늬 없는 색)이다.
  RecordShareArt? artFor(Set<RecordShareArt> arts, DateTime month) {
    final art = this.art;
    return art != null && arts.contains(art) && art.fits(month) ? art : null;
  }
}

/// 크리스마스 꾸밈의 눈밭 장면(Figma 52절).
enum RecordShareWinterScene {
  /// 사슴, 꾸민 트리, 선물 상자.
  deerAndTree,

  /// 진저브레드 집과 사람, 지팡이 사탕.
  gingerbread,
}

/// 겨울 바탕마다 다른 꾸밈 색과 장면. 가랜드 줄·잎·전구, 카드 둘레 전구 줄, 눈은 두
/// 바탕이 같다.
@immutable
class RecordShareWinterColors {
  const RecordShareWinterColors({
    required this.berry,
    required this.berryLight,
    required this.hill,
    required this.scene,
  });

  /// 가랜드 열매(짙은 것 / 밝은 것). 매단 공과 트리 방울, 사탕 줄무늬, 사슴 코도 이
  /// 빨강이다.
  final Color berry;
  final Color berryLight;

  /// 바닥 눈의 뒤 언덕.
  final Color hill;

  final RecordShareWinterScene scene;
}

/// 공유 이미지 꾸밈: 바탕색과 불꽃이. 기본([standard])은 지금까지의 그림(밤 +
/// 자라는 중)이다.
@immutable
class RecordShareStyle {
  const RecordShareStyle({
    this.palette = RecordSharePalette.night,
    this.flame = FlameState.growing,
    this.costume,
  }) : assert(costume == null || flame == FlameState.growing);

  static const RecordShareStyle standard = RecordShareStyle();

  final RecordSharePalette palette;

  /// 오늘의 불꽃이 여섯 상태 중 하나. 공유 이미지는 크기 고정 그림
  /// (`FlameMascot.fixedBodySize`)으로 그린다. [costume]이 있으면 자라는 중이다.
  final FlameState flame;

  /// 비밀의 불꽃이 차림이나 예전 기본 그림(`FlameMascot.costume`). 자라는 중
  /// 몸통에 그린다.
  final FlameCostume? costume;

  /// 누구나 공유하는 기본 그림인지: 밤 바탕의 자라는 불꽃이, 또는 그 예전 그림인
  /// 기본 불꽃이. 나머지는 구독자가 공유한다.
  bool get isFree =>
      palette == RecordSharePalette.night &&
      flame == FlameState.growing &&
      (costume == null || costume == FlameCostume.plain);

  /// 바탕색만 바꾼다.
  RecordShareStyle withPalette(RecordSharePalette palette) =>
      RecordShareStyle(palette: palette, flame: flame, costume: costume);

  /// 불꽃이를 바꾼다: 오늘의 불꽃이 [flame], 또는 [costume]을 입은 불꽃이.
  RecordShareStyle withFlame(FlameState flame, [FlameCostume? costume]) =>
      RecordShareStyle(
        palette: palette,
        flame: costume == null ? flame : FlameState.growing,
        costume: costume,
      );

  /// [other]의 불꽃이를 그대로 가져온다.
  RecordShareStyle withFlameOf(RecordShareStyle other) =>
      withFlame(other.flame, other.costume);

  /// 같은 불꽃이인지(바탕색은 보지 않는다).
  bool sameFlame(RecordShareStyle other) =>
      other.flame == flame && other.costume == costume;

  @override
  bool operator ==(Object other) =>
      other is RecordShareStyle && other.palette == palette && sameFlame(other);

  @override
  int get hashCode => Object.hash(palette, flame, costume);

  @override
  String toString() =>
      'RecordShareStyle(${palette.name}, ${costume?.name ?? flame.name})';
}

/// 고른 꾸밈은 이 기기에만, 계정마다 따로 기억한다(서버에 올리지 않는다).
@visibleForTesting
String recordShareStylePrefKey(String uid) => 'recordShareStyle.$uid';

/// 저장하는 글자: '바탕,불꽃이' 이름(예: 'pink,reached'). 차림을 입은 불꽃이는
/// 상태 대신 차림 이름이다(예: 'night,santa'). 두 이름은 겹치지 않는다.
@visibleForTesting
String encodeRecordShareStyle(RecordShareStyle style) =>
    '${style.palette.name},${style.costume?.name ?? style.flame.name}';

/// [encodeRecordShareStyle]로 저장한 글자를 읽는다. 모르는 이름(다음 버전에서
/// 지운 색 등)은 그 칸만 기본값으로 둔다.
@visibleForTesting
RecordShareStyle decodeRecordShareStyle(String? raw) {
  if (raw == null) return RecordShareStyle.standard;
  final parts = raw.split(',');
  T byName<T extends Enum>(List<T> values, int i, T fallback) {
    if (i >= parts.length) return fallback;
    for (final v in values) {
      if (v.name == parts[i]) return v;
    }
    return fallback;
  }

  final palette = byName(
    RecordSharePalette.values,
    0,
    RecordSharePalette.night,
  );
  for (final costume in FlameCostume.values) {
    if (parts.length > 1 && parts[1] == costume.name) {
      return RecordShareStyle(palette: palette, costume: costume);
    }
  }
  return RecordShareStyle(
    palette: palette,
    flame: byName(FlameState.values, 1, FlameState.growing),
  );
}

/// [uid] 계정이 이 기기에서 마지막으로 고른 꾸밈. 없거나 읽지 못하면 기본값.
Future<RecordShareStyle> loadRecordShareStyle(String uid) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return decodeRecordShareStyle(
      prefs.getString(recordShareStylePrefKey(uid)),
    );
  } catch (e) {
    debugPrint('공유 꾸밈을 읽지 못함: $e');
    return RecordShareStyle.standard;
  }
}

/// [uid] 계정이 고른 꾸밈을 기억한다. 저장하지 못해도 공유는 막지 않는다.
Future<void> saveRecordShareStyle(String uid, RecordShareStyle style) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      recordShareStylePrefKey(uid),
      encodeRecordShareStyle(style),
    );
  } catch (e) {
    debugPrint('공유 꾸밈을 저장하지 못함: $e');
  }
}
