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
    var goalMode: GoalMode = .distance
    var distanceKm: Double = 5
    var durationMin: Double = 30
    /// Dernière vitesse utilisée pour chaque sport (clé : `Sport.rawValue`).
    var speeds: [String: Double] = [:]
    var home: Coordinate?
    var voice = true
    /// Objectif hebdomadaire (km, tous sports confondus).
    var weeklyGoalKm: Double = 15
    /// Matériel utilisé par défaut pour chaque sport (clé : `Sport.rawValue`).
    var defaultGear: [String: UUID] = [:]

    init() {}

    func speed(for sport: Sport) -> Double { speeds[sport.rawValue] ?? sport.defaultSpeedKmh }

    // Lecture tolérante : un réglage absent (ancienne version) prend sa valeur par défaut.
    private enum CodingKeys: String, CodingKey {
        case sport, routeType, goalMode, distanceKm, durationMin, speeds, home, voice, weeklyGoalKm, defaultGear
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        sport = (try? c.decodeIfPresent(Sport.self, forKey: .sport)) ?? d.sport
        routeType = (try? c.decodeIfPresent(RouteType.self, forKey: .routeType)) ?? d.routeType
        goalMode = (try? c.decodeIfPresent(GoalMode.self, forKey: .goalMode)) ?? d.goalMode
        distanceKm = (try? c.decodeIfPresent(Double.self, forKey: .distanceKm)) ?? d.distanceKm
        durationMin = (try? c.decodeIfPresent(Double.self, forKey: .durationMin)) ?? d.durationMin
        speeds = (try? c.decodeIfPresent([String: Double].self, forKey: .speeds)) ?? d.speeds
        home = try? c.decodeIfPresent(Coordinate.self, forKey: .home)
        voice = (try? c.decodeIfPresent(Bool.self, forKey: .voice)) ?? d.voice
        weeklyGoalKm = (try? c.decodeIfPresent(Double.self, forKey: .weeklyGoalKm)) ?? d.weeklyGoalKm
        defaultGear = (try? c.decodeIfPresent([String: UUID].self, forKey: .defaultGear)) ?? d.defaultGear
    }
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

/// Activité en cours, sauvegardée pour survivre à une fermeture de l'app.
struct LiveSnapshot: Codable {
    var plan: Plan
    var route: PlannedRoute
    var tracker: Tracker
}

/// Sauvegarde locale en JSON dans « Application Support ».
struct Store {
    enum File: String { case settings, routes, activities, gear, live }

    private let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Lacet", isDirectory: true)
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
