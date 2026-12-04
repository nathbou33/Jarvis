import Foundation

/// Une instruction de guidage, comme dans un GPS : « Dans 120 m, tourne à droite sur rue X ».
public struct Maneuver: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case turn, roundabout, uturn, arrive }

    public var id: Int
    /// Position sur le parcours (m depuis le départ).
    public var along: Double
    public var coordinate: Coordinate
    public var kind: Kind
    /// Angle signé du virage (°) : positif à droite, négatif à gauche.
    public var angle: Double
    /// Rue dans laquelle on s'engage.
    public var street: String?
    /// Sortie d'un rond-point.
    public var exit: Int?

    public var isRight: Bool { angle > 0 }

    /// « Tourne à droite », « Prends légèrement à gauche », « Fais demi-tour »…
    public var action: String {
        switch kind {
        case .arrive: return "Tu es arrivé"
        case .uturn: return "Fais demi-tour"
        case .roundabout:
            if let exit { return "Au rond-point, prends la \(exit == 1 ? "1re" : "\(exit)e") sortie" }
            return "Au rond-point, continue tout droit"
        case .turn:
            let side = angle > 0 ? "à droite" : "à gauche"
            let a = abs(angle)
            if a < 55 { return "Prends légèrement \(side)" }
            if a < 135 { return "Tourne \(side)" }
            return "Tourne franchement \(side)"
        }
    }

    /// Instruction complète, avec la rue si on la connaît.
    public var instruction: String {
        guard let street, !street.isEmpty, kind != .arrive, kind != .uturn else { return action }
        return "\(action) sur \(street)"
    }

    /// Symbole SF Symbols de la flèche.
    public var symbol: String {
        switch kind {
        case .arrive: return "flag.checkered"
        case .uturn: return "arrow.uturn.down"
        case .roundabout: return "arrow.triangle.turn.up.right.circle.fill"
        case .turn:
            let a = abs(angle)
            if a < 55 { return angle > 0 ? "arrow.up.right" : "arrow.up.left" }
            return angle > 0 ? "arrow.turn.up.right" : "arrow.turn.up.left"
        }
    }
}

public enum Navigation {
    /// Distance annoncée « Dans 120 m » : arrondie comme un GPS.
    public static func spokenDistance(_ meters: Double) -> String {
        if meters >= 1000 { return Format.distance(meters, digits: 1).replacingOccurrences(of: ",", with: " virgule ").replacingOccurrences(of: "km", with: "kilomètres") }
        let rounded = meters >= 200 ? (meters / 50).rounded() * 50 : (meters / 10).rounded() * 10
        return "\(Int(max(10, rounded))) mètres"
    }

    /// « 120 m », « 1,2 km ».
    public static func shortDistance(_ meters: Double) -> String {
        if meters >= 1000 { return Format.distance(meters, digits: 1) }
        let rounded = meters >= 200 ? (meters / 50).rounded() * 50 : (meters / 10).rounded() * 10
        return "\(Int(max(0, rounded))) m"
    }

    /// Virages vus sur la géométrie du tracé : changement de cap mesuré 25 m avant et après
    /// chaque point, puis on ne garde que le plus marqué dans un rayon de 30 m.
    public static func geometricTurns(_ coords: [Coordinate], cumulative cum: [Double]) -> [(along: Double, angle: Double)] {
        guard coords.count > 2, let total = cum.last else { return [] }
        var candidates: [(along: Double, angle: Double)] = []
        for i in 1..<(coords.count - 1) {
            let a = cum[i]
            guard a > 12, a < total - 12 else { continue }
            let before = Geo.point(at: max(0, a - 25), on: coords, cumulative: cum)
            let after = Geo.point(at: min(total, a + 25), on: coords, cumulative: cum)
            let here = coords[i]
            guard Geo.distance(before, here) > 5, Geo.distance(here, after) > 5 else { continue }
            var d = Geo.bearing(here, after) - Geo.bearing(before, here)
            d = (d + 540).truncatingRemainder(dividingBy: 360) - 180
            if abs(d) >= 40 { candidates.append((a, d)) }
        }
        var turns: [(along: Double, angle: Double)] = []
        for c in candidates {
            if let last = turns.last, c.along - last.along < 30 {
                if abs(c.angle) > abs(last.angle) { turns[turns.count - 1] = c }
            } else {
                turns.append(c)
            }
        }
        return turns
    }

