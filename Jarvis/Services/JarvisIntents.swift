import AppIntents

/// "Dis Siri, lance ma séance Jarvis": starts the next workout of the programme with the usual duration.
struct StartWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Lancer ma séance"
    static var description = IntentDescription("Lance la prochaine séance de ton programme, avec ta durée et tes réglages habituels.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let engine = WorkoutEngine.current else { return .result(dialog: "Ouvre Jarvis une première fois.") }
        if engine.active != nil { return .result(dialog: "Une séance est déjà en cours.") }
        if let name = engine.quickStart(templateID: nil, minutes: nil) {
            return .result(dialog: "C'est parti : \(name).")
        }
        return .result(dialog: "Crée d'abord ton programme dans Jarvis.")
    }
}

struct JarvisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartWorkoutIntent(),
                    phrases: ["Lance ma séance \(.applicationName)", "Démarre ma séance \(.applicationName)", "\(.applicationName) séance"],
                    shortTitle: "Lancer ma séance",
                    systemImageName: "dumbbell.fill")
    }
}
