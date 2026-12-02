import Foundation

/// Distance de référence pour les records (« meilleur 5 km »…).
public struct EffortDistance: Hashable, Sendable, Identifiable {
    public var key: String
    public var label: String
    public var meters: Double
    public var id: String { key }
}

/// Un record personnel.
public struct PersonalRecord: Identifiable, Equatable, Sendable {
    public var key: String
    public var label: String
    public var meters: Double
    /// s
    public var seconds: Double
    public var activityID: UUID
    public var date: Date
    public var id: String { key }
}

/// Un record battu par une nouvelle sortie.
public struct RecordImprovement: Identifiable, Equatable, Sendable {
    public var key: String
    public var label: String
    public var seconds: Double
    /// Ancien record (s), nil si c'est le premier temps sur cette distance.
    public var previous: Double?
    public var id: String { key }
}

public enum Records {
    public static func distances(for sport: Sport) -> [EffortDistance] {
        switch sport {
        case .run:
            return [
                EffortDistance(key: "400m", label: "400 m", meters: 400),
                EffortDistance(key: "1k", label: "1 km", meters: 1000),
                EffortDistance(key: "5k", label: "5 km", meters: 5000),
                EffortDistance(key: "10k", label: "10 km", meters: 10_000),
                EffortDistance(key: "half", label: "Semi", meters: 21_097.5),
                EffortDistance(key: "marathon", label: "Marathon", meters: 42_195),
            ]
        case .walk:
            return [
                EffortDistance(key: "1k", label: "1 km", meters: 1000),
                EffortDistance(key: "5k", label: "5 km", meters: 5000),
                EffortDistance(key: "10k", label: "10 km", meters: 10_000),
                EffortDistance(key: "half", label: "21,1 km", meters: 21_097.5),
            ]
        case .bike:
            return [
                EffortDistance(key: "5k", label: "5 km", meters: 5000),
                EffortDistance(key: "10k", label: "10 km", meters: 10_000),
                EffortDistance(key: "20k", label: "20 km", meters: 20_000),
                EffortDistance(key: "40k", label: "40 km", meters: 40_000),
                EffortDistance(key: "100k", label: "100 km", meters: 100_000),
            ]
        }
    }

    /// Meilleur temps (s) pour parcourir `distance` mètres n'importe où dans la trace.
    /// Fenêtre glissante avec interpolation du point de départ, en O(n).
    public static func bestTime(points: [TrackPoint], distance: Double) -> Double? {
        guard points.count >= 2, distance > 0, let t0 = points.first?.time else { return nil }
        let cum = Geo.cumulative(points.map(\.coordinate))
        guard let total = cum.last, total >= distance else { return nil }
        let t = points.map { $0.time.timeIntervalSince(t0) }
        var best: Double?
        var i = 0
        for j in 1..<points.count where cum[j] >= distance {
            let startD = cum[j] - distance
            while i + 1 < j && cum[i + 1] <= startD { i += 1 }
            let seg = cum[i + 1] - cum[i]
            let f = seg > 0 ? min(1, max(0, (startD - cum[i]) / seg)) : 0
            let tStart = t[i] + f * (t[i + 1] - t[i])
            let dt = t[j] - tStart
            if dt > 0, best == nil || dt < best! { best = dt }
        }
        return best
    }

    /// Meilleurs temps de la trace sur toutes les distances de référence du sport.
    public static func efforts(points: [TrackPoint], sport: Sport) -> [String: Double] {
        var out: [String: Double] = [:]
        for d in distances(for: sport) {
            if let s = bestTime(points: points, distance: d.meters) { out[d.key] = s.rounded() }
        }
        return out
    }

    private static func efforts(of a: Activity) -> [String: Double] {
        a.efforts ?? efforts(points: a.points, sport: a.sport)
    }

    /// Records personnels du sport, distance par distance.
    public static func personal(_ activities: [Activity], sport: Sport) -> [PersonalRecord] {
        let list = activities.filter { $0.sport == sport }
        return distances(for: sport).compactMap { d in
            var best: PersonalRecord?
            for a in list {
                guard let s = efforts(of: a)[d.key] else { continue }
                if best == nil || s < best!.seconds {
                    best = PersonalRecord(key: d.key, label: d.label, meters: d.meters, seconds: s, activityID: a.id, date: a.date)
                }
            }
            return best
        }
    }

    /// Records battus par `activity` par rapport aux sorties précédentes du même sport.
    public static func improvements(by activity: Activity, previous: [Activity]) -> [RecordImprovement] {
        let mine = efforts(of: activity)
        let before = previous.filter { $0.sport == activity.sport && $0.id != activity.id && $0.date < activity.date }
        let bests = personal(before, sport: activity.sport)
        return distances(for: activity.sport).compactMap { d in
            guard let s = mine[d.key] else { return nil }
            let old = bests.first { $0.key == d.key }?.seconds
            guard old == nil || s < old! else { return nil }
            return RecordImprovement(key: d.key, label: d.label, seconds: s, previous: old)
        }
    }

    /// Sortie la plus longue du sport.
    public static func longest(_ activities: [Activity], sport: Sport) -> Activity? {
        activities.filter { $0.sport == sport }.max { $0.distance < $1.distance }
    }
}
