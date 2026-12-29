import SwiftUI
import WidgetKit

/// "사진으로 기록" 바로가기 위젯. 누르면 앱이 열리면서 사진 AI 기록(촬영/앨범 선택)이 바로 뜬다.
/// 내용이 바뀌지 않는 위젯이라 데이터 없이 항목 하나로만 그린다.
struct PhotoLogWidget: Widget {
  let kind = "CalCalPhotoWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: StaticProvider()) { _ in
      PhotoLogEntryView()
    }
    .configurationDisplayName("사진으로 기록")
    .description("탭하면 바로 음식 사진 기록을 시작해요.")
    .supportedFamilies([.systemSmall, .accessoryCircular])
    // 카메라 든 불꽃이를 위젯 기준으로 놓으려고 여백을 직접 둔다.
    .contentMarginsDisabled()
  }
}

struct StaticEntry: TimelineEntry {
  let date: Date
}

struct StaticProvider: TimelineProvider {
  func placeholder(in context: Context) -> StaticEntry { StaticEntry(date: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (StaticEntry) -> Void) {
    completion(StaticEntry(date: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<StaticEntry>) -> Void) {
    completion(Timeline(entries: [StaticEntry(date: Date())], policy: .never))
  }
}

struct PhotoLogEntryView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.widgetContentMargins) private var margins

  var body: some View {
    content
      .dynamicTypeSize(...CalCalType.maxDynamicType)
      .widgetURL(CalCalShared.photoURL)
      .containerBackground(for: .widget) {
        if family == .systemSmall { CalCalColor.card } else { Color.clear }
      }
  }

  @ViewBuilder
  private var content: some View {
    if family == .accessoryCircular {
      ZStack {
        AccessoryWidgetBackground()
        Image(systemName: "camera.fill")
          .font(.title3)
          .widgetAccentable()
      }
      .padding(margins)
    } else {
      GeometryReader { geo in
        ZStack(alignment: .bottomLeading) {
          // 158pt 위젯에서 상자 (34, −1)·0.7배. 글 묶음과의 간격을 지키려고 아래쪽 기준으로 둔다.
          FlameImage(pose: .camera, scale: 0.7)
            .position(x: geo.size.width / 2 + 2.6, y: geo.size.height - 117)
          VStack(alignment: .leading, spacing: 4) {
            Text("사진으로 기록")
              .font(.headline.weight(.bold))
              .foregroundStyle(.white)
            Text("찍으면 바로\n칼로리를 계산해요")
              .font(.footnote.weight(.semibold))
              .foregroundStyle(CalCalColor.muted)
          }
          .padding(margins)
        }
      }
    }
  }
}
