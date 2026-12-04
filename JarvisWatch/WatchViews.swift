import SwiftUI
import WatchKit

struct WatchRootView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        Group {
            if model.state.active {
                TabView {
                    WatchSetView()
                    WatchMetricsView()
                }
                .tabViewStyle(.verticalPage)
            } else {
                WatchIdleView()
            }
        }
        .onAppear {
            model.activate()
            model.workout.requestAuthorization()
        }
    }
}

/// Waiting for a workout started on the iPhone.
struct WatchIdleView: View {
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
            .frame(width: 70, height: 70)
            Text("JARVIS").font(.system(size: 18, weight: .heavy)).fontWidth(.expanded)
            Text(model.reachable ? "Lance une séance sur ton iPhone" : "Ouvre Jarvis sur ton iPhone")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .onAppear { pulse = true }
    }
}

/// Current set: what to lift, a big "done" button and the rest timer.
struct WatchSetView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let s = model.state
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = s.restEnd.map { $0.timeIntervalSince(ctx.date) } ?? 0
            if left > 0 {
                restView(left: left, state: s)
            } else {
                setView(s)
            }
        }
    }

    private func setView(_ s: WatchWorkoutState) -> some View {
        VStack(spacing: 6) {
            Text(s.exerciseName).font(.headline).lineLimit(2).multilineTextAlignment(.center)
            Text("Série \(s.setNumber)/\(s.totalSets)").font(.caption2).foregroundStyle(JarvisPalette.cyan)
            Text("\(Fmt.kg(s.weight)) × \(s.reps)")
                .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.6).lineLimit(1)
            Button {
                model.send(.completeSet)
            } label: {
                Label("Série faite", systemImage: "checkmark").font(.headline)
            }
            .tint(JarvisPalette.green)
            .disabled(s.doneSets >= s.allSets)
            ProgressView(value: Double(s.doneSets), total: Double(max(1, s.allSets))).tint(JarvisPalette.green)
        }
    }

    private func restView(left: TimeInterval, state s: WatchWorkoutState) -> some View {
        VStack(spacing: 6) {
            Text("REPOS").font(.system(size: 11, weight: .bold)).fontWidth(.expanded).foregroundStyle(JarvisPalette.red)
            Text(Fmt.clock(left)).font(.system(size: 44, weight: .heavy, design: .rounded)).monospacedDigit()
            Text("Ensuite : \(s.exerciseName) · \(Fmt.kg(s.weight)) × \(s.reps)").font(.caption2).foregroundStyle(.secondary)
                .lineLimit(2).multilineTextAlignment(.center)
            HStack {
                Button("+30 s") { model.send(.addRest) }
                Button("Passer") { model.send(.skipRest) }.tint(JarvisPalette.cyan)
            }
            .font(.footnote.weight(.semibold))
        }
    }
}

/// Heart rate, calories and duration recorded by the Watch.
struct WatchMetricsView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let w = model.workout
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(alignment: .leading, spacing: 6) {
                Text(model.state.workoutName).font(.caption).foregroundStyle(JarvisPalette.cyan)
                Text(Fmt.clock(w.startDate.map { ctx.date.timeIntervalSince($0) } ?? 0))
                    .font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(JarvisPalette.gold)
                Label(w.heartRate > 0 ? "\(Int(w.heartRate)) bpm" : "— bpm", systemImage: "heart.fill")
                    .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundStyle(JarvisPalette.red)
                Label("\(Int(w.calories)) kcal", systemImage: "flame.fill")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                Text("\(model.state.doneSets)/\(model.state.allSets) séries").font(.footnote).foregroundStyle(.secondary)
                if !w.running {
                    Button("Suivre le cardio") { w.start() }.tint(JarvisPalette.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
