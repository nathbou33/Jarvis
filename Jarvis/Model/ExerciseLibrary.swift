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
        ex("hammerCurl", "Curl marteau", .biceps, [], [.dumbbells], inc: 1, cue: "Prise neutre, monte jusqu'à l'épaule.", aliases: ["curl marteau", "hammer curl", "hammer"]),
        ex("preacherCurl", "Curl pupitre", .biceps, [], [.preacherBench, .ezBar], inc: 1.25, cue: "Descends presque bras tendu, sans rebond.", aliases: ["curl pupitre", "preacher", "larry scott"]),
        ex("cableCurl", "Curl poulie", .biceps, [], [.cableStation], inc: 2.5, cue: "Tension constante, contracte fort en haut.", aliases: ["curl poulie", "cable curl"]),
        ex("bicepsMachine", "Curl machine", .biceps, [], [.bicepsMachine], inc: 2.5, cue: "Coudes alignés avec l'axe de la machine.", aliases: ["machine biceps"]),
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

    /// Best library match for free text ("DC", "dev couché", "Bench press"…).
    static func match(_ text: String) -> ExerciseDef? {
        let t = " " + text.folded + " "
        var best: (ExerciseDef, Int)?
        for e in all {
            for a in e.aliases + [e.name.folded] {
                let needle = " " + a + " "
                if t.contains(needle) || (a.count > 5 && t.contains(a)), a.count > (best?.1 ?? 0) { best = (e, a.count) }
            }
        }
        return best?.0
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
