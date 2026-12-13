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
    /// "sevens": 7 full reps, 7 partial reps, 7 s hold, 7 full reps.
    var technique: String?
    /// The same set last time (set by set).
    var lastWeight: Double?
    var lastReps: Int?
    /// Why Jarvis changed this set during the workout.
    var adjusted: String?

    var isSevens: Bool { technique == SetTechnique.sevens }
}

enum SetTechnique {
    static let sevens = "sevens"
    /// Share of the normal working weight used for a 7-7-7-7 set.
    static let sevensLoad = 0.65
    /// Full reps of a 7-7-7-7 set (7 at the start + 7 at the end).
    static let sevensFullReps = 14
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

/// One person's rest when several people share the iPhone: each one has their own chrono.
struct MemberRest: Codable, Hashable {
    var memberID: UUID
    var start: Date
    var end: Date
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
    /// Cardio blocks (start / end of the workout, or the whole session).
    var cardio: [CardioBlock] = []
    /// Time the user has to leave the gym.
    var deadline: Date?
    /// The exercise being done now, even out of the programme's order (a machine was taken…):
    /// the last one where a set was validated or changed. Lock screen, widget and Watch stay on it until it's finished.
    var focus: Int?
    /// Several people on one iPhone: everyone's rest (one chrono per person).
    var rests: [MemberRest]?
    /// Whose rest the main chrono (lock screen, widget, Watch) shows.
    var restMember: UUID?

    var isCardioOnly: Bool { exercises.isEmpty && !cardio.isEmpty }
    var runningCardio: CardioBlock? { cardio.first { $0.isRunning } }

    var allSets: Int { exercises.reduce(0) { $0 + $1.setCount } }
    var doneSets: Int { exercises.reduce(0) { $0 + $1.doneCount } }
    var isResting: Bool { (restEnd ?? .distantPast) > Date() }
    var isGroup: Bool { crew.count > 1 }

    /// Exercises in the order they come next: the one in progress first, then the programme's order.
    var nextOrder: [Int] {
        guard let f = focus, exercises.indices.contains(f), !exercises[f].allDone else { return Array(exercises.indices) }
        return [f] + exercises.indices.filter { $0 != f }
    }

    /// Next set to do: the exercise in progress (else the first unfinished one), the person who has done the fewest sets on it.
    var next: (ex: Int, lane: Int, set: Int)? {
        for i in nextOrder {
            let e = exercises[i]
            let open = e.lanes.indices.filter { e.lanes[$0].sets.contains { !$0.done } }
            guard let l = open.min(by: { e.lanes[$0].sets.filter(\.done).count < e.lanes[$1].sets.filter(\.done).count }),
                  let j = e.lanes[l].sets.firstIndex(where: { !$0.done }) else { continue }
            return (i, l, j)
        }
        return nil
    }

    /// The user's next set (Apple Watch).
    var myNext: (ex: Int, set: Int)? {
        for i in nextOrder {
            if let j = exercises[i].sets.firstIndex(where: { !$0.done }) { return (i, j) }
        }
        return nil
    }

    func member(_ lane: Lane) -> CrewMember? { crew.first { $0.id == lane.memberID } }

    /// Rests to show, in the order of the crew (one row per person).
    var memberRests: [MemberRest] {
        guard isGroup else { return [] }
        let list = rests ?? []
        return crew.compactMap { m in list.first { $0.memberID == m.id } }
    }

    /// Next set of one person (exercise in progress first).
    func nextSet(for memberID: UUID) -> (ex: Int, lane: Int, set: Int)? {
        for i in nextOrder {
            guard let l = exercises[i].lanes.firstIndex(where: { $0.memberID == memberID }),
                  let j = exercises[i].lanes[l].sets.firstIndex(where: { !$0.done }) else { continue }
            return (i, l, j)
        }
        return nil
    }

    /// The main chrono follows the most recent rest still running.
    mutating func syncMainRest() {
        guard isGroup else { return }
        let live = (rests ?? []).filter { $0.end > Date() }
        if let r = live.max(by: { $0.start < $1.start }) {
            restStart = r.start
            restEnd = r.end
            restMember = r.memberID
            restLabel = "Repos de \(crew.first { $0.id == r.memberID }?.name ?? "")"
        } else {
            restStart = nil
            restEnd = nil
            restMember = nil
        }
    }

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
    var cardioMinutes: Double = 0
}

// MARK: - Engine

@Observable
@MainActor
final class WorkoutEngine {
    private(set) var active: ActiveWorkout?
    var summary: WorkoutSummary?
    var heartRate: Double?
    var message: String?
    /// Short note when Jarvis changes the next sets after a set that was too hard or too easy.
    var tip: String?

    @ObservationIgnored private var activity: Activity<WorkoutActivityAttributes>?
    @ObservationIgnored private let storeKey = "jarvis.activeWorkout.v2"
    @ObservationIgnored private var cardioTicker: Task<Void, Never>?
    /// The database, so the Watch can start and finish a workout while the iPhone stays in the pocket.
    @ObservationIgnored var container: ModelContainer?
    /// The app's engine, for Siri and Shortcuts.
    static weak var current: WorkoutEngine?

    init() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let saved = try? JSONDecoder().decode(ActiveWorkout.self, from: data) {
            active = saved
            activity = Activity<WorkoutActivityAttributes>.activities.first
            // Titan was closed in the middle of a workout with a friend's iPhone: reconnect.
            if !saved.remotePartners.isEmpty { CrewLink.shared.keepConnected(with: saved.remotePartners, myName: nil) }
        }
        Self.current = self
        PhoneConnectivity.shared.onCommand = { [weak self] c in self?.handle(c) }
        PhoneConnectivity.shared.onHeartRate = { [weak self] bpm in self?.heartRate = bpm }
        PhoneConnectivity.shared.activate()
        LiveActivityActions.handler = { [weak self] action in self?.performLiveAction(action) }
    }

