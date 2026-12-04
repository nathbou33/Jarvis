import Foundation
import ActivityKit

/// Le guidage sur l'écran verrouillé et dans la Dynamic Island (Activité en direct).
@MainActor
final class LiveActivityController {
    // « Activity » seul désigne une sortie dans Loop : on précise celui d'ActivityKit
    private var activity: ActivityKit.Activity<LoopNavAttributes>?
    private var lastUpdate = Date.distantPast
    private var lastState: LoopNavAttributes.ContentState?

    func start(title: String, state: LoopNavAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        activity = try? ActivityKit.Activity<LoopNavAttributes>.request(attributes: LoopNavAttributes(title: title),
                                         content: ActivityContent(state: state, staleDate: nil),
                                         pushType: nil)
        lastState = state
        lastUpdate = Date()
    }

    /// Mise à jour au plus toutes les 3 s, sauf si quelque chose d'important change.
    func update(_ state: LoopNavAttributes.ContentState, force: Bool = false) {
        guard let activity else { return }
        let changed = state.instruction != lastState?.instruction || state.paused != lastState?.paused
        guard force || changed || Date().timeIntervalSince(lastUpdate) >= 3 else { return }
        lastUpdate = Date()
        lastState = state
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func end() {
        guard let activity else { return }
        let final = lastState
        Task {
            await activity.end(final.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: .immediate)
        }
        self.activity = nil
    }
}
