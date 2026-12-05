import SwiftUI
import SwiftData

/// Which muscles are recovered, which need rest, which have been forgotten.
struct RecoveryMapCard: View {
    let sessions: [WorkoutSession]
    var compact = false

    private static let shown: [MuscleGroup] = [.chest, .back, .shoulders, .rearDelts, .biceps, .triceps, .traps, .abs,
                                               .quads, .hamstrings, .glutes, .calves, .lowerBack, .obliques, .forearms, .adductors]

    var body: some View {
        let states = OfflineCoach.recovery(sessions: sessions)
        let list = Self.shown.compactMap { m in states.first { $0.muscle == m } }
        let visible = compact ? Array(list.prefix(12)) : list
        Card(tint: JarvisPalette.green) {
            HStack {
                HUDLabel("Récupération musculaire", color: JarvisPalette.green)
                Spacer()
                let ready = list.filter { $0.recovery >= .ready }.count
                Text("\(ready)/\(list.count) prêts").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                ForEach(visible) { s in cell(s) }
            }
            HStack(spacing: 12) {
                legend(JarvisPalette.red, "Récupère")
                legend(JarvisPalette.gold, "Presque")
                legend(JarvisPalette.green, "Prêt")
                legend(JarvisPalette.cyan, "Oublié")
            }
            .font(.caption2)
        }
    }

    static func color(_ r: OfflineCoach.Recovery) -> Color {
        switch r {
        case .fresh: JarvisPalette.red
        case .recovering: JarvisPalette.gold
        case .ready: JarvisPalette.green
        case .rested: JarvisPalette.cyan
        }
    }

    private func cell(_ s: OfflineCoach.MuscleState) -> some View {
        let c = Self.color(s.recovery)
        return VStack(alignment: .leading, spacing: 4) {
            Text(s.muscle.label).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(c).frame(width: g.size.width * max(0.06, s.fill))
                }
            }
            .frame(height: 5)
            Text(s.lastTrained.map { Self.ago($0) } ?? "jamais").font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(c.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(c.opacity(0.3)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(s.muscle.label) : \(s.recovery.label)")
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 6, height: 6); Text(t).foregroundStyle(.secondary) }
    }

    static func ago(_ d: Date) -> String {
        let h = Int(Date().timeIntervalSince(d) / 3600)
        if h < 24 { return "il y a \(max(1, h)) h" }
        let days = h / 24
        return days == 1 ? "hier" : "il y a \(days) j"
    }
}

/// Jarvis' analyses that work without an API key.
struct InsightsList: View {
    let insights: [OfflineCoach.Insight]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(insights) { i in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: i.symbol).font(.title3).foregroundStyle(color(i.kind)).frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(i.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text(i.text).font(.caption).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass(cornerRadius: 16, tint: color(i.kind))
            }
        }
    }

    private func color(_ k: OfflineCoach.Insight.Kind) -> Color {
        switch k {
        case .good: JarvisPalette.green
        case .warning: JarvisPalette.gold
        case .info: JarvisPalette.cyan
        case .record: JarvisPalette.gold
        }
    }
}
