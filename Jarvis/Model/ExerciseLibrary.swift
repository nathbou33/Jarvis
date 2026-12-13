import Foundation
import Observation

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest, back, traps, lowerBack, shoulders, rearDelts, biceps, triceps, forearms, abs, obliques
    case quads, hamstrings, glutes, adductors, calves
    var id: String { rawValue }
    var label: String {
        switch self {
        case .chest: "Pectoraux"
        case .back: "Dos"
        case .traps: "Trapèzes"
        case .lowerBack: "Lombaires"
        case .shoulders: "Épaules"
        case .rearDelts: "Arrière d'épaule"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Avant-bras"
        case .abs: "Abdos"
        case .obliques: "Obliques"
        case .quads: "Quadriceps"
        case .hamstrings: "Ischios"
        case .glutes: "Fessiers"
        case .adductors: "Adducteurs"
        case .calves: "Mollets"
        }
    }
    var isUpper: Bool { ![.quads, .hamstrings, .glutes, .adductors, .calves].contains(self) }
    var isCore: Bool { [.abs, .obliques, .lowerBack].contains(self) }
}

/// Equipment a gym can have. Machine labels use the name printed on the machine by the manufacturers.
enum Equipment: String, Codable, CaseIterable, Identifiable {
    // Free weights
    case barbell, dumbbells, ezBar, trapBar, kettlebells, flatBench, inclineBench, declineBench, squatRack, smithMachine, landmine
    // Cables
    case dualCable, cableStation, latPulldown, seatedRow, tBarRow
    // Upper-body machines
    case chestPressMachine, inclinePressMachine, declinePressMachine, pecDeck, shoulderPressMachine, lateralRaiseMachine
    case rowMachine, highRowMachine, pulloverMachine, assistedMachine
    case bicepsMachine, tricepsMachine, tricepsExtensionMachine, preacherBench
    // Core
    case abCrunchMachine, rotaryTorso, kneeRaiseStation, backExtension, lowerBackMachine, abWheel
    // Bodyweight
    case pullUpBar, dipStation, suspensionTrainer, bodyweight
    // Legs
    case legPress, seatedLegPress, hackSquat, legExtension, legCurl, lyingLegCurl, calfMachine, seatedCalf
    case hipThrustMachine, abductorMachine, gluteMachine
    // Cardio
    case treadmill, uprightBike, recumbentBike, indoorCycle, elliptical, rower, stairClimber, skiErg, airBike

    var id: String { rawValue }

    var label: String {
        switch self {
        case .barbell: "Barres olympiques + disques"
        case .dumbbells: "Haltères"
        case .ezBar: "Barre EZ"
        case .trapBar: "Trap bar (barre hexagonale)"
        case .kettlebells: "Kettlebells"
        case .flatBench: "Banc plat"
        case .inclineBench: "Banc inclinable"
        case .declineBench: "Banc à abdos / décliné"
        case .squatRack: "Rack / cage à squat"
        case .smithMachine: "Smith machine (multipower)"
        case .landmine: "Landmine"
        case .dualCable: "Cable Crossover (poulies vis-à-vis)"
        case .cableStation: "Poulie réglable"
        case .latPulldown: "Lat Pulldown (tirage vertical)"
        case .seatedRow: "Seated Row poulie basse"
        case .tBarRow: "T-Bar Row"
        case .chestPressMachine: "Chest Press"
        case .inclinePressMachine: "Incline Chest Press"
        case .declinePressMachine: "Decline Chest Press"
        case .pecDeck: "Pec Fly / Rear Delt (butterfly)"
        case .shoulderPressMachine: "Shoulder Press"
        case .lateralRaiseMachine: "Lateral Raise"
        case .rowMachine: "Seated Row (machine, appui poitrine)"
        case .highRowMachine: "High Row"
        case .pulloverMachine: "Pullover"
        case .assistedMachine: "Assisted Chin / Dip"
        case .bicepsMachine: "Biceps Curl"
        case .tricepsMachine: "Seated Dip"
        case .tricepsExtensionMachine: "Triceps Extension"
        case .preacherBench: "Pupitre à curl (Scott)"
        case .abCrunchMachine: "Abdominal Crunch"
        case .rotaryTorso: "Rotary Torso"
        case .kneeRaiseStation: "Vertical Knee Raise (chaise romaine)"
        case .backExtension: "Back Extension 45° (banc à lombaires)"
        case .lowerBackMachine: "Lower Back"
        case .abWheel: "Roue abdominale"
        case .pullUpBar: "Barre de traction"
        case .dipStation: "Barres parallèles (dips)"
        case .suspensionTrainer: "Sangles de suspension"
        case .bodyweight: "Poids du corps"
        case .legPress: "Leg Press 45°"
        case .seatedLegPress: "Seated Leg Press (presse horizontale)"
        case .hackSquat: "Hack Squat"
        case .legExtension: "Leg Extension"
        case .legCurl: "Seated Leg Curl"
        case .lyingLegCurl: "Lying Leg Curl"
        case .calfMachine: "Standing Calf"
        case .seatedCalf: "Seated Calf"
        case .hipThrustMachine: "Hip Thrust"
        case .abductorMachine: "Hip Abductor / Adductor"
        case .gluteMachine: "Glute (kickback machine)"
        case .treadmill: "Treadmill (tapis de course)"
        case .uprightBike: "Upright Bike (vélo droit)"
        case .recumbentBike: "Recumbent Bike (vélo semi-allongé)"
        case .indoorCycle: "Indoor Cycle (vélo de biking)"
        case .elliptical: "Cross Trainer (elliptique)"
        case .rower: "Rower (rameur)"
        case .stairClimber: "Stair Climber (escalier)"
        case .skiErg: "Ski Erg (simulateur de ski)"
        case .airBike: "Air Bike (vélo à air)"
        }
    }

    var isCardio: Bool {
        switch self {
        case .treadmill, .uprightBike, .recumbentBike, .indoorCycle, .elliptical, .rower, .stairClimber, .skiErg, .airBike: true
        default: false
        }
    }

    var symbol: String {
        switch self {
        case .barbell, .ezBar, .trapBar, .squatRack, .smithMachine, .landmine: "figure.strengthtraining.traditional"
        case .dumbbells, .kettlebells: "dumbbell.fill"
        case .flatBench, .inclineBench, .declineBench, .preacherBench: "bed.double.fill"
        case .dualCable, .cableStation, .latPulldown, .seatedRow: "cable.connector"
        case .pullUpBar, .dipStation, .bodyweight, .suspensionTrainer: "figure.cross.training"
        case .abCrunchMachine, .rotaryTorso, .kneeRaiseStation, .backExtension, .lowerBackMachine, .abWheel: "figure.core.training"
        case .legPress, .seatedLegPress, .hackSquat, .legExtension, .legCurl, .lyingLegCurl, .calfMachine, .seatedCalf,
             .hipThrustMachine, .abductorMachine, .gluteMachine: "figure.step.training"
        case .treadmill: "figure.run"
        case .uprightBike, .recumbentBike, .indoorCycle, .airBike: "figure.indoor.cycle"
        case .elliptical: "figure.elliptical"
        case .rower: "figure.rower"
        case .stairClimber: "figure.stair.stepper"
        case .skiErg: "figure.skiing.crosscountry"
        default: "gearshape.2.fill"
        }
    }
}

