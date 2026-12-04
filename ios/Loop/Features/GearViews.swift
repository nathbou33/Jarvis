import SwiftUI

struct GearRow: View {
    let gear: Gear
    let kilometers: Double

    var body: some View {
        let wear = gear.limitKm > 0 ? kilometers / gear.limitKm : 0
        HStack(spacing: 12) {
            Image(systemName: gear.kind.symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(gear.name).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    if gear.retired {
                        Text("retiré").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int(kilometers.rounded())) km").font(.subheadline.weight(.bold).monospacedDigit())
                }
                ProgressView(value: min(1, wear))
                    .tint(wear >= 1 ? Color.red : wear >= 0.8 ? Color.orange : Theme.accent)
                if wear >= 0.8 && !gear.retired {
                    Text(wear >= 1 ? "Seuil de \(Int(gear.limitKm)) km dépassé : pense à les changer." : "Bientôt \(Int(gear.limitKm)) km.")
                        .font(.caption)
                        .foregroundStyle(wear >= 1 ? Color.red : Color.orange)
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Ajouter ou modifier une paire de chaussures ou un vélo.
struct GearEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var gear: Gear
    let isNew: Bool
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(gear.kind == .shoes ? "Nom (ex. Pegasus 41)" : "Nom (ex. Vélo de route)", text: $gear.name)
                    Picker("Type", selection: $gear.kind) {
                        ForEach(GearKind.allCases) { k in Label(k.label, systemImage: k.symbol).tag(k) }
                    }
                }
                Section {
                    Stepper(value: $gear.startKm, in: 0...50_000, step: 10) {
                        LabeledContent("Déjà parcourus", value: "\(Int(gear.startKm)) km")
                    }
                    Stepper(value: $gear.limitKm, in: 100...50_000, step: gear.kind == .shoes ? 50 : 500) {
                        LabeledContent(gear.kind == .shoes ? "À changer vers" : "Révision vers", value: "\(Int(gear.limitKm)) km")
                    }
                } footer: {
                    Text(gear.kind == .shoes
                         ? "Des chaussures de course s’usent en général entre 600 et 800 km."
                         : "Le kilométrage sert à penser à l’entretien (chaîne, pneus, révision).")
                }
                if !isNew {
                    Section {
                        Toggle("Retiré", isOn: $gear.retired)
                        ForEach(Sport.allCases.filter { GearKind.forSport($0) == gear.kind }) { sport in
                            Button("Utiliser par défaut pour : \(sport.label)") { model.setDefaultGear(gear, for: sport) }
                        }
                        Button("Supprimer", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "Nouveau matériel" : gear.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        model.save(gear)
                        dismiss()
                    }
                    .disabled(gear.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: gear.kind) { _, kind in
                if isNew { gear.limitKm = kind.defaultLimitKm }
            }
            .confirmationDialog("Supprimer « \(gear.name) » ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    model.delete(gear)
                    dismiss()
                }
            }
        }
    }
}
