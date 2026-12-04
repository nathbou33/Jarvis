import Foundation

/// Profil d'itinéraire du serveur OSRM.
public enum RoutingProfile: String, Codable, Sendable {
    case foot, bike
}

public enum Sport: String, Codable, CaseIterable, Identifiable, Sendable {
    case walk, run, bike

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .walk: "Marche"
        case .run: "Course"
        case .bike: "Vélo"
        }
    }

    public var emoji: String {
        switch self {
        case .walk: "🚶"
        case .run: "🏃"
        case .bike: "🚴"
        }
    }

    /// Nom de symbole SF Symbols.
    public var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .run: "figure.run"
        case .bike: "figure.outdoor.cycle"
        }
    }

    public var profile: RoutingProfile { self == .bike ? .bike : .foot }

    /// La course s'exprime en allure (min/km), la marche et le vélo en vitesse (km/h).
    public var usesPace: Bool { self == .run }

    public var defaultSpeedKmh: Double {
        switch self {
        case .walk: 5
        case .run: 10
        case .bike: 20
        }
    }

    /// Vitesses plausibles (km/h), pour signaler une faute de frappe.
    public var plausibleSpeeds: ClosedRange<Double> {
        switch self {
        case .walk: 2...9
        case .run: 5...25
        case .bike: 6...50
        }
    }

    /// Distance entre deux annonces/tours (km).
    public var splitKm: Double { self == .bike ? 5 : 1 }

    public var maxDistanceKm: Double { self == .bike ? 200 : 60 }

    /// Type d'activité reconnu par Strava dans un GPX.
    public var gpxType: String {
        switch self {
        case .walk: "walking"
        case .run: "running"
        case .bike: "cycling"
        }
    }
}

public enum TargetField: String, Codable, Sendable {
    case distance, duration, pace
}

/// Le triangle distance / durée / vitesse : deux valeurs saisies, la troisième se déduit.
public struct Target: Codable, Equatable, Sendable {
    public var distanceKm: Double
    public var durationSec: Double
    public var speedKmh: Double
    /// Les deux derniers champs saisis par l'utilisateur, le plus récent en premier.
    public var recent: [TargetField]

    public init(distanceKm: Double, speedKmh: Double) {
        self.distanceKm = distanceKm
        self.speedKmh = speedKmh
        self.durationSec = .nan
        self.recent = [.distance, .pace]
        solve()
    }

    /// Le champ qui sera recalculé.
    public var computed: TargetField {
        [TargetField.distance, .duration, .pace].first { !recent.contains($0) } ?? .duration
    }

    /// Enregistre une saisie et recalcule le champ dépendant.
    public mutating func set(_ field: TargetField, _ value: Double) {
        switch field {
        case .distance: distanceKm = value
        case .duration: durationSec = value
        case .pace: speedKmh = value
        }
        if recent.first != field { recent = [field, recent.first ?? .distance] }
        solve()
    }

    public mutating func solve() {
        switch computed {
        case .distance: distanceKm = speedKmh * durationSec / 3600
        case .duration: durationSec = speedKmh > 0 ? distanceKm / speedKmh * 3600 : .nan
        case .pace: speedKmh = durationSec > 0 ? distanceKm / (durationSec / 3600) : .nan
        }
    }

    public var isComplete: Bool {
        distanceKm > 0 && durationSec > 0 && speedKmh > 0 && distanceKm.isFinite && speedKmh.isFinite
    }

    /// Nouveau sport : on reprend sa vitesse habituelle et on garde la distance (ou la durée).
    public mutating func switchSport(speedKmh newSpeed: Double) {
        let keep = recent.first { $0 != .pace } ?? .distance
        speedKmh = newSpeed
        recent = [.pace, keep]
        solve()
    }
}

/// Ce que l'utilisateur fixe : la distance, la durée, ou les deux (objectif chrono).
public enum GoalMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case distance, duration, chrono

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .distance: "Distance"
        case .duration: "Durée"
        case .chrono: "Chrono"
        }
    }

    /// Les deux valeurs choisies ; la troisième se calcule.
    public var inputs: [TargetField] {
        switch self {
        case .distance: [.distance, .pace]
        case .duration: [.duration, .pace]
        case .chrono: [.distance, .duration]
        }
    }
}

extension Target {
    public mutating func setMode(_ mode: GoalMode) {
        recent = mode.inputs
        solve()
    }

    /// Change une valeur en gardant le mode : l'autre valeur choisie ne bouge pas.
    public mutating func apply(_ field: TargetField, _ value: Double, mode: GoalMode) {
        switch field {
        case .distance: distanceKm = value
        case .duration: durationSec = value
        case .pace: speedKmh = value
        }
        recent = mode.inputs
        solve()
    }
}