/// One exercise of the library.
struct ExerciseDef: Identifiable, Hashable {
    let id: String
    /// Name printed on the machine by the manufacturers, or the usual gym name for free weights.
    let official: String
    /// What it is, in French ("Presse pectoraux assis").
    let fr: String
    let muscle: MuscleGroup
    let secondary: [MuscleGroup]
    /// All of these are needed.
    let equipment: [Equipment]
    /// Loaded on a 20 kg Olympic bar (plate calculator).
    let isBarbell: Bool
    /// Weight added when progressing.
    let increment: Double
    let compound: Bool
    /// Technique cue shown during the workout.
    let cue: String
    /// Lower-cased spellings used to recognise the exercise in a photo or a note.
    let aliases: [String]
    /// Held for time: "reps" are seconds (plank).
    var timed = false
    /// Assisted machine: the weight helps you, progressing means lowering it.
    var assisted = false

    /// The name shown in the app: the name the user gave it in their gym, else the official one.
    var name: String { MachineStore.shared.names[id] ?? official }
    /// Subtitle: the French description when the name is the machine's English name.
    var subtitle: String { fr == name ? "" : fr }
    var isMachine: Bool { !equipment.contains { [.barbell, .dumbbells, .ezBar, .kettlebells, .bodyweight, .pullUpBar, .dipStation].contains($0) } }

    /// What the weight written for each set means: per dumbbell, per arm, the whole bar… (the user can change it per machine).
    var loadMode: LoadMode { MachineStore.shared.loadModes[id] ?? defaultLoadMode }

    var defaultLoadMode: LoadMode {
        if assisted { return .assisted }
        if timed && !equipment.contains(.dumbbells) && !equipment.contains(.kettlebells) { return .bodyweight }
        if LoadMode.oneWeight.contains(id) { return .total }
        if LoadMode.oneArm.contains(id) { return .perArm }
        if equipment.contains(.dumbbells) || equipment.contains(.kettlebells) { return .perDumbbell }
        if equipment.contains(.dualCable) { return .perSide }
        if equipment.contains(.barbell) || equipment.contains(.ezBar) || equipment.contains(.trapBar) { return .barbell }
        if equipment.contains(.smithMachine) { return .plates }
        if equipment.allSatisfy({ [.bodyweight, .pullUpBar, .dipStation, .suspensionTrainer, .flatBench, .declineBench, .backExtension, .kneeRaiseStation, .abWheel].contains($0) }) { return .bodyweight }
        if equipment.contains(where: { [.legPress, .hackSquat, .tBarRow, .landmine].contains($0) }) { return .plates }
        return .stack
    }
}

/// How to read a weight. Shown next to every set so nobody wonders whether it is per arm or in total.
enum LoadMode: String, CaseIterable, Identifiable, Codable {
    case barbell, total, perDumbbell, perArm, perSide, stack, plates, bodyweight, assisted
    var id: String { rawValue }

    /// Next to the weight of a set.
    var short: String {
        switch self {
        case .barbell: "total, barre comprise"
        case .total: "total"
        case .perDumbbell: "par haltère"
        case .perArm: "par bras"
        case .perSide: "par côté"
        case .stack: "total (plaque machine)"
        case .plates: "disques ajoutés, total"
        case .bodyweight: "lest ajouté"
        case .assisted: "assistance"
        }
    }

    /// Under the weight of each set.
    var row: String {
        switch self {
        case .barbell: "barre incl."
        case .total: "total"
        case .perDumbbell: "/ haltère"
        case .perArm: "/ bras"
        case .perSide: "/ côté"
        case .stack: "total"
        case .plates: "disques"
        case .bodyweight: "lest"
        case .assisted: "aide"
        }
    }

    /// Settings picker.
    var label: String {
        switch self {
        case .barbell: "Total, barre comprise (barre olympique = 20 kg)"
        case .total: "Poids total (une seule charge)"
        case .perDumbbell: "Par haltère (chaque main)"
        case .perArm: "Par bras (exercice à un bras)"
        case .perSide: "Par côté (chaque poulie / chaque bras de la machine)"
        case .stack: "Total affiché sur la machine"
        case .plates: "Disques ajoutés au total (sans la barre / le chariot)"
        case .bodyweight: "Poids du corps + lest éventuel"
        case .assisted: "Assistance (plus c'est lourd, plus c'est facile)"
        }
    }

    /// Words for the voice coach ("22 kilos par haltère").
    var spoken: String {
        switch self {
        case .perDumbbell: " par haltère"
        case .perArm: " par bras"
        case .perSide: " de chaque côté"
        case .assisted: " d'assistance"
        default: ""
        }
    }

    /// Exercises done with a single weight held with both hands.
    static let oneWeight: Set<String> = ["gobletSquat", "kettlebellSwing", "dbOverhead", "landminePress", "dbPullover"]
    /// Exercises done one arm at a time: the weight is the one of one arm.
    static let oneArm: Set<String> = ["dbRow", "singleArmPulldown", "concentrationCurl", "bayesianCurl", "cableLateral", "kickback", "cableKickback"]
}

/// What the user writes about the machines of their gym: the name on the machine and the settings (seat, back pad…).
/// Observable so the screens update as soon as a name changes.
@Observable
final class MachineStore {
    static let shared = MachineStore()
    private static let namesKey = "jarvis.customNames"
    private static let notesKey = "jarvis.machineNotes"
    private static let loadKey = "jarvis.loadModes"
    private static let photosKey = "jarvis.exercisePhotos"

    private(set) var names: [String: String]
    private(set) var notes: [String: String]
    private(set) var loadModes: [String: LoadMode]
    /// Exercises with the user's own photo (saved in Documents/ExercisePhotos/<id>.jpg).
    private(set) var photos: Set<String>

    init() {
        names = (UserDefaults.standard.dictionary(forKey: Self.namesKey) as? [String: String]) ?? [:]
        notes = (UserDefaults.standard.dictionary(forKey: Self.notesKey) as? [String: String]) ?? [:]
        let raw = (UserDefaults.standard.dictionary(forKey: Self.loadKey) as? [String: String]) ?? [:]
        loadModes = raw.compactMapValues(LoadMode.init(rawValue:))
        photos = Set(UserDefaults.standard.stringArray(forKey: Self.photosKey) ?? [])
    }

    func setLoadMode(_ mode: LoadMode?, for id: String) {
        loadModes[id] = mode == ExerciseLibrary.def(id)?.defaultLoadMode ? nil : mode
        UserDefaults.standard.set(loadModes.mapValues(\.rawValue), forKey: Self.loadKey)
    }

    static func photoURL(_ id: String) -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ExercisePhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(id + ".jpg")
    }

    func setPhoto(_ jpeg: Data?, for id: String) {
        let url = Self.photoURL(id)
        if let jpeg {
            try? jpeg.write(to: url, options: .atomic)
            photos.insert(id)
        } else {
            try? FileManager.default.removeItem(at: url)
            photos.remove(id)
        }
        UserDefaults.standard.set(Array(photos), forKey: Self.photosKey)
    }

    func setName(_ name: String?, for id: String) {
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        names[id] = clean.isEmpty || clean == ExerciseLibrary.def(id)?.official ? nil : clean
        UserDefaults.standard.set(names, forKey: Self.namesKey)
    }

    func setNote(_ note: String?, for id: String) {
        let clean = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        notes[id] = clean.isEmpty ? nil : clean
        UserDefaults.standard.set(notes, forKey: Self.notesKey)
    }
}

enum ExerciseLibrary {
    private static func ex(_ id: String, _ name: String, _ fr: String? = nil, _ muscle: MuscleGroup, _ secondary: [MuscleGroup] = [], _ equipment: [Equipment],
                           bar: Bool = false, inc: Double = 2.5, compound: Bool = false, timed: Bool = false, assisted: Bool = false,
                           cue: String, aliases: [String] = []) -> ExerciseDef {
        ExerciseDef(id: id, official: name, fr: fr ?? name, muscle: muscle, secondary: secondary, equipment: equipment, isBarbell: bar, increment: inc,
                    compound: compound, cue: cue, aliases: aliases, timed: timed, assisted: assisted)
    }

