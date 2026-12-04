import Foundation
import WatchConnectivity

/// iPhone side of the iPhone ↔ Apple Watch link.
final class PhoneConnectivity: NSObject, WCSessionDelegate {
    static let shared = PhoneConnectivity()

    var onAction: (@MainActor (WatchAction) -> Void)?
    var onHeartRate: (@MainActor (Double) -> Void)?
    /// True while the Watch records the workout itself (it then saves it to Health).
    private(set) var watchWorkoutRunning = false
    private var lastState: WatchWorkoutState?

    func activate() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.delegate == nil { s.delegate = self }
        if s.activationState != .activated { s.activate() }
    }

    func send(_ state: WatchWorkoutState) {
        lastState = state
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        try? s.updateApplicationContext(state.dictionary)
        if s.isReachable { s.sendMessage(state.dictionary, replyHandler: nil, errorHandler: nil) }
    }

    func send(action: WatchAction) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage([WatchAction.key: action.rawValue], replyHandler: nil, errorHandler: nil)
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated, let s = lastState { send(s) }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        if let raw = message[WatchAction.key] as? String, let action = WatchAction(rawValue: raw) {
            Task { @MainActor in self.onAction?(action) }
        }
        if let bpm = message["hr"] as? Double {
            Task { @MainActor in self.onHeartRate?(bpm) }
        }
        if let running = message["watchWorkout"] as? Bool {
            watchWorkoutRunning = running
        }
    }
}
