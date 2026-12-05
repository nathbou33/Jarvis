import Foundation

/// Jarvis' analyses computed on the iPhone, with no API key and no internet.
enum OfflineCoach {

    // MARK: Recovery

    enum Recovery: Int, Comparable {
        case fresh = 0, recovering, ready, rested
        static func < (a: Recovery, b: Recovery) -> Bool { a.rawValue < b.rawValue }

        var label: String {
            switch self {
            case .fresh: "Récupère"
            case .recovering: "Presque prêt"
            case .ready: "Prêt"
            case .rested: "À travailler"
            }
        }
    }

    struct MuscleState: Identifiable {
        var muscle: MuscleGroup
        var lastTrained: Date?
        var weeklySets: Double
        var recovery: Recovery
        var id: MuscleGroup { muscle }

        /// 0 = just trained, 1 = recovered.
        var fill: Double {
            guard let lastTrained else { return 1 }
            return min(1, Date().timeIntervalSince(lastTrained) / OfflineCoach.recoveryHours(muscle) / 3600)
        }
    }

    /// Big muscles need longer to recover than small ones.
    static func recoveryHours(_ m: MuscleGroup) -> Double {
        switch m {
        case .quads, .hamstrings, .glutes, .back, .lowerBack, .chest: 72
        case .shoulders, .traps, .adductors: 60
        default: 48
        }
    }

    static func recovery(sessions: [WorkoutSession]) -> [MuscleState] {
        var last: [MuscleGroup: Date] = [:]
        for s in sessions {
            for e in s.entries {
                guard let d = ExerciseLibrary.def(e.exerciseID), !e.sets.isEmpty else { continue }
                if (last[d.muscle] ?? .distantPast) < s.end { last[d.muscle] = s.end }
                // Secondary muscles worked hard enough to need rest only after many sets.
                if e.sets.count >= 4 { for m in d.secondary where (last[m] ?? .distantPast) < s.end { last[m] = s.end } }
            }
        }
        let weekly = Dictionary(Brain.weeklySetsByMuscle(sessions: sessions), uniquingKeysWith: { a, _ in a })
        return MuscleGroup.allCases.map { m in
            let hours = last[m].map { Date().timeIntervalSince($0) / 3600 } ?? .infinity
            let need = recoveryHours(m)
            let r: Recovery = hours < need * 0.6 ? .fresh : hours < need ? .recovering : hours < 24 * 8 ? .ready : .rested
            return MuscleState(muscle: m, lastTrained: last[m], weeklySets: weekly[m] ?? 0, recovery: r)
        }
    }

    // MARK: Insights

    struct Insight: Identifiable {
        enum Kind { case good, warning, info, record }
        let id = UUID()
        var kind: Kind
        var title: String
        var text: String
        var symbol: String
    }

