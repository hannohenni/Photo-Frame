import SwiftUI

struct WeatherOverlayView: View {
  var weatherManager: WeatherManager

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: weatherManager.symbol)
        .font(.system(size: 26))
        .symbolRenderingMode(.multicolor)
      VStack(alignment: .leading, spacing: 1) {
        Text(weatherManager.temperature)
          .font(.system(size: 30, weight: .semibold, design: .rounded))
        Text(weatherManager.condition)
          .font(.system(size: 12, weight: .medium))
          .opacity(0.85)
      }
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .background(.black.opacity(0.45))
    .clipShape(RoundedRectangle(cornerRadius: 16))
  }
}
