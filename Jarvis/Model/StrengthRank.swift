import Foundation

/// "Rang de force": how strong the user is for their body weight, muscle by muscle.
/// Unlike the XP level (`Gamification`), which rewards showing up, it only goes up when the loads go up.
enum StrengthRank {
    /// UserDefaults: use the women's scale.
    static let femaleKey = "titan.rank.female"

    // MARK: Ranks

    enum Tier: Int, CaseIterable, Comparable {
        case bronze, silver, gold, platinum, diamond, titan

        var name: String { ["Bronze", "Argent", "Or", "Platine", "Diamant", "Titan"][rawValue] }
        /// What it means in plain words.
        var meaning: String { ["Débutant", "Novice", "Intermédiaire", "Confirmé", "Avancé", "Élite"][rawValue] }
        var roman: String { ["I", "II", "III", "IV", "V", "VI"][rawValue] }
        var next: Tier? { Tier(rawValue: rawValue + 1) }
        static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }

        /// Tier of a score going from 0 (starting) to 5 (top rank).
        init(score: Double) { self = Tier(rawValue: max(0, min(5, Int(score)))) ?? .bronze }
    }

    // MARK: Muscle areas

    enum Area: String, CaseIterable, Identifiable {
        case chest, back, shoulders, biceps, triceps, legs
        var id: String { rawValue }

        var label: String {
            switch self {
            case .chest: "Pecs"
            case .back: "Dos"
            case .shoulders: "Épaules"
            case .biceps: "Biceps"
            case .triceps: "Triceps"
            case .legs: "Jambes"
            }
        }

        /// 1RM ÷ body weight (men) needed on the reference lift to reach Argent, Or, Platine, Diamant and Titan.
        /// These are rough training standards, not official ones.
        var thresholds: [Double] {
            switch self {
            case .chest: [0.75, 1.0, 1.25, 1.5, 1.8]           // bench press
            case .back: [0.75, 0.95, 1.15, 1.35, 1.6]          // lat pulldown
            case .shoulders: [0.5, 0.65, 0.8, 1.0, 1.2]        // barbell overhead press
            case .biceps: [0.35, 0.5, 0.6, 0.75, 0.9]          // barbell curl
            case .triceps: [0.65, 0.85, 1.05, 1.3, 1.5]        // close-grip bench press
            case .legs: [1.0, 1.25, 1.55, 1.9, 2.3]            // squat
            }
        }

        /// Women's scale, as a share of the men's one.
        var femaleFactor: Double { self == .legs ? 0.75 : 0.6 }

        /// Exercises that count: the 1RM expected on each ≈ factor × the 1RM on the reference lift.
        /// Factors are written for the usual way of noting the weight (per dumbbell, per arm, whole stack…).
        var lifts: [(id: String, factor: Double)] {
            switch self {
            case .chest: [("bench", 1), ("chestPress", 1.05), ("dbIncline", 0.33), ("dbBench", 0.38), ("inclineBench", 0.82),
                          ("smithBench", 1.05), ("smithIncline", 0.85), ("inclinePressMachine", 0.85), ("dips", 1.3), ("assistedDip", 1.3)]
            case .back: [("latPulldown", 1), ("pullUp", 1.2), ("assistedPullUp", 1.2), ("rowMachine", 0.95), ("seatedRow", 1),
                         ("closeGripPulldown", 1), ("highRow", 1), ("barbellRow", 0.9), ("tBarRow", 0.85), ("chestSupportedRow", 0.4), ("dbRow", 0.5)]
            case .shoulders: [("ohp", 1), ("shoulderPressMachine", 1.15), ("dbShoulderPress", 0.4), ("smithOHP", 1.1), ("arnoldPress", 0.35)]
            case .biceps: [("ezCurl", 1), ("barbellCurl", 1), ("bicepsMachine", 1), ("dbCurl", 0.45), ("hammerCurl", 0.5),
                           ("inclineCurl", 0.38), ("preacherCurl", 0.85), ("cableCurl", 0.9), ("bayesianCurl", 0.4), ("concentrationCurl", 0.4)]
            case .triceps: [("tricepsMachine", 1.3), ("closeGripBench", 1), ("barPushdown", 0.6), ("ropePushdown", 0.5),
                            ("overheadCable", 0.4), ("tricepsExtensionMachine", 0.6), ("skullCrusher", 0.4), ("dbOverhead", 0.35)]
            case .legs: [("squat", 1), ("legPress", 1.8), ("seatedLegPress", 1.4), ("hackSquat", 1.1), ("smithSquat", 1), ("rdl", 0.85), ("deadlift", 1.2)]
            }
        }

        /// The main exercises to do to get a rank in this area.
        var examples: String { lifts.prefix(3).compactMap { ExerciseLibrary.def($0.id)?.name }.joined(separator: ", ") }
    }

    /// Exercises where the body is part of the load: the weight written is what's added to it.
    private static let bodyweightAdded: Set<String> = ["pullUp", "dips"]
    private static let perHand: Set<LoadMode> = [.perDumbbell, .perArm, .perSide]
    /// The 1RM estimate gets too generous with long sets.
    private static let maxReps = 12

    // MARK: Results

    struct AreaResult: Identifiable {
        let area: Area
        /// 0 … 5, nil when nothing has been lifted in this area yet.
        let score: Double?
        let exerciseID: String?
        /// Best estimated 1RM of that exercise, body weight included for pull-ups and dips.
        let oneRM: Double?
        /// 1RM (same unit) needed for the next rank.
        let nextOneRM: Double?

        var id: String { area.rawValue }
        var tier: Tier? { score.map { Tier(score: $0) } }
        /// Progress towards the next rank.
        var progress: Double {
            guard let score else { return 0 }
            return score >= 5 ? 1 : score - score.rounded(.down)
        }
    }

    struct Result {
        let areas: [AreaResult]
        var measured: [AreaResult] { areas.filter { $0.score != nil } }
        /// Average of the measured areas.
        var score: Double? {
            let s = measured.compactMap(\.score)
            return s.isEmpty ? nil : s.reduce(0, +) / Double(s.count)
        }
        var tier: Tier? { score.map { Tier(score: $0) } }
        var progress: Double {
            guard let score else { return 0 }
            return score >= 5 ? 1 : score - score.rounded(.down)
        }
        /// With one or two muscles only, the overall rank means little.
        var isProvisional: Bool { measured.count < 3 }
    }

    static func compute(sessions: [WorkoutSession], records: [PersonalRecord], bodyWeight: Double, female: Bool) -> Result {
        guard bodyWeight > 0 else { return Result(areas: Area.allCases.map { AreaResult(area: $0, score: nil, exerciseID: nil, oneRM: nil, nextOneRM: nil) }) }
        return Result(areas: Area.allCases.map { area in
            let thresholds = area.thresholds.map { $0 * (female ? area.femaleFactor : 1) }
            var best: (score: Double, id: String, oneRM: Double, factor: Double)?
            for lift in area.lifts {
                guard let def = ExerciseLibrary.def(lift.id),
                      let oneRM = bestOneRM(def, bodyWeight: bodyWeight, sessions: sessions, records: records) else { continue }
                let s = score(ratio: oneRM / lift.factor / bodyWeight, thresholds: thresholds)
                if s > (best?.score ?? -1) { best = (s, lift.id, oneRM, lift.factor) }
            }
            guard let b = best else { return AreaResult(area: area, score: nil, exerciseID: nil, oneRM: nil, nextOneRM: nil) }
            let tier = Tier(score: b.score)
            let target = tier.next == nil ? nil : thresholds[tier.rawValue] * bodyWeight * b.factor
            return AreaResult(area: area, score: b.score, exerciseID: b.id, oneRM: b.oneRM, nextOneRM: target)
        })
    }

    /// Position on the scale: the whole part is the rank, the rest the way to the next one.
    static func score(ratio: Double, thresholds t: [Double]) -> Double {
        guard let first = t.first, first > 0, ratio > 0 else { return 0 }
        if ratio < first { return ratio / first }
        for i in 0..<(t.count - 1) where ratio < t[i + 1] {
            return Double(i + 1) + (ratio - t[i]) / (t[i + 1] - t[i])
        }
        return Double(t.count)
    }

    /// Best estimated 1RM of the last 6 months (else ever), in real load.
    private static func bestOneRM(_ def: ExerciseDef, bodyWeight: Double, sessions: [WorkoutSession], records: [PersonalRecord]) -> Double? {
        var sets: [(date: Date, weight: Double, reps: Int)] = records.filter { $0.exerciseID == def.id }.map { ($0.date, $0.weight, $0.reps) }
        for h in Brain.history(def.id, sessions: sessions) {
            sets += h.sets.map { (h.date, $0.weight, $0.reps) }
        }
        let points: [(date: Date, value: Double)] = sets.compactMap { s in
            guard s.reps > 0 else { return nil }
            let value = Strength.oneRM(weight: load(s.weight, def: def, bodyWeight: bodyWeight), reps: min(s.reps, maxReps))
            return value > 0 ? (s.date, value) : nil
        }
        let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: .now) ?? .distantPast
        let recent = points.filter { $0.date >= cutoff }
        return (recent.isEmpty ? points : recent).map(\.value).max()
    }

    /// Real load behind a written weight.
    static func load(_ written: Double, def: ExerciseDef, bodyWeight: Double) -> Double {
        if def.assisted { return max(0, bodyWeight - written) }
        if bodyweightAdded.contains(def.id) { return bodyWeight + written }
        return written * handFactor(def)
    }

    /// If the user changed how this machine is noted (per arm instead of total, or the reverse).
    private static func handFactor(_ def: ExerciseDef) -> Double {
        switch (perHand.contains(def.defaultLoadMode), perHand.contains(def.loadMode)) {
        case (true, false): 0.5
        case (false, true): 2
        default: 1
        }
    }

    /// " par haltère", " barre comprise"… (nothing when the weight is simply the total).
    private static func unit(_ def: ExerciseDef) -> String {
        switch def.loadMode {
        case .barbell: " barre comprise"
        case .perDumbbell: " par haltère"
        case .perArm: " par bras"
        case .perSide: " par côté"
        case .plates: " de disques"
        default: ""
        }
    }

    /// What to do on the exercise to reach a 1RM: "8 reps à 72,5 kg (par haltère)".
    static func goal(oneRM: Double, def: ExerciseDef, bodyWeight: Double) -> String {
        let eight = Strength.repMax(oneRM: oneRM, reps: 8)
        let step = max(def.increment, 0.5)
        func up(_ w: Double) -> Double { (w / step - 0.001).rounded(.up) * step }
        if def.assisted {
            let help = ((bodyWeight - eight) / step + 0.001).rounded(.down) * step
            return help > 0 ? "8 reps avec seulement \(Fmt.kg(help)) d'assistance" : "8 reps sans aucune assistance"
        }
        if bodyweightAdded.contains(def.id) {
            let reps = Int((30 * (oneRM / bodyWeight - 1) - 0.001).rounded(.up))
            if reps <= maxReps { return "\(max(1, reps)) reps au poids du corps" }
            return "8 reps avec \(Fmt.kg(max(step, up(eight - bodyWeight)))) de lest"
        }
        return "8 reps à \(Fmt.kg(up(eight / handFactor(def))))\(unit(def))"
    }

    /// The best 1RM as written on the sets ("62 kg par haltère"), or the added weight for pull-ups and dips.
    static func describe(oneRM: Double, def: ExerciseDef, bodyWeight: Double) -> String {
        if def.assisted {
            let help = bodyWeight - oneRM
            return help > 0 ? "\(Fmt.kg(help.rounded())) d'assistance" : "sans assistance"
        }
        if bodyweightAdded.contains(def.id) {
            let added = oneRM - bodyWeight
            return added >= 0.5 ? "+\(Fmt.kg(added.rounded())) de lest" : "au poids du corps"
        }
        return "\(Fmt.kg((oneRM / handFactor(def)).rounded()))\(unit(def))"
    }
}
