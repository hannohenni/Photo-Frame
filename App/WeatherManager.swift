import CoreLocation
import Foundation

@Observable
class WeatherManager: NSObject {
  var temperature: String = "--"
  var condition: String = ""
  var symbol: String = "cloud.fill"
  var locationStatus: CLAuthorizationStatus = .notDetermined

  private let locationManager = CLLocationManager()
  private var pendingFetch = false

  override init() {
    super.init()
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    locationStatus = locationManager.authorizationStatus
  }

  func requestLocation() {
    let status = locationManager.authorizationStatus
    if status == .notDetermined {
      locationManager.requestWhenInUseAuthorization()
    } else if status == .authorizedWhenInUse || status == .authorizedAlways {
      locationManager.requestLocation()
    }
  }

  private func fetchWeather(lat: Double, lon: Double) {
    let useFahrenheit = Locale.current.measurementSystem == .us
    let unit = useFahrenheit ? "fahrenheit" : "celsius"
    let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code&temperature_unit=\(unit)"
    guard let url = URL(string: urlStr) else { return }

    Task {
      do {
        let (data, _) = try await URLSession.shared.data(from: url)
        let response = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        let temp = response.current.temperature2m
        let code = response.current.weatherCode
        let suffix = useFahrenheit ? "°F" : "°C"
        await MainActor.run {
          self.temperature = "\(Int(temp.rounded()))\(suffix)"
          self.symbol = Self.symbol(for: code)
          self.condition = Self.description(for: code)
        }
      } catch {}
    }
  }

  private static func symbol(for code: Int) -> String {
    switch code {
    case 0: return "sun.max.fill"
    case 1, 2: return "cloud.sun.fill"
    case 3: return "cloud.fill"
    case 45, 48: return "cloud.fog.fill"
    case 51, 53, 55: return "cloud.drizzle.fill"
    case 61, 63, 65: return "cloud.rain.fill"
    case 71, 73, 75, 77: return "cloud.snow.fill"
    case 80, 81, 82: return "cloud.heavyrain.fill"
    case 85, 86: return "cloud.snow.fill"
    case 95: return "cloud.bolt.fill"
    case 96, 99: return "cloud.bolt.rain.fill"
    default: return "cloud.fill"
    }
  }

  private static func description(for code: Int) -> String {
    switch code {
    case 0: return "Clear Sky"
    case 1: return "Mostly Clear"
    case 2: return "Partly Cloudy"
    case 3: return "Overcast"
    case 45, 48: return "Foggy"
    case 51, 53, 55: return "Drizzle"
    case 61, 63, 65: return "Rain"
    case 71, 73, 75: return "Snow"
    case 77: return "Sleet"
    case 80, 81, 82: return "Showers"
    case 85, 86: return "Snow Showers"
    case 95: return "Thunderstorm"
    case 96, 99: return "Heavy Thunderstorm"
    default: return "Cloudy"
    }
  }
}

extension WeatherManager: CLLocationManagerDelegate {
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let loc = locations.first else { return }
    fetchWeather(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    locationStatus = manager.authorizationStatus
    if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
      manager.requestLocation()
    }
  }
}

private struct OpenMeteoResponse: Decodable {
  let current: Current
  struct Current: Decodable {
    let temperature2m: Double
    let weatherCode: Int
    enum CodingKeys: String, CodingKey {
      case temperature2m = "temperature_2m"
      case weatherCode = "weather_code"
    }
  }
}
