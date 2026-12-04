import Foundation
import SwiftData
import SwiftUI
import UserNotifications
import UIKit
import ActivityKit
import WidgetKit

// MARK: - Live workout state

struct ActiveSet: Codable, Identifiable, Hashable {
    var id = UUID()
    var weight: Double?
    var reps: Int?
    var targetReps: Int
    var done = false
    var percent: Double?
}

struct ActiveExercise: Codable, Identifiable, Hashable {
    var id = UUID()
    var exerciseID: String
    var name: String
    var repMin: Int
    var repMax: Int
    var rest: Int
    var isBarbell: Bool
    var increment: Double
    var adviceText: String
    var adviceKind: String
    var lastText: String
    var percent: Double?
    var sets: [ActiveSet]

    var doneCount: Int { sets.filter(\.done).count }
    var cue: String { ExerciseLibrary.def(exerciseID)?.cue ?? "" }
}

struct ActiveWorkout: Codable {
    var id = UUID()
    var templateID: UUID?
    var name: String
    var isOptional: Bool
    var start: Date
    var exercises: [ActiveExercise]
    var restStart: Date?
    var restEnd: Date?
    var restLabel: String = ""

    var allSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    var doneSets: Int { exercises.reduce(0) { $0 + $1.doneCount } }
    var isResting: Bool { (restEnd ?? .distantPast) > Date() }

    /// First set not done yet.
    var next: (ex: Int, set: Int)? {
        for (i, e) in exercises.enumerated() {
            if let j = e.sets.firstIndex(where: { !$0.done }) { return (i, j) }
        }
        return nil
    }
}

struct WorkoutSummary: Identifiable {
    struct PR: Identifiable { let id = UUID(); let name: String; let weight: Double; let reps: Int; let oneRM: Double }
    let id = UUID()
    let name: String
    let duration: TimeInterval
    let sets: Int
    let volume: Double
    let prs: [PR]
}

// MARK: - Engine

@Observable
@MainActor
final class WorkoutEngine {
    private(set) var active: ActiveWorkout?
    var summary: WorkoutSummary?
    var heartRate: Double?
    var message: String?

    @ObservationIgnored private var activity: Activity<WorkoutActivityAttributes>?
    @ObservationIgnored private let storeKey = "jarvis.activeWorkout"

