import Foundation
import SwiftUI

/// XP, levels, badges and weekly challenges. Everything is computed from the user's data, nothing to keep in sync.
enum Gamification {

    // MARK: XP

    /// XP of one workout: presence, work, records, training with friends, and the time goal respected.
    static func xp(for s: WorkoutSession, prs: Int) -> Int {
        var xp = 60 + s.setCount * 4 + Int(s.volume / 1000 * 6) + prs * 40
        if !s.partners.isEmpty { xp += 30 }
        xp += Int(s.cardioMinutes * 2)
        if let t = s.targetMinutes, abs(s.duration / 60 - Double(t)) <= 10 { xp += 20 }
        return xp
    }

    static func totalXP(sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?) -> Int {
        let workoutPRs = Dictionary(grouping: records.filter { $0.source == .workout }) { Calendar.current.startOfDay(for: $0.date) }
        var total = sessions.reduce(0) { t, s in
            t + xp(for: s, prs: workoutPRs[Calendar.current.startOfDay(for: s.date)]?.count ?? 0)
        }
        total += records.filter { $0.source != .workout }.count * 10
        // Completed weekly challenges.
        total += completedChallenges(sessions: sessions, records: records, profile: profile) * 75
        return total
    }

    // MARK: Levels

    struct LevelInfo {
        let level: Int
        let rank: String
        let color: Color
        let xp: Int
        let floor: Int
        let next: Int
        var progress: Double { next > floor ? Double(xp - floor) / Double(next - floor) : 1 }
    }

    static func threshold(_ level: Int) -> Int { level <= 1 ? 0 : Int(120 * pow(Double(level - 1), 1.7)) }

    static func level(xp: Int) -> LevelInfo {
        var l = 1
        while threshold(l + 1) <= xp && l < 99 { l += 1 }
        let (rank, color) = rankFor(l)
        return LevelInfo(level: l, rank: rank, color: color, xp: xp, floor: threshold(l), next: threshold(l + 1))
    }

    static func rankFor(_ level: Int) -> (String, Color) {
        switch level {
        // Not the metals of the strength rank (StrengthRank): these reward regularity.
        case ..<5: ("Recrue", Color(white: 0.75))
        case 5..<10: ("Adepte", Color(red: 0.85, green: 0.55, blue: 0.3))
        case 10..<15: ("Fidèle", Color(red: 0.8, green: 0.85, blue: 0.9))
        case 15..<20: ("Pilier", JarvisPalette.gold)
        case 20..<30: ("Locomotive", JarvisPalette.cyan)
        case 30..<40: ("Phénomène", Color(red: 0.6, green: 0.7, blue: 1))
        case 40..<50: ("Légende", JarvisPalette.red)
        default: ("Iron Legend", JarvisPalette.green)
        }
    }

    // MARK: Badges

    struct Badge: Identifiable {
        let id: String
        let title: String
        let detail: String
        let symbol: String
        let color: Color
        let progress: Double
        var earned: Bool { progress >= 1 }
    }

    /// Longest run of consecutive complete weeks.
    static func bestStreak(sessions: [WorkoutSession], target: Int) -> Int {
        guard let first = sessions.map(\.date).min() else { return 0 }
        var week = Brain.weekStart(first)
        var best = 0, run = 0, guardCount = 0
        while week <= Date() && guardCount < 600 {
            guardCount += 1
            if Brain.mainSessions(inWeekOf: week, sessions: sessions).count >= target { run += 1; best = max(best, run) } else { run = 0 }
            week = Brain.calendar.date(byAdding: .day, value: 7, to: week) ?? Date.distantFuture
        }
        return best
    }

