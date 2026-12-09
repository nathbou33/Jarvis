#if os(iOS)
import ActivityKit
import AppIntents
import Foundation

/// Live Activity shown on the lock screen and in the Dynamic Island during a workout.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Rest window; nil while a set is in progress.
        var restStart: Date?
        var restEnd: Date?
        var exercise: String
        /// e.g. "Série 2/4"
        var setLabel: String
        /// e.g. "62,5 kg × 8"
        var target: String
        var doneSets: Int
        var allSets: Int
        /// The next set can be validated from the lock screen (false for cardio and once everything is done).
        var canComplete: Bool?
        /// The set just done, e.g. "Faite : 60 kg × 10".
        var lastSet: String?
        var isCardio: Bool?
        /// Several exercises left: the "other exercise" button is shown.
        var canSwitch: Bool?

        var isResting: Bool {
            guard let s = restStart, let e = restEnd else { return false }
            return e > s && e > Date()
        }
    }

    var workoutName: String
    var startedAt: Date
}

// MARK: - Lock screen buttons

/// The buttons of the Live Activity. iOS runs them inside the Titan app, even closed or with the phone locked:
/// the app validates the set, starts the rest and updates the Live Activity.
@MainActor
enum LiveActivityActions {
    /// Set by the workout engine when the app starts.
    static var handler: ((WatchAction) -> Void)?

    static func run(_ action: WatchAction) {
        handler?(action)
    }
}

struct CompleteSetIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Valider la série"
    static var description = IntentDescription("Valide la série affichée et lance le repos.")
    static var isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.run(.completeSet)
        return .result()
    }
}

struct SwitchExerciseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Autre exercice"
    static var description = IntentDescription("Passe à l'exercice suivant pas encore fini (machine prise…).")
    static var isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.run(.switchExercise)
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Passer le repos"
    static var isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.run(.skipRest)
        return .result()
    }
}

struct AddRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "30 s de repos en plus"
    static var isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityActions.run(.addRest)
        return .result()
    }
}
#endif
