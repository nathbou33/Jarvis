import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Reads personal records from a photo: on-device OCR first, Claude on demand, then the user reviews before saving.
struct PhotoImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var drafts: [RecordDraft] = []
    @State private var source: RecordSource = .photo
    @State private var busy = false
    @State private var status: String?
    @State private var error: String?
    @State private var showCamera = false
    @State private var pickingFor: UUID?
    @State private var rawLines: [String] = []
    @State private var showPaste = false
    @State private var showRaw = false
    @State private var pasted = ""
    @Query private var profiles: [Profile]

    @State private var hasKey = Keychain.apiKey != nil
    @State private var bestOnly = false
    private var savable: [RecordDraft] {
        drafts.filter { $0.include && $0.reps > 0 && ($0.exerciseID != nil || !$0.cleanLabel.isEmpty) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    preview
                    sourceButtons
                    if busy {
                        HStack(spacing: 12) {
                            ProgressView().tint(JarvisPalette.cyan)
                            Text(status ?? "Analyse…").font(.subheadline).foregroundStyle(JarvisPalette.cyan)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .glass()
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(JarvisPalette.red)
                    }
                    if image != nil && !busy {
                        aiButton
                    }
                    if !drafts.isEmpty { draftList }
                    if !busy && !rawLines.isEmpty {
                        DisclosureGroup(isExpanded: Binding(get: { showRaw || drafts.isEmpty }, set: { showRaw = $0 })) {
                            lineReview
                        } label: {
                            HUDLabel(drafts.isEmpty ? "Texte lu, sans record reconnu" : "\(rawLines.count) lignes lues · \(ignoredCount) avec chiffres ignorées", color: JarvisPalette.gold)
                        }
                        .tint(JarvisPalette.gold)
                        .padding(14)
                        .glass(cornerRadius: 16, tint: JarvisPalette.gold)
                    }
                    tips
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("PR par photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer (\(savable.count))") { save() }.disabled(savable.isEmpty)
                }
            }
            .onChange(of: pickerItem) { Task { await loadPicked() } }
            .sheet(isPresented: $showPaste) { pasteSheet }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in Task { await analyze(img) } }.ignoresSafeArea()
            }
            .sheet(item: Binding(get: { pickingFor.map { DraftRef(id: $0) } }, set: { pickingFor = $0?.id })) { ref in
                ExercisePicker { def in
                    if let i = drafts.firstIndex(where: { $0.id == ref.id }) { drafts[i].exerciseID = def.id }
                }
            }
        }
    }

    // MARK: Sections

    @ViewBuilder private var preview: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 240)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(JarvisPalette.cyan.opacity(0.4)))
                .overlay {
                    if busy { ScanLine() }
                }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "camera.viewfinder").font(.system(size: 46)).foregroundStyle(JarvisPalette.gold).glow(JarvisPalette.gold)
                Text("Photo de ton carnet, d'un tableau ou une capture d'une autre app").font(.subheadline).foregroundStyle(.white).multilineTextAlignment(.center)
                Text("Jarvis lit les exercices, les charges et les reps, calcule ton 1RM et prépare tes séries.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(28)
            .glass(tint: JarvisPalette.gold)
        }
    }

    private var sourceButtons: some View {
        HStack(spacing: 12) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Caméra", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.gold))
            }
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Photos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
            Button { showPaste = true } label: { Label("Texte", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity) }
                .buttonStyle(.neon(JarvisPalette.green, filled: false))
        }
        .disabled(busy)
    }

    private var tips: some View {
        Card {
            HUDLabel("Pour une lecture parfaite")
            VStack(alignment: .leading, spacing: 6) {
                Label("Capture d'une autre app (Strong, Hevy, Notes…) : prends la capture d'écran directement, sans la recadrer.", systemImage: "iphone")
                Label("Tableau ou écran de la salle : bien en face, sans reflet, toute la grille dans la photo.", systemImage: "rectangle.on.rectangle")
                Label("Depuis une app, tu peux aussi copier le texte de la séance et le coller avec « Texte ».", systemImage: "doc.on.clipboard")
                Label("Formats compris : 100 kg × 5, 3x8 @ 80 kg, 80kg 3x8, 5 reps à 100, 1RM 120, lb converties en kg.", systemImage: "text.magnifyingglass")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var pasteSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Colle le texte d'une séance ou de tes records (une ligne par série ou par exercice).")
                    .font(.subheadline).foregroundStyle(.secondary)
                TextEditor(text: $pasted)
                    .font(.body.monospaced())
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                Button("Coller depuis le presse-papiers") { pasted = UIPasteboard.general.string ?? pasted }
                    .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
            }
            .padding(20)
            .background(JarvisBackground())
            .navigationTitle("Coller du texte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showPaste = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lire") {
                        rawLines = pasted.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                        drafts = PRPhotoReader.parse(rawLines)
                        source = .manual
                        image = nil
                        error = drafts.isEmpty ? "Aucun record reconnu dans ce texte." : nil
                        if !drafts.isEmpty { Haptic.success() }
                        showPaste = false
                    }
                    .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var aiButton: some View {
        Button {
            Task { await analyzeWithAI() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                VStack(alignment: .leading, spacing: 1) {
                    Text(source == .ai ? "Relancer l'analyse IA" : "Analyse approfondie par Jarvis IA").font(.subheadline.weight(.bold))
                    Text(hasKey ? "Écriture manuscrite, photos difficiles : Claude lit tout" : "Ajoute ta clé API Claude dans Réglages")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(14)
            .foregroundStyle(JarvisPalette.green)
            .glass(cornerRadius: 16, tint: JarvisPalette.green)
        }
        .buttonStyle(.plain)
        .disabled(!hasKey)
        .opacity(hasKey ? 1 : 0.55)
    }

    private var hasDuplicates: Bool {
        let ids = drafts.compactMap { $0.exerciseID ?? ($0.cleanLabel.isEmpty ? nil : $0.customID) }
        return Set(ids).count < ids.count
    }

    private var ignoredCount: Int {
        let used = Set(drafts.compactMap(\.line))
        return rawLines.indices.filter { !used.contains($0) && rawLines[$0].rangeOfCharacter(from: .decimalDigits) != nil }.count
    }

    private var unknownCount: Int { drafts.filter { $0.include && $0.exerciseID == nil }.count }

    private var draftList: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "\(drafts.count) série\(drafts.count > 1 ? "s" : "") trouvée\(drafts.count > 1 ? "s" : "")",
                         trailing: source == .ai ? "Lu par l'IA" : source == .manual ? "Texte collé" : "Lu sur l'iPhone")
            Text("Vérifie et corrige avant d'enregistrer. Décoche ce que tu ne veux pas garder.").font(.caption).foregroundStyle(.secondary)
            if unknownCount > 0 {
                Label("\(unknownCount) exercice\(unknownCount > 1 ? "s" : "") inconnu\(unknownCount > 1 ? "s" : "") de Jarvis : ils seront enregistrés avec leur nom, ou touche le nom pour choisir l'exercice.",
                      systemImage: "questionmark.circle")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            if hasDuplicates {
                Toggle("Seulement la meilleure série par exercice", isOn: $bestOnly)
                    .tint(JarvisPalette.gold).font(.subheadline)
                    .onChange(of: bestOnly) { applyBestOnly() }
            }
            ForEach($drafts) { $d in
                DraftRow(draft: $d) { pickingFor = d.id }
            }
        }
    }

    // MARK: Actions

    private func loadPicked() async {
        guard let item = pickerItem else { return }
        error = nil
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
            error = "Impossible d'ouvrir cette image."
            return
        }
        await analyze(img)
    }

    private func analyze(_ img: UIImage) async {
        image = img
        drafts = []
        error = nil
        busy = true
        status = "Lecture du texte…"
        defer { busy = false }
        do {
            let tokens = try await PRPhotoReader.recognize(img)
            rawLines = PRPhotoReader.rows(tokens).map(PRPhotoReader.text(of:))
            drafts = PRPhotoReader.parse(tokens: tokens, userName: profiles.first?.name)
            source = .photo
        } catch {
            rawLines = []
            drafts = []
        }
        let unsure = drafts.isEmpty || drafts.contains { $0.exerciseID == nil }
        if unsure && hasKey {
            // The iPhone could not read everything: Claude reads the photo, helped by the text already recognised.
            await analyzeWithAI()
            return
        }
        if drafts.isEmpty {
            error = rawLines.isEmpty
                ? "Aucun texte trouvé sur la photo. Essaie une photo plus nette et bien en face."
                : "Texte lu mais aucun record reconnu. Ajoute ta clé Claude dans Réglages pour l'analyse IA, ou utilise « Texte »."
        } else {
            Haptic.success()
        }
    }

    private func analyzeWithAI() async {
        guard let img = image, let jpeg = PRPhotoReader.jpegForAI(img) else { return }
        error = nil
        busy = true
        status = "Jarvis analyse la photo…"
        defer { busy = false }
        do {
            let found = try await ClaudeClient().extractRecords(jpeg: jpeg, ocrText: rawLines.prefix(120).joined(separator: "\n"))
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            f.locale = Locale(identifier: "en_US_POSIX")
            let previous = drafts
            drafts = found.filter { $0.reps > 0 }.map { r in
                RecordDraft(exerciseID: r.exercise_id == "unknown" ? nil : r.exercise_id,
                            rawText: r.exercise_text, weight: max(0, r.weight_kg), reps: r.reps,
                            date: f.date(from: r.date) ?? Date())
            }
            source = .ai
            if drafts.isEmpty && !previous.isEmpty {
                drafts = previous
                source = .photo
            }
            if drafts.isEmpty { error = "Aucun record trouvé sur cette photo." } else { Haptic.success() }
        } catch {
            self.error = "Analyse IA impossible (\(error.localizedDescription)). " + (drafts.isEmpty ? "" : "Voici ce que l'iPhone a lu.")
        }
    }

    /// Keeps only the heaviest set (best estimated 1RM) of each exercise ticked.
    private func applyBestOnly() {
        let keep = Set(PRPhotoReader.bestPerExercise(drafts.map { d in
            var c = d
            if c.exerciseID == nil && !c.cleanLabel.isEmpty { c.exerciseID = d.customID }
            return c
        }).map(\.id))
        for i in drafts.indices { drafts[i].include = bestOnly ? keep.contains(drafts[i].id) : true }
    }

    /// Every line read, with what Jarvis did with it. Ignored lines can be turned into a record.
    private var lineReview: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(rawLines.enumerated()), id: \.offset) { i, line in
                let used = drafts.contains { $0.line == i }
                let exercise = used ? nil : ExerciseLibrary.match(line)
                let hasDigits = line.rangeOfCharacter(from: .decimalDigits) != nil
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: used ? "checkmark.circle.fill" : exercise != nil ? "dumbbell.fill" : hasDigits ? "questionmark.circle" : "minus")
                        .font(.caption)
                        .foregroundStyle(used ? JarvisPalette.green : exercise != nil ? JarvisPalette.cyan : hasDigits ? JarvisPalette.gold : .secondary)
                        .frame(width: 16)
                    Text(line).font(.caption.monospaced()).foregroundStyle(used ? .white : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !used && hasDigits {
                        Button { addFromLine(i) } label: { Image(systemName: "plus.circle.fill").foregroundStyle(JarvisPalette.gold) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Créer un record avec cette ligne")
                    }
                }
            }
            Text("✓ record trouvé · haltère : nom d'exercice · ? : ligne avec des chiffres non comprise, touche + pour en faire un record.")
                .font(.caption2).foregroundStyle(.secondary).padding(.top, 4)
        }
        .textSelection(.enabled)
    }

    private func addFromLine(_ i: Int) {
        let line = rawLines[i]
        // The exercise: on this line, else the closest line above that names one.
        let above = rawLines[..<i].reversed().first { ExerciseLibrary.match($0) != nil }
        let def = ExerciseLibrary.match(line) ?? above.flatMap(ExerciseLibrary.match)
        let numbers = line.split(whereSeparator: { !$0.isNumber && $0 != "," && $0 != "." })
            .compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
        let weight = numbers.max() ?? 0
        let reps = numbers.filter { $0 != weight && $0 >= 1 && $0 <= 50 }.last.map { Int($0) } ?? 1
        let label = line.split(whereSeparator: { $0.isNumber }).first.map(String.init) ?? line
        drafts.append(RecordDraft(exerciseID: def?.id, rawText: line, weight: weight, reps: reps, date: Date(), label: label, line: i))
        Haptic.tap()
    }

    private func save() {
        for d in savable {
            if let id = d.exerciseID, let def = ExerciseLibrary.def(id) {
                context.insert(PersonalRecord(exerciseID: id, exerciseName: def.name, weight: d.weight, reps: d.reps, date: d.date, source: source))
            } else {
                context.insert(PersonalRecord(exerciseID: d.customID, exerciseName: d.cleanLabel, weight: d.weight, reps: d.reps, date: d.date, source: source))
            }
        }
        try? context.save()
        Haptic.success()
        dismiss()
    }
}

