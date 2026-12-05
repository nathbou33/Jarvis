import SwiftUI
import SwiftData
import Charts

struct StatsView: View {
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @Query private var profiles: [Profile]
    @State private var liftID = "bench"
    @State private var showPicker = false

    private struct WeekPoint: Identifiable {
        let id = UUID()
        let week: Date
        let volume: Double
        let count: Int
    }

    private var weeks: [WeekPoint] {
        let cal = Brain.calendar
        let thisWeek = Brain.weekStart()
        return (0..<12).reversed().compactMap { i -> WeekPoint? in
            guard let start = cal.date(byAdding: .day, value: -7 * i, to: thisWeek),
                  let end = cal.date(byAdding: .day, value: 7, to: start) else { return nil }
            let list = sessions.filter { $0.date >= start && $0.date < end }
            return WeekPoint(week: start, volume: list.reduce(0) { $0 + $1.volume }, count: list.count)
        }
    }

    private struct LiftPoint: Identifiable { let id = UUID(); let date: Date; let oneRM: Double }

    private var liftPoints: [LiftPoint] {
        Brain.history(liftID, sessions: sessions).map { LiftPoint(date: $0.date, oneRM: $0.sets.map(\.oneRM).max() ?? 0) }
            .filter { $0.oneRM > 0 }
            .sorted { $0.date < $1.date }
    }

    /// Exercises the user actually trained, most frequent first.
    private var trainedLifts: [ExerciseDef] {
        var count: [String: Int] = [:]
        for s in sessions { for e in s.entries { count[e.exerciseID, default: 0] += 1 } }
        return count.sorted { $0.value > $1.value }.compactMap { ExerciseLibrary.def($0.key) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Progrès").hud(32, .heavy).foregroundStyle(.white)
                    if sessions.isEmpty {
                        EmptyState(symbol: "chart.xyaxis.line", title: "Pas encore de données",
                                   text: "Termine ta première séance : Jarvis tracera tes courbes de force, ton volume et tes séries par muscle.")
                    } else {
                        totals
                        volumeChart
                        liftChart
                        muscleBalance
                        historyList
                    }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .sheet(isPresented: $showPicker) {
                ExercisePicker(title: "Courbe de force") { liftID = $0.id }
            }
            .onAppear {
                if Brain.history(liftID, sessions: sessions).isEmpty, let first = trainedLifts.first { liftID = first.id }
            }
        }
    }

    private var totals: some View {
        let month = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
        let recent = sessions.filter { $0.date >= month }
        let minutes = Int(recent.reduce(0) { $0 + $1.duration } / 60)
        return HStack(spacing: 12) {
            StatTile(value: "\(recent.count)", label: "Séances 30 j")
            StatTile(value: "\(recent.reduce(0) { $0 + $1.setCount })", label: "Séries 30 j", color: JarvisPalette.green)
            StatTile(value: "\(minutes / 60) h \(String(format: "%02d", minutes % 60))", label: "Temps 30 j", color: JarvisPalette.gold)
        }
    }

