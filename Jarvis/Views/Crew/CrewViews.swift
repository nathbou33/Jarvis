import SwiftUI
import SwiftData

// MARK: - Friends (same phone)

struct FriendsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Friend.createdAt) private var friends: [Friend]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Prénom de ton ami", text: $newName)
                            .submitLabel(.done)
                            .onSubmit(add)
                        Button("Ajouter", action: add).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } footer: {
                    Text("Tes amis s'entraînent sur ton téléphone avec leurs propres charges, records et progression.")
                }
                Section("Mes partenaires") {
                    if friends.isEmpty { Text("Aucun ami pour l'instant.").foregroundStyle(.secondary) }
                    ForEach(friends) { f in
                        NavigationLink { FriendDetailView(friend: f) } label: {
                            HStack(spacing: 12) {
                                Circle().fill(CrewColors.color(f.colorIndex)).frame(width: 30, height: 30)
                                    .overlay(Text(String(f.name.prefix(1)).uppercased()).font(.subheadline.bold()).foregroundStyle(.black))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.name)
                                    let count = sessions.filter { $0.crew.contains { $0.friendID == f.id } }.count
                                    Text("\(count) séance\(count > 1 ? "s" : "") ensemble · \(f.records.count) max saisi\(f.records.count > 1 ? "s" : "")")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .onDelete { idx in
                        idx.map { friends[$0] }.forEach { context.delete($0) }
                        try? context.save()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Amis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        context.insert(Friend(name: name, colorIndex: friends.count % (CrewColors.all.count - 1) + 1))
        try? context.save()
        newName = ""
        Haptic.success()
    }
}

struct FriendDetailView: View {
    @Bindable var friend: Friend
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @State private var showPicker = false
    @State private var pending: ExerciseDef?
    @State private var weight = ""
    @State private var reps = "1"

    private let mainLifts = ["bench", "inclineBench", "ohp", "pullUp", "barbellRow", "squat", "deadlift"]

    var body: some View {
        Form {
            Section("Prénom") {
                TextField("Prénom", text: $friend.name)
                Picker("Couleur", selection: $friend.colorIndex) {
                    ForEach(1..<CrewColors.all.count, id: \.self) { i in
                        Label("Couleur \(i)", systemImage: "circle.fill").foregroundStyle(CrewColors.color(i)).tag(i)
                    }
                }
            }
            Section {
                ForEach(friend.records) { r in
                    HStack {
                        Text(ExerciseLibrary.def(r.exerciseID)?.name ?? r.exerciseID)
                        Spacer()
                        Text("\(Fmt.kg(r.weight)) × \(r.reps)").mono(14, .bold)
                    }
                }
                .onDelete { friend.records.remove(atOffsets: $0) }
                if let p = pending {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(p.name).font(.headline)
                        HStack {
                            TextField("kg", text: $weight).keyboardType(.decimalPad).frame(width: 70)
                            Text("×")
                            TextField("reps", text: $reps).keyboardType(.numberPad).frame(width: 50)
                            Spacer()
                            Button("Enregistrer") {
                                if let w = Num.double(weight), let r = Int(reps), r > 0 {
                                    friend.records.append(FriendRecord(exerciseID: p.id, weight: w, reps: r, date: .now))
                                }
                                pending = nil; weight = ""; reps = "1"
                            }
                        }
                    }
                }
                Button { showPicker = true } label: { Label("Ajouter un max", systemImage: "plus") }
            } header: {
                Text("Ses maxs")
            } footer: {
                Text("Facultatif : avec ses maxs, Titan calcule ses charges dès la première séance (ex. 80 kg × 5 au développé couché).")
            }
            Section("Historique ensemble") {
                let shared = sessions.filter { $0.crew.contains { $0.friendID == friend.id } }
                if shared.isEmpty { Text("Pas encore de séance ensemble.").foregroundStyle(.secondary) }
                ForEach(shared.prefix(20)) { s in
                    let log = s.crew.first { $0.friendID == friend.id }
                    HStack {
                        VStack(alignment: .leading) {
                            Text(s.name)
                            Text(s.date.dayLabel).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(log?.volume ?? 0)) kg vs \(Int(s.volume)) kg").mono(13).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(JarvisBackground())
        .navigationTitle(friend.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPicker) {
            ExercisePicker(title: "Exercice") { pending = $0 }
        }
        .onAppear {
            if friend.records.isEmpty && pending == nil { pending = ExerciseLibrary.def(mainLifts[0]) }
        }
    }
}

// MARK: - Two iPhones: join a friend's workout

struct CrewJoinView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WorkoutEngine.self) private var engine
    @Query private var profiles: [Profile]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    private let link = CrewLink.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Spacer()
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().stroke(JarvisPalette.green.opacity(0.5 - Double(i) * 0.15), lineWidth: 2)
                            .frame(width: 90 + CGFloat(i) * 50, height: 90 + CGFloat(i) * 50)
                    }
                    Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 40)).foregroundStyle(JarvisPalette.green).glow(JarvisPalette.green)
                }
                Text("Visible par tes amis").hud(22).foregroundStyle(.white)
                Text("Garde cet écran ouvert. Sur l'iPhone de ton ami : Séance › choisis la séance › « Amis · 2 iPhone » › il touche « \(link.myName) ».")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if let problem = link.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(JarvisPalette.gold)
                } else if !link.nearby.isEmpty {
                    Text("Titan trouvé à côté : \(link.nearby.joined(separator: ", ")). Attends son invitation…")
                        .font(.caption).foregroundStyle(JarvisPalette.green).multilineTextAlignment(.center)
                }
                if let inv = link.invitation {
                    Card(tint: JarvisPalette.green) {
                        HUDLabel("Invitation", color: JarvisPalette.green)
                        Text("\(inv.from) t'invite : \(inv.plan.workoutName)").font(.headline).foregroundStyle(.white)
                        Text("\(inv.plan.exercises.count) exercices · \(inv.plan.targetMinutes.map { "\($0) min" } ?? "")")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(inv.plan.exercises.map(\.name).joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                        HStack {
                            Button("Refuser") { inv.respond(false) }.buttonStyle(.neon(JarvisPalette.red, filled: false))
                            Button("Rejoindre") { accept(inv) }.buttonStyle(.neon(JarvisPalette.green))
                        }
                    }
                }
                Spacer()
            }
            .padding(24)
            .background(JarvisBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") {
                        if engine.active == nil { link.stop() }
                        dismiss()
                    }
                }
            }
            .onAppear { link.start(name: profiles.first?.name ?? "") }
        }
    }

    private func accept(_ inv: CrewLink.Invitation) {
        let plan = inv.plan
        inv.respond(true)
        engine.start(name: plan.workoutName, templateID: nil, isOptional: plan.isOptional, plan: plan.exercises, targetMinutes: plan.targetMinutes,
                     friends: [], sessions: sessions, records: records, profile: profiles.first, remotePartners: [inv.from])
        dismiss()
    }
}

