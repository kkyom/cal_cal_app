import 'package:flutter/foundation.dart';

import 'models.dart';

/// 홈(대시보드)에서 보고 있는 날짜. 하단 메뉴바 셸이 갖고 홈·캘린더 탭이 함께 쓴다.
///
/// 늘 날짜만(자정) 담는다. 시각이 섞이면 같은 날인데도 값이 달라져 리스너가
/// 쓸데없이 불리고 "같은 날" 비교가 어긋난다.
class SelectedDateNotifier extends ValueNotifier<DateTime> {
  SelectedDateNotifier(DateTime day) : super(dateOnly(day));

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  set value(DateTime newValue) => super.value = dateOnly(newValue);

  void goToToday() => value = DateTime.now();
}

/// 셸이 홈 탭에 시키는 일. 대시보드 State 가 구현해 [HomeTabController]에 붙인다.
/// 기록은 모두 홈이 보고 있는 날짜에 들어간다.
abstract interface class HomeTabActions {
  /// 가운데 "기록" 칸: 기록 방법 시트를 연다.
  Future<void> openRecordSheet();

  /// 홈 화면 위젯의 사진 버튼: 사진으로 기록을 바로 시작한다.
  Future<void> openPhotoRecord();

  /// 마이 식단 탭에서 고른 음식을 식사를 골라 기록한다.
  Future<void> recordFood(FoodRecord record, {required String method});

  /// 홈 칸을 다시 눌렀을 때 맨 위로 올린다.
  void scrollToTop();
}

/// 셸과 대시보드를 잇는다. 대시보드가 만들어지면 [attach], 사라지면 [detach] 한다.
class HomeTabController {
  HomeTabActions? _actions;

  HomeTabActions? get actions => _actions;

  void attach(HomeTabActions actions) => _actions = actions;

  void detach(HomeTabActions actions) {
    if (identical(_actions, actions)) _actions = null;
  }
}
