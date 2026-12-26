import SwiftUI
import SwiftData

/// One button per body part.
struct BodyPartChips: View {
    @Binding var selection: Set<BodyPart>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(BodyPart.allCases) { part in
                let on = selection.contains(part)
                Button {
                    if on { selection.remove(part) } else { selection.insert(part) }
                    Haptic.tap()
                } label: {
                    Text(part.label)
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(on ? Color.black : .white)
                        .background(Capsule().fill(on ? JarvisPalette.gold : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// A new session of the program, filled from the muscles picked.
struct NewSessionSheet: View {
    /// Name given to the session, e.g. "Séance D".
    let name: String
    let order: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @AppStorage(Prefs.partsKey) private var partsRaw = ""
    @AppStorage(Prefs.minutesKey) private var minutes = 60
    @AppStorage(Prefs.warmupsKey) private var warmups = true
    @State private var variant = 0

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    private var parts: Set<BodyPart> { BodyPart.saved(partsRaw) }

    private var exercises: [PlannedExercise] {
        let base = MuscleSession.build(parts, minutes: minutes, equipment: equipment, warmups: warmups, variant: variant)
        return SessionPlanner.fit(base, minutes: minutes, equipment: equipment,
                                  priorities: profiles.first?.priorityGroups ?? [], warmups: warmups, addExercises: false).exercises
    }

    var body: some View {
        let list = exercises
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Card(tint: JarvisPalette.gold) {
                        HUDLabel("Quels muscles ?", color: JarvisPalette.gold)
                        BodyPartChips(selection: Binding(get: { parts }, set: { partsRaw = BodyPart.raw($0) }))
                        Stepper("Durée : \(minutes) min", value: $minutes, in: 20...150, step: 5).font(.subheadline)
                    }
                    if !list.isEmpty {
                        HStack {
                            SectionTitle(title: "\(list.count) exercices")
                            Button { variant += 1 } label: { Label("Autre proposition", systemImage: "arrow.triangle.2.circlepath") }
                                .font(.subheadline.weight(.semibold))
                        }
                        ForEach(Array(list.enumerated()), id: \.offset) { _, e in
                            HStack {
                                Text(e.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Spacer()
                                Text("\(e.sets) × \(e.repMin)-\(e.repMax)").mono(13).foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .glass(cornerRadius: 14)
                        }
                    }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("Nouvelle séance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        context.insert(WorkoutTemplate(name: name, subtitle: MuscleSession.subtitle(parts), symbol: "star.fill",
                                                       order: order, isOptional: false, exercises: list))
                        try? context.save()
                        dismiss()
                    }
                    .disabled(list.isEmpty)
                }
            }
        }
    }
}
