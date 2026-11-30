import SwiftUI

/// Étape 4 : le bilan de l'activité, kilomètre par kilomètre.
struct SummaryView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmDelete = false

    var body: some View {
        if let a = model.summary {
            VStack(alignment: .leading, spacing: 14) {
                HeaderBar(title: a.name, subtitle: subtitle(a), backSymbol: "xmark", back: { model.closeSummary() }) {
                    EmptyView()
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    StatTile(value: Format.decimal(a.distance / 1000, 2), label: "km")
                    StatTile(value: Format.clock(a.duration), label: "durée")
                    StatTile(value: a.sport.usesPace ? Format.pace(1000 / max(a.averageSpeed, 0.01)) : Format.speed(a.averageSpeed * 3.6),
                             label: a.sport.usesPace ? "allure moy. /km" : "km/h moy.")
                    StatTile(value: Format.gap(a.delta), label: a.delta > 0 ? "de retard sur l’objectif" : "d’avance sur l’objectif",
                             tint: a.delta > 0 ? Color.orange : Color.green)
                }

                if !a.splits.isEmpty {
                    SplitsView(activity: a)
                }

                HStack(spacing: 8) {
                    ShareLink(item: model.gpx(for: a), preview: SharePreview(a.name, image: Image(systemName: "figure.run"))) {
                        Label("GPX pour Strava", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.headline)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Supprimer l’activité")
                }
                .controlSize(.large)
            }
            .confirmationDialog("Supprimer cette activité ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) { model.delete(a) }
            }
        }
    }

    private func subtitle(_ a: Activity) -> String {
        "\(a.sport.emoji) " + a.date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(Locale(identifier: "fr_FR")))
    }
}

struct SplitsView: View {
    let activity: Activity

    var body: some View {
        let fastest = activity.splits.min() ?? 1
        let target = activity.splitKm * 1000 / (activity.targetSpeedKmh / 3.6)
        VStack(spacing: 6) {
            ForEach(Array(activity.splits.enumerated()), id: \.offset) { index, seconds in
                HStack(spacing: 10) {
                    Text("km \(Format.decimal(Double(index + 1) * activity.splitKm, 0))")
                        .font(.footnote.monospacedDigit())
                        .frame(width: 52, alignment: .leading)
                    GeometryReader { geo in
                        Capsule()
                            .fill(seconds > target ? Color(uiColor: .systemGray3) : Color.accentColor)
                            .frame(width: max(14, geo.size.width * fastest / seconds), height: 8)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(height: 14)
                    Text(activity.sport.usesPace
                         ? Format.pace(seconds / activity.splitKm)
                         : "\(Format.speed(activity.splitKm / (seconds / 3600))) km/h")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .frame(width: 64, alignment: .trailing)
                }
            }
        }
    }
}