    init() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let saved = try? JSONDecoder().decode(ActiveWorkout.self, from: data) {
            active = saved
            activity = Activity<WorkoutActivityAttributes>.activities.first
        }
        PhoneConnectivity.shared.onAction = { [weak self] action in self?.handle(action) }
        PhoneConnectivity.shared.onHeartRate = { [weak self] bpm in self?.heartRate = bpm }
        PhoneConnectivity.shared.activate()
    }

    // MARK: Start / finish

    func start(_ t: WorkoutTemplate, sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?) {
        let exercises = t.exercises.map { p -> ActiveExercise in
            let a = Brain.advice(for: p, sessions: sessions, records: records)
            let last = a.last.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: " · ")
            let sets = (0..<p.sets).map { i in
                ActiveSet(weight: a.weight, reps: i < a.reps.count ? a.reps[i] : p.repMin, targetReps: i < a.reps.count ? a.reps[i] : p.repMin, percent: p.percent)
            }
            return ActiveExercise(exerciseID: p.exerciseID, name: p.name, repMin: p.repMin, repMax: p.repMax, rest: p.rest,
                                  isBarbell: p.def?.isBarbell ?? false, increment: p.def?.increment ?? 2.5,
                                  adviceText: a.text, adviceKind: "\(a.kind)", lastText: last, percent: p.percent, sets: sets)
        }
        commit(ActiveWorkout(templateID: t.id, name: t.name, isOptional: t.isOptional, start: .now, exercises: exercises))
        summary = nil
        requestNotifications()
        startActivity()
        if profile?.healthEnabled == true { HealthService.shared.startWatchApp() }
        sync()
    }

    func cancel() {
        commit(nil)
        clearRestNotification()
        endActivity()
        sync()
    }

    /// Saves the workout, detects new records, writes to Health and refreshes the widget.
    @discardableResult
    func finish(context: ModelContext, sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?) -> WorkoutSummary? {
        guard let w = active else { return nil }
        let entries: [LoggedExercise] = w.exercises.compactMap { e in
            let sets = e.sets.filter(\.done).map { LoggedSet(weight: $0.weight ?? 0, reps: $0.reps ?? 0, percent: $0.percent) }.filter { $0.reps > 0 }
            return sets.isEmpty ? nil : LoggedExercise(exerciseID: e.exerciseID, name: e.name, sets: sets)
        }
        guard !entries.isEmpty else {
            message = "Coche au moins une série avant de terminer."
            return nil
        }
        var prs: [WorkoutSummary.PR] = []
        for e in entries {
            let before = Brain.bestOneRM(e.exerciseID, sessions: sessions, records: records)
            guard let best = e.sets.max(by: { $0.oneRM < $1.oneRM }), before > 0, best.oneRM > before + 0.01 else { continue }
            prs.append(.init(name: e.name, weight: best.weight, reps: best.reps, oneRM: best.oneRM))
            context.insert(PersonalRecord(exerciseID: e.exerciseID, exerciseName: e.name, weight: best.weight, reps: best.reps, date: .now, source: .workout))
        }
        let session = WorkoutSession(date: w.start, end: .now, templateID: w.templateID, name: w.name, isOptional: w.isOptional, entries: entries)
        session.avgHeartRate = heartRate
        context.insert(session)
        try? context.save()

        let s = WorkoutSummary(name: w.name, duration: session.duration, sets: session.setCount, volume: session.volume, prs: prs)
        summary = s
        if profile?.healthEnabled == true && !PhoneConnectivity.shared.watchWorkoutRunning {
            let start = w.start, end = session.end
            Task { await HealthService.shared.saveWorkout(start: start, end: end) }
        }
        PhoneConnectivity.shared.send(action: .finishWorkout)
        commit(nil)
        heartRate = nil
        clearRestNotification()
        endActivity()
        sync()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        return s
    }

    // MARK: Editing sets

    func setWeight(_ value: Double?, ex: Int, set: Int) {
        guard var w = active, w.exercises.indices.contains(ex), w.exercises[ex].sets.indices.contains(set) else { return }
        let old = w.exercises[ex].sets[set].weight
        w.exercises[ex].sets[set].weight = value
        // Carry the new weight to the following sets that still had the old one.
        for k in w.exercises[ex].sets.indices where k > set && !w.exercises[ex].sets[k].done && w.exercises[ex].sets[k].weight == old {
            w.exercises[ex].sets[k].weight = value
        }
        commit(w)
        updateActivity()
    }

    func setReps(_ value: Int?, ex: Int, set: Int) {
        guard var w = active, w.exercises.indices.contains(ex), w.exercises[ex].sets.indices.contains(set) else { return }
        w.exercises[ex].sets[set].reps = value
        commit(w)
    }

    func toggle(ex: Int, set: Int) {
        guard var w = active, w.exercises.indices.contains(ex), w.exercises[ex].sets.indices.contains(set) else { return }
        if w.exercises[ex].sets[set].done {
            w.exercises[ex].sets[set].done = false
            commit(w)
            sync()
            return
        }
        if (w.exercises[ex].sets[set].reps ?? 0) <= 0 { w.exercises[ex].sets[set].reps = w.exercises[ex].sets[set].targetReps }
        if w.exercises[ex].sets[set].weight == nil { w.exercises[ex].sets[set].weight = 0 }
        w.exercises[ex].sets[set].done = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let e = w.exercises[ex]
        if w.next != nil {
            w.restStart = .now
            w.restEnd = Date().addingTimeInterval(TimeInterval(e.rest))
            w.restLabel = e.name
            scheduleRestNotification(at: w.restEnd!, next: w)
        } else {
            w.restStart = nil
            w.restEnd = nil
        }
        commit(w)
        updateActivity()
        sync()
    }

    func addSet(ex: Int) {
        guard var w = active, w.exercises.indices.contains(ex) else { return }
        let last = w.exercises[ex].sets.last
        w.exercises[ex].sets.append(ActiveSet(weight: last?.weight, reps: last?.targetReps ?? w.exercises[ex].repMin, targetReps: last?.targetReps ?? w.exercises[ex].repMin, percent: last?.percent))
        commit(w)
        sync()
    }

    func removeSet(ex: Int) {
        guard var w = active, w.exercises.indices.contains(ex), w.exercises[ex].sets.count > 1, w.exercises[ex].sets.last?.done == false else { return }
        w.exercises[ex].sets.removeLast()
        commit(w)
        sync()
    }

    /// Rewrites the remaining sets of an exercise at a % of 1RM.
    func applyPercent(_ pct: Double, oneRM: Double, sets count: Int, ex: Int) {
        guard var w = active, w.exercises.indices.contains(ex) else { return }
        let e = w.exercises[ex]
        let weight = Strength.round(oneRM * pct, to: e.increment)
        let reps = Strength.prescribedReps(atPercent: pct)
        let done = e.sets.filter(\.done)
        let fresh = (0..<max(1, count)).map { _ in ActiveSet(weight: weight, reps: reps, targetReps: reps, percent: pct) }
        w.exercises[ex].sets = done + fresh
        w.exercises[ex].percent = pct
        w.exercises[ex].adviceText = "\(Int((pct * 100).rounded())) % de ton 1RM (\(Fmt.kg(oneRM))) : \(count) × \(reps) à \(Fmt.kg(weight))."
        w.exercises[ex].adviceKind = "percent"
        commit(w)
        updateActivity()
        sync()
    }

    func swap(ex: Int, to def: ExerciseDef, sessions: [WorkoutSession], records: [PersonalRecord]) {
        guard var w = active, w.exercises.indices.contains(ex) else { return }
        let old = w.exercises[ex]
        let p = PlannedExercise(exerciseID: def.id, sets: old.sets.count, repMin: old.repMin, repMax: old.repMax, rest: old.rest, percent: old.percent)
        let a = Brain.advice(for: p, sessions: sessions, records: records)
        w.exercises[ex] = ActiveExercise(exerciseID: def.id, name: def.name, repMin: old.repMin, repMax: old.repMax, rest: old.rest,
                                         isBarbell: def.isBarbell, increment: def.increment, adviceText: a.text, adviceKind: "\(a.kind)",
                                         lastText: a.last.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: " · "),
                                         percent: old.percent,
                                         sets: (0..<old.sets.count).map { i in ActiveSet(weight: a.weight, reps: a.reps[safe: i] ?? old.repMin, targetReps: a.reps[safe: i] ?? old.repMin, percent: old.percent) })
        commit(w)
        sync()
    }

    // MARK: Rest timer

    func addRest(_ seconds: TimeInterval) {
        guard var w = active, let end = w.restEnd else { return }
        let base = max(end, .now)
        w.restEnd = base.addingTimeInterval(seconds)
        if w.restStart == nil { w.restStart = .now }
        commit(w)
        scheduleRestNotification(at: w.restEnd!, next: w)
        updateActivity()
        sync()
    }

    func skipRest() {
        guard var w = active else { return }
        w.restStart = nil
        w.restEnd = nil
        commit(w)
        clearRestNotification()
        updateActivity()
        sync()
    }

    // MARK: Watch

    private func handle(_ action: WatchAction) {
        switch action {
        case .completeSet:
            if let n = active?.next { toggle(ex: n.ex, set: n.set) }
        case .skipRest: skipRest()
        case .addRest: addRest(30)
        case .finishWorkout: break // finishing needs the database: done from the phone.
        }
    }

    private func sync() {
        guard let w = active else {
            PhoneConnectivity.shared.send(.idle)
            return
        }
        let n = w.next
        let e = n.map { w.exercises[$0.ex] }
        let s = n.flatMap { e?.sets[$0.set] }
        PhoneConnectivity.shared.send(WatchWorkoutState(
            active: true, workoutName: w.name, exerciseName: e?.name ?? "Séance terminée",
            setNumber: (n?.set ?? 0) + 1, totalSets: e?.sets.count ?? 0,
            weight: s?.weight ?? 0, reps: s?.reps ?? s?.targetReps ?? 0,
            restEnd: w.isResting ? w.restEnd : nil, doneSets: w.doneSets, allSets: w.allSets))
    }

    // MARK: Persistence

    private func commit(_ w: ActiveWorkout?) {
        active = w
        persist()
    }

    private func persist() {
        if let w = active, let data = try? JSONEncoder().encode(w) {
            UserDefaults.standard.set(data, forKey: storeKey)
        } else {
            UserDefaults.standard.removeObject(forKey: storeKey)
        }
    }

    // MARK: Notifications

    private func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func scheduleRestNotification(at date: Date, next w: ActiveWorkout) {
        let c = UNMutableNotificationContent()
        c.title = "Repos terminé"
        if let n = w.next {
            let e = w.exercises[n.ex], s = e.sets[n.set]
            c.body = "\(e.name) · série \(n.set + 1) : \(Fmt.kg(s.weight ?? 0)) × \(s.reps ?? s.targetReps)"
        } else {
            c.body = "Série suivante !"
        }
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        let t = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rest", content: c, trigger: t))
    }

    private func clearRestNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }

    // MARK: Live Activity

    private func activityState() -> WorkoutActivityAttributes.ContentState? {
        guard let w = active else { return nil }
        let n = w.next
        let e = n.map { w.exercises[$0.ex] }
        let s = n.flatMap { e?.sets[$0.set] }
        let target = s.map { "\(Fmt.kg($0.weight ?? 0)) × \($0.reps ?? $0.targetReps)" } ?? "Termine ta séance"
        return .init(restStart: w.isResting ? w.restStart : nil, restEnd: w.isResting ? w.restEnd : nil,
                     exercise: e?.name ?? w.name, setLabel: n.map { "Série \($0.set + 1)/\(e?.sets.count ?? 0)" } ?? "Bravo",
                     target: target, doneSets: w.doneSets, allSets: w.allSets)
    }

    private func startActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let w = active, let state = activityState() else { return }
        endActivity()
        do {
            activity = try Activity<WorkoutActivityAttributes>.request(attributes: WorkoutActivityAttributes(workoutName: w.name, startedAt: w.start),
                                            content: .init(state: state, staleDate: nil), pushType: nil)
        } catch {
            activity = nil
        }
    }

    private func updateActivity() {
        guard let a = activity, let state = activityState() else { return }
        Task { await a.update(.init(state: state, staleDate: nil)) }
    }

    private func endActivity() {
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil
        Task {
            for a in all { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: Widget

    static func refreshWidget(sessions: [WorkoutSession], templates: [WorkoutTemplate], records: [PersonalRecord], target: Int) {
        let done = Brain.mainSessions(inWeekOf: .now, sessions: sessions).count
        let next = Brain.nextTemplate(templates, sessions: sessions)
        let pr = records.max(by: { $0.date < $1.date })
        WeekSummary(done: done, target: target, streakWeeks: Brain.streak(sessions: sessions, target: target),
                    nextWorkout: next.map { "\($0.name) · \($0.subtitle)" } ?? "Crée ton programme",
                    lastPR: pr.map { "\($0.exerciseName) \(Fmt.kg($0.weight)) × \($0.reps)" } ?? "Aucun record",
                    updated: .now).save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
