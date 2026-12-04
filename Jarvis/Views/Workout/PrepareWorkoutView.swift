import SwiftUI
import SwiftData
import MultipeerConnectivity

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

/// Before a workout: how long, with whom. Jarvis fits the exercises to the time, rests included.
struct PrepareWorkoutView: View {
    let template: WorkoutTemplate
    @Environment(\.dismiss) private var dismiss
    @Environment(WorkoutEngine.self) private var engine
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @Query(sort: \Friend.createdAt) private var friends: [Friend]
    @AppStorage(Prefs.minutesKey) private var minutes = 60
    @AppStorage(Prefs.warmupsKey) private var warmups = true
    @State private var mode: CrewMode = .solo
    @State private var selectedFriends: Set<UUID> = []
    @State private var showFriends = false
    @State private var inviting: String?
    private let link = CrewLink.shared

    private let presets = [30, 45, 60, 75, 90, 120]

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    private var people: Int { mode == .samePhone ? 1 + selectedFriends.count : 1 }

    private var plan: SessionPlanner.Plan {
        SessionPlanner.fit(template.exercises, minutes: minutes, equipment: equipment,
                           priorities: profiles.first?.priorityGroups ?? [], warmups: warmups, people: people)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    durationPicker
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
            Image(systemName: template.symbol).font(.title).foregroundStyle(JarvisPalette.cyan).glow()
                .frame(width: 56, height: 56)
                .background(Circle().fill(JarvisPalette.cyan.opacity(0.1)))
            VStack(alignment: .leading, spacing: 3) {
                Text(template.name).hud(26, .heavy).foregroundStyle(.white)
                Text(template.subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var durationPicker: some View {
        Card {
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
            Toggle("Séries d'échauffement auto", isOn: $warmups).tint(JarvisPalette.cyan).font(.subheadline)
        }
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
                Text("Ton ami ouvre Jarvis › Séance › « Rejoindre un ami ». Vos iPhone se connectent sans internet : même séance, chacun ses charges, progression en direct.")
                    .font(.caption).foregroundStyle(.secondary)
                if link.nearby.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView().tint(JarvisPalette.green)
                        Text("Recherche d'iPhone à proximité…").font(.subheadline).foregroundStyle(JarvisPalette.green)
                    }
                }
                ForEach(link.nearby, id: \.self) { peer in
                    Button { invite(peer) } label: {
                        HStack {
                            Image(systemName: "iphone").foregroundStyle(JarvisPalette.green)
                            Text(peer.displayName).foregroundStyle(.white)
                            Spacer()
                            if inviting == peer.displayName {
                                ProgressView().tint(JarvisPalette.green)
                                Text("En attente…").font(.caption).foregroundStyle(.secondary)
                            } else {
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
            SectionTitle(title: "Programme ajusté", trailing: "≈ \(p.minutes) min")
            if !p.removed.isEmpty {
                Label("Retiré pour tenir \(minutes) min : \(p.removed.joined(separator: ", "))", systemImage: "minus.circle")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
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

    private var startBar: some View {
        VStack(spacing: 6) {
            if mode != .twoPhones {
                Button {
                    launch(remote: [])
                } label: {
                    Label("Lancer · fin vers \(Date().addingTimeInterval(Double(plan.minutes) * 60).formatted(date: .omitted, time: .shortened))", systemImage: "play.fill")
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

    private func invite(_ peer: MCPeerID) {
        let p = plan
        inviting = peer.displayName
        link.invite(peer, plan: CrewPlan(hostName: profiles.first?.name ?? "Ton ami", workoutName: template.name,
                                         isOptional: template.isOptional, exercises: p.exercises, targetMinutes: minutes))
    }

    private func launch(remote: [String]) {
        let chosen = mode == .samePhone ? friends.filter { selectedFriends.contains($0.id) } : []
        engine.start(name: template.name, templateID: template.id, isOptional: template.isOptional, plan: plan.exercises,
                     targetMinutes: minutes, friends: chosen, sessions: sessions, records: records, profile: profiles.first,
                     remotePartners: remote)
        if remote.isEmpty && mode != .twoPhones { link.stop() }
        dismiss()
    }
}

/// Colours of the crew members (index 0 = the user).
enum CrewColors {
    static let all: [Color] = [JarvisPalette.cyan, JarvisPalette.gold, JarvisPalette.green, Color(red: 0.75, green: 0.5, blue: 1), JarvisPalette.red, Color(red: 1, green: 0.55, blue: 0.85)]
    static func color(_ i: Int) -> Color { all[((i % all.count) + all.count) % all.count] }
}
