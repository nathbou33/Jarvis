import SwiftUI

struct ExerciseCard: View {
    let index: Int
    let exercise: ActiveExercise
    let crew: [CrewMember]
    let equipment: Set<Equipment>
    let onPercent: () -> Void
    let onSwap: (ExerciseDef) -> Void
    @Environment(WorkoutEngine.self) private var engine
    @State private var showCue = false
    @State private var showSwap = false
    @State private var showBusy = false
    @State private var showMachine = false
    @State private var showHistory = false
    @State private var showDemo = false
    @State private var askRemove = false
    private let store = MachineStore.shared

    private var def: ExerciseDef? { ExerciseLibrary.def(exercise.exerciseID) }

    private var isGroup: Bool { crew.count > 1 }

    private func color(_ kind: String) -> Color {
        switch kind {
        case "up": JarvisPalette.green
        case "down": JarvisPalette.red
        case "percent": JarvisPalette.gold
        default: JarvisPalette.cyan
        }
    }

    private var currentWeight: Double? {
        exercise.sets.first(where: { !$0.done && !$0.isWarmup && $0.weight != nil })?.weight ?? exercise.sets.last?.weight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                if let pattern = ExerciseDemos.pattern(for: exercise.exerciseID) {
                    Button { showDemo = true } label: {
                        ExerciseDemoView(pattern: pattern, muscle: def?.muscle.rawValue)
                            .frame(width: 88)
                            .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(JarvisPalette.cyan.opacity(0.3)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Voir la démo")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(def?.name ?? exercise.name).font(.title3.weight(.bold)).fontWidth(.expanded).foregroundStyle(.white)
                    if let sub = def?.subtitle, !sub.isEmpty {
                        Text(sub).font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.cyan.opacity(0.85))
                    }
                    let work = exercise.sets.filter { !$0.isWarmup }.count
                    Text("\(work) × \(exercise.repMin)-\(exercise.repMax) \(def?.timed == true ? "s" : "reps") · repos \(Fmt.clock(TimeInterval(exercise.rest)))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if exercise.allDone {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(JarvisPalette.green).glow(JarvisPalette.green, radius: 6)
                }
                Menu {
                    Button { showDemo = true } label: { Label("Démo & technique", systemImage: "figure.strengthtraining.traditional") }
                    Button { showHistory = true } label: { Label("Mes anciennes perfs", systemImage: "clock.arrow.circlepath") }
                    Menu {
                        Button { engine.setSevens(.last, ex: index) } label: { Label("Sur la dernière série", systemImage: "7.circle") }
                        Button { engine.setSevens(.all, ex: index) } label: { Label("Sur toutes les séries", systemImage: "7.square") }
                        Button { engine.setSevens(.off, ex: index) } label: { Label("Désactiver", systemImage: "xmark") }
                    } label: { Label("Méthode 7-7-7-7", systemImage: "flame") }
                    Button { onPercent() } label: { Label("Générer en % du 1RM", systemImage: "percent") }
                    Button { showBusy = true } label: { Label("Machine occupée", systemImage: "person.crop.circle.badge.clock") }
                    Button { showSwap = true } label: { Label("Remplacer l'exercice", systemImage: "arrow.triangle.2.circlepath") }
                    Button { showMachine = true } label: { Label("Nom & réglages de la machine", systemImage: "slider.horizontal.below.rectangle") }
                    Button { showCue.toggle() } label: { Label("Conseil technique", systemImage: "lightbulb") }
                    Divider()
                    Button(role: .destructive) { askRemove = true } label: { Label("Supprimer l'exercice", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title2).foregroundStyle(JarvisPalette.cyan)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Options de l'exercice")
            }

            if let note = store.notes[exercise.exerciseID] {
                Button { showMachine = true } label: {
                    Label(note, systemImage: "slider.horizontal.below.rectangle")
                        .font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.green)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }
            if let d = def {
                Button { showMachine = true } label: {
                    Label("Poids indiqué : \(d.loadMode.short)", systemImage: "scalemass")
                        .font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Change la façon de compter le poids")
            }
            if def?.assisted == true {
                Label("Machine assistée : la charge t'aide, baisse-la pour progresser.", systemImage: "arrow.down.circle")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            if showCue {
                Label(exercise.cue, systemImage: "lightbulb.fill").font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            if exercise.isBarbell, let w = currentWeight, w >= 20, !isGroup {
                PlateBar(weight: w)
            }

            ForEach(Array(exercise.lanes.enumerated()), id: \.element.id) { l, lane in
                let member = crew.first { $0.id == lane.memberID }
                VStack(alignment: .leading, spacing: 8) {
                    if isGroup {
                        HStack(spacing: 8) {
                            Circle().fill(CrewColors.color(member?.colorIndex ?? 0)).frame(width: 10, height: 10)
                            Text(member?.name ?? "").font(.subheadline.weight(.bold)).foregroundStyle(CrewColors.color(member?.colorIndex ?? 0))
                            Spacer()
                            Text("\(lane.sets.filter { $0.done && !$0.isWarmup }.count)/\(lane.sets.filter { !$0.isWarmup }.count)")
                                .mono(13).foregroundStyle(.secondary)
                        }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        Rectangle().fill(color(lane.adviceKind)).frame(width: 3).clipShape(Capsule())
                        Text(lane.adviceText).font(isGroup ? .caption : .subheadline).foregroundStyle(.white.opacity(0.9))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !lane.lastText.isEmpty {
                        Text("Dernière fois : \(lane.lastText)").font(.caption).foregroundStyle(.secondary)
                    }
                    header
                    ForEach(Array(lane.sets.enumerated()), id: \.element.id) { j, s in
                        SetRow(ex: index, lane: l, index: j, number: number(of: j, in: lane), set: s,
                               tint: isGroup ? CrewColors.color(member?.colorIndex ?? 0) : JarvisPalette.cyan,
                               unit: def?.loadMode.row ?? "", exerciseName: def?.name ?? exercise.name)
                    }
                    HStack(spacing: 10) {
                        Button { engine.addSet(ex: index, lane: l) } label: { Label("Série", systemImage: "plus") }
                        if lane.sets.count > 1 && lane.sets.last?.done == false {
                            Button { engine.removeSet(ex: index, lane: l) } label: { Label("Série", systemImage: "minus") }
                        }
                        Spacer()
                        if l == 0 {
                            Button { onPercent() } label: { Label("%", systemImage: "percent").labelStyle(.iconOnly) }
                                .accessibilityLabel("Générer en pourcentage du 1RM")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(JarvisPalette.cyan)
                }
                if l < exercise.lanes.count - 1 { Divider().overlay(Color.white.opacity(0.1)) }
            }
        }
        .padding(16)
        .glass(cornerRadius: 22, tint: exercise.allDone ? JarvisPalette.green : JarvisPalette.cyan)
        .sheet(isPresented: $showSwap) {
            ExercisePicker(equipment: equipment, title: "Remplacer") { onSwap($0) }
        }
        .sheet(isPresented: $showBusy) {
            BusyMachineSheet(exerciseID: exercise.exerciseID, equipment: equipment, onPick: { onSwap($0) },
                             onRemove: { engine.removeExercise(ex: index) })
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("Supprimer \(def?.name ?? exercise.name) de la séance ?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Supprimer l'exercice", role: .destructive) { withAnimation { engine.removeExercise(ex: index) } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(exercise.doneCount > 0
                 ? "Les séries déjà validées de cet exercice ne seront pas enregistrées. Ton programme ne change pas."
                 : "Seulement pour aujourd'hui : ton programme ne change pas.")
        }
        .sheet(isPresented: $showMachine) {
            MachineSheet(exerciseID: exercise.exerciseID)
        }
        .sheet(isPresented: $showHistory) {
            ExerciseHistorySheet(exerciseID: exercise.exerciseID)
        }
        .sheet(isPresented: $showDemo) {
            ExerciseDemoSheet(exerciseID: exercise.exerciseID)
        }
    }

    private var header: some View {
        HStack {
            Text("Série").frame(width: 38, alignment: .leading)
            Text(def.map { "kg \($0.loadMode.row)" } ?? "kg").frame(maxWidth: .infinity)
            Text(def?.timed == true ? "Sec" : "Reps").frame(maxWidth: .infinity)
            Text("").frame(width: 52)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    /// "É" for warm-ups, then 1, 2, 3… for work sets.
    private func number(of j: Int, in lane: Lane) -> String {
        if lane.sets[j].isWarmup { return "É" }
        return "\(lane.sets[..<j].filter { !$0.isWarmup }.count + 1)"
    }
}

/// One set: weight, reps and the check button that starts the rest timer.
struct SetRow: View {
    let ex: Int
    let lane: Int
    let index: Int
    let number: String
    let set: ActiveSet
    var tint: Color = JarvisPalette.cyan
    /// "/ haltère", "barre incl."…
    var unit = ""
    var exerciseName = ""
    @Environment(WorkoutEngine.self) private var engine
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var showSevens = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            row
            if let note = detail {
                Text(note).font(.caption2).foregroundStyle(set.adjusted != nil && !set.done ? JarvisPalette.gold : .secondary)
                    .padding(.leading, 46)
            }
        }
        .sheet(isPresented: $showSevens) {
            SevensGuideSheet(exerciseName: exerciseName, weight: set.weight ?? 0, unit: unit) {
                engine.setReps(SetTechnique.sevensFullReps, ex: ex, lane: lane, set: index)
                if !set.done { engine.toggle(ex: ex, lane: lane, set: index) }
            }
        }
    }

    /// Last time on this set, and why Jarvis changed it.
    private var detail: String? {
        var parts: [String] = []
        if set.isSevens { parts.append("7 reps · 7 demi-reps · 7 s bloqué · 7 reps") }
        if let lw = set.lastWeight, let lr = set.lastReps, !set.isWarmup, !set.isSevens {
            parts.append("Dernière fois : \(Fmt.kg(lw)) × \(lr)")
        }
        if let a = set.adjusted, !set.done { parts.append(a) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var row: some View {
        HStack(spacing: 8) {
            Text(number)
                .mono(17, .bold)
                .foregroundStyle(set.done ? JarvisPalette.green : (set.isWarmup ? JarvisPalette.gold.opacity(0.8) : .secondary))
                .frame(width: 38, alignment: .leading)
                .accessibilityLabel(set.isWarmup ? "Échauffement" : "Série \(number)")
            field($weightText, placeholder: "0", keyboard: .decimalPad)
                .overlay(alignment: .bottom) {
                    if !unit.isEmpty {
                        Text(unit).font(.system(size: 9, weight: .bold)).foregroundStyle(JarvisPalette.gold.opacity(0.9)).padding(.bottom, 2)
                    }
                }
                .onChange(of: weightText) {
                    let v = Num.double(weightText)
                    if v != set.weight { engine.setWeight(v, ex: ex, lane: lane, set: index) }
                }
            if set.isSevens && !set.done {
                Button { showSevens = true } label: {
                    Label("7-7-7-7", systemImage: "play.fill")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(RoundedRectangle(cornerRadius: 12).fill(JarvisPalette.gold))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lancer le guide 7-7-7-7")
            } else {
                field($repsText, placeholder: "\(set.targetReps)", keyboard: .numberPad)
                    .onChange(of: repsText) {
                        let v = Int(repsText)
                        if v != set.reps { engine.setReps(v, ex: ex, lane: lane, set: index) }
                    }
            }
            Button {
                engine.toggle(ex: ex, lane: lane, set: index)
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(set.done ? Color.black : tint)
                    .frame(width: 52, height: 46)
                    .background(RoundedRectangle(cornerRadius: 12).fill(set.done ? JarvisPalette.green : tint.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(set.done ? .clear : tint.opacity(0.5)))
                    .shadow(color: set.done ? JarvisPalette.green.opacity(0.6) : .clear, radius: 8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.done ? "Série faite" : "Valider la série")
            .sensoryFeedback(.impact(weight: .medium), trigger: set.done)
        }
        .opacity(set.isWarmup && !set.done ? 0.75 : 1)
        .onAppear(perform: syncFromModel)
        .onChange(of: set.weight) { if Num.double(weightText) != set.weight { weightText = Num.text(set.weight) } }
        .onChange(of: set.reps) { if Int(repsText) != set.reps { repsText = set.reps.map(String.init) ?? "" } }
    }

    private func syncFromModel() {
        weightText = Num.text(set.weight)
        repsText = set.reps.map(String.init) ?? ""
    }

    private func field(_ text: Binding<String>, placeholder: String, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .mono(19, .bold)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 12).fill(set.done ? JarvisPalette.green.opacity(0.12) : Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.08)))
    }
}