    static func badges(sessions: [WorkoutSession], records: [PersonalRecord], nutrition: [NutritionDay], profile: Profile?, proteinGoal: Double) -> [Badge] {
        let count = sessions.count
        let target = profile?.weeklyTarget ?? 3
        let streak = bestStreak(sessions: sessions, target: target)
        let prCount = records.count
        let tonnage = sessions.reduce(0) { $0 + $1.volume } / 1000
        let bench = Brain.bestOneRM("bench", sessions: sessions, records: records)
        let pull = Brain.history("pullUp", sessions: sessions).flatMap { $0.sets }.filter { $0.weight >= 20 }.count
        let duo = sessions.filter { !$0.partners.isEmpty }.count
        let percentSets = sessions.flatMap { $0.entries.flatMap(\.sets) }.filter { $0.percent != nil }.count
        let hour = { (s: WorkoutSession) in Calendar.current.component(.hour, from: s.date) }
        let early = sessions.contains { hour($0) < 8 }
        let late = sessions.contains { hour($0) >= 21 }
        let marathon = sessions.contains { $0.duration >= 90 * 60 }
        let onTime = sessions.filter { s in s.targetMinutes.map { abs(s.duration / 60 - Double($0)) <= 5 } ?? false }.count
        let proteinDays = nutrition.filter { $0.protein >= proteinGoal * 0.95 && proteinGoal > 0 }.count

        func p(_ v: Double, _ goal: Double) -> Double { min(1, v / goal) }
        let c = JarvisPalette.cyan, g = JarvisPalette.gold, gr = JarvisPalette.green, r = JarvisPalette.red
        return [
            Badge(id: "first", title: "Allumage", detail: "Termine ta première séance", symbol: "power", color: c, progress: p(Double(count), 1)),
            Badge(id: "s10", title: "Régulier", detail: "10 séances", symbol: "10.circle.fill", color: c, progress: p(Double(count), 10)),
            Badge(id: "s25", title: "Habitué", detail: "25 séances", symbol: "25.circle.fill", color: c, progress: p(Double(count), 25)),
            Badge(id: "s50", title: "Machine", detail: "50 séances", symbol: "50.circle.fill", color: g, progress: p(Double(count), 50)),
            Badge(id: "s100", title: "Centurion", detail: "100 séances", symbol: "100.circle.fill", color: g, progress: p(Double(count), 100)),
            Badge(id: "s250", title: "Légende de la salle", detail: "250 séances", symbol: "crown.fill", color: r, progress: p(Double(count), 250)),
            Badge(id: "w2", title: "Lancé", detail: "2 semaines complètes d'affilée", symbol: "flame", color: g, progress: p(Double(streak), 2)),
            Badge(id: "w4", title: "Un mois de feu", detail: "4 semaines complètes d'affilée", symbol: "flame.fill", color: g, progress: p(Double(streak), 4)),
            Badge(id: "w12", title: "Trimestre d'acier", detail: "12 semaines complètes d'affilée", symbol: "shield.fill", color: r, progress: p(Double(streak), 12)),
            Badge(id: "w26", title: "Inarrêtable", detail: "26 semaines complètes d'affilée", symbol: "bolt.shield.fill", color: r, progress: p(Double(streak), 26)),
            Badge(id: "pr1", title: "Premier record", detail: "Enregistre un PR", symbol: "trophy", color: g, progress: p(Double(prCount), 1)),
            Badge(id: "pr10", title: "Chasseur de PR", detail: "10 records", symbol: "trophy.fill", color: g, progress: p(Double(prCount), 10)),
            Badge(id: "pr50", title: "Briseur de limites", detail: "50 records", symbol: "star.circle.fill", color: g, progress: p(Double(prCount), 50)),
            Badge(id: "t10", title: "10 tonnes", detail: "10 t soulevées au total", symbol: "scalemass", color: c, progress: p(tonnage, 10)),
            Badge(id: "t100", title: "100 tonnes", detail: "100 t soulevées au total", symbol: "scalemass.fill", color: g, progress: p(tonnage, 100)),
            Badge(id: "t500", title: "Grue humaine", detail: "500 t soulevées au total", symbol: "building.2.fill", color: r, progress: p(tonnage, 500)),
            Badge(id: "bench100", title: "Club des 100", detail: "1RM de 100 kg au développé couché", symbol: "figure.strengthtraining.traditional", color: r, progress: p(bench, 100)),
            Badge(id: "pull20", title: "Lesté", detail: "Une traction avec 20 kg de lest", symbol: "figure.climbing", color: c, progress: p(Double(pull), 1)),
            Badge(id: "duo1", title: "Binôme", detail: "Une séance avec un ami", symbol: "person.2.fill", color: gr, progress: p(Double(duo), 1)),
            Badge(id: "duo10", title: "Crew", detail: "10 séances entre amis", symbol: "person.3.fill", color: gr, progress: p(Double(duo), 10)),
            Badge(id: "pct", title: "Maître du %", detail: "20 séries en % du 1RM", symbol: "percent", color: c, progress: p(Double(percentSets), 20)),
            Badge(id: "time", title: "Pile à l'heure", detail: "5 séances dans le temps choisi (±5 min)", symbol: "timer", color: gr, progress: p(Double(onTime), 5)),
            Badge(id: "early", title: "Lève-tôt", detail: "Une séance avant 8 h", symbol: "sunrise.fill", color: g, progress: early ? 1 : 0),
            Badge(id: "late", title: "Oiseau de nuit", detail: "Une séance après 21 h", symbol: "moon.stars.fill", color: c, progress: late ? 1 : 0),
            Badge(id: "long", title: "Marathon", detail: "Une séance de 1 h 30", symbol: "hourglass", color: r, progress: marathon ? 1 : 0),
            Badge(id: "prot7", title: "Bâtisseur", detail: "7 jours à ton objectif de protéines", symbol: "fork.knife", color: gr, progress: p(Double(proteinDays), 7)),
        ]
    }

