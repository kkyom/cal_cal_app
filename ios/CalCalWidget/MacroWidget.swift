import SwiftUI
import WidgetKit

/// "탄단지" 위젯(중간 크기). 왼쪽은 남은 칼로리, 오른쪽은 탄·단·지 막대.
/// 왼쪽 가장자리에서 불꽃이가 머리줄과 숫자 사이로 내다본다(Figma 9절 D1′).
struct MacroWidget: Widget {
  /// Dart `HomeWidgetService.macroWidgetKind` 와 같아야 앱 저장 시 다시 그려진다.
  let kind = "CalCalMacroWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DayProvider()) { entry in
      MacroEntryView(entry: entry)
    }
    .configurationDisplayName("탄단지")
    .description("남은 칼로리와 탄수화물·단백질·지방을 함께 보여줘요.")
    .supportedFamilies([.systemMedium])
    .contentMarginsDisabled()
  }
}

struct MacroEntryView: View {
  @Environment(\.widgetContentMargins) private var margins
  let entry: DayEntry

  private var summary: DaySummary { entry.summary }

  var body: some View {
    content
      .dynamicTypeSize(...CalCalType.maxDynamicType)
      .widgetURL(CalCalShared.todayURL)
      .containerBackground(for: .widget) { CalCalColor.card }
  }

  @ViewBuilder
  private var content: some View {
    if !summary.signedIn {
      SignedOutView(compact: false)
        .padding(margins)
    } else {
      ZStack {
        HStack(spacing: 16) {
          VStack(alignment: .leading, spacing: 6) {
            KcalHeader(summary: summary)
            Spacer(minLength: 0)
            KcalHeadline(summary: summary, size: 32)
            MutedLine(
              summary.hasRecord
                ? "\(summary.intakeKcal.formatted()) / \(summary.goalKcal.formatted()) kcal"
                : NoRecordScene.footnote)
          }
          .frame(width: 134, alignment: .leading)
          .frame(maxHeight: .infinity)

          VStack(spacing: 0) {
            MacroRow(label: "탄", value: summary.carb, goal: summary.carbGoal, color: CalCalColor.carb)
            Spacer(minLength: 0)
            MacroRow(label: "단", value: summary.protein, goal: summary.proteinGoal, color: CalCalColor.protein)
            Spacer(minLength: 0)
            MacroRow(label: "지", value: summary.fat, goal: summary.fatGoal, color: CalCalColor.fat)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(margins)

        PeekingFlame.macro(pose)
      }
    }
  }

  /// 평소엔 빼꼼, 넘으면 놀람, 기록 없이 11시가 지나면 외알 안경.
  private var pose: FlamePose {
    if summary.hasRecord {
      return summary.flame == .over ? .peekSurprisedRight : .peekRight
    }
    return NoRecordScene(at: entry.date) == .waiting ? .peekRight : .peekWatchRight
  }
}

/// "탄  150 / 250g  60%" 한 줄과 막대. 막대는 100%에서 멈추고, 퍼센트 글은 넘은 값 그대로다.
private struct MacroRow: View {
  let label: String
  let value: Double
  let goal: Double
  let color: Color

  private var ratio: Double {
    guard goal > 0 else { return 0 }
    return max(value / goal, 0)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text(label)
          .font(.footnote.weight(.bold))
          .foregroundStyle(.white)
          .fixedSize()
        Spacer(minLength: 0)
        Text("\(Int(value.rounded())) / \(Int(goal.rounded()))g")
          .font(.footnote.weight(.bold).monospacedDigit())
          .foregroundStyle(CalCalColor.muted)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        Text("\(Int((ratio * 100).rounded()))%")
          .font(.footnote.weight(.bold).monospacedDigit())
          .foregroundStyle(.white)
          .fixedSize()
      }
      ProgressBar(progress: min(ratio, 1), color: color)
    }
  }
}
