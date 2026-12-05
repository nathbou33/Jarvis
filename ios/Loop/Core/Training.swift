import Foundation

/// Course visée par un plan d'entraînement.
public enum RaceDistance: String, Codable, CaseIterable, Identifiable, Sendable {
    case k5, k10, half, marathon

    public var id: String { rawValue }

    public var meters: Double {
        switch self {
        case .k5: 5000
        case .k10: 10_000
        case .half: 21_097.5
        case .marathon: 42_195
        }
    }

    public var label: String {
        switch self {
        case .k5: "5 km"
        case .k10: "10 km"
        case .half: "Semi-marathon"
        case .marathon: "Marathon"
        }
    }

    public var shortLabel: String {
        switch self {
        case .k5: "5 km"
        case .k10: "10 km"
        case .half: "Semi"
        case .marathon: "Marathon"
        }
    }

    /// « allure semi », « allure 10 km »…
    var paceName: String {
        switch self {
        case .k5: "allure 5 km"
        case .k10: "allure 10 km"
        case .half: "allure semi"
        case .marathon: "allure marathon"
        }
    }

    /// Pas des boutons − / + du chrono visé (s).
    public var timeStep: Double {
        switch self {
        case .k5: 30
        case .k10: 60
        case .half: 120
        case .marathon: 300
        }
    }

    /// Durée conseillée de préparation (semaines).
    public var defaultWeeks: Int {
        switch self {
        case .k5: 8
        case .k10: 10
        case .half: 12
        case .marathon: 16
        }
    }

    /// Préparation la plus courte acceptée (semaines).
    public var minWeeks: Int {
        switch self {
        case .k5: 3
        case .k10: 4
        case .half: 6
        case .marathon: 8
        }
    }

    /// Volume de départ (km par semaine) selon le niveau.
    func baseVolume(_ level: RunnerLevel) -> Double {
        let table: [RaceDistance: [Double]] = [.k5: [12, 20, 30], .k10: [15, 25, 38], .half: [20, 32, 45], .marathon: [28, 42, 55]]
        return table[self]![level.index]
    }

    /// Sortie longue la plus longue (km).
    func longCap(_ level: RunnerLevel) -> Double {
        switch self {
        case .k5: [7, 10, 12][level.index]
        case .k10: [10, 14, 16][level.index]
        case .half: [16, 19, 22][level.index]
        case .marathon: [26, 30, 33][level.index]
        }
    }

    var peakFactor: Double {
        switch self {
        case .k5, .k10: 1.4
        case .half: 1.5
        case .marathon: 1.6
        }
    }
}

public enum RunnerLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner, regular, advanced

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .beginner: "Débutant"
        case .regular: "Régulier"
        case .advanced: "Confirmé"
        }
    }

    var index: Int {
        switch self {
        case .beginner: 0
        case .regular: 1
        case .advanced: 2
        }
    }

    /// Temps sur 5 km supposé quand on n'a encore aucune sortie (s).
    var assumed5k: Double { [1980.0, 1620, 1320][index] }   // 33, 27 et 22 min
}

/// Allures d'entraînement (s/km), déduites du chrono visé.
public struct PaceZones: Codable, Equatable, Sendable {
    public var easy: Double
    public var long: Double
    public var tempo: Double
    public var interval: Double
    public var race: Double
    public var recovery: Double

    public init(raceMeters: Double, goalTime: Double) {
        race = goalTime / (raceMeters / 1000)
        let p5 = Coach.predict(time: goalTime, from: raceMeters, to: 5000) / 5
        interval = p5 * 0.97
        tempo = p5 * 1.07
        long = p5 * 1.25
        easy = p5 * 1.28
        recovery = p5 * 1.40
    }
}

/// Une étape d'une séance : échauffement, fraction rapide, récupération…
public struct WorkoutStep: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case warmup, work, recovery, steady, cooldown }

    public var id: Int
    public var kind: Kind
    /// « Échauffement », « Fractionné », « Seuil », « Récup »…
    public var name: String
    /// m
    public var distance: Double
    /// Allure visée (s/km).
    public var pace: Double
    /// Numéro de la répétition (1…reps) pour les fractions et leurs récupérations.
    public var rep: Int?
    public var reps: Int?

    public init(kind: Kind, name: String, distance: Double, pace: Double, rep: Int? = nil, reps: Int? = nil) {
        id = 0
        self.kind = kind
        self.name = name
        self.distance = distance
        self.pace = pace
        self.rep = rep
        self.reps = reps
    }

    /// Effort soutenu (affiché en couleur vive, conseils d'allure à la voix).
    public var isHard: Bool { kind == .work }
}

