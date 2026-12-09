import SwiftUI
import WatchKit

struct WatchRootView: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if model.state.active {
                WatchWorkoutPager()
            } else {
                WatchHomeView()
            }
        }
        .onAppear {
            model.activate()
            model.workout.requestAuthorization()
        }
        // Back on the wrist: ask the iPhone for the latest workout and week.
        .onChange(of: phase) { if phase == .active { model.activate() } }
    }
}

// MARK: - Home (no workout running)

/// The week, the next workout, the programme and a one-tap start.
struct WatchHomeView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let h = model.home {
                        weekCard(h)
                        if let next = h.templates.first(where: \.isNext) ?? h.templates.first {
                            NavigationLink {
                                WatchStartView(template: next, defaultMinutes: h.minutes)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("PROCHAINE SÉANCE").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(.black.opacity(0.7))
                                    Text(next.name).font(.headline).foregroundStyle(.black).lineLimit(2)
                                    Text(next.subtitle).font(.caption2).foregroundStyle(.black.opacity(0.75)).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .tint(JarvisPalette.cyan)
                            .buttonStyle(.borderedProminent)
                        }
                        NavigationLink {
                            WatchStartView(template: nil, defaultMinutes: 30, cardioMachine: h.cardioMachine)
                        } label: {
                            Label("Séance cardio", systemImage: "heart.fill").foregroundStyle(JarvisPalette.red)
                        }
                        let others = h.templates.filter { !$0.isNext }
                        if !others.isEmpty {
                            Text("PROGRAMME").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(.secondary).padding(.top, 4)
                            ForEach(others) { t in
                                NavigationLink {
                                    WatchStartView(template: t, defaultMinutes: h.minutes)
                                } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(t.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text("\(t.exercises) exercices · \(t.subtitle)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                        HStack(spacing: 6) {
                            NavigationLink { WatchYangaPage() } label: {
                                Label("Yanga", systemImage: "drop.fill").font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.cyan)
                            }
                            NavigationLink { WatchMusicPage() } label: {
                                Label("Musique", systemImage: "music.note").font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold)
                            }
                        }
                        if !h.lastPR.isEmpty {
                            Label(h.lastPR, systemImage: "trophy.fill").font(.caption2).foregroundStyle(JarvisPalette.gold).padding(.top, 4)
                        }
                    } else {
                        WatchWaitingView()
                    }
                    if let n = model.notice {
                        Text(n).font(.caption2).foregroundStyle(JarvisPalette.gold)
                    }
                }
            }
            .navigationTitle("Titan")
        }
    }

    private func weekCard(_ h: WatchHome) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(JarvisPalette.cyan.opacity(0.2), lineWidth: 6)
                Circle().trim(from: 0, to: min(1, Double(h.done) / Double(max(1, h.target))))
                    .stroke(h.done >= h.target ? JarvisPalette.green : JarvisPalette.cyan, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(h.done)/\(h.target)").font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("Cette semaine").font(.caption2).foregroundStyle(.secondary)
                Label("\(h.streakWeeks) sem. d'affilée", systemImage: "flame.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold)
            }
        }
    }
}

/// No data from the iPhone yet.
struct WatchWaitingView: View {
    @Environment(WatchModel.self) private var model
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(JarvisPalette.cyan.opacity(0.25), lineWidth: 6)
                Circle().trim(from: 0, to: 0.3).stroke(JarvisPalette.cyan, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(pulse ? 360 : 0))
                    .animation(.linear(duration: 3).repeatForever(autoreverses: false), value: pulse)
                Image(systemName: "dumbbell.fill").font(.title3).foregroundStyle(JarvisPalette.cyan)
            }
            .frame(width: 60, height: 60)
            Text("TITAN").font(.system(size: 18, weight: .heavy)).fontWidth(.expanded)
            Text(model.reachable ? "Synchronisation avec l'iPhone…" : "Ouvre Titan sur ton iPhone une première fois.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Actualiser") { model.refresh() }
        }
        .frame(maxWidth: .infinity)
        .onAppear { pulse = true }
    }
}

/// Duration with the crown, then start: the iPhone builds the plan with your settings (warm-ups, abs, cardio).
struct WatchStartView: View {
    let template: WatchHome.Template?
    let defaultMinutes: Int
    var cardioMachine = ""
    @Environment(WatchModel.self) private var model
    @State private var minutes = 60

