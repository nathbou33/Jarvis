import Foundation

/// Fits a workout into the time the user has, rests included.
/// When the user chose a number of exercises, that number is kept and only sets and rests move.
/// Too long: removes the least important exercises, then sets, then trims rests a little.
/// Too short: adds exercises for the muscles of the session (priorities first), then sets.
enum SessionPlanner {

    // MARK: Time model

    /// Seconds under the bar for one set (setup + ~3.5 s per rep).
    static func workSeconds(reps: Int) -> Double { 20 + Double(reps) * 3.5 }

    /// Moving to the next machine, setting it up.
    static let transition: Double = 100

    /// Rest after a warm-up set.
    static let warmupRest: Double = 50

    /// Warm-up sets planned before an exercise: the first heavy compound of each muscle.
    static func warmupCount(at index: Int, in list: [PlannedExercise]) -> Int {
        guard let d = list[index].def, d.compound, list[index].percent == nil || (list[index].percent ?? 0) >= 0.6 else { return 0 }
        let earlier = list[..<index].contains { $0.def?.compound == true && $0.def?.muscle == d.muscle }
        if earlier { return 0 }
        return index == 0 ? 3 : 2
    }

    /// Time of one exercise. With `people` lifters alternating on the same station, rests overlap the others' sets.
    static func seconds(_ p: PlannedExercise, warmups: Int, people: Int = 1) -> Double {
        let n = Double(max(1, people))
        let reps = p.percent.map { Strength.prescribedReps(atPercent: $0) } ?? (p.repMin + p.repMax) / 2
        let work = p.def?.timed == true ? 20 + Double(reps) : workSeconds(reps: reps)
        let round = max(work + Double(p.rest), n * work)
        let sets = Double(max(1, p.sets))
        let warm = Double(warmups) * max(n * 30 + warmupRest, 30 + warmupRest)
        return warm + sets * round - Double(p.rest) + (n - 1) * work
    }

    static func seconds(_ list: [PlannedExercise], warmups: Bool, people: Int = 1) -> Double {
        guard !list.isEmpty else { return 0 }
        let ex = list.indices.reduce(0.0) { $0 + seconds(list[$1], warmups: warmups ? warmupCount(at: $1, in: list) : 0, people: people) }
        return ex + Double(list.count - 1) * transition + 180 // + 3 min to get started
    }

    static func minutes(_ list: [PlannedExercise], warmups: Bool, people: Int = 1) -> Int {
        Int((seconds(list, warmups: warmups, people: people) / 60).rounded())
    }

    // MARK: Fitting

    struct Plan {
        var exercises: [PlannedExercise]
        var added: Set<UUID> = []
        var removed: [String] = []
        var notes: [String] = []
        var minutes: Int
    }

