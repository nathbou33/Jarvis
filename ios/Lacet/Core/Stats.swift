import Foundation

/// Totaux d'une semaine (lundi → dimanche).
public struct WeekSummary: Identifiable, Equatable, Sendable {
    public var start: Date
    /// m
    public var distance: Double
    /// s
    public var duration: Double
    public var count: Int
    /// m
    public var elevation: Double
    public var id: Date { start }
}

public struct Totals: Equatable, Sendable {
    public var distance = 0.0
    public var duration = 0.0
    public var count = 0
    public var elevation = 0.0
    public init() {}
}

public struct PacePoint: Identifiable, Equatable, Sendable {
    public var date: Date
    /// s/km
    public var pace: Double
    public var distance: Double
    public var id: Date { date }
}

/// Statistiques de progression.
public enum Stats {
    /// Semaines du lundi au dimanche, en français.
    public static func calendar(timeZone: TimeZone = .current) -> Calendar {
        var c = Calendar(identifier: .iso8601)
        c.locale = Locale(identifier: "fr_FR")
        c.timeZone = timeZone
        return c
    }

    public static func filter(_ activities: [Activity], sport: Sport?) -> [Activity] {
        guard let sport else { return activities }
        return activities.filter { $0.sport == sport }
    }

    public static func startOfWeek(_ date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// Les `count` dernières semaines, de la plus ancienne à la semaine en cours.
    public static func weeks(_ activities: [Activity], count: Int, now: Date, calendar: Calendar) -> [WeekSummary] {
        let current = startOfWeek(now, calendar: calendar)
        var buckets: [Date: WeekSummary] = [:]
        var starts: [Date] = []
        for k in stride(from: count - 1, through: 0, by: -1) {
            guard let s = calendar.date(byAdding: .weekOfYear, value: -k, to: current) else { continue }
            starts.append(s)
            buckets[s] = WeekSummary(start: s, distance: 0, duration: 0, count: 0, elevation: 0)
        }
        for a in activities {
            let s = startOfWeek(a.date, calendar: calendar)
            guard var w = buckets[s] else { continue }
            w.distance += a.distance
            w.duration += a.duration
            w.count += 1
            w.elevation += a.elevationGain ?? 0
            buckets[s] = w
        }
        return starts.compactMap { buckets[$0] }
    }

    /// Totaux depuis `from` (ou depuis toujours).
    public static func totals(_ activities: [Activity], since from: Date? = nil) -> Totals {
        var t = Totals()
        for a in activities where from == nil || a.date >= from! {
            t.distance += a.distance
            t.duration += a.duration
            t.count += 1
            t.elevation += a.elevationGain ?? 0
        }
        return t
    }

    /// Semaines consécutives avec au moins une sortie. La semaine en cours compte si elle
    /// est active ; sinon la série court encore depuis la semaine dernière.
    public static func weekStreak(_ activities: [Activity], now: Date, calendar: Calendar) -> Int {
        let active = Set(activities.map { startOfWeek($0.date, calendar: calendar) })
        var week = startOfWeek(now, calendar: calendar)
        if !active.contains(week) {
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: week) else { return 0 }
            week = previous
        }
        var streak = 0
        while active.contains(week) {
            streak += 1
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: week) else { break }
            week = previous
        }
        return streak
    }

    /// Allure moyenne (s/km) des dernières sorties, de la plus ancienne à la plus récente.
    public static func paceTrend(_ activities: [Activity], sport: Sport, limit: Int = 20) -> [PacePoint] {
        activities
            .filter { $0.sport == sport && $0.distance >= 500 && $0.duration > 0 }
            .sorted { $0.date < $1.date }
            .suffix(limit)
            .map { PacePoint(date: $0.date, pace: $0.duration / ($0.distance / 1000), distance: $0.distance) }
    }
}
