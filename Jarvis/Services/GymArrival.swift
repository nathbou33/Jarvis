import Foundation
import Combine
import CoreLocation
import UserNotifications

/// Knows when the user walks into their gym: the iPhone watches a 120 m circle around the gym
/// (Apple's geofencing, very light on the battery, works even when Titan is closed).
/// On arrival: the time is kept for "Arrivé à la salle" and a notification offers to prepare the workout.
final class GymArrival: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = GymArrival()

    private static let enabledKey = "titan.arrival.on"
    private static let latKey = "titan.arrival.lat"
    private static let lonKey = "titan.arrival.lon"
    private static let savedAtKey = "titan.arrival.savedAt"
    private static let arrivedKey = "titan.arrival.last"
    private static let regionID = "titan.gym"
    /// Under this, a new entry is the same visit (the phone can bounce in and out of the circle).
    private static let sameVisit: TimeInterval = 3 * 3600

    private let manager = CLLocationManager()
    private var savingPosition = false

    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: GymArrival.enabledKey)
    @Published private(set) var gym: CLLocationCoordinate2D?
    @Published private(set) var lastArrival = UserDefaults.standard.object(forKey: GymArrival.arrivedKey) as? Date
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined
    /// Message shown under the settings ("Position enregistrée", "Autorise la localisation"…).
    @Published var status: String?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        authorization = manager.authorizationStatus
        let d = UserDefaults.standard
        if d.object(forKey: Self.latKey) != nil {
            gym = CLLocationCoordinate2D(latitude: d.double(forKey: Self.latKey), longitude: d.double(forKey: Self.lonKey))
        }
    }

    /// Called at launch: when iOS wakes Titan for an arrival, the delegate must be ready.
    func start() {
        if enabled, gym != nil { monitor() }
    }

    /// Arrival time of today's visit (less than 3 h ago), to fill "Arrivé à la salle".
    static var recentArrival: Date? {
        guard let d = UserDefaults.standard.object(forKey: arrivedKey) as? Date, Date().timeIntervalSince(d) < sameVisit else { return nil }
        return d
    }

    /// "I'm at my gym now": saves where the phone is as the gym.
    func saveCurrentPositionAsGym() {
        savingPosition = true
        status = "Recherche de ta position…"
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            savingPosition = false
            status = "Localisation refusée : Réglages › Titan › Position › « Toujours »."
        default: manager.requestLocation()
        }
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        if on {
            if gym == nil { saveCurrentPositionAsGym() } else { askAlways(); monitor() }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        } else {
            for r in manager.monitoredRegions where r.identifier == Self.regionID { manager.stopMonitoring(for: r) }
            status = nil
        }
    }

    // MARK: Monitoring

    private func askAlways() {
        // Needed for iOS to wake Titan when the app is closed.
        if manager.authorizationStatus == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
    }

    private func monitor() {
        guard let gym, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        for r in manager.monitoredRegions where r.identifier == Self.regionID { manager.stopMonitoring(for: r) }
        let region = CLCircularRegion(center: gym, radius: 120, identifier: Self.regionID)
        region.notifyOnEntry = true
        region.notifyOnExit = false
        manager.startMonitoring(for: region)
    }

    private func arrived(at date: Date) {
        if let last = lastArrival, date.timeIntervalSince(last) < Self.sameVisit { return }
        lastArrival = date
        UserDefaults.standard.set(date, forKey: Self.arrivedKey)
        let c = UNMutableNotificationContent()
        c.title = "Bienvenue à la salle 💪"
        c.body = "Arrivé à \(date.formatted(date: .omitted, time: .shortened)). Ouvre Titan : ta séance est prête, indique juste ton heure de départ."
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "titan.arrival", content: c, trigger: nil))
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
        switch authorization {
        case .authorizedWhenInUse, .authorizedAlways:
            if savingPosition { manager.requestLocation() }
            if enabled { askAlways() }
        case .denied, .restricted:
            if savingPosition || enabled { status = "Localisation refusée : Réglages › Titan › Position › « Toujours »." }
            savingPosition = false
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard savingPosition, let loc = locations.last else { return }
        savingPosition = false
        gym = loc.coordinate
        let d = UserDefaults.standard
        d.set(loc.coordinate.latitude, forKey: Self.latKey)
        d.set(loc.coordinate.longitude, forKey: Self.lonKey)
        d.set(Date(), forKey: Self.savedAtKey)
        status = "Position de ta salle enregistrée (précision \(Int(loc.horizontalAccuracy)) m)."
        if !enabled {
            enabled = true
            d.set(true, forKey: Self.enabledKey)
        }
        askAlways()
        monitor()
        // Already there: this visit counts as an arrival, without a notification.
        lastArrival = Date()
        d.set(lastArrival, forKey: Self.arrivedKey)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard savingPosition else { return }
        savingPosition = false
        status = "Position introuvable. Réessaie près d'une fenêtre ou à l'entrée de la salle."
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region.identifier == Self.regionID else { return }
        arrived(at: Date())
    }

    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        // The phone is already inside when monitoring starts: nothing to announce.
    }
}