    static func fit(_ base: [PlannedExercise], minutes target: Int, equipment: Set<Equipment>,
                    priorities: [MuscleGroup], warmups: Bool, people: Int = 1, addExercises: Bool = true,
                    count: Int? = nil) -> Plan {
        var list = base
        let goal = Double(target) * 60
        let tolerance: Double = 150
        func total(_ l: [PlannedExercise]) -> Double { seconds(l, warmups: warmups, people: people) }
        var plan = Plan(exercises: list, minutes: minutes(list, warmups: warmups, people: people))
        guard !list.isEmpty else { return plan }
        let prio = Set(priorities)
        if let count {
            list = resized(base, to: count, equipment: equipment, priorities: prio)
            plan.removed = base.filter { b in !list.contains { $0.id == b.id } }.map(\.name)
            plan.added = Set(list.map(\.id)).subtracting(base.map(\.id))
        }

        // ---- Too long ----
        // 1. Drop the least important exercises (never the first one).
        while count == nil && total(list) > goal + tolerance && list.count > 2 {
            let candidates = list.indices.dropFirst()
            guard let worst = candidates.min(by: { importance(list, $0, prio) < importance(list, $1, prio) }) else { break }
            plan.removed.append(list[worst].name)
            list.remove(at: worst)
        }
        // 2. One set less, isolation first, never under 2 sets.
        var trimmedSets = false
        while total(list) > goal + tolerance {
            let options = list.indices.filter { list[$0].sets > 2 }
            guard let i = options.min(by: { (list[$0].def?.compound == true ? 1 : 0, -list[$0].sets) < (list[$1].def?.compound == true ? 1 : 0, -list[$1].sets) }) else { break }
            list[i].sets -= 1
            trimmedSets = true
        }
        if trimmedSets { plan.notes.append("Séries ajustées pour tenir le temps.") }
        // 3. Shorter rests, down to 90 s for compounds and 45 s for isolation.
        var trimmedRest = false
        while total(list) > goal + 60 {
            var changed = false
            for i in list.indices {
                let floor = list[i].def?.compound == true ? 90 : 45
                if list[i].rest - 15 >= floor { list[i].rest -= 15; changed = true }
            }
            if !changed { break }
            trimmedRest = true
        }
        if trimmedRest { plan.notes.append("Repos un peu raccourcis.") }

        // ---- Too short ----
        if total(list) < goal - tolerance {
            for extra in addExercises && count == nil ? extras(for: list, removed: Set(base.map(\.exerciseID)).subtracting(list.map(\.exerciseID)),
                                               equipment: equipment, priorities: prio) : [] {
                guard total(list) < goal - tolerance else { break }
                let trial = list + [extra]
                if total(trial) <= goal + tolerance {
                    list = trial
                    plan.added.insert(extra.id)
                }
            }
            // Then one more set on priority muscles, then on compounds.
            var guardCount = 0
            while total(list) < goal - tolerance && guardCount < 20 {
                guardCount += 1
                let options = list.indices.filter { list[$0].sets < 5 }
                guard let i = options.max(by: { growth(list[$0], prio) < growth(list[$1], prio) }) else { break }
                list[i].sets += 1
                if total(list) > goal + tolerance { list[i].sets -= 1; break }
                if !plan.notes.contains("Séries en plus pour remplir le temps.") { plan.notes.append("Séries en plus pour remplir le temps.") }
            }
        }
        plan.exercises = list
        plan.minutes = minutes(list, warmups: warmups, people: people)
        if let count {
            if list.count < count {
                plan.notes.append("Seulement \(list.count) exercices possibles avec ces muscles et tes machines.")
            }
            if plan.minutes > target + 5 {
                plan.notes.append("Avec \(list.count) exercices, prévois environ \(plan.minutes) min de muscu.")
            } else if plan.minutes < target - 5 {
                plan.notes.append("Avec \(list.count) exercices, la muscu dure environ \(plan.minutes) min.")
            }
        }
        return plan
    }

    /// The session cut or completed to the number of exercises the user chose (the first one always stays).
    static func resized(_ base: [PlannedExercise], to count: Int, equipment: Set<Equipment>, priorities: Set<MuscleGroup>) -> [PlannedExercise] {
        var list = base
        while list.count > max(1, count) {
            guard let worst = list.indices.dropFirst().min(by: { importance(list, $0, priorities) < importance(list, $1, priorities) }) else { break }
            list.remove(at: worst)
        }
        while list.count < count {
            guard let extra = extras(for: list, removed: [], equipment: equipment, priorities: priorities).first else { break }
            list.append(extra)
        }
        return list
    }

    /// The higher, the more an exercise must stay in a short session.
    private static func importance(_ list: [PlannedExercise], _ i: Int, _ prio: Set<MuscleGroup>) -> Double {
        guard let d = list[i].def else { return 0 }
        var score = d.compound ? 10.0 : 0
        if prio.contains(d.muscle) { score += 4 }
        if list.filter({ $0.def?.muscle == d.muscle }).count == 1 { score += 5 }
        score += Double(list.count - i) * 0.5
        return score
    }