/// Où on en est dans une séance, d'après la distance parcourue.
public struct WorkoutPosition: Equatable, Sendable {
    public var index: Int
    public var step: WorkoutStep
    /// m faits dans l'étape
    public var done: Double
    /// m restants dans l'étape
    public var remaining: Double
    public var isFinished: Bool

    public var fraction: Double { step.distance > 0 ? min(1, done / step.distance) : 1 }
}

/// Une séance d'entraînement guidée.
public struct Workout: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case easy, intervals, tempo, racePace, long, race }

    public var kind: Kind
    public var title: String
    public var steps: [WorkoutStep]

    public init(kind: Kind, title: String, steps: [WorkoutStep]) {
        self.kind = kind
        self.title = title
        self.steps = steps.enumerated().map { i, s in
            var s = s
            s.id = i
            return s
        }
    }

    /// m
    public var distance: Double { steps.reduce(0) { $0 + $1.distance } }
    /// s
    public var duration: Double { steps.reduce(0) { $0 + $1.distance / 1000 * $1.pace } }
    public var averageSpeedKmh: Double { duration > 0 ? distance / duration * 3.6 : 10 }
    /// Plusieurs étapes à suivre (sinon, c'est une sortie à allure régulière).
    public var isStructured: Bool { steps.count > 1 }

    public var symbol: String {
        switch kind {
        case .easy: "figure.run"
        case .intervals: "bolt.fill"
        case .tempo: "speedometer"
        case .racePace: "stopwatch.fill"
        case .long: "road.lanes"
        case .race: "flag.checkered"
        }
    }

    /// « 2 km d'échauffement · 6 × 400 m à 4:35 (récup 200 m) · 1,5 km de retour au calme »
    public var summary: String {
        var parts: [String] = []
        var i = 0
        while i < steps.count {
            let s = steps[i]
            if s.kind == .work, let reps = s.reps, reps > 1 {
                let recovery = steps[(i + 1)...].first { $0.kind == .recovery && $0.rep != nil }
                var text = "\(reps) × \(Format.shortKm(s.distance)) à \(Format.pace(s.pace))"
                if let recovery { text += " (récup \(Format.shortKm(recovery.distance)))" }
                parts.append(text)
                i += 1
                while i < steps.count, steps[i].rep != nil { i += 1 }
                continue
            }
            switch s.kind {
            case .warmup: parts.append("\(Format.shortKm(s.distance)) d’échauffement")
            case .cooldown: parts.append("\(Format.shortKm(s.distance)) de retour au calme")
            case .recovery: parts.append("récup \(Format.shortKm(s.distance))")
            case .work, .steady: parts.append("\(Format.shortKm(s.distance)) à \(Format.pace(s.pace)) /km")
            }
            i += 1
        }
        return parts.joined(separator: " · ")
    }

    /// Étape en cours après `distance` mètres.
    public func position(at distance: Double) -> WorkoutPosition? {
        guard let last = steps.last else { return nil }
        var start = 0.0
        for (i, s) in steps.enumerated() {
            if distance < start + s.distance {
                let done = max(0, distance - start)
                return WorkoutPosition(index: i, step: s, done: done, remaining: s.distance - done, isFinished: false)
            }
            start += s.distance
        }
        return WorkoutPosition(index: steps.count - 1, step: last, done: last.distance, remaining: 0, isFinished: true)
    }

    /// Une sortie simple à allure régulière.
    public static func steady(_ title: String, kind: Kind = .easy, name: String = "Footing", distance: Double, pace: Double) -> Workout {
        Workout(kind: kind, title: title, steps: [WorkoutStep(kind: .steady, name: name, distance: distance, pace: pace)])
    }
}

