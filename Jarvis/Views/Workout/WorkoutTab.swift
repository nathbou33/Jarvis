import SwiftUI
import SwiftData

struct WorkoutTab: View {
    @Environment(WorkoutEngine.self) private var engine

    var body: some View {
        NavigationStack {
            Group {
                if engine.active != nil {
                    ActiveWorkoutView()
                } else {
                    WorkoutPicker()
                }
            }
            .background(JarvisBackground())
        }
        .sheet(item: Binding(get: { engine.summary }, set: { engine.summary = $0 })) { s in
            SummarySheet(summary: s)
        }
    }
}

// MARK: - Choose a workout

struct WorkoutPicker: View {
    @Environment(WorkoutEngine.self) private var engine
    @Query private var profiles: [Profile]
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Quelle séance ?").hud(30, .heavy).foregroundStyle(.white)
                Text("Les charges sont calculées d'après tes dernières séances et tes records.")
                    .font(.subheadline).foregroundStyle(.secondary)
                let next = Brain.nextTemplate(templates, sessions: sessions)
                ForEach(templates) { t in
                    let last = sessions.first { $0.templateID == t.id }
                    Button {
                        engine.start(t, sessions: sessions, records: records, profile: profiles.first)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: t.symbol)
                                .font(.title2)
                                .foregroundStyle(t.id == next?.id ? Color.black : JarvisPalette.cyan)
                                .frame(width: 52, height: 52)
                                .background(Circle().fill(t.id == next?.id ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.1)))
                                .glow(t.id == next?.id ? JarvisPalette.cyan : .clear)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(t.name).font(.headline).foregroundStyle(.white)
                                    if t.id == next?.id { tag("Conseillée", JarvisPalette.cyan) }
                                    if t.isOptional { tag("Optionnelle", JarvisPalette.gold) }
                                }
                                Text(t.subtitle).font(.caption).foregroundStyle(.secondary)
                                Text("\(t.exercises.count) exercices · ≈ \(t.estimatedMinutes) min" + (last.map { " · faite \($0.date.formatted(.relative(presentation: .named).locale(Locale(identifier: "fr_FR"))))" } ?? ""))
                                    .font(.caption2).foregroundStyle(JarvisPalette.cyan.opacity(0.8))
                            }
                            Spacer()
                            Image(systemName: "play.fill").foregroundStyle(JarvisPalette.cyan)
                        }
                        .padding(16)
                        .glass(cornerRadius: 20, tint: t.id == next?.id ? JarvisPalette.cyan : .white.opacity(0.25))
                    }
                    .buttonStyle(.plain)
                }
                NavigationLink {
                    ProgramView()
                } label: {
                    Label("Modifier le programme", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                .padding(.top, 6)
            }
            .padding(20)
        }
    }

    private func tag(_ s: String, _ c: Color) -> some View {
        Text(s).font(.caption2.weight(.bold)).foregroundStyle(.black)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(c))
    }
}

// MARK: - Live workout

struct ActiveWorkoutView: View {
    @Environment(WorkoutEngine.self) private var engine
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @State private var confirmQuit = false
    @State private var percentFor: Int?

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    var body: some View {
        if let w = engine.active {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(w)
                    ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, e in
                        ExerciseCard(index: i, exercise: e, equipment: equipment,
                                     onPercent: { percentFor = i },
                                     onSwap: { def in engine.swap(ex: i, to: def, sessions: sessions, records: records) })
                    }
                    Button("Terminer et enregistrer") {
                        engine.finish(context: context, sessions: sessions, records: records, profile: profiles.first)
                    }
                    .buttonStyle(.neon(JarvisPalette.green))
                    Button(confirmQuit ? "Confirmer : tout effacer" : "Abandonner la séance") {
                        if confirmQuit { engine.cancel() } else { confirmQuit = true }
                    }
                    .buttonStyle(.neon(JarvisPalette.red, filled: confirmQuit))
                    if let m = engine.message {
                        Text(m).font(.footnote).foregroundStyle(JarvisPalette.gold)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, w.isResting ? 120 : 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { RestBar() }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                }
            }
            .sheet(item: Binding(get: { percentFor.map { PercentTarget(ex: $0) } }, set: { percentFor = $0?.ex })) { t in
                if let e = engine.active?.exercises[safe: t.ex] {
                    PercentSheet(exerciseID: e.exerciseID, setCount: max(1, e.sets.filter { !$0.done }.count)) { pct, orm, count in
                        engine.applyPercent(pct, oneRM: orm, sets: count, ex: t.ex)
                    }
                }
            }
        }
    }

    private func header(_ w: ActiveWorkout) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HUDLabel("Séance en cours", color: JarvisPalette.green)
                    Text(w.name).hud(26, .heavy).foregroundStyle(.white)
                }
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(Fmt.clock(Date().timeIntervalSince(w.start))).mono(26, .bold).foregroundStyle(.white)
                }
            }
            HStack(spacing: 12) {
                ProgressView(value: Double(w.doneSets), total: Double(max(1, w.allSets))).tint(JarvisPalette.green)
                Text("\(w.doneSets)/\(w.allSets) séries").mono(13).foregroundStyle(.secondary)
                if let hr = engine.heartRate {
                    Label("\(Int(hr))", systemImage: "heart.fill").mono(13, .bold).foregroundStyle(JarvisPalette.red)
                }
            }
        }
        .padding(.top, 6)
    }
}

