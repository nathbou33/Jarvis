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

    @State private var hasKey = Keychain.apiKey != nil
    private var savable: [RecordDraft] { drafts.filter { $0.include && $0.exerciseID != nil && $0.reps > 0 } }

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
                    if image != nil && drafts.isEmpty && !busy && !rawLines.isEmpty {
                        Card(tint: JarvisPalette.gold) {
                            HUDLabel("Texte lu, sans record reconnu", color: JarvisPalette.gold)
                            Text(rawLines.prefix(12).joined(separator: "\n")).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                    }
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
        }
        .disabled(busy)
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

    private var draftList: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "\(drafts.count) record\(drafts.count > 1 ? "s" : "") trouvé\(drafts.count > 1 ? "s" : "")",
                         trailing: source == .ai ? "Lu par l'IA" : "Lu sur l'iPhone")
            Text("Vérifie et corrige avant d'enregistrer.").font(.caption).foregroundStyle(.secondary)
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
            let lines = try await PRPhotoReader.recognizeLines(img)
            rawLines = lines
            drafts = PRPhotoReader.parse(lines)
            source = .photo
            if drafts.isEmpty {
                error = hasKey ? "Rien de sûr sur la photo : lance l'analyse IA." : "Aucun record reconnu. Essaie une photo plus nette, ou saisis-les à la main."
            } else {
                Haptic.success()
            }
        } catch {
            self.error = "Lecture impossible : \(error.localizedDescription)"
        }
    }

    private func analyzeWithAI() async {
        guard let img = image, let jpeg = PRPhotoReader.jpegForAI(img) else { return }
        error = nil
        busy = true
        status = "Jarvis analyse la photo…"
        defer { busy = false }
        do {
            let found = try await ClaudeClient().extractRecords(jpeg: jpeg)
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            f.locale = Locale(identifier: "en_US_POSIX")
            drafts = found.filter { $0.reps > 0 }.map { r in
                RecordDraft(exerciseID: r.exercise_id == "unknown" ? nil : r.exercise_id,
                            rawText: r.exercise_text, weight: max(0, r.weight_kg), reps: r.reps,
                            date: f.date(from: r.date) ?? Date())
            }
            source = .ai
            if drafts.isEmpty { error = "Aucun record trouvé sur cette photo." } else { Haptic.success() }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() {
        for d in savable {
            guard let id = d.exerciseID, let def = ExerciseLibrary.def(id) else { continue }
            context.insert(PersonalRecord(exerciseID: id, exerciseName: def.name, weight: d.weight, reps: d.reps, date: d.date, source: source))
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
                        Text(def?.name ?? "Exercice à choisir").font(.headline)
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