    /// A button of the lock screen / Dynamic Island / home screen widget.
    func performLiveAction(_ action: WatchAction) {
        switch action {
        case .completeSet:
            // The set shown on the lock screen (in a group, the person whose turn it is).
            if let n = active?.next { toggle(ex: n.ex, lane: n.lane, set: n.set) }
        case .skipRest: skipRest()
        case .addRest: addRest(30)
        case .switchExercise: switchExercise()
        default: handle(WatchCommand(action))
        }
    }

    // MARK: Start / finish

    /// Starts a workout from a plan already fitted to the chosen duration.
    func start(name: String, templateID: UUID?, isOptional: Bool, plan: [PlannedExercise], targetMinutes: Int?,
               friends: [Friend], sessions: [WorkoutSession], records: [PersonalRecord], profile: Profile?,
               remotePartners: [String] = [], cardio: [CardioBlock] = [], deadline: Date? = nil) {
        let me = CrewMember.me(profile?.name ?? "")
        let crew = [me] + friends.enumerated().map { i, f in CrewMember(id: f.id, name: f.name, colorIndex: f.colorIndex == 0 ? i + 1 : f.colorIndex, isMe: false) }
        let warm = Prefs.warmups
        let exercises = plan.enumerated().map { index, p -> ActiveExercise in
            let warmCount = warm ? SessionPlanner.warmupCount(at: index, in: plan) : 0
            var lanes = [lane(for: p, member: me, advice: Brain.advice(for: p, sessions: sessions, records: records), warmups: warmCount, sevens: Self.sevensWanted(p))]
            for f in friends {
                lanes.append(lane(for: p, member: crew.first { $0.id == f.id } ?? me,
                                  advice: Brain.advice(for: p, friend: f, sessions: sessions), warmups: warmCount, sevens: Self.sevensWanted(p)))
            }
            return ActiveExercise(exerciseID: p.exerciseID, name: p.name, repMin: p.repMin, repMax: p.repMax, rest: p.rest,
                                  isBarbell: p.def?.isBarbell ?? false, increment: p.def?.increment ?? 2.5, percent: p.percent, lanes: lanes)
        }
        commit(ActiveWorkout(templateID: templateID, name: name, isOptional: isOptional, start: .now, exercises: exercises,
                             crew: crew, targetMinutes: targetMinutes, remotePartners: remotePartners, cardio: cardio, deadline: deadline))
        if !remotePartners.isEmpty { CrewLink.shared.keepConnected(with: remotePartners, myName: profile?.name ?? "") }
        summary = nil
        tip = nil
        message = nil
        requestNotifications()
        startActivity()
        if profile?.healthEnabled == true { HealthService.shared.startWatchApp() }
        MusicService.shared.startWorkoutMusic()
        sync()
        if let w = active {
            if let c = w.cardio.first(where: { $0.placement == .start }) ?? (w.exercises.isEmpty ? w.cardio.first : nil) {
                VoiceCoach.shared.say("C'est parti. On commence par \(c.minutes) minutes de \(CardioLibrary.name(c.machine).lowercased()), \(c.kind.label.lowercased()). Lance le chrono quand tu es prêt.")
            } else if let first = w.next {
                VoiceCoach.shared.say("C'est parti. \(w.name). On commence par \(describe(first, in: w)).")
            }
        }
    }

    /// The 7-7-7-7 setting (Settings › Séance) applied to this exercise's last set.
    private static func sevensWanted(_ p: PlannedExercise) -> Bool {
        guard p.percent == nil, let d = p.def, !d.timed, !d.assisted, d.loadMode != .bodyweight else { return false }
        switch UserDefaults.standard.string(forKey: Prefs.sevensKey) ?? "off" {
        case "lastAll": return true
        case "lastIsolation": return !d.compound
        default: return false
        }
    }

