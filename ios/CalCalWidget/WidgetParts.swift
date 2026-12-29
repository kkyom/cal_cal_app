import SwiftUI
import WidgetKit

/// 머리줄. 넘으면 문구만 바꾸고 색은 그대로 둔다.
struct KcalHeader: View {
  let summary: DaySummary

  var body: some View {
    Text(summary.isOver ? "목표보다 더 먹었어요" : "오늘 남은 칼로리")
      .font(.footnote.weight(.bold))
      .foregroundStyle(CalCalColor.muted)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }
}

/// 남은(넘으면 넘은) 칼로리 큰 숫자 + "kcal".
struct KcalHeadline: View {
  let summary: DaySummary
  let size: CGFloat

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 2) {
      // 넘어도 숫자 색은 그대로 둔다. 넘음은 머리줄 문구와 불꽃이 얼굴이 알린다.
      Text((summary.isOver ? summary.overKcal : summary.remainKcal).formatted())
        .font(.system(size: size, weight: .bold, design: .rounded))
        .foregroundStyle(.white)
        .minimumScaleFactor(0.5)
        .lineLimit(1)
        .contentTransition(.numericText())
      Text("kcal")
        .font(.footnote.weight(.bold))
        .foregroundStyle(CalCalColor.muted)
    }
  }
}

/// 흐린 보조 줄(목표, 섭취/목표, "아직 기록 없음").
struct MutedLine: View {
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(.footnote.weight(.bold))
      .foregroundStyle(CalCalColor.muted)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }
}

/// 불꽃이 한마디(15 굵게, 흰색).
struct FlameLine: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.subheadline.weight(.bold))
      .foregroundStyle(.white)
      .lineLimit(2)
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct ProgressBar: View {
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

/// "사진으로 기록" 흰 버튼. 중간 크기부터 위젯 안의 Link 가 따로 동작한다
/// (작은 크기는 widgetURL 하나뿐).
struct PhotoLogButton: View {
  var body: some View {
    Link(destination: CalCalShared.photoURL) {
      Label("사진으로 기록", systemImage: "camera.fill")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(CalCalColor.card)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(.white, in: RoundedRectangle(cornerRadius: 10))
    }
  }
}

/// 로그인 전. 할 일을 알리는 안내라 정보 글자보다 한 단계 얇다.
struct SignedOutView: View {
  let compact: Bool

  var body: some View {
    if compact {
      Image(systemName: "fork.knife")
    } else {
      VStack(alignment: .leading, spacing: 6) {
        Image(systemName: "fork.knife")
          .font(.title3)
        Spacer(minLength: 0)
        Text("먹든말든을 열어\n목표를 설정해주세요")
          .font(.footnote.weight(.semibold))
      }
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
  }
}
