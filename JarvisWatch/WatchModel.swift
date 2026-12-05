import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// Watch side of the link: receives the live workout and the home screen from the iPhone, sends actions back.
@Observable
final class WatchModel: NSObject, WCSessionDelegate {
    static let shared = WatchModel()

    var state: WatchWorkoutState = .idle
    var home: WatchHome?
    var reachable = false
    /// Short message under the buttons ("Lancement…", "iPhone injoignable…").
    var notice: String?
    let workout = WatchWorkoutManager()

    @ObservationIgnored private var hapticTask: Task<Void, Never>?
    @ObservationIgnored private let homeKey = "jarvis.watchHome"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: homeKey), let h = try? JSONDecoder().decode(WatchHome.self, from: data) {
            home = h
        }
        workout.onHeartRate = { [weak self] bpm in self?.sendHeartRate(bpm) }
        workout.onRunningChange = { [weak self] running in self?.sendRaw(["watchWorkout": running]) }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.delegate == nil { s.delegate = self }
        if s.activationState != .activated { s.activate() } else { refresh() }
    }

    /// Asks the iPhone for the current workout and home screen.
    func refresh() {
        sendRaw(WatchCommand(.requestState).dictionary)
    }

    // MARK: Actions

    func send(_ action: WatchAction) { send(WatchCommand(action)) }

    func send(_ command: WatchCommand) {
        WKInterfaceDevice.current().play(.click)
        switch command.action {
        case .startWorkout, .startCardio: notice = "Lancement sur l'iPhone…"
        case .finishWorkout: notice = "Enregistrement…"
        default: break
        }
        let message = command.dictionary
        let s = WCSession.default
        guard WCSession.isSupported(), s.activationState == .activated else { return }
        if s.isReachable {
            s.sendMessage(message, replyHandler: { _ in }, errorHandler: { [weak self] _ in
                // Not delivered now: queued, the iPhone gets it as soon as it can.
                s.transferUserInfo(message)
                DispatchQueue.main.async { self?.notice = "iPhone injoignable : action envoyée dès que possible." }
            })
        } else {
            s.transferUserInfo(message)
            notice = "iPhone injoignable : action envoyée dès que possible."
        }
    }

    @ObservationIgnored private var lastHRSent = Date.distantPast

    private func sendHeartRate(_ bpm: Double) {
        guard Date().timeIntervalSince(lastHRSent) > 5 else { return }
        lastHRSent = Date()
        sendRaw(["hr": bpm])
    }

    private func sendRaw(_ message: [String: Any]) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(message, replyHandler: nil, errorHandler: nil)
    }

    // MARK: State

    private func apply(_ new: WatchWorkoutState) {
        let wasActive = state.active
        if new.active != wasActive { notice = nil }
        if new.active && !wasActive { WKInterfaceDevice.current().play(.start) }
        state = new
        if new.active && !workout.running {
            workout.start(cardio: new.allSets == 0 && new.cardio != nil)
        }
        if !new.active && wasActive {
            workout.end()
            WKInterfaceDevice.current().play(.success)
        }
        scheduleHaptics()
    }

    private func apply(home new: WatchHome) {
        home = new
        if let data = try? JSONEncoder().encode(new) { UserDefaults.standard.set(data, forKey: homeKey) }
    }

    /// Wrist taps: 10 s before the end of the rest, at the end of the rest, at each cardio phase.
    private func scheduleHaptics() {
        hapticTask?.cancel()
        var events: [(Date, WKHapticType)] = []
        if let end = state.restEnd {
            events.append((end.addingTimeInterval(-10), .click))
            events.append((end, .notification))
        }
        if let c = state.cardio, let start = c.startedAt {
            for b in c.boundaries() { events.append((b.date, b.phase.hard ? .start : .stop)) }
            events.append((start.addingTimeInterval(c.total - c.banked), .success))
        }
        let upcoming = events.filter { $0.0 > Date() }.sorted { $0.0 < $1.0 }
        guard !upcoming.isEmpty else { return }
        hapticTask = Task {
            for (date, type) in upcoming {
                try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
                if Task.isCancelled { return }
                await MainActor.run { WKInterfaceDevice.current().play(type) }
            }
        }
    }

    private func receive(_ dict: [String: Any]) {
        let s = WatchWorkoutState(dictionary: dict)
        let h = WatchHome(dictionary: dict)
        DispatchQueue.main.async {
            if let h { self.apply(home: h) }
            if let s, s != self.state { self.apply(s) }
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        receive(ctx)
        DispatchQueue.main.async {
            self.reachable = session.isReachable
            self.refresh()
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.reachable = session.isReachable
            if session.isReachable { self.refresh() }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(applicationContext)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        receive(message)
    }
}