/// Une séance du plan, à une date donnée.
public struct TrainingSession: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    /// Semaine du plan (à partir de 1).
    public var week: Int
    public var date: Date
    public var workout: Workout
    /// Activité qui a validé la séance.
    public var activityID: UUID?
    public var doneAt: Date?

    public init(id: UUID = UUID(), week: Int, date: Date, workout: Workout) {
        self.id = id
        self.week = week
        self.date = date
        self.workout = workout
    }

    public var isDone: Bool { doneAt != nil }
}

/// Plan d'entraînement jusqu'au jour de la course.
public struct TrainingPlan: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var race: RaceDistance
    /// Chrono visé (s).
    public var goalTime: Double
    public var raceDate: Date
    public var level: RunnerLevel
    public var perWeek: Int
    public var zones: PaceZones
    public var weeks: Int
    public var startDate: Date
    public var sessions: [TrainingSession]

    /// « Semi-marathon en 1:45:00 »
    public var title: String { "\(race.label) en \(Format.clock(goalTime))" }

    public var doneCount: Int { sessions.filter(\.isDone).count }

    public var progress: Double { sessions.isEmpty ? 0 : Double(doneCount) / Double(sessions.count) }

    /// Prochaine séance à faire, à partir d'aujourd'hui.
    public func next(from date: Date, calendar: Calendar = .current) -> TrainingSession? {
        let today = calendar.startOfDay(for: date)
        return sessions.first { !$0.isDone && $0.date >= today }
    }

    /// Semaine du plan qui contient `date` (1…weeks).
    public func week(at date: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: startDate, to: calendar.startOfDay(for: date)).day ?? 0
        return min(weeks, max(1, days / 7 + 1))
    }

    public func sessions(inWeek week: Int) -> [TrainingSession] { sessions.filter { $0.week == week } }

    /// km prévus dans la semaine.
    public func distance(ofWeek week: Int) -> Double {
        sessions(inWeek: week).reduce(0) { $0 + $1.workout.distance }
    }

    /// Jours restants avant la course.
    public func daysToRace(from date: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: raceDate)).day ?? 0
    }

    public mutating func markDone(_ id: UUID, activity: UUID?, at date: Date) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[i].doneAt = date
        sessions[i].activityID = activity
    }

    public mutating func markUndone(_ id: UUID) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[i].doneAt = nil
        sessions[i].activityID = nil
    }
}

/// Retour sur l'allure pendant une fraction.
public enum PaceCue: Equatable, Sendable { case tooSlow, tooFast, good }

/// Le coach : chronos conseillés, plans et séances.
public enum Coach {
    /// Formule de Riegel : temps prédit sur `d2` d'après un temps sur `d1`.
    public static func predict(time: Double, from d1: Double, to d2: Double) -> Double {
        time * pow(d2 / d1, 1.06)
    }

    /// Chrono conseillé : le record le plus proche de la distance, projeté puis amélioré de 3 % ;
    /// sans record, un temps typique du niveau. Arrondi au pas des boutons.
    public static func suggestedGoal(for race: RaceDistance, level: RunnerLevel, bests: [(meters: Double, seconds: Double)]) -> Double {
        let usable = bests.filter { $0.meters >= 1000 && $0.seconds > 0 }
        let raw: Double
        if let ref = usable.min(by: { abs(log($0.meters / race.meters)) < abs(log($1.meters / race.meters)) }) {
            raw = predict(time: ref.seconds, from: ref.meters, to: race.meters) * 0.97
        } else {
            raw = predict(time: level.assumed5k, from: 5000, to: race.meters)
        }
        return (raw / race.timeStep).rounded() * race.timeStep
    }

    /// Conseil d'allure : plus de 4 % trop lent ou 5 % trop rapide.
    public static func paceCue(current: Double, target: Double) -> PaceCue {
        guard current.isFinite, current > 0, target > 0 else { return .good }
        if current > target * 1.04 { return .tooSlow }
        if current < target * 0.95 { return .tooFast }
        return .good
    }

    /// « 4 minutes 35 » (allure au kilomètre, pour la voix).
    public static func spokenPace(_ secPerKm: Double) -> String {
        let s = Int(secPerKm.rounded())
        let m = s / 60, r = s % 60
        return r == 0 ? "\(m) minutes" : "\(m) minutes \(r)"
    }

    // MARK: Séances

