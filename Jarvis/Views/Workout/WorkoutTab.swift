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
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @State private var preparing: WorkoutSource?
    @AppStorage(Prefs.partsKey) private var partsRaw = ""
    @State private var joining = false
    @State private var cardio = false
    @AppStorage(Prefs.cardioModeKey) private var cardioMode = CardioMode.off.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Quelle séance ?").hud(30, .heavy).foregroundStyle(.white)
                tailorMade
                SectionTitle(title: "Mon programme")
                Text("Tu choisis la durée à l'étape suivante : Titan ajuste les exercices, les séries et les repos pour tenir pile dans le temps.")
                    .font(.subheadline).foregroundStyle(.secondary)
                let next = Brain.nextTemplate(templates, sessions: sessions)
                ForEach(templates) { t in
                    let last = sessions.first { $0.templateID == t.id }
                    Button {
                        preparing = WorkoutSource(t)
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
                                Text("\(t.exercises.count) exercices" + (last.map { " · faite \($0.date.formatted(.relative(presentation: .named).locale(Locale(identifier: "fr_FR"))))" } ?? ""))
                                    .font(.caption2).foregroundStyle(JarvisPalette.cyan.opacity(0.8))
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(JarvisPalette.cyan)
                        }
                        .padding(16)
                        .glass(cornerRadius: 20, tint: t.id == next?.id ? JarvisPalette.cyan : .white.opacity(0.25))
                    }
                    .buttonStyle(.plain)
                }
                Button { cardio = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "heart.circle.fill").font(.title2).foregroundStyle(JarvisPalette.red)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(JarvisPalette.red.opacity(0.12)))
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("Séance cardio").font(.headline).foregroundStyle(.white)
                                if cardioMode == CardioMode.separate.rawValue { tag("Ton cardio", JarvisPalette.red) }
                            }
                            Text("Tapis, vélo, rameur, elliptique… endurance, fractionné ou HIIT guidé à la voix.")
                                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(JarvisPalette.red)
                    }
                    .padding(16)
                    .glass(cornerRadius: 20, tint: JarvisPalette.red)
                }
                .buttonStyle(.plain)
                Button { joining = true } label: {
                    Label("Rejoindre la séance d'un ami", systemImage: "iphone.radiowaves.left.and.right").frame(maxWidth: .infinity)
                }
                .buttonStyle(.neon(JarvisPalette.green, filled: false))
                .padding(.top, 6)
                NavigationLink {
                    ProgramView()
                } label: {
                    Label("Modifier le programme", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity)
                }
                .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
            }
            .padding(20)
        }
        .sheet(item: $preparing) { PrepareWorkoutView(source: $0) }
        .sheet(isPresented: $joining) { CrewJoinView() }
        .sheet(isPresented: $cardio) { CardioSessionSheet() }
    }

    /// Pick the muscles, Titan picks the exercises.
    private var tailorMade: some View {
        let parts = BodyPart.saved(partsRaw)
        return Card(tint: JarvisPalette.gold) {
            HUDLabel("Séance sur mesure", color: JarvisPalette.gold)
            Text("Touche les muscles à travailler : Titan choisit les exercices.")
                .font(.caption).foregroundStyle(.secondary)
            BodyPartChips(selection: Binding(get: { parts }, set: { partsRaw = BodyPart.raw($0) }))
            Button { preparing = WorkoutSource(parts: parts) } label: {
                Label("Voir ma séance", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
            }
            .buttonStyle(.neon(JarvisPalette.gold))
            .disabled(parts.isEmpty)
            .opacity(parts.isEmpty ? 0.4 : 1)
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
    @Query private var friends: [Friend]
    @AppStorage(Prefs.voiceKey) private var voice = true
    @State private var confirmQuit = false
    @State private var percentFor: Int?
    @State private var showAdd = false

    private var equipment: Set<Equipment> {
        let id = profiles.first?.activeGymID
        return (gyms.first { $0.id == id } ?? gyms.first)?.equipment ?? Set(Equipment.allCases)
    }

    var body: some View {
        if let w = engine.active {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(w)
                    GymToolsBar()
                    if let tip = engine.tip {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "wand.and.stars").foregroundStyle(JarvisPalette.gold)
                            Text(tip).font(.caption.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            Button { engine.tip = nil } label: { Image(systemName: "xmark").font(.caption) }
                                .accessibilityLabel("Masquer")
                        }
                        .padding(12)
                        .glass(cornerRadius: 14, tint: JarvisPalette.gold)
                    }
                    CrewLivePanel()
                    ForEach(w.cardio.filter { $0.placement == .start }) { CardioCard(block: $0) }
                    ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, e in
                        ExerciseCard(index: i, exercise: e, crew: w.crew, equipment: equipment,
                                     onPercent: { percentFor = i },
                                     onSwap: { def in engine.swap(ex: i, to: def, sessions: sessions, records: records, friends: friends) })
                    }
                    ForEach(w.cardio.filter { $0.placement == .end }) { CardioCard(block: $0) }
                    HStack(spacing: 10) {
                        Button { showAdd = true } label: { Label("Exercice", systemImage: "plus").frame(maxWidth: .infinity) }
                            .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                        Button { addCardio() } label: { Label("Cardio", systemImage: "heart.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(.neon(JarvisPalette.red, filled: false))
                    }
                    Button("Terminer et enregistrer") {
                        engine.finish(context: context, sessions: sessions, records: records, friends: friends, profile: profiles.first)
                    }
                    .buttonStyle(.neon(JarvisPalette.green))
                    Button(confirmQuit ? "Confirmer : tout effacer" : "Abandonner la séance") {
                        if confirmQuit { engine.cancel(); CrewLink.shared.stop() } else { confirmQuit = true }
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button { voice.toggle() } label: { Image(systemName: voice ? "speaker.wave.2.fill" : "speaker.slash.fill") }
                        .accessibilityLabel(voice ? "Couper le coach vocal" : "Activer le coach vocal")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                }
            }
            .sheet(item: Binding(get: { percentFor.map { PercentTarget(ex: $0) } }, set: { percentFor = $0?.ex })) { t in
                if let e = engine.active?.exercises[safe: t.ex] {
                    PercentSheet(exerciseID: e.exerciseID, setCount: max(1, e.sets.filter { !$0.done && !$0.isWarmup }.count)) { pct, orm, count in
                        engine.applyPercent(pct, oneRM: orm, sets: count, ex: t.ex)
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                ExercisePicker(equipment: equipment, title: "Ajouter") { def in
                    engine.append(def, sessions: sessions, records: records, friends: friends)
                }
            }
        }
    }

    private func addCardio() {
        let d = UserDefaults.standard
        let wanted = Equipment(rawValue: d.string(forKey: Prefs.cardioMachineKey) ?? "") ?? .treadmill
        let machine = equipment.contains(wanted) ? wanted : (CardioLibrary.machines.first { equipment.contains($0) } ?? wanted)
        engine.addCardio(CardioLibrary.block(machine: machine, kind: .liss, minutes: d.object(forKey: Prefs.cardioMinutesKey) as? Int ?? 10, placement: .end))
    }

    private func header(_ w: ActiveWorkout) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HUDLabel(w.isGroup ? "Séance à \(w.crew.count)" : (w.remotePartners.isEmpty ? "Séance en cours" : "Séance avec \(w.remotePartners.joined(separator: ", "))"),
                             color: JarvisPalette.green)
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
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                let end = ctx.date.addingTimeInterval(SessionPlanner.remainingSeconds(w))
                HStack(spacing: 6) {
                    Image(systemName: "flag.checkered").foregroundStyle(JarvisPalette.cyan)
                    Text("Fin estimée \(end.formatted(date: .omitted, time: .shortened))\(w.deadline.map { " · limite \($0.formatted(date: .omitted, time: .shortened))" } ?? "")")
                        .font(.caption.weight(.semibold)).foregroundStyle(.white)
                    if w.deadline != nil || w.targetMinutes != nil {
                        let goal = w.deadline ?? w.start.addingTimeInterval(Double(w.targetMinutes ?? 0) * 60)
                        let diff = Int((end.timeIntervalSince(goal) / 60).rounded())
                        Text(diff > 2 ? "· \(diff) min de retard" : diff < -2 ? "· \(-diff) min d'avance" : "· dans les temps")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(diff > 2 ? JarvisPalette.red : JarvisPalette.green)
                    }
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
        if let w = engine.active, !w.memberRests.isEmpty {
            GroupRestBar(workout: w)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let w = engine.active, let end = w.restEnd, let start = w.restStart, end > start {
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

/// Several people on one iPhone: one chrono per person, each with its own +30 s and Passer.
private struct GroupRestBar: View {
    let workout: ActiveWorkout
    @Environment(WorkoutEngine.self) private var engine

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            VStack(spacing: 8) {
                ForEach(workout.memberRests, id: \.memberID) { r in
                    row(r, now: ctx.date)
                }
            }
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(JarvisPalette.ink.opacity(0.94))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.12)))
                    .shadow(color: .black.opacity(0.5), radius: 16)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
    }

    private func row(_ r: MemberRest, now: Date) -> some View {
        let member = workout.crew.first { $0.id == r.memberID }
        let color = CrewColors.color(member?.colorIndex ?? 0)
        let left = r.end.timeIntervalSince(now)
        let total = max(1, r.end.timeIntervalSince(r.start))
        let next = workout.nextSet(for: r.memberID).map { workout.exercises[$0.ex].name }
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(color.opacity(0.25), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: max(0, min(1, left / total)))
                    .stroke(left > 0 ? color : JarvisPalette.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(member?.name ?? "").font(.caption.weight(.bold)).foregroundStyle(color).lineLimit(1)
                Text(left > 0 ? Fmt.clock(left) : "À toi !").mono(24, .heavy).foregroundStyle(.white)
                if let next { Text(next).font(.caption2).foregroundStyle(.white.opacity(0.6)).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Button("+30 s") { engine.addRest(30, member: r.memberID) }
                .font(.subheadline.weight(.bold)).padding(.horizontal, 10).frame(minHeight: 44)
                .background(Capsule().fill(.white.opacity(0.12)))
            Button(left > 0 ? "Passer" : "OK") { engine.skipRest(member: r.memberID) }
                .font(.subheadline.weight(.bold)).padding(.horizontal, 10).frame(minHeight: 44)
                .background(Capsule().fill(.white.opacity(0.12)))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .sensoryFeedback(.success, trigger: left <= 0)
    }
}

// MARK: - Summary

struct SummarySheet: View {
    let summary: WorkoutSummary
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var records: [PersonalRecord]
    @Query private var profiles: [Profile]
    @Query private var nutrition: [NutritionDay]
    @Query(sort: \BodyEntry.date, order: .reverse) private var bodyEntries: [BodyEntry]
    @AppStorage(StrengthRank.femaleKey) private var female = false

    private struct RankUp: Identifiable {
        let label: String
        let tier: StrengthRank.Tier
        let first: Bool
        var id: String { label }
    }

    /// Strength ranks gained (or obtained for the first time) with this workout.
    private var rankUps: [RankUp] {
        guard let bodyWeight = bodyEntries.first(where: { $0.weight != nil })?.weight else { return [] }
        let now = StrengthRank.compute(sessions: sessions, records: records, bodyWeight: bodyWeight, female: female)
        let before = StrengthRank.compute(sessions: Array(sessions.dropFirst()), records: records.filter { $0.date < summary.date },
                                          bodyWeight: bodyWeight, female: female)
        var out: [RankUp] = []
        if let t = now.tier, let old = before.tier, !before.isProvisional, t > old {
            out.append(RankUp(label: "Rang général", tier: t, first: false))
        }
        for (a, b) in zip(now.areas, before.areas) {
            guard let t = a.tier, b.tier.map({ t > $0 }) ?? true else { continue }
            out.append(RankUp(label: a.area.label, tier: t, first: b.tier == nil))
        }
        return out
    }

    var body: some View {
        let total = Gamification.totalXP(sessions: sessions, records: records, profile: profiles.first)
        let level = Gamification.level(xp: total)
        let before = Gamification.level(xp: max(0, total - summary.xp))
        let goal = NutritionPlan.targets(bodyWeight: bodyEntries.first { $0.weight != nil }?.weight, goal: profiles.first?.goal ?? .muscle).protein
        let now = Gamification.badges(sessions: sessions, records: records, nutrition: nutrition, profile: profiles.first, proteinGoal: goal)
        let older = Gamification.badges(sessions: Array(sessions.dropFirst()), records: records.filter { $0.date < summary.date },
                                        nutrition: nutrition, profile: profiles.first, proteinGoal: goal)
        let newBadges = now.filter { b in b.earned && !(older.first { $0.id == b.id }?.earned ?? false) }
        let ranks = rankUps
        return ScrollView {
            VStack(spacing: 20) {
                Image(systemName: summary.prs.isEmpty ? "checkmark.seal.fill" : "trophy.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(summary.prs.isEmpty ? JarvisPalette.green : JarvisPalette.gold)
                    .glow(summary.prs.isEmpty ? JarvisPalette.green : JarvisPalette.gold, radius: 18)
                    .padding(.top, 30)
                Text("Séance enregistrée").hud(26, .heavy).foregroundStyle(.white)
                Text(summary.name).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    StatTile(value: Fmt.clock(summary.duration), label: summary.targetMinutes.map { "Durée (objectif \($0) min)" } ?? "Durée")
                    if summary.sets > 0 {
                        StatTile(value: "\(summary.sets)", label: "Séries", color: JarvisPalette.green)
                        StatTile(value: "\(Int(summary.volume)) kg", label: "Soulevés", color: JarvisPalette.gold)
                    }
                    if summary.cardioMinutes > 0 {
                        StatTile(value: "\(Int(summary.cardioMinutes.rounded())) min", label: "Cardio", color: JarvisPalette.red)
                    }
                }
                Card(tint: level.color) {
                    HStack {
                        HUDLabel("Niveau \(level.level) · \(level.rank)", color: level.color)
                        Spacer()
                        Text("+\(summary.xp) XP").mono(18, .heavy).foregroundStyle(JarvisPalette.cyan).glow()
                    }
                    ProgressView(value: level.progress).tint(level.color)
                    if level.level > before.level {
                        Label("Niveau supérieur !", systemImage: "arrow.up.circle.fill").font(.headline).foregroundStyle(level.color)
                    } else {
                        Text("\(level.next - level.xp) XP avant le niveau \(level.level + 1)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !ranks.isEmpty {
                    Card(tint: JarvisPalette.gold) {
                        HUDLabel("Rang de force", color: JarvisPalette.gold)
                        ForEach(ranks) { r in
                            HStack(spacing: 12) {
                                RankBadge(tier: r.tier, size: 32)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("\(r.label) : \(r.tier.name)").font(.headline).foregroundStyle(.white)
                                    Text(r.first ? "Premier classement" : "Tu montes d'un rang !").font(.caption).foregroundStyle(r.tier.color)
                                }
                            }
                        }
                    }
                }
                if !newBadges.isEmpty {
                    Card(tint: JarvisPalette.gold) {
                        HUDLabel("Badge\(newBadges.count > 1 ? "s" : "") débloqué\(newBadges.count > 1 ? "s" : "")", color: JarvisPalette.gold)
                        ForEach(newBadges) { b in
                            Label { Text(b.title).foregroundStyle(.white) } icon: { Image(systemName: b.symbol).foregroundStyle(b.color) }
                        }
                    }
                }
                if summary.scores.count > 1 {
                    Card(tint: JarvisPalette.green) {
                        HUDLabel("Classement", color: JarvisPalette.green)
                        ForEach(Array(summary.scores.enumerated()), id: \.element.id) { i, s in
                            HStack {
                                Text(i == 0 ? "🥇" : i == 1 ? "🥈" : "🥉").opacity(i < 3 ? 1 : 0)
                                Text(s.name).font(.headline).foregroundStyle(s.isMe ? JarvisPalette.cyan : .white)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 0) {
                                    Text("\(Int(s.volume)) kg").mono(15, .bold).foregroundStyle(.white)
                                    Text("\(s.sets) séries\(s.prs > 0 ? " · \(s.prs) PR" : "")").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if summary.prs.isEmpty {
                    Text("Pas de record aujourd'hui : la régularité fait le travail.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                } else {
                    Card(tint: JarvisPalette.gold) {
                        HUDLabel("Nouveaux records", color: JarvisPalette.gold)
                        ForEach(summary.prs) { p in
                            HStack {
                                Text(summary.scores.count > 1 ? "\(p.who) · \(p.name)" : p.name).foregroundStyle(.white)
                                Spacer()
                                Text("\(Fmt.kg(p.weight)) × \(p.reps)").mono(15, .bold).foregroundStyle(JarvisPalette.gold)
                            }
                        }
                    }
                }
                ShareCardButton("Partager ma séance") { SessionShareCard(summary: summary, level: level) }
                Button("Fermer") {
                    CrewLink.shared.stop()
                    dismiss()
                }
                .buttonStyle(.neon)
            }
            .padding(24)
        }
        .background(JarvisBackground())
        .presentationDetents([.large])
    }
}
