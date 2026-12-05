import SwiftUI
import SwiftData

/// A cardio block during the workout: chrono by phases, what to set on the machine, distance and calories at the end.
struct CardioCard: View {
    let block: CardioBlock
    @Environment(WorkoutEngine.self) private var engine
    @State private var distanceText = ""
    @State private var kcalText = ""
    @State private var showPhases = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: block.machine.symbol)
                    .font(.title2).foregroundStyle(JarvisPalette.red)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(JarvisPalette.red.opacity(0.12)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(CardioLibrary.name(block.machine)).font(.title3.weight(.bold)).fontWidth(.expanded).foregroundStyle(.white)
                    Text("\(block.kind.label) · \(block.minutes) min · \(block.placement == .start ? "échauffement" : "finisher")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if block.done {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(JarvisPalette.green)
                }
                Menu {
                    Button { showPhases.toggle() } label: { Label("Voir le programme", systemImage: "list.bullet") }
                    Button(role: .destructive) { engine.removeCardio(block.id) } label: { Label("Retirer le cardio", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title2).foregroundStyle(JarvisPalette.red).frame(width: 44, height: 44)
                }
            }

            if block.done {
                doneView
            } else {
                TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                    live(at: ctx.date)
                }
            }

            if showPhases {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(block.phases.enumerated()), id: \.offset) { _, p in
                        HStack {
                            Circle().fill(p.hard ? JarvisPalette.red : JarvisPalette.cyan).frame(width: 6, height: 6)
                            Text(p.label).font(.caption).foregroundStyle(.white)
                            Spacer()
                            Text(Fmt.clock(TimeInterval(p.seconds))).mono(12).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(16)
        .glass(cornerRadius: 22, tint: block.done ? JarvisPalette.green : JarvisPalette.red)
        .onAppear {
            distanceText = block.distance.map { Num.text($0) } ?? ""
            kcalText = block.kcal.map { String(Int($0)) } ?? ""
        }
    }

    @ViewBuilder private func live(at date: Date) -> some View {
        let elapsed = block.elapsed(at: date)
        let current = block.phase(at: date)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 6)
                    Circle().trim(from: 0, to: block.total > 0 ? elapsed / block.total : 0)
                        .stroke(JarvisPalette.red, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(Fmt.clock(block.total - elapsed)).mono(15, .bold).foregroundStyle(.white)
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 3) {
                    if let c = current {
                        Text(c.phase.label.uppercased())
                            .font(.caption.weight(.heavy)).fontWidth(.expanded)
                            .foregroundStyle(c.phase.hard ? JarvisPalette.red : JarvisPalette.cyan)
                        Text(Fmt.clock(c.left)).mono(34, .heavy).foregroundStyle(.white)
                        Text(c.phase.target).font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
                    } else {
                        Text("Terminé !").font(.headline).foregroundStyle(JarvisPalette.green)
                    }
                }
            }
            if let c = current, let next = block.phases[safe: c.index + 1] {
                Text("Ensuite : \(next.label) · \(next.target)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(spacing: 10) {
                if block.isRunning {
                    Button { engine.pauseCardio(block.id) } label: { Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.neon(JarvisPalette.gold, filled: false))
                } else {
                    Button { engine.startCardio(block.id) } label: {
                        Label(elapsed > 0 ? "Reprendre" : "Démarrer", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.neon(JarvisPalette.red))
                }
                Button { engine.finishCardio(block.id) } label: { Label("Terminer", systemImage: "checkmark").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.green, filled: false))
                    .disabled(elapsed < 30)
            }
        }
    }

    private var doneView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Fmt.clock(block.elapsed())) de cardio").font(.subheadline.weight(.semibold)).foregroundStyle(JarvisPalette.green)
            HStack(spacing: 10) {
                field($distanceText, "Distance (km)", .decimalPad)
                field($kcalText, "kcal (machine)", .numberPad)
            }
            Text("Facultatif : recopie ce qu'affiche la machine.").font(.caption2).foregroundStyle(.secondary)
        }
        .onChange(of: distanceText) { save() }
        .onChange(of: kcalText) { save() }
    }

    private func save() {
        engine.setCardioDetails(block.id, distance: Num.double(distanceText), kcal: Num.double(kcalText))
    }

    private func field(_ text: Binding<String>, _ placeholder: String, _ kb: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(kb)
            .multilineTextAlignment(.center)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }
}

