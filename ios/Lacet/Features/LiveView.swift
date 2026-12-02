import SwiftUI

/// Étape 3 : l'activité en direct, comparée à l'objectif.
struct LiveView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmStop = false

    var body: some View {
        @Bindable var model = model
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let s = model.liveStats(at: context.date)
            let sport = model.live?.plan.sport ?? .run
            VStack(alignment: .leading, spacing: 12) {
                if let off = s?.offRoute, off > 0 {
                    Label("Tu es à \(Int(off.rounded())) m du parcours", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(Format.clock(s?.elapsed ?? 0))
                        .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                    Spacer()
                    Text(model.isPaused ? "En pause" : (model.live?.tracker.points.isEmpty ?? true) ? "Recherche GPS…" : "En cours")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(model.isPaused ? Color.orange : Color.green)
                }

                HStack(spacing: 8) {
                    StatTile(value: Format.decimal((s?.distance ?? 0) / 1000, 2), label: "km")
                    StatTile(value: paceText(s, sport: sport), label: sport.usesPace ? "allure moy. /km" : "km/h moy.")
                    deltaTile(s)
                }

                ProgressView(value: s?.progress ?? 0)
                    .tint(Color.accentColor)

                HStack {
                    if let remaining = s?.remaining { Text("Reste \(Format.distance(remaining, digits: 1))") }
                    Spacer()
                    if let projected = s?.projectedTotal, let target = s?.targetTotal, (s?.distance ?? 0) > 200 {
                        Text("Arrivée ≈ \(Format.clock(projected)) (objectif \(Format.clock(target)))")
                    } else if let target = s?.targetTotal {
                        Text("Objectif \(Format.clock(target))")
                    }
                }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Button { model.togglePause() } label: {
                        Label(model.isPaused ? "Reprendre" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        confirmStop = true
                    } label: {
                        Label("Terminer", systemImage: "stop.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
                .controlSize(.large)

                Toggle(isOn: $model.voiceEnabled) {
                    Label("Annonces vocales", systemImage: "speaker.wave.2.fill")
                        .font(.subheadline.weight(.medium))
                }
                .tint(Color.accentColor)
            }
        }
        .confirmationDialog("Terminer l’activité ?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Terminer et enregistrer") { model.finishLive() }
            Button("Continuer", role: .cancel) {}
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: model.splitCount)
    }

    private func paceText(_ s: LiveStats?, sport: Sport) -> String {
        guard let s, s.averageSpeed > 0.3 else { return sport.usesPace ? "–:––" : "–" }
        return sport.usesPace ? Format.pace(1000 / s.averageSpeed) : Format.speed(s.averageSpeed * 3.6)
    }

    @ViewBuilder
    private func deltaTile(_ s: LiveStats?) -> some View {
        if let s, s.distance >= 100 {
            StatTile(value: Format.gap(s.delta), label: s.delta > 0 ? "de retard" : "d’avance", tint: s.delta > 0 ? Color.orange : Color.green)
        } else {
            StatTile(value: "–", label: "vs objectif")
        }
    }
}
