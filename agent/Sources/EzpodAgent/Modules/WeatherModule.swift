import Foundation
import EzpodCore

/// Current weather from Open-Meteo (no API key) for the configured coordinates.
final class WeatherModule: @unchecked Sendable {
    struct State: Codable, Equatable {
        var temp: Double; var high: Double; var low: Double; var code: Int; var condition: String; var icon: String
        var isDay: Bool; var location: String; var units: String; var updatedAt: Double
    }

    let hub: Hub
    let config: ConfigHolder
    init(hub: Hub, config: ConfigHolder) { self.hub = hub; self.config = config }

    func start() { every(15 * 60) { [self] in await refresh() } }

    static func describe(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("Clear", "sun")
        case 1: return ("Mostly clear", "sun")
        case 2: return ("Partly cloudy", "cloud-sun")
        case 3: return ("Cloudy", "cloud")
        case 45, 48: return ("Fog", "fog")
        case 51, 53, 55, 56, 57: return ("Drizzle", "drizzle")
        case 61, 63, 65, 66, 67, 80, 81, 82: return ("Rain", "rain")
        case 71, 73, 75, 77, 85, 86: return ("Snow", "snow")
        case 95, 96, 99: return ("Thunderstorm", "storm")
        default: return ("—", "cloud")
        }
    }

    func refresh() async {
        let w = config.value.weather
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: String(w.latitude)), .init(name: "longitude", value: String(w.longitude)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            .init(name: "forecast_days", value: "1"), .init(name: "timezone", value: "auto"),
            .init(name: "temperature_unit", value: w.units == "fahrenheit" ? "fahrenheit" : "celsius"),
        ]
        do {
            let (data, _) = try await URLSession.shared.data(from: c.url!)
            guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = o["current"] as? [String: Any], let daily = o["daily"] as? [String: Any] else { return }
            let code = cur["weather_code"] as? Int ?? 0
            let (cond, icon) = Self.describe(code)
            hub.publish("weather", State(
                temp: (cur["temperature_2m"] as? Double ?? 0).rounded(),
                high: ((daily["temperature_2m_max"] as? [Double])?.first ?? 0).rounded(),
                low: ((daily["temperature_2m_min"] as? [Double])?.first ?? 0).rounded(),
                code: code, condition: cond, icon: icon, isDay: (cur["is_day"] as? Int ?? 1) == 1,
                location: w.name, units: w.units, updatedAt: Date().timeIntervalSince1970 * 1000))
        } catch {
            Log.error("weather: \(error.localizedDescription)")
        }
    }
}