    static func round(_ km: Double, to step: Double = 0.5) -> Double { max(step, (km / step).rounded() * step) }

    static func warmup(_ level: RunnerLevel) -> Double { [1500, 2000, 2500][level.index] }
    static func cooldown(_ level: RunnerLevel) -> Double { [1000, 1500, 2000][level.index] }

    public static func easy(km: Double, zones: PaceZones, title: String? = nil) -> Workout {
        let d = round(km) * 1000
        return .steady(title ?? "Footing \(Format.shortKm(d))", kind: .easy, name: "Footing", distance: d, pace: zones.easy)
    }

    /// Sortie longue, éventuellement terminée à l'allure de la course.
    public static func long(km: Double, zones: PaceZones, raceFinish: Double = 0, race: RaceDistance? = nil) -> Workout {
        let total = round(km) * 1000
        guard raceFinish > 0, let race else {
            return .steady("Sortie longue \(Format.shortKm(total))", kind: .long, name: "Sortie longue", distance: total, pace: zones.long)
        }
        let fast = min(raceFinish, total * 0.4)
        return Workout(kind: .long, title: "Sortie longue \(Format.shortKm(total)) dont \(Format.shortKm(fast)) \(race.paceName)", steps: [
            WorkoutStep(kind: .steady, name: "Sortie longue", distance: total - fast, pace: zones.long),
            WorkoutStep(kind: .work, name: "Allure course", distance: fast, pace: zones.race),
        ])
    }

    /// Fractionné : `reps` × `distance` m à l'allure 5 km, récupération en trottinant.
    public static func intervals(reps: Int, distance: Double, recovery: Double, zones: PaceZones, level: RunnerLevel,
                                 pace: Double? = nil, name: String = "Fractionné", title: String? = nil, kind: Workout.Kind = .intervals) -> Workout {
        var steps = [WorkoutStep(kind: .warmup, name: "Échauffement", distance: warmup(level), pace: zones.easy)]
        for r in 1...max(1, reps) {
            steps.append(WorkoutStep(kind: .work, name: name, distance: distance, pace: pace ?? zones.interval, rep: r, reps: reps))
            if r < reps, recovery > 0 {
                steps.append(WorkoutStep(kind: .recovery, name: "Récup", distance: recovery, pace: zones.recovery, rep: r, reps: reps))
            }
        }
        steps.append(WorkoutStep(kind: .cooldown, name: "Retour au calme", distance: cooldown(level), pace: zones.easy))
        let t = title ?? (reps > 1 ? "\(name) \(reps) × \(Format.shortKm(distance))" : "\(name) \(Format.shortKm(distance))")
        return Workout(kind: kind, title: t, steps: steps)
    }

    /// Seuil : allure « confortablement difficile », en un ou deux blocs.
    public static func tempo(km: Double, zones: PaceZones, level: RunnerLevel) -> Workout {
        let total = round(km) * 1000
        if total >= 5000 {
            let block = round(km / 2) * 1000
            return intervals(reps: 2, distance: block, recovery: 600, zones: zones, level: level, pace: zones.tempo,
                             name: "Seuil", title: "Seuil 2 × \(Format.shortKm(block))", kind: .tempo)
        }
        return intervals(reps: 1, distance: total, recovery: 0, zones: zones, level: level, pace: zones.tempo,
                         name: "Seuil", title: "Seuil \(Format.shortKm(total))", kind: .tempo)
    }

    /// Blocs à l'allure de la course visée.
    public static func racePace(blocks: Int, km: Double, zones: PaceZones, level: RunnerLevel, race: RaceDistance) -> Workout {
        let d = round(km) * 1000
        let name = race.paceName.prefix(1).uppercased() + race.paceName.dropFirst()
        return intervals(reps: blocks, distance: d, recovery: blocks > 1 ? 800 : 0, zones: zones, level: level, pace: zones.race,
                         name: "Allure course", title: blocks > 1 ? "\(name) \(blocks) × \(Format.shortKm(d))" : "\(name) \(Format.shortKm(d))",
                         kind: .racePace)
    }

    public static func raceWorkout(_ race: RaceDistance, zones: PaceZones) -> Workout {
        .steady("Jour J : \(race.label)", kind: .race, name: "Course", distance: race.meters, pace: zones.race)
    }

