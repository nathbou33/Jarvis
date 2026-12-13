import SwiftUI
import SwiftData
import PhotosUI

/// Name of the machine in the user's gym and its settings (seat height, back pad, handles…).
struct MachineSheet: View {
    let exerciseID: String
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var note = ""
    @State private var scanning = false
    @State private var loadMode: LoadMode = .stack
    private let store = MachineStore.shared

    private var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(def?.official ?? "Nom", text: $name)
                        .textInputAutocapitalization(.words)
                    Button { scanning = true } label: { Label("Lire le nom sur la machine (photo)", systemImage: "text.viewfinder") }
                } header: {
                    Text("Nom sur la machine")
                } footer: {
                    Text("Nom officiel : \(def?.official ?? "") (\(def?.fr ?? "")). Mets le nom exact écrit sur la machine de ta salle : Titan l'utilisera partout, et le reconnaîtra sur tes photos de PR.")
                }
                Section {
                    TextField("Ex. siège 4 · dossier 2 · poignées hautes", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("Mes réglages")
                } footer: {
                    Text("Affichés pendant la séance : plus besoin de chercher le bon réglage à chaque fois.")
                }
                Section {
                    Picker("Poids noté", selection: $loadMode) {
                        ForEach(LoadMode.allCases) { m in Text(m.label).tag(m) }
                    }
                } header: {
                    Text("Le poids que tu notes")
                } footer: {
                    Text("Affiché à chaque série (« kg par haltère », « kg total, barre comprise »…). Par défaut : \(def?.defaultLoadMode.label ?? "").")
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle(def?.name ?? "Machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        store.setName(name, for: exerciseID)
                        store.setNote(note, for: exerciseID)
                        store.setLoadMode(loadMode, for: exerciseID)
                        Haptic.success()
                        dismiss()
                    }
                }
            }
            .onAppear {
                name = store.names[exerciseID] ?? ""
                note = store.notes[exerciseID] ?? ""
                loadMode = def?.loadMode ?? .stack
            }
            .sheet(isPresented: $scanning) {
                MachineScanSheet { text, _ in name = text }
            }
        }
    }
}

