import SwiftUI
import SwiftData

struct ProgramView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @State private var building = false

    var body: some View {
        List {
            Section {
                ForEach(templates) { t in
                    NavigationLink {
                        TemplateEditView(template: t)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: t.symbol).foregroundStyle(JarvisPalette.cyan).frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name).font(.headline)
                                Text("\(t.exercises.count) exercices · ≈ \(t.estimatedMinutes) min\(t.isOptional ? " · optionnelle" : "")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { idx in
                    idx.map { templates[$0] }.forEach { context.delete($0) }
                    try? context.save()
                }
                .onMove { from, to in
                    var list = templates
                    list.move(fromOffsets: from, toOffset: to)
                    for (i, t) in list.enumerated() { t.order = i }
                    try? context.save()
                }
            } footer: {
                Text("Les séances non optionnelles tournent dans l'ordre (A → B → C). Glisse pour supprimer, « Modifier » pour réordonner.")
            }
            Section {
                Button { building = true } label: { Label("Nouvelle séance : je choisis les muscles", systemImage: "wand.and.stars") }
                Button { addTemplate() } label: { Label("Séance vide (exercices à la main)", systemImage: "plus") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(JarvisBackground())
        .navigationTitle("Programme")
        .toolbar { EditButton() }
        .sheet(isPresented: $building) { NewSessionSheet(name: nextName, order: nextOrder) }
    }

    private var nextName: String {
        let letters = ["A", "B", "C", "D", "E", "F", "G"]
        let main = templates.filter { !$0.isOptional }.count
        return "Séance \(main < letters.count ? letters[main] : String(main + 1))"
    }

    private var nextOrder: Int { (templates.map(\.order).max() ?? -1) + 1 }

    private func addTemplate() {
        let t = WorkoutTemplate(name: nextName, subtitle: "Personnalisée",
                                symbol: "star.fill", order: nextOrder, isOptional: false, exercises: [])
        context.insert(t)
        try? context.save()
    }
}

struct TemplateEditView: View {
    @Bindable var template: WorkoutTemplate
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @State private var exercises: [PlannedExercise] = []
    @State private var loaded = false
    @State private var showAdd = false
    @State private var editing: PlannedExercise?

    private let symbols = ["bolt.fill", "shield.lefthalf.filled", "sparkles", "flame.fill", "star.fill", "figure.step.training", "figure.strengthtraining.traditional", "dumbbell.fill"]

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    var body: some View {
        List {
            Section("Séance") {
                TextField("Nom", text: $template.name)
                TextField("Sous-titre", text: $template.subtitle)
                Toggle("Optionnelle (hors rotation)", isOn: $template.isOptional).tint(JarvisPalette.gold)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(symbols, id: \.self) { s in
                            Image(systemName: s)
                                .font(.title3)
                                .foregroundStyle(template.symbol == s ? Color.black : JarvisPalette.cyan)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(template.symbol == s ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.1)))
                                .onTapGesture { template.symbol = s }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            Section {
                ForEach(exercises) { e in
                    Button { editing = e } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.name).foregroundStyle(.white)
                            Text(summary(e)).font(.caption).foregroundStyle(e.percent != nil ? JarvisPalette.gold : .secondary)
                        }
                    }
                }
                .onDelete { exercises.remove(atOffsets: $0) }
                .onMove { exercises.move(fromOffsets: $0, toOffset: $1) }
                Button { showAdd = true } label: { Label("Ajouter un exercice", systemImage: "plus") }
            } header: {
                Text("Exercices · ≈ \(exercises.reduce(0) { $0 + $1.sets * ($1.rest + 40) } / 60) min")
            } footer: {
                Text("Touche un exercice pour régler séries, reps, repos et l'intensité en % du 1RM.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(JarvisBackground())
        .navigationTitle(template.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            exercises = template.exercises
        }
        .onChange(of: exercises) {
            template.exercises = exercises
            try? context.save()
        }
        .sheet(isPresented: $showAdd) {
            ExercisePicker(equipment: equipment, title: "Ajouter") { def in
                exercises.append(PlannedExercise(exerciseID: def.id, sets: 3, repMin: def.compound ? 6 : 10,
                                                 repMax: def.compound ? 10 : 15, rest: def.compound ? 150 : 75))
            }
        }
        .sheet(item: $editing) { e in
            PlannedExerciseEditor(exercise: e) { updated in
                if let i = exercises.firstIndex(where: { $0.id == updated.id }) { exercises[i] = updated }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func summary(_ e: PlannedExercise) -> String {
        var s = "\(e.sets) × \(e.repMin)-\(e.repMax) · repos \(Fmt.clock(TimeInterval(e.rest)))"
        if let p = e.percent { s += " · \(Int((p * 100).rounded())) % du 1RM" }
        return s
    }
}

struct PlannedExerciseEditor: View {
    @State var exercise: PlannedExercise
    let onSave: (PlannedExercise) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(exercise.name) {
                    Stepper("Séries : \(exercise.sets)", value: $exercise.sets, in: 1...10)
                    Stepper("Reps min : \(exercise.repMin)", value: $exercise.repMin, in: 1...30)
                    Stepper("Reps max : \(exercise.repMax)", value: $exercise.repMax, in: exercise.repMin...40)
                    Stepper("Repos : \(Fmt.clock(TimeInterval(exercise.rest)))", value: $exercise.rest, in: 30...300, step: 15)
                }
                Section {
                    Toggle("Charge en % du 1RM", isOn: Binding(
                        get: { exercise.percent != nil },
                        set: { exercise.percent = $0 ? 0.65 : nil }
                    ))
                    .tint(JarvisPalette.gold)
                    if let p = exercise.percent {
                        HStack {
                            Text("Intensité")
                            Spacer()
                            Text("\(Int((p * 100).rounded())) % → \(Strength.prescribedReps(atPercent: p)) reps").mono(15, .bold).foregroundStyle(JarvisPalette.gold)
                        }
                        Slider(value: Binding(get: { exercise.percent ?? 0.65 }, set: { exercise.percent = $0 }), in: 0.5...0.95, step: 0.05)
                            .tint(JarvisPalette.gold)
                    }
                } footer: {
                    Text("Avec un %, Titan calcule la charge depuis ton 1RM à chaque séance. Sans, il applique la double progression (reps puis charge).")
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Réglages de l'exercice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        if exercise.repMax < exercise.repMin { exercise.repMax = exercise.repMin }
                        if let p = exercise.percent {
                            let r = Strength.prescribedReps(atPercent: p)
                            exercise.repMin = r
                            exercise.repMax = r
                        }
                        onSave(exercise)
                        dismiss()
                    }
                }
            }
        }
    }
}