private struct DraftRef: Identifiable { let id: UUID }

/// One editable record found on the photo.
private struct DraftRow: View {
    @Binding var draft: RecordDraft
    let onPickExercise: () -> Void
    @State private var weightText = ""
    @State private var repsText = ""

    private var def: ExerciseDef? { draft.exerciseID.flatMap(ExerciseLibrary.def) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Button(action: onPickExercise) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(def?.name ?? (draft.cleanLabel.isEmpty ? "Exercice à choisir" : "\(draft.cleanLabel) (exercice perso)")).font(.headline)
                            .foregroundStyle(def == nil ? JarvisPalette.gold : .white)
                        Text("« \(draft.rawText) »").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Toggle("", isOn: $draft.include).labelsHidden().tint(JarvisPalette.cyan)
            }
            HStack(spacing: 10) {
                field($weightText, "kg", .decimalPad)
                Text("×").foregroundStyle(.secondary)
                field($repsText, "reps", .numberPad)
                DatePicker("", selection: $draft.date, in: ...Date(), displayedComponents: .date).labelsHidden()
            }
            if draft.reps > 0 && draft.weight > 0 {
                Text("1RM estimé : \(Fmt.kg(Strength.oneRM(weight: draft.weight, reps: draft.reps).rounded()))")
                    .font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold)
            }
        }
        .padding(14)
        .glass(cornerRadius: 18, tint: draft.include ? (def == nil ? JarvisPalette.gold : JarvisPalette.cyan) : .white.opacity(0.1))
        .opacity(draft.include ? 1 : 0.5)
        .onAppear {
            weightText = Num.text(draft.weight)
            repsText = String(draft.reps)
        }
        .onChange(of: weightText) { draft.weight = Num.double(weightText) ?? 0 }
        .onChange(of: repsText) { draft.reps = Int(repsText) ?? 0 }
    }

    private func field(_ text: Binding<String>, _ placeholder: String, _ kb: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(kb)
            .multilineTextAlignment(.center)
            .mono(17, .bold)
            .frame(width: 74, height: 40)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
    }
}

/// Animated scanning line over the photo while Jarvis reads it.
private struct ScanLine: View {
    @State private var down = false

    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, JarvisPalette.cyan.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 40)
                .offset(y: down ? geo.size.height - 40 : 0)
                .animation(.easeInOut(duration: 1.2).repeatForever(), value: down)
                .onAppear { down = true }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .allowsHitTesting(false)
    }
}

/// System camera wrapped for SwiftUI.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
