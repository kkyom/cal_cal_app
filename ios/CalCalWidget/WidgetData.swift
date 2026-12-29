import Foundation
import SwiftUI
import WidgetKit

/// 앱(Flutter, lib/home_widget_service.dart)과 위젯이 공유하는 값.
/// App Group·키 이름은 Dart 의 `HomeWidgetService.appGroupId`, `HomeWidgetKeys` 와 같아야 한다.
enum CalCalShared {
  static let appGroupId = "group.com.kyom.calCalApp"

  enum Keys {
    static let signedIn = "cc_signed_in"
    static let dateKey = "cc_date"
    static let goalKcal = "cc_goal_kcal"
    static let intakeKcal = "cc_intake_kcal"
    static let remainKcal = "cc_remain_kcal"
    static let overKcal = "cc_over_kcal"
    static let carb = "cc_carb"
    static let protein = "cc_protein"
    static let fat = "cc_fat"
    static let carbGoal = "cc_carb_goal"
    static let proteinGoal = "cc_protein_goal"
    static let fatGoal = "cc_fat_goal"
    static let hasRecord = "cc_has_record"
    /// Dart `FlameState.name`. [FlameMood] 의 rawValue 와 같다.
    static let flameState = "cc_flame_state"
    static let flameLine = "cc_flame_line"
  }

  /// `homeWidget` 쿼리가 있어야 home_widget 플러그인이 링크를 앱(Dart)으로 넘긴다.
  static let photoURL = URL(string: "calcal://photo?homeWidget")!
  static let todayURL = URL(string: "calcal://today?homeWidget")!
}

/// 앱 대시보드 카드와 같은 색(lib/theme/app_colors.dart). 모두 어두운 면 전용이다.
/// 글자·막대 채움은 흰색, 흐린 글자는 [muted]. 목표를 넘어도 색을 바꾸지 않는다
/// (머리줄 문구가 알린다).
enum CalCalColor {
  /// `flameNight` (navy/900). 위젯 바탕.
  static let card = Color(red: 0x26 / 255, green: 0x33 / 255, blue: 0x5F / 255)
  /// `macroTrack` (navy/700). 막대 바탕줄. 글자를 얹지 않는다.
  static let track = Color(red: 0x48 / 255, green: 0x53 / 255, blue: 0x7C / 255)
  /// `textMacroLabel` (navy/300). 머리줄·보조 줄·단위. [card] 대비 6.5:1.
  static let muted = Color(red: 0xB5 / 255, green: 0xBD / 255, blue: 0xD8 / 255)
  /// `macroCarbOnDark`·`macroProteinOnDark`·`macroFatOnDark` (v3).
  static let carb = Color(red: 0xCF / 255, green: 0xEC / 255, blue: 0xFA / 255)
  static let protein = Color(red: 0xB3 / 255, green: 0xA6 / 255, blue: 0xFF / 255)
  static let fat = Color(red: 0x79 / 255, green: 0xDD / 255, blue: 0xC4 / 255)
}

/// 위젯 글자 크기(Figma 9절 E줄). 가장 작은 글자는 13(앱 `AppFontSize.caption`과 같은 바닥).
/// 글자 스타일로 써서 큰 글자 설정을 따르되, 좁은 위젯이 넘치지 않게 [maxDynamicType]까지만 키운다.
/// 굵기는 앱과 같다(DESIGN_RULES 0절 3): 이름·값·상태·버튼은 bold, 안내와 설명은 semibold.
/// `.footnote`는 굵기를 적지 않으면 regular 라 늘 `.weight(...)`를 함께 적는다.
enum CalCalType {
  static let maxDynamicType = DynamicTypeSize.xLarge
}

/// 불꽃이 상태. rawValue 는 Dart `FlameState` 이름(lib/flame_status.dart)과 같다.
enum FlameMood: String {
  case beforeRecord, started, growing, reached, over, missedYesterday

