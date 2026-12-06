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

    /// What Réglages › Apple Watch shows to find why the Watch gets nothing.
    struct Status {
        var supported = false
        var activated = false
        var paired = false
        var installed = false
        var reachable = false
    }

    var status: Status {
        guard WCSession.isSupported() else { return Status() }
        let s = WCSession.default
        return Status(supported: true, activated: s.activationState == .activated, paired: s.isPaired,
                      installed: s.isWatchAppInstalled, reachable: s.isReachable)
    }

    /// Sends everything again, even if nothing changed (the Watch app was just installed or relaunched).
    func resend(_ state: WatchWorkoutState) {
        lastState = state
        push(live: state.dictionary)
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

    /// The Watch app was just installed (or the watch was paired): send it the home screen and the workout right away.
    func sessionWatchStateDidChange(_ session: WCSession) {
        if session.activationState == .activated { push(live: lastState?.dictionary) }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable, let live = lastState?.dictionary { push(live: live) }
    }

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
