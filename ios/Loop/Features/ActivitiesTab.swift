import SwiftUI

/// Onglet Activités : l'historique des sorties et les parcours enregistrés.
struct ActivitiesTab: View {
    @Environment(AppModel.self) private var model
    @State private var segment = 0

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.activityPath) {
            List {
                Section {
                    Picker("Afficher", selection: $segment) {
                        Text("Sorties").tag(0)
                        Text("Parcours enregistrés").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if segment == 0 {
                    activitiesSection
                } else {
                    routesSection
                }
            }
            .navigationTitle("Activités")
            .navigationDestination(for: UUID.self) { id in
                ActivityDetailView(activityID: id)
            }
        }
    }

    @ViewBuilder
    private var activitiesSection: some View {
        if model.activities.isEmpty {
            ContentUnavailableView("Aucune sortie pour l’instant",
                                   systemImage: "figure.run",
                                   description: Text("Trace un parcours dans l’onglet Carte puis touche « Démarrer » : ta sortie apparaîtra ici."))
                .listRowBackground(Color.clear)
        } else {
            let holders = model.recordHolders
            Section {
                ForEach(model.activities) { a in
                    NavigationLink(value: a.id) {
                        ActivityRow(activity: a, holdsRecord: holders.contains(a.id))
                    }
                    .swipeActions {
                        Button("Supprimer", role: .destructive) { model.delete(a) }
                    }
                }
            } header: {
                Text("\(model.activities.count) sortie\(model.activities.count > 1 ? "s" : "") · \(Format.distance(Stats.totals(model.activities).distance, digits: 0))")
            }
        }
    }

    @ViewBuilder
    private var routesSection: some View {
        if model.savedRoutes.isEmpty {
            ContentUnavailableView("Aucun parcours enregistré",
                                   systemImage: "bookmark",
                                   description: Text("Après avoir tracé un parcours, touche le signet pour le retrouver ici."))
                .listRowBackground(Color.clear)
        } else {
            ForEach(model.savedRoutes) { route in
                Button {
                    model.open(route)
                } label: {
                    HStack(spacing: 12) {
                        RouteThumbnail(coords: route.coords)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(route.name).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                            Text([Format.distance(route.distance, digits: 1),
                                  route.elevation.map { "D+ \(Int($0.gain)) m" },
                                  route.createdAt.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR")))]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "map").foregroundStyle(Theme.accent)
                    }
                    .padding(.vertical, 2)
                }
                .swipeActions {
                    Button("Supprimer", role: .destructive) { model.delete(route) }
                }
            }
        }
    }
}

struct ActivityRow: View {
    let activity: Activity
    let holdsRecord: Bool

    var body: some View {
        HStack(spacing: 12) {
            RouteThumbnail(coords: activity.points.map(\.coordinate))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(activity.name).font(.body.weight(.semibold)).lineLimit(1)
                    if holdsRecord {
                        Image(systemName: "trophy.fill").font(.caption).foregroundStyle(.orange)
                            .accessibilityLabel("Record personnel")
                    }
                }
                Text("\(activity.sport.emoji) \(activity.shortDateText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(Format.distance(activity.distance, digits: 2)) · \(Format.clock(activity.duration)) · \(activity.paceText)")
                    .font(.footnote.weight(.medium).monospacedDigit())
            }
        }
        .padding(.vertical, 2)
    }
}
