import Foundation
import WatchConnectivity

/// iPhone side of the iPhone ↔ Apple Watch link.
final class PhoneConnectivity: NSObject, WCSessionDelegate {
    static let shared = PhoneConnectivity()

    var onCommand: (@MainActor (WatchCommand) -> Void)?
    var onHeartRate: (@MainActor (Double) -> Void)?
    /// True while the Watch records the workout itself (it then saves it to Health).
    private(set) var watchWorkoutRunning = false
    private var lastState: WatchWorkoutState?
    private var lastHome: WatchHome?

    func activate() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.delegate == nil { s.delegate = self }
        if s.activationState != .activated { s.activate() }
    }

    /// The live workout (or `.idle`).
    func send(_ state: WatchWorkoutState) {
        guard state != lastState else { return }
        lastState = state
        push(live: state.dictionary)
    }

    /// The week, the programme and the last record, for the Watch home screen.
    func send(home: WatchHome) {
        lastHome = home
        push(live: nil)
    }

    /// The application context holds both the live state and the home screen; the live state also goes as a message for speed.
    private func push(live: [String: Any]?) {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        var ctx: [String: Any] = lastState?.dictionary ?? WatchWorkoutState.idle.dictionary
        if let home = lastHome { ctx.merge(home.dictionary) { a, _ in a } }
        ctx["sent"] = Date().timeIntervalSince1970
        try? s.updateApplicationContext(ctx)
        if let live, s.isReachable { s.sendMessage(live, replyHandler: nil, errorHandler: nil) }
    }

    private func receive(_ message: [String: Any]) {
        if let c = WatchCommand(dictionary: message) {
            Task { @MainActor in self.onCommand?(c) }
        }
        if let bpm = message["hr"] as? Double {
            Task { @MainActor in self.onHeartRate?(bpm) }
        }
        if let running = message["watchWorkout"] as? Bool {
            watchWorkoutRunning = running
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated { push(live: nil) }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        receive(message)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        receive(message)
        replyHandler(["ok": true])
    }

    /// Actions queued while the iPhone was out of reach.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        receive(userInfo)
    }
}