    /// Instructions de guidage pour un tracé : la géométrie dit où et de quel côté tourner,
    /// les étapes du serveur donnent les noms de rues et les ronds-points.
    public static func maneuvers(for coords: [Coordinate], steps: [RouteStep], type: RouteType, uTurns: Bool = true) -> [Maneuver] {
        guard coords.count > 1 else { return [] }
        let cum = Geo.cumulative(coords)
        let total = cum.last ?? 0

        // étapes du serveur placées sur le tracé, dans l'ordre (les culs-de-sac retirés ne s'y retrouvent pas)
        var mapped: [(along: Double, step: RouteStep)] = []
        var cursor = 0
        for step in steps where step.type != "depart" && step.type != "arrive" {
            let near = Geo.nearest(on: coords, cumulative: cum, to: step.location, segments: cursor..<(coords.count - 1))
            guard near.distance <= 15 else { continue }
            mapped.append((near.along, step))
            cursor = max(0, near.index - 1)
        }

        var result: [(along: Double, kind: Maneuver.Kind, angle: Double, street: String?, exit: Int?)] = []
        let roundabouts = mapped.filter { ["roundabout", "rotary", "roundabout turn"].contains($0.step.type) }
        for r in roundabouts {
            result.append((r.along, .roundabout, 90, r.step.name.isEmpty ? nil : r.step.name, r.step.exit))
        }
        for turn in geometricTurns(coords, cumulative: cum) {
            if roundabouts.contains(where: { turn.along > $0.along - 15 && turn.along < $0.along + 70 }) { continue }
            let named = mapped.filter { abs($0.along - turn.along) <= 30 && !["roundabout", "rotary"].contains($0.step.type) }
                .min { abs($0.along - turn.along) < abs($1.along - turn.along) }
            if abs(turn.angle) >= 165 {
                if uTurns { result.append((turn.along, .uturn, turn.angle, nil, nil)) }
                continue
            }
            // une courbe légère sans étape du serveur, c'est la route qui tourne : pas d'instruction
            if abs(turn.angle) < 55 && named == nil { continue }
            let street = named.map(\.step.name).flatMap { $0.isEmpty ? nil : $0 }
            result.append((turn.along, .turn, turn.angle, street, nil))
        }
        result.sort { $0.along < $1.along }
        var out = result.enumerated().map { i, m in
            Maneuver(id: i, along: m.along, coordinate: Geo.point(at: m.along, on: coords, cumulative: cum),
                     kind: m.kind, angle: m.angle, street: m.street, exit: m.exit)
        }
        out.append(Maneuver(id: out.count, along: total, coordinate: coords[coords.count - 1], kind: .arrive, angle: 0))
        return out
    }

    /// Prochaine instruction après la position `along`.
    public static func next(_ maneuvers: [Maneuver], after along: Double) -> Maneuver? {
        maneuvers.first { $0.along > along + 3 }
    }
}

/// Rues déjà empruntées : grille d'environ 25 m, pour proposer des parcours inédits.
public enum Novelty {
    public struct Grid: Sendable {
        var cells: Set<Int64>

        public init(tracks: [[Coordinate]]) {
            var cells = Set<Int64>()
            for track in tracks {
                for p in Novelty.densify(track, every: 15) { cells.insert(Novelty.cell(p)) }
            }
            self.cells = cells
        }

        public var isEmpty: Bool { cells.isEmpty }

        /// Part du tracé (0…1) qui passe par des rues déjà empruntées.
        public func familiarity(of coords: [Coordinate]) -> Double {
            let samples = Novelty.densify(coords, every: 15)
            guard !samples.isEmpty, !cells.isEmpty else { return 0 }
            let known = samples.filter { p in Novelty.neighbors(p).contains { cells.contains($0) } }.count
            return Double(known) / Double(samples.count)
        }
    }

    static let size = 0.00025 // ≈ 28 m en latitude

    static func cell(_ p: Coordinate) -> Int64 {
        let y = Int64((p.lat / size).rounded(.down))
        let x = Int64((p.lng * cos(p.lat * .pi / 180) / size).rounded(.down))
        return y &* 10_000_000 &+ x
    }

    static func neighbors(_ p: Coordinate) -> [Int64] {
        let c = cell(p)
        return [c, c + 1, c - 1, c + 10_000_000, c - 10_000_000]
    }

    /// Points tous les `every` mètres le long du tracé.
    static func densify(_ coords: [Coordinate], every: Double) -> [Coordinate] {
        guard coords.count > 1 else { return coords }
        let cum = Geo.cumulative(coords)
        let total = cum.last ?? 0
        return stride(from: 0, through: total, by: every).map { Geo.point(at: $0, on: coords, cumulative: cum) }
    }
}
