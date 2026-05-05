import SwiftUI
import Photos

struct SetupView: View {
  var settings: AppSettings
  var photoManager: PhotoLibraryManager
  var weatherManager: WeatherManager

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 0) {
          headerSection

          VStack(spacing: 16) {
            photosSection
            overlaysSection
            durationSection
            startButton
          }
          .padding(.horizontal, 20)
          .padding(.bottom, 40)
        }
      }
      .background(Color(.systemGroupedBackground))
      .navigationBarHidden(true)
    }
    .task {
      await photoManager.requestAuthorization()
    }
    .onChange(of: settings.showWeather) { _, enabled in
      if enabled { weatherManager.requestLocation() }
    }
  }

  private var headerSection: some View {
    VStack(spacing: 12) {
      Image(systemName: "photo.tv")
        .font(.system(size: 52))
        .foregroundStyle(.tint)
      Text("Photo Frame")
        .font(.system(size: 32, weight: .bold))
      Text("Turn your device into a beautiful digital photo frame")
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(.top, 60)
    .padding(.bottom, 32)
    .padding(.horizontal, 32)
  }

  private var photosSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      sectionHeader("Photos", icon: "photo.stack")

      VStack(spacing: 0) {
        if photoManager.authorizationStatus == .denied || photoManager.authorizationStatus == .restricted {
          HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
              .foregroundStyle(.red)
            Text("Photos access denied. Please enable in Settings.")
              .font(.subheadline)
              .foregroundStyle(.red)
          }
          .padding()
        } else {
          NavigationLink {
            AlbumPickerView(settings: settings, photoManager: photoManager)
          } label: {
            HStack {
              Label("Album", systemImage: "photo.stack.fill")
                .foregroundStyle(.primary)
              Spacer()
              Text(settings.selectedAlbumTitle)
                .foregroundStyle(.secondary)
              Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
            .padding()
          }

          Divider().padding(.leading, 16)

          HStack {
            Label("Display", systemImage: "rectangle.split.2x1")
              .foregroundStyle(.primary)
            Spacer()
            Picker("", selection: Binding(
              get: { settings.displayMode },
              set: { settings.displayMode = $0 }
            )) {
              ForEach(AppSettings.DisplayMode.allCases, id: \.self) { mode in
                Label(mode.rawValue, systemImage: mode.icon).tag(mode)
              }
            }
            .pickerStyle(.segmented)
            .fixedSize()
          }
          .padding()
        }
      }
      .background(Color(.secondarySystemGroupedBackground))
      .clipShape(RoundedRectangle(cornerRadius: 12))
    }
  }

  private var overlaysSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      sectionHeader("Overlays", icon: "square.stack.3d.up")

      VStack(spacing: 0) {
        Toggle(isOn: Binding(
          get: { settings.showDateTime },
          set: { settings.showDateTime = $0 }
        )) {
          Label("Time & Date", systemImage: "clock.fill")
        }
        .padding()

        Divider().padding(.leading, 16)

        VStack(spacing: 0) {
          Toggle(isOn: Binding(
            get: { settings.showWeather },
            set: { settings.showWeather = $0 }
          )) {
            Label("Weather", systemImage: "cloud.sun.fill")
          }
          .padding()

          if settings.showWeather {
            HStack(spacing: 8) {
              Image(systemName: "location.fill")
                .font(.caption)
                .foregroundStyle(.tint)
              Text("Requires location access to show current conditions.")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
          }
        }
      }
      .background(Color(.secondarySystemGroupedBackground))
      .clipShape(RoundedRectangle(cornerRadius: 12))
    }
  }

  private var durationSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      sectionHeader("Photo Duration", icon: "timer")

      HStack {
        Label("Change every", systemImage: "arrow.trianglehead.clockwise")
          .foregroundStyle(.primary)
        Spacer()
        Picker("", selection: Binding(
          get: { settings.slideDuration },
          set: { settings.slideDuration = $0 }
        )) {
          ForEach(AppSettings.SlideDuration.allCases, id: \.self) { d in
            Text(d.label).tag(d)
          }
        }
      }
      .padding()
      .background(Color(.secondarySystemGroupedBackground))
      .clipShape(RoundedRectangle(cornerRadius: 12))
    }
  }

  private var startButton: some View {
    Button {
      withAnimation {
        settings.isRunning = true
      }
    } label: {
      HStack(spacing: 10) {
        Image(systemName: "play.fill")
        Text("Start Photo Frame")
          .fontWeight(.semibold)
      }
      .font(.headline)
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 18)
      .background(
        photoManager.authorizationStatus == .denied ? Color.gray : Color.accentColor
      )
      .clipShape(RoundedRectangle(cornerRadius: 14))
    }
    .disabled(photoManager.authorizationStatus == .denied || photoManager.authorizationStatus == .restricted)
    .padding(.top, 8)
  }

  private func sectionHeader(_ title: String, icon: String) -> some View {
    Label(title, systemImage: icon)
      .font(.footnote.weight(.semibold))
      .foregroundStyle(.secondary)
      .textCase(.uppercase)
      .padding(.bottom, 6)
      .padding(.leading, 4)
  }
}