    /// Fractionnés du plus facile au plus dur : (distance, répétitions pour un coureur régulier).
    static let intervalLadder: [(Double, Int)] = [(400, 6), (600, 5), (800, 5), (1000, 4), (400, 8), (1200, 4), (800, 6), (1000, 5), (1600, 3)]

    static func intervalSession(_ n: Int, zones: PaceZones, level: RunnerLevel) -> Workout {
        let (d, base) = intervalLadder[min(n, intervalLadder.count - 1)]
        let reps = max(3, base + [-2, 0, 1][level.index])
        return intervals(reps: reps, distance: d, recovery: d >= 1000 ? 400 : d / 2, zones: zones, level: level)
    }

    /// Séances au choix, sans plan.
    public static func library(zones: PaceZones, level: RunnerLevel = .regular) -> [Workout] {
        [
            intervals(reps: 8, distance: 400, recovery: 200, zones: zones, level: level, title: "Fractionné court 8 × 400 m"),
            intervals(reps: 5, distance: 1000, recovery: 400, zones: zones, level: level, title: "Fractionné long 5 × 1 km"),
            tempo(km: 6, zones: zones, level: level),
            racePace(blocks: 3, km: 2, zones: zones, level: level, race: .k10),
            easy(km: 6, zones: zones),
            long(km: 12, zones: zones),
        ]
    }

    // MARK: Plan

    /// Calendrier où la semaine commence le lundi.
    static func mondayCalendar(_ base: Calendar) -> Calendar {
        var c = base
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        return c
    }

    /// Jours de séance (0 = lundi) et nature de chaque séance, selon le nombre par semaine.
    static func layout(_ perWeek: Int) -> [(day: Int, slot: Slot)] {
        switch perWeek {
        case ...2: [(2, .quality), (6, .long)]
        case 3: [(1, .easy), (3, .quality), (6, .long)]
        case 4: [(1, .easy), (2, .quality), (4, .easy), (6, .long)]
        default: [(0, .easy), (1, .quality), (3, .easy), (4, .quality2), (6, .long)]
        }
    }

    enum Slot { case easy, quality, quality2, long }

