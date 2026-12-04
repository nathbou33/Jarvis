import SwiftUI
import WidgetKit
import ActivityKit

@main
struct LoopWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NavLiveActivity()
    }
}

/// Guidage sur l'écran verrouillé et dans la Dynamic Island.
struct NavLiveActivity: Widget {
    private static let accent = Color(red: 0.52, green: 0.47, blue: 1)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LoopNavAttributes.self) { context in
            LockScreenNav(state: context.state, title: context.attributes.title)
                .activityBackgroundTint(Color(red: 0.09, green: 0.07, blue: 0.22))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Image(systemName: context.state.symbol)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(Self.accent)
                        Text(context.state.turnDistance)
                            .font(.headline.monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.remaining).font(.headline.monospacedDigit())
                        Text("arrivée \(context.state.arrival)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.instruction)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        ProgressView(value: context.state.progress).tint(Self.accent)
                        TimerText(state: context.state).font(.caption.monospacedDigit())
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.symbol)
                    .foregroundStyle(Self.accent)
            } compactTrailing: {
                Text(context.state.turnDistance)
                    .font(.caption2.monospacedDigit())
            } minimal: {
                Image(systemName: context.state.symbol)
                    .foregroundStyle(Self.accent)
            }
        }
    }
}

struct LockScreenNav: View {
    let state: LoopNavAttributes.ContentState
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: state.symbol)
                    .font(.system(size: 30, weight: .bold))
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.turnDistance)
                        .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    Text(state.instruction)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(state.remaining).font(.headline.monospacedDigit())
                    Text("arrivée \(state.arrival)").font(.caption).opacity(0.7)
                }
            }
            HStack(spacing: 10) {
                ProgressView(value: state.progress)
                    .tint(Color(red: 0.52, green: 0.47, blue: 1))
                TimerText(state: state)
                    .font(.caption.weight(.semibold).monospacedDigit())
                Text(title).font(.caption).opacity(0.7).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

/// Chrono qui défile tout seul (ou figé pendant une pause).
struct TimerText: View {
    let state: LoopNavAttributes.ContentState

    var body: some View {
        if state.paused {
            Text("⏸ \(state.elapsed)")
        } else {
            Text(state.timerStart, style: .timer)
        }
    }
}