    static let all: [ExerciseDef] = [
        // MARK: Chest
        ex("bench", "Développé couché barre", nil, .chest, [.triceps, .shoulders], [.barbell, .flatBench], bar: true, compound: true, cue: "Omoplates serrées, pieds ancrés, barre au bas des pecs.", aliases: ["developpe couche", "dev couche", "dc", "bench", "bench press", "couche barre"]),
        ex("inclineBench", "Développé incliné barre", nil, .chest, [.shoulders, .triceps], [.barbell, .inclineBench], bar: true, compound: true, cue: "Banc à 30°, descends sous la clavicule.", aliases: ["developpe incline", "incline barre", "di", "incline bench", "dev incline"]),
        ex("declineBench", "Développé décliné barre", nil, .chest, [.triceps], [.barbell, .declineBench], bar: true, compound: true, cue: "Pieds calés, barre vers le bas des pecs.", aliases: ["developpe decline", "decline bench", "decline press barbell"]),
        ex("dbBench", "Développé couché haltères", nil, .chest, [.triceps], [.dumbbells, .flatBench], inc: 2, compound: true, cue: "Coudes à 45°, étire bien en bas.", aliases: ["couche halteres", "developpe couche halteres", "db bench"]),
        ex("dbIncline", "Développé incliné haltères", nil, .chest, [.shoulders], [.dumbbells, .inclineBench], inc: 2, compound: true, cue: "Banc à 30°, haltères qui se rapprochent en haut sans se toucher.", aliases: ["incline halteres", "developpe incline halteres", "dih"]),
        ex("smithBench", "Développé couché Smith", nil, .chest, [.triceps], [.smithMachine, .flatBench], compound: true, cue: "Barre au-dessus du bas des pecs, trajectoire verticale.", aliases: ["smith bench", "developpe couche smith", "developpe couche multipower"]),
        ex("smithIncline", "Développé incliné Smith", nil, .chest, [.shoulders], [.smithMachine, .inclineBench], compound: true, cue: "Trajectoire guidée : pousse fort, contrôle la descente.", aliases: ["incline smith", "smith incline"]),
        ex("chestPress", "Chest Press", "Presse pectoraux assis", .chest, [.triceps], [.chestPressMachine], inc: 5, compound: true, cue: "Poignées à hauteur des pecs, ne verrouille pas les coudes.", aliases: ["chest press", "presse pec", "presse pectoraux", "presse pectoraux machine", "converging chest press", "iso lateral chest press"]),
        ex("inclinePressMachine", "Incline Chest Press", "Presse pectoraux inclinée", .chest, [.shoulders], [.inclinePressMachine], inc: 5, compound: true, cue: "Dos collé au dossier, pousse vers le haut et l'avant.", aliases: ["incline press machine", "presse inclinee", "presse inclinee machine", "iso lateral incline press", "incline chest press"]),
        ex("declinePressMachine", "Decline Chest Press", "Presse pectoraux déclinée", .chest, [.triceps], [.declinePressMachine], inc: 5, compound: true, cue: "Pousse vers le bas et l'avant, poitrine sortie.", aliases: ["decline press", "decline chest press", "iso lateral decline press", "presse declinee"]),
        ex("cableFly", "Écarté poulie vis-à-vis", "Cable crossover", .chest, [], [.dualCable], cue: "Bras légèrement fléchis, serre les pecs en fin de mouvement.", aliases: ["ecarte poulie", "cable fly", "vis a vis", "crossover", "cable crossover"]),
        ex("lowCableFly", "Écarté poulie basse", "Low-to-high cable fly", .chest, [.shoulders], [.dualCable], cue: "Poulies basses, monte les mains vers le menton : haut des pecs.", aliases: ["ecarte poulie basse", "low cable fly", "low to high fly", "cable fly low"]),
        ex("pecDeck", "Pec Fly", "Butterfly / pec deck", .chest, [], [.pecDeck], inc: 5, cue: "Garde la poitrine sortie, pause 1 s mains jointes.", aliases: ["pec deck", "butterfly", "peck deck", "pec fly", "pectoral fly", "pectoral machine"]),
        ex("dbFly", "Écarté couché haltères", "Dumbbell fly", .chest, [], [.dumbbells, .flatBench], inc: 1, cue: "Coudes légèrement fléchis, descends jusqu'à l'étirement.", aliases: ["ecarte couche", "ecarte halteres", "dumbbell fly", "chest fly dumbbell"]),
        ex("dips", "Dips aux barres parallèles", "Au poids du corps", .chest, [.triceps], [.dipStation], inc: 2.5, compound: true, cue: "Buste penché en avant pour les pecs, descends jusqu'à 90°. Poids = 0 au poids du corps ; ajoute un lest seulement si 12 reps deviennent faciles.", aliases: ["dips", "dip"]),
        ex("pushUp", "Pompes", "Push-up", .chest, [.triceps, .shoulders], [.bodyweight], inc: 0, compound: true, cue: "Corps gainé, poitrine jusqu'au sol, coudes à 45°.", aliases: ["pompes", "pompe", "push up", "push ups", "pushup"]),
        ex("assistedDip", "Assisted Dip", "Dips assistés à la machine", .chest, [.triceps], [.assistedMachine], inc: 5, compound: true, assisted: true, cue: "La charge t'aide : moins tu en mets, plus c'est dur.", aliases: ["assisted dip", "dips assistes", "dip assiste"]),

        // MARK: Back
        ex("pullUp", "Tractions", "Pull-up", .back, [.biceps], [.pullUpBar], compound: true, cue: "Poitrine vers la barre, descends bras tendus. Charge = lest (0 = poids du corps).", aliases: ["tractions", "traction", "pull up", "pullup", "chin up"]),
        ex("assistedPullUp", "Assisted Chin", "Tractions assistées à la machine", .back, [.biceps], [.assistedMachine], inc: 5, compound: true, assisted: true, cue: "La charge t'aide : baisse-la quand tu fais toutes tes reps.", aliases: ["assisted chin", "assisted pull up", "assisted chin up", "tractions assistees", "traction assistee", "gravitron"]),
        ex("latPulldown", "Lat Pulldown", "Tirage vertical poitrine", .back, [.biceps], [.latPulldown], inc: 5, compound: true, cue: "Tire les coudes vers les hanches, poitrine haute.", aliases: ["tirage vertical", "lat pulldown", "tirage poitrine", "pulldown", "lat machine"]),
        ex("closeGripPulldown", "Close Grip Pulldown", "Tirage vertical prise serrée", .back, [.biceps], [.latPulldown], inc: 5, compound: true, cue: "Prise neutre (triangle), coudes le long du corps.", aliases: ["tirage serre", "prise serree", "close grip pulldown", "tirage vertical prise serree"]),
        ex("highRow", "High Row", "Tirage haut convergent (machine)", .back, [.biceps, .rearDelts], [.highRowMachine], inc: 5, compound: true, cue: "Tire vers le bas et l'arrière, une main après l'autre si besoin.", aliases: ["high row", "iso lateral high row", "tirage haut"]),
        ex("pulloverMachine", "Pullover", "Pull-over machine", .back, [.chest], [.pulloverMachine], inc: 5, cue: "Coudes sur les appuis, ramène-les jusqu'aux hanches.", aliases: ["pullover machine", "pull over machine"]),
        ex("barbellRow", "Rowing barre", "Bent-over row", .back, [.biceps, .rearDelts], [.barbell], bar: true, compound: true, cue: "Buste à 45°, dos neutre, barre vers le nombril.", aliases: ["rowing barre", "row barre", "barbell row", "rowing"]),
        ex("dbRow", "Rowing haltère un bras", "One-arm dumbbell row", .back, [.biceps], [.dumbbells, .flatBench], inc: 2, compound: true, cue: "Tire le coude vers la hanche, pas vers le plafond.", aliases: ["rowing haltere", "row haltere", "dumbbell row"]),
        ex("chestSupportedRow", "Rowing haltères buste appuyé", "Chest-supported row", .back, [.rearDelts], [.dumbbells, .inclineBench], inc: 2, compound: true, cue: "Poitrine sur le banc incliné, tire les coudes vers l'arrière.", aliases: ["rowing buste appuye", "chest supported row", "incline row"]),
        ex("seatedRow", "Seated Cable Row", "Tirage horizontal poulie basse", .back, [.biceps], [.seatedRow], inc: 5, compound: true, cue: "Dos droit, ramène les omoplates en fin de tirage.", aliases: ["tirage horizontal", "seated row", "rowing assis", "poulie basse", "seated cable row", "low pulley row"]),
        ex("rowMachine", "Seated Row", "Rowing assis machine (appui poitrine)", .back, [.biceps, .rearDelts], [.rowMachine], inc: 5, compound: true, cue: "Poitrine contre l'appui, tire les coudes loin derrière.", aliases: ["row machine", "seated row machine", "low row", "iso lateral row", "rowing machine", "converging row", "diverging row"]),
        ex("tBarRow", "T-Bar Row", "Rowing T-bar", .back, [.biceps], [.tBarRow], compound: true, cue: "Poitrine sur l'appui, tire avec les coudes.", aliases: ["t bar", "tbar", "rowing t"]),
        ex("invertedRow", "Rowing inversé", "Inverted row", .back, [.biceps], [.smithMachine], inc: 0, compound: true, cue: "Sous la barre du Smith, corps gainé, poitrine à la barre.", aliases: ["rowing inverse", "inverted row", "australian pull up"]),
        ex("straightArmPulldown", "Pull-over poulie", "Straight-arm pulldown", .back, [], [.cableStation], cue: "Bras tendus, descends la barre jusqu'aux cuisses.", aliases: ["pull over", "pullover", "straight arm pulldown"]),
        ex("singleArmPulldown", "Tirage unilatéral poulie haute", "Single-arm pulldown", .back, [.biceps], [.cableStation], inc: 2.5, cue: "Un bras, tire le coude vers la hanche en étirant bien en haut.", aliases: ["tirage unilateral", "single arm pulldown", "single arm lat pulldown"]),
        // Traps
        ex("dbShrug", "Shrug haltères", "Haussements d'épaules", .traps, [], [.dumbbells], inc: 2, cue: "Monte les épaules vers les oreilles, pause 1 s, sans rouler.", aliases: ["shrug", "shrugs", "haussement epaules", "haussements d epaules", "dumbbell shrug"]),
        ex("barbellShrug", "Shrug barre", nil, .traps, [], [.barbell], bar: true, cue: "Bras tendus, épaules vers les oreilles.", aliases: ["shrug barre", "barbell shrug"]),
        ex("smithShrug", "Shrug Smith", nil, .traps, [], [.smithMachine], cue: "Trajectoire guidée, pause en haut.", aliases: ["shrug smith", "smith shrug"]),
        // Lower back
        ex("backExtension", "Back Extension", "Extensions lombaires au banc 45°", .lowerBack, [.glutes, .hamstrings], [.backExtension], inc: 2.5, cue: "Descends dos neutre, remonte en serrant les fessiers. Charge = disque contre la poitrine.", aliases: ["back extension", "extension lombaire", "extensions lombaires", "hyperextension", "banc lombaire", "lombaires"]),
        ex("lowerBackMachine", "Lower Back", "Lombaires à la machine", .lowerBack, [.glutes], [.lowerBackMachine], inc: 5, cue: "Mouvement lent et contrôlé, ne te cambre pas en fin d'extension.", aliases: ["lower back", "lombaires machine", "back extension machine"]),

        // MARK: Shoulders
        ex("ohp", "Développé militaire barre", "Overhead press", .shoulders, [.triceps], [.barbell, .squatRack], bar: true, compound: true, cue: "Fessiers serrés, la tête passe sous la barre puis revient.", aliases: ["developpe militaire", "militaire", "ohp", "overhead press", "military press"]),
        ex("smithOHP", "Développé militaire Smith", nil, .shoulders, [.triceps], [.smithMachine, .inclineBench], compound: true, cue: "Assis, barre devant le visage, jusqu'au menton.", aliases: ["militaire smith", "smith shoulder press", "developpe epaules smith"]),
        ex("dbShoulderPress", "Développé épaules haltères assis", nil, .shoulders, [.triceps], [.dumbbells, .inclineBench], inc: 2, compound: true, cue: "Dossier à 80°, haltères jusqu'aux oreilles.", aliases: ["developpe halteres assis", "shoulder press halteres", "developpe epaules"]),
        ex("arnoldPress", "Arnold press", nil, .shoulders, [.triceps], [.dumbbells, .inclineBench], inc: 2, compound: true, cue: "Paumes vers toi en bas, tourne en poussant.", aliases: ["arnold press", "developpe arnold"]),
        ex("shoulderPressMachine", "Shoulder Press", "Presse épaules", .shoulders, [.triceps], [.shoulderPressMachine], inc: 5, compound: true, cue: "Poignées sous le menton au départ.", aliases: ["shoulder press", "presse epaules", "presse epaules machine"]),
        ex("landminePress", "Landmine press", nil, .shoulders, [.chest], [.landmine], inc: 2.5, compound: true, cue: "Un bras, pousse la barre vers le haut et l'avant.", aliases: ["landmine press"]),
        ex("lateralRaise", "Élévations latérales haltères", "Lateral raise", .shoulders, [], [.dumbbells], inc: 1, cue: "Monte avec les coudes jusqu'à l'horizontale, descente lente.", aliases: ["elevations laterales", "elevation laterale", "lateral raise", "oiseau lateral"]),
        ex("cableLateral", "Élévations latérales poulie", nil, .shoulders, [], [.cableStation], inc: 1.25, cue: "Poulie basse derrière toi, tension constante.", aliases: ["laterale poulie", "cable lateral"]),
        ex("lateralMachine", "Lateral Raise", "Élévations latérales machine", .shoulders, [], [.lateralRaiseMachine], inc: 2.5, cue: "Coudes contre les coussins, monte à l'horizontale.", aliases: ["lateral machine", "lateral raise machine", "elevations laterales machine"]),
        ex("frontRaise", "Élévations frontales", "Front raise", .shoulders, [], [.dumbbells], inc: 1, cue: "Bras presque tendus jusqu'à hauteur des yeux.", aliases: ["elevations frontales", "elevation frontale", "front raise"]),
        ex("uprightRow", "Tirage menton", "Upright row", .shoulders, [.traps], [.cableStation], inc: 2.5, cue: "Prise large, coudes plus hauts que les mains, jusqu'à la poitrine.", aliases: ["tirage menton", "upright row", "rowing menton"]),
        ex("facePull", "Face pull", nil, .rearDelts, [.back], [.cableStation], cue: "Corde vers le front, coudes hauts, rotation externe en fin.", aliases: ["face pull", "facepull"]),
        ex("reversePecDeck", "Rear Delt", "Oiseau machine (pec deck inversé)", .rearDelts, [], [.pecDeck], inc: 2.5, cue: "Bras tendus, écarte en arrière sans hausser les épaules.", aliases: ["oiseau machine", "reverse pec deck", "reverse fly", "rear delt", "rear deltoid"]),
        ex("dbRearDelt", "Oiseau haltères", "Rear delt fly", .rearDelts, [], [.dumbbells, .inclineBench], inc: 1, cue: "Poitrine sur le banc incliné, écarte vers l'extérieur.", aliases: ["oiseau", "rear delt"]),
        ex("cableRearDelt", "Oiseau poulies vis-à-vis", "Cable rear delt fly", .rearDelts, [], [.dualCable], inc: 1.25, cue: "Câbles croisés, écarte bras tendus vers l'arrière.", aliases: ["oiseau poulie", "cable rear delt", "reverse cable fly"]),

        // MARK: Biceps & forearms
        ex("ezCurl", "Curl barre EZ", nil, .biceps, [], [.ezBar], inc: 1.25, cue: "Coudes fixes, pas d'élan.", aliases: ["curl ez", "curl barre", "barbell curl"]),
        ex("barbellCurl", "Curl barre droite", nil, .biceps, [.forearms], [.barbell], inc: 2.5, cue: "Coudes collés, monte sans balancer le buste.", aliases: ["curl barre droite", "straight bar curl"]),
        ex("inclineCurl", "Curl incliné haltères", nil, .biceps, [], [.dumbbells, .inclineBench], inc: 1, cue: "Banc à 45°, bras derrière le corps : gros étirement.", aliases: ["curl incline"]),
        ex("dbCurl", "Curl haltères", nil, .biceps, [], [.dumbbells], inc: 1, cue: "Supination en montant, coudes fixes, descente lente.", aliases: ["curl halteres", "dumbbell curl"]),
        ex("hammerCurl", "Curl marteau", "Hammer curl", .biceps, [.forearms], [.dumbbells], inc: 1, cue: "Prise neutre, monte jusqu'à l'épaule.", aliases: ["curl marteau", "hammer curl", "hammer"]),
        ex("concentrationCurl", "Curl concentré", nil, .biceps, [], [.dumbbells, .flatBench], inc: 1, cue: "Coude contre la cuisse, serre fort en haut.", aliases: ["curl concentre", "concentration curl"]),
        ex("preacherCurl", "Curl pupitre", "Preacher curl", .biceps, [], [.preacherBench, .ezBar], inc: 1.25, cue: "Descends presque bras tendu, sans rebond.", aliases: ["curl pupitre", "preacher", "larry scott"]),
        ex("cableCurl", "Curl poulie", nil, .biceps, [], [.cableStation], inc: 2.5, cue: "Tension constante, contracte fort en haut.", aliases: ["curl poulie", "cable curl"]),
        ex("bayesianCurl", "Curl poulie dos à la poulie", "Bayesian curl", .biceps, [], [.cableStation], inc: 1.25, cue: "Dos à la poulie, bras derrière le corps : étirement maximal.", aliases: ["bayesian curl", "curl bayesian"]),
        ex("bicepsMachine", "Biceps Curl", "Curl biceps à la machine", .biceps, [], [.bicepsMachine], inc: 2.5, cue: "Coudes alignés avec l'axe de la machine.", aliases: ["machine biceps", "curl biceps machine", "biceps curl machine"]),
        ex("reverseCurl", "Curl prise inversée", "Reverse curl", .forearms, [.biceps], [.ezBar], inc: 1.25, cue: "Paumes vers le bas, poignets droits.", aliases: ["curl inverse", "reverse curl", "curl pronation"]),
        ex("wristCurl", "Curl poignets", "Wrist curl", .forearms, [], [.dumbbells, .flatBench], inc: 1, cue: "Avant-bras sur le banc, seuls les poignets bougent.", aliases: ["curl poignet", "curl poignets", "wrist curl", "flexion poignets"]),
        ex("farmerWalk", "Marche du fermier", "Farmer's walk", .forearms, [.traps], [.dumbbells], inc: 2, timed: true, cue: "Haltères lourds, buste droit, marche à petits pas. « Reps » = secondes.", aliases: ["marche du fermier", "farmer walk", "farmers walk", "farmer carry"]),

        // MARK: Triceps
        ex("ropePushdown", "Extension triceps poulie corde", "Rope pushdown", .triceps, [], [.cableStation], inc: 2.5, cue: "Coudes collés, écarte la corde en bas.", aliases: ["extension corde", "pushdown", "triceps poulie", "corde"]),
        ex("barPushdown", "Extension triceps poulie barre", "Bar pushdown", .triceps, [], [.cableStation], inc: 2.5, cue: "Barre droite ou en V, coudes fixes, extension complète.", aliases: ["extension barre poulie", "bar pushdown", "pushdown barre", "v bar pushdown"]),
        ex("overheadCable", "Extension triceps au-dessus de la tête", "Overhead cable extension", .triceps, [], [.cableStation], inc: 2.5, cue: "Dos à la poulie, étire le triceps derrière la tête.", aliases: ["extension nuque", "overhead extension", "extension au dessus"]),
        ex("dbOverhead", "Extension triceps haltère nuque", "Overhead dumbbell extension", .triceps, [], [.dumbbells, .inclineBench], inc: 2, cue: "Assis, un haltère à deux mains, descends derrière la tête.", aliases: ["extension haltere nuque", "overhead dumbbell extension", "french press"]),
        ex("kickback", "Kickback haltère", nil, .triceps, [], [.dumbbells, .flatBench], inc: 1, cue: "Bras parallèle au sol, tends l'avant-bras vers l'arrière.", aliases: ["kickback", "kick back", "extension triceps penche"]),
        ex("skullCrusher", "Barre au front", "Skull crusher", .triceps, [], [.ezBar, .flatBench], inc: 1.25, cue: "Barre vers le front, coudes fixes et serrés.", aliases: ["barre au front", "skull crusher"]),
        ex("closeGripBench", "Développé couché prise serrée", "Close-grip bench press", .triceps, [.chest], [.barbell, .flatBench], bar: true, compound: true, cue: "Mains largeur d'épaules, coudes le long du corps.", aliases: ["prise serree", "close grip"]),
        ex("tricepsMachine", "Seated Dip", "Machine dips : assis, tu pousses les poignées vers le bas", .triceps, [.chest], [.tricepsMachine], inc: 5, compound: true, cue: "Dos contre le dossier, coudes serrés le long du corps : pousse les poignées vers le bas jusqu'aux bras tendus, remonte lentement jusqu'à 90°.", aliases: ["machine triceps", "dips machine", "seated dip", "triceps dip machine"]),
        ex("tricepsExtensionMachine", "Triceps Extension", "Extension triceps à la machine", .triceps, [], [.tricepsExtensionMachine], inc: 2.5, cue: "Coudes sur l'appui, aligne-les avec l'axe de rotation.", aliases: ["triceps extension", "triceps extension machine", "extension triceps machine"]),
        ex("benchDips", "Dips entre deux bancs", "Bench dips", .triceps, [.chest], [.flatBench], inc: 2.5, cue: "Mains sur le banc, descends les coudes à 90°.", aliases: ["dips banc", "bench dips", "dips entre bancs"]),

        // MARK: Core
        ex("abCrunch", "Abdominal Crunch", "Crunch à la machine", .abs, [], [.abCrunchMachine], inc: 5, cue: "Enroule le buste en soufflant, ne tire pas avec les bras.", aliases: ["abdominal crunch", "crunch machine", "machine abdos", "abdominal", "abdos machine", "ab crunch"]),
        ex("rotaryTorso", "Rotary Torso", "Rotation du buste à la machine (obliques)", .obliques, [.abs], [.rotaryTorso], inc: 5, cue: "Bassin fixe, tourne lentement le buste, chaque côté.", aliases: ["rotary torso", "rotation buste", "torso rotation", "obliques machine"]),
        ex("kneeRaise", "Vertical Knee Raise", "Relevé de genoux à la chaise romaine", .abs, [.obliques], [.kneeRaiseStation], inc: 0, cue: "Dos collé au dossier, monte les genoux en enroulant le bassin.", aliases: ["vertical knee raise", "knee raise", "releve de genoux", "releves de genoux", "chaise romaine", "captain chair"]),
        ex("hangingLegRaise", "Relevé de jambes suspendu", "Hanging leg raise", .abs, [.obliques], [.pullUpBar], inc: 0, cue: "Sans balancer, monte les jambes en enroulant le bassin.", aliases: ["releve de jambes", "releves de jambes", "hanging leg raise", "leg raise"]),
        ex("cableCrunch", "Crunch poulie haute", "Cable crunch", .abs, [], [.cableStation], inc: 2.5, cue: "À genoux, corde derrière la tête, enroule le buste vers les cuisses.", aliases: ["crunch poulie", "cable crunch", "crunch a genoux poulie"]),
        ex("declineCrunch", "Crunch banc décliné", "Decline crunch", .abs, [], [.declineBench], inc: 2.5, cue: "Pieds calés, enroule sans tirer sur la nuque. Charge = disque.", aliases: ["crunch decline", "decline crunch", "sit up decline", "banc abdos"]),
        ex("crunch", "Crunch au sol", nil, .abs, [], [.bodyweight], inc: 0, cue: "Bas du dos au sol, décolle les omoplates en soufflant.", aliases: ["crunch", "crunchs", "abdos crunch"]),
        ex("plank", "Gainage planche", "Plank", .abs, [.obliques], [.bodyweight], inc: 0, timed: true, cue: "Corps aligné, fessiers et abdos serrés. « Reps » = secondes.", aliases: ["gainage", "planche", "plank", "gainage ventral"]),
        ex("sidePlank", "Gainage latéral", "Side plank", .obliques, [.abs], [.bodyweight], inc: 0, timed: true, cue: "Sur l'avant-bras, bassin haut. « Reps » = secondes par côté.", aliases: ["gainage lateral", "side plank", "planche laterale"]),
        ex("abWheel", "Roue abdominale", "Ab wheel rollout", .abs, [], [.abWheel], inc: 0, cue: "Dos rond, avance jusqu'où tu gardes le bas du dos neutre.", aliases: ["roue abdominale", "ab wheel", "rollout", "roulette abdos"]),
        ex("woodchop", "Bûcheron poulie", "Cable woodchop", .obliques, [.abs], [.cableStation], inc: 2.5, cue: "Bras tendus, la rotation vient du buste, pas des bras.", aliases: ["bucheron", "woodchop", "wood chop", "woodchopper"]),
        ex("pallofPress", "Pallof press", nil, .obliques, [.abs], [.cableStation], inc: 1.25, cue: "De profil à la poulie, pousse les mains devant toi sans tourner.", aliases: ["pallof press", "pallof"]),
        ex("russianTwist", "Russian twist", nil, .obliques, [.abs], [.dumbbells], inc: 1, cue: "Pieds décollés, touche le sol de chaque côté avec l'haltère.", aliases: ["russian twist", "rotation russe"]),

        // MARK: Quads
        ex("squat", "Squat barre", "Back squat", .quads, [.glutes], [.barbell, .squatRack], bar: true, compound: true, cue: "Genoux dans l'axe des pieds, descends sous le parallèle si possible.", aliases: ["squat", "back squat"]),
        ex("frontSquat", "Front squat", nil, .quads, [.glutes, .abs], [.barbell, .squatRack], bar: true, compound: true, cue: "Barre sur les épaules avant, coudes hauts, buste droit.", aliases: ["front squat", "squat avant"]),
        ex("smithSquat", "Squat Smith", nil, .quads, [.glutes], [.smithMachine], compound: true, cue: "Pieds légèrement devant la barre, descends contrôlé.", aliases: ["squat smith", "smith squat", "squat multipower"]),
        ex("gobletSquat", "Goblet squat", nil, .quads, [.glutes], [.dumbbells], inc: 2, compound: true, cue: "Haltère contre la poitrine, coudes entre les genoux en bas.", aliases: ["goblet squat", "squat goblet"]),
        ex("hackSquat", "Hack Squat", nil, .quads, [.glutes], [.hackSquat], inc: 5, compound: true, cue: "Pieds au milieu de la plateforme, descente contrôlée.", aliases: ["hack squat", "hack"]),
        ex("legPress", "Leg Press", "Presse à cuisses 45°", .quads, [.glutes], [.legPress], inc: 10, compound: true, cue: "Bas du dos collé, ne verrouille pas les genoux.", aliases: ["presse", "leg press", "presse a cuisses", "presse 45"]),
        ex("seatedLegPress", "Seated Leg Press", "Presse horizontale assise", .quads, [.glutes], [.seatedLegPress], inc: 5, compound: true, cue: "Dos collé, pousse avec tout le pied, genoux dans l'axe.", aliases: ["seated leg press", "presse horizontale", "presse assise", "horizontal leg press"]),
        ex("legExtension", "Leg Extension", "Extension des jambes", .quads, [], [.legExtension], inc: 5, cue: "Pause 1 s jambes tendues.", aliases: ["leg extension", "extension jambes", "extension quadriceps"]),
        ex("lunges", "Fentes marchées haltères", "Walking lunges", .quads, [.glutes], [.dumbbells], inc: 2, compound: true, cue: "Grand pas, genou arrière frôle le sol. Reps = par jambe.", aliases: ["fentes", "fentes marchees", "walking lunges", "lunges"]),
        ex("bulgarian", "Fentes bulgares haltères", "Bulgarian split squat", .quads, [.glutes], [.dumbbells, .flatBench], inc: 2, compound: true, cue: "Pied arrière sur le banc, genou avant au-dessus du pied.", aliases: ["fentes bulgares", "bulgarian", "split squat"]),

        // MARK: Hamstrings & glutes
        ex("rdl", "Soulevé de terre roumain", "Romanian deadlift", .hamstrings, [.glutes, .lowerBack], [.barbell], bar: true, compound: true, cue: "Hanches en arrière, barre contre les cuisses, dos neutre.", aliases: ["souleve de terre roumain", "rdl", "sdt roumain", "romanian"]),
        ex("dbRdl", "Soulevé de terre roumain haltères", nil, .hamstrings, [.glutes], [.dumbbells], inc: 2, compound: true, cue: "Haltères le long des jambes, hanches loin derrière.", aliases: ["rdl halteres", "souleve de terre roumain halteres", "dumbbell rdl"]),
        ex("deadlift", "Soulevé de terre", "Deadlift", .hamstrings, [.glutes, .back, .lowerBack], [.barbell], bar: true, inc: 5, compound: true, cue: "Barre au-dessus du milieu du pied, pousse le sol.", aliases: ["souleve de terre", "sdt", "deadlift"]),
        ex("trapBarDeadlift", "Soulevé de terre trap bar", "Trap bar deadlift", .glutes, [.quads, .hamstrings], [.trapBar], inc: 5, compound: true, cue: "Au centre de la barre, pousse le sol, dos neutre.", aliases: ["trap bar", "hex bar", "trap bar deadlift", "sdt trap bar"]),
        ex("legCurl", "Seated Leg Curl", "Leg curl assis", .hamstrings, [], [.legCurl], inc: 5, cue: "Cuisses bloquées, descente lente.", aliases: ["leg curl", "curl jambes", "ischios machine", "leg curl assis", "seated leg curl"]),
        ex("lyingLegCurl", "Lying Leg Curl", "Leg curl allongé", .hamstrings, [], [.lyingLegCurl], inc: 5, cue: "Hanches collées au banc, ramène les talons aux fessiers.", aliases: ["lying leg curl", "leg curl allonge", "leg curl couche", "prone leg curl"]),
        ex("kettlebellSwing", "Kettlebell swing", nil, .glutes, [.hamstrings], [.kettlebells], inc: 4, compound: true, cue: "Mouvement de hanches explosif, bras relâchés.", aliases: ["kettlebell swing", "swing kettlebell", "kb swing"]),
        ex("hipThrust", "Hip Thrust", "Hip thrust à la machine", .glutes, [.hamstrings], [.hipThrustMachine], inc: 5, compound: true, cue: "Menton rentré, serre les fessiers 1 s en haut.", aliases: ["hip thrust", "hip thrust machine", "glute bridge machine"]),
        ex("barbellHipThrust", "Hip thrust barre", nil, .glutes, [.hamstrings], [.barbell, .flatBench], bar: true, compound: true, cue: "Haut du dos sur le banc, barre sur les hanches avec un coussin.", aliases: ["hip thrust barre", "barbell hip thrust", "pont fessier barre"]),
        ex("gluteKickback", "Glute", "Kickback fessiers à la machine", .glutes, [], [.gluteMachine], inc: 5, cue: "Pousse le talon vers l'arrière, sans cambrer.", aliases: ["glute machine", "glute kickback", "rear kick", "kickback machine", "fessiers machine"]),
        ex("cableKickback", "Kickback poulie", "Cable glute kickback", .glutes, [], [.cableStation], inc: 1.25, cue: "Sangle à la cheville, jambe tendue vers l'arrière.", aliases: ["kickback poulie", "cable kickback", "extension hanche poulie"]),
        ex("hipAbduction", "Hip Abduction", "Abducteurs à la machine", .glutes, [], [.abductorMachine], inc: 5, cue: "Écarte les genoux, buste légèrement penché pour le moyen fessier.", aliases: ["abducteur", "abducteurs", "hip abduction", "abductor", "abduction"]),
        ex("hipAdduction", "Hip Adduction", "Adducteurs à la machine", .adductors, [], [.abductorMachine], inc: 5, cue: "Serre les genoux, retour lent.", aliases: ["adducteur", "adducteurs", "hip adduction", "adductor", "adduction"]),

        // MARK: Calves
        ex("calfRaise", "Standing Calf", "Mollets debout à la machine", .calves, [], [.calfMachine], inc: 5, cue: "Amplitude complète, pause en bas.", aliases: ["mollets", "calf raise", "calf", "standing calf", "mollets debout"]),
        ex("seatedCalf", "Seated Calf", "Mollets assis à la machine", .calves, [], [.seatedCalf], inc: 5, cue: "Genoux sous l'appui, monte haut, étire en bas.", aliases: ["seated calf", "mollets assis", "seated calf raise"]),
        ex("legPressCalf", "Mollets à la presse", "Leg press calf raise", .calves, [], [.legPress], inc: 10, cue: "Avant des pieds sur le bas de la plateforme, genoux tendus.", aliases: ["mollets presse", "calf press", "leg press calf"]),
        ex("smithCalf", "Mollets Smith", nil, .calves, [], [.smithMachine], inc: 5, cue: "Pointe des pieds sur un step, amplitude complète.", aliases: ["mollets smith", "smith calf raise"]),
    ]

