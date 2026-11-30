import Foundation

/// Objectif figé au moment où les parcours sont générés.
struct Plan: Codable, Equatable {
    var sport: Sport
    var type: RouteType
    var distanceKm: Double
    var speedKmh: Double
}

struct Settings: Codable, Equatable {
    var sport: Sport = .run
    var routeType: RouteType = .loop
    var distanceKm: Double = 5
    /// Dernière vitesse utilisée pour chaque sport (clé : `Sport.rawValue`).
    var speeds: [String: Double] = [:]
    var home: Coordinate?
    var voice = true

    func speed(for sport: Sport) -> Double { speeds[sport.rawValue] ?? sport.defaultSpeedKmh }
}

struct SavedRoute: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var sport: Sport
    var type: RouteType
    var speedKmh: Double
    var distance: Double
    var heading: Double
    var coords: [Coordinate]
    var elevation: ElevationProfile?
    var createdAt = Date()
}

struct Activity: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var sport: Sport
    /// s
    var duration: Double
    /// m
    var distance: Double
    var targetSpeedKmh: Double
    var splitKm: Double
    var splits: [Double]
    var points: [TrackPoint]
    var route: [Coordinate]?

    /// m/s
    var averageSpeed: Double { duration > 0 ? distance / duration : 0 }
    /// > 0 : en retard sur l'objectif.
    var delta: Double { duration - distance / (targetSpeedKmh / 3.6) }

    var name: String {
        let hour = Calendar.current.component(.hour, from: date)
        let moment = hour < 11 ? "matinale" : hour < 14 ? "du midi" : hour < 18 ? "de l’après-midi" : "du soir"
        return "\(sport.label) \(moment)"
    }
}

/// Activité en cours, sauvegardée pour survivre à une fermeture de l'app.
struct LiveSnapshot: Codable {
    var plan: Plan
    var route: PlannedRoute
    var tracker: Tracker
}

/// Sauvegarde locale en JSON dans « Application Support ».
struct Store {
    enum File: String { case settings, routes, activities, live }

    private let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Boucle", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private func url(_ file: File) -> URL { directory.appendingPathComponent(file.rawValue + ".json") }

    func load<T: Decodable>(_ file: File, as type: T.Type) -> T? {
        guard let data = try? Data(contentsOf: url(file)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    @discardableResult
    func save<T: Encodable>(_ value: T, to file: File) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        do {
            try data.write(to: url(file), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    func remove(_ file: File) { try? FileManager.default.removeItem(at: url(file)) }
}
