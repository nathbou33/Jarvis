import SwiftUI
import SwiftData
import Charts

/// Everything the user has done on one exercise: sessions set by set, records, estimated 1RM.
/// Jarvis uses the same data to set the weights of the next workouts.
struct ExerciseHistorySheet: View {
    let exerciseID: String
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \PersonalRecord.date, order: .reverse) private var records: [PersonalRecord]

    private var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }
    private var history: [(date: Date, sets: [LoggedSet])] { Brain.history(exerciseID, sessions: sessions) }
    private var myRecords: [PersonalRecord] { records.filter { $0.exerciseID == exerciseID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summary
                    if history.count >= 2 { chart }
                    if !myRecords.isEmpty {
                        SectionTitle(title: "Records", trailing: "\(myRecords.count)")
                        ForEach(myRecords.prefix(10)) { r in
                            HStack {
                                Image(systemName: "trophy.fill").foregroundStyle(JarvisPalette.gold)
                                Text("\(Fmt.kg(r.weight)) × \(r.reps)").mono(15, .bold).foregroundStyle(.white)
                                Spacer()
                                Text(r.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    SectionTitle(title: "Séances", trailing: history.isEmpty ? "aucune" : "\(history.count)")
                    if history.isEmpty {
                        Text("Pas encore de séance sur cet exercice. Tes records (saisis ou importés en photo) servent à calculer ta première charge.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(Array(history.prefix(30).enumerated()), id: \.offset) { _, h in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(h.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR"))))
                                .font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.cyan)
                            Text(h.sets.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: "  ·  "))
                                .mono(15).foregroundStyle(.white)
                            Text("1RM estimé \(Fmt.kg(h.sets.map(\.oneRM).max() ?? 0)) · volume \(Fmt.kg(h.sets.reduce(0) { $0 + $1.weight * Double($1.reps) }))")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glass(cornerRadius: 14)
                    }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle(def?.name ?? "Historique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }

    private var summary: some View {
        Card {
            HUDLabel("Ce que Titan retient")
            let orm = Brain.currentOneRM(exerciseID, sessions: sessions, records: records)
            HStack(alignment: .firstTextBaseline) {
                Text(orm.map { Fmt.kg($0) } ?? "—").mono(34, .heavy).foregroundStyle(.white)
                Text("1RM estimé actuel").font(.caption).foregroundStyle(.secondary)
            }
            if let last = history.first {
                Text("Dernière séance : \(last.sets.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: " · "))")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            }
            if let d = def {
                Text("Poids \(d.loadMode.short). Titan repart de ta dernière séance série par série : +1 rep là où c'est possible, puis + \(Fmt.kg(d.increment)) quand toutes les séries atteignent le haut de la fourchette. Pendant la séance, une série ratée allège les suivantes, une série trop facile les alourdit.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var chart: some View {
        Card {
            HUDLabel("1RM estimé")
            Chart {
                ForEach(Array(history.reversed().enumerated()), id: \.offset) { _, h in
                    LineMark(x: .value("Date", h.date), y: .value("1RM", h.sets.map(\.oneRM).max() ?? 0))
                        .foregroundStyle(JarvisPalette.cyan)
                    PointMark(x: .value("Date", h.date), y: .value("1RM", h.sets.map(\.oneRM).max() ?? 0))
                        .foregroundStyle(JarvisPalette.cyan)
                }
            }
            .frame(height: 160)
        }
    }
}
