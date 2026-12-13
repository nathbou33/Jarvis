import SwiftUI
import SwiftData

@main
struct JarvisApp: App {
    @State private var engine: WorkoutEngine
    private let container: ModelContainer

    init() {
        let c: ModelContainer
        do {
            c = try ModelContainer(for: Schema(JarvisSchema.models))
        } catch {
            fatalError("Base de données impossible à ouvrir : \(error)")
        }
        container = c
        let e = WorkoutEngine()
        // The Watch can start and finish workouts on its own: the engine needs the database.
        e.container = c
        _engine = State(initialValue: e)
        // Ready before iOS delivers a gym arrival (Titan can be woken in the background for it).
        GymArrival.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(engine)
                .onOpenURL { url in
                    MusicService.shared.handle(url)
                    AppRouter.shared.handle(url)
                }
                .preferredColorScheme(.dark)
                .tint(JarvisPalette.cyan)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @Query private var profiles: [Profile]

    var body: some View {
        ZStack {
            JarvisBackground()
            if let p = profiles.first, p.onboarded {
                MainTabs()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: profiles.first?.onboarded)
    }
}

enum AppTab: Hashable { case home, workout, records, stats, coach }

/// Links from the widgets: titan://workout opens the Séance tab.
@Observable
final class AppRouter {
    static let shared = AppRouter()
    var requested: AppTab?

    func handle(_ url: URL) {
        guard url.scheme == "titan" else { return }
        switch url.host {
        case "workout": requested = .workout
        case "home": requested = .home
        default: break
        }
    }
}

struct MainTabs: View {
    @Environment(WorkoutEngine.self) private var engine
    @Environment(\.scenePhase) private var phase
    @Query private var profiles: [Profile]
    @Query private var sessions: [WorkoutSession]
    @Query private var templates: [WorkoutTemplate]
    @Query private var records: [PersonalRecord]
    @Query private var gyms: [Gym]
    @Environment(\.modelContext) private var context
    @State private var tab: AppTab = .home
    @State private var offerNewProgram = false

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .tabItem { Label("Accueil", systemImage: "circle.hexagongrid.fill") }
                .tag(AppTab.home)
            WorkoutTab()
                .tabItem { Label("Séance", systemImage: engine.active == nil ? "dumbbell.fill" : "bolt.heart.fill") }
                .tag(AppTab.workout)
            RecordsView()
                .tabItem { Label("Records", systemImage: "trophy.fill") }
                .tag(AppTab.records)
            StatsView()
                .tabItem { Label("Progrès", systemImage: "chart.xyaxis.line") }
                .tag(AppTab.stats)
            CoachView()
                .tabItem { Label("Titan", systemImage: "waveform.circle.fill") }
                .tag(AppTab.coach)
        }
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(JarvisPalette.ink.opacity(0.92), for: .tabBar)
        .onAppear {
            GymMigration.run(gyms)
            offerNewProgram = ProgramMigration.shouldOffer(templates: templates)
            refreshWidget()
        }
        .alert("Nouveau programme plus équilibré", isPresented: $offerNewProgram) {
            Button("Installer le nouveau programme") {
                if let p = profiles.first {
                    ProgramFactory.install(context: context, profile: p, gym: gyms.first { $0.id == p.activeGymID } ?? gyms.first)
                }
                ProgramMigration.done()
                refreshWidget()
            }
            Button("Garder le mien", role: .cancel) {
                ProgramMigration.replaceWeightedDips(templates: templates, gym: gyms.first { $0.id == profiles.first?.activeGymID } ?? gyms.first)
                try? context.save()
                ProgramMigration.done()
                refreshWidget()
            }
        } message: {
            Text("Autant de travail pour les bras que pour les gros muscles (12 séries de biceps et 12 de triceps par semaine), un peu moins de dos, et la machine Seated Dip (tu pousses les poignées vers le bas) à la place des dips aux barres. Tes séances passées et tes records sont gardés.")
        }
        .onChange(of: sessions.count) { refreshWidget() }
        .onChange(of: records.count) { refreshWidget() }
        .onChange(of: phase) { if phase == .active { refreshWidget() } }
        .onChange(of: engine.active == nil) { if engine.active != nil { tab = .workout } }
        .onChange(of: AppRouter.shared.requested) {
            if let t = AppRouter.shared.requested {
                tab = t
                AppRouter.shared.requested = nil
            }
        }
    }

    private func refreshWidget() {
        WorkoutEngine.refreshWidget(sessions: sessions, templates: templates, records: records, target: profiles.first?.weeklyTarget ?? 3)
        RemindersSection.reschedule(sessions: sessions, templates: templates)
    }
}