  /// 앱이 상태를 아직 안 넘긴 옛 데이터용. Dart `flameStateFor` 와 같은 경계지만,
  /// 음식별 kcal 합 대신 탄단지로 계산한 섭취를 쓴다.
  static func estimate(hasRecord: Bool, intakeKcal: Int, goalKcal: Int) -> FlameMood {
    guard hasRecord else { return .beforeRecord }
    let intake = Double(intakeKcal)
    let goal = Double(goalKcal)
    if intake > goal + 100 { return .over }
    if intake >= goal - 100 { return .reached }
    if intake < goal * 0.4 { return .started }
    return .growing
  }
}

/// 기록 없는 날의 시간대 장면. 시간이 갈수록 불꽃이가 세게 조른다(DESIGN_RULES 8절 "불꽃이 말투").
/// 경계 시각은 [DayProvider] 가 타임라인 항목으로 미리 넘긴다.
enum NoRecordScene {
  /// ~11시. 첫 기록을 기다린다.
  case waiting
  /// 11~17시. 외알 안경으로 지켜본다.
  case watching
  /// 17시~. 꺼져 간다.
  case fading

  static let watchingHour = 11
  static let fadingHour = 17

  init(at date: Date) {
    let hour = Calendar.current.component(.hour, from: date)
    if hour >= Self.fadingHour {
      self = .fading
    } else if hour >= Self.watchingHour {
      self = .watching
    } else {
      self = .waiting
    }
  }

  /// 작은 위젯 그림과 한마디. 한 줄에 들어가게 짧게 쓰고(앱 말풍선 "기록해서 불 좀 붙여줘..."는
  /// 넘친다), 못 줄이면 두 줄 길이가 비슷하게 직접 나눈다.
  var smallPose: FlamePose {
    switch self {
    case .waiting: return .beforeRecord
    case .watching: return .watch
    case .fading: return .fading
    }
  }

  var smallLine: String {
    switch self {
    case .waiting: return "불 좀 붙여줘..."
    case .watching: return "흠... 점심은\n어디 갔지?"
    case .fading: return "나 꺼질 것 같아..."
    }
  }

  /// 중간 위젯은 옆에 "사진으로 기록" 버튼이 있어 점심때는 카메라를 든다.
  var mediumPose: FlamePose { self == .watching ? .camera : smallPose }
  var mediumLine: String { self == .watching ? "점심 찍어서 보여줘" : smallLine }

  static let footnote = "아직 기록 없음"
}

/// 위젯에 그릴 하루 요약.
struct DaySummary {
  var signedIn: Bool
  var goalKcal: Int
  var intakeKcal: Int
  var remainKcal: Int
  var overKcal: Int
  var carb: Double
  var protein: Double
  var fat: Double
  var carbGoal: Double
  var proteinGoal: Double
  var fatGoal: Double
  /// 음식이 하나라도 기록됐는지. 없으면 시간대 장면([NoRecordScene])을 그린다.
  var hasRecord: Bool
  /// 앱 대시보드와 같은 기준(음식별 kcal 합)으로 고른 상태.
  var flame: FlameMood
  /// 중간 위젯 한마디(Dart `flameBubbleCopies` 후보 1). 옛 데이터면 빈 문자열.
  var flameLine: String

  var isOver: Bool { overKcal > 0 }

  /// 목표 대비 섭취 비율(0...1). 링·게이지에 쓴다.
  var progress: Double {
    guard goalKcal > 0 else { return 0 }
    return min(max(Double(intakeKcal) / Double(goalKcal), 0), 1)
  }

  static let signedOut = DaySummary(
    signedIn: false, goalKcal: 0, intakeKcal: 0, remainKcal: 0, overKcal: 0,
    carb: 0, protein: 0, fat: 0, carbGoal: 0, proteinGoal: 0, fatGoal: 0,
    hasRecord: false, flame: .beforeRecord, flameLine: "")

  /// 위젯 갤러리 미리보기용 예시 값.
  static let placeholder = DaySummary(
    signedIn: true, goalKcal: 2000, intakeKcal: 1240, remainKcal: 760, overKcal: 0,
    carb: 150, protein: 80, fat: 40, carbGoal: 250, proteinGoal: 120, fatGoal: 60,
    hasRecord: true, flame: .growing, flameLine: "나 쑥쑥 크는 중이야")

