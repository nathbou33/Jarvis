import Foundation

/// Jarvis' training logic: program generation, progression advice, current 1RM, weekly stats.
enum Brain {

    // MARK: Program generation

    struct Slot {
        let candidates: [String]
        let sets: Int
        let repMin: Int
        let repMax: Int
        let rest: Int
    }

    struct DaySpec {
        let name: String
        let subtitle: String
        let symbol: String
        let optional: Bool
        let slots: [Slot]
    }

    /// Weekly sets (3 sessions): pecs 13, dos 10, épaules 6 + latérales 8, arrière d'épaule 6, biceps 12, triceps 12.
    /// Arms get as much work as the big muscles; the back no longer gets more than everything else.
    /// Triceps "dips" = the Seated Dip machine (push the handles down), never weighted dips at the bars.
    static let split: [DaySpec] = [
        DaySpec(name: "Séance A", subtitle: "Pecs · Épaules · Triceps", symbol: "bolt.fill", optional: false, slots: [
            Slot(candidates: ["bench", "chestPress", "dbBench", "smithBench", "smithIncline"], sets: 4, repMin: 6, repMax: 8, rest: 150),
            Slot(candidates: ["dbIncline", "inclineBench", "inclinePressMachine", "smithIncline"], sets: 3, repMin: 8, repMax: 10, rest: 120),
            Slot(candidates: ["dbShoulderPress", "shoulderPressMachine", "ohp"], sets: 3, repMin: 8, repMax: 10, rest: 120),
            Slot(candidates: ["cableFly", "pecDeck", "lowCableFly", "dbFly"], sets: 3, repMin: 12, repMax: 15, rest: 75),
            Slot(candidates: ["lateralRaise", "cableLateral", "lateralMachine"], sets: 4, repMin: 12, repMax: 15, rest: 60),
            Slot(candidates: ["tricepsMachine", "closeGripBench", "barPushdown", "tricepsExtensionMachine"], sets: 3, repMin: 8, repMax: 12, rest: 90),
            Slot(candidates: ["overheadCable", "ropePushdown", "tricepsExtensionMachine", "dbOverhead", "skullCrusher"], sets: 3, repMin: 10, repMax: 12, rest: 75),
        ]),
        DaySpec(name: "Séance B", subtitle: "Dos · Biceps · Arrière d'épaule", symbol: "shield.lefthalf.filled", optional: false, slots: [
            Slot(candidates: ["latPulldown", "pullUp", "assistedPullUp"], sets: 4, repMin: 6, repMax: 10, rest: 150),
            Slot(candidates: ["rowMachine", "chestSupportedRow", "seatedRow", "tBarRow", "barbellRow", "dbRow"], sets: 3, repMin: 8, repMax: 10, rest: 120),
            Slot(candidates: ["reversePecDeck", "facePull", "dbRearDelt"], sets: 3, repMin: 12, repMax: 15, rest: 60),
            Slot(candidates: ["ezCurl", "bicepsMachine", "barbellCurl", "dbCurl", "cableCurl"], sets: 3, repMin: 8, repMax: 10, rest: 90),
            Slot(candidates: ["hammerCurl", "cableCurl", "dbCurl"], sets: 3, repMin: 10, repMax: 12, rest: 75),
            Slot(candidates: ["preacherCurl", "bayesianCurl", "bicepsMachine", "concentrationCurl"], sets: 3, repMin: 10, repMax: 12, rest: 75),
        ]),
        DaySpec(name: "Séance C", subtitle: "Épaules & bras · Pecs · Dos", symbol: "sparkles", optional: false, slots: [
            Slot(candidates: ["inclineBench", "smithIncline", "dbIncline", "inclinePressMachine"], sets: 3, repMin: 6, repMax: 8, rest: 150),
            Slot(candidates: ["highRow", "closeGripPulldown", "seatedRow", "latPulldown", "pullUp"], sets: 3, repMin: 8, repMax: 10, rest: 120),
            Slot(candidates: ["shoulderPressMachine", "ohp", "dbShoulderPress"], sets: 3, repMin: 6, repMax: 8, rest: 150),
            Slot(candidates: ["cableLateral", "lateralMachine", "lateralRaise"], sets: 4, repMin: 12, repMax: 15, rest: 60),
            Slot(candidates: ["dbRearDelt", "facePull", "reversePecDeck", "cableRearDelt"], sets: 3, repMin: 12, repMax: 15, rest: 60),
            Slot(candidates: ["closeGripBench", "tricepsMachine", "barPushdown", "tricepsExtensionMachine"], sets: 3, repMin: 8, repMax: 10, rest: 90),
            Slot(candidates: ["inclineCurl", "bayesianCurl", "cableCurl", "dbCurl"], sets: 3, repMin: 10, repMax: 12, rest: 75),
            Slot(candidates: ["ropePushdown", "dbOverhead", "overheadCable", "tricepsExtensionMachine"], sets: 3, repMin: 10, repMax: 12, rest: 75),
        ]),
        DaySpec(name: "Jambes", subtitle: "Optionnelle · Quadriceps · Ischios · Fessiers · Mollets", symbol: "figure.step.training", optional: true, slots: [
            Slot(candidates: ["squat", "hackSquat", "legPress", "smithSquat", "seatedLegPress"], sets: 4, repMin: 6, repMax: 8, rest: 180),
            Slot(candidates: ["legPress", "seatedLegPress", "hackSquat", "bulgarian", "lunges"], sets: 3, repMin: 10, repMax: 12, rest: 120),
            Slot(candidates: ["rdl", "dbRdl", "lyingLegCurl", "legCurl"], sets: 3, repMin: 8, repMax: 10, rest: 120),
            Slot(candidates: ["legCurl", "lyingLegCurl", "legExtension"], sets: 3, repMin: 10, repMax: 12, rest: 75),
            Slot(candidates: ["hipThrust", "barbellHipThrust", "hipAbduction", "gluteKickback"], sets: 3, repMin: 10, repMax: 12, rest: 90),
            Slot(candidates: ["calfRaise", "seatedCalf", "legPressCalf", "smithCalf"], sets: 4, repMin: 12, repMax: 15, rest: 60),
        ]),
    ]

