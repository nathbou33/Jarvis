import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @State private var step = 0
    @State private var name = ""
    @State private var goal: Goal = .muscle
    @State private var level: Level = .intermediate
    @State private var preset: GymPreset = .fitnessPark
    @State private var gymName = "Fitness Park"
    @State private var equipment: Set<Equipment> = GymPreset.fitnessPark.equipment
    @State private var weekly = 3
    @State private var legs = true
    @State private var priorities: Set<MuscleGroup> = [.chest, .back, .shoulders, .biceps, .triceps]
    @State private var percent = 0.65
    @State private var health = true
    @State private var bootLine = 0

    private let bootText = ["Analyse de ta salle…", "Sélection des exercices disponibles…", "Calcul des volumes par muscle…", "Programme prêt."]

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 && step < 4 {
                ProgressView(value: Double(step), total: 3)
                    .tint(JarvisPalette.cyan)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
            }
            Group {
                switch step {
                case 0: welcome
                case 1: profile
                case 2: gym
                case 3: plan
                default: boot
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            .id(step)
            .animation(.spring(duration: 0.45), value: step)
            if step > 0 && step < 4 {
                Button("Retour") { step -= 1 }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
            }
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 28) {
            Spacer()
            Image("TitanLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 220, height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
                .shadow(color: .orange.opacity(0.35), radius: 24)
            VStack(spacing: 10) {
                Text("TITAN").hud(44, .heavy).foregroundStyle(.white).glow()
                Text("Ton coach de musculation.\nIl connaît ta salle, calcule tes charges et te fait progresser.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Initialiser") { step = 1 }.buttonStyle(.neon)
        }
        .padding(24)
    }

    private var profile: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header("Qui s'entraîne ?", "Titan adapte tout à ton profil.")
                TextField("Ton prénom", text: $name)
                    .font(.title3.weight(.semibold))
                    .padding(16)
                    .glass(cornerRadius: 16)
                    .textInputAutocapitalization(.words)
                HUDLabel("Objectif")
                chips(Goal.allCases, selected: { $0 == goal }, label: \.label) { goal = $0 }
                HUDLabel("Niveau")
                chips(Level.allCases, selected: { $0 == level }, label: \.label) { level = $0 }
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) { next { step = 2 } }
    }

    private var gym: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header("Ta salle", "Titan ne te proposera que des exercices faisables avec ton matériel.")
                ForEach(GymPreset.all) { p in
                    Button {
                        preset = p
                        equipment = p.equipment
                        gymName = p.chain
                        Haptic.tap()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: p.id == "home" ? "house.fill" : "building.2.fill")
                                .font(.title2)
                                .foregroundStyle(preset.id == p.id ? Color.black : JarvisPalette.cyan)
                                .frame(width: 48, height: 48)
                                .background(Circle().fill(preset.id == p.id ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p.chain).font(.headline).foregroundStyle(.white)
                                Text(p.tagline).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .glass(cornerRadius: 18, tint: preset.id == p.id ? JarvisPalette.cyan : .white.opacity(0.3))
                    }
                    .buttonStyle(.plain)
                }
                TextField("Nom de ta salle (ex. Fitness Park Mérignac)", text: $gymName)
                    .padding(14)
                    .glass(cornerRadius: 14)
                HUDLabel("Matériel disponible")
                Text("Liste type d'un club \(preset.chain). Décoche ce qui manque dans le tien.")
                    .font(.footnote).foregroundStyle(.secondary)
                GymEquipmentEditor(equipment: $equipment)
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) { next { step = 3 } }
    }

    private var plan: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header("Ton plan", "Haut du corps 3 fois par semaine, jambes en option.")
                Card {
                    Stepper(value: $weekly, in: 2...6) {
                        VStack(alignment: .leading) {
                            Text("\(weekly) séances par semaine").font(.headline)
                            Text("Rotation A → B → C").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Divider().overlay(JarvisPalette.cyan.opacity(0.2))
                    Toggle(isOn: $legs) {
                        VStack(alignment: .leading) {
                            Text("Séance jambes optionnelle").font(.headline)
                            Text("Ne compte pas dans tes séances de la semaine").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                HUDLabel("Muscles prioritaires")
                chips(MuscleGroup.allCases.filter(\.isUpper), selected: { priorities.contains($0) }, label: \.label) { m in
                    if priorities.contains(m) { priorities.remove(m) } else { priorities.insert(m) }
                }
                Card {
                    HStack {
                        Text("Séries générées à").font(.headline)
                        Spacer()
                        Text("\(Int((percent * 100).rounded())) %").mono(22, .bold).foregroundStyle(JarvisPalette.cyan)
                    }
                    Slider(value: $percent, in: 0.5...0.95, step: 0.05)
                    Text("Le bouton « % » d'un exercice calcule la charge à ce pourcentage de ton 1RM, avec les bonnes répétitions (65 % → environ 12 reps).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Card {
                    Toggle(isOn: $health) {
                        VStack(alignment: .leading) {
                            Text("App Santé & Apple Watch").font(.headline)
                            Text("Séances, poids et fréquence cardiaque").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Générer mon programme") { generate() }
                .buttonStyle(.neon)
                .padding(24)
        }
    }

    private var boot: some View {
        VStack(spacing: 30) {
            Spacer()
            ArcReactor(done: min(3, bootLine), target: 3, size: 220)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(0..<bootText.count, id: \.self) { i in
                    HStack(spacing: 10) {
                        Image(systemName: i < bootLine ? "checkmark.circle.fill" : "circle.dotted")
                            .foregroundStyle(i < bootLine ? JarvisPalette.green : JarvisPalette.cyan.opacity(0.4))
                        Text(bootText[i]).mono(15, .medium).foregroundStyle(i < bootLine ? .white : .secondary)
                    }
                    .opacity(i <= bootLine ? 1 : 0.3)
                }
            }
            Spacer()
        }
        .padding(24)
    }

    // MARK: Helpers

    private func header(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).hud(32, .heavy).foregroundStyle(.white)
            Text(sub).foregroundStyle(.secondary)
        }
    }

    private func next(_ action: @escaping () -> Void) -> some View {
        Button("Continuer", action: action).buttonStyle(.neon).padding(24)
    }

    private func chips<T: Hashable>(_ items: [T], selected: @escaping (T) -> Bool, label: KeyPath<T, String>, tap: @escaping (T) -> Void) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { item in
                let on = selected(item)
                Button {
                    tap(item)
                    Haptic.tap()
                } label: {
                    Text(item[keyPath: label])
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .foregroundStyle(on ? Color.black : .white)
                        .background(Capsule().fill(on ? JarvisPalette.cyan : Color.white.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(JarvisPalette.cyan.opacity(on ? 0 : 0.35)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func generate() {
        let p = Profile()
        p.name = name.trimmingCharacters(in: .whitespaces)
        p.goalRaw = goal.rawValue
        p.levelRaw = level.rawValue
        p.weeklyTarget = weekly
        p.includeLegs = legs
        p.priorities = priorities.map(\.rawValue)
        p.defaultPercent = percent
        p.healthEnabled = health
        let g = Gym(name: gymName.isEmpty ? preset.chain : gymName, chain: preset.chain, equipment: equipment)
        p.activeGymID = g.id
        context.insert(g)
        context.insert(p)
        ProgramFactory.install(context: context, profile: p, gym: g)
        step = 4
        Task {
            if health { _ = await HealthService.shared.requestAuthorization() }
            for i in 1...bootText.count {
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation { bootLine = i }
                Haptic.tap()
            }
            try? await Task.sleep(for: .milliseconds(500))
            p.onboarded = true
            try? context.save()
        }
    }
}

/// Equipment toggles grouped by section.
struct GymEquipmentEditor: View {
    @Binding var equipment: Set<Equipment>

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(EquipmentSection.allCases) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.rawValue).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 8) {
                        ForEach(section.items) { e in
                            let on = equipment.contains(e)
                            Button {
                                if on { equipment.remove(e) } else { equipment.insert(e) }
                                Haptic.tap()
                            } label: {
                                Label(e.label, systemImage: on ? "checkmark" : "plus")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(on ? JarvisPalette.cyan : .secondary)
                                    .background(Capsule().fill(on ? JarvisPalette.cyan.opacity(0.14) : Color.white.opacity(0.04)))
                                    .overlay(Capsule().strokeBorder(on ? JarvisPalette.cyan.opacity(0.6) : Color.white.opacity(0.1)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

/// Wrapping row layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > width && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
    }
}
