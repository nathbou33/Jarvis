import SwiftUI

/// Hauteurs du panneau du bas, comme dans Plans.
enum PanelDetent {
    static let peek = PresentationDetent.height(120)
    static let half = PresentationDetent.fraction(0.5)
    static let tall = PresentationDetent.fraction(0.66)
    static let all: Set<PresentationDetent> = [peek, half, tall, .large]

    static func preferred(for phase: Phase) -> PresentationDetent {
        switch phase {
        case .plan: tall
        case .results: half
        case .live: half
        case .summary: half
        }
    }

    static func fraction(_ d: PresentationDetent) -> Double {
        switch d {
        case peek: 0.15
        case half: 0.5
        case tall: 0.66
        default: 0.9
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var detent = PanelDetent.tall

    var body: some View {
        ZStack(alignment: .top) {
            MapScreen()
                .ignoresSafeArea()
            TopBar()
        }
        .sheet(isPresented: .constant(true)) {
            PanelView()
                .presentationDetents(PanelDetent.all, selection: $detent)
                .presentationBackgroundInteraction(.enabled)
                .presentationContentInteraction(.scrolls)
                .presentationCornerRadius(28)
                .interactiveDismissDisabled()
        }
        .onAppear {
            model.sheetFraction = PanelDetent.fraction(detent)
            model.onLaunch()
        }
        .onChange(of: model.phase) { _, phase in detent = PanelDetent.preferred(for: phase) }
        .onChange(of: model.pickingOnMap) { _, picking in
            detent = picking ? PanelDetent.peek : PanelDetent.preferred(for: model.phase)
        }
        .onChange(of: detent) { _, d in model.sheetFraction = PanelDetent.fraction(d) }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.persistLive(force: true) }
        }
    }
}

/// Logo, boutons de carte, bandeau « touche la carte » et messages.
struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                HStack(spacing: 8) {
                    BrandMark()
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                        .overlay(alignment: .topLeading) {
                            Circle().fill(Color.accentColor).frame(width: 7, height: 7).offset(x: 3.8, y: 15.2)
                        }
                        .frame(width: 26, height: 26)
                    Text("Boucle").font(.headline.weight(.heavy))
                }
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .frame(height: 44)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)

                Spacer()

                VStack(spacing: 10) {
                    if model.phase != .live {
                        MapButton(symbol: "list.bullet", label: "Mes parcours et activités") { model.showLibrary = true }
                    }
                    MapButton(symbol: model.phase == .live ? "location.fill" : "location", label: "Me localiser") { model.locateMe() }
                }
            }

            if model.pickingOnMap {
                HStack(spacing: 12) {
                    Text("Touche la carte pour placer le départ").font(.subheadline.weight(.semibold))
                    Button("Annuler") { model.cancelPicking() }.font(.subheadline.weight(.bold))
                }
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let banner = model.banner {
                BannerView(banner: banner)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: banner.id) {
                        try? await Task.sleep(nanoseconds: banner.isError ? 6_000_000_000 : 3_500_000_000)
                        if model.banner?.id == banner.id { model.banner = nil }
                    }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .animation(.spring(duration: 0.35), value: model.banner)
        .animation(.spring(duration: 0.35), value: model.pickingOnMap)
    }
}

struct MapButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct BannerView: View {
    let banner: Banner

    var body: some View {
        Label(banner.text, systemImage: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(banner.isError ? .white : .primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                if banner.isError {
                    Capsule().fill(Color.red.gradient)
                } else {
                    Capsule().fill(.regularMaterial)
                }
            }
            .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// Le logo : une boucle qui revient à son point de départ.
struct BrandMark: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 32
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        path.move(to: p(9, 23))
        path.addCurve(to: p(12, 9), control1: p(5, 19), control2: p(6, 11))
        path.addCurve(to: p(25, 16), control1: p(18, 7), control2: p(25, 9))
        path.addCurve(to: p(15, 24), control1: p(25, 23), control2: p(19, 25))
        path.addCurve(to: p(12, 18), control1: p(11, 23), control2: p(10, 20))
        return path
    }
}
