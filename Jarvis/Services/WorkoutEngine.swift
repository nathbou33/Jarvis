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
    var isWarmup = false
}

/// Someone lifting in this workout. The user is always the first member.
struct CrewMember: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var colorIndex: Int
    var isMe: Bool

    static func me(_ name: String) -> CrewMember { CrewMember(id: UUID(), name: name.isEmpty ? "Moi" : name, colorIndex: 0, isMe: true) }
}

/// One person's sets on one exercise.
struct Lane: Codable, Identifiable, Hashable {
    var id = UUID()
    var memberID: UUID
    var adviceText: String
    var adviceKind: String
    var lastText: String
    var sets: [ActiveSet]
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
    var percent: Double?
    var lanes: [Lane]

    /// The user's own lane.
    var sets: [ActiveSet] { lanes.first?.sets ?? [] }
    var adviceText: String { lanes.first?.adviceText ?? "" }
    var adviceKind: String { lanes.first?.adviceKind ?? "" }
    var lastText: String { lanes.first?.lastText ?? "" }
    var allDone: Bool { lanes.allSatisfy { $0.sets.allSatisfy(\.done) } }
    var doneCount: Int { lanes.reduce(0) { $0 + $1.sets.filter(\.done).count } }
    var setCount: Int { lanes.reduce(0) { $0 + $1.sets.count } }
    var cue: String { ExerciseLibrary.def(exerciseID)?.cue ?? "" }
}

struct ActiveWorkout: Codable {
    var id = UUID()
    var templateID: UUID?
    var name: String
    var isOptional: Bool
    var start: Date
    var exercises: [ActiveExercise]
    var crew: [CrewMember]
    var targetMinutes: Int?
    /// Friends training on their own iPhone (two-phone mode).
    var remotePartners: [String] = []
    var restStart: Date?
    var restEnd: Date?
    var restLabel: String = ""

    var allSets: Int { exercises.reduce(0) { $0 + $1.setCount } }
    var doneSets: Int { exercises.reduce(0) { $0 + $1.doneCount } }
    var isResting: Bool { (restEnd ?? .distantPast) > Date() }
    var isGroup: Bool { crew.count > 1 }

    /// Next set to do: first unfinished exercise, the person who has done the fewest sets on it.
    var next: (ex: Int, lane: Int, set: Int)? {
        for (i, e) in exercises.enumerated() {
            let open = e.lanes.indices.filter { e.lanes[$0].sets.contains { !$0.done } }
            guard let l = open.min(by: { e.lanes[$0].sets.filter(\.done).count < e.lanes[$1].sets.filter(\.done).count }),
                  let j = e.lanes[l].sets.firstIndex(where: { !$0.done }) else { continue }
            return (i, l, j)
        }
        return nil
    }

    /// The user's next set (Apple Watch).
    var myNext: (ex: Int, set: Int)? {
        for (i, e) in exercises.enumerated() {
            if let j = e.sets.firstIndex(where: { !$0.done }) { return (i, j) }
        }
        return nil
    }

    func member(_ lane: Lane) -> CrewMember? { crew.first { $0.id == lane.memberID } }

    var myVolume: Double {
        exercises.reduce(0) { t, e in
            t + e.sets.filter { $0.done && !$0.isWarmup }.reduce(0) { $0 + ($1.weight ?? 0) * Double($1.reps ?? 0) }
        }
    }
}

struct WorkoutSummary: Identifiable {
    struct PR: Identifiable { let id = UUID(); let who: String; let name: String; let weight: Double; let reps: Int; let oneRM: Double }
    struct Score: Identifiable { let id = UUID(); let name: String; let volume: Double; let sets: Int; let prs: Int; let isMe: Bool; let colorIndex: Int }
    let id = UUID()
    let name: String
    let date: Date
    let duration: TimeInterval
    let targetMinutes: Int?
    let sets: Int
    let volume: Double
    let prs: [PR]
    let scores: [Score]
    let xp: Int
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
    @ObservationIgnored private let storeKey = "jarvis.activeWorkout.v2"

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