    /// Construit le plan, de la semaine en cours jusqu'à la course.
    public static func makePlan(race: RaceDistance, goalTime: Double, raceDate: Date, level: RunnerLevel, perWeek: Int,
                                today: Date = Date(), calendar: Calendar = .current) -> TrainingPlan {
        let cal = mondayCalendar(calendar)
        let raceDay = cal.startOfDay(for: raceDate)
        let todayStart = cal.startOfDay(for: today)
        let weekStart = { (d: Date) in cal.dateInterval(of: .weekOfYear, for: d)?.start ?? cal.startOfDay(for: d) }
        let raceWeek = weekStart(raceDay)
        var first = weekStart(todayStart)
        if first > raceWeek { first = raceWeek }
        var weeks = (cal.dateComponents([.day], from: first, to: raceWeek).day ?? 0) / 7 + 1
        if weeks > 24 {
            first = cal.date(byAdding: .day, value: -23 * 7, to: raceWeek) ?? first
            weeks = 24
        }
        let zones = PaceZones(raceMeters: race.meters, goalTime: goalTime)
        let perWeek = min(5, max(2, perWeek))
        let base = race.baseVolume(level)
        let peak = race.peakFactor
        let taper = weeks >= 8 ? 2 : (weeks >= 3 ? 1 : 0)
        let build = max(1, weeks - taper)
        let longShare: Double = [2: 0.5, 3: 0.42, 4: 0.35, 5: 0.3][perWeek] ?? 0.35

        var sessions: [TrainingSession] = []
        var intervalCount = 0

        func add(_ week: Int, _ date: Date, _ w: Workout) {
            guard date >= todayStart, date <= raceDay else { return }
            sessions.append(TrainingSession(week: week, date: date, workout: w))
        }

        for w in 0..<weeks {
            let week = w + 1
            let monday = cal.date(byAdding: .day, value: w * 7, to: first) ?? first
            let stage = build > 1 ? min(1, Double(w) / Double(build - 1)) : 1
            var factor: Double
            if w < build {
                factor = 1 + (peak - 1) * stage
                if w % 4 == 3 && w != build - 1 { factor *= 0.8 }
            } else {
                factor = w == weeks - 1 ? peak * 0.5 : peak * 0.72
            }
            let volume = base * factor

            if w == weeks - 1 {
                // semaine de la course : on garde du rythme sans se fatiguer
                let short = max(3, min(6, volume * 0.25))
                if perWeek >= 4, let d = cal.date(byAdding: .day, value: -6, to: raceDay), d >= monday {
                    add(week, d, easy(km: short, zones: zones))
                }
                if let d = cal.date(byAdding: .day, value: -4, to: raceDay) {
                    add(week, d, racePace(blocks: 3, km: race == .k5 ? 0.5 : 1, zones: zones, level: level, race: race))
                }
                if perWeek >= 3, let d = cal.date(byAdding: .day, value: -2, to: raceDay) {
                    add(week, d, easy(km: max(3, short * 0.8), zones: zones, title: "Footing léger \(Format.shortKm(round(max(3, short * 0.8)) * 1000))"))
                }
                add(week, raceDay, raceWorkout(race, zones: zones))
                continue
            }

            // séances de qualité de la semaine
            func quality(_ second: Bool) -> Workout {
                let tempoKm = [2.0, 3, 4][level.index] + stage * [3.0, 4, 6][level.index]
                let speedFirst = race == .k5 || race == .k10
                let useIntervals = second ? false : (speedFirst ? (race == .k5 || w % 2 == 0) : w % 2 == 1)
                if useIntervals {
                    defer { intervalCount += 1 }
                    return intervalSession(intervalCount, zones: zones, level: level)
                }
                if second && (race == .half || race == .marathon) {
                    if race == .marathon {
                        return racePace(blocks: 1, km: 6 + stage * 8, zones: zones, level: level, race: race)
                    }
                    return racePace(blocks: stage < 0.5 ? 2 : 3, km: stage < 0.75 ? 3 : 4, zones: zones, level: level, race: race)
                }
                if second && race == .k10 {
                    return racePace(blocks: 3, km: stage < 0.5 ? 1.5 : 2, zones: zones, level: level, race: race)
                }
                return tempo(km: tempoKm, zones: zones, level: level)
            }

            let slots = layout(perWeek)
            var planned: [(day: Int, workout: Workout?)] = []
            var used = 0.0
            for s in slots {
                switch s.slot {
                case .quality: let q = quality(false); used += q.distance / 1000; planned.append((s.day, q))
                case .quality2: let q = quality(true); used += q.distance / 1000; planned.append((s.day, q))
                default: planned.append((s.day, nil))
                }
            }
            let longKm = min(race.longCap(level), max(5, volume * longShare))
            let finish = (race == .half || race == .marathon) && w >= build / 2 && w % 2 == 0 && w < build ? (race == .half ? 3000 : 5000) : 0
            let longRun = long(km: longKm, zones: zones, raceFinish: Double(finish), race: race)
            used += longRun.distance / 1000
            let easyCount = slots.filter { $0.slot == .easy }.count
            let easyKm = easyCount > 0 ? min(longKm * 0.8, max(3, (volume - used) / Double(easyCount))) : 0

            for p in planned.indices {
                let slot = slots[p].slot
                let workout: Workout
                switch slot {
                case .long: workout = longRun
                case .easy: workout = easy(km: easyKm, zones: zones)
                default: workout = planned[p].workout!
                }
                guard let date = cal.date(byAdding: .day, value: planned[p].day, to: monday) else { continue }
                add(week, date, workout)
            }
        }

        return TrainingPlan(race: race, goalTime: goalTime, raceDate: raceDay, level: level, perWeek: perWeek, zones: zones,
                            weeks: weeks, startDate: first, sessions: sessions.sorted { $0.date < $1.date })
    }
}

extension Format {
    /// « 400 m », « 2 km », « 1,5 km » (sans zéros inutiles).
    public static func shortKm(_ m: Double) -> String {
        guard m.isFinite else { return "–" }
        if m < 1000 { return "\(Int(m.rounded())) m" }
        let km = (m / 100).rounded() / 10
        return (km.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(km)) : decimal(km, 1)) + " km"
    }
}
