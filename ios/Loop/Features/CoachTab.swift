import SwiftUI

/// Onglet Coach : un plan sur mesure jusqu'au jour de la course, des séances guidées à la voix.
struct CoachTab: View {
    @Environment(AppModel.self) private var model
    @State private var detail: TrainingSession?
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let plan = model.training {
                        PlanOverview(plan: plan, detail: $detail)
                    } else {
                        PlanCreator()
                    }
                    LibrarySection()
                }
                .padding(16)
            }
            .navigationTitle("Coach")
            .toolbar {
                if model.training != nil {
                    Menu {
                        Button("Supprimer le plan", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Options du plan")
                }
            }
            .confirmationDialog("Supprimer ton plan d’entraînement ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer le plan", role: .destructive) { model.deletePlan() }
                Button("Garder", role: .cancel) {}
            }
            .sheet(item: $detail) { session in
                SessionDetail(session: session)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

// MARK: - Création du plan

struct PlanCreator: View {
    @Environment(AppModel.self) private var model
    @State private var race: RaceDistance = .k10
    @State private var level: RunnerLevel = .regular
    @State private var goal: Double = 3000
    @State private var date = Date()
    @State private var perWeek = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "figure.run.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.accent)
                Text("Ton plan d’entraînement sur mesure")
                    .font(.title2.weight(.bold))
                Text("Choisis ta course et ton chrono : Loop prépare chaque séance, trace le parcours de la bonne distance autour de chez toi et te guide à la voix (échauffement, fractionné, récup).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Card {
                SectionLabel(title: "Ma course")
                Picker("Course", selection: $race) {
                    ForEach(RaceDistance.allCases) { r in Text(r.shortLabel).tag(r) }
                }
                .pickerStyle(.segmented)

                SectionLabel(title: "Mon niveau")
                Picker("Niveau", selection: $level) {
                    ForEach(RunnerLevel.allCases) { l in Text(l.label).tag(l) }
                }
                .pickerStyle(.segmented)

                SectionLabel(title: "Chrono visé")
                HStack {
                    StepButton(symbol: "minus", label: "Plus rapide") { goal = max(race.timeStep * 4, goal - race.timeStep) }
                    Spacer()
                    VStack(spacing: 0) {
                        Text(Format.clock(goal))
                            .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                        Text("soit \(Format.pace(goal / (race.meters / 1000))) /km")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    StepButton(symbol: "plus", label: "Plus lent") { goal += race.timeStep }
                }
                Text(model.runBests.isEmpty ? "Proposé selon ton niveau : ajuste-le si besoin."
                                            : "Proposé d’après tes records, un peu plus rapide.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                SectionLabel(title: "Date de la course")
                HStack {
                    DatePicker("Date de la course", selection: $date, in: minDate..., displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "fr_FR"))
                    Spacer()
                    Text("\(weeks) semaines")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                SectionLabel(title: "Séances par semaine")
                Picker("Séances par semaine", selection: $perWeek) {
                    ForEach(2...5, id: \.self) { n in Text("\(n)").tag(n) }
                }
                .pickerStyle(.segmented)
            }

            Button {
                model.createPlan(race: race, goalTime: goal, raceDate: date, level: level, perWeek: perWeek)
            } label: {
                Label("Créer mon plan", systemImage: "calendar.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .animation(.snappy, value: goal)
        .onAppear { reset(dateToo: true) }
        .onChange(of: race) { _, _ in reset(dateToo: true) }
        .onChange(of: level) { _, _ in reset(dateToo: false) }
    }

    private var minDate: Date {
        model.calendar.date(byAdding: .day, value: race.minWeeks * 7, to: Date()) ?? Date()
    }

    private var weeks: Int {
        max(1, (model.calendar.dateComponents([.day], from: Date(), to: date).day ?? 0) / 7 + 1)
    }

    private func reset(dateToo: Bool) {
        goal = model.suggestedGoal(race, level: level)
        if dateToo || date < minDate {
            // un dimanche, à la durée conseillée pour cette distance
            let target = model.calendar.date(byAdding: .day, value: race.defaultWeeks * 7, to: Date()) ?? Date()
            let weekday = model.calendar.component(.weekday, from: target)
            date = model.calendar.date(byAdding: .day, value: (8 - weekday) % 7, to: target) ?? target
        }
    }
}

// MARK: - Plan en cours

struct PlanOverview: View {
    @Environment(AppModel.self) private var model
    let plan: TrainingPlan
    @Binding var detail: TrainingSession?

    var body: some View {
        let now = Date()
        let current = plan.week(at: now, calendar: model.calendar)
        VStack(alignment: .leading, spacing: 18) {
            Card {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(plan.title).font(.title3.weight(.bold))
                        Text("Course \(model.dayLabel(plan.raceDate).lowercased())")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Semaine \(current) sur \(plan.weeks) · \(plan.doneCount)/\(plan.sessions.count) séances faites")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    ZStack {
                        Circle().stroke(Theme.accent.opacity(0.15), lineWidth: 8)
                        Circle()
                            .trim(from: 0, to: max(0.02, plan.progress))
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: -2) {
                            Text("J-\(max(0, plan.daysToRace(from: now, calendar: model.calendar)))")
                                .font(.system(size: 17, weight: .heavy, design: .rounded).monospacedDigit())
                            Text("course").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 76, height: 76)
                }
            }

            if let next = plan.next(from: now, calendar: model.calendar) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(title: "Prochaine séance", help: model.dayLabel(next.date))
                    NextSessionCard(session: next)
                }
            } else {
                Card {
                    Label("Plan terminé, bravo ! Crée un nouveau plan pour ta prochaine course.", systemImage: "trophy.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.orange)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(title: "Mes allures", help: "pour \(Format.clock(plan.goalTime))")
                ZonesRow(zones: plan.zones)
            }

            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(1...max(1, plan.weeks), id: \.self) { week in
                    let sessions = plan.sessions(inWeek: week)
                    if !sessions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("Semaine \(week)").font(.headline)
                                if week == current {
                                    Text("en cours")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Theme.accent, in: Capsule())
                                }
                                Spacer()
                                Text(Format.shortKm(plan.distance(ofWeek: week)))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            VStack(spacing: 0) {
                                ForEach(sessions) { s in
                                    Button { detail = s } label: { SessionRow(session: s) }
                                        .buttonStyle(.plain)
                                    if s.id != sessions.last?.id { Divider().padding(.leading, 64) }
                                }
                            }
                            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                    }
                }
            }
        }
    }
}

