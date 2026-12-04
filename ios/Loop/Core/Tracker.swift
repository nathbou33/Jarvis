import Foundation

/// Position GPS reçue pendant l'activité.
public struct Fix: Sendable {
    public var coordinate: Coordinate
    /// Précision horizontale (m).
    public var accuracy: Double
    public var altitude: Double?
    public var time: Date

    public init(coordinate: Coordinate, accuracy: Double, altitude: Double? = nil, time: Date) {
        self.coordinate = coordinate
        self.accuracy = accuracy
        self.altitude = altitude
        self.time = time
    }
}

public struct TrackPoint: Codable, Equatable, Sendable {
    public var lat: Double
    public var lng: Double
    public var time: Date
    public var ele: Double?

    public var coordinate: Coordinate { Coordinate(lat, lng) }
}

/// Un « tour » terminé (1 km à pied, 5 km à vélo).
public struct SplitEvent: Equatable, Sendable {
    public var index: Int
    public var km: Double
    public var seconds: Double
}

public struct LiveStats: Sendable {
    public var elapsed: Double
    public var distance: Double
    /// m/s
    public var averageSpeed: Double
    /// Écart au temps visé pour la distance déjà faite : > 0 en retard, < 0 en avance.
    public var delta: Double
    public var remaining: Double?
    public var progress: Double?
    public var projectedTotal: Double?
    public var targetTotal: Double?
    /// Distance au parcours si on en est sorti, sinon 0.
    public var offRoute: Double
}

/// Enregistre une activité et la compare à l'objectif. Type valeur : facile à sauvegarder.
public struct Tracker: Codable, Sendable {
    public static let maxAccuracy = 40.0   // m : positions trop imprécises ignorées
    public static let minStep = 4.0        // m : en dessous, c'est du bruit GPS
    public static let maxSpeed = 30.0      // m/s : au-delà, saut GPS aberrant
    public static let offRouteLimit = 50.0 // m

    public private(set) var route: [Coordinate]?
    private var routeCum: [Double]
    public private(set) var routeLength: Double
    /// m/s
    public private(set) var targetSpeed: Double
    public private(set) var splitEvery: Double
    public private(set) var points: [TrackPoint] = []
    public private(set) var distance: Double = 0
    public private(set) var splits: [Double] = []
    private var lastSplitTime: Double = 0
    public private(set) var along: Double = 0
    public private(set) var offRoute: Double = 0
    public private(set) var startedAt: Date?
    private var pausedTotal: TimeInterval = 0
    public private(set) var pausedAt: Date?
    private var last: TrackPoint?
    private var jumpVotes = 0

    public init(route: [Coordinate]?, targetSpeedKmh: Double, splitKm: Double = 1) {
        let r = (route?.count ?? 0) > 1 ? route : nil
        self.route = r
        routeCum = r.map(Geo.cumulative) ?? []
        routeLength = routeCum.last ?? 0
        targetSpeed = targetSpeedKmh / 3.6
        splitEvery = splitKm * 1000
    }

    public var isPaused: Bool { pausedAt != nil }

    /// Nouveau tracé à suivre (recalcul après un écart, retour au départ…) : la progression
    /// repart du début de ce tracé, la distance déjà parcourue est gardée.
    public mutating func replaceRoute(_ coords: [Coordinate]) {
        guard coords.count > 1 else { return }
        route = coords
        routeCum = Geo.cumulative(coords)
        routeLength = routeCum.last ?? 0
        along = 0
        offRoute = 0
        jumpVotes = 0
    }

    public mutating func start(at date: Date) { startedAt = date }

    public mutating func pause(at date: Date) {
        if pausedAt == nil { pausedAt = date }
    }

    public mutating func resume(at date: Date) {
        guard let p = pausedAt else { return }
        pausedTotal += date.timeIntervalSince(p)
        pausedAt = nil
        last = nil // la distance parcourue pendant la pause ne compte pas
    }

    /// Temps écoulé hors pauses (s).
    public func elapsed(at date: Date) -> Double {
        guard let s = startedAt else { return 0 }
        let end = pausedAt ?? date
        return max(0, end.timeIntervalSince(s) - pausedTotal)
    }

