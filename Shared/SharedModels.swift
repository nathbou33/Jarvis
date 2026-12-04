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

    static let placeholder = WeekSummary(done: 2, target: 3, streakWeeks: 4, nextWorkout: "Séance C · Épaules & bras", lastPR: "Développé couché 100 kg × 3", updated: .now)

    private static let key = "weekSummary"

    static func load() -> WeekSummary? {
        guard let data = AppGroup.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WeekSummary.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: Self.key) }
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

    static let idle = WatchWorkoutState(active: false, workoutName: "", exerciseName: "", setNumber: 0, totalSets: 0, weight: 0, reps: 0, restEnd: nil, doneSets: 0, allSets: 0)

    var dictionary: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return ["state": data]
    }

    init(active: Bool, workoutName: String, exerciseName: String, setNumber: Int, totalSets: Int, weight: Double, reps: Int, restEnd: Date?, doneSets: Int, allSets: Int) {
        self.active = active; self.workoutName = workoutName; self.exerciseName = exerciseName
        self.setNumber = setNumber; self.totalSets = totalSets; self.weight = weight; self.reps = reps
        self.restEnd = restEnd; self.doneSets = doneSets; self.allSets = allSets
    }

    init?(dictionary: [String: Any]) {
        guard let data = dictionary["state"] as? Data,
              let s = try? JSONDecoder().decode(WatchWorkoutState.self, from: data) else { return nil }
        self = s
    }
}

/// Actions the Watch sends to the iPhone.
enum WatchAction: String {
    case completeSet, skipRest, addRest, finishWorkout
    static let key = "action"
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
