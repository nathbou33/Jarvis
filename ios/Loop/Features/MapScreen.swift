import SwiftUI
import MapKit

enum Theme {
    /// Couleur de la marque, lue dans le catalogue : sur la carte, `Color.accentColor`
    /// retomberait sur le bleu système.
    static let accent = Color("AccentColor")
    /// Trace enregistrée pendant l'activité.
    static let track = Color(red: 1, green: 0.42, blue: 0.17)
    /// Fond du bandeau de guidage.
    static let navBackground = LinearGradient(colors: [Color(red: 0.16, green: 0.12, blue: 0.42), Color(red: 0.09, green: 0.07, blue: 0.24)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)
    static let routeStyle = StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
    /// Bandeau du prochain virage pendant la navigation (vert « GPS »), plus vif au moment de tourner.
    static let navGreen = LinearGradient(colors: [Color(red: 0.06, green: 0.48, blue: 0.32), Color(red: 0.03, green: 0.36, blue: 0.24)],
                                         startPoint: .top, endPoint: .bottom)
    static let navNow = LinearGradient(colors: [Color(red: 0.1, green: 0.62, blue: 0.4), Color(red: 0.05, green: 0.5, blue: 0.32)],
                                       startPoint: .top, endPoint: .bottom)
    /// Flèche du virage dessinée sur la carte.
    static let navTurn = Color(red: 0.05, green: 0.36, blue: 0.24)
}

/// Carte Plans plein écran : départ, parcours proposés, bornes km, sens, trace en direct.
struct MapScreen: View {
    @Environment(AppModel.self) private var model
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 46.6, longitude: 2.4),
        span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 9)
    ))
    @State private var mapHeight: CGFloat = 800

    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                UserAnnotation()

                ForEach(model.alternateRoutes) { route in
                    MapPolyline(coordinates: route.coords.map(\.cl))
                        .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: route.coords.map(\.cl))
                        .stroke(Color(uiColor: .systemGray), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                }

                if let route = model.selectedRoute, model.phase == .results || model.phase == .live {
                    MapPolyline(coordinates: route.coords.map(\.cl))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: route.coords.map(\.cl))
                        .stroke(Theme.accent.opacity(model.phase == .live ? 0.7 : 1), style: Theme.routeStyle)
                }

                if model.phase == .summary, let planned = model.summary?.route, planned.count > 1 {
                    MapPolyline(coordinates: planned.map(\.cl))
                        .stroke(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }

                if model.trackCoordinates.count > 1 {
                    MapPolyline(coordinates: model.trackCoordinates.map(\.cl))
                        .stroke(Theme.track, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }

                ForEach(model.arrowMarks) { mark in
                    Annotation("", coordinate: mark.coordinate.cl, anchor: .center) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 12, weight: .black))
                            .foregroundStyle(Theme.accent)
                            .shadow(color: .white, radius: 1)
                            .shadow(color: .white, radius: 1)
                            .rotationEffect(.degrees(mark.bearing))
                    }
                    .annotationTitles(.hidden)
                }

                ForEach(model.kmMarks) { mark in
                    Annotation("", coordinate: mark.coordinate.cl, anchor: .center) {
                        KmBadge(label: mark.label)
                    }
                    .annotationTitles(.hidden)
                }

                if model.phase == .plan || model.phase == .results {
                    ForEach(Array(model.vias.enumerated()), id: \.offset) { i, via in
                        Annotation(via.label, coordinate: via.coordinate.cl, anchor: .bottom) {
                            ViaPin(number: i + 1)
                        }
                        .annotationTitles(.hidden)
                    }
                }

                if let start = model.start, model.phase != .summary {
                    Annotation("Départ", coordinate: start.coordinate.cl, anchor: .center) {
                        StartPin(isHome: start.source == .home)
                    }
                    .annotationTitles(.hidden)
                }

                if let hover = model.hoverCoordinate {
                    Annotation("", coordinate: hover.cl, anchor: .center) {
                        Circle()
                            .fill(Color.primary)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .onTapGesture { point in
                guard model.pickingOnMap, let c = proxy.convert(point, from: .local) else { return }
                model.pickOnMap(Coordinate(c))
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                model.metersPerPoint = context.region.span.latitudeDelta * 111_000 / max(mapHeight, 1)
            }
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { mapHeight = geo.size.height }
                        .onChange(of: geo.size.height) { _, h in mapHeight = h }
                }
            }
            .onChange(of: model.camera) { _, request in
                if let request { apply(request) }
            }
        }
    }

    private func apply(_ request: CameraRequest) {
        let bottom = model.sheetFraction
        withAnimation(.easeInOut(duration: 0.7)) {
            switch request.kind {
            case .fit(let coords):
                guard let b = Geo.bounds(coords) else { return }
                position = .rect(Self.visibleRect(southWest: b.southWest, northEast: b.northEast, bottomFraction: bottom))
            case .center(let c, let meters):
                let half = meters / 2
                let sw = Geo.destination(Geo.destination(c, bearing: 180, distance: half), bearing: 270, distance: half)
                let ne = Geo.destination(Geo.destination(c, bearing: 0, distance: half), bearing: 90, distance: half)
                position = .rect(Self.visibleRect(southWest: sw, northEast: ne, bottomFraction: bottom))
            case .follow:
                // comme un GPS : la carte tourne dans le sens de la marche
                position = .userLocation(followsHeading: model.guidanceEnabled, fallback: .automatic)
            }
        }
    }

    /// Rectangle à afficher pour que la zone voulue tienne entre la barre du haut
    /// et le panneau du bas.
    static func visibleRect(southWest: Coordinate, northEast: Coordinate, bottomFraction: Double) -> MKMapRect {
        let topLeft = MKMapPoint(CLLocationCoordinate2D(latitude: northEast.lat, longitude: southWest.lng))
        let bottomRight = MKMapPoint(CLLocationCoordinate2D(latitude: southWest.lat, longitude: northEast.lng))
        var r = MKMapRect(x: min(topLeft.x, bottomRight.x), y: min(topLeft.y, bottomRight.y),
                          width: abs(bottomRight.x - topLeft.x), height: abs(bottomRight.y - topLeft.y))
        let perMeter = MKMapPointsPerMeterAtLatitude((southWest.lat + northEast.lat) / 2)
        r = r.insetBy(dx: -(r.width * 0.1 + 60 * perMeter), dy: -(r.height * 0.1 + 60 * perMeter))
        let topBar = 0.12
        let visible = max(0.25, 1 - bottomFraction - topBar)
        let fullHeight = r.height / visible
        return MKMapRect(x: r.origin.x, y: r.origin.y - topBar * fullHeight, width: r.width, height: fullHeight)
    }
}

struct KmBadge: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(.black)
            .frame(width: 22, height: 22)
            .background(Circle().fill(.white))
            .overlay(Circle().stroke(Theme.accent, lineWidth: 2))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

struct StartPin: View {
    let isHome: Bool

    var body: some View {
        Image(systemName: isHome ? "house.fill" : "flag.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Theme.accent))
            .overlay(Circle().stroke(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .accessibilityLabel(isHome ? "Départ : domicile" : "Départ")
    }
}


/// Point de passage numéroté.
struct ViaPin: View {
    let number: Int

    var body: some View {
        VStack(spacing: 0) {
            Text("\(number)")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.orange))
                .overlay(Circle().stroke(Color.white, lineWidth: 3))
            Rectangle().fill(Color.orange).frame(width: 3, height: 10)
        }
        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        .accessibilityLabel("Point de passage \(number)")
    }
}
