import SwiftUI

struct ExerciseCard: View {
    let index: Int
    let exercise: ActiveExercise
    let equipment: Set<Equipment>
    let onPercent: () -> Void
    let onSwap: (ExerciseDef) -> Void
    @Environment(WorkoutEngine.self) private var engine
    @State private var showCue = false
    @State private var showSwap = false

    private var allDone: Bool { exercise.sets.allSatisfy(\.done) }

    private var adviceColor: Color {
        switch exercise.adviceKind {
        case "up": JarvisPalette.green
        case "down": JarvisPalette.red
        case "percent": JarvisPalette.gold
        default: JarvisPalette.cyan
        }
    }

    private var currentWeight: Double? {
        exercise.sets.first(where: { !$0.done && $0.weight != nil })?.weight ?? exercise.sets.last?.weight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name).font(.title3.weight(.bold)).fontWidth(.expanded).foregroundStyle(.white)
                    Text("\(exercise.sets.count) × \(exercise.repMin)-\(exercise.repMax) reps · repos \(Fmt.clock(TimeInterval(exercise.rest)))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if allDone {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(JarvisPalette.green).glow(JarvisPalette.green, radius: 6)
                }
                Menu {
                    Button { onPercent() } label: { Label("Générer en % du 1RM", systemImage: "percent") }
                    Button { showSwap = true } label: { Label("Remplacer l'exercice", systemImage: "arrow.triangle.2.circlepath") }
                    Button { showCue.toggle() } label: { Label("Conseil technique", systemImage: "lightbulb") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title2).foregroundStyle(JarvisPalette.cyan)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Options de l'exercice")
            }

            HStack(alignment: .top, spacing: 8) {
                Rectangle().fill(adviceColor).frame(width: 3).clipShape(Capsule())
                Text(exercise.adviceText).font(.subheadline).foregroundStyle(.white.opacity(0.9))
            }
            .fixedSize(horizontal: false, vertical: true)

            if !exercise.lastText.isEmpty {
                Text("Dernière fois : \(exercise.lastText)").font(.caption).foregroundStyle(.secondary)
            }
            if showCue {
                Label(exercise.cue, systemImage: "lightbulb.fill").font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            if exercise.isBarbell, let w = currentWeight, w >= 20 {
                PlateBar(weight: w)
            }

            HStack {
                Text("Série").frame(width: 38, alignment: .leading)
                Text("kg").frame(maxWidth: .infinity)
                Text("Reps").frame(maxWidth: .infinity)
                Text("").frame(width: 52)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { j, s in
                SetRow(ex: index, index: j, set: s)
            }

            HStack(spacing: 10) {
                Button { engine.addSet(ex: index) } label: { Label("Série", systemImage: "plus") }
                if exercise.sets.count > 1 && exercise.sets.last?.done == false {
                    Button { engine.removeSet(ex: index) } label: { Label("Série", systemImage: "minus") }
                }
                Spacer()
                Button { onPercent() } label: { Label("%", systemImage: "percent").labelStyle(.iconOnly) }
                    .accessibilityLabel("Générer en pourcentage du 1RM")
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(JarvisPalette.cyan)
        }
        .padding(16)
        .glass(cornerRadius: 22, tint: allDone ? JarvisPalette.green : JarvisPalette.cyan)
        .sheet(isPresented: $showSwap) {
            ExercisePicker(equipment: equipment, title: "Remplacer") { onSwap($0) }
        }
    }
}

/// One set: weight, reps and the check button that starts the rest timer.
struct SetRow: View {
    let ex: Int
    let index: Int
    let set: ActiveSet
    @Environment(WorkoutEngine.self) private var engine
    @State private var weightText = ""
    @State private var repsText = ""

    var body: some View {
        HStack(spacing: 8) {
            Text("\(index + 1)")
                .mono(17, .bold)
                .foregroundStyle(set.done ? JarvisPalette.green : .secondary)
                .frame(width: 38, alignment: .leading)
            field($weightText, placeholder: "0", keyboard: .decimalPad)
                .onChange(of: weightText) {
                    let v = Num.double(weightText)
                    if v != set.weight { engine.setWeight(v, ex: ex, set: index) }
                }
            field($repsText, placeholder: "\(set.targetReps)", keyboard: .numberPad)
                .onChange(of: repsText) {
                    let v = Int(repsText)
                    if v != set.reps { engine.setReps(v, ex: ex, set: index) }
                }
            Button {
                engine.toggle(ex: ex, set: index)
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(set.done ? Color.black : JarvisPalette.cyan)
                    .frame(width: 52, height: 46)
                    .background(RoundedRectangle(cornerRadius: 12).fill(set.done ? JarvisPalette.green : JarvisPalette.cyan.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(set.done ? .clear : JarvisPalette.cyan.opacity(0.5)))
                    .shadow(color: set.done ? JarvisPalette.green.opacity(0.6) : .clear, radius: 8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.done ? "Série \(index + 1) faite" : "Valider la série \(index + 1)")
            .sensoryFeedback(.impact(weight: .medium), trigger: set.done)
        }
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