    private static func growth(_ p: PlannedExercise, _ prio: Set<MuscleGroup>) -> Double {
        guard let d = p.def else { return 0 }
        return (prio.contains(d.muscle) ? 10 : 0) + (d.compound ? 3 : 0) - Double(p.sets)
    }

    /// Exercises that fit the session: its own muscles, priority muscles first, isolation when a compound is already there.
    static func extras(for list: [PlannedExercise], removed: Set<String>, equipment: Set<Equipment>, priorities: Set<MuscleGroup>) -> [PlannedExercise] {
        let used = Set(list.map(\.exerciseID)).union(removed)
        let muscles = list.compactMap { $0.def?.muscle }
        var order: [MuscleGroup] = []
        for m in muscles where !order.contains(m) { order.append(m) }
        order.sort { a, b in
            let pa = priorities.contains(a) ? 0 : 1, pb = priorities.contains(b) ? 0 : 1
            if pa != pb { return pa < pb }
            return muscles.filter { $0 == a }.count < muscles.filter { $0 == b }.count
        }
        let available = ExerciseLibrary.available(with: equipment)
        var out: [PlannedExercise] = []
        var taken = used
        // Two passes: one exercise per muscle, then a second one for the priorities.
        for pass in 0..<2 {
            for m in order where pass == 0 || priorities.contains(m) {
                let hasCompound = list.contains { $0.def?.muscle == m && $0.def?.compound == true }
                let pool = available.filter { $0.muscle == m && !taken.contains($0.id) }
                guard let pick = pool.first(where: { hasCompound ? !$0.compound : true }) ?? pool.first else { continue }
                taken.insert(pick.id)
                out.append(pick.compound
                    ? PlannedExercise(exerciseID: pick.id, sets: 3, repMin: 8, repMax: 10, rest: 120)
                    : PlannedExercise(exerciseID: pick.id, sets: 3, repMin: 10, repMax: 15, rest: 75))
            }
        }
        return out
    }

    /// Abs to finish the workout: a machine or cable exercise and a bodyweight one, with what the gym has.
    static func core(equipment: Set<Equipment>, excluding: Set<String>) -> [PlannedExercise] {
        let available = Set(ExerciseLibrary.available(with: equipment).map(\.id))
        let first = ["abCrunch", "cableCrunch", "kneeRaise", "hangingLegRaise", "declineCrunch", "abWheel", "crunch"]
        let second = ["rotaryTorso", "woodchop", "kneeRaise", "hangingLegRaise", "plank", "pallofPress", "sidePlank"]
        var out: [PlannedExercise] = []
        var used = excluding
        for list in [first, second] {
            guard let id = list.first(where: { available.contains($0) && !used.contains($0) }), let d = ExerciseLibrary.def(id) else { continue }
            used.insert(id)
            out.append(d.timed
                ? PlannedExercise(exerciseID: id, sets: 3, repMin: 30, repMax: 60, rest: 45)
                : PlannedExercise(exerciseID: id, sets: 3, repMin: 12, repMax: 15, rest: 45))
        }
        return out
    }

    // MARK: Live estimate

    /// Seconds left in a running workout (remaining sets, rests and changes of station).
    static func remainingSeconds(_ w: ActiveWorkout) -> Double {
        var total: Double = 0
        var pendingExercises = 0
        let people = Double(max(1, w.crew.count))
        for e in w.exercises {
            let left = e.lanes.reduce(0) { $0 + $1.sets.filter { !$0.done }.count }
            guard left > 0 else { continue }
            pendingExercises += 1
            let work = workSeconds(reps: (e.repMin + e.repMax) / 2)
            let rounds = Double(left) / people
            total += rounds * max(work + Double(e.rest), people * work)
        }
        if let end = w.restEnd, end > Date() { total += end.timeIntervalSinceNow }
        total += w.cardio.filter { !$0.done }.reduce(0) { $0 + $1.total - $1.elapsed() }
        return total + Double(max(0, pendingExercises - 1)) * transition
    }
}
