import SwiftUI
import SwiftData

/// Generates sets at a percentage of 1RM (65 % by default).
/// With `onApply` it rewrites the sets of the live workout; without it, it's a standalone calculator.
struct PercentSheet: View {
    @State var exerciseID: String
    var setCount: Int = 4
    let onApply: ((_ percent: Double, _ oneRM: Double, _ sets: Int) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @Query private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @State private var percent: Double = 0.65
    @State private var sets = 4
    @State private var manualOneRM = ""
    @State private var showPicker = false
    @State private var loaded = false

    private var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }
    private var known: Double? { Brain.currentOneRM(exerciseID, sessions: sessions, records: records) }
    private var oneRM: Double? { Num.double(manualOneRM) ?? known }
    private var step: Double { def?.increment ?? 2.5 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Button { if onApply == nil { showPicker = true } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HUDLabel("Exercice")
                                Text(def?.name ?? exerciseID).hud(20).foregroundStyle(.white)
                            }
                            Spacer()
                            if onApply == nil { Image(systemName: "chevron.down").foregroundStyle(JarvisPalette.cyan) }
                        }
                    }
                    .buttonStyle(.plain)

                    Card {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HUDLabel("Ton 1RM")
                                Text(known != nil ? "Calculé d'après tes records et séances" : "Aucun record : entre ton max ou un PR")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            TextField(known.map { Fmt.kg($0.rounded(), unit: false) } ?? "kg", text: $manualOneRM)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .mono(26, .bold)
                                .foregroundStyle(JarvisPalette.cyan)
                                .frame(width: 110)
                            Text("kg").foregroundStyle(.secondary)
                        }
                    }

                    if let orm = oneRM {
                        result(orm)
                        table(orm)
                    } else {
                        EmptyState(symbol: "questionmark.circle", title: "1RM inconnu",
                                   text: "Entre ton max ci-dessus, ou ajoute un record dans l'onglet Records : Jarvis calculera tout.")
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(JarvisBackground())
            .navigationTitle("Séries en %")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .sheet(isPresented: $showPicker) {
                ExercisePicker { exerciseID = $0.id; manualOneRM = "" }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                percent = profiles.first?.defaultPercent ?? 0.65
                sets = onApply == nil ? Strength.prescribedSets(atPercent: percent) : setCount
            }
        }
    }

    private func result(_ orm: Double) -> some View {
        let w = Strength.round(orm * percent, to: step)
        let reps = Strength.prescribedReps(atPercent: percent)
        return Card(tint: JarvisPalette.gold) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int((percent * 100).rounded())) %").mono(44, .heavy).foregroundStyle(JarvisPalette.gold).glow(JarvisPalette.gold, radius: 10)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(sets) × \(reps)").mono(26, .bold).foregroundStyle(.white)
                    Text("à \(Fmt.kg(w))").mono(18, .semibold).foregroundStyle(.white.opacity(0.85))
                }
            }
            Slider(value: $percent, in: 0.5...0.95, step: 0.05).tint(JarvisPalette.gold)
            Stepper("Séries : \(sets)", value: $sets, in: 1...8)
            if def?.isBarbell == true && w >= 20 { PlateBar(weight: w) }
            Text("Reps calculées pour garder 2 à 3 reps en réserve. Max possible à \(Int((percent * 100).rounded())) % ≈ \(Int(Strength.maxReps(atPercent: percent).rounded())) reps.")
                .font(.caption).foregroundStyle(.secondary)
            if let onApply {
                Button("Appliquer à ma séance") {
                    onApply(percent, orm, sets)
                    Haptic.success()
                    dismiss()
                }
                .buttonStyle(.neon(JarvisPalette.gold))
            }
        }
    }

    private func table(_ orm: Double) -> some View {
        Card {
            HUDLabel("Table des pourcentages")
            ForEach(Strength.table(oneRM: orm, step: step)) { row in
                Button {
                    percent = row.percent
                    Haptic.tap()
                } label: {
                    HStack {
                        Text("\(Int((row.percent * 100).rounded())) %").mono(15, .bold)
                            .foregroundStyle(abs(row.percent - percent) < 0.001 ? JarvisPalette.gold : JarvisPalette.cyan)
                            .frame(width: 56, alignment: .leading)
                        Text(Fmt.kg(row.weight)).mono(15, .semibold).foregroundStyle(.white)
                        Spacer()
                        Text("\(row.sets) × \(row.reps)").mono(14).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