    private let choices = Array(stride(from: 15, through: 150, by: 5))

    var body: some View {
        VStack(spacing: 8) {
            Text(template?.name ?? "Cardio · \(cardioMachine)").font(.headline).lineLimit(2).multilineTextAlignment(.center)
            Picker("Durée", selection: $minutes) {
                ForEach(choices, id: \.self) { Text("\($0) min").tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 60)
            Button {
                if let template {
                    model.send(WatchCommand(.startWorkout, id: template.id, minutes: minutes))
                } else {
                    model.send(WatchCommand(.startCardio, minutes: minutes))
                }
            } label: {
                Label("Lancer", systemImage: "play.fill").font(.headline)
            }
            .tint(template == nil ? JarvisPalette.red : JarvisPalette.green)
            .buttonStyle(.borderedProminent)
            if let n = model.notice { Text(n).font(.caption2).foregroundStyle(JarvisPalette.gold).multilineTextAlignment(.center) }
        }
        .onAppear { minutes = choices.min { abs($0 - defaultMinutes) < abs($1 - defaultMinutes) } ?? 60 }
    }
}

// MARK: - Workout

/// Swipe up/down (or turn the crown): the set (or rest, or cardio), the demo, Yanga, music, the plan, the metrics.
struct WatchWorkoutPager: View {
    var body: some View {
        TabView {
            WatchMainPage()
            WatchDemoPage()
            WatchYangaPage()
            WatchMusicPage()
            WatchPlanPage()
            WatchMetricsView()
        }
        .tabViewStyle(.verticalPage)
    }
}

struct WatchMainPage: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let s = model.state
        if let c = s.cardio {
            WatchCardioView(cardio: c)
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if let end = s.restEnd, end > ctx.date {
                    WatchRestView(state: s, now: ctx.date)
                } else {
                    WatchSetView()
                }
            }
        }
    }
}

/// The set to do. Tap the weight or the reps, then turn the crown to change them; "Valider" sends them to the iPhone.
struct WatchSetView: View {
    @Environment(WatchModel.self) private var model
    @State private var weight: Double = 0
    @State private var reps: Double = 0
    @State private var key = ""
    @FocusState private var focus: Field?

    enum Field { case weight, reps }

    var body: some View {
        let s = model.state
        Group {
            if s.exIndex < 0 {
                finished(s)
            } else {
                VStack(spacing: 5) {
                    HStack {
                        Text(s.isWarmup ? "ÉCHAUFFEMENT" : s.technique == "sevens" ? "7-7-7-7" : "SÉRIE \(s.setNumber)/\(s.totalSets)")
                            .font(.system(size: 11, weight: .heavy)).fontWidth(.expanded)
                            .foregroundStyle(s.isWarmup ? JarvisPalette.gold : JarvisPalette.cyan)
                        Spacer()
                        Text("\(s.doneSets)/\(s.allSets)").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                    }
                    Text(s.exerciseName).font(.headline).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                    if !s.loadLabel.isEmpty && weight > 0 {
                        Text("kg \(s.loadLabel)").font(.system(size: 10, weight: .semibold)).foregroundStyle(JarvisPalette.gold)
                    }
                    HStack(spacing: 4) {
                        valueBox(weight <= 0 ? "PDC" : Fmt.kg(weight, unit: false), unit: weight <= 0 ? "" : "kg", field: .weight)
                            .digitalCrownRotation($weight, from: 0, through: 500, by: max(0.5, s.increment), sensitivity: .low,
                                                  isContinuous: false, isHapticFeedbackEnabled: true)
                        Text("×").foregroundStyle(.secondary)
                        valueBox("\(Int(reps))", unit: s.isTimed ? "s" : (s.technique == "sevens" ? "reps pleines" : "reps"), field: .reps)
                            .digitalCrownRotation($reps, from: 0, through: s.isTimed ? 600 : 100, by: s.isTimed ? 5 : 1, sensitivity: .low,
                                                  isContinuous: false, isHapticFeedbackEnabled: true)
                    }
                    Button {
                        model.send(WatchCommand(.completeSet, weight: weight, reps: Int(reps), ex: s.exIndex, set: s.setIndex))
                        focus = nil
                    } label: {
                        Label("Valider", systemImage: "checkmark").font(.headline)
                    }
                    .tint(JarvisPalette.green)
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .onAppear { load(s) }
        .onChange(of: "\(s.exIndex)-\(s.setIndex)-\(s.weight)-\(s.reps)") { load(model.state) }
    }

    private func load(_ s: WatchWorkoutState) {
        let k = "\(s.exIndex)-\(s.setIndex)-\(s.weight)-\(s.reps)"
        guard k != key else { return }
        key = k
        weight = s.weight
        reps = Double(s.reps)
    }

    private func valueBox(_ value: String, unit: String, field: Field) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.5).lineLimit(1)
            if !unit.isEmpty { Text(unit).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(focus == field ? 0.16 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(focus == field ? JarvisPalette.cyan : .clear, lineWidth: 2))
        .focusable(true)
        .focused($focus, equals: field)
        .onTapGesture { focus = field }
    }

    private func finished(_ s: WatchWorkoutState) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(JarvisPalette.green)
            Text("Tout est fait !").font(.headline)
            Text("\(s.doneSets) séries · \(Fmt.kg(s.volume))").font(.caption).foregroundStyle(.secondary)
            WatchFinishButton()
        }
    }
}

