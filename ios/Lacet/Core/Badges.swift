import Foundation

/// Un badge à débloquer.
public struct Badge: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    /// Symbole SF Symbols.
    public var symbol: String
    public var unlockedAt: Date?
    /// Avancement de 0 à 1.
    public var progress: Double
    /// « 3 / 5 sorties »
    public var progressText: String

    public var isUnlocked: Bool { unlockedAt != nil }
}

public enum Badges {
    private struct Rule {
        var id, title, detail, symbol: String
        /// Parcourt les sorties dans l'ordre chronologique et renvoie la date de déblocage
        /// et l'avancement.
        var evaluate: ([Activity], Context) -> (Date?, Double, String)
    }

    public struct Context {
        public var savedRoutes: Int
        public var calendar: Calendar
        public init(savedRoutes: Int, calendar: Calendar) {
            self.savedRoutes = savedRoutes
            self.calendar = calendar
        }
    }

    private static func count(_ n: Int, unit: String) -> ([Activity], Context) -> (Date?, Double, String) {
        { list, _ in
            let date = list.count >= n ? list[n - 1].date : nil
            return (date, min(1, Double(list.count) / Double(n)), "\(min(list.count, n)) / \(n) \(unit)")
        }
    }

    private static func cumulative(km: Double) -> ([Activity], Context) -> (Date?, Double, String) {
        { list, _ in
            var total = 0.0
            for a in list {
                total += a.distance / 1000
                if total >= km { return (a.date, 1, "\(Int(km)) / \(Int(km)) km") }
            }
            return (nil, min(1, total / km), "\(Int(total)) / \(Int(km)) km")
        }
    }

    private static func single(_ sport: Sport?, km: Double) -> ([Activity], Context) -> (Date?, Double, String) {
        { list, _ in
            let pool = list.filter { sport == nil || $0.sport == sport }
            if let a = pool.first(where: { $0.distance >= km * 1000 - 50 }) { return (a.date, 1, "Fait") }
            let best = pool.map(\.distance).max() ?? 0
            return (nil, min(1, best / (km * 1000)), "Record : \(Format.distance(best, digits: 1))")
        }
    }

    private static func first(where test: @escaping (Activity, Context) -> Bool) -> ([Activity], Context) -> (Date?, Double, String) {
        { list, ctx in
            if let a = list.first(where: { test($0, ctx) }) { return (a.date, 1, "Fait") }
            return (nil, 0, "Pas encore")
        }
    }