extension Sport {
    /// Raccourcis de distance (km).
    public var distancePresets: [Double] {
        switch self {
        case .walk: [2, 3, 5, 8, 10, 15]
        case .run: [3, 5, 8, 10, 15, 21.1, 42.2]
        case .bike: [10, 20, 30, 50, 80, 100]
        }
    }

    /// Raccourcis de durée (min).
    public var durationPresets: [Double] {
        switch self {
        case .walk: [20, 30, 45, 60, 90, 120]
        case .run: [20, 30, 45, 60, 75, 90]
        case .bike: [30, 45, 60, 90, 120, 180]
        }
    }

    /// Pas des boutons − / + pour la distance (km).
    public var distanceStep: Double { self == .bike ? 5 : 0.5 }
}

/// Mise en forme « à la française ».
public enum Format {
    public static func decimal(_ x: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", x).replacingOccurrences(of: ".", with: ",")
    }

    public static func paceFromSpeed(_ kmh: Double) -> Double { kmh > 0 ? 3600 / kmh : .infinity }
    public static func speedFromPace(_ secPerKm: Double) -> Double { secPerKm > 0 ? 3600 / secPerKm : 0 }

    /// Secondes par km → « 5:30 ».
    public static func pace(_ secPerKm: Double) -> String {
        guard secPerKm.isFinite, secPerKm > 0 else { return "–:––" }
        let s = Int(secPerKm.rounded())
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    /// km/h → « 18,5 » (sans décimale inutile).
    public static func speed(_ kmh: Double) -> String {
        guard kmh.isFinite, kmh > 0 else { return "–" }
        let r = (kmh * 10).rounded() / 10
        return r.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(r)) : decimal(r, 1)
    }

    /// Mètres → « 5,24 km » ou « 850 m ».
    public static func distance(_ m: Double, digits: Int? = nil) -> String {
        guard m.isFinite else { return "–" }
        if m < 1000 { return "\(Int(m.rounded())) m" }
        return decimal(m / 1000, digits ?? (m < 10_000 ? 2 : 1)) + " km"
    }

    /// Secondes → « 1 h 05 » / « 45 min ».
    public static func duration(_ sec: Double) -> String {
        guard sec.isFinite else { return "–" }
        let m = Int((sec / 60).rounded())
        if m < 60 { return "\(m) min" }
        let rest = m % 60
        return "\(m / 60) h" + (rest > 0 ? " " + String(format: "%02d", rest) : "")
    }

    /// Secondes → « 1:05:30 » ou « 05:30 ».
    public static func clock(_ sec: Double) -> String {
        let s = sec.isFinite && sec > 0 ? Int(sec) : 0
        let h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? "\(h):" + String(format: "%02d:%02d", m, r) : String(format: "%02d:%02d", m, r)
    }

    /// Écart absolu → « 0:23 », « 1:05:00 ».
    public static func gap(_ sec: Double) -> String {
        let a = Int(abs(sec.isFinite ? sec : 0).rounded())
        let h = a / 3600, m = (a % 3600) / 60, s = a % 60
        return h > 0 ? "\(h):" + String(format: "%02d:%02d", m, s) : "\(m):" + String(format: "%02d", s)
    }

    /// Durée parlée : « 1 minute 23 secondes ».
    public static func spokenDuration(_ sec: Double) -> String {
        let a = Int(abs(sec).rounded())
        let h = a / 3600, m = (a % 3600) / 60, s = a % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) heure" + (h > 1 ? "s" : "")) }
        if m > 0 { parts.append("\(m) minute" + (m > 1 ? "s" : "")) }
        if s > 0 && h == 0 { parts.append("\(s) seconde" + (s > 1 ? "s" : "")) }
        return parts.isEmpty ? "0 seconde" : parts.joined(separator: " ")
    }

    /// Lit « 5,5 », « 5.5 » ou « 5 » ; nil si vide ou invalide.
    public static func parse(_ text: String) -> Double? {
        let s = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty, s.range(of: #"^\d*\.?\d*$"#, options: .regularExpression) != nil, s != "." else { return nil }
        return Double(s)
    }

    /// Message si la vitesse semble irréaliste pour le sport, sinon nil.
    public static func plausibility(_ sport: Sport, speedKmh: Double) -> String? {
        guard speedKmh.isFinite, speedKmh > 0 else { return "Allure invalide." }
        let name = sport.label.lowercased()
        if speedKmh > sport.plausibleSpeeds.upperBound { return "Cette allure est très rapide pour la \(name), vérifie tes valeurs." }
        if speedKmh < sport.plausibleSpeeds.lowerBound { return "Cette allure est très lente pour la \(name), vérifie tes valeurs." }
        return nil
    }
}