/// La séance à faire, avec le bouton pour partir.
struct NextSessionCard: View {
    @Environment(AppModel.self) private var model
    let session: TrainingSession

    var body: some View {
        let w = session.workout
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                WorkoutIcon(workout: w, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.title).font(.headline)
                    Text("\(Format.shortKm(w.distance)) · environ \(Format.duration(w.duration))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Text(w.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            StepsBar(workout: w)
            Button {
                model.prepare(w, ref: session.id)
            } label: {
                Label("Préparer le parcours", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.accent.opacity(0.35), lineWidth: 1.5))
    }
}

struct SessionRow: View {
    @Environment(AppModel.self) private var model
    let session: TrainingSession

    var body: some View {
        let w = session.workout
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(session.date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "fr_FR"))))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                Text(session.date.formatted(.dateTime.day()))
                    .font(.headline.monospacedDigit())
            }
            .frame(width: 40)
            WorkoutIcon(workout: w, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(w.title)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(session.isDone, color: .secondary)
                    .lineLimit(1)
                Text(Format.shortKm(w.distance) + (w.kind == .race ? "" : " · \(Format.duration(w.duration))"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: session.isDone ? "checkmark.circle.fill" : "chevron.right")
                .font(session.isDone ? .title3 : .caption.weight(.bold))
                .foregroundStyle(session.isDone ? Color.green : Color(uiColor: .tertiaryLabel))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .opacity(session.isDone ? 0.75 : 1)
    }
}

