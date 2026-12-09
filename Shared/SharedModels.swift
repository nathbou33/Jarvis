import Foundation
import SwiftUI

// Code shared by the iPhone app, the Watch app and the widgets.

/// Jarvis colours, usable from every target.
enum JarvisPalette {
    /// Arc-reactor cyan: data, HUD, primary actions.
    static let cyan = Color(red: 0.24, green: 0.94, blue: 1.0)
    /// Deep blue used for glows and gradients.
    static let blue = Color(red: 0.10, green: 0.42, blue: 1.0)
    /// Armor gold: records, achievements.
    static let gold = Color(red: 1.0, green: 0.76, blue: 0.28)
    /// Armor red: rest timer, warnings.
    static let red = Color(red: 1.0, green: 0.27, blue: 0.23)
    /// Success green: completed sets.
    static let green = Color(red: 0.25, green: 1.0, blue: 0.62)
    static let ink = Color(red: 0.01, green: 0.02, blue: 0.04)
    static let panel = Color(red: 0.05, green: 0.08, blue: 0.12)
}

/// App Group shared between the app and the widgets.
/// The identifier is derived from the bundle id so it follows JARVIS_BUNDLE_PREFIX.
enum AppGroup {
    static var id: String {
        var base = Bundle.main.bundleIdentifier ?? "com.nathbou33.jarvis"
        for suffix in [".widgets", ".watchkitapp"] where base.hasSuffix(suffix) {
            base = String(base.dropLast(suffix.count))
        }
        return "group." + base
    }

    /// Falls back to standard defaults when the App Group is not available (e.g. a personal team without the capability).
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

/// Summary the app writes for the home-screen widget.
struct WeekSummary: Codable, Equatable {
    var done: Int
    var target: Int
    var streakWeeks: Int
    var nextWorkout: String
    var lastPR: String
    var updated: Date
    /// Monday → Sunday: trained that day.
    var days: [Bool]?
    /// Exercises of the next workout, e.g. "Développé couché · 4 × 8-10".
    var nextExercises: [String]?
    var nextSymbol: String?
    /// e.g. "Mardi · Pecs & dos · 52 min".
    var lastWorkout: String?
    /// Kilos lifted this week (weight × reps).
    var weekVolume: Double?

    static let placeholder = WeekSummary(done: 2, target: 3, streakWeeks: 4, nextWorkout: "Séance C · Épaules & bras", lastPR: "Développé couché 100 kg × 3", updated: .now,
                                         days: [true, false, true, false, false, false, false],
                                         nextExercises: ["Développé militaire · 4 × 8-10", "Élévations latérales · 3 × 12-15", "Curl barre · 3 × 10-12", "Extension triceps poulie · 3 × 10-12"],
                                         nextSymbol: "figure.strengthtraining.traditional", lastWorkout: "Mercredi · Dos & biceps · 58 min", weekVolume: 18450)

    private static let key = "weekSummary"

    static func load() -> WeekSummary? {
        guard let data = AppGroup.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WeekSummary.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: Self.key) }
    }
}

/// The workout in progress, for the home screen widget (the lock screen uses the Live Activity).
struct LiveWorkoutSnapshot: Codable, Equatable {
    var workoutName: String
    var startedAt: Date
    var exercise: String
    var setLabel: String
    var target: String
    var restStart: Date?
    var restEnd: Date?
    var doneSets: Int
    var allSets: Int
    var canComplete: Bool
    var lastSet: String?
    var isCardio: Bool
    /// Several exercises left: "Autre exercice" is offered.
    var canSwitch: Bool?

    private static let key = "liveWorkout"

    /// Nil when no workout is running (or the saved one is older than 6 h: forgotten workout).
    static func load() -> LiveWorkoutSnapshot? {
        guard let data = AppGroup.defaults.data(forKey: key), let s = try? JSONDecoder().decode(LiveWorkoutSnapshot.self, from: data),
              Date().timeIntervalSince(s.startedAt) < 6 * 3600 else { return nil }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: Self.key) }
    }

    static func clear() {
        AppGroup.defaults.removeObject(forKey: key)
    }

    func resting(at date: Date) -> Bool { !isCardio && (restEnd ?? .distantPast) > date }

    static let placeholder = LiveWorkoutSnapshot(workoutName: "Séance A", startedAt: .now.addingTimeInterval(-1500), exercise: "Développé couché",
                                                 setLabel: "Série 3/4", target: "62,5 kg × 8", restStart: .now, restEnd: .now.addingTimeInterval(90),
                                                 doneSets: 7, allSets: 18, canComplete: true, lastSet: "Faite : 62,5 kg × 9", isCardio: false, canSwitch: true)
}

/// One line of the workout plan shown on the Watch.
struct WatchUpcoming: Codable, Equatable, Hashable {
    var name: String
    var detail: String
    var done: Bool
    var current: Bool
    var cardio: Bool = false
}

/// A phase of a cardio block, as the Watch shows it.
struct WatchPhase: Codable, Equatable, Hashable {
    var label: String
    var seconds: Int
    var target: String
    var hard: Bool
}

/// The cardio block the Watch shows; it computes the current phase itself from `startedAt` and `banked`.
struct WatchCardio: Codable, Equatable {
    var id: String
    var machine: String
    var symbol: String
    var program: String
    var phases: [WatchPhase]
    var startedAt: Date?
    var banked: Double

    var total: Double { Double(phases.reduce(0) { $0 + $1.seconds }) }
    var running: Bool { startedAt != nil }

    func elapsed(at date: Date) -> Double { min(total, banked + (startedAt.map { date.timeIntervalSince($0) } ?? 0)) }

