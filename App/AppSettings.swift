import SwiftUI

@Observable
class AppSettings {
  var selectedAlbumID: String? {
    didSet { UserDefaults.standard.set(selectedAlbumID, forKey: "pf_albumID") }
  }
  var selectedAlbumTitle: String {
    didSet { UserDefaults.standard.set(selectedAlbumTitle, forKey: "pf_albumTitle") }
  }
  var showWeather: Bool {
    didSet { UserDefaults.standard.set(showWeather, forKey: "pf_weather") }
  }
  var showDateTime: Bool {
    didSet { UserDefaults.standard.set(showDateTime, forKey: "pf_datetime") }
  }
  var displayMode: DisplayMode {
    didSet { UserDefaults.standard.set(displayMode.rawValue, forKey: "pf_displayMode") }
  }
  var slideDuration: SlideDuration {
    didSet { UserDefaults.standard.set(slideDuration.rawValue, forKey: "pf_duration") }
  }
  var isRunning: Bool = false

  init() {
    selectedAlbumID = UserDefaults.standard.string(forKey: "pf_albumID")
    selectedAlbumTitle = UserDefaults.standard.string(forKey: "pf_albumTitle") ?? "All Photos"
    showWeather = UserDefaults.standard.bool(forKey: "pf_weather")
    showDateTime = UserDefaults.standard.object(forKey: "pf_datetime") as? Bool ?? true
    displayMode = DisplayMode(rawValue: UserDefaults.standard.string(forKey: "pf_displayMode") ?? "") ?? .single
    slideDuration = SlideDuration(rawValue: UserDefaults.standard.integer(forKey: "pf_duration")) ?? .oneMinute
  }

  enum DisplayMode: String, CaseIterable {
    case single = "Single"
    case mosaic = "Mosaic"

    var icon: String {
      switch self {
      case .single: return "photo"
      case .mosaic: return "square.grid.2x2"
      }
    }
  }

  enum SlideDuration: Int, CaseIterable {
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300
    case tenMinutes = 600
    case thirtyMinutes = 1800

    var label: String {
      switch self {
      case .oneMinute: return "1 minute"
      case .twoMinutes: return "2 minutes"
      case .fiveMinutes: return "5 minutes"
      case .tenMinutes: return "10 minutes"
      case .thirtyMinutes: return "30 minutes"
      }
    }
  }
}