    /// Starts a workout from a plan already fitted to the chosen duration.
    func start(name: String, templateID: UUID?, isOptional: Bool, plan: [PlannedExercise], targetMinutes: Int?,
               friends: [Friend], sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?,
               remotePartners: [String] = []) {
        let me = CrewMember.me(profile?.name ?? "")
        let crew = [me] + friends.enumerated().map { i, f in CrewMember(id: f.id, name: f.name, colorIndex: f.colorIndex == 0 ? i + 1 : f.colorIndex, isMe: false) }
        let warm = Prefs.warmups
        let exercises = plan.enumerated().map { index, p -> ActiveExercise in
            let warmCount = warm ? SessionPlanner.warmupCount(at: index, in: plan) : 0
            var lanes = [lane(for: p, member: me, advice: Brain.advice(for: p, sessions: sessions, records: records), warmups: warmCount)]
            for f in friends {
                lanes.append(lane(for: p, member: crew.first { $0.id == f.id } ?? me,
                                  advice: Brain.advice(for: p, friend: f, sessions: sessions), warmups: warmCount))
            }
            return ActiveExercise(exerciseID: p.exerciseID, name: p.name, repMin: p.repMin, repMax: p.repMax, rest: p.rest,
                                  isBarbell: p.def?.isBarbell ?? false, increment: p.def?.increment ?? 2.5, percent: p.percent, lanes: lanes)
        }
        commit(ActiveWorkout(templateID: templateID, name: name, isOptional: isOptional, start: .now, exercises: exercises,
                             crew: crew, targetMinutes: targetMinutes, remotePartners: remotePartners))
        summary = nil
        message = nil
        requestNotifications()
        startActivity()
        if profile?.healthEnabled == true { HealthService.shared.startWatchApp() }
        sync()
        if let first = active?.next, let w = active {
            VoiceCoach.shared.say("C'est parti. \(w.name). On commence par \(describe(first, in: w)).")
        }
    }

