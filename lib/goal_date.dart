import 'package:flutter/material.dart';

import 'app_date_picker.dart';
import 'firestore_service.dart';
import 'goal_edit_screen.dart';
import 'nutrition_calculator.dart';
import 'theme/theme.dart';

/// 목표일과 자동 목표 계산. 대시보드(자동 목표 갱신)와 목표 수정 화면(목표일
/// 미리보기)이 같은 계산을 써야 미리 본 값과 저장된 값이 어긋나지 않는다.

/// 프로필(체중·목표 체중·목적)로 정한 추천 목표일. 값이 모자라면 null.
DateTime? recommendedGoalDateFromProfile(DateTime today) {
  final currentW = FirestoreService.loadCurrentWeightKg();
  final goalW = FirestoreService.loadGoalWeightKg();
  final purpose = FirestoreService.loadPurpose();
  if (currentW == null || goalW == null || purpose == null) return null;
  return NutritionCalculator.recommendedGoalDate(
    today: today,
    currentWeightKg: currentW,
    goalWeightKg: goalW,
    purpose: purpose,
  );
}

/// 프로필과 [goalDate]로 계산한 자동 탄단지 목표(g, 반올림). 프로필 필수 값이
/// 없으면 null.
GoalData? autoMacroGoalsFor(DateTime goalDate, {DateTime? today}) {
  final gender = FirestoreService.loadGender();
  final age = FirestoreService.loadAgeYears();
  final height = FirestoreService.loadHeightCm();
  final currentW = FirestoreService.loadCurrentWeightKg();
  final goalW = FirestoreService.loadGoalWeightKg();
  final activity = FirestoreService.loadActivity();
  final purpose = FirestoreService.loadPurpose();

  if (gender == null ||
      age == null ||
      height == null ||
      currentW == null ||
      goalW == null ||
      activity == null ||
      purpose == null) {
    return null;
  }

  final targets = NutritionCalculator.calculate(
    gender: gender,
    ageYears: age,
    heightCm: height,
    currentWeightKg: currentW,
    goalWeightKg: goalW,
    activityMultiplier: NutritionCalculator.activityMultiplierFrom(activity),
    purpose: purpose,
    goalDate: goalDate,
    today: today ?? DateTime.now(),
  );
  return GoalData(
    carb: targets.carbGrams.roundToDouble(),
    protein: targets.proteinGrams.roundToDouble(),
    fat: targets.fatGrams.roundToDouble(),
  );
}

/// 오늘부터 목표일까지 남은 날 수(70일 뒤). 오늘이면 "오늘", 지난 날이면
/// "N일 지남". 목표 수정의 목표일 줄이 날짜 옆 작은 글자로 쓴다.
String formatGoalDaysLeft(DateTime d, {DateTime? today}) {
  final from = NutritionCalculator.dateOnly(today ?? DateTime.now());
  final days = NutritionCalculator.dateOnly(d).difference(from).inDays;
  if (days > 0) return '$days일 뒤';
  if (days == 0) return '오늘';
  return '${-days}일 지남';
}

/// 목표일 고르기 창. [current]가 없으면 [suggested], 그것도 없으면 4주 뒤를
/// 연다. 오늘 이전 날은 고를 수 없다(지난 목표일이면 오늘을 연다).
Future<DateTime?> pickGoalDate(
  BuildContext context, {
  DateTime? current,
  DateTime? suggested,
}) {
  final now = DateTime.now();
  final firstDate = NutritionCalculator.dateOnly(now);
  final rawInitial = current ?? suggested ?? now.add(const Duration(days: 28));
  final initial = rawInitial.isBefore(firstDate) ? firstDate : rawInitial;
  return showAppDatePicker(
    context: context,
    initialDate: initial,
    firstDate: firstDate,
    lastDate: now.add(const Duration(days: 365 * 5)),
    // 칼로리가 바뀌는지는 목표 수정 화면의 카드 꼬리표(자동 계산/직접 입력)가 말한다.
    helpText: '목표일 바꾸기',
    headerColor: AppColors.brandGoalCalendar,
  );
}

/// 목표일 표시 문자열(2028.08.05).
String formatGoalDate(DateTime d) =>
    '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

/// 목표일과 오늘부터 남은 날 수(2028.08.05 (70일 뒤)). 오늘이면 "(오늘)",
/// 지난 날이면 "(N일 지남)". 목표 점검과 목표 수정이 같은 표기를 쓴다.
String formatGoalDateWithDays(DateTime d, {DateTime? today}) {
  final from = NutritionCalculator.dateOnly(today ?? DateTime.now());
  final days = NutritionCalculator.dateOnly(d).difference(from).inDays;
  final String rest;
  if (days > 0) {
    rest = '$days일 뒤';
  } else if (days == 0) {
    rest = '오늘';
  } else {
    rest = '${-days}일 지남';
  }
  return '${formatGoalDate(d)} ($rest)';
}