/// The machine is taken: same muscle, other equipment, ready to swap.
struct BusyMachineSheet: View {
    let exerciseID: String
    let equipment: Set<Equipment>
    let onPick: (ExerciseDef) -> Void
    /// "Je ne le fais pas": takes the exercise out of today's workout.
    var onRemove: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    private var options: [ExerciseDef] {
        guard let current = ExerciseLibrary.def(exerciseID) else { return [] }
        let gear = Set(current.equipment)
        return Brain.alternatives(for: exerciseID, equipment: equipment)
            .filter { Set($0.equipment).isDisjoint(with: gear) || $0.equipment.isEmpty }
            .sorted { a, b in
                // Same kind of movement first (compound for compound), then machines (quick to set up).
                let sa = (a.compound == current.compound ? 0 : 1, a.isMachine ? 0 : 1)
                let sb = (b.compound == current.compound ? 0 : 1, b.isMachine ? 0 : 1)
                return sa < sb
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if options.isEmpty {
                    Text("Pas d'autre exercice pour ce muscle avec le matériel de ta salle. Attends 1 ou 2 minutes, ou fais l'exercice suivant d'abord.")
                        .foregroundStyle(.secondary)
                }
                ForEach(options.prefix(8)) { d in
                    Button {
                        onPick(d)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name).foregroundStyle(.white)
                            if !d.subtitle.isEmpty { Text(d.subtitle).font(.caption).foregroundStyle(JarvisPalette.cyan.opacity(0.85)) }
                            Text(d.equipment.map(\.label).joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                if let onRemove {
                    Section {
                        Button(role: .destructive) {
                            onRemove()
                            dismiss()
                        } label: {
                            Label("Ne pas faire cet exercice aujourd'hui", systemImage: "trash")
                        }
                    } footer: {
                        Text("Il est retiré de la séance du jour seulement : ton programme ne change pas.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Machine occupée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}

/// Photo of a machine: reads the name printed on it and finds the matching exercise.
struct MachineScanSheet: View {
    let onResult: (String, ExerciseDef?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var item: PhotosPickerItem?
    @State private var showCamera = false
    @State private var busy = false
    @State private var lines: [(text: String, def: ExerciseDef?)] = []
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Prends en photo l'étiquette ou le nom écrit sur la machine (souvent sur le haut du cadre ou sur la plaque d'instructions).")
                        .font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { Label("Caméra", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(.neon(JarvisPalette.gold))
                        }
                        PhotosPicker(selection: $item, matching: .images) {
                            Label("Photos", systemImage: "photo").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                    }
                    if busy { ProgressView("Lecture…").tint(JarvisPalette.cyan).frame(maxWidth: .infinity) }
                    if let error { Text(error).font(.footnote).foregroundStyle(JarvisPalette.red) }
                    if !lines.isEmpty {
                        SectionTitle(title: "Texte lu", trailing: "touche le nom")
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                            Button {
                                onResult(l.text, l.def)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l.text).font(.headline).foregroundStyle(.white)
                                        Text(l.def.map { "= \($0.official) · \($0.fr)" } ?? "Exercice non reconnu")
                                            .font(.caption).foregroundStyle(l.def == nil ? .secondary : JarvisPalette.green)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                }
                                .padding(12)
                                .glass(cornerRadius: 14, tint: l.def == nil ? .white.opacity(0.2) : JarvisPalette.green)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("Scanner une machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .onChange(of: item) {
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: data) { await read(img) }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in Task { await read(img) } }.ignoresSafeArea()
            }
        }
    }

    private func read(_ image: UIImage) async {
        busy = true
        error = nil
        defer { busy = false }
        guard let tokens = try? await PRPhotoReader.recognize(image), !tokens.isEmpty else {
            error = "Aucun texte trouvé. Rapproche-toi du nom de la machine."
            lines = []
            return
        }
        // The machine's name is usually the biggest text on the label.
        let rows = PRPhotoReader.rows(tokens)
            .map { row in (text: PRPhotoReader.text(of: row).replacingOccurrences(of: "   ", with: " "), size: row.map(\.box.height).max() ?? 0) }
            .filter { $0.text.count >= 3 && $0.text.rangeOfCharacter(from: .letters) != nil }
            .sorted { $0.size > $1.size }
        lines = rows.prefix(10).map { r in (text: r.text.capitalized, def: ExerciseLibrary.match(r.text)) }
            .sorted { ($0.def == nil ? 1 : 0) < ($1.def == nil ? 1 : 0) }
    }
}

/// Settings › gym: scan machines one by one to tick them and keep their exact names.
struct GymScanView: View {
    @Bindable var gym: Gym
    @Environment(\.dismiss) private var dismiss
    @State private var scanning = false
    @State private var picking = false
    @State private var pendingText = ""
    @State private var added: [String] = []
    private let store = MachineStore.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { scanning = true } label: { Label("Scanner une machine", systemImage: "camera.viewfinder") }
                } footer: {
                    Text("Fais le tour de ta salle : pour chaque machine, une photo de son nom. Titan la coche dans ta salle et garde son nom exact.")
                }
                if !added.isEmpty {
                    Section("Ajoutées") {
                        ForEach(added, id: \.self) { Text($0) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Machines de \(gym.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .sheet(isPresented: $scanning) {
                MachineScanSheet { text, def in
                    if let def { register(def, text: text) } else {
                        pendingText = text
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { picking = true }
                    }
                }
            }
            .sheet(isPresented: $picking) {
                ExercisePicker(title: "C'est quel exercice ?") { register($0, text: pendingText) }
            }
        }
    }

    private func register(_ def: ExerciseDef, text: String) {
        gym.equipment = gym.equipment.union(def.equipment)
        if text.folded != def.official.folded && text.folded != def.fr.folded { store.setName(text, for: def.id) }
        added.insert("\(text) → \(def.fr)", at: 0)
        Haptic.success()
    }
}