struct SessionDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let session: TrainingSession

    var body: some View {
        let w = session.workout
        let done = model.training?.sessions.first { $0.id == session.id }?.isDone ?? session.isDone
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        WorkoutIcon(workout: w, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.title).font(.title3.weight(.bold))
                            Text("\(model.dayLabel(session.date)) · \(Format.shortKm(w.distance)) · environ \(Format.duration(w.duration))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    StepsBar(workout: w)
                    VStack(spacing: 0) {
                        ForEach(groupedSteps(w), id: \.id) { line in
                            HStack(spacing: 10) {
                                Circle().fill(WorkoutStyle.color(line.kind)).frame(width: 10, height: 10)
                                Text(line.text).font(.subheadline)
                                Spacer()
                                Text(line.pace).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 8)
                            Divider()
                        }
                    }
                    Text("Pendant la séance, Loop annonce chaque étape à la voix, te dit si tu vas trop vite ou trop lentement, et l’étape en cours s’affiche en grand sous le guidage.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        dismiss()
                        model.prepare(w, ref: session.id)
                    } label: {
                        Label("Préparer le parcours", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button {
                        model.toggleDone(session)
                        dismiss()
                    } label: {
                        Label(done ? "Marquer comme pas faite" : "Marquer comme faite", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(18)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private struct Line { var id: Int; var kind: WorkoutStep.Kind; var text: String; var pace: String }

    /// Étapes regroupées : « 6 × 400 m » plutôt que douze lignes.
    private func groupedSteps(_ w: Workout) -> [Line] {
        var lines: [Line] = []
        var i = 0
        while i < w.steps.count {
            let s = w.steps[i]
            if s.kind == .work, let reps = s.reps, reps > 1 {
                lines.append(Line(id: i, kind: .work, text: "\(reps) × \(Format.shortKm(s.distance)) \(s.name.lowercased())", pace: "\(Format.pace(s.pace)) /km"))
                if let r = w.steps[(i + 1)...].first(where: { $0.kind == .recovery && $0.rep != nil }) {
                    lines.append(Line(id: i + 1, kind: .recovery, text: "récup \(Format.shortKm(r.distance)) entre chaque", pace: "trot"))
                }
                i += 1
                while i < w.steps.count, w.steps[i].rep != nil { i += 1 }
                continue
            }
            lines.append(Line(id: i, kind: s.kind, text: "\(s.name) · \(Format.shortKm(s.distance))", pace: "\(Format.pace(s.pace)) /km"))
            i += 1
        }
        return lines
    }
}

// MARK: - Éléments communs

struct WorkoutIcon: View {
    let workout: Workout
    let size: CGFloat

    var body: some View {
        Image(systemName: workout.symbol)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }

    private var color: Color {
        switch workout.kind {
        case .intervals: WorkoutStyle.color(.work)
        case .tempo: Color(red: 0.93, green: 0.5, blue: 0.1)
        case .racePace: Color(red: 0.75, green: 0.2, blue: 0.55)
        case .long: Color(red: 0.2, green: 0.45, blue: 0.9)
        case .race: Color.black
        case .easy: Color(red: 0.2, green: 0.62, blue: 0.4)
        }
    }
}

/// Barre colorée : chaque étape proportionnelle à sa distance.
struct StepsBar: View {
    let workout: Workout

    var body: some View {
        GeometryReader { geo in
            let total = max(1, workout.distance)
            let gaps = CGFloat(max(0, workout.steps.count - 1)) * 2
            HStack(spacing: 2) {
                ForEach(workout.steps) { s in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(WorkoutStyle.color(s.kind))
                        .frame(width: max(2, (geo.size.width - gaps) * s.distance / total))
                }
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

struct ZonesRow: View {
    let zones: PaceZones

    var body: some View {
        HStack(spacing: 8) {
            zone("Footing", zones.easy, WorkoutStyle.color(.warmup))
            zone("Seuil", zones.tempo, Color(red: 0.93, green: 0.5, blue: 0.1))
            zone("Fractionné", zones.interval, WorkoutStyle.color(.work))
            zone("Course", zones.race, Color(red: 0.75, green: 0.2, blue: 0.55))
        }
    }

    private func zone(_ name: String, _ pace: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Format.pace(pace))
                .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
            Text(name).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .leading) {
            Capsule().fill(color).frame(width: 4).padding(.vertical, 10)
        }
    }
}

/// Séances à faire quand on veut, sans plan.
struct LibrarySection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Séances à la carte", help: "allures adaptées à ton niveau")
            ForEach(model.coachLibrary, id: \.title) { w in
                Button {
                    model.prepare(w, ref: nil)
                } label: {
                    HStack(spacing: 12) {
                        WorkoutIcon(workout: w, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(w.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Text(Format.shortKm(w.distance))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
