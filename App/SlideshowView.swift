import SwiftUI
import UIKit

struct SlideshowView: View {
  var settings: AppSettings
  var photoManager: PhotoLibraryManager
  var weatherManager: WeatherManager

  @State private var photos: [UIImage] = []
  @State private var currentIndex: Int = 0
  @State private var mosaicIndices: [Int] = []
  @State private var isLoading = true
  @State private var showControls = false
  @State private var transitionToken = 0

  var body: some View {
    GeometryReader { geo in
      ZStack {
        Color.black.ignoresSafeArea()

        if isLoading {
          loadingView
        } else if photos.isEmpty {
          emptyView
        } else {
          if settings.displayMode == .single {
            singlePhotoView(geo: geo)
          } else {
            mosaicView(geo: geo)
          }
        }

        overlaysLayer(geo: geo)
        exitButtonLayer
      }
    }
    .ignoresSafeArea()
    .statusBarHidden(true)
    .persistentSystemOverlays(.hidden)
    .onAppear {
      UIApplication.shared.isIdleTimerDisabled = true
      if settings.showWeather { weatherManager.requestLocation() }
    }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
    }
    .onTapGesture {
      withAnimation(.easeInOut(duration: 0.2)) {
        showControls.toggle()
      }
    }
    .task {
      await loadPhotos()
    }
    .task {
      try? await Task.sleep(for: .seconds(Double(settings.slideDuration.rawValue)))
      while !Task.isCancelled {
        await MainActor.run {
          withAnimation(.easeInOut(duration: 1.5)) {
            advance()
          }
        }
        try? await Task.sleep(for: .seconds(Double(settings.slideDuration.rawValue)))
      }
    }
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1800))
        if settings.showWeather { weatherManager.requestLocation() }
      }
    }
  }

  private var loadingView: some View {
    VStack(spacing: 16) {
      ProgressView()
        .tint(.white)
        .scaleEffect(1.4)
      Text("Loading photos…")
        .foregroundStyle(.white.opacity(0.6))
        .font(.subheadline)
    }
  }

  private var emptyView: some View {
    VStack(spacing: 14) {
      Image(systemName: "photo.slash")
        .font(.system(size: 56))
        .foregroundStyle(.white.opacity(0.4))
      Text("No photos found")
        .foregroundStyle(.white.opacity(0.5))
        .font(.title3)
    }
  }

  private func singlePhotoView(geo: GeometryProxy) -> some View {
    Image(uiImage: photos[currentIndex])
      .resizable()
      .scaledToFill()
      .frame(width: geo.size.width, height: geo.size.height)
      .clipped()
      .id(transitionToken)
      .transition(.opacity)
  }

  private func mosaicView(geo: GeometryProxy) -> some View {
    let cols = geo.size.width > 500 ? 3 : 2
    let rows = cols
    let cellW = geo.size.width / CGFloat(cols)
    let cellH = geo.size.height / CGFloat(rows)
    let total = cols * rows

    return VStack(spacing: 0) {
      ForEach(0..<rows, id: \.self) { row in
        HStack(spacing: 0) {
          ForEach(0..<cols, id: \.self) { col in
            let i = row * cols + col
            let photoIdx = i < mosaicIndices.count ? mosaicIndices[i] : 0
            if photoIdx < photos.count {
              Image(uiImage: photos[photoIdx])
                .resizable()
                .scaledToFill()
                .frame(width: cellW, height: cellH)
                .clipped()
                .id("\(transitionToken)-\(i)")
                .transition(.opacity)
            }
          }
        }
      }
    }
    .ignoresSafeArea()
    .onAppear { let _ = total }
  }

  private func overlaysLayer(geo: GeometryProxy) -> some View {
    VStack {
      Spacer()
      HStack(alignment: .bottom) {
        if settings.showWeather {
          WeatherOverlayView(weatherManager: weatherManager)
        }
        Spacer()
        if settings.showDateTime {
          ClockOverlayView()
        }
      }
      .padding(.horizontal, 24)
      .padding(.bottom, max(geo.safeAreaInsets.bottom + 8, 24))
    }
  }

  private var exitButtonLayer: some View {
    VStack {
      HStack {
        if showControls {
          Button {
            withAnimation {
              settings.isRunning = false
            }
          } label: {
            HStack(spacing: 6) {
              Image(systemName: "xmark")
              Text("Exit Frame")
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
          }
          .transition(.opacity.animation(.easeInOut(duration: 0.2)))
          .padding(.top, 60)
          .padding(.leading, 24)
        }
        Spacer()
      }
      Spacer()
    }
  }

  private func advance() {
    transitionToken += 1
    guard !photos.isEmpty else { return }
    if settings.displayMode == .single {
      currentIndex = (currentIndex + 1) % photos.count
    } else {
      updateMosaicIndices()
    }
  }

  private func updateMosaicIndices() {
    guard !photos.isEmpty else { mosaicIndices = []; return }
    let cols = UIScreen.main.bounds.width > 500 ? 3 : 2
    let total = cols * cols
    var shuffled = Array(0..<photos.count).shuffled()
    var result: [Int] = []
    while result.count < total {
      result.append(contentsOf: shuffled.prefix(total - result.count))
      shuffled = shuffled.shuffled()
    }
    mosaicIndices = result
  }

  private func loadPhotos() async {
    let loaded = await photoManager.loadPhotos(albumID: settings.selectedAlbumID)
    await MainActor.run {
      photos = loaded
      if !loaded.isEmpty {
        currentIndex = Int.random(in: 0..<loaded.count)
        updateMosaicIndices()
      }
      isLoading = false
    }
  }
}