    /// Names as they were before (records and notes written with them are still recognised).
    static let formerNames: [String: [String]] = [
        "chestPress": ["presse pectoraux machine"], "inclinePressMachine": ["presse inclinee machine"], "pecDeck": ["pec deck butterfly"],
        "latPulldown": ["tirage vertical"], "closeGripPulldown": ["tirage vertical prise serree"], "seatedRow": ["tirage horizontal poulie"],
        "shoulderPressMachine": ["presse epaules machine"], "lateralMachine": ["elevations laterales machine"], "reversePecDeck": ["oiseau machine"],
        "bicepsMachine": ["curl biceps machine"], "tricepsMachine": ["dips machine"], "legPress": ["presse a cuisses"], "legCurl": ["leg curl"],
        "calfRaise": ["mollets debout"], "hackSquat": ["hack squat"], "hipThrust": ["hip thrust"],
    ]

    static let byID: [String: ExerciseDef] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func def(_ id: String) -> ExerciseDef? { byID[id] }

    static func available(with equipment: Set<Equipment>) -> [ExerciseDef] {
        all.filter { $0.equipment.allSatisfy { $0 == .bodyweight || equipment.contains($0) } }
    }

    /// Extra spellings seen in other apps (Strong, Hevy, gym screens), in English and French, already folded.
    static let extraAliases: [String: [String]] = [
        "bench": ["bench press", "barbell bench press", "flat bench press", "developpe couche barre", "couche barre", "d c", "dev couche", "developpe couche", "bench barbell", "chest press barbell"],
        "inclineBench": ["incline bench press", "incline barbell bench press", "incline press barbell", "developpe incline", "dev incline barre"],
        "dbBench": ["dumbbell bench press", "db bench press", "bench press dumbbell", "developpe couche halteres", "couche halteres", "dc halteres"],
        "dbIncline": ["incline dumbbell press", "incline dumbbell bench press", "incline bench press dumbbell", "incline press dumbbell", "developpe incline halteres", "incline halteres", "di halteres"],
        "smithIncline": ["incline bench press smith machine", "smith incline press", "incline smith", "developpe incline smith", "incline press smith", "developpe incline multipower"],
        "chestPress": ["chest press", "chest press machine", "iso lateral chest press", "seated chest press", "presse pectoraux", "presse pecs", "chest press hammer"],
        "inclinePressMachine": ["incline chest press", "incline press machine", "incline chest press machine", "iso lateral incline press", "presse inclinee", "presse pectoraux inclinee"],
        "cableFly": ["cable fly", "cable crossover", "cable fly crossover", "chest fly cable", "standing cable fly", "ecarte poulie", "ecartes poulie", "vis a vis", "poulie vis a vis"],
        "pecDeck": ["pec deck", "chest fly machine", "butterfly", "machine fly", "pec fly", "fly machine", "ecarte machine", "chest fly"],
        "dips": ["chest dip", "dip", "dips", "dips lestes", "weighted dips", "triceps dip"],
        "pullUp": ["pull up", "pull ups", "pullup", "chin up", "chin ups", "weighted pull up", "tractions lestees", "traction lestee", "tractions", "traction"],
        "latPulldown": ["lat pulldown", "lat pulldown cable", "lat pull down", "wide grip lat pulldown", "tirage vertical", "tirage poitrine", "tirage nuque", "pulldown"],
        "closeGripPulldown": ["close grip lat pulldown", "lat pulldown close grip", "v bar pulldown", "tirage vertical serre", "tirage prise serree"],
        "barbellRow": ["bent over row", "bent over row barbell", "barbell row", "pendlay row", "rowing barre", "rowing buste penche"],
        "dbRow": ["dumbbell row", "one arm dumbbell row", "single arm row", "bent over row dumbbell", "rowing haltere", "rowing un bras"],
        "seatedRow": ["seated cable row", "seated row cable", "cable row", "rowing assis poulie", "tirage horizontal", "poulie basse"],
        "tBarRow": ["t bar row", "t-bar row", "rowing t bar", "landmine row"],
        "straightArmPulldown": ["straight arm pulldown", "cable pullover", "pull over poulie", "pullover"],
        "ohp": ["overhead press", "overhead press barbell", "military press", "standing press", "strict press", "developpe militaire", "militaire"],
        "dbShoulderPress": ["seated dumbbell press", "shoulder press dumbbell", "dumbbell shoulder press", "seated overhead press dumbbell", "arnold press", "developpe epaules halteres", "developpe halteres assis"],
        "shoulderPressMachine": ["shoulder press machine", "machine shoulder press", "shoulder press", "presse epaules", "developpe epaules machine"],
        "lateralRaise": ["lateral raise", "lateral raise dumbbell", "dumbbell lateral raise", "side lateral raise", "elevations laterales", "elevation laterale", "elevations laterales halteres"],
        "cableLateral": ["lateral raise cable", "cable lateral raise", "elevations laterales poulie", "laterale poulie"],
        "lateralMachine": ["lateral raise machine", "machine lateral raise", "elevations laterales machine"],
        "facePull": ["face pull", "face pull cable", "facepull", "tirage visage"],
        "reversePecDeck": ["reverse fly machine", "rear delt fly machine", "reverse pec deck", "rear delt machine", "oiseau machine", "pec deck inverse"],
        "dbRearDelt": ["rear delt fly", "reverse fly dumbbell", "bent over reverse fly", "rear delt raise", "oiseau halteres", "oiseau"],
        "ezCurl": ["ez bar curl", "bicep curl barbell", "biceps curl barbell", "barbell curl", "curl barre", "curl barre ez", "curl ez"],
        "inclineCurl": ["incline dumbbell curl", "incline curl", "curl incline"],
        "hammerCurl": ["hammer curl", "hammer curl dumbbell", "curl marteau"],
        "preacherCurl": ["preacher curl", "preacher curl ez bar", "scott curl", "curl pupitre", "larry scott"],
        "cableCurl": ["cable curl", "bicep curl cable", "biceps curl cable", "curl poulie"],
        "bicepsMachine": ["bicep curl machine", "biceps curl machine", "machine bicep curl"],
        "dbCurl": ["bicep curl dumbbell", "biceps curl dumbbell", "dumbbell curl", "bicep curl", "biceps curl", "curl halteres", "curl biceps", "curl alterne"],
        "ropePushdown": ["triceps pushdown", "tricep pushdown", "triceps rope pushdown", "rope pushdown", "cable pushdown", "pushdown", "extension triceps poulie", "extension poulie haute", "triceps poulie", "extension corde"],
        "overheadCable": ["overhead triceps extension", "triceps extension cable", "overhead cable extension", "extension nuque", "extension triceps nuque"],
        "skullCrusher": ["skullcrusher", "skull crusher", "lying triceps extension", "barre front", "barre au front"],
        "closeGripBench": ["close grip bench press", "bench press close grip", "developpe couche serre", "developpe prise serree"],
        "tricepsMachine": ["triceps dip machine", "seated dip machine", "seated dip", "dips machine", "dips assis"],
        "barPushdown": ["triceps pushdown straight bar", "pushdown straight bar", "straight bar pushdown", "triceps pushdown bar", "extension triceps barre"],
        "tricepsExtensionMachine": ["triceps extension machine", "machine triceps extension", "extension triceps machine"],
        "squat": ["squat barbell", "back squat", "high bar squat", "low bar squat", "squat barre", "squat"],
        "hackSquat": ["hack squat", "hack squat machine"],
        "legPress": ["leg press", "leg press machine", "presse a cuisses", "presse cuisses", "presse 45"],
        "rdl": ["romanian deadlift", "rdl", "stiff leg deadlift", "souleve de terre roumain", "sdt roumain", "sdt jambes tendues"],
        "deadlift": ["deadlift", "deadlift barbell", "conventional deadlift", "sumo deadlift", "souleve de terre", "sdt"],
        "legExtension": ["leg extension", "leg extension machine", "extension jambes", "extension quadriceps"],
        "legCurl": ["leg curl", "lying leg curl", "seated leg curl", "hamstring curl", "curl jambes", "curl ischios", "leg curl allonge"],
        "hipThrust": ["hip thrust machine", "glute drive", "glute bridge machine", "pont fessier machine"],
        "calfRaise": ["calf raise", "standing calf raise", "seated calf raise", "mollets", "extension mollets"],
        "bulgarian": ["bulgarian split squat", "split squat", "fentes bulgares", "fentes"],
    ]

