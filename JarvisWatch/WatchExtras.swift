import SwiftUI
import WatchKit
import UserNotifications
import Observation

// MARK: - Demo of the current exercise

/// The animated stick figure of the exercise being done, right on the wrist.
struct WatchDemoPage: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let s = model.state
        VStack(spacing: 4) {
            if let p = ExerciseDemos.pattern(id: s.exerciseID, muscle: s.muscle.isEmpty ? nil : s.muscle) {
                Text(s.exerciseName).font(.caption.weight(.semibold)).lineLimit(1)
                ExerciseDemoView(pattern: p, muscle: s.muscle.isEmpty ? nil : s.muscle)
                    .background(JarvisPalette.ink, in: RoundedRectangle(cornerRadius: 10))
                TimelineView(.animation(minimumInterval: 0.25)) { tl in
                    let st = ExerciseDemoView(pattern: p).stage(tl.date)
                    Text(st.label)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(st.isEffort ? Color.orange : JarvisPalette.cyan)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                if !s.cue.isEmpty {
                    Text(s.cue).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center)
                }
            } else {
                Image(systemName: "figure.strengthtraining.traditional").font(.largeTitle).foregroundStyle(JarvisPalette.cyan)
                Text("Pas de démo pour cet exercice").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Yanga

/// The Yanga timer on the wrist: tap when you take one, the watch taps you 20 min later.
@Observable
final class WatchYanga {
    static let shared = WatchYanga()
    private static let key = "titan.watch.yangaAt"
    private static let id = "titan.watch.yanga"

    private(set) var availableAt: Date? = UserDefaults.standard.object(forKey: WatchYanga.key) as? Date

    /// Minutes between two drinks (synced from the iPhone's setting when it sends one, else 20).
    var minutes: Int { max(5, UserDefaults.standard.object(forKey: "titan.watch.yangaMinutes") as? Int ?? 20) }

    func took() {
        let at = Date().addingTimeInterval(Double(minutes) * 60)
        availableAt = at
        UserDefaults.standard.set(at, forKey: Self.key)
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let c = UNMutableNotificationContent()
            c.title = "Yanga 💧"
            c.body = "Vous pouvez aller en rechercher !"
            c.sound = .default
            center.removePendingNotificationRequests(withIdentifiers: [Self.id])
            center.add(UNNotificationRequest(identifier: Self.id, content: c,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, at.timeIntervalSinceNow), repeats: false)))
        }
        WKInterfaceDevice.current().play(.start)
    }

    func cancel() {
        availableAt = nil
        UserDefaults.standard.removeObject(forKey: Self.key)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.id])
    }
}

struct WatchYangaPage: View {
    private let yanga = WatchYanga.shared
    @State private var buzzed = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = (yanga.availableAt ?? ctx.date).timeIntervalSince(ctx.date)
            VStack(spacing: 8) {
                Label("YANGA", systemImage: "drop.fill").font(.system(size: 12, weight: .heavy)).fontWidth(.expanded)
                    .foregroundStyle(JarvisPalette.cyan)
                ZStack {
                    Circle().stroke(JarvisPalette.cyan.opacity(0.2), lineWidth: 7)
                    Circle().trim(from: 0, to: left > 0 ? left / (Double(yanga.minutes) * 60) : 1)
                        .stroke(left > 0 ? JarvisPalette.cyan : JarvisPalette.green, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if left > 0 {
                        Text(Fmt.clock(left)).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    } else {
                        Text("Dispo !").font(.headline).foregroundStyle(JarvisPalette.green)
                    }
                }
                .frame(width: 96, height: 96)
                if left > 0 {
                    Button("Arrêter", role: .destructive) { yanga.cancel() }.font(.caption2)
                } else {
                    Button { yanga.took() } label: { Label("Je me sers", systemImage: "drop") }
                        .tint(JarvisPalette.cyan)
                }
            }
            .onChange(of: left <= 0) { _, ended in
                // Watch already open when the time is up: tap the wrist.
                if ended && yanga.availableAt != nil && !buzzed {
                    buzzed = true
                    WKInterfaceDevice.current().play(.notification)
                } else if !ended {
                    buzzed = false
                }
            }
        }
    }
}

// MARK: - Music

/// Controls whatever plays on the iPhone (Deezer, Spotify, Apple Music…): play, pause, skip, volume with the crown.
struct WatchMusicPage: View {
    var body: some View {
        NowPlayingView()
    }
}
