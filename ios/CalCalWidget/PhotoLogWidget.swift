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
    .description("탭하면 바로 음식 사진 AI 기록을 시작해요.")
    .supportedFamilies([.systemSmall, .accessoryCircular])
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
    } else {
      VStack(alignment: .leading, spacing: 4) {
        Image(systemName: "camera.fill")
          .font(.system(size: 26, weight: .semibold))
          .foregroundStyle(.white)
          .widgetAccentable()
        Spacer(minLength: 0)
        Text("사진으로 기록")
          .font(.headline)
          .foregroundStyle(.white)
        Text("찍으면 AI가\n칼로리를 계산해요")
          .font(.footnote)
          .foregroundStyle(CalCalColor.muted)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
  }
}
