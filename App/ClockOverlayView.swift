import SwiftUI

struct ClockOverlayView: View {
  @State private var now = Date()

  private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  var body: some View {
    VStack(alignment: .trailing, spacing: 2) {
      Text(now, format: .dateTime.hour().minute())
        .font(.system(size: 42, weight: .semibold, design: .rounded))
        .monospacedDigit()
      Text(now, format: .dateTime.weekday(.wide).day().month(.wide))
        .font(.system(size: 13, weight: .medium))
        .opacity(0.85)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .background(.black.opacity(0.45))
    .clipShape(RoundedRectangle(cornerRadius: 16))
    .onReceive(clockTimer) { date in
      now = date
    }
  }
}
