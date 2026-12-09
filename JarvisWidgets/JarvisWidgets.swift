import WidgetKit
import SwiftUI
import AppIntents

@main
struct JarvisWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        NextWorkoutWidget()
        WorkoutLiveActivity()
    }
}

// MARK: - Timeline

struct WeekEntry: TimelineEntry {
    let date: Date
    let summary: WeekSummary
    /// A workout in progress: the widget turns into the workout remote.
    let live: LiveWorkoutSnapshot?
}

struct WeekProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekEntry { WeekEntry(date: .now, summary: .placeholder, live: nil) }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        completion(WeekEntry(date: .now, summary: WeekSummary.load() ?? .placeholder, live: context.isPreview ? nil : LiveWorkoutSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let summary = WeekSummary.load() ?? .placeholder
        let live = LiveWorkoutSnapshot.load()
        var entries = [WeekEntry(date: .now, summary: summary, live: live)]
        // During a rest: a second entry at the end of it, which shows "C'est parti" and the next set.
        if let live, let end = live.restEnd, end > .now {
            entries.append(WeekEntry(date: end, summary: summary, live: live))
        }
        // Back to the week after a forgotten workout, and refresh for the new day / new week.
        let refresh = live != nil ? Date().addingTimeInterval(30 * 60) : (Calendar.current.date(byAdding: .hour, value: 3, to: .now) ?? .now)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

// MARK: - Week widget (home screen + lock screen), becomes the workout remote during a workout

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JarvisWeek", provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Titan")
        .description("Ta semaine, ta prochaine séance… et pendant la séance : la série à faire, le repos et le bouton Valider.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WidgetBackground: View {
    var body: some View {
        ZStack {
            JarvisPalette.ink
            RadialGradient(colors: [JarvisPalette.blue.opacity(0.45), .clear], center: .topLeading, startRadius: 0, endRadius: 240)
            RadialGradient(colors: [JarvisPalette.cyan.opacity(0.12), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 200)
        }
    }
}

struct WeekWidgetView: View {
    let entry: WeekEntry
    @Environment(\.widgetFamily) private var family

    private var s: WeekSummary { entry.summary }

    var body: some View {
        if let live = entry.live {
            LiveWidgetView(live: live, date: entry.date, family: family)
        } else {
            week
        }
    }

    @ViewBuilder
    private var week: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(min(s.done, s.target)), in: 0...Double(max(1, s.target))) {
                Image(systemName: "dumbbell.fill")
            } currentValueLabel: {
                Text("\(s.done)/\(s.target)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("TITAN · \(s.done)/\(s.target)").font(.headline).widgetAccentable()
                Text(s.nextWorkout).font(.caption).lineLimit(1)
                Text(s.streakWeeks > 0 ? "🔥 \(s.streakWeeks) sem. d'affilée" : "Cette semaine").font(.caption2)
            }
        case .accessoryInline:
            Text("\(s.done)/\(s.target) séances · \(s.nextWorkout)")
        case .systemLarge:
            large
        case .systemMedium:
            HStack(spacing: 14) {
                VStack(spacing: 8) {
                    WeekRing(done: s.done, target: s.target).frame(width: 92, height: 92)
                    DaysStrip(days: s.days ?? [], compact: true)
                }
                VStack(alignment: .leading, spacing: 5) {
                    WidgetLabel("PROCHAINE SÉANCE")
                    Text(s.nextWorkout).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                    if let first = s.nextExercises?.first {
                        Text(first + ((s.nextExercises?.count ?? 0) > 1 ? " +\((s.nextExercises?.count ?? 1) - 1)" : ""))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    WidgetLabel("DERNIER RECORD").padding(.top, 2)
                    Text(s.lastPR).font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold).lineLimit(1)
                    if s.streakWeeks > 0 {
                        Text("🔥 \(s.streakWeeks) semaine\(s.streakWeeks > 1 ? "s" : "") d'affilée").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(spacing: 6) {
                WeekRing(done: s.done, target: s.target).frame(width: 84, height: 84)
                DaysStrip(days: s.days ?? [], compact: true)
                if s.streakWeeks > 0 {
                    Text("🔥 \(s.streakWeeks) sem.").font(.system(size: 10, weight: .bold)).foregroundStyle(JarvisPalette.gold)
                } else {
                    Text(s.nextWorkout).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                }
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                WeekRing(done: s.done, target: s.target).frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 6) {
                    WidgetLabel("CETTE SEMAINE")
                    DaysStrip(days: s.days ?? [], compact: false)
                    HStack(spacing: 10) {
                        if let v = s.weekVolume, v > 0 {
                            stat(v >= 1000 ? String(format: "%.1f t", v / 1000) : "\(Int(v)) kg", "soulevés")
                        }
                        if s.streakWeeks > 0 { stat("🔥 \(s.streakWeeks)", "sem. d'affilée") }
                    }
                }
                Spacer(minLength: 0)
            }
            Divider().overlay(JarvisPalette.cyan.opacity(0.25))
            HStack {
                Image(systemName: s.nextSymbol ?? "bolt.fill").foregroundStyle(JarvisPalette.cyan)
                VStack(alignment: .leading, spacing: 1) {
                    WidgetLabel("PROCHAINE SÉANCE")
                    Text(s.nextWorkout).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                }
                Spacer()
                Link(destination: URL(string: "titan://workout")!) {
                    Text("Lancer").font(.caption.weight(.bold)).foregroundStyle(JarvisPalette.ink)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(JarvisPalette.cyan, in: Capsule())
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array((s.nextExercises ?? []).prefix(5).enumerated()), id: \.offset) { i, line in
                    HStack(spacing: 6) {
                        Text("\(i + 1)").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(JarvisPalette.cyan)
                            .frame(width: 16, height: 16).background(JarvisPalette.cyan.opacity(0.15), in: Circle())
                        Text(line).font(.caption).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
                    }
                }
                if (s.nextExercises?.count ?? 0) > 5 {
                    Text("+ \((s.nextExercises?.count ?? 0) - 5) exercices").font(.caption2).foregroundStyle(.secondary).padding(.leading, 22)
                }
            }
            Spacer(minLength: 0)
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    WidgetLabel("DERNIER RECORD")
                    Text(s.lastPR).font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold).lineLimit(1)
                }
                Spacer()
                if let last = s.lastWorkout {
                    VStack(alignment: .trailing, spacing: 1) {
                        WidgetLabel("DERNIÈRE SÉANCE")
                        Text(last).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(label).font(.system(size: 9)).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Workout in progress (home screen and lock screen widgets)

struct LiveWidgetView: View {
    let live: LiveWorkoutSnapshot
    let date: Date
    let family: WidgetFamily

    private var resting: Bool { live.resting(at: date) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            if resting, let start = live.restStart, let end = live.restEnd {
                ProgressView(timerInterval: start...end, countsDown: true) {
                    Image(systemName: "timer")
                } currentValueLabel: {
                    Text(timerInterval: start...end, countsDown: true).monospacedDigit()
                }
                .progressViewStyle(.circular)
            } else {
                Gauge(value: Double(live.doneSets), in: 0...Double(max(1, live.allSets))) {
                    Image(systemName: "dumbbell.fill")
                } currentValueLabel: {
                    Text("\(live.doneSets)")
                }
                .gaugeStyle(.accessoryCircularCapacity)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                if resting, let end = live.restEnd {
                    HStack(spacing: 4) {
                        Text("REPOS").font(.caption2.weight(.heavy)).widgetAccentable()
                        Text(timerInterval: date...end, countsDown: true).font(.headline.monospacedDigit())
                    }
                } else {
                    Text("À TOI · \(live.setLabel)").font(.caption2.weight(.heavy)).widgetAccentable()
                }
                Text(live.exercise).font(.caption).lineLimit(1)
                Text(live.target).font(.caption.weight(.bold)).lineLimit(1)
            }
        case .accessoryInline:
            Text("\(live.exercise) · \(live.target)")
        case .systemSmall:
            small
        default:
            wide
        }
    }

    private var header: some View {
        HStack {
            Text("TITAN").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(JarvisPalette.cyan)
            Spacer()
            Text("\(live.doneSets)/\(live.allSets)").font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(JarvisPalette.green)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            if resting, let start = live.restStart, let end = live.restEnd {
                Text(timerInterval: start...end, countsDown: true)
                    .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(JarvisPalette.red)
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(JarvisPalette.red)
            } else {
                Text(live.canComplete ? "À TOI" : "BRAVO").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(JarvisPalette.green)
            }
            Text(live.exercise).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
            Text(live.target).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(JarvisPalette.cyan).lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if live.canComplete {
                Button(intent: CompleteSetIntent()) {
                    Label("Valider", systemImage: "checkmark").font(.caption.weight(.bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(JarvisPalette.green).foregroundStyle(JarvisPalette.ink)
            }
        }
    }

    private var wide: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TITAN · \(live.workoutName.uppercased())").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded)
                    .foregroundStyle(JarvisPalette.cyan).lineLimit(1)
                Spacer()
                Text("\(live.doneSets)/\(live.allSets) séries").font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(JarvisPalette.green)
            }
            HStack(alignment: .center, spacing: 12) {
                if resting, let start = live.restStart, let end = live.restEnd {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("REPOS").font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(JarvisPalette.red)
                        Text(timerInterval: start...end, countsDown: true)
                            .font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(JarvisPalette.red).frame(maxWidth: 110, alignment: .leading)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text((resting ? "ENSUITE · " : "À TOI · ") + live.setLabel.uppercased())
                        .font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(resting ? Color.secondary : JarvisPalette.green)
                    Text(live.exercise).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                    Text(live.target).font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(JarvisPalette.cyan)
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            LiveButtons(canComplete: live.canComplete, resting: resting, canSwitch: live.canSwitch ?? false)
        }
    }
}

/// "+30 s", "Passer" during the rest, and the big "Valider la série".
struct LiveButtons: View {
    let canComplete: Bool
    let resting: Bool
    var canSwitch = false

    var body: some View {
        HStack(spacing: 8) {
            if canSwitch {
                Button(intent: SwitchExerciseIntent()) {
                    Label("Autre exo", systemImage: "arrow.left.arrow.right").labelStyle(.iconOnly).font(.caption.weight(.bold))
                }
                .buttonStyle(.bordered).tint(JarvisPalette.cyan)
            }
            if resting {
                Button(intent: AddRestIntent()) { Text("+30 s").font(.caption.weight(.bold)) }
                    .buttonStyle(.bordered).tint(JarvisPalette.red)
                Button(intent: SkipRestIntent()) { Text("Passer").font(.caption.weight(.bold)) }
                    .buttonStyle(.bordered).tint(.white)
            }
            if canComplete {
                Button(intent: CompleteSetIntent()) {
                    Label("Valider la série", systemImage: "checkmark").font(.caption.weight(.heavy)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(JarvisPalette.green).foregroundStyle(JarvisPalette.ink)
            } else {
                Text("Séance finie : ouvre Titan pour l'enregistrer").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Next workout widget

struct NextWorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TitanNext", provider: WeekProvider()) { entry in
            NextWorkoutView(s: entry.summary)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Prochaine séance")
        .description("Les exercices de ta prochaine séance et ton dernier record.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NextWorkoutView: View {
    let s: WeekSummary
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: s.nextSymbol ?? "bolt.fill").foregroundStyle(JarvisPalette.cyan)
                WidgetLabel("PROCHAINE SÉANCE")
            }
            Text(s.nextWorkout).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(family == .systemSmall ? 2 : 1)
            ForEach(Array((s.nextExercises ?? []).prefix(family == .systemSmall ? 2 : 3).enumerated()), id: \.offset) { _, line in
                Text("• " + line).font(.caption2).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
            }
            Spacer(minLength: 0)
            if family == .systemMedium {
                HStack {
                    Text("🏆 " + s.lastPR).font(.caption2.weight(.semibold)).foregroundStyle(JarvisPalette.gold).lineLimit(1)
                    Spacer()
                    Text("\(s.done)/\(s.target) cette sem.").font(.caption2.weight(.bold)).foregroundStyle(JarvisPalette.cyan)
                }
            } else {
                Text("\(s.done)/\(s.target) cette semaine").font(.caption2.weight(.bold)).foregroundStyle(JarvisPalette.cyan)
            }
        }
        .widgetURL(URL(string: "titan://workout"))
    }
}

// MARK: - Pieces

struct WidgetLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 9, weight: .bold)).fontWidth(.expanded).kerning(1).foregroundStyle(JarvisPalette.cyan.opacity(0.85))
    }
}

/// Monday → Sunday, lit on the days you trained, today outlined.
struct DaysStrip: View {
    let days: [Bool]
    let compact: Bool
    private let letters = ["L", "M", "M", "J", "V", "S", "D"]

    var body: some View {
        let today = (Calendar(identifier: .iso8601).component(.weekday, from: .now) + 5) % 7
        HStack(spacing: compact ? 3 : 5) {
            ForEach(0..<7, id: \.self) { i in
                let on = days.indices.contains(i) && days[i]
                ZStack {
                    Circle().fill(on ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.12))
                    Circle().stroke(i == today ? Color.white : .clear, lineWidth: 1.2)
                    if !compact {
                        Text(letters[i]).font(.system(size: 9, weight: .bold)).foregroundStyle(on ? JarvisPalette.ink : .secondary)
                    }
                }
                .frame(width: compact ? 9 : 18, height: compact ? 9 : 18)
            }
        }
    }
}

/// Small arc reactor: one glowing segment per session.
struct WeekRing: View {
    let done: Int
    let target: Int

    var body: some View {
        let n = max(1, target)
        ZStack {
            ForEach(0..<n, id: \.self) { i in
                Circle()
                    .trim(from: Double(i) / Double(n) + 0.02, to: Double(i + 1) / Double(n) - 0.02)
                    .stroke(i < done ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.15), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: i < done ? JarvisPalette.cyan.opacity(0.8) : .clear, radius: 5)
            }
            Circle().fill(RadialGradient(colors: [JarvisPalette.cyan.opacity(0.35), .clear], center: .center, startRadius: 1, endRadius: 40)).padding(14)
            VStack(spacing: 0) {
                Text("\(done)/\(target)").font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                Text(done >= target ? "objectif ✓" : "semaine").font(.system(size: 8, weight: .semibold)).foregroundStyle(done >= target ? JarvisPalette.green : JarvisPalette.cyan)
            }
        }
        .padding(4)
    }
}
