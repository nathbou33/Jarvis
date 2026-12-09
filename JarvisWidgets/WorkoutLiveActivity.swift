import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

/// Lock screen + Dynamic Island during a workout. After a set: the rest countdown, with the next set already shown;
/// at the end of the rest it switches to "À toi" and the "Valider la série" button validates it without unlocking,
/// which starts the next rest, and so on.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(JarvisPalette.ink.opacity(0.88))
                .activitySystemActionForegroundColor(JarvisPalette.cyan)
        } dynamicIsland: { context in
            let st = context.state
            let resting = Self.resting(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.badge(context))
                            .font(.system(size: 10, weight: .bold)).fontWidth(.expanded)
                            .foregroundStyle(resting ? JarvisPalette.red : JarvisPalette.green)
                        Text(st.setLabel).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if resting, let end = st.restEnd {
                        Text(timerInterval: min(Date(), end)...end, countsDown: true)
                            .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(JarvisPalette.red)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 90)
                    } else {
                        Text("\(st.doneSets)/\(st.allSets)").font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(JarvisPalette.green)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(st.exercise).font(.headline).lineLimit(1)
                            Spacer()
                            Text(st.target).font(.headline.monospacedDigit()).foregroundStyle(JarvisPalette.cyan)
                        }
                        if st.isCardio != true {
                            ActivityButtons(canComplete: st.canComplete ?? false, resting: resting, canSwitch: st.canSwitch ?? false)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: resting ? "timer" : "dumbbell.fill")
                    .foregroundStyle(resting ? JarvisPalette.red : JarvisPalette.green)
            } compactTrailing: {
                if resting, let end = st.restEnd {
                    Text(timerInterval: min(Date(), end)...end, countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(JarvisPalette.red)
                        .frame(maxWidth: 46)
                } else {
                    Text("\(st.doneSets)/\(st.allSets)").monospacedDigit().foregroundStyle(JarvisPalette.cyan)
                }
            } minimal: {
                if resting, let end = st.restEnd {
                    Text(timerInterval: min(Date(), end)...end, countsDown: true)
                        .monospacedDigit().font(.caption2)
                        .foregroundStyle(JarvisPalette.red)
                } else {
                    Image(systemName: "dumbbell.fill").foregroundStyle(JarvisPalette.cyan)
                }
            }
            .keylineTint(JarvisPalette.cyan)
        }
    }

    /// Resting, unless the rest is over (the system redraws the activity at its stale date = end of the rest).
    static func resting(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> Bool {
        context.state.isResting && !context.isStale
    }

    static func badge(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> String {
        let st = context.state
        if st.isCardio == true { return "CARDIO" }
        if resting(context) { return "REPOS" }
        if st.canComplete == false { return "BRAVO" }
        return st.restEnd != nil ? "C'EST PARTI" : "À TOI"
    }
}

/// "+30 s" and "Passer" during the rest; "Valider la série" always (also to skip the end of the rest).
private struct ActivityButtons: View {
    let canComplete: Bool
    let resting: Bool
    var canSwitch = false

    var body: some View {
        HStack(spacing: 8) {
            if canSwitch {
                // Machine taken: next unfinished exercise, without unlocking.
                Button(intent: SwitchExerciseIntent()) {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 13, weight: .bold))
                }
                .buttonStyle(.bordered).tint(JarvisPalette.cyan)
            }
            if resting {
                Button(intent: AddRestIntent()) {
                    Text("+30 s").font(.system(size: 13, weight: .bold)).frame(minWidth: 44)
                }
                .buttonStyle(.bordered).tint(JarvisPalette.red)
                Button(intent: SkipRestIntent()) {
                    Text("Passer").font(.system(size: 13, weight: .bold))
                }
                .buttonStyle(.bordered).tint(.white)
            }
            if canComplete {
                Button(intent: CompleteSetIntent()) {
                    Label(resting ? "Valider" : "Valider la série", systemImage: "checkmark")
                        .font(.system(size: 14, weight: .heavy))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(JarvisPalette.green).foregroundStyle(JarvisPalette.ink)
            } else {
                Text("Séance finie : ouvre Titan pour l'enregistrer").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        let st = context.state
        let resting = WorkoutLiveActivity.resting(context)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TITAN · \(context.attributes.workoutName.uppercased())")
                    .font(.system(size: 10, weight: .bold)).fontWidth(.expanded).foregroundStyle(JarvisPalette.cyan).lineLimit(1)
                Spacer()
                Text("\(st.doneSets)/\(st.allSets)").font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(JarvisPalette.green)
                Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 52)
            }
            HStack(alignment: .center, spacing: 12) {
                if resting, let end = st.restEnd {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(st.isCardio == true ? st.setLabel.uppercased() : "REPOS")
                            .font(.system(size: 10, weight: .heavy)).fontWidth(.expanded).foregroundStyle(JarvisPalette.red)
                        Text(timerInterval: min(Date(), end)...end, countsDown: true)
                            .font(.system(size: 36, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(JarvisPalette.red)
                            .frame(maxWidth: 112, alignment: .leading)
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(label(resting: resting))
                        .font(.system(size: 10, weight: .heavy)).fontWidth(.expanded)
                        .foregroundStyle(resting ? Color.secondary : JarvisPalette.green)
                        .lineLimit(1)
                    Text(st.exercise).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                    Text(st.target).font(.system(size: resting ? 17 : 22, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(JarvisPalette.cyan).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            if resting, let start = st.restStart, let end = st.restEnd {
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(JarvisPalette.red)
            } else if let last = st.lastSet, st.isCardio != true {
                Text(last).font(.caption2).foregroundStyle(.secondary)
            }
            if st.isCardio != true {
                ActivityButtons(canComplete: st.canComplete ?? false, resting: resting, canSwitch: st.canSwitch ?? false)
            }
        }
        .padding(14)
    }

    private func label(resting: Bool) -> String {
        let st = context.state
        if st.isCardio == true { return "CARDIO" }
        if resting { return "ENSUITE · \(st.setLabel.uppercased())" }
        return "\(WorkoutLiveActivity.badge(context)) · \(st.setLabel.uppercased())"
    }
}
