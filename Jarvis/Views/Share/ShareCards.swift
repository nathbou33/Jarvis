import SwiftUI

/// Renders a SwiftUI card into a shareable image (1080 × 1350, Instagram portrait).
@MainActor
enum ShareRenderer {
    static func image<V: View>(_ view: V) -> Image? {
        let renderer = ImageRenderer(content: view.frame(width: 360, height: 450).environment(\.colorScheme, .dark))
        renderer.scale = 3
        guard let ui = renderer.uiImage else { return nil }
        return Image(uiImage: ui)
    }
}

/// Background shared by every card.
private struct CardBackdrop: View {
    var tint: Color = JarvisPalette.cyan

    var body: some View {
        ZStack {
            JarvisPalette.ink
            RadialGradient(colors: [JarvisPalette.blue.opacity(0.55), .clear], center: .top, startRadius: 0, endRadius: 360)
            RadialGradient(colors: [tint.opacity(0.25), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 300)
            Canvas { ctx, size in
                var p = Path()
                var x: CGFloat = 0
                while x <= size.width { p.move(to: .init(x: x, y: 0)); p.addLine(to: .init(x: x, y: size.height)); x += 24 }
                var y: CGFloat = 0
                while y <= size.height { p.move(to: .init(x: 0, y: y)); p.addLine(to: .init(x: size.width, y: y)); y += 24 }
                ctx.stroke(p, with: .color(JarvisPalette.cyan.opacity(0.05)), lineWidth: 0.5)
            }
        }
    }
}

private struct CardFooter: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "circle.hexagongrid.fill").foregroundStyle(JarvisPalette.cyan)
            Text("JARVIS").font(.system(size: 12, weight: .heavy)).fontWidth(.expanded).foregroundStyle(.white)
            Spacer()
            Text("Coach de musculation").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
        }
    }
}

/// End-of-workout card.
struct SessionShareCard: View {
    let summary: WorkoutSummary
    let level: Gamification.LevelInfo?

    var body: some View {
        ZStack {
            CardBackdrop(tint: summary.prs.isEmpty ? JarvisPalette.cyan : JarvisPalette.gold)
            VStack(alignment: .leading, spacing: 14) {
                Text(summary.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR"))).uppercased())
                    .font(.system(size: 10, weight: .semibold)).fontWidth(.expanded).kerning(1.2).foregroundStyle(JarvisPalette.cyan)
                Text(summary.name).font(.system(size: 28, weight: .heavy)).fontWidth(.expanded).foregroundStyle(.white)
                HStack(spacing: 10) {
                    tile(Fmt.clock(summary.duration), "Durée", JarvisPalette.cyan)
                    tile("\(summary.sets)", "Séries", JarvisPalette.green)
                    tile(summary.volume >= 1000 ? String(format: "%.1f t", summary.volume / 1000).replacingOccurrences(of: ".", with: ",") : "\(Int(summary.volume)) kg",
                         "Soulevés", JarvisPalette.gold)
                }
                if !summary.prs.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("NOUVEAUX RECORDS", systemImage: "trophy.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(JarvisPalette.gold)
                        ForEach(summary.prs.prefix(4)) { p in
                            HStack {
                                Text(summary.scores.count > 1 ? "\(p.who) · \(p.name)" : p.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                                Spacer()
                                Text("\(Fmt.kg(p.weight)) × \(p.reps)").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(JarvisPalette.gold)
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(JarvisPalette.gold.opacity(0.1)))
                }
                if summary.scores.count > 1 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CREW").font(.system(size: 11, weight: .bold)).fontWidth(.expanded).foregroundStyle(JarvisPalette.green)
                        ForEach(Array(summary.scores.prefix(4).enumerated()), id: \.offset) { i, s in
                            HStack {
                                Text("\(i + 1). \(s.name)").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                Spacer()
                                Text("\(Int(s.volume)) kg").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(JarvisPalette.green)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                if let level {
                    HStack {
                        Text("NIVEAU \(level.level) · \(level.rank.uppercased())").font(.system(size: 11, weight: .heavy)).fontWidth(.expanded).foregroundStyle(level.color)
                        Spacer()
                        Text("+\(summary.xp) XP").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(JarvisPalette.cyan)
                    }
                }
                CardFooter()
            }
            .padding(24)
        }
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 10)).foregroundStyle(color)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.4)))
    }
}