private struct PercentTarget: Identifiable {
    let ex: Int
    var id: Int { ex }
}

// MARK: - Rest bar

struct RestBar: View {
    @Environment(WorkoutEngine.self) private var engine

    var body: some View {
        if let w = engine.active, let end = w.restEnd, let start = w.restStart, end > start {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                let left = end.timeIntervalSince(ctx.date)
                let total = end.timeIntervalSince(start)
                HStack(spacing: 14) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.15), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: max(0, min(1, left / total)))
                            .stroke(left > 0 ? JarvisPalette.red : JarvisPalette.green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(left > 0 ? "Repos · \(w.restLabel)" : "C'est reparti !").font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                        Text(left > 0 ? Fmt.clock(left) : "GO").mono(30, .heavy).foregroundStyle(.white)
                    }
                    Spacer()
                    Button("+30 s") { engine.addRest(30) }
                        .font(.subheadline.weight(.bold)).padding(.horizontal, 12).frame(minHeight: 44)
                        .background(Capsule().fill(.white.opacity(0.15)))
                    Button("Passer") { engine.skipRest() }
                        .font(.subheadline.weight(.bold)).padding(.horizontal, 12).frame(minHeight: 44)
                        .background(Capsule().fill(.white.opacity(0.15)))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(LinearGradient(colors: left > 0 ? [JarvisPalette.red.opacity(0.9), Color(red: 0.5, green: 0.05, blue: 0.08)]
                                                             : [JarvisPalette.green.opacity(0.9), Color(red: 0.0, green: 0.4, blue: 0.25)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: (left > 0 ? JarvisPalette.red : JarvisPalette.green).opacity(0.5), radius: 16)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
                .sensoryFeedback(.success, trigger: left <= 0)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Summary

struct SummarySheet: View {
    let summary: WorkoutSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: summary.prs.isEmpty ? "checkmark.seal.fill" : "trophy.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(summary.prs.isEmpty ? JarvisPalette.green : JarvisPalette.gold)
                    .glow(summary.prs.isEmpty ? JarvisPalette.green : JarvisPalette.gold, radius: 18)
                    .padding(.top, 30)
                Text("Séance enregistrée").hud(26, .heavy).foregroundStyle(.white)
                Text(summary.name).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    StatTile(value: Fmt.clock(summary.duration), label: "Durée")
                    StatTile(value: "\(summary.sets)", label: "Séries", color: JarvisPalette.green)
                    StatTile(value: "\(Int(summary.volume)) kg", label: "Soulevés", color: JarvisPalette.gold)
                }
                if summary.prs.isEmpty {
                    Text("Pas de record aujourd'hui : la régularité fait le travail.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                } else {
                    Card(tint: JarvisPalette.gold) {
                        HUDLabel("Nouveaux records", color: JarvisPalette.gold)
                        ForEach(summary.prs) { p in
                            HStack {
                                Text(p.name).foregroundStyle(.white)
                                Spacer()
                                Text("\(Fmt.kg(p.weight)) × \(p.reps)").mono(15, .bold).foregroundStyle(JarvisPalette.gold)
                            }
                        }
                    }
                }
                Button("Fermer") { dismiss() }.buttonStyle(.neon)
            }
            .padding(24)
        }
        .background(JarvisBackground())
        .presentationDetents([.large])
    }
}
