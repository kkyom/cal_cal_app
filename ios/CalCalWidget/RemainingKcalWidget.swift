import SwiftUI
import WidgetKit

/// "오늘 남은 칼로리" 위젯. 불꽃이가 지켜본다(Figma 9절).
/// - 작은 크기: 기록 전에는 시간대 장면(기다림 → 관찰 → 꺼져 감), 기록하면 남은 칼로리 +
///   오른쪽 위에서 내다보는 불꽃이 (탭 → 앱 오늘 화면)
/// - 중간 크기: 왼쪽 불꽃이 한마디, 오른쪽 남은 칼로리 + "사진으로 기록" 버튼 (버튼 탭 → 사진 AI 기록)
/// - 잠금 화면: 원형 게이지 / 사각형 / 한 줄
struct RemainingKcalWidget: Widget {
  /// Dart `HomeWidgetService.remainingWidgetKind` 와 같아야 앱 저장 시 다시 그려진다.
  let kind = "CalCalRemainingWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: DayProvider()) { entry in
      RemainingKcalEntryView(entry: entry)
    }
    .configurationDisplayName("남은 칼로리")
    .description("오늘 더 먹을 수 있는 칼로리를 불꽃이가 지켜봐요.")
    .supportedFamilies([
      .systemSmall, .systemMedium,
      .accessoryCircular, .accessoryRectangular, .accessoryInline,
    ])
    // 불꽃이가 위젯 가장자리에 붙도록 여백을 직접 둔다(글은 widgetContentMargins 만큼 안쪽).
    .contentMarginsDisabled()
  }
}

struct RemainingKcalEntryView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.widgetContentMargins) private var margins
  let entry: DayEntry

  private var summary: DaySummary { entry.summary }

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
        .padding(margins)
    } else {
      switch family {
      case .systemMedium:
        MediumView(summary: summary, scene: NoRecordScene(at: entry.date), margins: margins)
      case .accessoryCircular:
        CircularAccessoryView(summary: summary)
          .padding(margins)
      case .accessoryRectangular:
        RectangularAccessoryView(summary: summary)
          .padding(margins)
      case .accessoryInline:
        Text(summary.isOver ? "\(summary.overKcal.formatted()) kcal 초과" : "남은 \(summary.remainKcal.formatted()) kcal")
      default:
        if summary.hasRecord {
          SmallView(summary: summary, margins: margins)
        } else {
          SmallSceneView(scene: NoRecordScene(at: entry.date), margins: margins)
        }
      }
    }
  }
}

// MARK: - 홈 화면

/// 기록한 날. 숫자 줄 위 빈 띠로 불꽃이가 내다본다. 넘으면 놀란 얼굴.
private struct SmallView: View {
  let summary: DaySummary
  let margins: EdgeInsets

  var body: some View {
    ZStack {
      VStack(alignment: .leading, spacing: 6) {
        // 오른쪽 위 불꽃이 머리와 겹치지 않게 끝을 조금 비운다.
        KcalHeader(summary: summary)
          .padding(.trailing, 8)
        Spacer(minLength: 0)
        KcalHeadline(summary: summary, size: 34)
        ProgressBar(progress: summary.progress, color: .white)
        MutedLine("목표 \(summary.goalKcal.formatted()) kcal")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .padding(margins)

      PeekingFlame.small(summary.flame == .over ? .peekSurprised : .peek)
    }
  }
}

/// 기록 없는 날. 글 묶음은 아래에 붙고, 불꽃이는 그 위 가운데에 선다.
private struct SmallSceneView: View {
  let scene: NoRecordScene
  let margins: EdgeInsets

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .bottomLeading) {
        // 158pt 위젯에서 상자 (37, −5)·0.7배. 아래 글 묶음과의 간격을 지키려고 아래쪽 기준으로 둔다.
        FlameImage(pose: scene.smallPose, scale: 0.7)
          .position(x: geo.size.width / 2 + 5.6, y: geo.size.height - 121)
        VStack(alignment: .leading, spacing: 6) {
          FlameLine(text: scene.smallLine)
          MutedLine(NoRecordScene.footnote)
        }
        .padding(margins)
      }
    }
  }
}

private struct MediumView: View {
  let summary: DaySummary
  let scene: NoRecordScene
  let margins: EdgeInsets

  private static let columnSpacing: CGFloat = 16

  private var pose: FlamePose {
    summary.hasRecord ? FlamePose(mood: summary.flame) : scene.mediumPose
  }

  private var line: String {
    summary.hasRecord ? summary.flameLine : scene.mediumLine
  }

  var body: some View {
    GeometryReader { geo in
      ZStack {
        // 왼쪽 칸 안, 한마디 위. 338pt 위젯에서 상자 (33, 1)·0.85배.
        FlameImage(pose: pose, scale: 0.85)
          .position(x: margins.leading + columnWidth(geo.size) / 2 + 2.3, y: geo.size.height - 106)

        HStack(spacing: Self.columnSpacing) {
          FlameLine(text: line)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

          VStack(alignment: .leading, spacing: 4) {
            KcalHeader(summary: summary)
            KcalHeadline(summary: summary, size: 32)
            MutedLine(
              summary.hasRecord
                ? "\(summary.intakeKcal.formatted()) / \(summary.goalKcal.formatted()) kcal"
                : NoRecordScene.footnote)
            Spacer(minLength: 0)
            PhotoLogButton()
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .padding(margins)
      }
    }
  }

  private func columnWidth(_ size: CGSize) -> CGFloat {
    (size.width - margins.leading - margins.trailing - Self.columnSpacing) / 2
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
      Text("\((summary.isOver ? summary.overKcal : summary.remainKcal).formatted()) kcal")
        .font(.title3.weight(.bold))
        .minimumScaleFactor(0.6)
      Gauge(value: summary.progress) { EmptyView() }
        .gaugeStyle(.accessoryLinear)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
