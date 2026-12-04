import Foundation

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest, back, shoulders, rearDelts, biceps, triceps, quads, hamstrings, glutes, calves, abs
    var id: String { rawValue }
    var label: String {
        switch self {
        case .chest: "Pectoraux"
        case .back: "Dos"
        case .shoulders: "Épaules"
        case .rearDelts: "Arrière d'épaule"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .quads: "Quadriceps"
        case .hamstrings: "Ischios"
        case .glutes: "Fessiers"
        case .calves: "Mollets"
        case .abs: "Abdos"
        }
    }
    var isUpper: Bool { ![.quads, .hamstrings, .glutes, .calves].contains(self) }
}

/// Equipment a gym can have. Exercises list the equipment they need.
enum Equipment: String, Codable, CaseIterable, Identifiable {
    case barbell, dumbbells, flatBench, inclineBench, squatRack, smithMachine, ezBar
    case dualCable, cableStation, latPulldown, seatedRow, tBarRow
    case chestPressMachine, inclinePressMachine, pecDeck, shoulderPressMachine, lateralRaiseMachine
    case pullUpBar, dipStation, preacherBench, bicepsMachine, tricepsMachine
    case legPress, hackSquat, legExtension, legCurl, calfMachine, hipThrustMachine, abductorMachine
    case bodyweight

    var id: String { rawValue }

    var label: String {
        switch self {
        case .barbell: "Barres olympiques + disques"
        case .dumbbells: "Haltères"
        case .flatBench: "Banc plat"
        case .inclineBench: "Banc inclinable"
        case .squatRack: "Rack / cage à squat"
        case .smithMachine: "Smith machine (multipower)"
        case .ezBar: "Barre EZ"
        case .dualCable: "Poulies vis-à-vis"
        case .cableStation: "Poulie simple"
        case .latPulldown: "Tirage vertical (machine)"
        case .seatedRow: "Tirage horizontal (poulie basse)"
        case .tBarRow: "Rowing T-bar"
        case .chestPressMachine: "Presse pectoraux (machine)"
        case .inclinePressMachine: "Presse inclinée (machine)"
        case .pecDeck: "Pec deck / butterfly"
        case .shoulderPressMachine: "Presse épaules (machine)"
        case .lateralRaiseMachine: "Élévations latérales (machine)"
        case .pullUpBar: "Barre de traction"
        case .dipStation: "Station dips"
        case .preacherBench: "Pupitre à curl"
        case .bicepsMachine: "Machine biceps"
        case .tricepsMachine: "Machine triceps"
        case .legPress: "Presse à cuisses"
        case .hackSquat: "Hack squat"
        case .legExtension: "Leg extension"
        case .legCurl: "Leg curl"
        case .calfMachine: "Machine mollets"
        case .hipThrustMachine: "Hip thrust (machine)"
        case .abductorMachine: "Abducteurs / adducteurs"
        case .bodyweight: "Poids du corps"
        }
    }

    var symbol: String {
        switch self {
        case .barbell, .ezBar, .squatRack, .smithMachine: "figure.strengthtraining.traditional"
        case .dumbbells: "dumbbell.fill"
        case .flatBench, .inclineBench, .preacherBench: "bed.double.fill"
        case .dualCable, .cableStation, .latPulldown, .seatedRow: "cable.connector"
        case .pullUpBar, .dipStation, .bodyweight: "figure.cross.training"
        case .legPress, .hackSquat, .legExtension, .legCurl, .calfMachine, .hipThrustMachine, .abductorMachine: "figure.step.training"
        default: "gearshape.2.fill"
        }
    }
}

/// One exercise of the library.
struct ExerciseDef: Identifiable, Hashable {
    let id: String
    let name: String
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
}

enum ExerciseLibrary {
    private static func ex(_ id: String, _ name: String, _ muscle: MuscleGroup, _ secondary: [MuscleGroup] = [], _ equipment: [Equipment], bar: Bool = false, inc: Double = 2.5, compound: Bool = false, cue: String, aliases: [String] = []) -> ExerciseDef {
        ExerciseDef(id: id, name: name, muscle: muscle, secondary: secondary, equipment: equipment, isBarbell: bar, increment: inc, compound: compound, cue: cue, aliases: aliases)
    }

