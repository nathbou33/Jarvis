import SwiftUI
import SwiftData

/// "Jarvis": a training coach powered by Claude that knows the user's program, gym, records and recent workouts.
struct CoachView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CoachMessage.date) private var messages: [CoachMessage]
    @Query private var profiles: [Profile]
    @Query private var gyms: [Gym]
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \PersonalRecord.date, order: .reverse) private var records: [PersonalRecord]
    @Query(sort: \BodyEntry.date, order: .reverse) private var bodyEntries: [BodyEntry]
    @Query(sort: \NutritionDay.day, order: .reverse) private var nutrition: [NutritionDay]
    @State private var input = ""
    @State private var streaming = ""
    @State private var thinking = false
    @State private var error: String?
    @State private var task: Task<Void, Never>?
    @State private var showSettings = false
    @FocusState private var focused: Bool

    @State private var hasKey = Keychain.apiKey != nil
    @Environment(\.openURL) private var openURL
    /// Apple Intelligence on this iPhone: free chat without a key.
    private let appleAI = AppleCoach.isAvailable

    private let suggestions = [
        "Analyse ma dernière séance",
        "Pourquoi je stagne au développé couché ?",
        "Que changer pour avoir de plus gros bras ?",
        "Fais-moi une séance de 45 min avec les machines de ma salle",
        "Mes épaules sont-elles assez travaillées ?",
        "Combien de protéines par jour pour moi ?",
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            header
                            if messages.isEmpty {
                                offlineSection
                                if !hasKey { keyPrompt }
                                suggestionList
                            }
                            ForEach(messages) { m in
                                Bubble(text: m.text, fromUser: m.role == "user")
                            }
                            if thinking || !streaming.isEmpty {
                                Bubble(text: streaming.isEmpty ? "…" : streaming, fromUser: false, live: true)
                            }
                            if let error {
                                Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(JarvisPalette.red)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(20)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: streaming) { proxy.scrollTo("bottom", anchor: .bottom) }
                    .onChange(of: messages.count) { withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
                    .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                inputBar
            }
            .background(JarvisBackground())
            .toolbar {
                if !messages.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button(role: .destructive) { clear() } label: { Label("Effacer la conversation", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle") }
                    }
                }
            }
            .sheet(isPresented: $showSettings, onDismiss: { hasKey = Keychain.apiKey != nil }) { SettingsView() }
            .onAppear { hasKey = Keychain.apiKey != nil }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(JarvisPalette.cyan.opacity(0.3), lineWidth: 1)
                Circle().fill(RadialGradient(colors: [JarvisPalette.cyan.opacity(thinking ? 0.9 : 0.5), .clear], center: .center, startRadius: 1, endRadius: 26))
                Image(systemName: "waveform").font(.title3.weight(.bold)).foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative, isActive: thinking)
            }
            .frame(width: 54, height: 54)
            .glow()
            VStack(alignment: .leading, spacing: 2) {
                Text("Titan").hud(28, .heavy).foregroundStyle(.white)
                Text("Ton coach. Il connaît ta salle, ton programme et tes records.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Analyses computed on the phone: no key, no internet.
    private var offlineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HUDLabel("Analyses de Titan · sans clé, sans internet")
            InsightsList(insights: OfflineCoach.insights(sessions: sessions, records: records, templates: templates, profile: profiles.first,
                                                         bodyWeight: bodyEntries.first { $0.weight != nil }?.weight))
            RecoveryMapCard(sessions: sessions)
        }
    }

    private var keyPrompt: some View {
        Card(tint: JarvisPalette.gold) {
            HUDLabel("Discuter avec Titan · gratuit", color: JarvisPalette.gold)
            if appleAI {
                Label("Le chat utilise l'IA d'Apple intégrée à ton iPhone : gratuit, sans clé, même sans internet.", systemImage: "apple.logo")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            } else {
                Text("Pose ta question en bas : Titan ouvre Claude (app ou site claude.ai) avec ta question et tes données déjà écrites. Un compte Claude gratuit suffit, rien à payer.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                if let why = AppleCoach.unavailableReason {
                    Text("Pour discuter directement dans Titan, gratuitement : \(why)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("Option payante : une clé API Claude (Réglages) donne les réponses les plus précises, directement ici.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Réglages") { showSettings = true }.buttonStyle(.neon(JarvisPalette.gold, filled: false))
        }
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HUDLabel("Demande-moi")
            ForEach(suggestions, id: \.self) { s in
                Button { send(s) } label: {
                    HStack {
                        Text(s).font(.subheadline).foregroundStyle(.white).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(JarvisPalette.cyan)
                    }
                    .padding(14)
                    .glass(cornerRadius: 14)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField(hasKey || appleAI ? "Demande à Titan…" : "Ta question (ouvre Claude, gratuit)…", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(JarvisPalette.cyan.opacity(focused ? 0.6 : 0.15)))
            Button {
                if task != nil { stop() } else { send(input) }
            } label: {
                Image(systemName: task != nil ? "stop.fill" : "arrow.up")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.black)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(JarvisPalette.cyan))
                    .glow()
            }
            .disabled(task == nil && input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel(task != nil ? "Arrêter" : "Envoyer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    // MARK: Chat

    private func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, task == nil else { return }
        input = ""
        error = nil
        let system = CoachContext.systemPrompt(profile: profiles.first, gym: activeGym, templates: templates,
                                               sessions: sessions, records: records, body: bodyEntries,
                                               nutrition: nutrition)
        // No key and no Apple Intelligence: the free Claude app / site, with the question and the data written in.
        if !hasKey && !appleAI {
            if let url = AppleCoach.claudeWebURL(system: system, question: text) { openURL(url) }
            return
        }
        context.insert(CoachMessage(role: "user", text: text))
        try? context.save()
        // Last 20 messages; the API needs the conversation to start with the user.
        var turns = messages.suffix(20).map { ClaudeClient.Turn(role: $0.role, text: $0.text) }
        if turns.last?.text != text || turns.last?.role != "user" { turns.append(.init(role: "user", text: text)) }
        while let first = turns.first, first.role != "user" { turns.removeFirst() }
        thinking = true
        streaming = ""
        let useApple = !hasKey
        task = Task {
            do {
                if useApple {
                    streaming = try await AppleCoach.reply(system: system, turns: turns)
                    finishReply()
                    return
                }
                let client = try ClaudeClient()
                for try await chunk in client.stream(system: system, turns: turns) {
                    thinking = false
                    streaming += chunk
                }
                finishReply()
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
                finishReply()
            }
        }
    }

    private func finishReply() {
        let reply = streaming.trimmingCharacters(in: .whitespacesAndNewlines)
        if !reply.isEmpty {
            context.insert(CoachMessage(role: "assistant", text: reply))
            try? context.save()
        }
        streaming = ""
        thinking = false
        task = nil
    }

    private func stop() {
        task?.cancel()
    }

    private func clear() {
        stop()
        messages.forEach { context.delete($0) }
        try? context.save()
    }

    private var activeGym: Gym? {
        let id = profiles.first?.activeGymID
        return gyms.first { $0.id == id } ?? gyms.first
    }
}

/// One chat bubble. Assistant replies render Markdown (bold, lists).
private struct Bubble: View {
    let text: String
    let fromUser: Bool
    var live = false

    var body: some View {
        HStack {
            if fromUser { Spacer(minLength: 50) }
            Group {
                if let md = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
                    Text(md)
                } else {
                    Text(text)
                }
            }
            .font(.subheadline)
            .foregroundStyle(fromUser ? Color.black : .white)
            .textSelection(.enabled)
            .padding(14)
            .background {
                if fromUser {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(JarvisPalette.cyan)
                } else {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(JarvisPalette.panel.opacity(0.8))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(JarvisPalette.cyan.opacity(live ? 0.6 : 0.2)))
                }
            }
            if !fromUser { Spacer(minLength: 30) }
        }
    }
}

/// Builds the coach's system prompt from the user's data.
enum CoachContext {
    static func systemPrompt(profile: Profile?, gym: Gym?, templates: [WorkoutTemplate], sessions: [WorkoutSession],
                             records: [PersonalRecord], body: [BodyEntry], nutrition: [NutritionDay] = []) -> String {
        var s = """
        Tu es Titan, le coach de musculation personnel de l'utilisateur, intégré à son app iPhone. \
        Réponds en français, en tutoyant, de façon directe et concrète, comme un coach expérimenté : chiffres précis (charges en kg, séries, reps, repos), \
        pas de généralités. Réponses courtes par défaut (quelques phrases ou une courte liste), plus détaillées seulement si on te le demande. \
        Appuie-toi sur les données ci-dessous ; si une info manque, dis-le simplement. \
        Ne propose que des exercices faisables avec le matériel de sa salle. \
        Pour toute douleur ou blessure, conseille d'arrêter l'exercice et de consulter un professionnel de santé. \
        Pas d'emojis. Mise en forme : texte simple, gras avec ** si utile, listes avec des tirets.

        """
        if let p = profile {
            s += "\n# Profil\n"
            if !p.name.isEmpty { s += "Prénom : \(p.name)\n" }
            s += "Objectif : \(p.goal.label). Niveau : \(p.level.label). \(p.weeklyTarget) séances haut du corps par semaine"
            s += p.includeLegs ? ", jambes en option.\n" : ", pas de jambes.\n"
            if !p.priorityGroups.isEmpty { s += "Muscles prioritaires : \(p.priorityGroups.map(\.label).joined(separator: ", ")).\n" }
            s += "Intensité par défaut des séries en % : \(Int((p.defaultPercent * 100).rounded())) % du 1RM.\n"
        }
        if let w = body.first(where: { $0.weight != nil })?.weight { s += "Poids de corps : \(Fmt.kg(w)).\n" }
        let level = Gamification.level(xp: Gamification.totalXP(sessions: sessions, records: records, profile: profile))
        s += "Niveau dans l'app : \(level.level) (\(level.rank)). Durée de séance préférée : \(Prefs.minutes) min.\n"
        let goals = NutritionPlan.targets(bodyWeight: body.first(where: { $0.weight != nil })?.weight, goal: profile?.goal ?? .muscle)
        s += "\n# Nutrition\nObjectifs/jour : \(Int(goals.protein)) g de protéines, \(Int(goals.kcal)) kcal, \(String(format: "%.1f", goals.water)) L d'eau.\n"
        if let today = nutrition.first(where: { Calendar.current.isDateInToday($0.day) }) {
            s += "Aujourd'hui : \(Int(today.protein)) g de protéines, \(Int(today.kcal)) kcal, \(String(format: "%.1f", today.water)) L d'eau"
            if !today.meals.isEmpty { s += " (\(today.meals.map(\.name).joined(separator: ", ")))" }
            s += ".\n"
        }
        if let g = gym {
            s += "\n# Salle : \(g.name)\n"
            s += "Matériel disponible : \(g.equipment.map(\.label).sorted().joined(separator: ", ")).\n"
        }
        if !templates.isEmpty {
            s += "\n# Programme\n"
            for t in templates {
                s += "- \(t.name)\(t.isOptional ? " (optionnelle)" : "") : "
                let items: [String] = t.exercises.map { (e: PlannedExercise) -> String in
                    var line = "\(e.name) \(e.sets)×\(e.repMin)-\(e.repMax)"
                    if let pct = e.percent { line += " à \(Int((pct * 100).rounded())) %" }
                    return line
                }
                s += items.joined(separator: " ; ")
                s += "\n"
            }
        }
        var ids = Set(records.map(\.exerciseID))
        for x in sessions.prefix(30) { for e in x.entries { ids.insert(e.exerciseID) } }
        let oneRMs = ids.compactMap { id -> (String, Double)? in
            guard let v = Brain.currentOneRM(id, sessions: sessions, records: records) else { return nil }
            return (ExerciseLibrary.def(id)?.name ?? id, v)
        }.sorted { $0.1 > $1.1 }
        if !oneRMs.isEmpty {
            s += "\n# 1RM estimés actuels\n"
            s += oneRMs.prefix(25).map { "\($0.0) : \(Fmt.kg($0.1.rounded()))" }.joined(separator: "\n") + "\n"
        }
        if !records.isEmpty {
            s += "\n# Derniers records\n"
            s += records.prefix(10).map { "\($0.date.shortLabel) \($0.exerciseName) \(Fmt.kg($0.weight)) × \($0.reps)" }.joined(separator: "\n") + "\n"
        }
        if !sessions.isEmpty {
            s += "\n# Dernières séances (de la plus récente à la plus ancienne)\n"
            for x in sessions.prefix(8) {
                s += "## \(x.date.dayLabel) · \(x.name) · \(Fmt.clock(x.duration))"
                if let t = x.targetMinutes { s += " (objectif \(t) min)" }
                if !x.partners.isEmpty { s += " avec \(x.partners.joined(separator: ", "))" }
                s += "\n"
                for e in x.entries {
                    s += "- \(e.name) : " + e.sets.map { "\(Fmt.kg($0.weight, unit: false))×\($0.reps)" }.joined(separator: ", ") + "\n"
                }
            }
            let weekly = Brain.weeklySetsByMuscle(sessions: sessions)
            if !weekly.isEmpty {
                s += "\n# Séries par muscle sur 7 jours\n"
                s += weekly.map { "\($0.0.label) : \(String(format: "%.0f", $0.1))" }.joined(separator: ", ") + "\n"
            }
            let target = profile?.weeklyTarget ?? 3
            s += "Semaines complètes d'affilée : \(Brain.streak(sessions: sessions, target: target)).\n"
        } else {
            s += "\nAucune séance enregistrée pour l'instant.\n"
        }
        s += "\nDate du jour : \(Date().dayLabel).\n"
        return s
    }
}
