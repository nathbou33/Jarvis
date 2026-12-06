import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \Gym.createdAt) private var gyms: [Gym]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @State private var apiKey = ""
    @State private var keySaved = Keychain.apiKey != nil
    @State private var confirmRegenerate = false
    @State private var addGym = false
    @State private var info: String?
    @State private var showFriends = false
    @AppStorage(Prefs.voiceKey) private var voice = true
    @AppStorage(Prefs.warmupsKey) private var warmups = true
    @AppStorage(Prefs.minutesKey) private var minutes = 60
    @AppStorage(Prefs.absKey) private var abs = true
    @AppStorage(Prefs.sevensKey) private var sevens = "off"
    @AppStorage(Prefs.cardioModeKey) private var cardioMode = CardioMode.off.rawValue
    @AppStorage(Prefs.cardioMinutesKey) private var cardioMinutes = 10
    @AppStorage(Prefs.cardioPlacementKey) private var cardioPlacement = CardioPlacement.end.rawValue
    @AppStorage(Prefs.cardioMachineKey) private var cardioMachine = Equipment.treadmill.rawValue
    @AppStorage(Prefs.cardioProtocolKey) private var cardioKind = CardioKind.liss.rawValue

    var body: some View {
        NavigationStack {
            Form {
                if let p = profiles.first {
                    ProfileSection(profile: p)
                    gymSection(p)
                    programSection(p)
                    workoutSection
                    cardioSection
                    MusicSettingsSection()
                    GymArrivalSection()
                    WatchSettingsSection()
                    RemindersSection()
                    healthSection(p)
                }
                aiSection
                dataSection
                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    Text("Les calculs (1RM, %, progression) suivent les tables d'entraînement classiques : ce sont des estimations. Écoute ton corps.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { try? context.save(); dismiss() } } }
            .sheet(isPresented: $addGym) { NewGymSheet() }
            .sheet(isPresented: $showFriends) { FriendsView() }
            .alert("Régénérer le programme ?", isPresented: $confirmRegenerate) {
                Button("Régénérer", role: .destructive) { regenerate() }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Titan recrée les séances avec les machines de ta salle active. Tes modifications du programme seront remplacées ; ton historique et tes records sont conservés.")
            }
        }
    }

    // MARK: Gym

    private func gymSection(_ p: Profile) -> some View {
        Section {
            ForEach(gyms) { g in
                NavigationLink {
                    GymEditView(gym: g)
                } label: {
                    HStack {
                        Image(systemName: g.id == p.activeGymID ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(g.id == p.activeGymID ? JarvisPalette.cyan : .secondary)
                            .onTapGesture { p.activeGymID = g.id; try? context.save(); Haptic.tap() }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.name)
                            Text("\(g.chain) · \(g.equipment.count) équipements · \(ExerciseLibrary.available(with: g.equipment).count) exercices")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Button { addGym = true } label: { Label("Ajouter une salle", systemImage: "plus") }
        } header: {
            Text("Ma salle")
        } footer: {
            Text("Touche le rond pour choisir la salle active. Titan ne propose que les exercices faisables avec son matériel.")
        }
    }

    private func programSection(_ p: Profile) -> some View {
        Section("Programme") {
            NavigationLink { ProgramView() } label: { Label("Modifier les séances", systemImage: "slider.horizontal.3") }
            Button { confirmRegenerate = true } label: { Label("Régénérer pour ma salle", systemImage: "wand.and.stars") }
            if let info { Text(info).font(.caption).foregroundStyle(JarvisPalette.green) }
        }
    }

    private var workoutSection: some View {
        Section {
            Stepper(value: $minutes, in: 20...150, step: 5) {
                LabeledContent("Durée par défaut", value: "\(minutes) min")
            }
            Toggle(isOn: $warmups) { Label("Séries d'échauffement auto", systemImage: "flame") }
                .tint(JarvisPalette.cyan)
            Toggle(isOn: $abs) { Label("Abdos en fin de séance", systemImage: "figure.core.training") }
                .tint(JarvisPalette.cyan)
            Toggle(isOn: $voice) { Label("Coach vocal", systemImage: "speaker.wave.2.fill") }
                .tint(JarvisPalette.cyan)
            Picker(selection: $sevens) {
                Text("Désactivée").tag("off")
                Text("Dernière série des exos d'isolation").tag("lastIsolation")
                Text("Dernière série de chaque exo").tag("lastAll")
            } label: { Label("Méthode 7-7-7-7", systemImage: "7.circle") }
            Button { showFriends = true } label: { Label("Mes amis d'entraînement", systemImage: "person.2.fill") }
        } header: {
            Text("Séances")
        } footer: {
            Text("7-7-7-7 : 7 reps complètes, 7 demi-reps, 7 secondes bloqué, 7 reps complètes, à environ 65 % de ta charge habituelle. Activable aussi exercice par exercice (menu ⋯). La durée se change aussi avant chaque séance. Le coach vocal annonce la série suivante, la charge et la fin du repos dans tes écouteurs (la musique baisse pendant qu'il parle).")
        }
    }

    private var cardioSection: some View {
        Section {
            Picker(selection: $cardioMode) {
                ForEach(CardioMode.allCases) { Text($0.label).tag($0.rawValue) }
            } label: {
                Label("Cardio", systemImage: "heart.fill")
            }
            if cardioMode != CardioMode.off.rawValue {
                Picker("Machine préférée", selection: $cardioMachine) {
                    ForEach(CardioLibrary.machines, id: \.self) { Text(CardioLibrary.name($0)).tag($0.rawValue) }
                }
            }
            if cardioMode == CardioMode.inSession.rawValue {
                Picker("Moment", selection: $cardioPlacement) {
                    ForEach(CardioPlacement.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Programme", selection: $cardioKind) {
                    ForEach(CardioKind.inSessionKinds) { Text($0.label).tag($0.rawValue) }
                }
                Stepper(value: $cardioMinutes, in: 5...40, step: 5) {
                    LabeledContent("Durée", value: "\(cardioMinutes) min")
                }
            }
        } header: {
            Text("Cardio")
        } footer: {
            switch CardioMode(rawValue: cardioMode) ?? .off {
            case .inSession: Text("Un bloc de cardio est ajouté à chaque séance et compté dans la durée choisie. Tu peux le changer ou l'enlever avant de lancer.")
            case .separate: Text("Lance ta séance cardio depuis l'onglet Séance › Séance cardio, le jour que tu veux.")
            case .off: Text("Aucun cardio proposé. Tu peux toujours en ajouter un pendant une séance.")
            }
        }
    }

    private func healthSection(_ p: Profile) -> some View {
        Section {
            Toggle(isOn: Binding(get: { p.healthEnabled }, set: { on in
                p.healthEnabled = on
                try? context.save()
                if on { Task { _ = await HealthService.shared.requestAuthorization() } }
            })) {
                Label("Apple Santé", systemImage: "heart.fill")
            }
            .tint(JarvisPalette.red)
        } header: {
            Text("Santé & Apple Watch")
        } footer: {
            Text("Enregistre tes séances (durée, calories, fréquence cardiaque avec la montre) et ton poids dans Santé. Sur la Watch, ouvre Titan pour suivre la séance au poignet.")
        }
    }

    // MARK: AI

    private var aiSection: some View {
        Section {
            DisclosureGroup("C'est quoi, une clé API ?") {
                Text("""
                Une clé API, c'est un mot de passe qui permet à Titan d'utiliser l'intelligence artificielle Claude (de la société Anthropic) sur internet.

                Tu n'en as PAS besoin : sans clé, tout marche (séances, charges, démos, photo des repas, lecture des records en photo, analyses du coach). La clé ajoute seulement :
                • le chat avec le coach (poser des questions libres) ;
                • une estimation plus précise des repas en photo ;
                • la lecture des photos de records les plus difficiles.

                Ce n'est pas gratuit et ce n'est pas inclus dans un abonnement Claude : il faut un compte sur console.anthropic.com, y mettre quelques euros (5 € suffisent pour des mois), puis « API Keys › Create Key » et coller ici la clé qui commence par sk-ant-. Chaque question coûte environ 1 centime.
                """)
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            if keySaved {
                Label("Clé enregistrée dans le trousseau", systemImage: "checkmark.seal.fill").foregroundStyle(JarvisPalette.green)
                Button("Supprimer la clé", role: .destructive) {
                    Keychain.apiKey = nil
                    keySaved = false
                }
            } else {
                SecureField("sk-ant-…", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
                Button("Enregistrer la clé") {
                    Keychain.apiKey = apiKey
                    apiKey = ""
                    keySaved = Keychain.apiKey != nil
                    if keySaved { Haptic.success() }
                }
                .disabled(apiKey.trimmingCharacters(in: .whitespaces).count < 20)
            }
        } header: {
            Text("Titan IA (Claude) · facultatif")
        } footer: {
            Text("Facultatif. La clé reste chiffrée sur cet iPhone et n'est envoyée qu'à Anthropic.")
        }
    }

    // MARK: Data

    private var dataSection: some View {
        Section {
            if let url = CSVExport.write(sessions: sessions) {
                ShareLink(item: url) { Label("Exporter mes séances (CSV)", systemImage: "square.and.arrow.up") }
            }
        } header: {
            Text("Données")
        } footer: {
            Text("Tout est stocké sur ton iPhone. Le fichier s'ouvre dans Numbers ou Excel.")
        }
    }

    private func regenerate() {
        guard let p = profiles.first else { return }
        let gym = gyms.first { $0.id == p.activeGymID } ?? gyms.first
        ProgramFactory.install(context: context, profile: p, gym: gym)
        info = "Programme régénéré pour \(gym?.name ?? "ta salle")."
        Haptic.success()
    }
}

// MARK: - Profile

private struct ProfileSection: View {
    @Bindable var profile: Profile

    var body: some View {
        Section("Profil") {
            TextField("Prénom", text: $profile.name)
            Picker("Objectif", selection: $profile.goalRaw) {
                ForEach(Goal.allCases) { Text($0.label).tag($0.rawValue) }
            }
            Picker("Niveau", selection: $profile.levelRaw) {
                ForEach(Level.allCases) { Text($0.label).tag($0.rawValue) }
            }
            Stepper("Séances par semaine : \(profile.weeklyTarget)", value: $profile.weeklyTarget, in: 2...6)
            Toggle("Séance jambes (optionnelle)", isOn: $profile.includeLegs).tint(JarvisPalette.cyan)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Séries en % par défaut")
                    Spacer()
                    Text("\(Int((profile.defaultPercent * 100).rounded())) %").mono(16, .bold).foregroundStyle(JarvisPalette.gold)
                }
                Slider(value: $profile.defaultPercent, in: 0.5...0.9, step: 0.05).tint(JarvisPalette.gold)
                Text("\(Strength.prescribedSets(atPercent: profile.defaultPercent)) × \(Strength.prescribedReps(atPercent: profile.defaultPercent)) reps à cette intensité")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Muscles prioritaires")
                FlowLayout(spacing: 8) {
                    ForEach(MuscleGroup.allCases.filter(\.isUpper)) { m in
                        let on = profile.priorities.contains(m.rawValue)
                        Button {
                            if on { profile.priorities.removeAll { $0 == m.rawValue } } else { profile.priorities.append(m.rawValue) }
                        } label: {
                            Text(m.label).font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .foregroundStyle(on ? Color.black : .white)
                                .background(Capsule().fill(on ? JarvisPalette.cyan : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Pris en compte quand tu régénères le programme (1 à 2 muscles = volume en plus).").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Gyms

struct GymEditView: View {
    @Bindable var gym: Gym
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @State private var equipment: Set<Equipment> = []
    @State private var loaded = false
    @State private var scanMachines = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TextField("Nom de la salle", text: $gym.name)
                    .font(.title3.weight(.bold))
                    .padding(14)
                    .glass(cornerRadius: 14)
                Text("\(ExerciseLibrary.available(with: equipment).count) exercices possibles avec ce matériel.")
                    .font(.subheadline).foregroundStyle(JarvisPalette.cyan)
                Button { scanMachines = true } label: {
                    Label("Scanner les machines de ma salle", systemImage: "camera.viewfinder").frame(maxWidth: .infinity)
                }
                .buttonStyle(.neon(JarvisPalette.gold, filled: false))
                GymEquipmentEditor(equipment: $equipment)
                if gyms.count > 1 {
                    Button("Supprimer cette salle", role: .destructive) {
                        let wasActive = profiles.first?.activeGymID == gym.id
                        let g = gym
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            if wasActive { profiles.first?.activeGymID = gyms.first { $0.id != g.id }?.id }
                            context.delete(g)
                            try? context.save()
                        }
                    }
                    .buttonStyle(.neon(JarvisPalette.red, filled: false))
                }
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationTitle(gym.chain)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            equipment = gym.equipment
        }
        .sheet(isPresented: $scanMachines, onDismiss: { equipment = gym.equipment }) {
            GymScanView(gym: gym)
        }
        .onChange(of: equipment) {
            gym.equipment = equipment
            try? context.save()
        }
    }
}

struct NewGymSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @State private var preset: GymPreset = .fitnessPark
    @State private var name = "Fitness Park"
    @State private var equipment = GymPreset.fitnessPark.equipment
    @State private var makeActive = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(GymPreset.all) { p in
                        Button {
                            preset = p
                            name = p.chain
                            equipment = p.equipment
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.chain).font(.headline).foregroundStyle(.white)
                                    Text(p.tagline).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                }
                                Spacer()
                                if preset.id == p.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(JarvisPalette.cyan) }
                            }
                            .padding(14)
                            .glass(cornerRadius: 16, tint: preset.id == p.id ? JarvisPalette.cyan : .white.opacity(0.2))
                        }
                        .buttonStyle(.plain)
                    }
                    TextField("Nom (ex. Fitness Park Bordeaux Lac)", text: $name)
                        .padding(14)
                        .glass(cornerRadius: 14)
                    Toggle("En faire ma salle active", isOn: $makeActive).tint(JarvisPalette.cyan)
                    GymEquipmentEditor(equipment: $equipment)
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("Nouvelle salle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let g = Gym(name: name.isEmpty ? preset.chain : name, chain: preset.chain, equipment: equipment)
                        context.insert(g)
                        if makeActive { profiles.first?.activeGymID = g.id }
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - CSV

enum CSVExport {
    static func write(sessions: [WorkoutSession]) -> URL? {
        guard !sessions.isEmpty else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = ["date;seance;exercice;serie;charge_kg;reps;pourcentage;1rm_estime"]
        for s in sessions.sorted(by: { $0.date < $1.date }) {
            for e in s.entries {
                for (i, set) in e.sets.enumerated() {
                    let pct = set.percent.map { String(Int(($0 * 100).rounded())) } ?? ""
                    let cells = [f.string(from: s.date), s.name, e.name, String(i + 1),
                                 String(format: "%.2f", set.weight), String(set.reps), pct, String(format: "%.1f", set.oneRM)]
                    lines.append(cells.map { $0.replacingOccurrences(of: ";", with: ",") }.joined(separator: ";"))
                }
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("jarvis-seances.csv")
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