    private func lane(for p: PlannedExercise, member: CrewMember, advice a: Brain.Advice, warmups: Int) -> Lane {
        let last = a.last.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: " · ")
        var sets: [ActiveSet] = []
        if let w = a.weight, w > 0 {
            sets += warmupSets(work: w, count: warmups, increment: p.def?.increment ?? 2.5, isBarbell: p.def?.isBarbell ?? false)
        }
        sets += (0..<p.sets).map { i in
            let r = i < a.reps.count ? a.reps[i] : p.repMin
            return ActiveSet(weight: a.weight, reps: r, targetReps: r, percent: p.percent)
        }
        return Lane(memberID: member.id, adviceText: a.text, adviceKind: "\(a.kind)", lastText: last, sets: sets)
    }

    /// Ramp-up sets: ~50 % × 8, ~70 % × 4, ~85 % × 2 of the work weight (the last ones when fewer).
    private func warmupSets(work: Double, count: Int, increment: Double, isBarbell: Bool) -> [ActiveSet] {
        guard count > 0, work >= 20 else { return [] }
        let ramp: [(Double, Int)] = [(0.5, 8), (0.7, 4), (0.85, 2)]
        return ramp.suffix(count).compactMap { pct, reps in
            var w = Strength.round(work * pct, to: max(increment, 2.5))
            if isBarbell { w = max(20, w) }
            guard w < work else { return nil }
            return ActiveSet(weight: w, reps: reps, targetReps: reps, isWarmup: true)
        }
    }

    func cancel() {
        commit(nil)
        clearRestNotification()
        VoiceCoach.shared.cancelTimers()
        endActivity()
        sync()
    }

    /// Saves the workout (and friends' sets), detects new records, writes to Health and refreshes the widget.
    @discardableResult
    func finish(context: ModelContext, sessions: [WorkoutSession], records: [PersonalRecord], friends: [Friend], profile: Profile?) -> WorkoutSummary? {
        guard let w = active else { return nil }
        func logged(_ memberID: UUID) -> [LoggedExercise] {
            w.exercises.compactMap { e in
                guard let lane = e.lanes.first(where: { $0.memberID == memberID }) else { return nil }
                let sets = lane.sets.filter { $0.done && !$0.isWarmup }
                    .map { LoggedSet(weight: $0.weight ?? 0, reps: $0.reps ?? 0, percent: $0.percent) }.filter { $0.reps > 0 }
                return sets.isEmpty ? nil : LoggedExercise(exerciseID: e.exerciseID, name: e.name, sets: sets)
            }
        }
        guard let me = w.crew.first else { return nil }
        let entries = logged(me.id)
        guard !entries.isEmpty else {
            message = "Coche au moins une de tes séries avant de terminer."
            return nil
        }
        var prs: [WorkoutSummary.PR] = []
        for e in entries {
            let before = Brain.bestOneRM(e.exerciseID, sessions: sessions, records: records)
            guard let best = e.sets.max(by: { $0.oneRM < $1.oneRM }), before > 0, best.oneRM > before + 0.01 else { continue }
            prs.append(.init(who: me.name, name: e.name, weight: best.weight, reps: best.reps, oneRM: best.oneRM))
            context.insert(PersonalRecord(exerciseID: e.exerciseID, exerciseName: e.name, weight: best.weight, reps: best.reps, date: .now, source: .workout))
        }
        var scores: [WorkoutSummary.Score] = []
        var crewLogs: [CrewLog] = []
        let myVolume = entries.reduce(0) { $0 + $1.volume }
        scores.append(.init(name: me.name, volume: myVolume, sets: entries.reduce(0) { $0 + $1.sets.count }, prs: prs.count, isMe: true, colorIndex: 0))
        for m in w.crew.dropFirst() {
            let log = CrewLog(friendID: m.id, name: m.name, entries: logged(m.id))
            guard !log.entries.isEmpty else { continue }
            crewLogs.append(log)
            var friendPRs = 0
            if let friend = friends.first(where: { $0.id == m.id }) {
                for e in log.entries {
                    let before = Brain.friendOneRM(friend, e.exerciseID, sessions: sessions) ?? 0
                    guard let best = e.sets.max(by: { $0.oneRM < $1.oneRM }), before > 0, best.oneRM > before + 0.01 else { continue }
                    friendPRs += 1
                    prs.append(.init(who: m.name, name: e.name, weight: best.weight, reps: best.reps, oneRM: best.oneRM))
                }
            }
            scores.append(.init(name: m.name, volume: log.volume, sets: log.setCount, prs: friendPRs, isMe: false, colorIndex: m.colorIndex))
        }
        for s in CrewLink.shared.statuses.values where w.remotePartners.contains(s.name) {
            scores.append(.init(name: s.name, volume: s.volume, sets: s.doneSets, prs: s.prs, isMe: false, colorIndex: 5))
        }

        let session = WorkoutSession(date: w.start, end: .now, templateID: w.templateID, name: w.name, isOptional: w.isOptional, entries: entries)
        session.avgHeartRate = heartRate
        session.crew = crewLogs
        session.partners = crewLogs.map(\.name) + w.remotePartners
        session.targetMinutes = w.targetMinutes
        context.insert(session)
        try? context.save()

        let xp = Gamification.xp(for: session, prs: prs.filter { $0.who == me.name }.count)
        let s = WorkoutSummary(name: w.name, date: w.start, duration: session.duration, targetMinutes: w.targetMinutes,
                               sets: session.setCount, volume: session.volume, prs: prs,
                               scores: scores.sorted { $0.volume > $1.volume }, xp: xp)
        summary = s
        if profile?.healthEnabled == true && !PhoneConnectivity.shared.watchWorkoutRunning {
            let start = w.start, end = session.end
            Task { await HealthService.shared.saveWorkout(start: start, end: end) }
        }
        if CrewLink.shared.isConnected {
            CrewLink.shared.broadcast(status(of: w, finished: true, prs: prs.filter { $0.who == me.name }.count))
            CrewLink.shared.announce("\(me.name) a terminé sa séance avec \(Int(myVolume)) kilos soulevés.")
        }
        PhoneConnectivity.shared.send(action: .finishWorkout)
        commit(nil)
        heartRate = nil
        clearRestNotification()
        VoiceCoach.shared.cancelTimers()
        VoiceCoach.shared.say(prs.isEmpty ? "Séance terminée. Bien joué." : "Séance terminée. \(prs.count) nouveau\(prs.count > 1 ? "x" : "") record\(prs.count > 1 ? "s" : "") !")
        endActivity()
        sync()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        return s
    }

    // MARK: Editing sets

    private func valid(_ w: ActiveWorkout, _ ex: Int, _ lane: Int, _ set: Int? = nil) -> Bool {
        guard w.exercises.indices.contains(ex), w.exercises[ex].lanes.indices.contains(lane) else { return false }
        if let set { return w.exercises[ex].lanes[lane].sets.indices.contains(set) }
        return true
    }

    func setWeight(_ value: Double?, ex: Int, lane: Int = 0, set: Int) {
        guard var w = active, valid(w, ex, lane, set) else { return }
        let old = w.exercises[ex].lanes[lane].sets[set].weight
        let warm = w.exercises[ex].lanes[lane].sets[set].isWarmup
        w.exercises[ex].lanes[lane].sets[set].weight = value
        // Carry the new weight to the following work sets that still had the old one.
        for k in w.exercises[ex].lanes[lane].sets.indices where k > set {
            let s = w.exercises[ex].lanes[lane].sets[k]
            if !s.done && s.isWarmup == warm && s.weight == old { w.exercises[ex].lanes[lane].sets[k].weight = value }
        }
        commit(w)
        updateActivity()
    }

    func setReps(_ value: Int?, ex: Int, lane: Int = 0, set: Int) {
        guard var w = active, valid(w, ex, lane, set) else { return }
        w.exercises[ex].lanes[lane].sets[set].reps = value
        commit(w)
    }

    func toggle(ex: Int, lane: Int = 0, set: Int) {
        guard var w = active, valid(w, ex, lane, set) else { return }
        if w.exercises[ex].lanes[lane].sets[set].done {
            w.exercises[ex].lanes[lane].sets[set].done = false
            commit(w)
            sync()
            return
        }
        var s = w.exercises[ex].lanes[lane].sets[set]
        if (s.reps ?? 0) <= 0 { s.reps = s.targetReps }
        if s.weight == nil { s.weight = 0 }
        s.done = true
        w.exercises[ex].lanes[lane].sets[set] = s
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let e = w.exercises[ex]
        let who = w.member(e.lanes[lane])
        if let n = w.next {
            let rest = TimeInterval(s.isWarmup ? Int(SessionPlanner.warmupRest) : e.rest)
            w.restStart = .now
            w.restEnd = Date().addingTimeInterval(rest)
            let nextWho = w.member(w.exercises[n.ex].lanes[n.lane])
            w.restLabel = w.isGroup ? "\(who?.name ?? "") · au tour de \(nextWho?.name ?? "")" : e.name
            scheduleRestNotification(at: w.restEnd!, next: w)
            let nextText = describe(n, in: w)
            if w.isGroup, n.lane != lane {
                VoiceCoach.shared.say("Au tour de \(nextWho?.name ?? "ton partenaire") : \(nextText).")
                VoiceCoach.shared.cancelTimers()
            } else {
                VoiceCoach.shared.say("Repos, \(VoiceCoach.rest(Int(rest))).")
                VoiceCoach.shared.scheduleRest(end: w.restEnd!, next: "C'est reparti : \(nextText).")
            }
        } else {
            w.restStart = nil
            w.restEnd = nil
            VoiceCoach.shared.cancelTimers()
            VoiceCoach.shared.say("Dernière série validée. Tu peux terminer la séance.")
        }
        commit(w)
        if CrewLink.shared.isConnected, who?.isMe == true, !s.isWarmup {
            CrewLink.shared.announce("\(who?.name ?? "") : \(e.name), \(VoiceCoach.spoken(s.weight ?? 0)), \(s.reps ?? 0) répétitions.")
        }
        updateActivity()
        sync()
    }

    /// "développé couché, 80 kilos, 8 répétitions"
    private func describe(_ n: (ex: Int, lane: Int, set: Int), in w: ActiveWorkout) -> String {
        let e = w.exercises[n.ex]
        let s = e.lanes[n.lane].sets[n.set]
        let warm = s.isWarmup ? "échauffement, " : ""
        return "\(warm)\(e.name.lowercased()), \(VoiceCoach.spoken(s.weight ?? 0)), \(s.reps ?? s.targetReps) répétitions"
    }

    func addSet(ex: Int, lane: Int = 0) {
        guard var w = active, valid(w, ex, lane) else { return }
        let e = w.exercises[ex]
        let last = e.lanes[lane].sets.last { !$0.isWarmup }
        w.exercises[ex].lanes[lane].sets.append(ActiveSet(weight: last?.weight, reps: last?.targetReps ?? e.repMin,
                                                          targetReps: last?.targetReps ?? e.repMin, percent: last?.percent))
        commit(w)
        sync()
    }

    func removeSet(ex: Int, lane: Int = 0) {
        guard var w = active, valid(w, ex, lane), w.exercises[ex].lanes[lane].sets.count > 1,
              w.exercises[ex].lanes[lane].sets.last?.done == false else { return }
        w.exercises[ex].lanes[lane].sets.removeLast()
        commit(w)
        sync()
    }

    /// Rewrites the remaining work sets of an exercise at a % of 1RM (the user's lane).
    func applyPercent(_ pct: Double, oneRM: Double, sets count: Int, ex: Int, lane: Int = 0) {
        guard var w = active, valid(w, ex, lane) else { return }
        let e = w.exercises[ex]
        let weight = Strength.round(oneRM * pct, to: e.increment)
        let reps = Strength.prescribedReps(atPercent: pct)
        let kept = e.lanes[lane].sets.filter { $0.done || $0.isWarmup }
        let fresh = (0..<max(1, count)).map { _ in ActiveSet(weight: weight, reps: reps, targetReps: reps, percent: pct) }
        w.exercises[ex].lanes[lane].sets = kept + fresh
        if lane == 0 { w.exercises[ex].percent = pct }
        w.exercises[ex].lanes[lane].adviceText = "\(Int((pct * 100).rounded())) % du 1RM (\(Fmt.kg(oneRM))) : \(count) × \(reps) à \(Fmt.kg(weight))."
        w.exercises[ex].lanes[lane].adviceKind = "percent"
        commit(w)
        updateActivity()
        sync()
    }

    func swap(ex: Int, to def: ExerciseDef, sessions: [WorkoutSession], records: [PersonalRecord], friends: [Friend]) {
        guard var w = active, w.exercises.indices.contains(ex) else { return }
        let old = w.exercises[ex]
        let workSets = max(1, old.sets.filter { !$0.isWarmup }.count)
        let p = PlannedExercise(exerciseID: def.id, sets: workSets, repMin: old.repMin, repMax: old.repMax, rest: old.rest, percent: old.percent)
        let lanes = old.lanes.map { l -> Lane in
            let member = w.member(l) ?? CrewMember.me("")
            let advice: Brain.Advice
            if member.isMe {
                advice = Brain.advice(for: p, sessions: sessions, records: records)
            } else if let f = friends.first(where: { $0.id == member.id }) {
                advice = Brain.advice(for: p, friend: f, sessions: sessions)
            } else {
                advice = Brain.advice(for: p, history: [], oneRM: nil)
            }
            return lane(for: p, member: member, advice: advice, warmups: 0)
        }
        w.exercises[ex] = ActiveExercise(exerciseID: def.id, name: def.name, repMin: old.repMin, repMax: old.repMax, rest: old.rest,
                                         isBarbell: def.isBarbell, increment: def.increment, percent: old.percent, lanes: lanes)
        commit(w)
        sync()
    }

    /// Adds an exercise at the end of the running workout.
    func append(_ def: ExerciseDef, sessions: [WorkoutSession], records: [PersonalRecord], friends: [Friend]) {
        guard var w = active else { return }
        let p = PlannedExercise(exerciseID: def.id, sets: 3, repMin: def.compound ? 8 : 10, repMax: def.compound ? 10 : 15, rest: def.compound ? 120 : 75)
        let lanes = w.crew.map { m -> Lane in
            if m.isMe { return lane(for: p, member: m, advice: Brain.advice(for: p, sessions: sessions, records: records), warmups: 0) }
            if let f = friends.first(where: { $0.id == m.id }) { return lane(for: p, member: m, advice: Brain.advice(for: p, friend: f, sessions: sessions), warmups: 0) }
            return lane(for: p, member: m, advice: Brain.advice(for: p, history: [], oneRM: nil), warmups: 0)
        }
        w.exercises.append(ActiveExercise(exerciseID: def.id, name: def.name, repMin: p.repMin, repMax: p.repMax, rest: p.rest,
                                          isBarbell: def.isBarbell, increment: def.increment, percent: nil, lanes: lanes))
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
        if let n = w.next { VoiceCoach.shared.scheduleRest(end: w.restEnd!, next: "C'est reparti : \(describe(n, in: w)).") }
        updateActivity()
        sync()
    }

    func skipRest() {
        guard var w = active else { return }
        w.restStart = nil
        w.restEnd = nil
        commit(w)
        clearRestNotification()
        VoiceCoach.shared.cancelTimers()
        updateActivity()
        sync()
    }

    // MARK: Watch

    private func handle(_ action: WatchAction) {
        switch action {
        case .completeSet:
            if let n = active?.myNext { toggle(ex: n.ex, lane: 0, set: n.set) }
        case .skipRest: skipRest()
        case .addRest: addRest(30)
        case .finishWorkout: break // finishing needs the database: done from the phone.
        }
    }

    private func status(of w: ActiveWorkout, finished: Bool = false, prs: Int = 0) -> CrewStatus {
        let mine = w.exercises.flatMap { $0.sets.filter { !$0.isWarmup } }
        let lastDone = w.exercises.last { $0.sets.contains(where: \.done) }
        let lastSet = lastDone?.sets.last(where: \.done).map { "\(Fmt.kg($0.weight ?? 0)) × \($0.reps ?? 0)" } ?? ""
        let current = w.myNext.map { w.exercises[$0.ex].name } ?? "Terminé"
        return CrewStatus(name: w.crew.first?.name ?? "Moi", doneSets: mine.filter(\.done).count, allSets: mine.count,
                          volume: w.myVolume, exercise: current, lastSet: lastSet, prs: prs, finished: finished, updated: .now)
    }

    private func sync() {
        guard let w = active else {
            PhoneConnectivity.shared.send(.idle)
            return
        }
        if CrewLink.shared.isConnected { CrewLink.shared.broadcast(status(of: w)) }
        let n = w.myNext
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
            let e = w.exercises[n.ex], s = e.lanes[n.lane].sets[n.set]
            let who = w.isGroup ? (w.member(e.lanes[n.lane])?.name ?? "") + " · " : ""
            c.body = "\(who)\(e.name) : \(Fmt.kg(s.weight ?? 0)) × \(s.reps ?? s.targetReps)\(s.isWarmup ? " (échauffement)" : "")"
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
        let s = n.map { w.exercises[$0.ex].lanes[$0.lane].sets[$0.set] }
        let who = (w.isGroup ? n.flatMap { w.member(w.exercises[$0.ex].lanes[$0.lane]) }.map { $0.name + " · " } : nil) ?? ""
        let target = s.map { "\(who)\(Fmt.kg($0.weight ?? 0)) × \($0.reps ?? $0.targetReps)" } ?? "Termine ta séance"
        let label = n.map { x -> String in
            let lane = w.exercises[x.ex].lanes[x.lane]
            let work = lane.sets.filter { !$0.isWarmup }
            if lane.sets[x.set].isWarmup { return "Échauffement" }
            let number = (work.firstIndex { $0.id == lane.sets[x.set].id } ?? 0) + 1
            return "Série \(number)/\(work.count)"
        } ?? "Bravo"
        return .init(restStart: w.isResting ? w.restStart : nil, restEnd: w.isResting ? w.restEnd : nil,
                     exercise: e?.name ?? w.name, setLabel: label, target: target, doneSets: w.doneSets, allSets: w.allSets)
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
