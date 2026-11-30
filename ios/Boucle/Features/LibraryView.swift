import SwiftUI

/// « Mes parcours » enregistrés et historique des activités.
struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Afficher", selection: $tab) {
                        Text("Parcours").tag(0)
                        Text("Activités").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if tab == 0 {
                    if model.savedRoutes.isEmpty {
                        empty("Aucun parcours enregistré", "Génère un parcours puis touche le signet pour le garder ici.", symbol: "bookmark")
                    }
                    ForEach(model.savedRoutes) { route in
                        Button { model.open(route) } label: {
                            row(symbol: route.sport.symbol, title: route.name,
                                subtitle: [Format.distance(route.distance, digits: 1),
                                           route.elevation.map { "D+ \(Int($0.gain)) m" },
                                           route.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR")))]
                                    .compactMap { $0 }.joined(separator: " · "))
                        }
                        .swipeActions {
                            Button("Supprimer", role: .destructive) { model.delete(route) }
                        }
                    }
                } else {
                    if model.activities.isEmpty {
                        empty("Aucune activité", "Lance un parcours avec « Démarrer » : ton activité apparaîtra ici.", symbol: "figure.run")
                    }
                    ForEach(model.activities) { activity in
                        Button { model.open(activity) } label: {
                            row(symbol: activity.sport.symbol, title: "\(activity.name) · \(Format.distance(activity.distance, digits: 2))",
                                subtitle: activity.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "fr_FR")))
                                    + " · \(Format.clock(activity.duration)) · "
                                    + (activity.sport.usesPace ? "\(Format.pace(1000 / max(activity.averageSpeed, 0.01))) /km" : "\(Format.speed(activity.averageSpeed * 3.6)) km/h"))
                        }
                        .swipeActions {
                            Button("Supprimer", role: .destructive) { model.delete(activity) }
                        }
                    }
                }
            }
            .navigationTitle(tab == 0 ? "Mes parcours" : "Mes activités")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    private func row(symbol: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                Text(subtitle).font(.footnote.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private func empty(_ title: String, _ message: String, symbol: String) -> some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(message))
            .listRowBackground(Color.clear)
    }
}
