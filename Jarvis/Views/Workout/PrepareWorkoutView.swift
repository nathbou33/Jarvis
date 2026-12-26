import SwiftUI
import SwiftData

enum CrewMode: String, CaseIterable, Identifiable {
    case solo, samePhone, twoPhones
    var id: String { rawValue }
    var label: String {
        switch self {
        case .solo: "Solo"
        case .samePhone: "Amis · ce téléphone"
        case .twoPhones: "Amis · 2 iPhone"
        }
    }
    var symbol: String {
        switch self {
        case .solo: "person.fill"
        case .samePhone: "person.2.fill"
        case .twoPhones: "iphone.radiowaves.left.and.right"
        }
    }
}

/// What is being prepared: a session of the program, or one built from the body parts picked.
struct WorkoutSource: Identifiable {
    let id: String
    let templateID: UUID?
    let name: String
    let subtitle: String
    let symbol: String
    let isOptional: Bool
    let exercises: [PlannedExercise]
    /// Empty for a session of the program; else the exercises are chosen from these.
    let parts: Set<BodyPart>

    init(_ t: WorkoutTemplate) {
        id = t.id.uuidString
        templateID = t.id
        name = t.name
        subtitle = t.subtitle
        symbol = t.symbol
        isOptional = t.isOptional
        exercises = t.exercises
        parts = []
    }

    init(parts: Set<BodyPart>) {
        id = BodyPart.raw(parts)
        templateID = nil
        name = MuscleSession.name(parts)
        subtitle = MuscleSession.subtitle(parts)
        symbol = "wand.and.stars"
        isOptional = false
        exercises = []
        self.parts = parts
    }
}

/// Before a workout: how long, with whom. Jarvis fits the exercises to the time, rests included.
struct PrepareWorkoutView: View {
    let source: WorkoutSource
    /// Raised by "Autre proposition": other exercises for the same muscles.
    @State private var variant = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(WorkoutEngine.self) private var engine
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @Query(sort: \Friend.createdAt) private var friends: [Friend]
    @AppStorage(Prefs.minutesKey) private var minutes = 60
    /// "deadline": the user says when they have to leave; "duration": a number of minutes.
    @AppStorage(Prefs.planModeKey) private var planMode = "deadline"
    @AppStorage(Prefs.changeMinutesKey) private var changeMinutes = 0
    /// Set by the gym arrival detection when it saw you come in, else now.
    @State private var arrival = GymArrival.recentArrival ?? Date()
    @State private var leaveAt = PrepareWorkoutView.defaultLeaveAt()
    @AppStorage(Prefs.warmupsKey) private var warmups = true
    @AppStorage(Prefs.countKey) private var exerciseCount = 0
    @State private var mode: CrewMode = .solo
    @State private var selectedFriends: Set<UUID> = []
    @State private var showFriends = false
    @State private var inviting: String?
    @AppStorage(Prefs.absKey) private var abs = true
    @State private var cardioOn: Bool
    @State private var cardioMachine: Equipment
    @State private var cardioKind: CardioKind
    @State private var cardioMinutes: Int
    @State private var cardioPlacement: CardioPlacement

    /// The leave time used last time if it is still ahead today, else in one hour.
    static func defaultLeaveAt() -> Date {
        let cal = Calendar.current
        let now = Date()
        if let saved = UserDefaults.standard.object(forKey: Prefs.leaveAtKey) as? Int,
           let d = cal.date(bySettingHour: saved / 60, minute: saved % 60, second: 0, of: now), d.timeIntervalSince(now) >= 25 * 60 {
            return d
        }
        let t = now.addingTimeInterval(3600)
        let m = cal.component(.minute, from: t)
        return cal.date(byAdding: .minute, value: (5 - m % 5) % 5, to: t) ?? t
    }

    private var isDeadline: Bool { planMode == "deadline" }

    /// When the workout has to be over (time to get changed taken off).
    private var endBy: Date { leaveAt.addingTimeInterval(-Double(changeMinutes) * 60) }

