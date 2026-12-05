import Foundation

/// How cardio fits in the week.
enum CardioMode: String, CaseIterable, Identifiable {
    /// A cardio block in every workout (start or end).
    case inSession
    /// Cardio on its own day.
    case separate
    case off
    var id: String { rawValue }
    var label: String {
        switch self {
        case .inSession: "Dans chaque séance"
        case .separate: "Séance à part"
        case .off: "Désactivé"
        }
    }
}

enum CardioPlacement: String, CaseIterable, Identifiable, Codable {
    case start, end
    var id: String { rawValue }
    var label: String { self == .start ? "En échauffement (début)" : "En finisher (fin)" }
}

/// Cardio programmes.
enum CardioKind: String, CaseIterable, Identifiable, Codable {
    case warmup, liss, intervals, hiit, tabata, pyramid, incline
    var id: String { rawValue }

    var label: String {
        switch self {
        case .warmup: "Échauffement progressif"
        case .liss: "Endurance (zone 2)"
        case .intervals: "Fractionné 1 min / 1 min"
        case .hiit: "HIIT 30 s / 30 s"
        case .tabata: "Tabata 20 s / 10 s"
        case .pyramid: "Pyramide"
        case .incline: "Marche inclinée"
        }
    }

    var detail: String {
        switch self {
        case .warmup: "Monte doucement en intensité : idéal avant la muscu."
        case .liss: "Allure régulière où tu peux encore parler. Brûle des graisses sans gêner la récupération."
        case .intervals: "1 min rapide, 1 min facile. Bon compromis cardio / temps."
        case .hiit: "30 s à fond, 30 s très facile. Court et intense."
        case .tabata: "8 × (20 s à fond + 10 s de repos), par blocs de 4 min."
        case .pyramid: "Efforts de 30 s, 1 min, 1 min 30, 2 min puis on redescend."
        case .incline: "Tapis en pente, marche rapide sans tenir les poignées."
        }
    }

    var symbol: String {
        switch self {
        case .warmup: "thermometer.sun.fill"
        case .liss: "heart.fill"
        case .intervals, .pyramid: "waveform.path.ecg"
        case .hiit, .tabata: "bolt.heart.fill"
        case .incline: "figure.hiking"
        }
    }

    /// Effort for the calories estimate (MET).
    var met: Double {
        switch self {
        case .warmup: 5
        case .liss, .incline: 6.5
        case .intervals, .pyramid: 8
        case .hiit, .tabata: 9.5
        }
    }

    static let inSessionKinds: [CardioKind] = [.warmup, .liss, .intervals, .hiit, .incline]
}

/// One part of a cardio block.
struct CardioPhase: Codable, Hashable {
    var label: String
    var seconds: Int
    /// What to set on the machine.
    var target: String
    var hard: Bool
}

/// A cardio block of a workout.
struct CardioBlock: Codable, Identifiable, Hashable {
    var id = UUID()
    var machine: Equipment
    var kind: CardioKind
    var minutes: Int
    var placement: CardioPlacement
    var phases: [CardioPhase]
    var startedAt: Date?
    /// Time already done before the last pause.
    var banked: TimeInterval = 0
    var done = false
    var distance: Double?
    var kcal: Double?

    var total: TimeInterval { TimeInterval(phases.reduce(0) { $0 + $1.seconds }) }
    var isRunning: Bool { startedAt != nil && !done }

    func elapsed(at date: Date = .now) -> TimeInterval {
        min(total, banked + (startedAt.map { date.timeIntervalSince($0) } ?? 0))
    }

    /// Current phase and seconds left in it.
    func phase(at date: Date = .now) -> (index: Int, phase: CardioPhase, left: TimeInterval)? {
        var t = elapsed(at: date)
        for (i, p) in phases.enumerated() {
            if t < Double(p.seconds) { return (i, p, Double(p.seconds) - t) }
            t -= Double(p.seconds)
        }
        return nil
    }

    var title: String { "\(CardioLibrary.name(machine)) · \(kind.label)" }
}

enum CardioLibrary {
    static let machines: [Equipment] = [.treadmill, .elliptical, .uprightBike, .recumbentBike, .indoorCycle, .rower, .stairClimber, .skiErg, .airBike]

    static func name(_ e: Equipment) -> String {
        switch e {
        case .treadmill: "Tapis de course"
        case .elliptical: "Elliptique"
        case .uprightBike: "Vélo"
        case .recumbentBike: "Vélo semi-allongé"
        case .indoorCycle: "Vélo de biking"
        case .rower: "Rameur"
        case .stairClimber: "Escalier (Stair Climber)"
        case .skiErg: "Ski Erg"
        case .airBike: "Air Bike"
        default: e.label
        }
    }

    /// What to set on the machine for an easy, a moderate and a hard effort.
    static func settings(_ e: Equipment) -> (easy: String, medium: String, hard: String) {
        switch e {
        case .treadmill: ("6 km/h · pente 1 %", "9-10 km/h · pente 1 %", "13-16 km/h, ou pente 10 % à 7 km/h")
        case .elliptical: ("niveau 4-6 · 60 tr/min", "niveau 8-10 · 70 tr/min", "niveau 12+ · à fond")
        case .uprightBike, .recumbentBike: ("niveau 4-6 · 80 tr/min", "niveau 8-10 · 85 tr/min", "niveau 14+ · à fond")
        case .indoorCycle: ("résistance légère · 90 tr/min", "résistance moyenne · 80 tr/min", "résistance forte · en danseuse")
        case .rower: ("2:30 /500 m · 20 coups/min", "2:10 /500 m · 24 coups/min", "à fond · 30 coups/min")
        case .stairClimber: ("niveau 3-4", "niveau 6-7", "niveau 9+")
        case .skiErg: ("2:40 /500 m", "2:20 /500 m", "à fond")
        case .airBike: ("tranquille · 50 tr/min", "soutenu · 60 tr/min", "à fond, bras et jambes")
        default: ("facile", "moyen", "à fond")
        }
    }

