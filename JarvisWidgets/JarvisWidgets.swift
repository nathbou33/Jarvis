import WidgetKit
import SwiftUI

@main
struct JarvisWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        WorkoutLiveActivity()
    }
}

// MARK: - Week widget (home screen + lock screen)

struct WeekEntry: TimelineEntry {
    let date: Date
    let summary: WeekSummary
}

struct WeekProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekEntry { WeekEntry(date: .now, summary: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        completion(WeekEntry(date: .now, summary: WeekSummary.load() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let entry = WeekEntry(date: .now, summary: WeekSummary.load() ?? .placeholder)
        // The app reloads the widget after each workout; refresh anyway every few hours (new week, etc.).
        completion(Timeline(entries: [entry], policy: .after(Calendar.current.date(byAdding: .hour, value: 3, to: .now) ?? .now)))
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JarvisWeek", provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ZStack {
                        JarvisPalette.ink
                        RadialGradient(colors: [JarvisPalette.blue.opacity(0.45), .clear], center: .topLeading, startRadius: 0, endRadius: 220)
                    }
                }
        }
        .configurationDisplayName("Semaine Jarvis")
        .description("Séances de la semaine, série en cours et prochaine séance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WeekWidgetView: View {
    let entry: WeekEntry
    @Environment(\.widgetFamily) private var family

    private var s: WeekSummary { entry.summary }

    var body: some View {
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
                Text("JARVIS · \(s.done)/\(s.target)").font(.headline).widgetAccentable()
                Text(s.nextWorkout).font(.caption).lineLimit(1)
                Text(s.streakWeeks > 0 ? "\(s.streakWeeks) sem. d'affilée" : "Cette semaine").font(.caption2)
            }
        case .accessoryInline:
            Text("\(s.done)/\(s.target) séances · \(s.nextWorkout)")
        case .systemMedium:
            HStack(spacing: 16) {
                ring.frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    label("PROCHAINE")
                    Text(s.nextWorkout).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                    label("DERNIER RECORD").padding(.top, 2)
                    Text(s.lastPR).font(.caption.weight(.semibold)).foregroundStyle(JarvisPalette.gold).lineLimit(2)
                    if s.streakWeeks > 0 {
                        Text("\(s.streakWeeks) semaine\(s.streakWeeks > 1 ? "s" : "") complète\(s.streakWeeks > 1 ? "s" : "") d'affilée")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(spacing: 6) {
                ring.frame(width: 96, height: 96)
                Text(s.nextWorkout).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
            }
        }
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.system(size: 9, weight: .bold)).fontWidth(.expanded).kerning(1).foregroundStyle(JarvisPalette.cyan.opacity(0.85))
    }

    /// Small arc reactor: one glowing segment per session.
    private var ring: some View {
        let n = max(1, s.target)
        return ZStack {
            ForEach(0..<n, id: \.self) { i in
                Circle()
                    .trim(from: Double(i) / Double(n) + 0.02, to: Double(i + 1) / Double(n) - 0.02)
                    .stroke(i < s.done ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.15), style: StrokeStyle(lineWidth: 10))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: i < s.done ? JarvisPalette.cyan.opacity(0.8) : .clear, radius: 6)
            }
            Circle().fill(RadialGradient(colors: [JarvisPalette.cyan.opacity(0.35), .clear], center: .center, startRadius: 1, endRadius: 40)).padding(14)
            VStack(spacing: 0) {
                Text("\(s.done)/\(s.target)").font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                Text("semaine").font(.system(size: 9)).foregroundStyle(JarvisPalette.cyan)
            }
        }
        .padding(5)
    }
}
