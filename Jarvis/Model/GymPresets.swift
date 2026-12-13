import Foundation

/// Ready-made equipment lists. They describe a typical club of each chain:
/// equipment varies from one club to another, so the user ticks what their own club has.
struct GymPreset: Identifiable {
    let id: String
    let chain: String
    let tagline: String
    let equipment: Set<Equipment>

    static let fitnessPark = GymPreset(
        id: "fitnesspark", chain: "Fitness Park",
        tagline: "Grand plateau : racks, poids libres, poulies, machines guidées et chargées, abdos et cardio.",
        equipment: Set(Equipment.allCases)
    )

    static let basicFit = GymPreset(
        id: "basicfit", chain: "Basic-Fit",
        tagline: "Machines guidées, Smith, poulies, haltères et cardio. Peu de racks selon les clubs.",
        equipment: [.dumbbells, .flatBench, .inclineBench, .declineBench, .smithMachine, .ezBar, .barbell, .kettlebells, .dualCable, .cableStation, .latPulldown, .seatedRow,
                    .chestPressMachine, .pecDeck, .shoulderPressMachine, .rowMachine, .assistedMachine, .bicepsMachine, .tricepsMachine,
                    .abCrunchMachine, .rotaryTorso, .kneeRaiseStation, .backExtension, .abWheel,
                    .pullUpBar, .dipStation, .legPress, .seatedLegPress, .legExtension, .legCurl, .lyingLegCurl, .calfMachine, .abductorMachine, .gluteMachine,
                    .treadmill, .uprightBike, .recumbentBike, .indoorCycle, .elliptical, .rower, .stairClimber, .bodyweight]
    )

    static let home = GymPreset(
        id: "home", chain: "Maison",
        tagline: "Haltères, banc, barre de traction.",
        equipment: [.dumbbells, .flatBench, .inclineBench, .pullUpBar, .kettlebells, .abWheel, .bodyweight]
    )

    static let custom = GymPreset(
        id: "custom", chain: "Autre salle",
        tagline: "Tu coches toi-même les machines disponibles.",
        equipment: [.dumbbells, .flatBench, .bodyweight]
    )

    static let all: [GymPreset] = [fitnessPark, basicFit, home, custom]
}

/// Groups of equipment for the gym editor.
enum EquipmentSection: String, CaseIterable, Identifiable {
    case free = "Poids libres", cables = "Poulies", machinesUpper = "Machines haut du corps", core = "Abdos & lombaires",
         bodyweight = "Poids du corps", legs = "Machines jambes & fessiers", cardio = "Cardio"
    var id: String { rawValue }

    var items: [Equipment] {
        switch self {
        case .free: [.barbell, .dumbbells, .ezBar, .trapBar, .kettlebells, .flatBench, .inclineBench, .declineBench, .squatRack, .smithMachine, .landmine]
        case .cables: [.dualCable, .cableStation, .latPulldown, .seatedRow, .tBarRow]
        case .machinesUpper: [.chestPressMachine, .inclinePressMachine, .declinePressMachine, .pecDeck, .shoulderPressMachine, .lateralRaiseMachine,
                              .rowMachine, .highRowMachine, .pulloverMachine, .assistedMachine, .bicepsMachine, .preacherBench, .tricepsMachine, .tricepsExtensionMachine]
        case .core: [.abCrunchMachine, .rotaryTorso, .kneeRaiseStation, .backExtension, .lowerBackMachine, .abWheel]
        case .bodyweight: [.pullUpBar, .dipStation, .suspensionTrainer]
        case .legs: [.legPress, .seatedLegPress, .hackSquat, .legExtension, .legCurl, .lyingLegCurl, .calfMachine, .seatedCalf,
                     .hipThrustMachine, .abductorMachine, .gluteMachine]
        case .cardio: [.treadmill, .uprightBike, .recumbentBike, .indoorCycle, .elliptical, .rower, .stairClimber, .skiErg, .airBike]
        }
    }
}

/// Gyms created before the bigger library get the new machines of their preset once.
enum GymMigration {
    private static let key = "jarvis.libraryVersion"
    static let current = 2
    static let addedInV2: Set<Equipment> = Set(Equipment.allCases).subtracting([
        .barbell, .dumbbells, .flatBench, .inclineBench, .squatRack, .smithMachine, .ezBar, .dualCable, .cableStation, .latPulldown, .seatedRow, .tBarRow,
        .chestPressMachine, .inclinePressMachine, .pecDeck, .shoulderPressMachine, .lateralRaiseMachine, .pullUpBar, .dipStation, .preacherBench,
        .bicepsMachine, .tricepsMachine, .legPress, .hackSquat, .legExtension, .legCurl, .calfMachine, .hipThrustMachine, .abductorMachine, .bodyweight,
    ])

    @MainActor
    static func run(_ gyms: [Gym]) {
        guard UserDefaults.standard.integer(forKey: key) < current else { return }
        for g in gyms {
            let preset = GymPreset.all.first { $0.chain == g.chain } ?? GymPreset.fitnessPark
            g.equipment = g.equipment.union(preset.equipment.intersection(addedInV2))
        }
        UserDefaults.standard.set(current, forKey: key)
    }
}

/// The program was rebalanced (more arms, a bit less back, Seated Dip machine instead of bar dips): offered once.
enum ProgramMigration {
    private static let key = "titan.programVersion"
    static let current = 2

    static func shouldOffer(templates: [WorkoutTemplate]) -> Bool {
        guard UserDefaults.standard.integer(forKey: key) < current else { return false }
        if templates.isEmpty {
            // New install: the program is already the new one.
            done()
            return false
        }
        return true
    }

    static func done() { UserDefaults.standard.set(current, forKey: key) }

    /// "Garder le mien": only the bar dips become the Seated Dip machine (if the gym has it).
    @MainActor
    static func replaceWeightedDips(templates: [WorkoutTemplate], gym: Gym?) {
        guard gym?.equipment.contains(.tricepsMachine) ?? true else { return }
        for t in templates {
            var list = t.exercises
            guard !list.contains(where: { $0.exerciseID == "tricepsMachine" }) else { continue }
            var changed = false
            for i in list.indices where list[i].exerciseID == "dips" {
                list[i].exerciseID = "tricepsMachine"
                changed = true
            }
            if changed { t.exercises = list }
        }
    }
}