    static func insights(sessions: [WorkoutSession], records: [PersonalRecord], templates: [WorkoutTemplate],
                         profile: Profile?, bodyWeight: Double?) -> [Insight] {
        var out: [Insight] = []
        let sorted = sessions.sorted { $0.date > $1.date }
        let target = profile?.weeklyTarget ?? 3

        // Week progress.
        let done = Brain.mainSessions(inWeekOf: .now, sessions: sessions).count
        let daysLeft = 7 - (Calendar.current.dateComponents([.day], from: Brain.weekStart(), to: .now).day ?? 0)
        if done >= target {
            out.append(Insight(kind: .good, title: "Objectif de la semaine atteint", text: "\(done)/\(target) séances. Une séance en plus reste un bonus : écoute ta récupération.", symbol: "checkmark.seal.fill"))
        } else if target - done > max(0, daysLeft - 1) {
            out.append(Insight(kind: .warning, title: "Semaine serrée", text: "Encore \(target - done) séance\(target - done > 1 ? "s" : "") en \(daysLeft) jour\(daysLeft > 1 ? "s" : ""). Raccourcis les séances (45 min) plutôt que d'en sauter une.", symbol: "calendar.badge.exclamationmark"))
        } else {
            out.append(Insight(kind: .info, title: "Cette semaine : \(done)/\(target)", text: "Prochaine séance : \(Brain.nextTemplate(templates, sessions: sessions)?.name ?? "à créer dans Programme").", symbol: "calendar"))
        }

        // Last workout vs the previous one of the same programme day.
        if let last = sorted.first(where: { !$0.entries.isEmpty }) {
            let previous = sorted.first { $0.id != last.id && $0.date < last.date && $0.templateID == last.templateID && last.templateID != nil }
            if let p = previous, p.volume > 0 {
                let delta = (last.volume - p.volume) / p.volume * 100
                let better = last.entries.filter { e in
                    guard let old = p.entries.first(where: { $0.exerciseID == e.exerciseID }) else { return false }
                    return e.bestOneRM > old.bestOneRM + 0.1
                }
                out.append(Insight(kind: delta >= 0 ? .good : .info,
                                   title: "Dernière séance : volume \(delta >= 0 ? "+" : "")\(Int(delta.rounded())) %",
                                   text: better.isEmpty ? "Pas de progression de charge sur \(last.name). Vise une rep de plus sur la première série la prochaine fois."
                                        : "Plus fort sur : \(better.prefix(4).map(\.name).joined(separator: ", ")).",
                                   symbol: delta >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle"))
            } else {
                out.append(Insight(kind: .info, title: "Dernière séance : \(last.name)", text: "\(last.setCount) séries, \(Fmt.kg(last.volume)) soulevés en \(Int(last.duration / 60)) min.", symbol: "clock.arrow.circlepath"))
            }
        }

        // Plateaus: best estimated 1RM unchanged over the last 4 times.
        var stalled: [String] = []
        var seen = Set<String>()
        for s in sorted { for e in s.entries where !seen.contains(e.exerciseID) {
            seen.insert(e.exerciseID)
            let h = Brain.history(e.exerciseID, sessions: sorted).prefix(4).map { $0.sets.map(\.oneRM).max() ?? 0 }
            if h.count == 4, let newest = h.first, newest > 0, newest <= (h.dropFirst().max() ?? 0) { stalled.append(e.name) }
        } }
        if !stalled.isEmpty {
            out.append(Insight(kind: .warning, title: "Plateau sur \(stalled.count) exercice\(stalled.count > 1 ? "s" : "")",
                               text: "\(stalled.prefix(3).joined(separator: ", ")) : pas de progrès depuis 4 séances. Change de plage (ex. 6-8 reps lourdes au lieu de 10-12) ou remplace par une variante 3 semaines.",
                               symbol: "chart.line.flattrend.xyaxis"))
        }

        // Weekly volume per muscle.
        let weekly = Brain.weeklySetsByMuscle(sessions: sessions)
        let main: [MuscleGroup] = [.chest, .back, .shoulders, .biceps, .triceps, .quads, .hamstrings, .glutes]
        let priorities = profile?.priorityGroups ?? []
        let low = main.filter { m in (weekly.first { $0.0 == m }?.1 ?? 0) < (priorities.contains(m) ? 10 : 6) }
        if !sessions.isEmpty && !low.isEmpty {
            out.append(Insight(kind: .warning, title: "Muscles peu travaillés cette semaine",
                               text: "\(low.map(\.label).joined(separator: ", ")) : moins de 6 séries (10 pour tes priorités). Ajoute 2-3 séries en fin de séance.",
                               symbol: "figure.strengthtraining.traditional"))
        }
        if let top = weekly.first, top.1 > 22 {
            out.append(Insight(kind: .warning, title: "Beaucoup de volume : \(top.0.label)", text: "\(Int(top.1)) séries en 7 jours. Au-delà de ~20, la récupération suit mal : allège un peu.", symbol: "exclamationmark.triangle"))
        }

        // Recent record.
        if let pr = records.max(by: { $0.date < $1.date }), Date().timeIntervalSince(pr.date) < 14 * 86400 {
            out.append(Insight(kind: .record, title: "Record récent", text: "\(pr.exerciseName) : \(Fmt.kg(pr.weight)) × \(pr.reps) (1RM estimé \(Fmt.kg(Strength.oneRM(weight: pr.weight, reps: pr.reps)))).", symbol: "trophy.fill"))
        }

        // Back from a break.
        if let last = sorted.first, Date().timeIntervalSince(last.date) > 10 * 86400 {
            out.append(Insight(kind: .info, title: "Reprise après \(Int(Date().timeIntervalSince(last.date) / 86400)) jours", text: "Reprends à ~90 % de tes charges la première séance : Jarvis le fait déjà dans ses conseils, ne force pas.", symbol: "arrow.uturn.forward"))
        }

        // Protein.
        if let w = bodyWeight {
            out.append(Insight(kind: .info, title: "Protéines : \(Int(w * 1.6))-\(Int(w * 2.2)) g par jour", text: "Pour \(Fmt.kg(w)) : 1,6 à 2,2 g par kg. Réparti sur 3-4 repas, dont un dans les 2 h autour de la séance.", symbol: "fork.knife"))
        }

        if sessions.isEmpty {
            out.append(Insight(kind: .info, title: "Bienvenue", text: "Fais ta première séance : Jarvis analysera tes charges, ta récupération et tes progrès ici, même sans clé API.", symbol: "sparkles"))
        }
        return out
    }
}
