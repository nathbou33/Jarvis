import SwiftUI
import SwiftData

struct HomeView: View {
    @Binding var tab: AppTab
    @Environment(WorkoutEngine.self) private var engine
    @Query private var profiles: [Profile]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(sort: \PersonalRecord.date, order: .reverse) private var records: [PersonalRecord]
    @Query(sort: \BodyEntry.date, order: .reverse) private var body_: [BodyEntry]
    @State private var showSettings = false
    @State private var showImport = false
    @State private var showPercent = false
    @State private var showFriends = false
    @State private var preparing: WorkoutTemplate?
    @Query(sort: \NutritionDay.day, order: .reverse) private var nutrition: [NutritionDay]
    @AppStorage(Prefs.minutesKey) private var minutes = 60

    private var profile: Profile? { profiles.first }
    private var target: Int { profile?.weeklyTarget ?? 3 }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        let hello = h < 6 ? "Bonne nuit" : h < 18 ? "Bonjour" : "Bonsoir"
        let n = profile?.name ?? ""
        return n.isEmpty ? hello : "\(hello), \(n)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    reactor
                    nextWorkout
                    StrengthRankCard()
                    levelCard
                    stats
                    quickActions
                    RecoveryMapCard(sessions: sessions, compact: true)
                    nutritionCard
                    lastRecord
                    bodyCard
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .background(JarvisBackground())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill") }
                        .accessibilityLabel("Réglages")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showImport) { PhotoImportView() }
            .sheet(isPresented: $showPercent) { PercentSheet(exerciseID: "bench", onApply: nil) }
            .sheet(isPresented: $showFriends) { FriendsView() }
            .sheet(item: $preparing) { t in PrepareWorkoutView(template: t) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HUDLabel(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR"))))
            Text(greeting).hud(28, .heavy).foregroundStyle(.white)
        }
        .padding(.top, 4)
    }

    private var reactor: some View {
        let done = Brain.mainSessions(inWeekOf: .now, sessions: sessions).count
        let streak = Brain.streak(sessions: sessions, target: target)
        let legs = sessions.contains { $0.isOptional && $0.date >= Brain.weekStart() }
        return HStack(spacing: 18) {
            ArcReactor(done: done, target: target, size: 190)
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(streak)").mono(30, .bold).foregroundStyle(JarvisPalette.gold).glow(JarvisPalette.gold, radius: 8)
                    Text(streak > 1 ? "semaines complètes d'affilée" : "semaine complète d'affilée").font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Label(legs ? "Jambes faites" : "Jambes en option", systemImage: legs ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(legs ? JarvisPalette.green : .secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    @ViewBuilder private var nextWorkout: some View {
        if let w = engine.active {
            Card(tint: JarvisPalette.green) {
                HUDLabel("Séance en cours", color: JarvisPalette.green)
                Text(w.name).hud(22).foregroundStyle(.white)
                ProgressView(value: Double(w.doneSets), total: Double(max(1, w.allSets))).tint(JarvisPalette.green)
                Button("Reprendre la séance") { tab = .workout }.buttonStyle(.neon(JarvisPalette.green))
            }
        } else if let next = Brain.nextTemplate(templates, sessions: sessions) {
            Card {
                HUDLabel("Prochaine séance")
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(next.name).hud(24).foregroundStyle(.white)
                        Text(next.subtitle).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: next.symbol).font(.system(size: 30)).foregroundStyle(JarvisPalette.cyan).glow()
                }
                Text(next.exercises.prefix(4).map(\.name).joined(separator: " · ") + (next.exercises.count > 4 ? " …" : ""))
                    .font(.footnote).foregroundStyle(.secondary)
                HStack {
                    Label("\(next.exercises.count) exercices", systemImage: "list.bullet")
                    Spacer()
                    Label("\(minutes) min · ajustable", systemImage: "clock")
                }
                .font(.caption).foregroundStyle(JarvisPalette.cyan.opacity(0.9))
                Button("Préparer la séance") { preparing = next }
                .buttonStyle(.neon)
                Button { tab = .workout } label: {
                    Label("Choisir mes muscles", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
                }
                .buttonStyle(.neon(JarvisPalette.gold, filled: false))
            }
        } else {
            EmptyState(symbol: "list.bullet.rectangle", title: "Pas de programme", text: "Génère ton programme dans les réglages.")
        }
    }

    private var stats: some View {
        let weekVolume = Brain.mainSessions(inWeekOf: .now, sessions: sessions).reduce(0) { $0 + $1.volume }
            + sessions.filter { $0.isOptional && $0.date >= Brain.weekStart() }.reduce(0) { $0 + $1.volume }
        let monthPRs = records.filter { $0.date >= (Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now) }.count
        return HStack(spacing: 12) {
            StatTile(value: weekVolume >= 1000 ? String(format: "%.1f t", weekVolume / 1000).replacingOccurrences(of: ".", with: ",") : "\(Int(weekVolume)) kg",
                     label: "Volume semaine")
            StatTile(value: "\(monthPRs)", label: "Records 30 j", color: JarvisPalette.gold)
            StatTile(value: "\(sessions.count)", label: "Séances", color: JarvisPalette.green)
        }
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Outils")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                action("percent", "Séries à \(Int(((profile?.defaultPercent ?? 0.65) * 100).rounded())) %", JarvisPalette.cyan) { showPercent = true }
                action("camera.viewfinder", "PR par photo", JarvisPalette.gold) { showImport = true }
                action("person.2.fill", "Amis & séances à plusieurs", JarvisPalette.green) { showFriends = true }
                action("waveform.circle", "Demander à Titan", CrewColors.color(3)) { tab = .coach }
            }
        }
    }

    private func action(_ symbol: String, _ title: String, _ color: Color, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(color).glow(color, radius: 6)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 86)
            .glass(cornerRadius: 18, tint: color)
        }
        .buttonStyle(.plain)
    }

    private var levelCard: some View {
        let xp = Gamification.totalXP(sessions: sessions, records: records, profile: profile)
        let level = Gamification.level(xp: xp)
        let weekly = Gamification.challenges(sessions: sessions, records: records, profile: profile)
        return NavigationLink {
            AchievementsView()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().stroke(level.color.opacity(0.2), lineWidth: 5)
                        Circle().trim(from: 0, to: level.progress).stroke(level.color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(level.level)").mono(20, .heavy).foregroundStyle(.white)
                    }
                    .frame(width: 54, height: 54)
                    .glow(level.color, radius: 6)
                    VStack(alignment: .leading, spacing: 3) {
                        HUDLabel("Niveau \(level.level) · \(level.rank)", color: level.color)
                        Text("\(level.next - level.xp) XP avant le niveau \(level.level + 1)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    ForEach(weekly) { c in
                        VStack(spacing: 6) {
                            ZStack {
                                Circle().stroke(Color.white.opacity(0.1), lineWidth: 3)
                                Circle().trim(from: 0, to: min(1, c.progress)).stroke(c.done ? JarvisPalette.green : JarvisPalette.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                Image(systemName: c.done ? "checkmark" : c.symbol).font(.caption.weight(.bold))
                                    .foregroundStyle(c.done ? JarvisPalette.green : .white)
                            }
                            .frame(width: 36, height: 36)
                            Text(c.title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
            .glass(cornerRadius: 22, tint: level.color)
        }
        .buttonStyle(.plain)
    }

    private var nutritionCard: some View {
        let goal = NutritionPlan.targets(bodyWeight: body_.first { $0.weight != nil }?.weight, goal: profile?.goal ?? .muscle)
        let today = nutrition.first { Calendar.current.isDateInToday($0.day) }
        let protein = today?.protein ?? 0
        return NavigationLink {
            NutritionView()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(JarvisPalette.green.opacity(0.2), lineWidth: 5)
                    Circle().trim(from: 0, to: min(1, protein / max(1, goal.protein)))
                        .stroke(JarvisPalette.green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "fork.knife").foregroundStyle(JarvisPalette.green)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nutrition").font(.headline).foregroundStyle(.white)
                    Text("Protéines \(Int(protein))/\(Int(goal.protein)) g · \(Int(today?.kcal ?? 0))/\(Int(goal.kcal)) kcal")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .glass(cornerRadius: 18, tint: JarvisPalette.green)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var lastRecord: some View {
        if let r = records.first {
            Card(tint: JarvisPalette.gold) {
                HUDLabel("Dernier record", color: JarvisPalette.gold)
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.exerciseName).font(.headline).foregroundStyle(.white)
                        Text("\(r.date.dayLabel) · \(r.source.label)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Fmt.kg(r.weight)) × \(r.reps)").mono(20, .bold).foregroundStyle(JarvisPalette.gold)
                        Text("1RM ≈ \(Fmt.kg(r.oneRM.rounded()))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var bodyCard: some View {
        NavigationLink {
            BodyView()
        } label: {
            HStack {
                Image(systemName: "figure.arms.open").font(.title2).foregroundStyle(JarvisPalette.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Corps & photos").font(.headline).foregroundStyle(.white)
                    Text(body_.first?.weight.map { "Dernier poids : \(Fmt.kg($0))" } ?? "Poids, mensurations, photos avant/après")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .glass(cornerRadius: 18)
        }
        .buttonStyle(.plain)
    }
}