    private var volumeChart: some View {
        let target = profiles.first?.weeklyTarget ?? 3
        return Card {
            HUDLabel("Volume par semaine (kg soulevés)")
            Chart(weeks) { w in
                BarMark(x: .value("Semaine", w.week, unit: .weekOfYear), y: .value("Volume", w.volume))
                    .foregroundStyle(LinearGradient(colors: [JarvisPalette.cyan, JarvisPalette.blue], startPoint: .top, endPoint: .bottom))
                    .cornerRadius(4)
                    .annotation(position: .top) {
                        if w.count > 0 {
                            Text("\(w.count)").font(.system(size: 9, weight: .bold)).foregroundStyle(w.count >= target ? JarvisPalette.green : .secondary)
                        }
                    }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated), centered: true)
                }
            }
            .chartYAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(.white.opacity(0.08)); AxisValueLabel() } }
            .frame(height: 180)
            Text("Le chiffre au-dessus de chaque barre = nombre de séances (vert : objectif atteint).")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var liftChart: some View {
        let def = ExerciseLibrary.def(liftID)
        let pts = liftPoints
        return Card(tint: JarvisPalette.gold) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HUDLabel("Courbe de force · 1RM estimé", color: JarvisPalette.gold)
                    Text(def?.name ?? liftID).font(.headline).foregroundStyle(.white)
                }
                Spacer()
                Button { showPicker = true } label: { Image(systemName: "arrow.left.arrow.right.circle.fill").font(.title2) }
                    .tint(JarvisPalette.gold)
                    .accessibilityLabel("Changer d'exercice")
            }
            if pts.count < 2 {
                Text("Il faut au moins deux séances avec cet exercice pour tracer la courbe.").font(.caption).foregroundStyle(.secondary)
            } else {
                Chart(pts) { p in
                    LineMark(x: .value("Date", p.date), y: .value("1RM", p.oneRM))
                        .foregroundStyle(JarvisPalette.gold).lineStyle(StrokeStyle(lineWidth: 3)).interpolationMethod(.monotone)
                    AreaMark(x: .value("Date", p.date), y: .value("1RM", p.oneRM))
                        .foregroundStyle(LinearGradient(colors: [JarvisPalette.gold.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 170)
                if let first = pts.first, let last = pts.last, first.oneRM > 0 {
                    let gain = (last.oneRM - first.oneRM) / first.oneRM * 100
                    Text(String(format: "%@%.0f %% depuis le %@", gain >= 0 ? "+" : "", gain, first.date.shortLabel))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(gain >= 0 ? JarvisPalette.green : JarvisPalette.red)
                }
            }
        }
    }

    private var muscleBalance: some View {
        let data = Brain.weeklySetsByMuscle(sessions: sessions).map { MuscleRow(muscle: $0.0, sets: $0.1) }
        let priorities = Set(profiles.first?.priorityGroups ?? [])
        return Card(tint: JarvisPalette.green) {
            HUDLabel("Séries par muscle · 7 derniers jours", color: JarvisPalette.green)
            if data.isEmpty {
                Text("Aucune séance cette semaine.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(data) { row in
                let m = row.muscle
                let sets = row.sets
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(m.label).font(.subheadline).foregroundStyle(.white)
                        if priorities.contains(m) { Image(systemName: "star.fill").font(.caption2).foregroundStyle(JarvisPalette.gold) }
                        Spacer()
                        Text(String(format: "%.0f", sets)).mono(14, .bold).foregroundStyle(color(for: sets))
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.07))
                            // Optimal zone 10-20 sets
                            Capsule().fill(JarvisPalette.green.opacity(0.12))
                                .frame(width: geo.size.width * 0.4).offset(x: geo.size.width * 0.4)
                            Capsule().fill(color(for: sets)).frame(width: geo.size.width * min(1, sets / 25))
                        }
                    }
                    .frame(height: 6)
                }
            }
            Text("Zone verte : 10 à 20 séries par semaine, l'idéal pour la prise de muscle.").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private struct MuscleRow: Identifiable {
        let muscle: MuscleGroup
        let sets: Double
        var id: MuscleGroup { muscle }
    }

    private func color(for sets: Double) -> Color {
        sets < 6 ? JarvisPalette.red : sets < 10 ? JarvisPalette.gold : sets <= 20 ? JarvisPalette.green : JarvisPalette.cyan
    }

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Historique", trailing: "\(sessions.count) séances")
            ForEach(sessions.prefix(40)) { s in
                NavigationLink {
                    SessionDetailView(session: s)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.name).font(.headline).foregroundStyle(.white)
                            Text("\(s.date.dayLabel) · \(Fmt.clock(s.duration))" + (s.setCount > 0 ? " · \(s.setCount) séries" : "") + (s.cardio.isEmpty ? "" : " · \(Int(s.cardioMinutes.rounded())) min cardio"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if s.isCardioOnly {
                            Image(systemName: "heart.fill").foregroundStyle(JarvisPalette.red)
                        } else {
                            Text(s.volume >= 1000 ? String(format: "%.1f t", s.volume / 1000) : "\(Int(s.volume)) kg")
                                .mono(15, .bold).foregroundStyle(JarvisPalette.cyan)
                        }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .glass(cornerRadius: 16)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    HUDLabel(session.date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(Locale(identifier: "fr_FR"))))
                    Text(session.name).hud(26, .heavy).foregroundStyle(.white)
                }
                HStack(spacing: 12) {
                    StatTile(value: Fmt.clock(session.duration), label: "Durée")
                    StatTile(value: "\(session.setCount)", label: "Séries", color: JarvisPalette.green)
                    StatTile(value: "\(Int(session.volume)) kg", label: "Volume", color: JarvisPalette.gold)
                }
                ForEach(Array(session.cardio.enumerated()), id: \.offset) { _, c in
                    Card(tint: JarvisPalette.red) {
                        HStack {
                            Label(c.machineName, systemImage: "heart.fill").font(.headline).foregroundStyle(.white)
                            Spacer()
                            Text(Fmt.clock(c.seconds)).mono(15, .bold).foregroundStyle(JarvisPalette.red)
                        }
                        Text([c.kindLabel, c.distance.map { String(format: "%.2f km", $0) }, c.kcal.map { "\(Int($0)) kcal" }]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let hr = session.avgHeartRate {
                    Label("\(Int(hr)) bpm en moyenne", systemImage: "heart.fill").foregroundStyle(JarvisPalette.red)
                }
                ForEach(session.entries) { e in
                    Card {
                        HStack {
                            Text(e.name).font(.headline).foregroundStyle(.white)
                            Spacer()
                            Text("1RM \(Fmt.kg(e.bestOneRM.rounded()))").font(.caption).foregroundStyle(JarvisPalette.gold)
                        }
                        ForEach(Array(e.sets.enumerated()), id: \.offset) { i, s in
                            HStack {
                                Text("\(i + 1)").mono(14, .bold).foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                                Text("\(Fmt.kg(s.weight)) × \(s.reps)").mono(15, .semibold).foregroundStyle(.white)
                                if let p = s.percent { Text("\(Int((p * 100).rounded())) %").font(.caption2).foregroundStyle(JarvisPalette.cyan) }
                                Spacer()
                            }
                        }
                    }
                }
                Button(confirmDelete ? "Confirmer la suppression" : "Supprimer cette séance") {
                    if confirmDelete {
                        let s = session
                        dismiss()
                        // Delete once the screen is gone, so it never renders a deleted object.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            context.delete(s)
                            try? context.save()
                        }
                    } else {
                        confirmDelete = true
                    }
                }
                .buttonStyle(.neon(JarvisPalette.red, filled: confirmDelete))
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationBarTitleDisplayMode(.inline)
    }
}
