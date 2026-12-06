import SwiftUI

/// Guided 7-7-7-7 set: 7 full reps, 7 partial reps, 7 seconds held at the hardest point, 7 full reps.
struct SevensGuideSheet: View {
    let exerciseName: String
    let weight: Double
    let unit: String
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var phase = 0
    @State private var count = 0
    @State private var holdStart: Date?

    private struct Phase {
        let title: String
        let detail: String
        let hold: Bool
    }

    private let phases = [
        Phase(title: "7 reps complètes", detail: "Amplitude complète, montée et descente contrôlées.", hold: false),
        Phase(title: "7 demi-reps", detail: "Seulement la moitié la plus dure du mouvement, sans pause.", hold: false),
        Phase(title: "Bloque 7 secondes", detail: "Tiens la charge immobile au point le plus dur, muscle contracté.", hold: true),
        Phase(title: "7 reps complètes", detail: "Les dernières : amplitude complète, finis fort.", hold: false),
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text(exerciseName).font(.headline).foregroundStyle(.white)
                    Text("\(Fmt.kg(weight)) \(unit)").font(.subheadline).foregroundStyle(JarvisPalette.gold)
                }
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { i in
                        Capsule().fill(i < phase ? JarvisPalette.green : i == phase ? JarvisPalette.gold : Color.white.opacity(0.12))
                            .frame(height: 6)
                    }
                }
                if phase < phases.count {
                    let p = phases[phase]
                    Text("\(phase + 1)/4").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                    Text(p.title.uppercased()).hud(26, .heavy).foregroundStyle(JarvisPalette.gold).multilineTextAlignment(.center)
                    Text(p.detail).font(.subheadline).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
                    if p.hold { holdView } else { repCounter }
                } else {
                    Image(systemName: "flame.fill").font(.system(size: 64)).foregroundStyle(JarvisPalette.gold).glow(JarvisPalette.gold)
                    Text("28 répétitions de torture terminées !").font(.title3.weight(.bold)).foregroundStyle(.white).multilineTextAlignment(.center)
                    Button("Valider la série") {
                        onDone()
                        dismiss()
                    }
                    .buttonStyle(.neon(JarvisPalette.green))
                }
                Spacer()
            }
            .padding(24)
            .background(JarvisBackground())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .onAppear { VoiceCoach.shared.say("Méthode 7, 7, 7, 7. \(phases[0].title).") }
        }
    }

    /// Tap anywhere on the big circle at each rep.
    private var repCounter: some View {
        VStack(spacing: 16) {
            Button {
                count += 1
                Haptic.tap()
                if count >= 7 { next() }
            } label: {
                ZStack {
                    Circle().stroke(JarvisPalette.gold.opacity(0.2), lineWidth: 10)
                    Circle().trim(from: 0, to: Double(count) / 7).stroke(JarvisPalette.gold, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text("\(count)").mono(64, .heavy).foregroundStyle(.white)
                        Text("touche à chaque rep").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 200, height: 200)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Répétition \(count) sur 7, touche pour compter")
            Button("Phase suivante") { next() }.font(.subheadline.weight(.semibold))
        }
    }

    private var holdView: some View {
        VStack(spacing: 16) {
            if let start = holdStart {
                TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                    let left = max(0, 7 - ctx.date.timeIntervalSince(start))
                    ZStack {
                        Circle().stroke(JarvisPalette.red.opacity(0.2), lineWidth: 10)
                        Circle().trim(from: 0, to: left / 7).stroke(JarvisPalette.red, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(left.rounded(.up)))").mono(72, .heavy).foregroundStyle(.white)
                    }
                    .frame(width: 200, height: 200)
                    .onChange(of: left == 0) { if left == 0 { next() } }
                }
            } else {
                Button {
                    holdStart = .now
                    VoiceCoach.shared.say("Bloque ! Sept secondes.")
                } label: {
                    Label("Je bloque : lancer les 7 s", systemImage: "timer")
                }
                .buttonStyle(.neon(JarvisPalette.red))
            }
        }
    }

    private func next() {
        guard phase < phases.count else { return }
        phase += 1
        count = 0
        holdStart = nil
        Haptic.success()
        if phase < phases.count {
            VoiceCoach.shared.say(phases[phase].title + ".")
        } else {
            VoiceCoach.shared.say("Terminé ! Bravo.")
        }
    }
}