    /// Kinds that make sense on a machine.
    static func kinds(for e: Equipment) -> [CardioKind] {
        e == .treadmill ? CardioKind.allCases : CardioKind.allCases.filter { $0 != .incline }
    }

    static func phases(_ kind: CardioKind, minutes: Int, machine: Equipment) -> [CardioPhase] {
        let s = settings(machine)
        let total = max(3, minutes) * 60
        func easy(_ sec: Int, _ label: String = "Facile") -> CardioPhase { CardioPhase(label: label, seconds: sec, target: s.easy, hard: false) }
        func medium(_ sec: Int, _ label: String = "Allure") -> CardioPhase { CardioPhase(label: label, seconds: sec, target: s.medium, hard: false) }
        func hard(_ sec: Int, _ label: String = "À fond") -> CardioPhase { CardioPhase(label: label, seconds: sec, target: s.hard, hard: true) }

        switch kind {
        case .warmup:
            let third = total / 3
            return [easy(third, "Mise en route"), medium(third, "Montée"), CardioPhase(label: "Soutenu", seconds: total - 2 * third, target: s.medium, hard: false)]
        case .liss:
            let warm = min(180, total / 5)
            return [easy(warm, "Mise en route"), medium(total - warm - min(120, total / 6), "Zone 2 : tu peux parler"), easy(min(120, total / 6), "Retour au calme")]
        case .incline:
            let warm = min(180, total / 5)
            return [easy(warm, "Mise en route"),
                    CardioPhase(label: "Marche inclinée", seconds: total - warm, target: "5,5-6,5 km/h · pente 10-12 %", hard: false)]
        case .intervals, .hiit:
            let (on, off) = kind == .hiit ? (30, 30) : (60, 60)
            let warm = min(180, max(60, total / 6))
            let cool = min(120, total / 8)
            let rounds = max(1, (total - warm - cool) / (on + off))
            var out = [easy(warm, "Échauffement")]
            for i in 1...rounds {
                out.append(hard(on, "Sprint \(i)/\(rounds)"))
                out.append(easy(off, "Récup"))
            }
            out.append(easy(max(30, total - warm - rounds * (on + off)), "Retour au calme"))
            return out
        case .tabata:
            let warm = min(180, max(60, total / 5))
            let blocks = max(1, (total - warm) / 300)
            var out = [easy(warm, "Échauffement")]
            for b in 1...blocks {
                for i in 1...8 {
                    out.append(hard(20, "Bloc \(b) · \(i)/8"))
                    out.append(CardioPhase(label: "Repos", seconds: 10, target: "arrête-toi ou pédale très doucement", hard: false))
                }
                out.append(easy(60, "Récup"))
            }
            return out
        case .pyramid:
            let warm = min(180, max(60, total / 6))
            var out = [easy(warm, "Échauffement")]
            var left = total - warm - 60
            for on in [30, 60, 90, 120, 90, 60, 30] where left >= on * 2 {
                let label = on < 60 ? "\(on) s" : (on % 60 == 0 ? "\(on / 60) min" : "1 min 30")
                out.append(hard(on, "Effort " + label))
                out.append(easy(on, "Récup"))
                left -= on * 2
            }
            out.append(easy(60 + max(0, left), "Retour au calme"))
            return out
        }
    }

    static func block(machine: Equipment, kind: CardioKind, minutes: Int, placement: CardioPlacement) -> CardioBlock {
        CardioBlock(machine: machine, kind: kind, minutes: minutes, placement: placement, phases: phases(kind, minutes: minutes, machine: machine))
    }

    /// Calories: MET × kg × hours.
    static func kcal(_ kind: CardioKind, seconds: TimeInterval, bodyWeight: Double?) -> Double {
        kind.met * (bodyWeight ?? 75) * seconds / 3600
    }

    /// The user's cardio settings (Settings › Cardio), with a machine the gym has.
    static func preferredBlock(equipment: Set<Equipment>) -> CardioBlock? {
        let d = UserDefaults.standard
        let mode = CardioMode(rawValue: d.string(forKey: Prefs.cardioModeKey) ?? "") ?? .off
        guard mode == .inSession else { return nil }
        let minutes = d.object(forKey: Prefs.cardioMinutesKey) as? Int ?? 10
        let placement = CardioPlacement(rawValue: d.string(forKey: Prefs.cardioPlacementKey) ?? "") ?? .end
        let kind = CardioKind(rawValue: d.string(forKey: Prefs.cardioProtocolKey) ?? "") ?? (placement == .start ? .warmup : .liss)
        let wanted = Equipment(rawValue: d.string(forKey: Prefs.cardioMachineKey) ?? "") ?? .treadmill
        let machine = equipment.contains(wanted) ? wanted : (machines.first { equipment.contains($0) } ?? wanted)
        return block(machine: machine, kind: kinds(for: machine).contains(kind) ? kind : .liss, minutes: minutes, placement: placement)
    }
}

/// A cardio block as saved with the workout.
struct LoggedCardio: Codable, Hashable {
    var machine: String
    var kind: String
    var seconds: Double
    var distance: Double?
    var kcal: Double?

    var machineName: String { Equipment(rawValue: machine).map(CardioLibrary.name) ?? machine }
    var kindLabel: String { CardioKind(rawValue: kind)?.label ?? kind }
}