    private static let cableGear: Set<Equipment> = [.cableStation, .dualCable, .latPulldown, .seatedRow]
    private static let machineGear: Set<Equipment> = [.chestPressMachine, .inclinePressMachine, .declinePressMachine, .pecDeck, .shoulderPressMachine,
                                                      .lateralRaiseMachine, .rowMachine, .highRowMachine, .pulloverMachine, .assistedMachine,
                                                      .bicepsMachine, .tricepsMachine, .tricepsExtensionMachine, .abCrunchMachine, .rotaryTorso, .lowerBackMachine,
                                                      .legPress, .seatedLegPress, .hackSquat, .legExtension, .legCurl, .lyingLegCurl, .calfMachine, .seatedCalf,
                                                      .hipThrustMachine, .abductorMachine, .gluteMachine]

    /// Equipment words that tell variants apart ("Bench press (Dumbbell)" vs "(Barbell)").
    private static func hintMatches(_ hint: Int, _ d: ExerciseDef) -> Bool {
        switch hint {
        case 0: return d.equipment.contains(.dumbbells)
        case 1: return d.isBarbell || d.equipment.contains(.ezBar)
        case 2: return d.equipment.contains(.smithMachine)
        case 3: return d.equipment.contains { cableGear.contains($0) }
        default: return d.equipment.contains { machineGear.contains($0) }
        }
    }