// MARK: - Live panel during a two-phone workout

struct CrewLivePanel: View {
    @Environment(WorkoutEngine.self) private var engine
    private let link = CrewLink.shared

    var body: some View {
        if let w = engine.active, !w.remotePartners.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HUDLabel("En direct", color: JarvisPalette.green)
                    Spacer()
                    let on = w.remotePartners.allSatisfy { link.connected.contains($0) }
                    Circle().fill(on ? JarvisPalette.green : JarvisPalette.gold).frame(width: 8, height: 8)
                    Text(on ? "Connecté" : "Reconnexion…").font(.caption2).foregroundStyle(.secondary)
                }
                if !w.remotePartners.allSatisfy({ link.connected.contains($0) }) {
                    Text("Normal si un iPhone était verrouillé : la connexion revient toute seule quand Titan est ouvert sur les deux.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                row(name: w.crew.first?.name ?? "Moi", done: w.exercises.flatMap(\.sets).filter { $0.done && !$0.isWarmup }.count,
                    all: w.exercises.flatMap(\.sets).filter { !$0.isWarmup }.count, volume: w.myVolume, detail: "Toi", color: JarvisPalette.cyan)
                ForEach(w.remotePartners, id: \.self) { name in
                    let s = link.statuses[name]
                    row(name: name, done: s?.doneSets ?? 0, all: s?.allSets ?? 0, volume: s?.volume ?? 0,
                        detail: s.map { $0.finished ? "Terminé" : "\($0.exercise) · \($0.lastSet)" } ?? "En attente…", color: JarvisPalette.gold)
                }
                if let e = link.lastEvent {
                    Text(e).font(.caption).foregroundStyle(JarvisPalette.green).lineLimit(2)
                }
            }
            .padding(14)
            .glass(cornerRadius: 18, tint: JarvisPalette.green)
        }
    }

    private func row(name: String, done: Int, all: Int, volume: Double, detail: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(.subheadline.weight(.bold)).foregroundStyle(color)
                Spacer()
                Text("\(Int(volume)) kg").mono(14, .bold).foregroundStyle(.white)
            }
            ProgressView(value: Double(done), total: Double(max(1, all))).tint(color)
            Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}
