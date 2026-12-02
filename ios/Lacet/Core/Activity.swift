import Foundation

/// Une sortie enregistrée.
public struct Activity: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var date: Date
    public var sport: Sport
    /// Temps en mouvement (s).
    public var duration: Double
    /// m
    public var distance: Double
    public var targetSpeedKmh: Double
    public var splitKm: Double
    /// Durée (s) de chaque tour.
    public var splits: [Double]
    public var points: [TrackPoint]
    /// Parcours prévu.
    public var route: [Coordinate]?

    // Champs ajoutés ensuite : optionnels pour relire les anciennes sauvegardes.
    public var title: String?
    public var notes: String?
    /// Ressenti de 1 (très dur) à 5 (facile).
    public var feeling: Int?
    public var gearID: UUID?
    /// Dénivelé positif mesuré par le GPS (m).
    public var elevationGain: Double?
    /// Meilleurs temps (s) sur les distances de référence, clé `EffortDistance.key`.
    public var efforts: [String: Double]?

    public init(id: UUID = UUID(), date: Date, sport: Sport, duration: Double, distance: Double,
                targetSpeedKmh: Double, splitKm: Double, splits: [Double], points: [TrackPoint],
                route: [Coordinate]? = nil, title: String? = nil, notes: String? = nil, feeling: Int? = nil,
                gearID: UUID? = nil, elevationGain: Double? = nil, efforts: [String: Double]? = nil) {
        self.id = id
        self.date = date
        self.sport = sport
        self.duration = duration
        self.distance = distance
        self.targetSpeedKmh = targetSpeedKmh
        self.splitKm = splitKm
        self.splits = splits
        self.points = points
        self.route = route
        self.title = title
        self.notes = notes
        self.feeling = feeling
        self.gearID = gearID
        self.elevationGain = elevationGain
        self.efforts = efforts
    }

    /// m/s
    public var averageSpeed: Double { duration > 0 ? distance / duration : 0 }
    /// > 0 : en retard sur l'objectif.
    public var delta: Double { duration - distance / (targetSpeedKmh / 3.6) }

    /// « Course du soir », « Vélo matinal »…
    public var defaultName: String {
        let hour = Calendar.current.component(.hour, from: date)
        let feminine = sport != .bike
        let moment: String
        switch hour {
        case ..<11: moment = feminine ? "matinale" : "matinal"
        case ..<14: moment = "du midi"
        case ..<18: moment = "de l’après-midi"
        default: moment = "du soir"
        }
        return "\(sport.label) \(moment)"
    }

    public var name: String {
        if let title, !title.trimmingCharacters(in: .whitespaces).isEmpty { return title }
        return defaultName
    }

    /// Calcule ce qui se déduit de la trace : dénivelé et meilleurs temps.
    public mutating func analyze() {
        elevationGain = Self.elevationGain(points)
        efforts = Records.efforts(points: points, sport: sport)
    }

    /// Dénivelé positif d'après les altitudes GPS : moyenne glissante sur 5 points, seuil de 3 m.
    public static func elevationGain(_ points: [TrackPoint]) -> Double? {
        let raw = points.compactMap(\.ele)
        guard raw.count >= 5 else { return nil }
        let smooth = raw.indices.map { i -> Double in
            let lo = max(0, i - 2), hi = min(raw.count - 1, i + 2)
            return raw[lo...hi].reduce(0, +) / Double(hi - lo + 1)
        }
        var gain = 0.0
        var ref = smooth[0]
        for e in smooth {
            if e - ref >= 3 { gain += e - ref; ref = e } else if ref - e >= 3 { ref = e }
        }
        return gain.rounded()
    }
}

// MARK: - Matériel

public enum GearKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case shoes, bike

    public var id: String { rawValue }
    public var label: String { self == .shoes ? "Chaussures" : "Vélo" }
    public var symbol: String { self == .shoes ? "shoeprints.fill" : "bicycle" }
    /// Kilométrage conseillé avant de changer de chaussures / de réviser le vélo.
    public var defaultLimitKm: Double { self == .shoes ? 700 : 5000 }

    public static func forSport(_ sport: Sport) -> GearKind { sport == .bike ? .bike : .shoes }
}

/// Une paire de chaussures ou un vélo, avec son kilométrage.
public struct Gear: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: GearKind
    /// Kilomètres déjà faits avant d'être ajouté à l'app.
    public var startKm: Double
    public var limitKm: Double
    public var retired: Bool
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, kind: GearKind, startKm: Double = 0, limitKm: Double? = nil,
                retired: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.kind = kind
        self.startKm = startKm
        self.limitKm = limitKm ?? kind.defaultLimitKm
        self.retired = retired
        self.createdAt = createdAt
    }

    /// Kilomètres au compteur.
    public func kilometers(in activities: [Activity]) -> Double {
        startKm + activities.filter { $0.gearID == id }.reduce(0) { $0 + $1.distance } / 1000
    }

    /// Usure de 0 à 1 (et au-delà quand le seuil est dépassé).
    public func wear(in activities: [Activity]) -> Double {
        limitKm > 0 ? kilometers(in: activities) / limitKm : 0
    }
}
