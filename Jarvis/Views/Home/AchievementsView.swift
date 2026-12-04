import SwiftUI
import SwiftData

/// Level, weekly challenges and badges.
struct AchievementsView: View {
    @Query private var profiles: [Profile]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \PersonalRecord.date, order: .reverse) private var records: [PersonalRecord]
    @Query private var nutrition: [NutritionDay]
    @Query(sort: \BodyEntry.date, order: .reverse) private var bodyEntries: [BodyEntry]
    @State private var selected: Gamification.Badge?

    var body: some View {
        let profile = profiles.first
        let level = Gamification.level(xp: Gamification.totalXP(sessions: sessions, records: records, profile: profile))
        let goal = NutritionPlan.targets(bodyWeight: bodyEntries.first { $0.weight != nil }?.weight, goal: profile?.goal ?? .muscle).protein
        let badges = Gamification.badges(sessions: sessions, records: records, nutrition: nutrition, profile: profile, proteinGoal: goal)
        let earned = badges.filter(\.earned)
        let weekly = Gamification.challenges(sessions: sessions, records: records, profile: profile)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(level.color.opacity(0.18), lineWidth: 14)
                        Circle().trim(from: 0, to: level.progress)
                            .stroke(level.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .glow(level.color, radius: 10)
                        VStack(spacing: 0) {
                            Text("\(level.level)").mono(60, .heavy).foregroundStyle(.white)
                            Text("NIVEAU").font(.caption2.weight(.bold)).fontWidth(.expanded).foregroundStyle(level.color)
                        }
                    }
                    .frame(width: 180, height: 180)
                    Text(level.rank.uppercased()).hud(26, .heavy).foregroundStyle(level.color)
                    Text("\(level.xp) XP · encore \(level.next - level.xp) XP pour le niveau \(level.level + 1)")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

                Card {
                    HUDLabel("Comment gagner de l'XP")
                    Text("Séance terminée +60 · chaque série +4 · chaque tonne +6 · record +40 · séance entre amis +30 · séance finie dans le temps prévu +20 · défi de la semaine réussi +75 · record saisi à la main ou par photo +10.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                SectionTitle(title: "Défis de la semaine", trailing: "\(weekly.filter(\.done).count)/\(weekly.count)")
                ForEach(weekly) { c in
                    HStack(spacing: 14) {
                        Image(systemName: c.done ? "checkmark.seal.fill" : c.symbol)
                            .font(.title3)
                            .foregroundStyle(c.done ? JarvisPalette.green : JarvisPalette.cyan)
                            .frame(width: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(c.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Spacer()
                                Text(c.value).mono(13, .bold).foregroundStyle(c.done ? JarvisPalette.green : .secondary)
                            }
                            Text(c.detail).font(.caption).foregroundStyle(.secondary)
                            ProgressView(value: min(1, c.progress)).tint(c.done ? JarvisPalette.green : JarvisPalette.cyan)
                        }
                    }
                    .padding(14)
                    .glass(cornerRadius: 16, tint: c.done ? JarvisPalette.green : JarvisPalette.cyan)
                }

                SectionTitle(title: "Badges", trailing: "\(earned.count)/\(badges.count)")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(badges) { b in
                        Button { selected = b } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle().fill(b.earned ? b.color.opacity(0.18) : Color.white.opacity(0.04))
                                    Circle().trim(from: 0, to: min(1, b.progress))
                                        .stroke(b.earned ? b.color : Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                    Image(systemName: b.earned ? b.symbol : "lock.fill")
                                        .font(.title2)
                                        .foregroundStyle(b.earned ? b.color : Color.white.opacity(0.3))
                                }
                                .frame(width: 64, height: 64)
                                .glow(b.earned ? b.color : .clear, radius: 6)
                                Text(b.title).font(.caption2.weight(.semibold))
                                    .foregroundStyle(b.earned ? .white : .secondary)
                                    .multilineTextAlignment(.center).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, minHeight: 110)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(b.title), \(b.earned ? "obtenu" : "\(Int(b.progress * 100)) %")")
                    }
                }

                ShareCardButton("Partager mon niveau") {
                    LevelShareCard(level: level, sessions: sessions.count, badges: earned.count)
                }
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationTitle("Progression")
        .navigationBarTitleDisplayMode(.inline)
        .alert(selected?.title ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
            Button("OK") { selected = nil }
        } message: {
            if let b = selected {
                Text(b.earned ? "Obtenu ! \(b.detail)" : "\(b.detail)\nProgression : \(Int(min(1, b.progress) * 100)) %")
            }
        }
    }
}
