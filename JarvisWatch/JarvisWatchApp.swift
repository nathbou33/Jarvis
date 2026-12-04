import SwiftUI
import WatchKit
import HealthKit

@main
struct JarvisWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(WatchModel.shared)
                .tint(JarvisPalette.cyan)
        }
    }
}

/// Receives the workout the iPhone starts with `startWatchApp` when a session begins.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchModel.shared.activate()
    }

    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        WatchModel.shared.workout.start(configuration: workoutConfiguration)
    }
}