    /// Minutes Jarvis fills: until the leave time, counted from the arrival (or from now if it's later).
    private var effectiveMinutes: Int {
        guard isDeadline else { return minutes }
        let from = max(arrival, Date())
        return max(15, Int(endBy.timeIntervalSince(from) / 60))
    }

    init(template: WorkoutTemplate) { self.init(source: WorkoutSource(template)) }

    init(source: WorkoutSource) {
        self.source = source
        let d = UserDefaults.standard
        let placement = CardioPlacement(rawValue: d.string(forKey: Prefs.cardioPlacementKey) ?? "") ?? .end
        _cardioOn = State(initialValue: CardioMode(rawValue: d.string(forKey: Prefs.cardioModeKey) ?? "") == .inSession)
        _cardioMachine = State(initialValue: Equipment(rawValue: d.string(forKey: Prefs.cardioMachineKey) ?? "") ?? .treadmill)
        _cardioKind = State(initialValue: CardioKind(rawValue: d.string(forKey: Prefs.cardioProtocolKey) ?? "") ?? (placement == .start ? .warmup : .liss))
        _cardioMinutes = State(initialValue: d.object(forKey: Prefs.cardioMinutesKey) as? Int ?? 10)
        _cardioPlacement = State(initialValue: placement)
    }
    private let link = CrewLink.shared

    private let presets = [30, 45, 60, 75, 90, 120]

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    private var people: Int { mode == .samePhone ? 1 + selectedFriends.count : 1 }

    private var hasCore: Bool { source.exercises.contains { $0.def?.muscle.isCore == true } }

    private var cardioMachines: [Equipment] { CardioLibrary.machines.filter { equipment.contains($0) } }

    private var cardioBlock: CardioBlock? {
        guard cardioOn else { return nil }
        let machine = cardioMachines.contains(cardioMachine) ? cardioMachine : (cardioMachines.first ?? cardioMachine)
        let kind = CardioLibrary.kinds(for: machine).contains(cardioKind) ? cardioKind : .liss
        return CardioLibrary.block(machine: machine, kind: kind, minutes: cardioMinutes, placement: cardioPlacement)
    }

