import SwiftUI
import MapKit

/// Toutes les sorties sur une même carte : les rues les plus fréquentées ressortent.
struct TracesMapView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: Sport? = nil

    var body: some View {
        let list = Stats.filter(model.activities, sport: filter)
        let traces = list.map { Geo.simplify($0.points.map(\.coordinate), tolerance: 8) }.filter { $0.count > 1 }
        Map(initialPosition: TrackMap.position(for: traces.flatMap { $0 })) {
            ForEach(Array(traces.enumerated()), id: \.offset) { _, coords in
                MapPolyline(coordinates: coords.map(\.cl))
                    .stroke(Theme.track.opacity(0.55), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Picker("Sport", selection: $filter) {
                    Text("Tout").tag(Sport?.none)
                    ForEach(Sport.allCases) { s in Text(s.label).tag(Sport?.some(s)) }
                }
                .pickerStyle(.segmented)
                Text("\(list.count) sortie\(list.count > 1 ? "s" : "") · \(Format.distance(Stats.totals(list).distance, digits: 0))")
                    .font(.footnote.weight(.semibold).monospacedDigit())
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .navigationTitle("Mes traces")
        .navigationBarTitleDisplayMode(.inline)
    }
}
