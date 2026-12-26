import Foundation

/// Body parts the user picks; Titan then chooses the exercises.
enum BodyPart: String, CaseIterable, Identifiable {
    // Order of the buttons.
    case chest, back, shoulders, biceps, triceps, legs, glutes, abs
    var id: String { rawValue }

    var label: String {
        switch self {
        case .chest: "Pecs"
        case .back: "Dos"
        case .shoulders: "Épaules"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .legs: "Jambes"
        case .glutes: "Fessiers"
        case .abs: "Abdos"
        }
    }

    var muscles: [MuscleGroup] {
        switch self {
        case .chest: [.chest]
        case .back: [.back]
        case .shoulders: [.shoulders, .rearDelts]
        case .biceps: [.biceps]
        case .triceps: [.triceps]
        case .legs: [.quads, .hamstrings, .calves]
        case .glutes: [.glutes]
        case .abs: [.abs, .obliques]
        }
    }

    /// Order of the exercises in a session: the biggest muscles first, abs last.
    static let sessionOrder: [BodyPart] = [.legs, .chest, .back, .shoulders, .glutes, .biceps, .triceps, .abs]

    static func saved(_ raw: String) -> Set<BodyPart> {
        Set(raw.split(separator: ",").compactMap { BodyPart(rawValue: String($0)) })
    }

    static func raw(_ parts: Set<BodyPart>) -> String {
        allCases.filter(parts.contains).map(\.rawValue).joined(separator: ",")
    }
}

/// Builds a session from body parts: every part gets its main exercise,
/// then the parts take turns until the time is full, or until the number of exercises asked for.
enum MuscleSession {

    /// Most exercises chosen automatically.
    static let maxExercises = 9

    static func name(_ parts: Set<BodyPart>) -> String {
        parts.count > 3 ? "Sur mesure" : subtitle(parts).replacingOccurrences(of: ", ", with: " · ")
    }

    static func subtitle(_ parts: Set<BodyPart>) -> String {
        BodyPart.allCases.filter(parts.contains).map(\.label).joined(separator: ", ")
    }

    private static func slot(_ candidates: [String], _ sets: Int, _ repMin: Int, _ repMax: Int, _ rest: Int) -> Brain.Slot {
        Brain.Slot(candidates: candidates, sets: sets, repMin: repMin, repMax: repMax, rest: rest)
    }

    /// The exercises of each part, most important first; each line lists interchangeable choices.
    static func slots(_ part: BodyPart) -> [Brain.Slot] {
        switch part {
        case .chest: [
            slot(["bench", "chestPress", "dbBench", "smithBench"], 4, 6, 8, 150),
            slot(["dbIncline", "inclineBench", "inclinePressMachine", "smithIncline"], 3, 8, 10, 120),
            slot(["cableFly", "pecDeck", "lowCableFly", "dbFly"], 3, 12, 15, 75),
            slot(["inclinePressMachine", "smithIncline", "chestPress", "declinePressMachine", "dips"], 3, 8, 10, 120),
            slot(["pecDeck", "lowCableFly", "cableFly", "pushUp"], 3, 12, 15, 75),
        ]
        case .back: [
            slot(["latPulldown", "pullUp", "assistedPullUp"], 4, 6, 10, 150),
            slot(["rowMachine", "chestSupportedRow", "seatedRow", "tBarRow", "barbellRow", "dbRow"], 3, 8, 10, 120),
            slot(["highRow", "closeGripPulldown", "seatedRow", "dbRow"], 3, 8, 10, 120),
            slot(["straightArmPulldown", "pulloverMachine", "singleArmPulldown"], 3, 12, 15, 75),
            slot(["tBarRow", "barbellRow", "dbRow", "invertedRow"], 3, 8, 10, 90),
        ]
        case .shoulders: [
            slot(["dbShoulderPress", "shoulderPressMachine", "ohp", "smithOHP"], 3, 8, 10, 120),
            slot(["lateralRaise", "cableLateral", "lateralMachine"], 4, 12, 15, 60),
            slot(["reversePecDeck", "facePull", "dbRearDelt", "cableRearDelt"], 3, 12, 15, 60),
            slot(["shoulderPressMachine", "ohp", "smithOHP", "arnoldPress"], 3, 8, 10, 120),
            slot(["cableLateral", "lateralMachine", "frontRaise", "uprightRow"], 3, 12, 15, 60),
        ]
        case .biceps: [
            slot(["ezCurl", "barbellCurl", "bicepsMachine", "dbCurl"], 3, 8, 10, 90),
            slot(["hammerCurl", "cableCurl", "dbCurl"], 3, 10, 12, 75),
            slot(["preacherCurl", "bayesianCurl", "concentrationCurl", "bicepsMachine"], 3, 10, 12, 75),
            slot(["inclineCurl", "cableCurl", "dbCurl"], 3, 10, 12, 75),
        ]
        case .triceps: [
            slot(["tricepsMachine", "closeGripBench", "barPushdown"], 3, 8, 12, 90),
            slot(["overheadCable", "dbOverhead", "skullCrusher", "tricepsExtensionMachine"], 3, 10, 12, 75),
            slot(["ropePushdown", "barPushdown", "tricepsExtensionMachine", "benchDips"], 3, 10, 12, 75),
            slot(["closeGripBench", "skullCrusher", "kickback"], 3, 8, 10, 90),
        ]
        case .legs: [
            slot(["squat", "hackSquat", "legPress", "smithSquat", "seatedLegPress", "gobletSquat"], 4, 6, 8, 180),
            slot(["rdl", "dbRdl", "lyingLegCurl", "legCurl"], 3, 8, 10, 120),
            slot(["legPress", "seatedLegPress", "hackSquat", "bulgarian", "lunges"], 3, 10, 12, 120),
            slot(["legCurl", "lyingLegCurl"], 3, 10, 12, 75),
            slot(["calfRaise", "seatedCalf", "legPressCalf", "smithCalf"], 4, 12, 15, 60),
            slot(["legExtension", "lunges", "gobletSquat"], 3, 12, 15, 75),
        ]
        case .glutes: [
            slot(["hipThrust", "barbellHipThrust", "trapBarDeadlift"], 3, 8, 12, 120),
            slot(["bulgarian", "lunges", "gluteKickback"], 3, 10, 12, 90),
            slot(["hipAbduction", "cableKickback", "gluteKickback"], 3, 12, 15, 60),
            slot(["gluteKickback", "cableKickback", "kettlebellSwing"], 3, 12, 15, 60),
        ]
        case .abs: [
            slot(["abCrunch", "cableCrunch", "declineCrunch", "crunch"], 3, 12, 15, 45),
            slot(["kneeRaise", "hangingLegRaise", "crunch"], 3, 12, 15, 45),
            slot(["plank", "sidePlank"], 3, 30, 60, 45),
            slot(["rotaryTorso", "woodchop", "pallofPress", "russianTwist"], 3, 12, 15, 45),
        ]
        }
    }