    /// Ajoute une position GPS ; renvoie les tours terminés.
    @discardableResult
    public mutating func add(_ fix: Fix) -> [SplitEvent] {
        guard startedAt != nil, pausedAt == nil else { return [] }
        let p = fix.coordinate
        updateProgress(p)
        let point = TrackPoint(lat: p.lat, lng: p.lng, time: fix.time, ele: fix.altitude)
        guard let previous = last else {
            last = point
            points.append(point)
            return []
        }
        if fix.accuracy > Self.maxAccuracy { return [] }
        let d = Geo.distance(previous.coordinate, p)
        let dt = fix.time.timeIntervalSince(previous.time)
        if d < max(Self.minStep, fix.accuracy * 0.3) { return [] }
        if dt > 0, d / dt > Self.maxSpeed { return [] }

        distance += d
        last = point
        points.append(point)

        var events: [SplitEvent] = []
        let now = elapsed(at: fix.time)
        while distance >= Double(splits.count + 1) * splitEvery {
            let seconds = now - lastSplitTime
            splits.append(seconds)
            lastSplitTime = now
            events.append(SplitEvent(index: splits.count, km: Double(splits.count) * splitEvery / 1000, seconds: seconds))
        }
        return events
    }

    /// Position sur le parcours : on cherche d'abord près de la dernière position connue.
    private mutating func updateProgress(_ p: Coordinate) {
        guard let route else { return }
        let lo = Geo.index(in: routeCum, atMost: along - 150)
        let hi = Geo.index(in: routeCum, atMost: along + 1500) + 1
        let near = Geo.nearest(on: route, cumulative: routeCum, to: p, segments: lo..<max(lo + 1, hi))
        if near.distance <= Self.offRouteLimit {
            jumpVotes = 0
            offRoute = near.distance
            along = max(along, near.along)
            return
        }
        // Loin de la portion attendue : est-on sur une autre partie du parcours (raccourci) ?
        let global = Geo.nearest(on: route, cumulative: routeCum, to: p)
        offRoute = min(near.distance, global.distance)
        if global.distance <= Self.offRouteLimit {
            jumpVotes += 1 // on ne « saute » qu'après 3 positions concordantes
            if jumpVotes >= 3 { along = global.along; jumpVotes = 0 }
        } else {
            jumpVotes = 0
        }
    }

    public var isOffRoute: Bool { route != nil && offRoute > Self.offRouteLimit }

    /// Vitesse récente (m/s) sur les ~30 dernières secondes.
    public func currentSpeed(at date: Date) -> Double {
        guard points.count >= 2, let lastPoint = points.last, date.timeIntervalSince(lastPoint.time) <= 15 else { return 0 }
        var d = 0.0
        var i = points.count - 1
        while i > 0, lastPoint.time.timeIntervalSince(points[i - 1].time) <= 30 {
            d += Geo.distance(points[i - 1].coordinate, points[i].coordinate)
            i -= 1
        }
        let dt = lastPoint.time.timeIntervalSince(points[i].time)
        return dt >= 5 ? d / dt : 0
    }

    public func stats(at date: Date) -> LiveStats {
        let elapsed = elapsed(at: date)
        let avg = elapsed > 0 ? distance / elapsed : 0
        let expected = distance / targetSpeed
        let remaining = route != nil ? max(0, routeLength - along) : nil
        // part faite = distance parcourue / (parcourue + restante) : reste juste après un recalcul
        let progress = remaining.map { r in distance + r > 0 ? min(1, distance / (distance + r)) : 0 }
        let etaSpeed = avg > 0.5 ? avg : targetSpeed
        return LiveStats(
            elapsed: elapsed,
            distance: distance,
            averageSpeed: avg,
            delta: elapsed - expected,
            remaining: remaining,
            progress: progress,
            projectedTotal: remaining.map { elapsed + $0 / etaSpeed },
            targetTotal: route != nil ? routeLength / targetSpeed : nil,
            offRoute: isOffRoute ? offRoute : 0
        )
    }
}
