import MapKit

struct PlaceHit: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var subtitle: String
    var coordinate: Coordinate
}

/// Recherche d'adresses et nom des lieux, avec les services de Plans d'Apple.
enum Places {
    static func search(_ query: String, near center: Coordinate?) async -> [PlaceHit] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.address, .pointOfInterest]
        if let center {
            request.region = MKCoordinateRegion(center: center.cl, latitudinalMeters: 60_000, longitudinalMeters: 60_000)
        }
        guard let response = try? await MKLocalSearch(request: request).start() else { return [] }
        return response.mapItems.prefix(6).map { item in
            let p = item.placemark
            let title = item.name ?? p.thoroughfare ?? p.locality ?? query
            let subtitle = [p.postalCode, p.locality, p.country].compactMap { $0 }.joined(separator: " · ")
            return PlaceHit(title: title, subtitle: subtitle, coordinate: Coordinate(p.coordinate))
        }
    }

    /// « 12 Rue X, Ville » pour un point.
    static func name(for c: Coordinate) async -> String? {
        let location = CLLocation(latitude: c.lat, longitude: c.lng)
        guard let p = try? await CLGeocoder().reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "fr_FR")).first else { return nil }
        var main = ""
        if let street = p.thoroughfare {
            main = [p.subThoroughfare, street].compactMap { $0 }.joined(separator: " ")
        } else if let name = p.name {
            main = name
        }
        let city = p.locality ?? p.subAdministrativeArea ?? ""
        if !main.isEmpty && !city.isEmpty && main != city { return "\(main), \(city)" }
        return main.isEmpty ? (city.isEmpty ? nil : city) : main
    }
}