/// A cardio-only session: machine, programme, duration.
struct CardioSessionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WorkoutEngine.self) private var engine
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @State private var machine: Equipment = .treadmill
    @State private var kind: CardioKind = .liss
    @State private var minutes = 30
    @AppStorage(Prefs.absKey) private var abs = true
    @State private var addAbs = false

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    private var machines: [Equipment] {
        let mine = CardioLibrary.machines.filter { equipment.contains($0) }
        return mine.isEmpty ? CardioLibrary.machines : mine
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Séance cardio").hud(28, .heavy).foregroundStyle(.white)
                    Card(tint: JarvisPalette.red) {
                        HUDLabel("Machine", color: JarvisPalette.red)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                            ForEach(machines, id: \.self) { m in
                                Button { machine = m; Haptic.tap() } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: m.symbol).font(.title2)
                                        Text(CardioLibrary.name(m)).font(.caption.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
                                    }
                                    .foregroundStyle(machine == m ? Color.black : .white)
                                    .frame(maxWidth: .infinity, minHeight: 78)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(machine == m ? JarvisPalette.red : Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Card(tint: JarvisPalette.red) {
                        HUDLabel("Programme", color: JarvisPalette.red)
                        ForEach(CardioLibrary.kinds(for: machine).filter { $0 != .warmup }) { k in
                            Button { kind = k; Haptic.tap() } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: k.symbol).foregroundStyle(kind == k ? JarvisPalette.red : .secondary).frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(k.label).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                        Text(k.detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                    if kind == k { Image(systemName: "checkmark.circle.fill").foregroundStyle(JarvisPalette.red) }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Card(tint: JarvisPalette.red) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(minutes)").mono(48, .heavy).foregroundStyle(.white)
                            Text("min").foregroundStyle(.secondary)
                            Spacer()
                            Stepper("", value: $minutes, in: 10...90, step: 5).labelsHidden()
                        }
                        let s = CardioLibrary.settings(machine)
                        Text("Facile : \(s.easy)\nMoyen : \(s.medium)\nFort : \(s.hard)").font(.caption).foregroundStyle(.secondary)
                        Toggle("Ajouter des abdos après", isOn: $addAbs).tint(JarvisPalette.red).font(.subheadline)
                    }
                }
                .padding(20)
                .padding(.bottom, 80)
            }
            .background(JarvisBackground())
            .safeAreaInset(edge: .bottom) {
                Button {
                    start()
                } label: {
                    Label("Lancer \(minutes) min de cardio", systemImage: "play.fill")
                }
                .buttonStyle(.neon(JarvisPalette.red))
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
            .onAppear {
                let saved = Equipment(rawValue: UserDefaults.standard.string(forKey: Prefs.cardioMachineKey) ?? "")
                machine = saved.flatMap { machines.contains($0) ? $0 : nil } ?? machines.first ?? .treadmill
                addAbs = abs
            }
            .onChange(of: machine) {
                if !CardioLibrary.kinds(for: machine).contains(kind) { kind = .liss }
            }
        }
    }

    private func start() {
        let block = CardioLibrary.block(machine: machine, kind: kind, minutes: minutes, placement: .start)
        let core = addAbs ? SessionPlanner.core(equipment: equipment, excluding: []) : []
        engine.start(name: "Cardio · \(CardioLibrary.name(machine))", templateID: nil, isOptional: true, plan: core,
                     targetMinutes: minutes + (core.isEmpty ? 0 : SessionPlanner.minutes(core, warmups: false)),
                     friends: [], sessions: sessions, records: records, profile: profiles.first, cardio: [block])
        dismiss()
    }
}
