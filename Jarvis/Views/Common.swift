import SwiftUI
import SwiftData

// MARK: - Number parsing (accepts "62,5" and "62.5")

enum Num {
    static func double(_ s: String) -> Double? {
        let t = s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : Double(t)
    }

    static func text(_ v: Double?) -> String {
        guard let v else { return "" }
        return Fmt.kg(v, unit: false) == "PDC" ? "0" : Fmt.kg(v, unit: false)
    }
}

// MARK: - Program installation

enum ProgramFactory {
    /// Replaces the templates with a program generated for the gym.
    static func install(context: ModelContext, profile: Profile, gym: Gym?) {
        let existing = (try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []
        existing.forEach { context.delete($0) }
        let days = Brain.generateProgram(equipment: gym?.equipment ?? GymPreset.fitnessPark.equipment,
                                         priorities: profile.priorityGroups, includeLegs: profile.includeLegs)
        for (i, d) in days.enumerated() {
            context.insert(WorkoutTemplate(name: d.spec.name, subtitle: d.spec.subtitle, symbol: d.spec.symbol,
                                           order: i, isOptional: d.spec.optional, exercises: d.exercises))
        }
        try? context.save()
        ProgramMigration.done()
    }
}

// MARK: - Exercise picker

struct ExercisePicker: View {
    var equipment: Set<Equipment>?
    var title = "Choisis un exercice"
    let onPick: (ExerciseDef) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var items: [ExerciseDef] {
        let base = equipment.map(ExerciseLibrary.available(with:)) ?? ExerciseLibrary.all
        guard !search.isEmpty else { return base }
        let q = search.folded
        return base.filter { $0.name.folded.contains(q) || $0.fr.folded.contains(q) || $0.official.folded.contains(q) || $0.aliases.contains { $0.contains(q) } }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(MuscleGroup.allCases) { m in
                    let list = items.filter { $0.muscle == m }
                    if !list.isEmpty {
                        Section(m.label) {
                            ForEach(list) { e in
                                Button {
                                    onPick(e)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        if let pattern = ExerciseDemos.pattern(for: e.id) {
                                            ExerciseDemoView(pattern: pattern, phase: 1, muscle: e.muscle.rawValue)
                                                .frame(width: 52)
                                                .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 8))
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(e.name).foregroundStyle(.white)
                                            if !e.subtitle.isEmpty {
                                                Text(e.subtitle).font(.caption).foregroundStyle(JarvisPalette.cyan.opacity(0.8))
                                            }
                                            Text(e.equipment.map(\.label).joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .searchable(text: $search, prompt: "Rechercher")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
    }
}

// MARK: - Small shared views

struct SectionTitle: View {
    let title: String
    var trailing: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).hud(19).foregroundStyle(.white)
            Spacer()
            if let trailing { Text(trailing).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(.top, 8)
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34)).foregroundStyle(JarvisPalette.cyan).glow()
            Text(title).hud(17).foregroundStyle(.white)
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .glass()
    }
}

extension Date {
    var dayLabel: String { formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))) }
    var shortLabel: String { formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))) }
}