    static let all: [ExerciseDef] = [
        // Chest
        ex("bench", "Développé couché barre", .chest, [.triceps, .shoulders], [.barbell, .flatBench], bar: true, compound: true, cue: "Omoplates serrées, pieds ancrés, barre au bas des pecs.", aliases: ["developpe couche", "dev couche", "dc", "bench", "bench press", "couche barre"]),
        ex("inclineBench", "Développé incliné barre", .chest, [.shoulders, .triceps], [.barbell, .inclineBench], bar: true, compound: true, cue: "Banc à 30°, descends sous la clavicule.", aliases: ["developpe incline", "incline barre", "di", "incline bench", "dev incline"]),
        ex("dbBench", "Développé couché haltères", .chest, [.triceps], [.dumbbells, .flatBench], inc: 2, compound: true, cue: "Coudes à 45°, étire bien en bas.", aliases: ["couche halteres", "developpe couche halteres", "db bench"]),
        ex("dbIncline", "Développé incliné haltères", .chest, [.shoulders], [.dumbbells, .inclineBench], inc: 2, compound: true, cue: "Banc à 30°, haltères qui se rapprochent en haut sans se toucher.", aliases: ["incline halteres", "developpe incline halteres", "dih"]),
        ex("smithIncline", "Développé incliné Smith", .chest, [.shoulders], [.smithMachine, .inclineBench], compound: true, cue: "Trajectoire guidée : pousse fort, contrôle la descente.", aliases: ["incline smith", "smith incline"]),
        ex("chestPress", "Presse pectoraux machine", .chest, [.triceps], [.chestPressMachine], inc: 5, compound: true, cue: "Poignées à hauteur des pecs, ne verrouille pas les coudes.", aliases: ["chest press", "presse pec", "presse pectoraux"]),
        ex("inclinePressMachine", "Presse inclinée machine", .chest, [.shoulders], [.inclinePressMachine], inc: 5, compound: true, cue: "Dos collé au dossier, pousse vers le haut et l'avant.", aliases: ["incline press machine", "presse inclinee"]),
        ex("cableFly", "Écarté poulie vis-à-vis", .chest, [], [.dualCable], cue: "Bras légèrement fléchis, serre les pecs en fin de mouvement.", aliases: ["ecarte poulie", "cable fly", "vis a vis", "crossover"]),
        ex("pecDeck", "Pec deck (butterfly)", .chest, [], [.pecDeck], inc: 5, cue: "Garde la poitrine sortie, pause 1 s mains jointes.", aliases: ["pec deck", "butterfly", "peck deck"]),
        ex("dips", "Dips", .chest, [.triceps], [.dipStation], inc: 2.5, compound: true, cue: "Buste penché en avant pour les pecs, descends jusqu'à 90°. Charge = lest.", aliases: ["dips", "dip"]),
        // Back
        ex("pullUp", "Tractions", .back, [.biceps], [.pullUpBar], compound: true, cue: "Poitrine vers la barre, descends bras tendus. Charge = lest (0 = poids du corps).", aliases: ["tractions", "traction", "pull up", "pullup", "chin up"]),
        ex("latPulldown", "Tirage vertical", .back, [.biceps], [.latPulldown], inc: 5, compound: true, cue: "Tire les coudes vers les hanches, poitrine haute.", aliases: ["tirage vertical", "lat pulldown", "tirage poitrine", "pulldown"]),
        ex("closeGripPulldown", "Tirage vertical prise serrée", .back, [.biceps], [.latPulldown], inc: 5, compound: true, cue: "Prise neutre, coudes le long du corps.", aliases: ["tirage serre", "prise serree"]),
        ex("barbellRow", "Rowing barre", .back, [.biceps, .rearDelts], [.barbell], bar: true, compound: true, cue: "Buste à 45°, dos neutre, barre vers le nombril.", aliases: ["rowing barre", "row barre", "barbell row", "rowing"]),
        ex("dbRow", "Rowing haltère un bras", .back, [.biceps], [.dumbbells, .flatBench], inc: 2, compound: true, cue: "Tire le coude vers la hanche, pas vers le plafond.", aliases: ["rowing haltere", "row haltere", "dumbbell row"]),
        ex("seatedRow", "Tirage horizontal poulie", .back, [.biceps], [.seatedRow], inc: 5, compound: true, cue: "Dos droit, ramène les omoplates en fin de tirage.", aliases: ["tirage horizontal", "seated row", "rowing assis", "poulie basse"]),
        ex("tBarRow", "Rowing T-bar", .back, [.biceps], [.tBarRow], compound: true, cue: "Poitrine sur l'appui, tire avec les coudes.", aliases: ["t bar", "tbar", "rowing t"]),
        ex("straightArmPulldown", "Pull-over poulie", .back, [], [.cableStation], cue: "Bras tendus, descends la barre jusqu'aux cuisses.", aliases: ["pull over", "pullover"]),
        // Shoulders
        ex("ohp", "Développé militaire barre", .shoulders, [.triceps], [.barbell, .squatRack], bar: true, compound: true, cue: "Fessiers serrés, la tête passe sous la barre puis revient.", aliases: ["developpe militaire", "militaire", "ohp", "overhead press", "military press"]),
        ex("dbShoulderPress", "Développé épaules haltères assis", .shoulders, [.triceps], [.dumbbells, .inclineBench], inc: 2, compound: true, cue: "Dossier à 80°, haltères jusqu'aux oreilles.", aliases: ["developpe halteres assis", "shoulder press halteres", "developpe epaules"]),
        ex("shoulderPressMachine", "Presse épaules machine", .shoulders, [.triceps], [.shoulderPressMachine], inc: 5, compound: true, cue: "Poignées sous le menton au départ.", aliases: ["shoulder press", "presse epaules"]),
        ex("lateralRaise", "Élévations latérales haltères", .shoulders, [], [.dumbbells], inc: 1, cue: "Monte avec les coudes jusqu'à l'horizontale, descente lente.", aliases: ["elevations laterales", "elevation laterale", "lateral raise", "oiseau lateral"]),
        ex("cableLateral", "Élévations latérales poulie", .shoulders, [], [.cableStation], inc: 1.25, cue: "Poulie basse derrière toi, tension constante.", aliases: ["laterale poulie", "cable lateral"]),
        ex("lateralMachine", "Élévations latérales machine", .shoulders, [], [.lateralRaiseMachine], inc: 2.5, cue: "Coudes contre les coussins, monte à l'horizontale.", aliases: ["lateral machine"]),
        ex("facePull", "Face pull", .rearDelts, [.back], [.cableStation], cue: "Corde vers le front, coudes hauts, rotation externe en fin.", aliases: ["face pull", "facepull"]),
        ex("reversePecDeck", "Oiseau machine", .rearDelts, [], [.pecDeck], inc: 2.5, cue: "Bras tendus, écarte en arrière sans hausser les épaules.", aliases: ["oiseau machine", "reverse pec deck", "reverse fly"]),
        ex("dbRearDelt", "Oiseau haltères", .rearDelts, [], [.dumbbells, .inclineBench], inc: 1, cue: "Poitrine sur le banc incliné, écarte vers l'extérieur.", aliases: ["oiseau", "rear delt"]),
        // Biceps
        ex("ezCurl", "Curl barre EZ", .biceps, [], [.ezBar], inc: 1.25, cue: "Coudes fixes, pas d'élan.", aliases: ["curl ez", "curl barre", "barbell curl"]),
        ex("inclineCurl", "Curl incliné haltères", .biceps, [], [.dumbbells, .inclineBench], inc: 1, cue: "Banc à 45°, bras derrière le corps : gros étirement.", aliases: ["curl incline"]),
        ex("dbCurl", "Curl haltères", .biceps, [], [.dumbbells], inc: 1, cue: "Supination en montant, coudes fixes, descente lente.", aliases: ["curl halteres", "dumbbell curl"]),
        ex("hammerCurl", "Curl marteau", .biceps, [], [.dumbbells], inc: 1, cue: "Prise neutre, monte jusqu'à l'épaule.", aliases: ["curl marteau", "hammer curl", "hammer"]),
        ex("preacherCurl", "Curl pupitre", .biceps, [], [.preacherBench, .ezBar], inc: 1.25, cue: "Descends presque bras tendu, sans rebond.", aliases: ["curl pupitre", "preacher", "larry scott"]),
        ex("cableCurl", "Curl poulie", .biceps, [], [.cableStation], inc: 2.5, cue: "Tension constante, contracte fort en haut.", aliases: ["curl poulie", "cable curl"]),
        ex("bicepsMachine", "Curl biceps machine", .biceps, [], [.bicepsMachine], inc: 2.5, cue: "Coudes alignés avec l'axe de la machine.", aliases: ["machine biceps"]),
        // Triceps
        ex("ropePushdown", "Extension triceps poulie corde", .triceps, [], [.cableStation], inc: 2.5, cue: "Coudes collés, écarte la corde en bas.", aliases: ["extension corde", "pushdown", "triceps poulie", "corde"]),
        ex("overheadCable", "Extension triceps au-dessus de la tête", .triceps, [], [.cableStation], inc: 2.5, cue: "Dos à la poulie, étire le triceps derrière la tête.", aliases: ["extension nuque", "overhead extension", "extension au dessus"]),
        ex("skullCrusher", "Barre au front", .triceps, [], [.ezBar, .flatBench], inc: 1.25, cue: "Barre vers le front, coudes fixes et serrés.", aliases: ["barre au front", "skull crusher"]),
        ex("closeGripBench", "Développé couché prise serrée", .triceps, [.chest], [.barbell, .flatBench], bar: true, compound: true, cue: "Mains largeur d'épaules, coudes le long du corps.", aliases: ["prise serree", "close grip"]),
        ex("tricepsMachine", "Dips machine", .triceps, [.chest], [.tricepsMachine], inc: 5, cue: "Pousse jusqu'à l'extension complète.", aliases: ["machine triceps", "dips machine"]),
        // Legs
        ex("squat", "Squat barre", .quads, [.glutes], [.barbell, .squatRack], bar: true, compound: true, cue: "Genoux dans l'axe des pieds, descends sous le parallèle si possible.", aliases: ["squat", "back squat"]),
        ex("hackSquat", "Hack squat", .quads, [.glutes], [.hackSquat], inc: 5, compound: true, cue: "Pieds au milieu de la plateforme, descente contrôlée.", aliases: ["hack squat", "hack"]),
        ex("legPress", "Presse à cuisses", .quads, [.glutes], [.legPress], inc: 10, compound: true, cue: "Bas du dos collé, ne verrouille pas les genoux.", aliases: ["presse", "leg press", "presse a cuisses"]),
        ex("rdl", "Soulevé de terre roumain", .hamstrings, [.glutes, .back], [.barbell], bar: true, compound: true, cue: "Hanches en arrière, barre contre les cuisses, dos neutre.", aliases: ["souleve de terre roumain", "rdl", "sdt roumain", "romanian"]),
        ex("deadlift", "Soulevé de terre", .hamstrings, [.glutes, .back], [.barbell], bar: true, inc: 5, compound: true, cue: "Barre au-dessus du milieu du pied, pousse le sol.", aliases: ["souleve de terre", "sdt", "deadlift"]),
        ex("legExtension", "Leg extension", .quads, [], [.legExtension], inc: 5, cue: "Pause 1 s jambes tendues.", aliases: ["leg extension", "extension jambes"]),
        ex("legCurl", "Leg curl", .hamstrings, [], [.legCurl], inc: 5, cue: "Hanches collées au banc, descente lente.", aliases: ["leg curl", "curl jambes", "ischios machine"]),
        ex("hipThrust", "Hip thrust", .glutes, [.hamstrings], [.hipThrustMachine], inc: 5, compound: true, cue: "Menton rentré, serre les fessiers 1 s en haut.", aliases: ["hip thrust"]),
        ex("calfRaise", "Mollets debout", .calves, [], [.calfMachine], inc: 5, cue: "Amplitude complète, pause en bas.", aliases: ["mollets", "calf raise", "calf"]),
        ex("bulgarian", "Fentes bulgares haltères", .quads, [.glutes], [.dumbbells, .flatBench], inc: 2, compound: true, cue: "Pied arrière sur le banc, genou avant au-dessus du pied.", aliases: ["fentes bulgares", "bulgarian", "split squat"]),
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
        "seatedRow": ["seated cable row", "seated row", "cable row", "low row", "seated row machine", "iso lateral row", "rowing assis", "tirage horizontal", "poulie basse", "rowing machine"],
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
        "tricepsMachine": ["triceps dip machine", "seated dip machine", "triceps extension machine", "dips machine", "machine triceps"],
        "squat": ["squat barbell", "back squat", "high bar squat", "low bar squat", "squat barre", "squat"],
        "hackSquat": ["hack squat", "hack squat machine"],
        "legPress": ["leg press", "leg press machine", "presse a cuisses", "presse cuisses", "presse 45"],
        "rdl": ["romanian deadlift", "rdl", "stiff leg deadlift", "souleve de terre roumain", "sdt roumain", "sdt jambes tendues"],
        "deadlift": ["deadlift", "deadlift barbell", "conventional deadlift", "sumo deadlift", "souleve de terre", "sdt"],
        "legExtension": ["leg extension", "leg extension machine", "extension jambes", "extension quadriceps"],
        "legCurl": ["leg curl", "lying leg curl", "seated leg curl", "hamstring curl", "curl jambes", "curl ischios", "leg curl allonge"],
        "hipThrust": ["hip thrust", "hip thrust barbell", "glute bridge", "pont fessier"],
        "calfRaise": ["calf raise", "standing calf raise", "seated calf raise", "mollets", "extension mollets"],
        "bulgarian": ["bulgarian split squat", "split squat", "fentes bulgares", "fentes"],
    ]

    private static let cableGear: Set<Equipment> = [.cableStation, .dualCable, .latPulldown, .seatedRow]
    private static let machineGear: Set<Equipment> = [.chestPressMachine, .inclinePressMachine, .pecDeck, .shoulderPressMachine, .lateralRaiseMachine,
                                                      .bicepsMachine, .tricepsMachine, .legPress, .hackSquat, .legExtension, .legCurl, .calfMachine, .hipThrustMachine]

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
        ["machine", "hammer", "technogym", "iso"],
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
        for alias in def.aliases + (extraAliases[def.id] ?? []) + [def.name.folded] {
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
