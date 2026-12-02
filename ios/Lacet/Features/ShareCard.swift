import SwiftUI
import MapKit

/// Image à partager (story Instagram, WhatsApp…) : la carte de la sortie et ses chiffres.
struct ShareSheet: View {
    let activity: Activity
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
                    } else if failed {
                        ContentUnavailableView("Image indisponible", systemImage: "photo", description: Text("La carte n’a pas pu être chargée. Vérifie ta connexion."))
                    } else {
                        ProgressView("Préparation de l’image…")
                            .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)

                if let image {
                    let picture = Image(uiImage: image)
                    ShareLink(item: picture, preview: SharePreview(activity.name, image: picture)) {
                        Label("Partager l’image", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .padding(20)
            .navigationTitle("Partager ma sortie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
            .task {
                image = await ShareCardRenderer.render(activity)
                failed = image == nil
            }
        }
    }
}

enum ShareCardRenderer {
    static let size = CGSize(width: 360, height: 640) // 9:16, rendu ×3 → 1080 × 1920

    @MainActor
    static func render(_ activity: Activity) async -> UIImage? {
        let mapSize = CGSize(width: size.width, height: size.height * 0.62)
        let map = await snapshot(activity, size: mapSize)
        let renderer = ImageRenderer(content: ShareCardView(activity: activity, map: map.map { Image(uiImage: $0) }))
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 3
        return renderer.uiImage
    }

    /// Photo de la carte avec la trace dessinée par-dessus.
    static func snapshot(_ activity: Activity, size: CGSize) async -> UIImage? {
        let coords = activity.points.map(\.coordinate)
        guard coords.count > 1, let b = Geo.bounds(coords) else { return nil }
        let options = MKMapSnapshotter.Options()
        let center = CLLocationCoordinate2D(latitude: (b.southWest.lat + b.northEast.lat) / 2, longitude: (b.southWest.lng + b.northEast.lng) / 2)
        options.region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(
            latitudeDelta: max(0.004, (b.northEast.lat - b.southWest.lat) * 1.6),
            longitudeDelta: max(0.004, (b.northEast.lng - b.southWest.lng) * 1.6)))
        options.size = size
        options.scale = 3
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        guard let shot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            shot.image.draw(at: .zero)
            let path = UIBezierPath()
            for (i, c) in coords.enumerated() {
                let p = shot.point(for: c.cl)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.lineWidth = 5
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            UIColor.white.withAlphaComponent(0.9).setStroke()
            path.lineWidth = 8
            path.stroke()
            UIColor(red: 1, green: 0.42, blue: 0.17, alpha: 1).setStroke()
            path.lineWidth = 5
            path.stroke()
            _ = ctx
        }
    }
}

/// La carte de partage elle-même.
struct ShareCardView: View {
    let activity: Activity
    let map: Image?

    var body: some View {
        let a = activity
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if let map {
                    map.resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [Color(red: 0.36, green: 0.3, blue: 1), Color(red: 0.27, green: 0.2, blue: 0.9)], startPoint: .top, endPoint: .bottom)
                }
                HStack(spacing: 6) {
                    Image("Logo").resizable().frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 6))
                    Text("Lacet").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(14)
            }
            .frame(width: ShareCardRenderer.size.width, height: ShareCardRenderer.size.height * 0.62)
            .clipped()

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name).font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                    Text("\(a.sport.emoji) \(a.shortDateText)").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                HStack(alignment: .top, spacing: 18) {
                    stat(Format.decimal(a.distance / 1000, 2), "km")
                    stat(Format.clock(a.duration), "durée")
                    stat(a.sport.usesPace ? Format.pace(1000 / max(a.averageSpeed, 0.01)) : Format.speed(a.averageSpeed * 3.6),
                         a.sport.usesPace ? "/km" : "km/h")
                }
                if let gain = a.elevationGain, gain > 0 {
                    Text("D+ \(Int(gain)) m").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 0.07, green: 0.06, blue: 0.12))
        }
        .frame(width: ShareCardRenderer.size.width, height: ShareCardRenderer.size.height)
        .environment(\.colorScheme, .dark)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
            Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
        }
    }
}
