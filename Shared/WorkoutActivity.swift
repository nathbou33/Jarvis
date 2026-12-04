#if os(iOS)
import ActivityKit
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

        var isResting: Bool {
            guard let s = restStart, let e = restEnd else { return false }
            return e > s && e > Date()
        }
    }

    var workoutName: String
    var startedAt: Date
}
#endif
