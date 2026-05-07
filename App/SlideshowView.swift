import SwiftUI
import UIKit

struct MosaicLayout {
  struct Row: Identifiable {
    let id = UUID()
    let photoIndices: [Int]
    let height: CGFloat
  }
  var rows: [Row] = []
}

struct SlideshowView: View {
  var settings: AppSettings
  var photoManager: PhotoLibraryManager
  var weatherManager: WeatherManager

  @State private var photos: [UIImage] = []
  @State private var currentIndex: Int = 0
  @State private var mosaicLayout = MosaicLayout()
  @State private var isLoading = true
  @State private var showControls = false
  @State private var transitionToken = 0
  @State private var viewSize: CGSize = UIScreen.main.bounds.size
  @State private var backImage: UIImage? = nil
  @State private var frontImage: UIImage? = nil
  @State private var frontOpacity: Double = 1.0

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
      .onAppear { viewSize = geo.size }
      .onChange(of: geo.size) { _, size in
        viewSize = size
        if settings.displayMode == .mosaic { updateMosaic() }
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
    .onTapGesture(count: 2) {
      advance()
    }
    .onTapGesture {
      withAnimation(.easeInOut(duration: 0.2)) { showControls.toggle() }
    }
    .task { await loadPhotos() }
    .task {
      try? await Task.sleep(for: .seconds(Double(settings.slideDuration.rawValue)))
      while !Task.isCancelled {
        await MainActor.run { advance() }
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
      ProgressView().tint(.white).scaleEffect(1.4)
      Text("Loading photos…").foregroundStyle(.white.opacity(0.6)).font(.subheadline)
    }
  }

  private var emptyView: some View {
    VStack(spacing: 14) {
      Image(systemName: "photo.slash").font(.system(size: 56)).foregroundStyle(.white.opacity(0.4))
      Text("No photos found").foregroundStyle(.white.opacity(0.5)).font(.title3)
    }
  }

  private func singlePhotoView(geo: GeometryProxy) -> some View {
    ZStack {
      if let back = backImage {
        Image(uiImage: back)
          .resizable()
          .scaledToFill()
          .frame(width: geo.size.width, height: geo.size.height)
          .clipped()
      }
      if let front = frontImage {
        Image(uiImage: front)
          .resizable()
          .scaledToFill()
          .frame(width: geo.size.width, height: geo.size.height)
          .clipped()
          .opacity(frontOpacity)
      }
    }
  }

  private func mosaicView(geo: GeometryProxy) -> some View {
    VStack(spacing: 3) {
      ForEach(mosaicLayout.rows) { row in
        HStack(spacing: 3) {
          ForEach(Array(row.photoIndices.enumerated()), id: \.offset) { _, idx in
            Image(uiImage: photos[idx])
              .resizable()
              .scaledToFill()
              .frame(height: row.height)
              .clipped()
              .id("\(transitionToken)-\(idx)")
              .transition(.opacity)
          }
        }
        .frame(height: row.height)
        .clipped()
      }
    }
    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
    .clipped()
  }

  private func overlaysLayer(geo: GeometryProxy) -> some View {
    VStack {
      Spacer()
      HStack(alignment: .bottom) {
        if settings.showWeather { WeatherOverlayView(weatherManager: weatherManager) }
        Spacer()
        if settings.showDateTime { ClockOverlayView() }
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
            withAnimation { settings.isRunning = false }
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

  private func advanceSingle() {
    guard !photos.isEmpty else { return }
    let nextIndex = (currentIndex + 1) % photos.count
    backImage = frontImage
    frontImage = photos[nextIndex]
    frontOpacity = 0
    currentIndex = nextIndex
    withAnimation(.linear(duration: 2.0)) {
      frontOpacity = 1.0
    }
  }

  private func advance() {
    transitionToken += 1
    guard !photos.isEmpty else { return }
    if settings.displayMode == .single {
      advanceSingle()
    } else {
      updateMosaic()
    }
  }

  private func aspectRatio(for index: Int) -> CGFloat {
    let size = photos[index].size
    return size.width / max(size.height, 1)
  }

  private func updateMosaic() {
    guard !photos.isEmpty else { mosaicLayout = MosaicLayout(); return }
    let spacing: CGFloat = 3
    let width = viewSize.width
    let height = viewSize.height

    // Pick 6–14 photos randomly
    let count = min(photos.count, Int.random(in: 6...14))
    let selected = Array(Array(0..<photos.count).shuffled().prefix(count))

    // Group into rows of 2–3
    var groups: [[Int]] = []
    var i = 0
    while i < selected.count {
      let remaining = selected.count - i
      let perRow = remaining <= 2 ? remaining : Int.random(in: 2...3)
      groups.append(Array(selected[i..<(i + perRow)]))
      i += perRow
    }

    // Compute natural row heights from aspect ratios
    var naturalHeights: [CGFloat] = groups.map { group in
      let totalAspect = group.reduce(0.0) { $0 + aspectRatio(for: $1) }
      let hGaps = CGFloat(group.count - 1) * spacing
      return (width - hGaps) / max(totalAspect, 0.001)
    }

    // Scale heights so they fill the screen vertically
    let vGaps = CGFloat(groups.count - 1) * spacing
    let naturalTotal = naturalHeights.reduce(0, +)
    if naturalTotal > 0 {
      let scale = (height - vGaps) / naturalTotal
      naturalHeights = naturalHeights.map { $0 * scale }
    }

    mosaicLayout = MosaicLayout(rows: zip(groups, naturalHeights).map {
      MosaicLayout.Row(photoIndices: $0.0, height: $0.1)
    })
  }

  private func loadPhotos() async {
    let loaded = await photoManager.loadPhotos(albumID: settings.selectedAlbumID)
    await MainActor.run {
      photos = loaded
      if !loaded.isEmpty {
        currentIndex = Int.random(in: 0..<loaded.count)
        frontImage = loaded[currentIndex]
        frontOpacity = 1.0
        updateMosaic()
      }
      isLoading = false
    }
  }
}