    private var plan: SessionPlanner.Plan {
        let strengthMinutes = max(10, effectiveMinutes - (cardioOn ? cardioMinutes : 0))
        let count = exerciseCount > 0 ? exerciseCount : nil
        var base = source.exercises
        if !source.parts.isEmpty {
            base = MuscleSession.build(source.parts, minutes: strengthMinutes, equipment: equipment,
                                       warmups: warmups, people: people, variant: variant, count: count)
        } else if abs && !hasCore {
            base += SessionPlanner.core(equipment: equipment, excluding: Set(base.map(\.exerciseID)))
        }
        var p = SessionPlanner.fit(base, minutes: strengthMinutes, equipment: equipment,
                                   priorities: profiles.first?.priorityGroups ?? [], warmups: warmups, people: people,
                                   addExercises: source.parts.isEmpty, count: count)
        if !source.parts.isEmpty {
            let missing = MuscleSession.missing(source.parts, in: p.exercises)
            if !missing.isEmpty { p.notes.append("Pas de place pour : \(missing.map(\.label).joined(separator: ", ")).") }
        }
        if cardioOn { p.minutes += cardioMinutes }
        return p
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    durationPicker
                    cardioPicker
                    crewPicker
                    planList
                }
                .padding(20)
                .padding(.bottom, 90)
            }
            .background(JarvisBackground())
            .safeAreaInset(edge: .bottom) { startBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
            .sheet(isPresented: $showFriends) { FriendsView() }
            .onChange(of: mode) {
                if mode == .twoPhones { link.start(name: profiles.first?.name ?? "") }
            }
            .onChange(of: link.connected) {
                // The friend accepted: start on this phone too.
                if let name = inviting, link.connected.contains(name) { launch(remote: [name]) }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: source.symbol).font(.title).foregroundStyle(JarvisPalette.cyan).glow()
                .frame(width: 56, height: 56)
                .background(Circle().fill(JarvisPalette.cyan.opacity(0.1)))
            VStack(alignment: .leading, spacing: 3) {
                Text(source.name).hud(26, .heavy).foregroundStyle(.white)
                Text(source.subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var durationPicker: some View {
        Card {
            Picker("Mode", selection: $planMode) {
                Text("Heure de départ").tag("deadline")
                Text("Durée").tag("duration")
            }
            .pickerStyle(.segmented)
            if isDeadline { deadlinePicker } else { minutesPicker }
            ExerciseCountPicker(count: $exerciseCount)
            Toggle("Séries d'échauffement auto", isOn: $warmups).tint(JarvisPalette.cyan).font(.subheadline)
            if !hasCore && source.parts.isEmpty {
                Toggle("Abdos en fin de séance", isOn: $abs).tint(JarvisPalette.cyan).font(.subheadline)
            }
        }
    }

    private var minutesPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HUDLabel("Durée de la séance")
                Spacer()
                Text("repos compris").font(.caption2).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(minutes)").mono(52, .heavy).foregroundStyle(.white).glow()
                Text("min").font(.title3).foregroundStyle(.secondary)
                Spacer()
                Stepper("", value: $minutes, in: 20...150, step: 5).labelsHidden()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { m in
                        Button { minutes = m; Haptic.tap() } label: {
                            Text(m >= 60 ? (m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60)") : "\(m) min")
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(minutes == m ? Color.black : JarvisPalette.cyan)
                                .background(Capsule().fill(minutes == m ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.1)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    /// "I arrived at 18:05, I must leave at 19:30": Jarvis fills the time in between.
    private var deadlinePicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Arrivé à la salle", selection: $arrival, displayedComponents: .hourAndMinute)
                .font(.subheadline)
            DatePicker("Je dois partir à", selection: $leaveAt, displayedComponents: .hourAndMinute)
                .font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([45, 60, 75, 90, 120], id: \.self) { m in
                        Button {
                            leaveAt = max(arrival, Date()).addingTimeInterval(Double(m + changeMinutes) * 60)
                            Haptic.tap()
                        } label: {
                            Text(m >= 60 ? (m % 60 == 0 ? "+\(m / 60) h" : "+\(m / 60) h \(m % 60)") : "+\(m) min")
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(JarvisPalette.cyan)
                                .background(Capsule().fill(JarvisPalette.cyan.opacity(0.1)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Stepper(changeMinutes == 0 ? "Pas de temps pour me changer" : "Garder \(changeMinutes) min pour me changer",
                    value: $changeMinutes, in: 0...30, step: 5)
                .font(.subheadline)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(effectiveMinutes)").mono(52, .heavy).foregroundStyle(.white).glow()
                VStack(alignment: .leading, spacing: 0) {
                    Text("min de séance").font(.subheadline).foregroundStyle(.secondary)
                    Text("fini avant \(endBy.formatted(date: .omitted, time: .shortened))").font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.cyan)
                }
            }
            if endBy.timeIntervalSince(max(arrival, Date())) < 15 * 60 {
                Label("Moins de 15 min : Titan prévoit une séance express de 15 min.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
            }
        }
    }

    private var cardioPicker: some View {
        Card(tint: JarvisPalette.red) {
            Toggle(isOn: $cardioOn.animation()) {
                HUDLabel("Cardio dans la séance", color: JarvisPalette.red)
            }
            .tint(JarvisPalette.red)
            if cardioOn {
                if cardioMachines.isEmpty {
                    Text("Aucune machine cardio cochée dans ta salle (Réglages › Ma salle).").font(.caption).foregroundStyle(.secondary)
                }
                Picker("Machine", selection: $cardioMachine) {
                    ForEach(cardioMachines.isEmpty ? CardioLibrary.machines : cardioMachines, id: \.self) { m in
                        Label(CardioLibrary.name(m), systemImage: m.symbol).tag(m)
                    }
                }
                Picker("Programme", selection: $cardioKind) {
                    ForEach(CardioLibrary.kinds(for: cardioMachine)) { k in Label(k.label, systemImage: k.symbol).tag(k) }
                }
                Stepper(value: $cardioMinutes, in: 5...60, step: 5) {
                    Text("Durée : \(cardioMinutes) min").font(.subheadline)
                }
                Picker("Moment", selection: $cardioPlacement) {
                    ForEach(CardioPlacement.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(cardioKind.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }

    private var crewPicker: some View {
        Card(tint: JarvisPalette.green) {
            HUDLabel("Avec qui ?", color: JarvisPalette.green)
            Picker("Mode", selection: $mode) {
                ForEach(CrewMode.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.segmented)
            switch mode {
            case .solo:
                Text("Séance classique, charges calculées sur tes séances et tes records.").font(.caption).foregroundStyle(.secondary)
            case .samePhone:
                Text("Chacun ses charges et ses records. Vous alternez les séries : le repos de l'un = la série de l'autre.")
                    .font(.caption).foregroundStyle(.secondary)
                FlowLayout(spacing: 8) {
                    ForEach(friends) { f in
                        let on = selectedFriends.contains(f.id)
                        Button {
                            if on { selectedFriends.remove(f.id) } else if selectedFriends.count < 3 { selectedFriends.insert(f.id) }
                            Haptic.tap()
                        } label: {
                            Label(f.name, systemImage: on ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .foregroundStyle(on ? Color.black : .white)
                                .background(Capsule().fill(on ? CrewColors.color(f.colorIndex) : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                    Button { showFriends = true } label: {
                        Label(friends.isEmpty ? "Ajouter un ami" : "Gérer", systemImage: "person.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(JarvisPalette.green)
                            .background(Capsule().strokeBorder(JarvisPalette.green.opacity(0.6)))
                    }
                    .buttonStyle(.plain)
                }
            case .twoPhones:
                Text("1. Ton ami ouvre Titan › Séance › « Rejoindre un ami » et garde l'écran ouvert.\n2. Son iPhone apparaît ici : touche « Inviter ».\n3. Il touche « Rejoindre ». Même séance, chacun ses charges, progression en direct, sans internet.")
                    .font(.caption).foregroundStyle(.secondary)
                if let problem = link.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(JarvisPalette.gold)
                }
                if link.nearby.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView().tint(JarvisPalette.green)
                        Text("Recherche d'iPhone à proximité…").font(.subheadline).foregroundStyle(JarvisPalette.green)
                    }
                    Text("Wi-Fi et Bluetooth allumés sur les deux iPhone (pas besoin d'être connecté à un réseau). Ton iPhone s'appelle « \(CrewLink.displayName(for: profiles.first?.name ?? "")) » pour ton ami.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(link.nearby, id: \.self) { peer in
                    Button { invite(peer) } label: {
                        HStack {
                            Image(systemName: "iphone").foregroundStyle(JarvisPalette.green)
                            Text(peer).foregroundStyle(.white)
                            Spacer()
                            switch link.states[peer] {
                            case .inviting?, .connecting?:
                                ProgressView().tint(JarvisPalette.green)
                                Text("Attends sa réponse…").font(.caption).foregroundStyle(.secondary)
                            case .connected?:
                                Label("Connecté", systemImage: "checkmark.circle.fill").font(.caption.weight(.bold)).foregroundStyle(JarvisPalette.green)
                            case .declined?, .lost?:
                                Text("Pas de réponse · Réessayer").font(.caption.weight(.bold)).foregroundStyle(JarvisPalette.gold)
                            case nil:
                                Text("Inviter").font(.subheadline.weight(.bold)).foregroundStyle(JarvisPalette.green)
                            }
                        }
                        .padding(12)
                        .glass(cornerRadius: 14, tint: JarvisPalette.green)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var planList: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: source.parts.isEmpty ? "Programme ajusté" : "Ta séance", trailing: "≈ \(p.minutes) min")
            if !source.parts.isEmpty {
                Button { variant += 1; Haptic.tap() } label: {
                    Label("Autre proposition d'exercices", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
                }
                .buttonStyle(.neon(JarvisPalette.gold, filled: false))
            }
            if !p.removed.isEmpty {
                let why = exerciseCount > 0 ? "faire \(exerciseCount) exercices" : "tenir \(effectiveMinutes) min"
                Label("Retiré pour \(why) : \(p.removed.joined(separator: ", "))", systemImage: "minus.circle")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            if let c = cardioBlock {
                Label("\(c.placement == .start ? "Début" : "Fin") : \(c.minutes) min de \(CardioLibrary.name(c.machine).lowercased()) · \(c.kind.label)", systemImage: c.machine.symbol)
                    .font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.red)
            }
            ForEach(p.notes, id: \.self) { n in
                Label(n, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(p.exercises.enumerated()), id: \.element.id) { i, e in
                let warm = warmups ? SessionPlanner.warmupCount(at: i, in: p.exercises) : 0
                HStack(spacing: 12) {
                    Text("\(i + 1)").mono(15, .bold).foregroundStyle(JarvisPalette.cyan).frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(e.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            if p.added.contains(e.id) {
                                Text("AJOUTÉ").font(.system(size: 9, weight: .heavy)).foregroundStyle(.black)
                                    .padding(.horizontal, 5).padding(.vertical, 2).background(Capsule().fill(JarvisPalette.green))
                            }
                        }
                        Text("\(warm > 0 ? "\(warm) écha. + " : "")\(e.sets) × \(e.repMin)-\(e.repMax) · repos \(Fmt.clock(TimeInterval(e.rest)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int((SessionPlanner.seconds(e, warmups: warm, people: people) / 60).rounded())) min").mono(12).foregroundStyle(.secondary)
                }
                .padding(12)
                .glass(cornerRadius: 14, tint: p.added.contains(e.id) ? JarvisPalette.green : JarvisPalette.cyan)
            }
        }
    }

    /// With a chosen number of exercises the session can be longer than asked: say when it really ends.
    private var startTitle: String {
        let minutes = plan.minutes
        if isDeadline && minutes <= effectiveMinutes + 5 {
            return "Lancer · fini avant \(endBy.formatted(date: .omitted, time: .shortened))"
        }
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        return "Lancer · fin vers \(end.formatted(date: .omitted, time: .shortened))"
    }

    private var startBar: some View {
        VStack(spacing: 6) {
            if mode != .twoPhones {
                Button {
                    launch(remote: [])
                } label: {
                    Label(startTitle, systemImage: "play.fill")
                }
                .buttonStyle(.neon)
                .disabled(mode == .samePhone && selectedFriends.isEmpty)
            } else {
                Text("Choisis l'iPhone de ton ami ci-dessus.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    // MARK: Actions

    private func invite(_ peer: String) {
        let p = plan
        inviting = peer
        link.invite(peer, plan: CrewPlan(hostName: profiles.first?.name ?? "Ton ami", workoutName: source.name,
                                         isOptional: source.isOptional, exercises: p.exercises, targetMinutes: effectiveMinutes))
    }

    private func launch(remote: [String]) {
        let chosen = mode == .samePhone ? friends.filter { selectedFriends.contains($0.id) } : []
        engine.start(name: source.name, templateID: source.templateID, isOptional: source.isOptional, plan: plan.exercises,
                     targetMinutes: effectiveMinutes, friends: chosen, sessions: sessions, records: records, profile: profiles.first,
                     remotePartners: remote, cardio: cardioBlock.map { [$0] } ?? [], deadline: isDeadline ? endBy : nil)
        if isDeadline {
            let c = Calendar.current.dateComponents([.hour, .minute], from: leaveAt)
            UserDefaults.standard.set((c.hour ?? 0) * 60 + (c.minute ?? 0), forKey: Prefs.leaveAtKey)
        }
        if remote.isEmpty && mode != .twoPhones { link.stop() }
        dismiss()
    }
}

/// Colours of the crew members (index 0 = the user).
enum CrewColors {
    static let all: [Color] = [JarvisPalette.cyan, JarvisPalette.gold, JarvisPalette.green, Color(red: 0.75, green: 0.5, blue: 1), JarvisPalette.red, Color(red: 1, green: 0.55, blue: 0.85)]
    static func color(_ i: Int) -> Color { all[((i % all.count) + all.count) % all.count] }
}