  /// 새 날이 시작됐을 때: 목표는 그대로, 섭취는 0.
  func startingNewDay() -> DaySummary {
    var s = self
    s.intakeKcal = 0
    s.remainKcal = goalKcal
    s.overKcal = 0
    s.carb = 0
    s.protein = 0
    s.fat = 0
    s.hasRecord = false
    s.flame = .beforeRecord
    s.flameLine = ""
    return s
  }

  /// App Group 에 저장된 값을 [day] 기준으로 읽는다.
  /// 저장된 날짜가 [day] 와 다르면(앱을 아직 안 연 새 날) 섭취 0으로 본다.
  static func load(for day: Date = Date()) -> DaySummary {
    guard let d = UserDefaults(suiteName: CalCalShared.appGroupId),
      d.bool(forKey: CalCalShared.Keys.signedIn)
    else { return .signedOut }

    let goalKcal = d.integer(forKey: CalCalShared.Keys.goalKcal)
    let intakeKcal = d.integer(forKey: CalCalShared.Keys.intakeKcal)
    // 키가 없는 옛 데이터(앱 업데이트 뒤 아직 안 연 경우)는 숫자로 짐작한다.
    let hasRecord = d.object(forKey: CalCalShared.Keys.hasRecord) as? Bool ?? (intakeKcal > 0)
    let flame =
      d.string(forKey: CalCalShared.Keys.flameState).flatMap(FlameMood.init(rawValue:))
      ?? FlameMood.estimate(hasRecord: hasRecord, intakeKcal: intakeKcal, goalKcal: goalKcal)

    let summary = DaySummary(
      signedIn: true,
      goalKcal: goalKcal,
      intakeKcal: intakeKcal,
      remainKcal: d.integer(forKey: CalCalShared.Keys.remainKcal),
      overKcal: d.integer(forKey: CalCalShared.Keys.overKcal),
      carb: d.double(forKey: CalCalShared.Keys.carb),
      protein: d.double(forKey: CalCalShared.Keys.protein),
      fat: d.double(forKey: CalCalShared.Keys.fat),
      carbGoal: d.double(forKey: CalCalShared.Keys.carbGoal),
      proteinGoal: d.double(forKey: CalCalShared.Keys.proteinGoal),
      fatGoal: d.double(forKey: CalCalShared.Keys.fatGoal),
      hasRecord: hasRecord,
      flame: flame,
      flameLine: d.string(forKey: CalCalShared.Keys.flameLine) ?? "")

    let stored = d.string(forKey: CalCalShared.Keys.dateKey)
    return stored == dateKey(day) ? summary : summary.startingNewDay()
  }

  /// Dart `FirestoreService.dateStorageKey` 와 같은 `yyyy-MM-dd`(기기 로컬 날짜).
  static func dateKey(_ date: Date) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
  }
}

struct DayEntry: TimelineEntry {
  let date: Date
  let summary: DaySummary
}

/// 지금 값과, 오늘 남은 장면 경계(11시·17시)와, 다음 자정에 섭취가 0으로 바뀐 값을 미리 넘긴다.
/// 앱이 새로 저장하면 `WidgetCenter.reloadTimelines` 로 다시 불린다.
struct DayProvider: TimelineProvider {
  func placeholder(in context: Context) -> DayEntry {
    DayEntry(date: Date(), summary: .placeholder)
  }

  func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
    let summary = DaySummary.load()
    // 위젯 갤러리에서는 로그인 전이라도 예시 숫자를 보여준다.
    let shown = (context.isPreview && !summary.signedIn) ? DaySummary.placeholder : summary
    completion(DayEntry(date: Date(), summary: shown))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
    let now = Date()
    let calendar = Calendar.current
    let nextMidnight =
      calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
      ?? now.addingTimeInterval(60 * 60)
    let sceneChanges = [NoRecordScene.watchingHour, NoRecordScene.fadingHour].compactMap {
      calendar.date(bySettingHour: $0, minute: 0, second: 0, of: now)
    }
    let dates = [now] + sceneChanges.filter { $0 > now } + [nextMidnight]
    let entries = dates.map { DayEntry(date: $0, summary: .load(for: $0)) }
    completion(Timeline(entries: entries, policy: .after(nextMidnight)))
  }
}
