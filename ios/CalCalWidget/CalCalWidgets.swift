import SwiftUI
import WidgetKit

/// 위젯 익스텐션 진입점. Xcode 가 새 타깃을 만들 때 생성하는
/// `CalCalWidgetBundle.swift`(@main) 와 `CalCalWidget.swift` 는 지워야 한다(@main 중복).
@main
struct CalCalWidgets: WidgetBundle {
  var body: some Widget {
    RemainingKcalWidget()
    MacroWidget()
    PhotoLogWidget()
  }
}
