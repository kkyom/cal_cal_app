import SwiftUI
import WidgetKit

/// "오늘 남은 칼로리" 위젯.
/// - 작은 크기: 남은 칼로리 + 달성 링 (탭 → 앱 오늘 화면)
/// - 중간 크기: 위 + 탄단지 막대 + "사진으로 기록" 버튼 (버튼 탭 → 사진 AI 기록)
/// - 잠금 화면: 원형 게이지 / 사각형 / 한 줄
struct RemainingKcalWidget: Widget {
  /// Dart `HomeWidgetService.remainingWidgetKind` 와 같아야 앱 저장 시 다시 그려진다.
  let kind = "CalCalRemainingWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DayProvider()) { entry in
      RemainingKcalEntryView(summary: entry.summary)
    }
    .configurationDisplayName("남은 칼로리")
    .description("오늘 더 먹을 수 있는 칼로리를 보여줘요.")
    .supportedFamilies([
      .systemSmall, .systemMedium,
      .accessoryCircular, .accessoryRectangular, .accessoryInline,
    ])
  }
}

struct RemainingKcalEntryView: View {
  @Environment(\.widgetFamily) private var family
  let summary: DaySummary

  var body: some View {
    content
      .dynamicTypeSize(...CalCalType.maxDynamicType)
      .widgetURL(CalCalShared.todayURL)
      .containerBackground(for: .widget) {
        if isSystemFamily { CalCalColor.card } else { Color.clear }
      }
  }

  private var isSystemFamily: Bool {
    family == .systemSmall || family == .systemMedium
  }

  @ViewBuilder
  private var content: some View {
    if !summary.signedIn {
      SignedOutView(compact: !isSystemFamily)
    } else {
      switch family {
      case .systemMedium:
        MediumView(summary: summary)
      case .accessoryCircular:
        CircularAccessoryView(summary: summary)
      case .accessoryRectangular:
        RectangularAccessoryView(summary: summary)
      case .accessoryInline:
        Text(summary.isOver ? "\(summary.overKcal)kcal 초과" : "남은 \(summary.remainKcal)kcal")
      default:
        SmallView(summary: summary)
      }
    }
  }
}

// MARK: - 홈 화면

private struct SmallView: View {
  let summary: DaySummary

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(summary.isOver ? "목표보다 더 먹었어요" : "오늘 남은 칼로리")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(CalCalColor.muted)
      Spacer(minLength: 0)
      KcalHeadline(summary: summary, size: 34)
      ProgressBar(progress: summary.progress, color: .white)
      Text("목표 \(summary.goalKcal.formatted())kcal")
        .font(.footnote)
        .foregroundStyle(CalCalColor.muted)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}

private struct MediumView: View {
  let summary: DaySummary

  var body: some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 6) {
        Text(summary.isOver ? "목표보다 더 먹었어요" : "오늘 남은 칼로리")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(CalCalColor.muted)
        Spacer(minLength: 0)
        KcalHeadline(summary: summary, size: 32)
        Text("\(summary.intakeKcal.formatted()) / \(summary.goalKcal.formatted())kcal")
          .font(.footnote)
          .foregroundStyle(CalCalColor.muted)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

      VStack(alignment: .leading, spacing: 6) {
        MacroBar(label: "탄", value: summary.carb, goal: summary.carbGoal, color: CalCalColor.carb)
        MacroBar(label: "단", value: summary.protein, goal: summary.proteinGoal, color: CalCalColor.protein)
        MacroBar(label: "지", value: summary.fat, goal: summary.fatGoal, color: CalCalColor.fat)
        Spacer(minLength: 0)
        // 중간 크기부터 위젯 안의 Link 가 따로 동작한다(작은 크기는 widgetURL 하나뿐).
        Link(destination: CalCalShared.photoURL) {
          Label("사진으로 기록", systemImage: "camera.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(CalCalColor.card)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

private struct KcalHeadline: View {
  let summary: DaySummary
  let size: CGFloat

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 2) {
      // 넘어도 숫자 색은 그대로 둔다. 넘음은 머리줄 문구가 알린다.
      Text((summary.isOver ? summary.overKcal : summary.remainKcal).formatted())
        .font(.system(size: size, weight: .bold, design: .rounded))
        .foregroundStyle(.white)
        .minimumScaleFactor(0.5)
        .lineLimit(1)
        .contentTransition(.numericText())
      Text("kcal")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(CalCalColor.muted)
    }
  }
}

private struct ProgressBar: View {
  let progress: Double
  let color: Color

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(CalCalColor.track)
        Capsule().fill(color).frame(width: geo.size.width * progress)
      }
    }
    .frame(height: 6)
  }
}

private struct MacroBar: View {
  let label: String
  let value: Double
  let goal: Double
  let color: Color

  private var progress: Double {
    guard goal > 0 else { return 0 }
    return min(max(value / goal, 0), 1)
  }

  var body: some View {
    HStack(spacing: 6) {
      Text(label)
        .font(.footnote.weight(.bold))
        .foregroundStyle(.white)
        .fixedSize()
      ProgressBar(progress: progress, color: color)
      Text("\(Int(value.rounded()))g")
        .font(.footnote.monospacedDigit())
        .foregroundStyle(CalCalColor.muted)
        .lineLimit(1)
        .fixedSize()
        .frame(minWidth: 40, alignment: .trailing)
    }
  }
}

// MARK: - 잠금 화면

private struct CircularAccessoryView: View {
  let summary: DaySummary

  var body: some View {
    Gauge(value: summary.progress) {
      Text("kcal")
    } currentValueLabel: {
      Text(summary.isOver ? "+\(summary.overKcal)" : "\(summary.remainKcal)")
        .minimumScaleFactor(0.5)
    }
    .gaugeStyle(.accessoryCircular)
  }
}

private struct RectangularAccessoryView: View {
  let summary: DaySummary

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(summary.isOver ? "목표 초과" : "오늘 남은 칼로리")
        .font(.caption2.weight(.semibold))
        .widgetAccentable()
      Text("\((summary.isOver ? summary.overKcal : summary.remainKcal).formatted())kcal")
        .font(.title3.weight(.bold))
        .minimumScaleFactor(0.6)
      Gauge(value: summary.progress) { EmptyView() }
        .gaugeStyle(.accessoryLinear)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - 로그인 전

private struct SignedOutView: View {
  let compact: Bool

  var body: some View {
    if compact {
      Image(systemName: "fork.knife")
    } else {
      VStack(alignment: .leading, spacing: 6) {
        Image(systemName: "fork.knife")
          .font(.title3)
        Spacer(minLength: 0)
        Text("칼캘을 열어\n목표를 설정해 주세요")
          .font(.footnote.weight(.semibold))
      }
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
  }
}