    /// Picked parts that got no exercise (fewer exercises than parts, or no machine for them).
    static func missing(_ parts: Set<BodyPart>, in list: [PlannedExercise]) -> [BodyPart] {
        BodyPart.allCases.filter { part in
            parts.contains(part) && !list.contains { e in e.def.map { part.muscles.contains($0.muscle) } == true }
        }
    }

    /// `variant` > 0 proposes other exercises for the same muscles. `count` nil = as many as the time allows.
    static func build(_ parts: Set<BodyPart>, minutes: Int, equipment: Set<Equipment>, warmups: Bool,
                      people: Int = 1, variant: Int = 0, count: Int? = nil) -> [PlannedExercise] {
        let order = BodyPart.sessionOrder.filter(parts.contains)
        guard !order.isEmpty else { return [] }
        let available = Set(ExerciseLibrary.available(with: equipment).map(\.id))
        let limit = Double(minutes) * 60 + 150
        var picked: [[PlannedExercise]] = order.map { _ in [] }
        var used = Set<String>()

        func seconds(_ lists: [[PlannedExercise]]) -> Double {
            SessionPlanner.seconds(lists.flatMap { $0 }, warmups: warmups, people: people)
        }
        func isFull() -> Bool { count.map { picked.flatMap { $0 }.count >= $0 } == true }

        let rounds = order.map { slots($0).count }.max() ?? 0
        for round in 0..<rounds {
            for (i, part) in order.enumerated() {
                let list = slots(part)
                guard round < list.count, !isFull() else { continue }
                let s = list[round]
                let pool = s.candidates.filter { available.contains($0) }
                guard !pool.isEmpty,
                      let id = (0..<pool.count).map({ pool[(variant + $0) % pool.count] }).first(where: { !used.contains($0) })
                else { continue }
                let e = PlannedExercise(exerciseID: id, sets: s.sets, repMin: s.repMin, repMax: s.repMax, rest: s.rest)
                // Automatic: the first exercise of a part is always kept, the others only if there is time.
                if count == nil && !picked[i].isEmpty {
                    var trial = picked
                    trial[i].append(e)
                    if trial.flatMap({ $0 }).count > maxExercises || seconds(trial) > limit { continue }
                }
                used.insert(id)
                picked[i].append(e)
            }
            // Every part has its exercise: shorten the sets before anything has to be dropped.
            if round == 0 && count == nil {
                while seconds(picked) > limit {
                    let longest = picked.indices.filter { (picked[$0].first?.sets ?? 0) > 2 }
                        .max { picked[$0][0].sets < picked[$1][0].sets }
                    guard let i = longest else { break }
                    picked[i][0].sets -= 1
                }
            }
        }
        // More exercises asked for than the lists above hold: take others for the same muscles.
        var added = count != nil
        while added && !isFull() {
            added = false
            for (i, part) in order.enumerated() where !isFull() {
                guard let d = ExerciseLibrary.available(with: equipment).first(where: { part.muscles.contains($0.muscle) && !used.contains($0.id) })
                else { continue }
                used.insert(d.id)
                picked[i].append(d.timed
                    ? PlannedExercise(exerciseID: d.id, sets: 3, repMin: 30, repMax: 60, rest: 45)
                    : PlannedExercise(exerciseID: d.id, sets: 3, repMin: d.compound ? 8 : 10, repMax: d.compound ? 10 : 15,
                                      rest: d.compound ? 120 : 75))
                added = true
            }
        }
        return picked.flatMap { $0 }
    }
}