/// A single personal record.
struct PRShareCard: View {
    let exercise: String
    let weight: Double
    let reps: Int
    let oneRM: Double
    let date: Date

    var body: some View {
        ZStack {
            CardBackdrop(tint: JarvisPalette.gold)
            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "trophy.fill").font(.system(size: 54)).foregroundStyle(JarvisPalette.gold).shadow(color: JarvisPalette.gold.opacity(0.7), radius: 18)
                Text("NOUVEAU RECORD").font(.system(size: 12, weight: .heavy)).fontWidth(.expanded).kerning(2).foregroundStyle(JarvisPalette.gold)
                Text(exercise).font(.system(size: 22, weight: .bold)).fontWidth(.expanded).foregroundStyle(.white).multilineTextAlignment(.center)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.kg(weight, unit: false)).font(.system(size: 76, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        .shadow(color: JarvisPalette.gold.opacity(0.6), radius: 14)
                    Text("kg").font(.title2.weight(.bold)).foregroundStyle(.white.opacity(0.7))
                }
                Text("× \(reps) rep\(reps > 1 ? "s" : "")").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(JarvisPalette.cyan)
                if reps > 1 {
                    Text("1RM estimé : \(Fmt.kg(oneRM.rounded()))").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                }
                Text(date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR")))).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                Spacer()
                CardFooter()
            }
            .padding(24)
        }
    }
}

/// Level card for the achievements screen.
struct LevelShareCard: View {
    let level: Gamification.LevelInfo
    let sessions: Int
    let badges: Int

    var body: some View {
        ZStack {
            CardBackdrop(tint: level.color)
            VStack(spacing: 18) {
                Spacer()
                ZStack {
                    Circle().stroke(level.color.opacity(0.2), lineWidth: 12)
                    Circle().trim(from: 0, to: level.progress).stroke(level.color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90)).shadow(color: level.color.opacity(0.7), radius: 12)
                    VStack(spacing: 0) {
                        Text("\(level.level)").font(.system(size: 64, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        Text("NIVEAU").font(.system(size: 10, weight: .bold)).fontWidth(.expanded).foregroundStyle(level.color)
                    }
                }
                .frame(width: 170, height: 170)
                Text(level.rank.uppercased()).font(.system(size: 26, weight: .heavy)).fontWidth(.expanded).foregroundStyle(level.color)
                HStack(spacing: 24) {
                    VStack { Text("\(sessions)").font(.title2.bold()).foregroundStyle(.white); Text("séances").font(.caption).foregroundStyle(.white.opacity(0.6)) }
                    VStack { Text("\(badges)").font(.title2.bold()).foregroundStyle(.white); Text("badges").font(.caption).foregroundStyle(.white.opacity(0.6)) }
                    VStack { Text("\(level.xp)").font(.title2.bold()).foregroundStyle(.white); Text("XP").font(.caption).foregroundStyle(.white.opacity(0.6)) }
                }
                Spacer()
                CardFooter()
            }
            .padding(24)
        }
    }
}

/// Share button that renders the card when tapped.
struct ShareCardButton<Card: View>: View {
    let title: String
    let card: () -> Card
    @State private var image: Image?

    init(_ title: String = "Partager", @ViewBuilder card: @escaping () -> Card) {
        self.title = title
        self.card = card
    }

    var body: some View {
        Group {
            if let image {
                ShareLink(item: image, preview: SharePreview("Jarvis", image: image)) {
                    Label(title, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
            } else {
                ProgressView()
            }
        }
        .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
        .onAppear { image = ShareRenderer.image(card()) }
    }
}
