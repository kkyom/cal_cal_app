import SwiftUI

/// 위젯 불꽃이 그림. Assets.xcassets 의 `flame_*` 벡터(SVG)이며, Figma "불꽃이"·
/// "불꽃이 · 위젯 포즈" 컴포넌트를 그대로 내보낸 136×120 상자다(불꽃 중심은 상자 x 60 부근).
enum FlamePose: String {
  case beforeRecord = "flame_before_record"
  case started = "flame_started"
  case growing = "flame_growing"
  case reached = "flame_reached"
  /// 넘음 모양 중 "찌그러짐".
  case over = "flame_over"
  /// 외알 안경으로 지켜본다.
  case watch = "flame_watch"
  case fading = "flame_fading"
  /// 카메라를 든 자라는 중 몸통. 앱 `FlameMascotProp.camera`와 같은 그림을 어두운 바탕용 색으로
  /// 바꿨다(흰 몸체·잉크 렌즈, Figma 24-1d).
  case camera = "flame_camera"
  /// 오른쪽 가장자리에서 내다본다(눈이 왼쪽으로 쏠림).
  case peek = "flame_peek"
  case peekSurprised = "flame_peek_surprised"
  /// 왼쪽 가장자리에서 내다본다(눈이 오른쪽으로 쏠림).
  case peekRight = "flame_peek_right"
  case peekSurprisedRight = "flame_peek_surprised_right"
  case peekWatchRight = "flame_peek_watch_right"

  static let boxSize = CGSize(width: 136, height: 120)

  /// 기록한 날 상태별 모습(중간 위젯 왼쪽).
  init(mood: FlameMood) {
    switch mood {
    case .growing: self = .growing
    case .reached: self = .reached
    case .over: self = .over
    case .started, .beforeRecord, .missedYesterday: self = .started
    }
  }

  /// 빼꼼 포즈에서 가장자리 쪽 눈(상자 좌표의 중심, 가로 반폭).
  /// 오른쪽 빼꼼은 오른눈, 왼쪽 빼꼼은 왼눈이다. 외알 안경 포즈의 왼눈은 감은 눈 선이다.
  var peekEye: (center: CGPoint, halfWidth: CGFloat)? {
    switch self {
    case .peek: return (CGPoint(x: 61.44, y: 88.44), 4.44)
    case .peekSurprised: return (CGPoint(x: 61.5, y: 87.5), 5.5)
    case .peekRight: return (CGPoint(x: 58.44, y: 88.44), 4.44)
    case .peekSurprisedRight: return (CGPoint(x: 58.5, y: 87.5), 5.5)
    case .peekWatchRight: return (CGPoint(x: 58.5, y: 88.5), 5.5)
    default: return nil
    }
  }
}

/// 불꽃이 상자를 [scale] 배로 그린다. 꾸밈 그림이라 VoiceOver 는 건너뛴다(한마디 글이 따로 있다).
struct FlameImage: View {
  let pose: FlamePose
  let scale: CGFloat

  var body: some View {
    Image(pose.rawValue)
      .resizable()
      .frame(width: FlamePose.boxSize.width * scale, height: FlamePose.boxSize.height * scale)
      .accessibilityHidden(true)
  }
}

/// 위젯 가장자리에서 기울어 내다보는 불꽃이. 위젯 전체를 덮는 층으로 얹는다
/// (위젯 설정에 `contentMarginsDisabled()` 가 있어야 가장자리에 붙는다).
///
/// 상자가 아니라 눈을 기준으로 놓는다. 놀란 눈처럼 얼굴이 바뀌어도 눈이 가장자리에서
/// 같은 거리에 오고, 머리줄·숫자 사이 띠를 벗어나지 않는다(Figma 9절 C·D1′).
struct PeekingFlame: View {
  let pose: FlamePose
  /// 내다보는 가장자리.
  let edge: HorizontalEdge
  /// 가장자리에서 눈 바깥 끝까지.
  let eyeInset: CGFloat
  /// 위젯 위에서 눈 중심까지.
  let eyeY: CGFloat
  let scale: CGFloat
  /// 시계 방향이 +. Figma 회전값과 부호가 반대다.
  let degrees: Double

  var body: some View {
    GeometryReader { geo in
      FlameImage(pose: pose, scale: scale)
        .rotationEffect(.degrees(degrees))
        .position(boxCenter(in: geo.size))
    }
  }

  /// 눈이 놓일 자리에서, 상자 가운데→눈 벡터를 줄이고 돌린 만큼 되돌아가면 상자 가운데다.
  private func boxCenter(in size: CGSize) -> CGPoint {
    guard let eye = pose.peekEye else {
      return CGPoint(x: size.width / 2, y: size.height / 2)
    }
    let half = eye.halfWidth * scale
    let eyeX = edge == .trailing ? size.width - eyeInset - half : eyeInset + half
    let dx = (eye.center.x - FlamePose.boxSize.width / 2) * scale
    let dy = (eye.center.y - FlamePose.boxSize.height / 2) * scale
    let a = CGFloat(degrees) * .pi / 180
    let rx: CGFloat = dx * cos(a) - dy * sin(a)
    let ry: CGFloat = dx * sin(a) + dy * cos(a)
    return CGPoint(x: eyeX - rx, y: eyeY - ry)
  }
}

extension PeekingFlame {
  /// 작은 "남은 칼로리" 위젯: 오른쪽 위에서 숫자 줄 위로 내다본다.
  static func small(_ pose: FlamePose) -> PeekingFlame {
    PeekingFlame(pose: pose, edge: .trailing, eyeInset: 7.7, eyeY: 59, scale: 0.72, degrees: -16)
  }

  /// 중간 "탄단지" 위젯: 왼쪽 가장자리에서 머리줄과 숫자 사이로 내다본다.
  static func macro(_ pose: FlamePose) -> PeekingFlame {
    PeekingFlame(pose: pose, edge: .leading, eyeInset: 7.6, eyeY: 66, scale: 0.6, degrees: 16)
  }
}
