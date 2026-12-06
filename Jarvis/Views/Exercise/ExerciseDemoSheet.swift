import SwiftUI
import PhotosUI
import UIKit

extension ExerciseDemos {
    static func pattern(for exerciseID: String) -> DemoPattern? {
        pattern(id: exerciseID, muscle: ExerciseLibrary.def(exerciseID)?.muscle.rawValue)
    }
}

// MARK: - Sheet

/// "Démo & technique": the animation, start and end positions, the written technique,
/// what the weight means, the user's own photo of the machine and a video search.
struct ExerciseDemoSheet: View {
    let exerciseID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var pickerItem: PhotosPickerItem?
    @State private var photo: UIImage?
    private let store = MachineStore.shared

    private var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }
    private var pattern: DemoPattern? { ExerciseDemos.pattern(for: exerciseID) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let pattern {
                        Card {
                            ExerciseDemoView(pattern: pattern, muscle: def?.muscle.rawValue, captions: true)
                                .frame(maxWidth: .infinity)
                                .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 14))
                            HStack(spacing: 14) {
                                legend(Color.orange, "Muscle qui travaille")
                                legend(.white.opacity(0.5), "Départ / arrivée")
                                legend(JarvisPalette.cyan, "Sens du geste")
                            }
                            .font(.caption2)
                            Text("Effort rapide (1 s), retour lent (2 s) : suis le rythme de l'animation.")
                                .font(.caption).foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                keyPose(pattern, 0, "Départ")
                                keyPose(pattern, 1, "Arrivée")
                            }
                            if let d = def {
                                Text("Muscle travaillé : \(d.muscle.label)\(d.secondary.isEmpty ? "" : " · aussi \(d.secondary.map(\.label).joined(separator: ", ").lowercased())")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        technique(pattern)
                    } else {
                        Card { Text("Pas encore d'animation pour cet exercice.").foregroundStyle(.secondary) }
                    }
                    if let d = def {
                        Card(tint: JarvisPalette.gold) {
                            HUDLabel("Le poids indiqué", color: JarvisPalette.gold)
                            Text("Poids \(d.loadMode.short)").font(.headline).foregroundStyle(.white)
                            Text(loadExplanation(d.loadMode)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    photoCard
                    Button {
                        let q = "\(def?.fr ?? def?.name ?? "") technique musculation"
                        if let url = URL(string: "https://www.youtube.com/results?search_query=" + (q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) { openURL(url) }
                    } label: {
                        Label("Voir des vidéos de l'exercice", systemImage: "play.rectangle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.neon)
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle(def?.name ?? "Démo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .onAppear { loadPhoto() }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
                    let small = img.preparingThumbnail(of: Self.fit(img.size, max: 1400)) ?? img
                    store.setPhoto(small.jpegData(compressionQuality: 0.75), for: exerciseID)
                    photo = small
                    pickerItem = nil
                }
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(color).frame(width: 12, height: 4)
            Text(text).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func keyPose(_ p: DemoPattern, _ i: Double, _ label: String) -> some View {
        VStack(spacing: 4) {
            ExerciseDemoView(pattern: p, phase: i, muscle: def?.muscle.rawValue)
                .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 10))
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.cyan)
        }
        .frame(maxWidth: .infinity)
    }

    private func technique(_ p: DemoPattern) -> some View {
        Card {
            HUDLabel("Installation")
            Text(p.setup).font(.subheadline).foregroundStyle(.white)
            HUDLabel("Exécution")
            ForEach(Array(p.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(i + 1)").mono(13, .bold).foregroundStyle(JarvisPalette.ink)
                        .frame(width: 22, height: 22).background(JarvisPalette.cyan, in: Circle())
                    Text(step).font(.subheadline).foregroundStyle(.white)
                }
            }
            if let cue = def?.cue, !cue.isEmpty {
                Label(cue, systemImage: "lightbulb.fill").font(.subheadline).foregroundStyle(JarvisPalette.gold)
            }
            HUDLabel("Respiration")
            Label(p.breathing, systemImage: "wind").font(.subheadline).foregroundStyle(.white)
            HUDLabel("Erreurs à éviter", color: JarvisPalette.red)
            ForEach(p.mistakes, id: \.self) { m in
                Label(m, systemImage: "xmark.circle.fill").font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    .symbolRenderingMode(.multicolor)
            }
            Text("Tempo conseillé : 2 s en descente, 1 s en montée, sans à-coups.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var photoCard: some View {
        Card {
            HUDLabel("Ma machine")
            if let photo {
                Image(uiImage: photo).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Text("Ajoute une photo de la machine de ta salle (ou de tes réglages) : tu la retrouveras ici à chaque séance.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(photo == nil ? "Ajouter une photo" : "Changer", systemImage: "photo")
                }
                Spacer()
                if photo != nil {
                    Button(role: .destructive) {
                        store.setPhoto(nil, for: exerciseID)
                        photo = nil
                    } label: { Label("Supprimer", systemImage: "trash") }
                }
            }
            .font(.subheadline.weight(.semibold))
            if let note = store.notes[exerciseID], !note.isEmpty {
                Label(note, systemImage: "slider.horizontal.3").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func loadPhoto() {
        guard store.photos.contains(exerciseID), let data = try? Data(contentsOf: MachineStore.photoURL(exerciseID)) else { return }
        photo = UIImage(data: data)
    }

    private static func fit(_ size: CGSize, max m: CGFloat) -> CGSize {
        let k = min(1, m / max(size.width, size.height))
        return CGSize(width: size.width * k, height: size.height * k)
    }

    private func loadExplanation(_ mode: LoadMode) -> String {
        switch mode {
        case .barbell: "Note le poids total : la barre (20 kg en général) plus tous les disques des deux côtés."
        case .total: "Note le poids total de la charge que tu tiens (un seul haltère ou une seule kettlebell)."
        case .perDumbbell: "Note le poids d'un seul haltère : avec 2 × 20 kg, écris 20."
        case .perArm: "Exercice à un bras : note le poids pour un bras."
        case .perSide: "Note le poids d'un seul côté de la poulie (chaque pile a sa charge)."
        case .stack: "Note le chiffre affiché sur la pile de la machine."
        case .plates: "Note le total des disques ajoutés sur la machine (sans le chariot ou la barre guidée)."
        case .bodyweight: "Exercice au poids du corps : note seulement la charge ajoutée (lest), 0 sinon."
        case .assisted: "Machine assistée : le poids t'aide. Moins il y en a, plus c'est dur."
        }
    }
}
