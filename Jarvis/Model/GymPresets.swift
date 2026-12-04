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
        tagline: "Grand plateau musculation : racks, poids libres, poulies et machines guidées.",
        equipment: Set(Equipment.allCases)
    )

    static let basicFit = GymPreset(
        id: "basicfit", chain: "Basic-Fit",
        tagline: "Machines guidées, Smith, poulies et haltères. Peu de racks selon les clubs.",
        equipment: [.dumbbells, .flatBench, .inclineBench, .smithMachine, .ezBar, .barbell, .dualCable, .cableStation, .latPulldown, .seatedRow,
                    .chestPressMachine, .pecDeck, .shoulderPressMachine, .pullUpBar, .dipStation, .legPress, .legExtension, .legCurl, .calfMachine, .abductorMachine, .bodyweight]
    )

    static let home = GymPreset(
        id: "home", chain: "Maison",
        tagline: "Haltères, banc, barre de traction.",
        equipment: [.dumbbells, .flatBench, .inclineBench, .pullUpBar, .bodyweight]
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
    case free = "Poids libres", cables = "Poulies", machinesUpper = "Machines haut du corps", bodyweight = "Poids du corps", legs = "Jambes"
    var id: String { rawValue }

    var items: [Equipment] {
        switch self {
        case .free: [.barbell, .dumbbells, .ezBar, .flatBench, .inclineBench, .squatRack, .smithMachine]
        case .cables: [.dualCable, .cableStation, .latPulldown, .seatedRow, .tBarRow]
        case .machinesUpper: [.chestPressMachine, .inclinePressMachine, .pecDeck, .shoulderPressMachine, .lateralRaiseMachine, .bicepsMachine, .tricepsMachine, .preacherBench]
        case .bodyweight: [.pullUpBar, .dipStation]
        case .legs: [.legPress, .hackSquat, .legExtension, .legCurl, .calfMachine, .hipThrustMachine, .abductorMachine]
        }
    }
}
