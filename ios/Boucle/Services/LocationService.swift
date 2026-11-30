import CoreLocation

extension Coordinate {
    init(_ c: CLLocationCoordinate2D) { self.init(c.latitude, c.longitude) }
    var cl: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

enum LocationError: LocalizedError {
    case denied, unavailable

    var errorDescription: String? {
        switch self {
        case .denied: "Autorise l’accès à ta position dans Réglages › Boucle, ou choisis un départ sur la carte."
        case .unavailable: "Position introuvable pour le moment. Choisis un départ sur la carte."
        }
    }
}

/// Position ponctuelle (point de départ) et suivi continu pendant l'activité,
/// y compris écran verrouillé (mode d'arrière-plan « location »).
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation, Error>] = []
    private(set) var isTracking = false

    var onUpdate: ((CLLocation) -> Void)?
    var onError: ((Error) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .fitness
    }

    var isDenied: Bool {
        let s = manager.authorizationStatus
        return s == .denied || s == .restricted
    }

    /// Position actuelle (demande l'autorisation si besoin).
    func currentLocation() async throws -> CLLocation {
        if isDenied { throw LocationError.denied }
        return try await withCheckedThrowingContinuation { continuation in
            waiting.append(continuation)
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    func startTracking() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.distanceFilter = kCLDistanceFilterNone
        manager.startUpdatingLocation()
        isTracking = true
    }

    func stopTracking() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        isTracking = false
    }

    private func resumeWaiting(with result: Result<CLLocation, Error>) {
        let pending = waiting
        waiting = []
        for c in pending { c.resume(with: result) }
    }

    // MARK: CLLocationManagerDelegate (appelé sur le fil principal, où le gestionnaire a été créé)

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                if !waiting.isEmpty { manager.requestLocation() }
            case .denied, .restricted:
                resumeWaiting(with: .failure(LocationError.denied))
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            guard let last = locations.last else { return }
            resumeWaiting(with: .success(last))
            if isTracking { for l in locations { onUpdate?(l) } }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            let code = (error as? CLError)?.code
            if code == .locationUnknown && isTracking { return } // passager, le GPS continue
            resumeWaiting(with: .failure(code == .denied ? LocationError.denied : LocationError.unavailable))
            if isTracking { onError?(code == .denied ? LocationError.denied : error) }
        }
    }
}
