import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Météo au point de départ, avec un conseil pour la sortie.
public struct Weather: Equatable, Sendable {
    public var temperature: Double
    public var feelsLike: Double
    /// km/h
    public var wind: Double
    /// Code météo WMO.
    public var code: Int
    public var isDay: Bool
    /// Probabilité de pluie la plus forte dans les deux prochaines heures (%).
    public var rainChance: Int
    public var sunrise: Date?
    public var sunset: Date?

    public var summary: String {
        switch code {
        case 0: return isDay ? "Grand soleil" : "Ciel dégagé"
        case 1, 2: return "Éclaircies"
        case 3: return "Couvert"
        case 45, 48: return "Brouillard"
        case 51, 53, 55, 56, 57: return "Bruine"
        case 61, 63, 65, 66, 67, 80, 81, 82: return "Pluie"
        case 71, 73, 75, 77, 85, 86: return "Neige"
        case 95, 96, 99: return "Orages"
        default: return "Variable"
        }
    }

    public var symbol: String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67, 80, 81, 82: return "cloud.rain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.sun.fill"
        }
    }

    /// Conseil pour une sortie qui dure `duration` secondes à partir de `now`.
    public func advice(duration: Double, now: Date = Date()) -> String? {
        if [95, 96, 99].contains(code) { return "Orages annoncés : reporte ta sortie si tu peux." }
        if let sunset, sunset > now, sunset < now.addingTimeInterval(duration) {
            let time = sunset.formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR")))
            return "Il fera nuit vers \(time) : prends une lampe ou un brassard réfléchissant."
        }
        if rainChance >= 60 { return "Pluie probable (\(rainChance) %) : prends un coupe-vent imperméable." }
        if feelsLike >= 28 { return "Il fait chaud : pars avec de l’eau et ralentis un peu l’allure." }
        if feelsLike <= 3 { return "Il fait froid : bonnet, gants et une couche de plus." }
        if wind >= 30 { return "Vent fort (\(Int(wind)) km/h) : pars face au vent, tu rentreras avec." }
        return nil
    }
}

/// Prévisions gratuites d'Open-Meteo, sans clé.
public struct WeatherService: Sendable {
    let client: any HTTPClient
    public init(client: any HTTPClient = URLSessionClient()) { self.client = client }

    private struct Response: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double
            let wind_speed_10m: Double
            let weather_code: Int
            let is_day: Int
            let time: String
        }
        struct Hourly: Decodable {
            let time: [String]
            let precipitation_probability: [Int?]
        }
        struct Daily: Decodable {
            let sunrise: [String]
            let sunset: [String]
        }
        let utc_offset_seconds: Int
        let current: Current
        let hourly: Hourly?
        let daily: Daily?
    }

    public func current(at c: Coordinate) async throws -> Weather {
        let q = String(format: "latitude=%.4f&longitude=%.4f", c.lat, c.lng)
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?\(q)&current=temperature_2m,apparent_temperature,wind_speed_10m,weather_code,is_day&hourly=precipitation_probability&daily=sunrise,sunset&timezone=auto&forecast_days=2") else {
            throw RoutingError("Météo indisponible")
        }
        let (data, status) = try await client.get(url)
        guard status == 200 else { throw RoutingError("Météo indisponible (\(status))") }
        return try Self.parse(data)
    }

    /// Les heures sont données en heure locale du lieu, sans fuseau : on applique le décalage fourni.
    static func parse(_ data: Data) throws -> Weather {
        let r = try JSONDecoder().decode(Response.self, from: data)
        let tz = TimeZone(secondsFromGMT: r.utc_offset_seconds) ?? .current
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let now = f.date(from: r.current.time) ?? Date()
        var rain = 0
        if let h = r.hourly {
            for (t, p) in zip(h.time, h.precipitation_probability) {
                guard let d = f.date(from: t), let p else { continue }
                if d >= now.addingTimeInterval(-3600), d <= now.addingTimeInterval(2 * 3600) { rain = max(rain, p) }
            }
        }
        let sunset = r.daily?.sunset.compactMap { f.date(from: $0) }.first { $0 > now.addingTimeInterval(-3600) }
        let sunrise = r.daily?.sunrise.compactMap { f.date(from: $0) }.first
        return Weather(temperature: r.current.temperature_2m, feelsLike: r.current.apparent_temperature,
                       wind: r.current.wind_speed_10m, code: r.current.weather_code, isDay: r.current.is_day == 1,
                       rainChance: rain, sunrise: sunrise, sunset: sunset)
    }
}