/// Rest ring and what comes next.
struct WatchRestView: View {
    let state: WatchWorkoutState
    let now: Date
    @Environment(WatchModel.self) private var model

    var body: some View {
        let s = state
        let left = (s.restEnd ?? now).timeIntervalSince(now)
        let total = s.restStart.flatMap { start in s.restEnd.map { $0.timeIntervalSince(start) } } ?? max(left, 1)
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(JarvisPalette.red.opacity(0.2), lineWidth: 7)
                Circle().trim(from: 0, to: max(0, min(1, left / max(1, total))))
                    .stroke(left <= 10 ? JarvisPalette.gold : JarvisPalette.red, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: left)
                VStack(spacing: 0) {
                    Text("REPOS").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(JarvisPalette.red)
                    Text(Fmt.clock(left)).font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                }
            }
            .frame(width: 96, height: 96)
            Text("Ensuite : \(s.exerciseName) · \(Fmt.kg(s.weight)) × \(s.reps)\(s.isTimed ? " s" : "")")
                .font(.caption2).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center)
            HStack {
                Button("+30 s") { model.send(.addRest) }
                Button("Passer") { model.send(.skipRest) }.tint(JarvisPalette.cyan)
            }
            .font(.footnote.weight(.semibold))
        }
    }
}

/// Cardio block: current phase, what to set on the machine, countdown; taps on the wrist at each change.
struct WatchCardioView: View {
    let cardio: WatchCardio
    @Environment(WatchModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let elapsed = cardio.elapsed(at: ctx.date)
            let current = cardio.phase(at: ctx.date)
            let color = current?.phase.hard == true ? JarvisPalette.red : JarvisPalette.cyan
            VStack(spacing: 4) {
                HStack {
                    Image(systemName: cardio.symbol).foregroundStyle(JarvisPalette.red)
                    Text(cardio.machine).font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer()
                    Text(Fmt.clock(cardio.total - elapsed)).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                }
                if let c = current {
                    Text(c.phase.label.uppercased()).font(.system(size: 12, weight: .heavy)).fontWidth(.expanded)
                        .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
                    Text(Fmt.clock(c.left)).font(.system(size: 38, weight: .heavy, design: .rounded)).monospacedDigit()
                    Text(c.phase.target).font(.caption2).foregroundStyle(.white.opacity(0.85)).lineLimit(2).multilineTextAlignment(.center)
                } else {
                    Text("Terminé !").font(.title3.weight(.bold)).foregroundStyle(JarvisPalette.green)
                }
                ProgressView(value: elapsed, total: max(1, cardio.total)).tint(color)
                HStack {
                    Button {
                        model.send(WatchCommand(.cardioToggle, id: cardio.id))
                    } label: {
                        Image(systemName: cardio.running ? "pause.fill" : "play.fill")
                    }
                    .tint(cardio.running ? JarvisPalette.gold : JarvisPalette.red)
                    Button {
                        model.send(WatchCommand(.cardioFinish, id: cardio.id))
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .tint(JarvisPalette.green)
                    .disabled(elapsed < 30)
                }
            }
        }
    }
}

