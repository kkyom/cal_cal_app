import 'package:flutter/widgets.dart';

/// 글자 크기 스케일(7단계). 화면 코드에서 `fontSize:` 숫자 대신 이 값을 쓴다.
///
/// 13 미만은 두지 않는다. 모바일에서 읽기 어렵다는 피드백 때문이다.
abstract final class AppFontSize {
  /// 13 — 배지·단위·범례 같은 캡션 전용.
  static const double caption = 13;

  /// 14 — 보조 설명, 부제.
  static const double small = 14;

  /// 16 — 본문, 목록 제목, 버튼 글자.
  static const double body = 16;

  /// 18 — 화면 제목(AppBar), 섹션 제목.
  static const double title = 18;

  /// 20 — 카드 제목, 강조 수치 보조.
  static const double headline = 20;

  /// 24 — 큰 제목, 대화창 제목.
  static const double display = 24;

  /// 32 — 대표 수치(오늘 섭취 kcal 등).
  static const double hero = 32;

  /// 26 — 구독 화면 기능 설명 구역의 두 줄 제목 전용(Figma 32절 바 471:317).
  /// 7단계 스케일 밖의 값이라 다른 화면에 쓰지 않는다.
  static const double paywallFeatureTitle = 26;

  /// 30 — 불꽃이 리포트 PDF 제목 전용(Figma 63절). 7단계 스케일 밖의 값이라 화면에
  /// 쓰지 않는다.
  static const double reportPdfTitle = 30;
}

/// 글자 굵기 4종. 그 밖의 굵기는 쓰지 않는다. 안내는 [semibold], 정보와 제목은
/// [bold] 다(DESIGN_RULES 0절).
abstract final class AppFontWeight {
  /// 약관·공지 본문 전용. 길게 읽는 글이라 가장 얇다. 예외로 굵기가 하나뿐인 글꼴을
  /// 쓰는 [AppTextStyles.reportPdfTitle]도 이 값이다.
  static const FontWeight medium = FontWeight.w500;

  /// 기본값: 안내, 설명, 힌트, 안 고른 항목.
  static const FontWeight semibold = FontWeight.w600;

  /// 정보(이름, 값, 단위, 날짜, 상태, 오류), 제목, 버튼, 고른 항목.
  static const FontWeight bold = FontWeight.w700;

  /// 대표 제목·수치. iOS 한글은 [bold] 와 똑같이 그려지고 숫자·영문만 더 굵다.
  static const FontWeight heavy = FontWeight.w800;
}

/// 줄 높이(글자 크기 대비 배수). 여러 줄 문단에만 지정하고, 한 줄 라벨은
/// 기본값(글꼴 고유 높이)을 둔다.
abstract final class AppLineHeight {
  /// 1.25 — 두 줄짜리 큰 제목.
  static const double tight = 1.25;

  /// 1.4 — 보조 설명 문단.
  static const double normal = 1.4;

  /// 1.5 — 본문 문단·안내문.
  static const double relaxed = 1.5;
}

/// 자주 쓰는 글자 스타일 조합. 색은 필요할 때 `copyWith(color: ...)` 로 덧입힌다.
///
/// 모두 `const` 라서 `const Text(..., style: AppTextStyles.body)` 처럼 쓴다.
///
/// `TextSpan` 조각의 `style:` 에는 [caption]·[small]·[body] 를 주지 않는다. 조각에
/// 직접 준 굵기에는 기기의 '굵은 텍스트' 설정이 닿지 않아 그 글자만 얇게 남는다.
/// 조각에는 크기와 색만 주고, 굵기는 `Text.rich` 의 `style:` 에서 물려준다.
abstract final class AppTextStyles {
  static const TextStyle caption = TextStyle(
    fontSize: AppFontSize.caption,
    fontWeight: AppFontWeight.semibold,
  );
  static const TextStyle small = TextStyle(
    fontSize: AppFontSize.small,
    fontWeight: AppFontWeight.semibold,
  );
  static const TextStyle body = TextStyle(
    fontSize: AppFontSize.body,
    fontWeight: AppFontWeight.semibold,
  );

  /// 목록 행 제목. [body] 와 크기가 같고 굵기만 다르다.
  static const TextStyle bodyStrong = TextStyle(
    fontSize: AppFontSize.body,
    fontWeight: AppFontWeight.bold,
  );

  /// 버튼 글자.
  static const TextStyle button = TextStyle(
    fontSize: AppFontSize.body,
    fontWeight: AppFontWeight.bold,
  );

  /// AppBar·섹션 제목.
  static const TextStyle title = TextStyle(
    fontSize: AppFontSize.title,
    fontWeight: AppFontWeight.bold,
  );

  static const TextStyle headline = TextStyle(
    fontSize: AppFontSize.headline,
    fontWeight: AppFontWeight.bold,
  );

  static const TextStyle display = TextStyle(
    fontSize: AppFontSize.display,
    fontWeight: AppFontWeight.heavy,
  );

  /// 큰 글자일수록 가볍게 보이지 않도록 [display] 와 같은 굵기를 쓴다.
  static const TextStyle hero = TextStyle(
    fontSize: AppFontSize.hero,
    fontWeight: AppFontWeight.heavy,
  );

  /// 구독 화면 기능 설명 구역의 두 줄 제목(26 heavy, 줄 높이 34).
  static const TextStyle paywallFeatureTitle = TextStyle(
    fontSize: AppFontSize.paywallFeatureTitle,
    fontWeight: AppFontWeight.heavy,
    height: 34 / AppFontSize.paywallFeatureTitle,
  );

  /// 불꽃이 리포트 PDF 제목 "2026년 12월 리포트"(주아 30, 줄 높이 36). 글꼴 파일에
  /// 제목 글자만 있어 다른 글에는 쓰지 못한다. 주아는 굵기가 하나뿐이고, `semibold`
  /// 부터는 획을 억지로 두껍게 그려 둥근 끝이 뭉개지므로 [AppFontWeight.medium]이다.
  static const TextStyle reportPdfTitle = TextStyle(
    fontFamily: 'JuaReportTitle',
    fontSize: AppFontSize.reportPdfTitle,
    fontWeight: AppFontWeight.medium,
    height: 36 / AppFontSize.reportPdfTitle,
  );
}