    private static let hintWords: [[String]] = [
        ["dumbbell", "dumbbells", "db", "haltere", "halteres"],
        ["barbell", "barre"],
        ["smith", "multipower", "guidee"],
        ["cable", "poulie", "corde", "rope"],
        ["machine", "hammer", "technogym", "iso", "selection", "insignia", "signature", "panatta", "matrix", "cybex", "nautilus", "precor", "gym80", "converging", "diverging"],
    ]

    /// Small edit distance (OCR mistakes: "devloppe", "tirag").
    static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }

    private static func tokenMatches(_ word: String, in tokens: [String]) -> Bool {
        tokens.contains { t in
            t == word || (word.count >= 5 && t.count >= 4 && editDistance(t, word) <= (word.count >= 8 ? 2 : 1))
        }
    }

    /// Score of the best spelling of an exercise in the text (0 = absent).
    private static func score(_ def: ExerciseDef, text: String, tokens: [String]) -> Double {
        var best = 0.0
        for alias in def.aliases + (extraAliases[def.id] ?? []) + (formerNames[def.id] ?? []) + [def.official.folded, def.fr.folded, def.name.folded] {
            let words = alias.split(separator: " ").map(String.init)
            guard !words.isEmpty else { continue }
            if (" " + text + " ").contains(" " + alias + " ") {
                best = max(best, Double(alias.count) * 2)
                continue
            }
            // Fuzzy: every word of the alias present, allowing small typos.
            let foundWords = words.filter { tokenMatches($0, in: tokens) }
            if foundWords.count == words.count && alias.count >= 4 {
                best = max(best, Double(alias.count) * 1.4)
            } else if words.count >= 3 && foundWords.count >= words.count - 1 && alias.count >= 10 {
                best = max(best, Double(foundWords.reduce(0) { $0 + $1.count }) * 0.8)
            }
        }
        return best
    }

    /// Best library match for free text ("DC", "dev couché", "Bench Press (Dumbbell)", "Lat Pulldown", OCR typos…).
    static func match(_ text: String) -> ExerciseDef? {
        let folded = text.folded
        guard folded.count >= 2 else { return nil }
        let tokens = folded.split(separator: " ").map(String.init)
        var scored: [(def: ExerciseDef, score: Double)] = []
        for def in all {
            let s = score(def, text: folded, tokens: tokens)
            if s > 0 { scored.append((def, s)) }
        }
        guard !scored.isEmpty else { return nil }
        // Equipment words decide between variants of the same movement.
        for (i, words) in hintWords.enumerated() where words.contains(where: { tokens.contains($0) }) {
            scored = scored.map { (def: $0.def, score: $0.score + (hintMatches(i, $0.def) ? 8 : -3)) }
        }
        guard let top = scored.max(by: { $0.score < $1.score }), top.score >= 4 else { return nil }
        return top.def
    }
}

extension String {
    /// Lower-case, no accents, punctuation turned into spaces.
    var folded: String {
        let s = folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased()
        let mapped = s.map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }
}
