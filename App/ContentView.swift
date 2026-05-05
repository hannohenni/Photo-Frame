import SwiftUI

struct ContentView: View {
  @State private var settings = AppSettings()
  @State private var photoManager = PhotoLibraryManager()
  @State private var weatherManager = WeatherManager()

  var body: some View {
    if settings.isRunning {
      SlideshowView(settings: settings, photoManager: photoManager, weatherManager: weatherManager)
        .transition(.opacity.animation(.easeInOut(duration: 0.5)))
    } else {
      SetupView(settings: settings, photoManager: photoManager, weatherManager: weatherManager)
        .transition(.opacity.animation(.easeInOut(duration: 0.5)))
    }
  }
}
