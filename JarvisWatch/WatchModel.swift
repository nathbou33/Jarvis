import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// Watch side of the link: receives the live workout from the iPhone and sends actions back.
@Observable
final class WatchModel: NSObject, WCSessionDelegate {
    static let shared = WatchModel()

    var state: WatchWorkoutState = .idle
    var reachable = false
    let workout = WatchWorkoutManager()

    @ObservationIgnored private var restTask: Task<Void, Never>?

    override init() {
        super.init()
        workout.onHeartRate = { [weak self] bpm in self?.sendHeartRate(bpm) }
        workout.onRunningChange = { [weak self] running in self?.sendMessage(["watchWorkout": running]) }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.delegate == nil { s.delegate = self }
        if s.activationState != .activated { s.activate() }
    }

    // MARK: Actions

    func send(_ action: WatchAction) {
        WKInterfaceDevice.current().play(.click)
        sendMessage([WatchAction.key: action.rawValue])
    }

    @ObservationIgnored private var lastHRSent = Date.distantPast

    private func sendHeartRate(_ bpm: Double) {
        guard Date().timeIntervalSince(lastHRSent) > 5 else { return }
        lastHRSent = Date()
        sendMessage(["hr": bpm])
    }

    private func sendMessage(_ message: [String: Any]) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(message, replyHandler: nil, errorHandler: nil)
    }

    // MARK: State

    private func apply(_ new: WatchWorkoutState) {
        let wasActive = state.active
        state = new
        if new.active && !wasActive && !workout.running {
            workout.start()
        }
        if !new.active && wasActive {
            workout.end()
        }
        scheduleRestHaptic(new.restEnd)
    }

    /// Taps the wrist when the rest is over.
    private func scheduleRestHaptic(_ end: Date?) {
        restTask?.cancel()
        guard let end, end > Date() else { return }
        restTask = Task {
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                WKInterfaceDevice.current().play(.notification)
            }
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        DispatchQueue.main.async {
            self.reachable = session.isReachable
            if let s = WatchWorkoutState(dictionary: ctx) { self.apply(s) }
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.reachable = session.isReachable }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let s = WatchWorkoutState(dictionary: applicationContext) else { return }
        DispatchQueue.main.async { self.apply(s) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let s = WatchWorkoutState(dictionary: message) else { return }
        DispatchQueue.main.async { self.apply(s) }
    }
}
