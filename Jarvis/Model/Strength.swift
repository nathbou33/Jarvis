import Foundation

/// Strength maths: estimated 1RM, %-of-1RM tables, rounding and plate loading.
enum Strength {
    /// Epley estimate (exact for a single).
    static func oneRM(weight: Double, reps: Int) -> Double {
        guard reps > 0, weight > 0 else { return 0 }
        return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    /// Classic %-of-1RM / max-reps chart (NSCA), extended to light loads.
    private static let chart: [(pct: Double, reps: Double)] = [
        (1.00, 1), (0.95, 2), (0.93, 3), (0.90, 4), (0.87, 5), (0.85, 6), (0.83, 7),
        (0.80, 8), (0.77, 9), (0.75, 10), (0.70, 11), (0.67, 12), (0.65, 15), (0.60, 20), (0.55, 24), (0.50, 28),
    ]

    /// Max reps possible at a given fraction of 1RM (interpolated).
    static func maxReps(atPercent p: Double) -> Double {
        let p = min(1, max(0.5, p))
        for i in 0..<(chart.count - 1) {
            let a = chart[i], b = chart[i + 1]
            if p <= a.pct && p >= b.pct {
                let t = (a.pct - p) / (a.pct - b.pct)
                return a.reps + t * (b.reps - a.reps)
            }
        }
        return 1
    }

    /// Reps to prescribe at a percentage: keep 2-3 reps in reserve (hypertrophy), capped at 20.
    static func prescribedReps(atPercent p: Double) -> Int {
        let reserve: Double = p < 0.7 ? 3 : (p < 0.85 ? 2 : 1)
        return Int(min(20, max(1, (maxReps(atPercent: p) - reserve).rounded())))
    }

    /// Default number of sets for a percentage.
    static func prescribedSets(atPercent p: Double) -> Int { p >= 0.85 ? 5 : 4 }

    static func round(_ w: Double, to step: Double) -> Double {
        guard step > 0 else { return w }
        return ((w / step).rounded() * step * 100).rounded() / 100
    }

    /// One row of a percentage table.
    struct PercentRow: Identifiable {
        let percent: Double
        let weight: Double
        let reps: Int
        let sets: Int
        var id: Double { percent }
    }

    static func table(oneRM: Double, step: Double, percents: [Double] = stride(from: 0.5, through: 1.0, by: 0.05).map { $0 }) -> [PercentRow] {
        percents.map { p in
            PercentRow(percent: p, weight: round(oneRM * p, to: step), reps: prescribedReps(atPercent: p), sets: prescribedSets(atPercent: p))
        }
    }

    /// Weight you can lift for N reps (inverse Epley), e.g. the "8RM".
    static func repMax(oneRM: Double, reps: Int) -> Double {
        reps <= 1 ? oneRM : oneRM / (1 + Double(reps) / 30)
    }

    // MARK: Plates

    struct Plate: Hashable { let kg: Double; let colorIndex: Int }

    /// Standard plates, heaviest first. colorIndex: 0 red, 1 blue, 2 yellow, 3 green, 4 white, 5 small red, 6 chrome.
    static let plates: [Plate] = [
        .init(kg: 25, colorIndex: 0), .init(kg: 20, colorIndex: 1), .init(kg: 15, colorIndex: 2), .init(kg: 10, colorIndex: 3),
        .init(kg: 5, colorIndex: 4), .init(kg: 2.5, colorIndex: 5), .init(kg: 1.25, colorIndex: 6),
    ]

    /// Plates per side for a total on a bar. `rest` is what can't be loaded.
    static func platesPerSide(total: Double, bar: Double = 20) -> (plates: [Plate], rest: Double) {
        guard total > bar else { return ([], 0) }
        var side = (total - bar) / 2
        var out: [Plate] = []
        for p in plates {
            while side >= p.kg - 0.0001 { out.append(p); side -= p.kg }
        }
        return (out, side < 0.01 ? 0 : side * 2)
    }
}