    private static let rules: [Rule] = [
        Rule(id: "first", title: "Premier pas", detail: "Termine ta première sortie", symbol: "figure.walk", evaluate: count(1, unit: "sortie")),
        Rule(id: "five", title: "Habitué", detail: "Termine 5 sorties", symbol: "star.fill", evaluate: count(5, unit: "sorties")),
        Rule(id: "twentyfive", title: "Accro", detail: "Termine 25 sorties", symbol: "flame.fill", evaluate: count(25, unit: "sorties")),
        Rule(id: "km100", title: "Centurion", detail: "100 km au total", symbol: "point.topleft.down.to.point.bottomright.curvepath", evaluate: cumulative(km: 100)),
        Rule(id: "km1000", title: "Mille bornes", detail: "1 000 km au total", symbol: "globe.europe.africa.fill", evaluate: cumulative(km: 1000)),
        Rule(id: "run5k", title: "5 km", detail: "Cours 5 km d’une traite", symbol: "figure.run", evaluate: single(.run, km: 5)),
        Rule(id: "run10k", title: "10 km", detail: "Cours 10 km d’une traite", symbol: "figure.run", evaluate: single(.run, km: 10)),
        Rule(id: "half", title: "Semi-marathonien", detail: "Cours 21,1 km", symbol: "medal.fill", evaluate: single(.run, km: 21.0975)),
        Rule(id: "marathon", title: "Marathonien", detail: "Cours 42,2 km", symbol: "crown.fill", evaluate: single(.run, km: 42.195)),
        Rule(id: "bike50", title: "Rouleur", detail: "50 km à vélo en une sortie", symbol: "bicycle", evaluate: single(.bike, km: 50)),
        Rule(id: "bike100", title: "Grand fond", detail: "100 km à vélo en une sortie", symbol: "bicycle", evaluate: single(.bike, km: 100)),
        Rule(id: "walk10", title: "Randonneur", detail: "10 km de marche en une sortie", symbol: "figure.hiking", evaluate: single(.walk, km: 10)),
        Rule(id: "early", title: "Lève-tôt", detail: "Une sortie commencée avant 7 h", symbol: "sunrise.fill",
             evaluate: first { a, ctx in ctx.calendar.component(.hour, from: a.date) < 7 }),
        Rule(id: "night", title: "Oiseau de nuit", detail: "Une sortie commencée après 21 h", symbol: "moon.stars.fill",
             evaluate: first { a, ctx in ctx.calendar.component(.hour, from: a.date) >= 21 }),
        Rule(id: "climber", title: "Grimpeur", detail: "300 m de dénivelé en une sortie", symbol: "mountain.2.fill",
             evaluate: first { a, _ in (a.elevationGain ?? 0) >= 300 }),
        Rule(id: "metronome", title: "Métronome", detail: "Finis à moins de 15 s de ton objectif (2 km min.)", symbol: "stopwatch.fill",
             evaluate: first { a, _ in a.distance >= 2000 && abs(a.delta) <= 15 }),
        Rule(id: "faster", title: "Plus vite que prévu", detail: "1 minute d’avance sur ton objectif", symbol: "hare.fill",
             evaluate: first { a, _ in a.distance >= 1000 && a.delta <= -60 }),
        Rule(id: "week3", title: "Semaine pleine", detail: "3 sorties dans la même semaine", symbol: "calendar",
             evaluate: { list, ctx in
                 var perWeek: [Date: Int] = [:]
                 var best = 0
                 for a in list {
                     let w = Stats.startOfWeek(a.date, calendar: ctx.calendar)
                     perWeek[w, default: 0] += 1
                     best = max(best, perWeek[w]!)
                     if perWeek[w]! >= 3 { return (a.date, 1, "Fait") }
                 }
                 return (nil, Double(best) / 3, "\(best) / 3 cette semaine-là")
             }),
        Rule(id: "streak4", title: "Régularité", detail: "Sors 4 semaines d’affilée", symbol: "flame.circle.fill",
             evaluate: { list, ctx in
                 var weeks: [Date] = []
                 for a in list {
                     let w = Stats.startOfWeek(a.date, calendar: ctx.calendar)
                     if weeks.last != w { weeks.append(w) }
                     var run = 1
                     var i = weeks.count - 1
                     while i > 0, let prev = ctx.calendar.date(byAdding: .weekOfYear, value: -1, to: weeks[i]), weeks[i - 1] == prev {
                         run += 1
                         i -= 1
                     }
                     if run >= 4 { return (a.date, 1, "Fait") }
                 }
                 let current = Stats.weekStreak(list, now: Date(), calendar: ctx.calendar)
                 return (nil, Double(current) / 4, "\(current) / 4 semaines")
             }),
        Rule(id: "record", title: "Record battu", detail: "Améliore un de tes records", symbol: "trophy.fill",
             evaluate: { list, _ in
                 for (i, a) in list.enumerated() where i > 0 {
                     if Records.improvements(by: a, previous: Array(list[..<i])).contains(where: { $0.previous != nil }) {
                         return (a.date, 1, "Fait")
                     }
                 }
                 return (nil, 0, "Pas encore")
             }),
        Rule(id: "collector", title: "Collectionneur", detail: "Enregistre 5 parcours favoris", symbol: "bookmark.fill",
             evaluate: { _, ctx in
                 (ctx.savedRoutes >= 5 ? Date() : nil, min(1, Double(ctx.savedRoutes) / 5), "\(min(ctx.savedRoutes, 5)) / 5 parcours")
             }),
    ]

    /// Tous les badges, avec leur état.
    public static func evaluate(_ activities: [Activity], context: Context) -> [Badge] {
        let chronological = activities.sorted { $0.date < $1.date }
        return rules.map { rule in
            let (date, progress, text) = rule.evaluate(chronological, context)
            return Badge(id: rule.id, title: rule.title, detail: rule.detail, symbol: rule.symbol,
                         unlockedAt: date, progress: progress, progressText: text)
        }
    }

    /// Badges débloqués par l'ajout de `activity`.
    public static func newlyUnlocked(by activity: Activity, previous: [Activity], context: Context) -> [Badge] {
        let before = Set(evaluate(previous, context: context).filter(\.isUnlocked).map(\.id))
        return evaluate(previous + [activity], context: context).filter { $0.isUnlocked && !before.contains($0.id) }
    }
}