/// The whole workout, Jarvis' advice and the machine settings.
struct WatchPlanPage: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let s = model.state
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(s.workoutName.uppercased()).font(.system(size: 11, weight: .heavy)).fontWidth(.expanded).foregroundStyle(JarvisPalette.cyan)
                if !s.machineNote.isEmpty {
                    Label(s.machineNote, systemImage: "slider.horizontal.3").font(.caption2).foregroundStyle(JarvisPalette.gold)
                }
                if !s.advice.isEmpty {
                    Text(s.advice).font(.caption2).foregroundStyle(.white.opacity(0.85))
                }
                if !s.lastText.isEmpty {
                    Text("Dernière fois : \(s.lastText)").font(.caption2).foregroundStyle(.secondary)
                }
                if !s.cue.isEmpty {
                    Text(s.cue).font(.caption2).foregroundStyle(.secondary).italic()
                }
                if s.exIndex >= 0 {
                    Button { model.send(.addSet) } label: { Label("Ajouter une série", systemImage: "plus") }
                        .font(.footnote)
                    if s.upcoming.filter({ !$0.done && !$0.cardio }).count > 1 {
                        Button { model.send(.switchExercise) } label: { Label("Autre exercice", systemImage: "arrow.left.arrow.right") }
                            .font(.footnote)
                    }
                }
                ForEach(Array(s.upcoming.enumerated()), id: \.offset) { _, u in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: u.done ? "checkmark.circle.fill" : u.current ? "arrow.right.circle.fill" : (u.cardio ? "heart.circle" : "circle"))
                            .foregroundStyle(u.done ? JarvisPalette.green : u.current ? JarvisPalette.cyan : (u.cardio ? JarvisPalette.red : .secondary))
                            .font(.footnote)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(u.name).font(.footnote.weight(u.current ? .bold : .regular))
                                .foregroundStyle(u.done ? .secondary : .primary).lineLimit(2)
                            Text(u.detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
        }
    }
}

/// Heart rate, calories, duration, volume, and the "finish" button.
struct WatchMetricsView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let w = model.workout
        let s = model.state
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    Text(Fmt.clock((s.workoutStart ?? w.startDate).map { ctx.date.timeIntervalSince($0) } ?? 0))
                        .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(JarvisPalette.gold)
                    if let d = s.deadline {
                        Label("Départ \(d.formatted(date: .omitted, time: .shortened)) · \(max(0, Int(d.timeIntervalSince(ctx.date) / 60))) min",
                              systemImage: "door.left.hand.open")
                            .font(.caption2.weight(.semibold)).foregroundStyle(d.timeIntervalSince(ctx.date) < 600 ? JarvisPalette.red : JarvisPalette.cyan)
                    }
                    Label(w.heartRate > 0 ? "\(Int(w.heartRate)) bpm" : "— bpm", systemImage: "heart.fill")
                        .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundStyle(JarvisPalette.red)
                        .symbolEffect(.pulse, isActive: w.heartRate > 0)
                    Label("\(Int(w.calories)) kcal", systemImage: "flame.fill")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                    Text("\(s.doneSets)/\(s.allSets) séries · \(Fmt.kg(s.volume))").font(.footnote).foregroundStyle(.secondary)
                    if !w.running {
                        Text("Suivi cardio inactif : autorise Santé dans l'app Watch.").font(.caption2).foregroundStyle(.secondary)
                    }
                    WatchFinishButton().padding(.top, 4)
                }
            }
        }
    }
}

/// Saves the workout on the iPhone (records, Health, widget), after a confirmation.
struct WatchFinishButton: View {
    @Environment(WatchModel.self) private var model
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 4) {
            Button(role: .destructive) { confirm = true } label: {
                Label("Terminer", systemImage: "flag.checkered")
            }
            .confirmationDialog("Terminer et enregistrer la séance ?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Enregistrer") { model.send(.finishWorkout) }
                Button("Continuer", role: .cancel) {}
            }
            if let n = model.notice { Text(n).font(.caption2).foregroundStyle(JarvisPalette.gold) }
        }
    }
}
