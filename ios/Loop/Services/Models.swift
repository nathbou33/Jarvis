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
    /// Guidage GPS virage par virage pendant la sortie.
    var guidance = true
    /// Privilégier des rues jamais empruntées.
    var explore = false
    var musicApp: MusicApp?
    /// Lien d'une playlist (Spotify, Deezer, Apple Music, YouTube Music).
    var playlistURL = ""
    /// Lancer la musique au départ.
    var autoMusic = false
    /// Coureur fantôme à l'allure visée, sur la carte.
    var ghost = true
    /// Carte sombre quand il fait nuit.
    var nightMap = true
    /// Proche à prévenir (sécurité).
    var safetyName = ""
    var safetyPhone = ""
    /// Envoyer un message au proche au départ.
    var safetyNotify = false

    init() {}

    func speed(for sport: Sport) -> Double { speeds[sport.rawValue] ?? sport.defaultSpeedKmh }

    // Lecture tolérante : un réglage absent (ancienne version) prend sa valeur par défaut.
    private enum CodingKeys: String, CodingKey {
        case sport, routeType, goalMode, distanceKm, durationMin, speeds, home, voice, weeklyGoalKm, defaultGear
        case guidance, explore, musicApp, playlistURL, autoMusic
        case ghost, nightMap, safetyName, safetyPhone, safetyNotify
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
        guidance = (try? c.decodeIfPresent(Bool.self, forKey: .guidance)) ?? d.guidance
        explore = (try? c.decodeIfPresent(Bool.self, forKey: .explore)) ?? d.explore
        musicApp = try? c.decodeIfPresent(MusicApp.self, forKey: .musicApp)
        playlistURL = (try? c.decodeIfPresent(String.self, forKey: .playlistURL)) ?? d.playlistURL
        autoMusic = (try? c.decodeIfPresent(Bool.self, forKey: .autoMusic)) ?? d.autoMusic
        ghost = (try? c.decodeIfPresent(Bool.self, forKey: .ghost)) ?? d.ghost
        nightMap = (try? c.decodeIfPresent(Bool.self, forKey: .nightMap)) ?? d.nightMap
        safetyName = (try? c.decodeIfPresent(String.self, forKey: .safetyName)) ?? d.safetyName
        safetyPhone = (try? c.decodeIfPresent(String.self, forKey: .safetyPhone)) ?? d.safetyPhone
        safetyNotify = (try? c.decodeIfPresent(Bool.self, forKey: .safetyNotify)) ?? d.safetyNotify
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
    /// Séance guidée en cours et séance du plan qu'elle valide.
    var workout: Workout?
    var trainingRef: UUID?
}

/// Sauvegarde locale en JSON dans « Application Support ».
struct Store {
    enum File: String { case settings, routes, activities, gear, live, training }

    private let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        // dossier nommé d'après l'ancien nom de l'app : on le garde pour retrouver les sorties enregistrées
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
