import SwiftUI

/// Hauteurs du panneau du bas.
enum PanelHeight: Equatable {
    case peek, half, tall

    func points(in total: CGFloat) -> CGFloat {
        switch self {
        case .peek: 120
        case .half: total * 0.5
        case .tall: total * 0.76
        }
    }

    static func preferred(for phase: Phase) -> PanelHeight {
        phase == .plan ? .tall : .half
    }
}

/// Panneau posé sur la carte, qu'on tire par sa poignée pour l'agrandir ou le réduire.
struct BottomPanel<Content: View>: View {
    @Binding var height: PanelHeight
    var onFractionChange: (Double) -> Void
    @ViewBuilder var content: Content
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let total = geo.size.height
            let base = height.points(in: total)
            let current = min(total, max(90, base - drag))
            VStack(spacing: 0) {
                handle
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .updating($drag) { value, state, _ in state = value.translation.height }
                            .onEnded { value in
                                let projected = base - value.predictedEndTranslation.height
                                let options: [PanelHeight] = [.peek, .half, .tall]
                                height = options.min { abs($0.points(in: total) - projected) < abs($1.points(in: total) - projected) } ?? height
                            }
                    )
                ScrollView {
                    content
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .frame(height: current, alignment: .top)
            .frame(maxWidth: .infinity)
            .background {
                // le fond descend jusqu'en bas de l'écran (sous la barre d'accueil quand les onglets sont masqués)
                UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                    .fill(Color(uiColor: .systemBackground))
                    .shadow(color: .black.opacity(0.15), radius: 16, y: -2)
                    .ignoresSafeArea(edges: .bottom)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(.spring(duration: 0.35, bounce: 0.12), value: height)
            .onAppear { onFractionChange(Double(base / max(total, 1))) }
            .onChange(of: height) { _, h in onFractionChange(Double(h.points(in: total) / max(total, 1))) }
        }
    }

    private var handle: some View {
        Capsule()
            .fill(Color(uiColor: .tertiaryLabel))
            .frame(width: 40, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .contentShape(Rectangle())
            .onTapGesture {
                height = height == .tall ? .half : (height == .half ? .tall : .half)
            }
            .accessibilityLabel("Agrandir ou réduire le panneau")
            .accessibilityAddTraits(.isButton)
    }
}
