import SwiftUI

/// Étape 3 : la sortie en direct, comme un GPS : temps restant, arrivée, km faits et restants.
struct LiveView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmStop = false
    @State private var confirmHome = false

    var body: some View {
        @Bindable var model = model
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let s = model.liveStats(at: context.date)
            let sport = model.live?.plan.sport ?? .run
            VStack(alignment: .leading, spacing: 12) {
                if let s { etaRow(s, now: context.date) }

                ProgressView(value: s?.progress ?? 0)
                    .tint(Theme.accent)

                HStack(spacing: 8) {
                    StatTile(value: Format.clock(s?.elapsed ?? 0), label: model.isPaused ? "en pause" : "chrono",
                             tint: model.isPaused ? Color.orange : nil)
                    StatTile(value: Format.decimal((s?.distance ?? 0) / 1000, 2), label: "km faits")
                    StatTile(value: paceText(s, sport: sport), label: sport.usesPace ? "allure /km" : "km/h moy.")
                    deltaTile(s)
                }

                if let off = s?.offRoute, off > 0, !(model.live?.rerouting ?? false) {
                    Label("Tu es à \(Int(off.rounded())) m du parcours", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }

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

                HStack(spacing: 8) {
                    RoundAction(symbol: "house.fill", title: model.live?.returningHome == true ? "Retour" : "Rentrer") { confirmHome = true }
                    RoundAction(symbol: "music.note", title: "Musique", tint: model.settings.musicApp?.tint) { model.launchMusic() }
                    RoundAction(symbol: model.guidanceEnabled ? "arrow.triangle.turn.up.right.diamond.fill" : "arrow.triangle.turn.up.right.diamond",
                                title: model.guidanceEnabled ? "Guidage" : "Sans guidage",
                                tint: model.guidanceEnabled ? Theme.accent : Color.secondary) { model.guidanceEnabled.toggle() }
                    RoundAction(symbol: model.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                                title: model.voiceEnabled ? "Voix" : "Muet",
                                tint: model.voiceEnabled ? Theme.accent : Color.secondary) { model.voiceEnabled.toggle() }
                }
            }
        }
        .confirmationDialog("Terminer l’activité ?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Terminer et enregistrer") { model.finishLive() }
            Button("Continuer", role: .cancel) {}
        }
        .confirmationDialog("Rentrer au départ par le plus court ?", isPresented: $confirmHome, titleVisibility: .visible) {
            Button("Me ramener au départ") { model.returnHome() }
            Button("Continuer le parcours", role: .cancel) {}
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: model.splitCount)
    }

    /// Comme dans Plans : temps restant, heure d'arrivée, distance restante.
    @ViewBuilder
    private func etaRow(_ s: LiveStats, now: Date) -> some View {
        let left = model.timeRemaining(s)
        HStack(alignment: .top) {
            etaCell(value: left.map { Format.duration($0) } ?? "–", label: "restantes", tint: Color.green)
            Spacer()
            etaCell(value: left.map { now.addingTimeInterval($0).formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR"))) } ?? "–",
                    label: "arrivée", tint: nil)
            Spacer()
            etaCell(value: s.remaining.map { Format.distance($0, digits: 1) } ?? "–", label: "restants", tint: nil)
        }
    }

    private func etaCell(value: String, label: String, tint: Color?) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint ?? .primary)
                .contentTransition(.numericText())
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
    }

    private func paceText(_ s: LiveStats?, sport: Sport) -> String {
        guard let s, s.averageSpeed > 0.3 else { return sport.usesPace ? "–:––" : "–" }
        return sport.usesPace ? Format.pace(1000 / s.averageSpeed) : Format.speed(s.averageSpeed * 3.6)
    }

    @ViewBuilder
    private func deltaTile(_ s: LiveStats?) -> some View {
        if let s, s.distance >= 100 {
            StatTile(value: Format.gap(s.delta), label: s.delta > 0 ? "retard" : "avance", tint: s.delta > 0 ? Color.orange : Color.green)
        } else {
            StatTile(value: "–", label: "objectif")
        }
    }
}

/// Petit bouton rond avec sa légende.
struct RoundAction: View {
    let symbol: String
    let title: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint ?? Theme.accent)
                    .frame(width: 48, height: 48)
                    .background((tint ?? Theme.accent).opacity(0.12), in: Circle())
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Bandeau du haut pendant la sortie, comme un GPS : la prochaine instruction.
struct NavBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.live?.rerouting == true {
            HStack(spacing: 12) {
                ProgressView().tint(.white)
                Text("Recalcul de l’itinéraire…").font(.headline)
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(Theme.navBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        } else if let next = model.nextManeuver {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    Image(systemName: next.maneuver.symbol)
                        .font(.system(size: 34, weight: .bold))
                        .frame(width: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.maneuver.kind == .arrive ? Navigation.shortDistance(next.distance) + " avant l’arrivée"
                                                           : Navigation.shortDistance(next.distance))
                            .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                        Text(next.maneuver.kind == .arrive ? (model.live?.returningHome == true ? "Retour au départ" : "Fin du parcours")
                                                           : next.maneuver.instruction)
                            .font(.headline)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                if let then = model.thenManeuver {
                    Label("Puis \(then.action.prefix(1).lowercased() + then.action.dropFirst())", systemImage: then.symbol)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.15), in: Capsule())
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(Theme.navBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            .animation(.snappy, value: next.maneuver.id)
            .accessibilityElement(children: .combine)
        }
    }
}