    struct GeneratedDay {
        let spec: DaySpec
        let exercises: [PlannedExercise]
    }

    /// Picks, for each slot, the first exercise the gym can do. Falls back to any exercise of the same muscle.
    static func generateProgram(equipment: Set<Equipment>, priorities: [MuscleGroup], includeLegs: Bool) -> [GeneratedDay] {
        let available = Set(ExerciseLibrary.available(with: equipment).map(\.id))
        // "If everything is a priority, nothing is": extra volume only for 1-2 focus muscles.
        let boost = priorities.count <= 2 ? Set(priorities) : []
        return split.filter { includeLegs || !$0.optional }.map { spec in
            var used = Set<String>()
            var out: [PlannedExercise] = []
            for slot in spec.slots {
                var pick = slot.candidates.first { available.contains($0) && !used.contains($0) }
                if pick == nil, let first = slot.candidates.first.flatMap(ExerciseLibrary.def) {
                    pick = ExerciseLibrary.all.first { $0.muscle == first.muscle && available.contains($0.id) && !used.contains($0.id) }?.id
                }
                guard let id = pick, let def = ExerciseLibrary.def(id) else { continue }
                used.insert(id)
                let sets = boost.contains(def.muscle) && !def.compound ? min(5, slot.sets + 1) : slot.sets
                out.append(PlannedExercise(exerciseID: id, sets: sets, repMin: slot.repMin, repMax: slot.repMax, rest: slot.rest))
            }
            return GeneratedDay(spec: spec, exercises: out)
        }
    }

    /// Swap candidates for an exercise, limited to what the gym has.
    static func alternatives(for exerciseID: String, equipment: Set<Equipment>) -> [ExerciseDef] {
        guard let def = ExerciseLibrary.def(exerciseID) else { return [] }
        return ExerciseLibrary.available(with: equipment).filter { $0.muscle == def.muscle && $0.id != def.id }
    }

    // MARK: History helpers

    /// Logged sets for an exercise, most recent session first.
    static func history(_ exerciseID: String, sessions: [WorkoutSession]) -> [(date: Date, sets: [LoggedSet])] {
        var out: [(date: Date, sets: [LoggedSet])] = []
        for s in sessions.sorted(by: { $0.date > $1.date }) {
            // 7-7-7-7 sets are lighter on purpose: they don't count for progression.
            if let e = s.entries.first(where: { $0.exerciseID == exerciseID }) {
                let sets = e.sets.filter { $0.technique == nil }
                if !sets.isEmpty { out.append((date: s.date, sets: sets)) }
            }
        }
        return out
    }