    private func lane(for p: PlannedExercise, member: CrewMember, advice a: Brain.Advice, warmups: Int, sevens: Bool = false) -> Lane {
        let last = a.last.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: " · ")
        let inc = p.def?.increment ?? 2.5
        var sets: [ActiveSet] = []
        if let w = a.weight, w > 0 {
            sets += warmupSets(work: w, count: warmups, increment: inc, isBarbell: p.def?.isBarbell ?? false)
        }
        sets += (0..<p.sets).map { i in
            let r = i < a.reps.count ? a.reps[i] : p.repMin
            var s = ActiveSet(weight: a.weight, reps: r, targetReps: r, percent: p.percent)
            // What was lifted on this same set last time.
            if i < a.last.count {
                s.lastWeight = a.last[i].weight
                s.lastReps = a.last[i].reps
            }
            if sevens && i == p.sets - 1 { Self.makeSevens(&s, increment: inc) }
            return s
        }
        return Lane(memberID: member.id, adviceText: a.text, adviceKind: "\(a.kind)", lastText: last, sets: sets)
    }

    private static func makeSevens(_ s: inout ActiveSet, increment: Double) {
        s.technique = SetTechnique.sevens
        if let w = s.weight, w > 0 { s.weight = Strength.round(w * SetTechnique.sevensLoad, to: max(0.5, increment)) }
        s.targetReps = SetTechnique.sevensFullReps
        s.reps = SetTechnique.sevensFullReps
    }

    enum TechniqueScope { case off, last, all }

    /// Turns 7-7-7-7 on or off for the sets not done yet.
    func setSevens(_ scope: TechniqueScope, ex: Int, lane l: Int = 0) {
        guard var w = active, valid(w, ex, l) else { return }
        let e = w.exercises[ex]
        let work = e.lanes[l].sets.indices.filter { !e.lanes[l].sets[$0].isWarmup && !e.lanes[l].sets[$0].done }
        let targets: [Int] = scope == .all ? work : scope == .last ? Array(work.suffix(1)) : []
        for k in work {
            var s = w.exercises[ex].lanes[l].sets[k]
            if targets.contains(k) {
                if !s.isSevens { Self.makeSevens(&s, increment: e.increment) }
            } else if s.isSevens {
                s.technique = nil
                if let wt = s.weight, wt > 0 { s.weight = Strength.round(wt / SetTechnique.sevensLoad, to: max(0.5, e.increment)) }
                s.targetReps = e.repMin
                s.reps = e.repMin
            }
            w.exercises[ex].lanes[l].sets[k] = s
        }
        commit(w)
        sync()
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
        VoiceCoach.shared.cancelCardio()
        cardioTicker?.cancel()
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
                    .map { LoggedSet(weight: $0.weight ?? 0, reps: $0.reps ?? 0, percent: $0.percent, technique: $0.technique) }.filter { $0.reps > 0 }
                return sets.isEmpty ? nil : LoggedExercise(exerciseID: e.exerciseID, name: e.name, sets: sets)
            }
        }
        guard let me = w.crew.first else { return nil }
        let entries = logged(me.id)
        let bodyWeight = (try? context.fetch(FetchDescriptor<BodyEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])))?.first { $0.weight != nil }?.weight
        let cardioLogs: [LoggedCardio] = w.cardio.compactMap { c in
            let t = c.elapsed()
            guard c.done || t >= 60 else { return nil }
            return LoggedCardio(machine: c.machine.rawValue, kind: c.kind.rawValue, seconds: t, distance: c.distance,
                                kcal: c.kcal ?? CardioLibrary.kcal(c.kind, seconds: t, bodyWeight: bodyWeight))
        }
        guard !entries.isEmpty || !cardioLogs.isEmpty else {
            message = w.isCardioOnly ? "Lance le chrono du cardio avant de terminer." : "Coche au moins une de tes séries avant de terminer."
            return nil
        }
        var prs: [WorkoutSummary.PR] = []
        for e in entries {
            let before = Brain.bestOneRM(e.exerciseID, sessions: sessions, records: records)
            guard let best = e.sets.filter({ $0.technique == nil }).max(by: { $0.oneRM < $1.oneRM }), before > 0, best.oneRM > before + 0.01 else { continue }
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
                    guard let best = e.sets.filter({ $0.technique == nil }).max(by: { $0.oneRM < $1.oneRM }), before > 0, best.oneRM > before + 0.01 else { continue }
                    friendPRs += 1
                    prs.append(.init(who: m.name, name: e.name, weight: best.weight, reps: best.reps, oneRM: best.oneRM))
                }
            }
            scores.append(.init(name: m.name, volume: log.volume, sets: log.setCount, prs: friendPRs, isMe: false, colorIndex: m.colorIndex))
        }
        for name in w.remotePartners {
            guard let s = CrewLink.shared.statuses[name] else { continue }
            scores.append(.init(name: name, volume: s.volume, sets: s.doneSets, prs: s.prs, isMe: false, colorIndex: 5))
        }

        let session = WorkoutSession(date: w.start, end: .now, templateID: w.templateID, name: w.name, isOptional: w.isOptional, entries: entries)
        session.avgHeartRate = heartRate
        session.crew = crewLogs
        session.partners = crewLogs.map(\.name) + w.remotePartners
        session.targetMinutes = w.targetMinutes
        session.cardio = cardioLogs
        context.insert(session)
        try? context.save()

        let xp = Gamification.xp(for: session, prs: prs.filter { $0.who == me.name }.count)
        let s = WorkoutSummary(name: w.name, date: w.start, duration: session.duration, targetMinutes: w.targetMinutes,
                               sets: session.setCount, volume: session.volume, prs: prs,
                               scores: scores.sorted { $0.volume > $1.volume }, xp: xp, cardioMinutes: session.cardioMinutes)
        summary = s
        if profile?.healthEnabled == true && !PhoneConnectivity.shared.watchWorkoutRunning {
            let start = w.start, end = session.end
            let machine = w.isCardioOnly ? w.cardio.first?.machine : nil
            let kcal = cardioLogs.reduce(0) { $0 + ($1.kcal ?? 0) }
            Task { await HealthService.shared.saveWorkout(start: start, end: end, cardioMachine: machine, kcal: kcal) }
        }
        if CrewLink.shared.isConnected {
            CrewLink.shared.broadcast(status(of: w, finished: true, prs: prs.filter { $0.who == me.name }.count))
            CrewLink.shared.announce("\(me.name) a terminé sa séance avec \(Int(myVolume)) kilos soulevés.")
        }
        commit(nil)
        heartRate = nil
        clearRestNotification()
        VoiceCoach.shared.cancelTimers()
        VoiceCoach.shared.cancelCardio()
        cardioTicker?.cancel()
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
        if !w.exercises[ex].allDone { w.focus = ex }
        commit(w)
        updateActivity()
        sync()
    }

    func setReps(_ value: Int?, ex: Int, lane: Int = 0, set: Int) {
        guard var w = active, valid(w, ex, lane, set) else { return }
        w.exercises[ex].lanes[lane].sets[set].reps = value
        if !w.exercises[ex].allDone { w.focus = ex }
        commit(w)
        updateActivity()
        sync()
    }

    /// "Autre exercice" (lock screen, widget, Watch): the machine is taken, go to the next unfinished exercise.
    func switchExercise() {
        guard var w = active else { return }
        let open = w.exercises.indices.filter { !w.exercises[$0].allDone }
        guard open.count > 1 else { return }
        let current = w.next?.ex ?? open[0]
        w.focus = open.first { $0 > current } ?? open[0]
        commit(w)
        if let end = w.restEnd, w.isResting {
            scheduleRestNotification(at: end, next: w)
            if let n = w.next { VoiceCoach.shared.scheduleRest(end: end, next: "C'est reparti : \(describe(n, in: w)).") }
        }
        updateActivity()
        sync()
    }

    func toggle(ex: Int, lane: Int = 0, set: Int) {
        guard var w = active, valid(w, ex, lane, set) else { return }
        if w.exercises[ex].lanes[lane].sets[set].done {
            w.exercises[ex].lanes[lane].sets[set].done = false
            // Unticked by mistake: this exercise is the one in progress again, and the lock screen shows that set.
            w.focus = ex
            commit(w)
            updateActivity()
            sync()
            return
        }
        var s = w.exercises[ex].lanes[lane].sets[set]
        // This exercise becomes the one in progress (until it's finished), even if it's not next in the programme.
        w.focus = ex
        if (s.reps ?? 0) <= 0 { s.reps = s.targetReps }
        if s.weight == nil { s.weight = 0 }
        s.done = true
        w.exercises[ex].lanes[lane].sets[set] = s
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let adjustment = autoAdjust(&w, ex: ex, lane: lane, set: set)
        let e = w.exercises[ex]
        let who = w.member(e.lanes[lane])
        if let n = w.next {
            let rest = TimeInterval(s.isWarmup ? Int(SessionPlanner.warmupRest) : e.rest)
            w.restStart = .now
            w.restEnd = Date().addingTimeInterval(rest)
            let nextWho = w.member(w.exercises[n.ex].lanes[n.lane])
            w.restLabel = w.isGroup ? "\(who?.name ?? "") · au tour de \(nextWho?.name ?? "")" : e.name
            if w.isGroup, let who {
                // Everyone keeps their own chrono: the partner's rest doesn't restart.
                var list = (w.rests ?? []).filter { $0.memberID != who.id }
                list.append(MemberRest(memberID: who.id, start: w.restStart!, end: w.restEnd!))
                w.rests = list
                w.restMember = who.id
            }
            scheduleRestNotification(at: w.restEnd!, next: w)
            let nextText = describe(n, in: w)
            if w.isGroup, n.lane != lane {
                VoiceCoach.shared.say("Au tour de \(nextWho?.name ?? "ton partenaire") : \(nextText).")
                VoiceCoach.shared.cancelTimers()
            } else {
                if let adjustment { VoiceCoach.shared.say(adjustment) }
                VoiceCoach.shared.say("Repos, \(VoiceCoach.rest(Int(rest))).")
                VoiceCoach.shared.scheduleRest(end: w.restEnd!, next: "C'est reparti : \(nextText).")
            }
        } else {
            w.restStart = nil
            w.restEnd = nil
            w.rests = nil
            w.restMember = nil
            clearRestNotification()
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

    /// Live adjustment from the set just done: much too hard, the next sets get lighter; much too easy, heavier.
    /// Returns what the voice coach says.
    private func autoAdjust(_ w: inout ActiveWorkout, ex: Int, lane l: Int, set: Int) -> String? {
        let e = w.exercises[ex]
        let s = e.lanes[l].sets[set]
        guard !s.isWarmup, !s.isSevens, s.percent == nil, let weight = s.weight, weight > 0, let reps = s.reps else { return nil }
        let def = ExerciseLibrary.def(e.exerciseID)
        guard def?.timed != true else { return nil }
        let inc = max(0.5, e.increment)
        let assisted = def?.assisted == true
        let next = e.lanes[l].sets.indices.filter { $0 > set && !e.lanes[l].sets[$0].done && !e.lanes[l].sets[$0].isWarmup
            && !e.lanes[l].sets[$0].isSevens && e.lanes[l].sets[$0].weight == weight }
        guard !next.isEmpty else { return nil }
        let target = max(s.targetReps, e.repMin)
        var newWeight: Double?
        var text = ""
        if reps <= target - 3 || reps < e.repMin - 1 {
            let lighter = assisted ? weight + inc : max(0, min(weight - inc, Strength.round(weight * 0.92, to: inc)))
            newWeight = lighter
            text = "Série dure (\(reps) reps) : \(Fmt.kg(lighter)) pour la suite."
        } else if reps >= max(target, e.repMax) + 3 {
            let heavier = assisted ? max(0, weight - inc) : weight + inc
            newWeight = heavier
            text = "Trop facile (\(reps) reps) : \(Fmt.kg(heavier)) pour la suite."
        }
        guard let nw = newWeight else { return nil }
        for k in next {
            w.exercises[ex].lanes[l].sets[k].weight = nw
            w.exercises[ex].lanes[l].sets[k].adjusted = text
        }
        tip = "\(e.name) · \(text)"
        return text.replacingOccurrences(of: Fmt.kg(nw), with: VoiceCoach.spoken(nw) + (def?.loadMode.spoken ?? ""))
    }

    /// "développé couché, 22 kilos par haltère, 8 répétitions"
    private func describe(_ n: (ex: Int, lane: Int, set: Int), in w: ActiveWorkout) -> String {
        let e = w.exercises[n.ex]
        let s = e.lanes[n.lane].sets[n.set]
        let warm = s.isWarmup ? "échauffement, " : ""
        let per = ExerciseLibrary.def(e.exerciseID)?.loadMode.spoken ?? ""
        if s.isSevens {
            return "\(e.name.lowercased()), \(VoiceCoach.spoken(s.weight ?? 0))\(per), méthode 7, 7, 7, 7"
        }
        return "\(warm)\(e.name.lowercased()), \(VoiceCoach.spoken(s.weight ?? 0))\(per), \(s.reps ?? s.targetReps) répétitions"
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

    /// Takes an exercise out of today's workout (machine taken, no time, no wish to do it). The programme doesn't change.
    func removeExercise(ex: Int) {
        guard var w = active, w.exercises.indices.contains(ex) else { return }
        w.exercises.remove(at: ex)
        if let f = w.focus {
            w.focus = f == ex ? nil : (f > ex ? f - 1 : f)
        }
        if w.next == nil {
            // Nothing left to do: no rest to wait for.
            w.restStart = nil
            w.restEnd = nil
            w.rests = nil
            w.restMember = nil
            clearRestNotification()
            VoiceCoach.shared.cancelTimers()
        } else if let end = w.restEnd, w.isResting {
            scheduleRestNotification(at: end, next: w)
        }
        commit(w)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        updateActivity()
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

    // MARK: Cardio

    private func cardioIndex(_ id: UUID) -> Int? { active?.cardio.firstIndex { $0.id == id } }

    /// Starts or resumes the chrono of a cardio block; announces each phase.
    func startCardio(_ id: UUID) {
        guard var w = active, let i = cardioIndex(id) else { return }
        for k in w.cardio.indices where k != i && w.cardio[k].isRunning { pauseCardio(w.cardio[k].id); w = active ?? w }
        w.cardio[i].startedAt = .now
        w.cardio[i].done = false
        commit(w)
        scheduleCardioCues(w.cardio[i])
        tickCardio()
        let b = w.cardio[i]
        if let p = b.phase() { VoiceCoach.shared.say("\(p.phase.label). \(p.phase.target).") }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        updateActivity()
        sync()
    }

    func pauseCardio(_ id: UUID) {
        guard var w = active, let i = cardioIndex(id), let started = w.cardio[i].startedAt else { return }
        w.cardio[i].banked += Date().timeIntervalSince(started)
        w.cardio[i].startedAt = nil
        commit(w)
        VoiceCoach.shared.cancelCardio()
        cardioTicker?.cancel()
        updateActivity()
        sync()
    }

    func finishCardio(_ id: UUID, distance: Double? = nil, kcal: Double? = nil) {
        guard var w = active, let i = cardioIndex(id) else { return }
        if let started = w.cardio[i].startedAt { w.cardio[i].banked += Date().timeIntervalSince(started) }
        w.cardio[i].startedAt = nil
        w.cardio[i].done = true
        if let distance { w.cardio[i].distance = distance }
        if let kcal { w.cardio[i].kcal = kcal }
        commit(w)
        VoiceCoach.shared.cancelCardio()
        cardioTicker?.cancel()
        if let n = w.next {
            VoiceCoach.shared.say("Cardio terminé. Ensuite : \(describe(n, in: w)).")
        } else {
            VoiceCoach.shared.say("Cardio terminé. Bravo !")
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        updateActivity()
        sync()
    }

    func setCardioDetails(_ id: UUID, distance: Double?, kcal: Double?) {
        guard var w = active, let i = cardioIndex(id) else { return }
        w.cardio[i].distance = distance
        w.cardio[i].kcal = kcal
        commit(w)
    }

    func addCardio(_ block: CardioBlock) {
        guard var w = active else { return }
        w.cardio.append(block)
        commit(w)
        sync()
    }

    func removeCardio(_ id: UUID) {
        guard var w = active, let i = cardioIndex(id) else { return }
        if w.cardio[i].isRunning { VoiceCoach.shared.cancelCardio() }
        w.cardio.remove(at: i)
        commit(w)
        updateActivity()
        sync()
    }

    /// Refreshes the lock screen and the Watch at each phase change.
    private func tickCardio() {
        cardioTicker?.cancel()
        cardioTicker = Task { [weak self] in
            while let c = self?.active?.runningCardio, let p = c.phase() {
                try? await Task.sleep(for: .seconds(p.left + 0.3))
                if Task.isCancelled { return }
                self?.updateActivity()
                self?.sync()
            }
        }
    }

    private func scheduleCardioCues(_ b: CardioBlock) {
        guard let started = b.startedAt else { return }
        var cues: [(at: Date, text: String)] = []
        var t = -b.banked
        for (i, p) in b.phases.enumerated() {
            if i > 0 {
                cues.append((at: started.addingTimeInterval(t), text: p.hard ? "\(p.label) ! \(p.target)." : "\(p.label). \(p.target)."))
                if b.phases[i].hard && t - 3 > 0 { cues.append((at: started.addingTimeInterval(t - 3), text: "Trois, deux, un.")) }
            }
            t += Double(p.seconds)
        }
        cues.append((at: started.addingTimeInterval(t), text: "Cardio terminé ! Valide le bloc."))
        VoiceCoach.shared.schedule(cues)
    }

    // MARK: Rest timer

    /// +30 s. With several people on the iPhone, `member` says whose chrono (else the one on the lock screen).
    func addRest(_ seconds: TimeInterval, member: UUID? = nil) {
        guard var w = active else { return }
        if w.isGroup, let id = member ?? w.restMember, var list = w.rests, let i = list.firstIndex(where: { $0.memberID == id }) {
            if list[i].end <= .now { list[i].start = .now }
            list[i].end = max(list[i].end, .now).addingTimeInterval(seconds)
            w.rests = list
            w.syncMainRest()
            commit(w)
            scheduleRestNotification(at: list[i].end, next: w)
            updateActivity()
            sync()
            return
        }
        guard let end = w.restEnd else { return }
        let base = max(end, .now)
        w.restEnd = base.addingTimeInterval(seconds)
        if w.restStart == nil { w.restStart = .now }
        commit(w)
        scheduleRestNotification(at: w.restEnd!, next: w)
        if let n = w.next { VoiceCoach.shared.scheduleRest(end: w.restEnd!, next: "C'est reparti : \(describe(n, in: w)).") }
        updateActivity()
        sync()
    }

    /// "Passer". With several people on the iPhone, `member` says whose chrono (else the one on the lock screen).
    func skipRest(member: UUID? = nil) {
        guard var w = active else { return }
        if w.isGroup, let id = member ?? w.restMember, w.rests?.contains(where: { $0.memberID == id }) == true {
            let wasMain = w.restMember == id
            w.rests?.removeAll { $0.memberID == id }
            w.syncMainRest()
            commit(w)
            if wasMain { VoiceCoach.shared.cancelTimers() }
            scheduleRestNotification(at: w.restEnd ?? .now, next: w)
            updateActivity()
            sync()
            return
        }
        w.restStart = nil
        w.restEnd = nil
        w.rests = nil
        w.restMember = nil
        commit(w)
        clearRestNotification()
        VoiceCoach.shared.cancelTimers()
        updateActivity()
        sync()
    }

    // MARK: Watch

    private func handle(_ c: WatchCommand) {
        switch c.action {
        case .completeSet:
            guard let w = active else { return }
            if let ex = c.ex, let set = c.set, valid(w, ex, 0, set), !w.exercises[ex].lanes[0].sets[set].done {
                if let weight = c.weight { setWeight(weight, ex: ex, set: set) }
                if let reps = c.reps { setReps(reps, ex: ex, set: set) }
                toggle(ex: ex, set: set)
            } else if let n = w.myNext {
                toggle(ex: n.ex, set: n.set)
            }
        case .skipRest: skipRest()
        case .addRest: addRest(30)
        case .switchExercise: switchExercise()
        case .addSet:
            if let n = active?.myNext { addSet(ex: n.ex) }
        case .cardioToggle:
            guard let id = c.id.flatMap(UUID.init(uuidString:)), let b = active?.cardio.first(where: { $0.id == id }) else { return }
            if b.isRunning { pauseCardio(id) } else { startCardio(id) }
        case .cardioFinish:
            if let id = c.id.flatMap(UUID.init(uuidString:)) { finishCardio(id) }
        case .finishWorkout:
            finishFromWatch()
        case .startWorkout:
            quickStart(templateID: c.id.flatMap(UUID.init(uuidString:)), minutes: c.minutes)
        case .startCardio:
            startCardioFromWatch(minutes: c.minutes)
        case .requestState:
            resendToWatch()
        }
    }

    // MARK: Watch: start and finish without touching the iPhone

    private struct Library {
        var profile: Profile?
        var sessions: [WorkoutSession]
        var records: [PersonalRecord]
        var friends: [Friend]
        var templates: [WorkoutTemplate]
        var equipment: Set<Equipment>
    }

    private func library() -> Library? {
        guard let ctx = container?.mainContext else { return nil }
        let profile = (try? ctx.fetch(FetchDescriptor<Profile>()))?.first
        let gyms = (try? ctx.fetch(FetchDescriptor<Gym>())) ?? []
        let gym = gyms.first { $0.id == profile?.activeGymID } ?? gyms.first
        return Library(profile: profile,
                       sessions: (try? ctx.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? [],
                       records: (try? ctx.fetch(FetchDescriptor<PersonalRecord>())) ?? [],
                       friends: (try? ctx.fetch(FetchDescriptor<Friend>())) ?? [],
                       templates: (try? ctx.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.order)]))) ?? [],
                       equipment: gym?.equipment ?? Set(Equipment.allCases))
    }

    /// Same plan as the "Prepare" screen with the saved settings: duration, warm-ups, abs, cardio.
    /// Starts a workout from the Watch or Siri. Returns its name.
    @discardableResult
    func quickStart(templateID: UUID?, minutes: Int?) -> String? {
        guard active == nil, let lib = library() else { return nil }
        guard let template = lib.templates.first(where: { $0.id == templateID }) ?? Brain.nextTemplate(lib.templates, sessions: lib.sessions) else { return nil }
        let total = minutes ?? Prefs.minutes
        var base = template.exercises
        if Prefs.abs && !base.contains(where: { $0.def?.muscle.isCore == true }) {
            base += SessionPlanner.core(equipment: lib.equipment, excluding: Set(base.map(\.exerciseID)))
        }
        let cardio = CardioLibrary.preferredBlock(equipment: lib.equipment)
        let plan = SessionPlanner.fit(base, minutes: max(10, total - (cardio?.minutes ?? 0)), equipment: lib.equipment,
                                      priorities: lib.profile?.priorityGroups ?? [], warmups: Prefs.warmups)
        start(name: template.name, templateID: template.id, isOptional: template.isOptional, plan: plan.exercises, targetMinutes: total,
              friends: [], sessions: lib.sessions, records: lib.records, profile: lib.profile, cardio: cardio.map { [$0] } ?? [])
        return template.name
    }

    private func startCardioFromWatch(minutes: Int?) {
        guard active == nil, let lib = library() else { return }
        let machines = CardioLibrary.machines.filter { lib.equipment.contains($0) }
        let wanted = Equipment(rawValue: UserDefaults.standard.string(forKey: Prefs.cardioMachineKey) ?? "") ?? .treadmill
        let machine = machines.contains(wanted) ? wanted : (machines.first ?? wanted)
        let m = minutes ?? 30
        let block = CardioLibrary.block(machine: machine, kind: .liss, minutes: m, placement: .start)
        start(name: "Cardio · \(CardioLibrary.name(machine))", templateID: nil, isOptional: true, plan: [], targetMinutes: m,
              friends: [], sessions: lib.sessions, records: lib.records, profile: lib.profile, cardio: [block])
    }

    private func finishFromWatch() {
        guard active != nil, let lib = library(), let ctx = container?.mainContext else { return }
        let selected = active?.crew.dropFirst().map(\.id) ?? []
        finish(context: ctx, sessions: lib.sessions, records: lib.records, friends: lib.friends.filter { selected.contains($0.id) }, profile: lib.profile)
        try? ctx.save()
        Self.sendWatchHome(context: ctx)
    }

    /// Home screen of the Watch: week progress, programme, last record.
    static func sendWatchHome(context: ModelContext) {
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        let templates = (try? context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.order)]))) ?? []
        let records = (try? context.fetch(FetchDescriptor<PersonalRecord>())) ?? []
        let target = (try? context.fetch(FetchDescriptor<Profile>()))?.first?.weeklyTarget ?? 3
        sendWatchHome(sessions: sessions, templates: templates, records: records, target: target)
    }

    static func sendWatchHome(sessions: [WorkoutSession], templates: [WorkoutTemplate], records: [PersonalRecord], target: Int) {
        let next = Brain.nextTemplate(templates, sessions: sessions)
        let pr = records.max(by: { $0.date < $1.date })
        let machine = Equipment(rawValue: UserDefaults.standard.string(forKey: Prefs.cardioMachineKey) ?? "") ?? .treadmill
        PhoneConnectivity.shared.send(home: WatchHome(
            done: Brain.mainSessions(inWeekOf: .now, sessions: sessions).count, target: target,
            streakWeeks: Brain.streak(sessions: sessions, target: target),
            lastPR: pr.map { "\($0.exerciseName) \(Fmt.kg($0.weight)) × \($0.reps)" } ?? "",
            minutes: Prefs.minutes,
            templates: templates.map { t in
                WatchHome.Template(id: t.id.uuidString, name: t.name, subtitle: t.subtitle, symbol: t.symbol,
                                   exercises: t.exercises.count, isNext: t.id == next?.id)
            },
            cardioMachine: CardioLibrary.name(machine), updated: .now))
    }

    private func status(of w: ActiveWorkout, finished: Bool = false, prs: Int = 0) -> CrewStatus {
        let mine = w.exercises.flatMap { $0.sets.filter { !$0.isWarmup } }
        let lastDone = w.exercises.last { $0.sets.contains(where: \.done) }
        let lastSet = lastDone?.sets.last(where: \.done).map { "\(Fmt.kg($0.weight ?? 0)) × \($0.reps ?? 0)" } ?? ""
        let current = w.myNext.map { w.exercises[$0.ex].name } ?? "Terminé"
        return CrewStatus(name: w.crew.first?.name ?? "Moi", doneSets: mine.filter(\.done).count, allSets: mine.count,
                          volume: w.myVolume, exercise: current, lastSet: lastSet, prs: prs, finished: finished, updated: .now)
    }

    /// Everything to the Watch again, even unchanged (the Watch asks for it when it opens, or from Réglages › Apple Watch).
    func resendToWatch() {
        PhoneConnectivity.shared.resend(active.map(watchState) ?? .idle)
        if let container { Self.sendWatchHome(context: container.mainContext) }
    }

    private func sync() {
        guard let w = active else {
            PhoneConnectivity.shared.send(.idle)
            return
        }
        if CrewLink.shared.isConnected { CrewLink.shared.broadcast(status(of: w)) }
        PhoneConnectivity.shared.send(watchState(w))
    }

    private func watchState(_ w: ActiveWorkout) -> WatchWorkoutState {
        let n = w.myNext
        let e = n.map { w.exercises[$0.ex] }
        let s = n.flatMap { e?.sets[$0.set] }
        let def = e.flatMap { ExerciseLibrary.def($0.exerciseID) }
        let work = e?.sets.filter { !$0.isWarmup } ?? []
        let setNumber: Int = {
            guard let n, let e, !e.sets[n.set].isWarmup else { return (n?.set ?? 0) + 1 }
            return e.sets[...n.set].filter { !$0.isWarmup }.count
        }()
        var plan: [WatchUpcoming] = []
        func cardioLine(_ c: CardioBlock) -> WatchUpcoming {
            WatchUpcoming(name: CardioLibrary.name(c.machine), detail: "\(c.minutes) min · \(c.kind.label)", done: c.done, current: c.isRunning, cardio: true)
        }
        plan += w.cardio.filter { $0.placement == .start }.map(cardioLine)
        for (i, x) in w.exercises.enumerated() {
            let sets = x.sets.filter { !$0.isWarmup }
            let top = sets.compactMap(\.weight).max() ?? 0
            plan.append(WatchUpcoming(name: x.name, detail: "\(sets.filter(\.done).count)/\(sets.count) × \(x.repMin)-\(x.repMax) · \(Fmt.kg(top))",
                                      done: x.sets.allSatisfy(\.done), current: i == n?.ex))
        }
        plan += w.cardio.filter { $0.placement == .end }.map(cardioLine)

        // Cardio on the Watch: the running block, the warm-up block before the first set, or the finisher at the end.
        let shown = w.runningCardio
            ?? (w.doneSets == 0 ? w.cardio.first { !$0.done && $0.placement == .start } : nil)
            ?? (n == nil ? w.cardio.first { !$0.done } : nil)
        let cardio = shown.map { c in
            WatchCardio(id: c.id.uuidString, machine: CardioLibrary.name(c.machine), symbol: c.machine.symbol, program: c.kind.label,
                        phases: c.phases.map { WatchPhase(label: $0.label, seconds: $0.seconds, target: $0.target, hard: $0.hard) },
                        startedAt: c.startedAt, banked: c.banked)
        }

        return WatchWorkoutState(
            active: true, workoutName: w.name, exerciseName: e?.name ?? (w.isCardioOnly ? "Cardio" : "Séance terminée"),
            setNumber: setNumber, totalSets: work.count,
            weight: s?.weight ?? 0, reps: s?.reps ?? s?.targetReps ?? 0,
            restEnd: w.isResting ? w.restEnd : nil, doneSets: w.doneSets, allSets: w.allSets,
            workoutStart: w.start, exIndex: n?.ex ?? -1, setIndex: n?.set ?? -1,
            isWarmup: s?.isWarmup ?? false, isTimed: def?.timed ?? false, increment: e?.increment ?? 2.5,
            restStart: w.isResting ? w.restStart : nil,
            advice: e?.adviceText ?? "", cue: e?.cue ?? "", lastText: e?.lastText ?? "",
            machineNote: e.flatMap { MachineStore.shared.notes[$0.exerciseID] } ?? "",
            volume: w.myVolume, upcoming: plan, cardio: cardio,
            loadLabel: def?.loadMode.short ?? "", technique: s?.technique ?? "", deadline: w.deadline,
            exerciseID: e?.exerciseID ?? "", muscle: def?.muscle.rawValue ?? "")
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
        if w.isGroup {
            scheduleMemberNotifications(w)
            return
        }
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

    /// Several people on one iPhone: one "rest over" notification per person, with their next set.
    private func scheduleMemberNotifications(_ w: ActiveWorkout) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["rest"] + w.crew.map { "rest.\($0.id)" })
        for r in w.memberRests where r.end > Date() {
            let name = w.crew.first { $0.id == r.memberID }?.name ?? ""
            let c = UNMutableNotificationContent()
            c.title = "\(name) : repos terminé"
            if let n = w.nextSet(for: r.memberID) {
                let e = w.exercises[n.ex], s = e.lanes[n.lane].sets[n.set]
                c.body = "\(e.name) : \(Fmt.kg(s.weight ?? 0)) × \(s.reps ?? s.targetReps)\(s.isWarmup ? " (échauffement)" : "")"
            } else {
                c.body = "Série suivante !"
            }
            c.sound = .default
            c.interruptionLevel = .timeSensitive
            let t = UNTimeIntervalNotificationTrigger(timeInterval: max(1, r.end.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: "rest.\(r.memberID)", content: c, trigger: t))
        }
    }

    private func clearRestNotification() {
        let ids = ["rest"] + (active?.crew.map { "rest.\($0.id)" } ?? [])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    // MARK: Live Activity

    private func activityState() -> WorkoutActivityAttributes.ContentState? {
        guard let w = active else { return nil }
        if let c = w.runningCardio, let p = c.phase() {
            let end = Date().addingTimeInterval(p.left)
            return .init(restStart: end.addingTimeInterval(-Double(p.phase.seconds)), restEnd: end,
                         exercise: CardioLibrary.name(c.machine), setLabel: p.phase.label, target: p.phase.target,
                         doneSets: w.doneSets, allSets: w.allSets, canComplete: false, lastSet: nil, isCardio: true)
        }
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
        let last = w.exercises.last { $0.sets.contains(where: \.done) }?.sets.last(where: \.done)
        let lastText = last.map { "Faite : \(Fmt.kg($0.weight ?? 0)) × \($0.reps ?? 0)" }
        return .init(restStart: w.isResting ? w.restStart : nil, restEnd: w.isResting ? w.restEnd : nil,
                     exercise: e?.name ?? w.name, setLabel: label, target: target, doneSets: w.doneSets, allSets: w.allSets,
                     canComplete: n != nil, lastSet: lastText, isCardio: false,
                     canSwitch: w.exercises.filter { !$0.allDone }.count > 1)
    }

    private func startActivity() {
        saveSnapshot(activityState())
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let w = active, let state = activityState() else { return }
        endActivity()
        do {
            activity = try Activity<WorkoutActivityAttributes>.request(attributes: WorkoutActivityAttributes(workoutName: w.name, startedAt: w.start),
                                                                       content: .init(state: state, staleDate: Self.staleDate(state)), pushType: nil)
        } catch {
            activity = nil
        }
    }

    private func updateActivity() {
        let state = activityState()
        saveSnapshot(state)
        guard let a = activity, let state else { return }
        Task { await a.update(.init(state: state, staleDate: Self.staleDate(state))) }
    }

    /// The home screen widget shows the workout too (next set, rest, "Valider" button).
    private func saveSnapshot(_ state: WorkoutActivityAttributes.ContentState?) {
        if let state, let w = active {
            LiveWorkoutSnapshot(workoutName: w.name, startedAt: w.start, exercise: state.exercise, setLabel: state.setLabel,
                                target: state.target, restStart: state.restStart, restEnd: state.restEnd,
                                doneSets: state.doneSets, allSets: state.allSets, canComplete: state.canComplete ?? false,
                                lastSet: state.lastSet, isCardio: state.isCardio ?? false, canSwitch: state.canSwitch ?? false).save()
        } else {
            LiveWorkoutSnapshot.clear()
        }
        WidgetCenter.shared.reloadTimelines(ofKind: "JarvisWeek")
    }

    /// At the end of the rest the lock screen redraws itself: "C'est parti" with the next set and the button to validate it.
    private static func staleDate(_ s: WorkoutActivityAttributes.ContentState) -> Date? {
        s.isCardio == true ? nil : s.restEnd
    }

    private func endActivity() {
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil
        if active == nil { saveSnapshot(nil) }
        Task {
            for a in all { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: Widget

    /// Monday → Sunday of this week: a workout (any kind) that day.
    private static func weekDays(_ sessions: [WorkoutSession]) -> [Bool] {
        let cal = Calendar(identifier: .iso8601)
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return (0..<7).map { i in
            guard let day = cal.date(byAdding: .day, value: i, to: start) else { return false }
            return sessions.contains { cal.isDate($0.date, inSameDayAs: day) }
        }
    }

    private static func lastWorkoutLine(_ sessions: [WorkoutSession]) -> String? {
        guard let s = sessions.max(by: { $0.date < $1.date }) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = Calendar.current.isDate(s.date, equalTo: .now, toGranularity: .weekOfYear) ? "EEEE" : "d MMM"
        let minutes = max(1, Int(s.end.timeIntervalSince(s.date) / 60))
        return "\(f.string(from: s.date).capitalized) · \(s.name) · \(minutes) min"
    }

    private static func weekVolume(_ sessions: [WorkoutSession]) -> Double {
        let cal = Calendar(identifier: .iso8601)
        guard let week = cal.dateInterval(of: .weekOfYear, for: .now) else { return 0 }
        return sessions.filter { week.contains($0.date) }.reduce(0) { total, s in
            total + s.entries.reduce(0) { $0 + $1.volume }
        }
    }

    static func refreshWidget(sessions: [WorkoutSession], templates: [WorkoutTemplate], records: [PersonalRecord], target: Int) {
        let done = Brain.mainSessions(inWeekOf: .now, sessions: sessions).count
        let next = Brain.nextTemplate(templates, sessions: sessions)
        let pr = records.max(by: { $0.date < $1.date })
        WeekSummary(done: done, target: target, streakWeeks: Brain.streak(sessions: sessions, target: target),
                    nextWorkout: next.map { "\($0.name) · \($0.subtitle)" } ?? "Crée ton programme",
                    lastPR: pr.map { "\($0.exerciseName) \(Fmt.kg($0.weight)) × \($0.reps)" } ?? "Aucun record",
                    updated: .now, days: weekDays(sessions),
                    nextExercises: next?.exercises.map { "\($0.name) · \($0.sets) × \($0.repMin == $0.repMax ? "\($0.repMin)" : "\($0.repMin)-\($0.repMax)")" },
                    nextSymbol: next?.symbol, lastWorkout: lastWorkoutLine(sessions), weekVolume: weekVolume(sessions)).save()
        WidgetCenter.shared.reloadAllTimelines()
        sendWatchHome(sessions: sessions, templates: templates, records: records, target: target)
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
