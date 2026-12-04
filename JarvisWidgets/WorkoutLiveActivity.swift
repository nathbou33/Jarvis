import ActivityKit
import WidgetKit
import SwiftUI

/// Lock screen + Dynamic Island during a workout: rest countdown and next set.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(JarvisPalette.ink.opacity(0.85))
                .activitySystemActionForegroundColor(JarvisPalette.cyan)
        } dynamicIsland: { context in
            let st = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(st.isResting ? "REPOS" : "SÉRIE")
                            .font(.system(size: 10, weight: .bold)).fontWidth(.expanded)
                            .foregroundStyle(st.isResting ? JarvisPalette.red : JarvisPalette.cyan)
                        Text(st.setLabel).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if st.isResting, let end = st.restEnd {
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
                        if st.isResting, let start = st.restStart, let end = st.restEnd {
                            ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                                .tint(JarvisPalette.red)
                        } else {
                            ProgressView(value: Double(st.doneSets), total: Double(max(1, st.allSets))).tint(JarvisPalette.green)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: st.isResting ? "timer" : "dumbbell.fill")
                    .foregroundStyle(st.isResting ? JarvisPalette.red : JarvisPalette.cyan)
            } compactTrailing: {
                if st.isResting, let end = st.restEnd {
                    Text(timerInterval: min(Date(), end)...end, countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(JarvisPalette.red)
                        .frame(maxWidth: 46)
                } else {
                    Text("\(st.doneSets)/\(st.allSets)").monospacedDigit().foregroundStyle(JarvisPalette.cyan)
                }
            } minimal: {
                if st.isResting, let end = st.restEnd {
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
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        let st = context.state
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("JARVIS · \(context.attributes.workoutName.uppercased())")
                    .font(.system(size: 11, weight: .bold)).fontWidth(.expanded).foregroundStyle(JarvisPalette.cyan)
                Spacer()
                Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 70)
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(st.isResting ? "Repos · ensuite" : st.setLabel).font(.caption).foregroundStyle(.secondary)
                    Text(st.exercise).font(.headline).foregroundStyle(.white).lineLimit(1)
                    Text(st.target).font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(JarvisPalette.cyan)
                }
                Spacer()
                if st.isResting, let end = st.restEnd {
                    Text(timerInterval: min(Date(), end)...end, countsDown: true)
                        .font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(JarvisPalette.red)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 130)
                } else {
                    Text("\(st.doneSets)/\(st.allSets)")
                        .font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(JarvisPalette.green)
                }
            }
            if st.isResting, let start = st.restStart, let end = st.restEnd {
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(JarvisPalette.red)
            } else {
                ProgressView(value: Double(st.doneSets), total: Double(max(1, st.allSets))).tint(JarvisPalette.green)
            }
        }
        .padding(16)
    }
}