    /// Current 1RM: best of the last 6 months (records + workouts), else the best ever.
    static func currentOneRM(_ exerciseID: String, sessions: [WorkoutSession], records: [PersonalRecord]) -> Double? {
        var points: [(Date, Double)] = records.filter { $0.exerciseID == exerciseID }.map { ($0.date, $0.oneRM) }
        for h in history(exerciseID, sessions: sessions) {
            points.append((h.date, h.sets.map(\.oneRM).max() ?? 0))
        }
        points = points.filter { $0.1 > 0 }
        guard !points.isEmpty else { return nil }
        let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: .now) ?? .distantPast
        let recent = points.filter { $0.0 >= cutoff }.map(\.1)
        return (recent.isEmpty ? points.map(\.1) : recent).max()
    }

    /// Best 1RM ever (for PR detection).
    static func bestOneRM(_ exerciseID: String, sessions: [WorkoutSession], records: [PersonalRecord]) -> Double {
        let r = records.filter { $0.exerciseID == exerciseID }.map(\.oneRM).max() ?? 0
        let s = history(exerciseID, sessions: sessions).flatMap { $0.sets.map(\.oneRM) }.max() ?? 0
        return max(r, s)
    }

    // MARK: Progression (double progression)

    enum AdviceKind { case first, up, keep, down, percent }

    struct Advice {
        let kind: AdviceKind
        let weight: Double?
        /// Target reps per planned set.
        let reps: [Int]
        let text: String
        let last: [LoggedSet]
    }

    static func advice(for p: PlannedExercise, sessions: [WorkoutSession], records: [PersonalRecord]) -> Advice {
        advice(for: p, history: history(p.exerciseID, sessions: sessions),
               oneRM: currentOneRM(p.exerciseID, sessions: sessions, records: records))
    }

    /// Advice for a friend training on this phone (their own history and maxes).
    static func advice(for p: PlannedExercise, friend: Friend, sessions: [WorkoutSession]) -> Advice {
        advice(for: p, history: friendHistory(friend.id, p.exerciseID, sessions: sessions),
               oneRM: friendOneRM(friend, p.exerciseID, sessions: sessions))
    }

    static func friendHistory(_ friendID: UUID, _ exerciseID: String, sessions: [WorkoutSession]) -> [(date: Date, sets: [LoggedSet])] {
        var out: [(date: Date, sets: [LoggedSet])] = []
        for s in sessions.sorted(by: { $0.date > $1.date }) {
            guard let log = s.crew.first(where: { $0.friendID == friendID }),
                  let e = log.entries.first(where: { $0.exerciseID == exerciseID }) else { continue }
            let sets = e.sets.filter { $0.technique == nil }
            if !sets.isEmpty { out.append((date: s.date, sets: sets)) }
        }
        return out
    }

    static func friendOneRM(_ friend: Friend, _ exerciseID: String, sessions: [WorkoutSession]) -> Double? {
        var values = friend.records.filter { $0.exerciseID == exerciseID }.map(\.oneRM)
        for h in friendHistory(friend.id, exerciseID, sessions: sessions) { values.append(h.sets.map(\.oneRM).max() ?? 0) }
        return values.filter { $0 > 0 }.max()
    }

    static func advice(for p: PlannedExercise, history h: [(date: Date, sets: [LoggedSet])], oneRM: Double?) -> Advice {
        let inc = p.def?.increment ?? 2.5
        let last = h.first?.sets ?? []

        if let pct = p.percent, let orm = oneRM {
            let w = Strength.round(orm * pct, to: inc)
            let r = Strength.prescribedReps(atPercent: pct)
            return Advice(kind: .percent, weight: w, reps: Array(repeating: r, count: p.sets),
                          text: "\(Int((pct * 100).rounded())) % de ton 1RM (\(Fmt.kg(orm))) : \(p.sets) × \(r) à \(Fmt.kg(w)).", last: last)
        }

        guard !last.isEmpty else {
            if let orm = oneRM {
                let w = Strength.round(Strength.repMax(oneRM: orm, reps: p.repMax + 2), to: inc)
                return Advice(kind: .first, weight: w, reps: Array(repeating: p.repMax, count: p.sets),
                              text: "Calculé depuis ton record : commence à \(Fmt.kg(w)) pour \(p.repMax) reps.", last: [])
            }
            return Advice(kind: .first, weight: nil, reps: Array(repeating: p.repMin, count: p.sets),
                          text: "Première fois : prends une charge que tu peux soulever \(p.repMax) fois proprement, en gardant 1 à 2 reps en réserve.", last: [])
        }

        let top = last.map(\.weight).max() ?? 0
        let work = last.filter { $0.weight == top }
        let minReps = work.map(\.reps).min() ?? 0

        if work.count >= p.sets && work.allSatisfy({ $0.reps >= p.repMax }) {
            if p.def?.assisted == true {
                let w = max(0, Strength.round(top - inc, to: inc))
                return Advice(kind: .up, weight: w, reps: Array(repeating: p.repMin, count: p.sets),
                              text: "Toutes tes séries à \(p.repMax) reps : baisse l'assistance à \(Fmt.kg(w)) (−\(Fmt.kg(inc))).", last: last)
            }
            if inc <= 0 {
                let r = p.repMax + 2
                return Advice(kind: .up, weight: top, reps: Array(repeating: r, count: p.sets),
                              text: p.def?.timed == true ? "Objectif atteint : tiens \(r) s de plus par série, ou ajoute une charge."
                                                       : "Toutes tes séries à \(p.repMax) reps : vise \(r) reps, ou ajoute du lest.", last: last)
            }
            let w = Strength.round(top + inc, to: inc < 1 ? 0.25 : 0.5)
            return Advice(kind: .up, weight: w, reps: Array(repeating: p.repMin, count: p.sets),
                          text: "Toutes tes séries à \(p.repMax) reps : passe à \(Fmt.kg(w)) (+\(Fmt.kg(inc))) et repars à \(p.repMin) reps.", last: last)
        }
        if minReps < p.repMin {
            if h.count > 1, let prevTop = h[1].sets.map(\.weight).max(), prevTop == top,
               (h[1].sets.filter { $0.weight == top }.map(\.reps).min() ?? 99) < p.repMin, top > 0 {
                let w = p.def?.assisted == true ? Strength.round(top + inc, to: inc) : max(0, Strength.round(top * 0.9, to: inc))
                return Advice(kind: .down, weight: w, reps: Array(repeating: p.repMax, count: p.sets),
                              text: "Deux séances sous \(p.repMin) reps à \(Fmt.kg(top)) : redescends à \(Fmt.kg(w)) pour repartir plus fort.", last: last)
            }
            return Advice(kind: .keep, weight: top, reps: Array(repeating: p.repMin, count: p.sets),
                          text: "Garde \(Fmt.kg(top)) et vise au moins \(p.repMin) reps sur chaque série.", last: last)
        }
        let reps = (0..<p.sets).map { i -> Int in
            let prev = i < last.count && last[i].weight == top ? last[i].reps : minReps
            return min(p.repMax, max(p.repMin, prev + 1))
        }
        return Advice(kind: .keep, weight: top, reps: reps,
                      text: "Garde \(Fmt.kg(top)) et ajoute 1 rep là où tu peux (objectif : \(p.repMax) partout).", last: last)
    }

    // MARK: Week & streak

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "fr_FR")
        c.firstWeekday = 2
        return c
    }

    static func weekStart(_ d: Date = .now) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: d)?.start ?? d
    }

    static func mainSessions(inWeekOf d: Date, sessions: [WorkoutSession]) -> [WorkoutSession] {
        let s = weekStart(d)
        let e = calendar.date(byAdding: .day, value: 7, to: s) ?? s
        return sessions.filter { $0.date >= s && $0.date < e && !$0.isOptional }
    }

    /// Consecutive complete weeks (current week counts once complete).
    static func streak(sessions: [WorkoutSession], target: Int) -> Int {
        var week = weekStart()
        if mainSessions(inWeekOf: week, sessions: sessions).count < target {
            week = calendar.date(byAdding: .day, value: -7, to: week) ?? week
        }
        var n = 0
        while n < 520, mainSessions(inWeekOf: week, sessions: sessions).count >= target {
            n += 1
            week = calendar.date(byAdding: .day, value: -7, to: week) ?? week
        }
        return n
    }

    /// Next main workout in rotation A → B → C. Tailor-made sessions don't move the rotation.
    static func nextTemplate(_ templates: [WorkoutTemplate], sessions: [WorkoutSession]) -> WorkoutTemplate? {
        let main = templates.filter { !$0.isOptional }.sorted { $0.order < $1.order }
        guard !main.isEmpty else { return templates.first }
        let ids = Set(main.map(\.id))
        let inRotation = sessions.filter { s in !s.isOptional && s.templateID.map { ids.contains($0) } == true }
        guard let last = inRotation.max(by: { $0.date < $1.date }),
              let i = main.firstIndex(where: { $0.id == last.templateID }) else { return main.first }
        return main[(i + 1) % main.count]
    }

    /// Hard sets per muscle over the last 7 days (secondary muscles count half).
    static func weeklySetsByMuscle(sessions: [WorkoutSession]) -> [(MuscleGroup, Double)] {
        let since = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        var tally: [MuscleGroup: Double] = [:]
        for s in sessions where s.date >= since {
            for e in s.entries {
                guard let d = ExerciseLibrary.def(e.exerciseID) else { continue }
                tally[d.muscle, default: 0] += Double(e.sets.count)
                for m in d.secondary { tally[m, default: 0] += Double(e.sets.count) * 0.5 }
            }
        }
        return MuscleGroup.allCases.compactMap { m in tally[m].map { (m, $0) } }.sorted { $0.1 > $1.1 }
    }
}