    func phase(at date: Date) -> (index: Int, phase: WatchPhase, left: Double)? {
        var t = elapsed(at: date)
        for (i, p) in phases.enumerated() {
            if t < Double(p.seconds) { return (i, p, Double(p.seconds) - t) }
            t -= Double(p.seconds)
        }
        return nil
    }

    /// Times at which a new phase begins (for wrist taps).
    func boundaries() -> [(date: Date, phase: WatchPhase)] {
        guard let startedAt else { return [] }
        var t = -banked
        var out: [(date: Date, phase: WatchPhase)] = []
        for (i, p) in phases.enumerated() {
            if i > 0 && t > 0 { out.append((startedAt.addingTimeInterval(t), p)) }
            t += Double(p.seconds)
        }
        return out
    }
}

/// State the iPhone sends to the Watch during a workout (WatchConnectivity application context).
struct WatchWorkoutState: Codable, Equatable {
    var active: Bool
    var workoutName: String
    var exerciseName: String
    var setNumber: Int
    var totalSets: Int
    var weight: Double
    var reps: Int
    var restEnd: Date?
    var doneSets: Int
    var allSets: Int
    var workoutStart: Date?
    /// Position of the set shown, sent back with "set done" so edits from the crown land on the right set.
    var exIndex: Int = -1
    var setIndex: Int = -1
    var isWarmup = false
    var isTimed = false
    var increment: Double = 2.5
    var restStart: Date?
    var advice = ""
    var cue = ""
    var lastText = ""
    var machineNote = ""
    var volume: Double = 0
    var upcoming: [WatchUpcoming] = []
    var cardio: WatchCardio?
    /// "par haltère", "total, barre comprise"…
    var loadLabel = ""
    /// "sevens" for a 7-7-7-7 set.
    var technique = ""
    /// Time the user has to leave the gym.
    var deadline: Date?
    /// Current exercise, for its animated demo on the watch.
    var exerciseID = ""
    var muscle = ""

    static let idle = WatchWorkoutState(active: false, workoutName: "", exerciseName: "", setNumber: 0, totalSets: 0, weight: 0, reps: 0,
                                        restEnd: nil, doneSets: 0, allSets: 0)

    var dictionary: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return ["state": data]
    }
}

extension WatchWorkoutState {
    init?(dictionary: [String: Any]) {
        guard let data = dictionary["state"] as? Data,
              let s = try? JSONDecoder().decode(WatchWorkoutState.self, from: data) else { return nil }
        self = s
    }
}

/// What the Watch shows between workouts: the week, the programme, the last record.
struct WatchHome: Codable, Equatable {
    struct Template: Codable, Equatable, Hashable, Identifiable {
        var id: String
        var name: String
        var subtitle: String
        var symbol: String
        var exercises: Int
        var isNext: Bool
    }
    var done: Int
    var target: Int
    var streakWeeks: Int
    var lastPR: String
    var minutes: Int
    var templates: [Template]
    var cardioMachine: String
    var updated: Date

    var dictionary: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return ["home": data]
    }

    init(done: Int, target: Int, streakWeeks: Int, lastPR: String, minutes: Int, templates: [Template], cardioMachine: String, updated: Date) {
        self.done = done; self.target = target; self.streakWeeks = streakWeeks; self.lastPR = lastPR
        self.minutes = minutes; self.templates = templates; self.cardioMachine = cardioMachine; self.updated = updated
    }

    init?(dictionary: [String: Any]) {
        guard let data = dictionary["home"] as? Data,
              let h = try? JSONDecoder().decode(WatchHome.self, from: data) else { return nil }
        self = h
    }
}

/// Actions the Watch sends to the iPhone.
enum WatchAction: String {
    case completeSet, skipRest, addRest, finishWorkout, addSet, startWorkout, startCardio, cardioToggle, cardioFinish, requestState, switchExercise
    static let key = "action"
}

/// An action with its details (edited weight and reps, chosen template…).
struct WatchCommand: Sendable {
    var action: WatchAction
    var weight: Double?
    var reps: Int?
    var ex: Int?
    var set: Int?
    var id: String?
    var minutes: Int?

    init(_ action: WatchAction, weight: Double? = nil, reps: Int? = nil, ex: Int? = nil, set: Int? = nil, id: String? = nil, minutes: Int? = nil) {
        self.action = action; self.weight = weight; self.reps = reps; self.ex = ex; self.set = set; self.id = id; self.minutes = minutes
    }

    init?(dictionary d: [String: Any]) {
        guard let raw = d[WatchAction.key] as? String, let a = WatchAction(rawValue: raw) else { return nil }
        self.init(a, weight: d["weight"] as? Double, reps: d["reps"] as? Int, ex: d["ex"] as? Int, set: d["set"] as? Int,
                  id: d["id"] as? String, minutes: d["minutes"] as? Int)
    }

    var dictionary: [String: Any] {
        var d: [String: Any] = [WatchAction.key: action.rawValue]
        if let weight { d["weight"] = weight }
        if let reps { d["reps"] = reps }
        if let ex { d["ex"] = ex }
        if let set { d["set"] = set }
        if let id { d["id"] = id }
        if let minutes { d["minutes"] = minutes }
        return d
    }
}

/// Weight formatting shared everywhere: "62,5 kg", "PDC" for bodyweight.
enum Fmt {
    static func kg(_ w: Double, unit: Bool = true) -> String {
        if w <= 0 { return "PDC" }
        let s = w.rounded() == w ? String(Int(w)) : String(format: "%.2f", w)
            .replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
            .replacingOccurrences(of: ".", with: ",")
        return unit ? s + " kg" : s
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        let h = s / 3600, m = (s % 3600) / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }
}
