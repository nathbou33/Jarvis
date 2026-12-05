import SwiftUI

/// Les trois onglets : Carte, Activités, Progrès.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            MapTab()
                .tabItem { Label("Carte", systemImage: "map.fill") }
                .tag(AppTab.map)
            CoachTab()
                .tabItem { Label("Coach", systemImage: "figure.run.circle.fill") }
                .tag(AppTab.coach)
            ActivitiesTab()
                .tabItem { Label("Activités", systemImage: "list.bullet.rectangle.portrait.fill") }
                .tag(AppTab.activities)
            StatsTab()
                .tabItem { Label("Progrès", systemImage: "chart.bar.xaxis") }
                .tag(AppTab.progress)
        }
        .overlay(alignment: .top) {
            if let banner = model.banner {
                BannerView(banner: banner)
                    .padding(.horizontal, 16)
                    .padding(.top, 58)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: banner.id) {
                        try? await Task.sleep(nanoseconds: banner.isError ? 6_000_000_000 : 3_500_000_000)
                        if model.banner?.id == banner.id { model.banner = nil }
                    }
                    .onTapGesture { model.banner = nil }
            }
        }
        .animation(.spring(duration: 0.35), value: model.banner)
        .onAppear { model.onLaunch() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.persistLive(force: true) }
        }
        .alert("Activité en cours", isPresented: Binding(
            get: { model.pendingResume != nil && model.phase == .plan },
            set: { if !$0 && model.pendingResume != nil { model.discardPending() } }
        )) {
            Button("Reprendre") { model.resumePending() }
            Button("Abandonner", role: .destructive) { model.discardPending() }
        } message: {
            Text("Une activité n’a pas été terminée. Veux-tu la reprendre ?")
        }
    }
}

/// Onglet Carte : la carte plein écran et le panneau du bas, comme dans Plans.
struct MapTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.phase == .live {
                // pendant la sortie : l'écran GPS plein écran
                NavigationScreen()
            } else {
                ZStack(alignment: .top) {
                    MapScreen()
                        .ignoresSafeArea(edges: .top)

                    BottomPanel(height: $model.panelHeight, onFractionChange: { model.sheetFraction = $0 }) {
                        switch model.phase {
                        case .plan: PlannerView()
                        case .results: ResultsView()
                        case .live: EmptyView()
                        case .summary: SummaryView()
                        }
                    }

                    TopBar()
                }
            }
        }
        .toolbar(model.phase == .live ? .hidden : .visible, for: .tabBar)
        .onChange(of: model.phase) { _, phase in model.panelHeight = PanelHeight.preferred(for: phase) }
        .onChange(of: model.pickingOnMap) { _, picking in
            model.panelHeight = picking ? .peek : PanelHeight.preferred(for: model.phase)
        }
    }
}

/// Logo, bouton de localisation et bandeau « touche la carte ».
struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                BrandPill()
                Spacer()
                MapButton(symbol: "location", label: "Me localiser") { model.locateMe() }
            }
            if model.pickingOnMap {
                HStack(spacing: 12) {
                    Text(model.pickTarget == .via ? "Touche la carte pour ajouter un point de passage" : "Touche la carte pour placer le départ")
                        .font(.subheadline.weight(.semibold))
                    Button("Annuler") { model.cancelPicking() }.font(.subheadline.weight(.bold))
                }
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .animation(.spring(duration: 0.35), value: model.pickingOnMap)
    }
}
