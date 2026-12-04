import SwiftUI
import Charts

/// Étape 2 : les parcours proposés, leur profil et les actions.
struct ResultsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HeaderBar(title: model.resultsTitle, subtitle: model.resultsSubtitle, backSymbol: "chevron.left", back: { model.backToPlan() }) {
                if !model.viewingSaved {
                    Button { model.regenerate() } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Proposer d’autres parcours")
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.routes) { route in
                        RouteCard(route: route, isSelected: route.id == model.selectedRoute?.id)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
            .padding(.horizontal, -20)

            if let route = model.selectedRoute {
                ElevationSection(route: route)

                HStack(spacing: 8) {
                    Button { model.startLive() } label: {
                        Label("Démarrer", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)

                    Button { model.saveSelected() } label: {
                        Image(systemName: model.isSaved(route) ? "bookmark.fill" : "bookmark")
                            .font(.headline)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Enregistrer le parcours")

                    ShareLink(item: model.gpx(for: route), preview: SharePreview(model.routeName(route), image: Image(systemName: "map"))) {
                        Label("GPX", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
        }
    }
}

struct RouteCard: View {
    @Environment(AppModel.self) private var model
    let route: PlannedRoute
    let isSelected: Bool

    var body: some View {
        Button {
            withAnimation(.snappy) { model.select(route) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(model.letter(of: route))
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? Color.accentColor : Color(uiColor: .systemGray)))
                    Text(model.viewingSaved ? "Enregistré" : "Parcours \(model.letter(of: route))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(Format.distance(route.distance, digits: 1))
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                HStack(spacing: 10) {
                    Label(Format.duration(model.estimatedDuration(route)), systemImage: "stopwatch")
                    Label(gainText, systemImage: "arrow.up.right")
                }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .labelStyle(CompactLabelStyle())
                Text(route.directionText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                if let familiar = route.familiarity, !model.activities.isEmpty {
                    Label("\(Int(((1 - familiar) * 100).rounded())) % de rues nouvelles", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .labelStyle(CompactLabelStyle())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: 150, alignment: .leading)
            .background(isSelected ? Color.accentColor.opacity(0.12) : Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(isSelected ? Color.accentColor : Color(uiColor: .separator), lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var gainText: String {
        switch model.elevation(of: route) {
        case .loaded(let e): "\(Int(e.gain)) m"
        case .failed: "–"
        default: "…"
        }
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

/// Profil altimétrique interactif : glisser le doigt déplace un point sur la carte.
struct ElevationSection: View {
    @Environment(AppModel.self) private var model
    let route: PlannedRoute

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Profil").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if case .loaded(let e) = model.elevation(of: route) {
                    Text("D+ \(Int(e.gain)) m · D− \(Int(e.loss)) m · \(Int(e.min.rounded()))–\(Int(e.max.rounded())) m")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Group {
                switch model.elevation(of: route) {
                case .loaded(let e):
                    ElevationChart(profile: e)
                case .failed:
                    Text("Profil indisponible")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                default:
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(uiColor: .secondarySystemBackground))
                        .overlay(ProgressView())
                }
            }
            .frame(height: 80)
        }
    }
}

struct ElevationChart: View {
    @Environment(AppModel.self) private var model
    let profile: ElevationProfile

    var body: some View {
        let range = max(30, profile.max - profile.min)
        let low = (profile.min + profile.max) / 2 - range * 0.58
        let high = low + range * 1.16
        Chart {
            ForEach(profile.samples, id: \.along) { s in
                AreaMark(x: .value("Distance", s.along / 1000), yStart: .value("Bas", low), yEnd: .value("Altitude", s.ele))
                    .foregroundStyle(Color.accentColor.opacity(0.16))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Distance", s.along / 1000), y: .value("Altitude", s.ele))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
            }
            if let along = model.hoverAlong {
                RuleMark(x: .value("Position", along / 1000))
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("\(Format.distance(along, digits: 1)) · \(Int(elevation(at: along).rounded())) m")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.regularMaterial, in: Capsule())
                    }
            }
        }
        .chartYScale(domain: low...high)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisValueLabel {
                    if let km = value.as(Double.self) { Text("\(Format.decimal(km, km < 10 ? 1 : 0)) km") }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let origin = proxy.plotFrame.map { geo[$0].origin.x } ?? 0
                                if let km: Double = proxy.value(atX: value.location.x - origin) {
                                    let total = profile.samples.last?.along ?? 0
                                    model.hoverAlong = min(max(0, km * 1000), total)
                                }
                            }
                            .onEnded { _ in model.hoverAlong = nil }
                    )
            }
        }
        .accessibilityLabel("Profil altimétrique, dénivelé positif \(Int(profile.gain)) mètres")
    }

    private func elevation(at along: Double) -> Double {
        let samples = profile.samples
        guard let i = samples.firstIndex(where: { $0.along >= along }) else { return samples.last?.ele ?? 0 }
        return samples[i].ele
    }
}