    // MARK: Weekly challenges

    struct Challenge: Identifiable {
        let id: String
        let title: String
        let detail: String
        let symbol: String
        let progress: Double
        let value: String
        var done: Bool { progress >= 1 }
    }

    static func challenges(week: Date = .now, sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?) -> [Challenge] {
        let cal = Brain.calendar
        let start = Brain.weekStart(week)
        let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
        let prevStart = cal.date(byAdding: .day, value: -7, to: start) ?? start
        let inWeek = sessions.filter { $0.date >= start && $0.date < end }
        let prevWeek = sessions.filter { $0.date >= prevStart && $0.date < start }
        let target = profile?.weeklyTarget ?? 3
        let main = inWeek.filter { !$0.isOptional }.count
        let volume = inWeek.reduce(0) { $0 + $1.volume }
        let prevVolume = prevWeek.reduce(0) { $0 + $1.volume }
        let goalVolume = prevVolume > 0 ? prevVolume * 1.05 : 8000
        let prs = records.filter { $0.source == .workout && $0.date >= start && $0.date < end }.count
        let focus = profile?.priorityGroups.first ?? .chest
        var focusSets = 0.0
        for s in inWeek {
            for e in s.entries {
                guard let d = ExerciseLibrary.def(e.exerciseID) else { continue }
                if d.muscle == focus { focusSets += Double(e.sets.count) }
                if d.secondary.contains(focus) { focusSets += Double(e.sets.count) * 0.5 }
            }
        }
        return [
            Challenge(id: "sessions", title: "Objectif semaine", detail: "\(target) séances principales", symbol: "calendar",
                      progress: Double(main) / Double(max(1, target)), value: "\(main)/\(target)"),
            Challenge(id: "volume", title: "Plus fort que la semaine dernière", detail: "Volume +5 % (\(Int(goalVolume / 100) * 100) kg)", symbol: "chart.line.uptrend.xyaxis",
                      progress: volume / goalVolume, value: "\(Int(volume)) kg"),
            Challenge(id: "focus", title: "Focus \(focus.label.lowercased())", detail: "12 séries sur ton muscle prioritaire", symbol: "scope",
                      progress: focusSets / 12, value: "\(Int(focusSets))/12"),
            Challenge(id: "pr", title: "Bats un record", detail: "Un PR pendant une séance", symbol: "trophy.fill",
                      progress: Double(prs), value: prs > 0 ? "Fait" : "0/1"),
        ]
    }

    /// Number of weekly challenges completed since the first workout (current week included).
    static func completedChallenges(sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?) -> Int {
        guard let first = sessions.map(\.date).min() else { return 0 }
        var week = Brain.weekStart(first)
        var n = 0, guardCount = 0
        while week <= Date() && guardCount < 600 {
            guardCount += 1
            n += challenges(week: week, sessions: sessions, records: records, profile: profile).filter(\.done).count
            week = Brain.calendar.date(byAdding: .day, value: 7, to: week) ?? Date.distantFuture
        }
        return n
    }
}
