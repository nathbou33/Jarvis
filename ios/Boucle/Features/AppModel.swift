import SwiftUI
import CoreLocation
import UniformTypeIdentifiers
import CoreTransferable

enum Phase: Equatable {
    case plan, results, live, summary
}

struct StartPoint: Equatable {
    enum Source: Equatable { case gps, home, search, map, saved }
    var coordinate: Coordinate
    var label: String
    var source: Source
}

enum ElevationState: Equatable {
    case loading, loaded(ElevationProfile), failed
}

struct Banner: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var isError = false
}

/// Demande de déplacement de la caméra, observée par la carte.
struct CameraRequest: Equatable {
    enum Kind: Equatable {
        case fit([Coordinate])
        case center(Coordinate, meters: Double)
        case follow
    }
    let id = UUID()
    var kind: Kind
}

/// Les champs de saisie de l'objectif.
enum InputField: Hashable {
    case distance, hours, minutes, paceMin, paceSec, speed

    var group: TargetField {
        switch self {
        case .distance: .distance
        case .hours, .minutes: .duration
        case .paceMin, .paceSec, .speed: .pace
        }
    }

    var isDecimal: Bool { self == .distance || self == .speed }
    var maxLength: Int { self == .distance ? 5 : self == .speed ? 4 : 2 }
}

struct LiveSession {
    var tracker: Tracker
    var plan: Plan
    var route: PlannedRoute
    var offAlerted = false
    var finishAlerted = false
    var lastPersist = Date.distantPast
    var lastFix: Date?
    var gpsWarnedAt = Date.distantPast
}

struct KmMark: Identifiable {
    var id: Int
    var coordinate: Coordinate
    var label: String
}

struct ArrowMark: Identifiable {
    var id: Int
    var coordinate: Coordinate
    var bearing: Double
}

/// Tout l'état de l'application et ses actions. Les vues ne font qu'afficher et appeler.
@MainActor
@Observable
final class AppModel {
    // MARK: Données sauvegardées
    private(set) var settings: Settings
    private(set) var savedRoutes: [SavedRoute]
    private(set) var activities: [Activity]

    // MARK: Objectif
    private(set) var sport: Sport
    private(set) var routeType: RouteType
    private(set) var target: Target
    private(set) var texts: [InputField: String] = [:]

    // MARK: Départ
    private(set) var start: StartPoint?
    private(set) var userLocation: Coordinate?
    private(set) var locating = false
    var showStartOptions = false
    private(set) var pickingOnMap = false
    var searchQuery = ""
    private(set) var searchResults: [PlaceHit] = []

    // MARK: Propositions
    private(set) var phase: Phase = .plan
    private(set) var plan: Plan?
    private(set) var routes: [PlannedRoute] = []
    private(set) var elevations: [UUID: ElevationState] = [:]
    private(set) var selectedID: UUID?
    private(set) var savedIDs: Set<UUID> = []
    private(set) var resultsTitle = ""
    private(set) var viewingSaved = false
    private(set) var generating = false
    private(set) var progress = 0.0
    private var generation: Task<Void, Never>?

    // MARK: Carte
    private(set) var camera: CameraRequest?
    var hoverAlong: Double?
    var metersPerPoint = 10.0
    /// Part de l'écran couverte par le panneau du bas (pour cadrer les parcours au-dessus).
    var sheetFraction = 0.55

    // MARK: Activité
    private(set) var live: LiveSession?
    var pendingResume: LiveSnapshot?
    private(set) var summary: Activity?
    var showLibrary = false
    var banner: Banner?
    private(set) var splitCount = 0

    private let location = LocationService()
    private let speaker = Speaker()
    private let store = Store()
    private let generator = RouteGenerator()
    private let elevationService = ElevationService()

    init() {
        let disk = Store()
        let settings = disk.load(.settings, as: Settings.self) ?? Settings()
        self.settings = settings
        savedRoutes = disk.load(.routes, as: [SavedRoute].self) ?? []
        activities = disk.load(.activities, as: [Activity].self) ?? []
        sport = settings.sport
        routeType = settings.routeType
        target = Target(distanceKm: settings.distanceKm > 0 ? settings.distanceKm : 5, speedKmh: settings.speed(for: settings.sport))
        speaker.isEnabled = settings.voice
        pendingResume = disk.load(.live, as: LiveSnapshot.self)
        if let snapshot = pendingResume, let started = snapshot.tracker.startedAt, Date().timeIntervalSince(started) > 12 * 3600 {
            pendingResume = nil // au-delà de 12 h, l'activité est considérée comme abandonnée
            disk.remove(.live)
        }
        refreshTexts()
    }

    /// Au lancement : départ du domicile s'il existe, sinon de la position actuelle.
    func onLaunch() {
        if let demo = UserDefaults.standard.string(forKey: "BoucleDemo") {
            Task { await runDemo(demo) }
            return
        }
        if let home = settings.home {
            setStart(StartPoint(coordinate: home, label: "Domicile", source: .home))
        } else {
            useCurrentLocation()
        }
    }

    // MARK: - Messages

    func show(_ text: String, error: Bool = false) {
        banner = Banner(text: text, isError: error)
    }

    // MARK: - Objectif

    var computedField: TargetField { target.computed }

    var targetWarning: String? {
        if !target.isComplete {
            switch target.computed {
            case .distance: return "Indique une durée et une allure."
            case .duration: return "Indique une distance et une allure."
            case .pace: return "Indique une distance et une durée."
            }
        }
        return Format.plausibility(sport, speedKmh: target.speedKmh)
    }

    var paceHint: String {
        guard target.speedKmh.isFinite, target.speedKmh > 0 else { return "" }
        return sport.usesPace ? "≈ \(Format.speed(target.speedKmh)) km/h" : "≈ \(Format.pace(Format.paceFromSpeed(target.speedKmh))) /km"
    }

    func text(_ field: InputField) -> String { texts[field] ?? "" }

    /// Saisie dans un champ : on recalcule le champ dépendant sans toucher à celui qu'on édite.
    func edit(_ field: InputField, _ raw: String) {
        var clean: String
        if field.isDecimal {
            clean = String(raw.filter { $0.isNumber || $0 == "," || $0 == "." }).replacingOccurrences(of: ".", with: ",")
            if clean.filter({ $0 == "," }).count > 1, let i = clean.lastIndex(of: ",") { clean.remove(at: i) }
        } else {
            clean = String(raw.filter(\.isNumber))
        }
        clean = String(clean.prefix(field.maxLength))
        texts[field] = clean
        target.set(field.group, read(field.group) ?? .nan)
        refreshTexts(except: field.group)
        rememberTarget()
    }

    /// Remet en forme tous les champs (en quittant la saisie).
    func normalizeTexts() { refreshTexts() }

    private func read(_ group: TargetField) -> Double? {
        switch group {
        case .distance:
            return Format.parse(text(.distance))
        case .duration:
            let h = Format.parse(text(.hours)), m = Format.parse(text(.minutes))
            if h == nil && m == nil { return nil }
            return (h ?? 0) * 3600 + (m ?? 0) * 60
        case .pace:
            if sport.usesPace {
                let pm = Format.parse(text(.paceMin)), ps = Format.parse(text(.paceSec))
                if pm == nil && ps == nil { return nil }
                let spk = (pm ?? 0) * 60 + (ps ?? 0)
                return spk > 0 ? Format.speedFromPace(spk) : nil
            }
            return Format.parse(text(.speed))
        }
    }

    private func refreshTexts(except group: TargetField? = nil) {
        if group != .distance {
            let km = target.distanceKm
            if km.isFinite && km > 0 {
                let r = km >= 20 ? (km * 10).rounded() / 10 : (km * 100).rounded() / 100
                var s = String(r)
                if s.hasSuffix(".0") { s.removeLast(2) }
                texts[.distance] = s.replacingOccurrences(of: ".", with: ",")
            } else {
                texts[.distance] = ""
            }
        }
        if group != .duration {
            if target.durationSec.isFinite && target.durationSec > 0 {
                let m = Int((target.durationSec / 60).rounded())
                texts[.hours] = String(m / 60)
                texts[.minutes] = String(format: "%02d", m % 60)
            } else {
                texts[.hours] = ""
                texts[.minutes] = ""
            }
        }
        if group != .pace {
            if target.speedKmh.isFinite && target.speedKmh > 0 {
                let spk = Int(Format.paceFromSpeed(target.speedKmh).rounded())
                texts[.paceMin] = String(spk / 60)
                texts[.paceSec] = String(format: "%02d", spk % 60)
                texts[.speed] = Format.speed(target.speedKmh)
            } else {
                texts[.paceMin] = ""
                texts[.paceSec] = ""
                texts[.speed] = ""
            }
        }
    }

    private func rememberTarget() {
        if target.distanceKm.isFinite && target.distanceKm > 0 { settings.distanceKm = (target.distanceKm * 100).rounded() / 100 }
        if target.speedKmh.isFinite && target.speedKmh > 0 && target.computed != .pace { settings.speeds[sport.rawValue] = target.speedKmh }
        store.save(settings, to: .settings)
    }

    func setSport(_ newSport: Sport) {
        guard newSport != sport else { return }
        sport = newSport
        settings.sport = newSport
        target.switchSport(speedKmh: settings.speed(for: newSport))
        refreshTexts()
        rememberTarget()
    }

    func setRouteType(_ type: RouteType) {
        routeType = type
        settings.routeType = type
        store.save(settings, to: .settings)
    }

    // MARK: - Départ

    var isStartHome: Bool {
        guard let home = settings.home, let start else { return false }
        return Geo.distance(home, start.coordinate) < 5
    }

    var hasHome: Bool { settings.home != nil }

    func setStart(_ point: StartPoint, fit: Bool = true) {
        start = point
        if fit { fitAroundStart() }
        guard point.source == .gps || point.source == .map || point.source == .saved else { return }
        let coordinate = point.coordinate
        Task {
            guard let name = await Places.name(for: coordinate), start?.coordinate == coordinate else { return }
            start?.label = point.source == .gps ? "Ma position · \(name)" : name
        }
    }

    func useCurrentLocation() {
        locating = true
        Task {
            defer { locating = false }
            do {
                let l = try await location.currentLocation()
                userLocation = Coordinate(l.coordinate)
                setStart(StartPoint(coordinate: Coordinate(l.coordinate), label: "Ma position", source: .gps))
                showStartOptions = false
            } catch {
                show(error.localizedDescription, error: true)
                showStartOptions = true
            }
        }
    }

    func useHome() {
        guard let home = settings.home else { return }
        setStart(StartPoint(coordinate: home, label: "Domicile", source: .home))
        showStartOptions = false
    }

    func saveStartAsHome() {
        guard let start else { return }
        settings.home = start.coordinate
        store.save(settings, to: .settings)
        self.start = StartPoint(coordinate: start.coordinate, label: "Domicile", source: .home)
        show("Domicile enregistré : tes prochains parcours partiront d’ici.")
    }

    func beginPicking() {
        pickingOnMap = true
        showStartOptions = false
    }

    func cancelPicking() { pickingOnMap = false }

    func pickOnMap(_ coordinate: Coordinate) {
        guard pickingOnMap else { return }
        pickingOnMap = false
        setStart(StartPoint(coordinate: coordinate, label: "Point sur la carte", source: .map), fit: false)
    }

    func search() async {
        let q = searchQuery.trimmingCharacters(in: .whitespaces)
        guard q.count >= 3 else { searchResults = []; return }
        let hits = await Places.search(q, near: start?.coordinate ?? userLocation)
        if q == searchQuery.trimmingCharacters(in: .whitespaces) { searchResults = hits }
    }

    func choose(_ hit: PlaceHit) {
        searchQuery = ""
        searchResults = []
        showStartOptions = false
        setStart(StartPoint(coordinate: hit.coordinate, label: [hit.title, hit.subtitle.components(separatedBy: " · ").dropFirst().first].compactMap { $0 }.joined(separator: ", "), source: .search))
    }

    func locateMe() {
        if live != nil { camera = CameraRequest(kind: .follow); return }
        Task {
            do {
                let l = try await location.currentLocation()
                userLocation = Coordinate(l.coordinate)
                camera = CameraRequest(kind: .center(Coordinate(l.coordinate), meters: 1500))
            } catch {
                show(error.localizedDescription, error: true)
            }
        }
    }

    private func fitAroundStart() {
        guard let start else { return }
        let size = max(1200, (target.distanceKm.isFinite ? target.distanceKm : 5) * 1000 / 1.9)
        camera = CameraRequest(kind: .center(start.coordinate, meters: size))
    }

    // MARK: - Génération

    func generate() {
        guard let start else {
            show("Choisis d’abord un point de départ.", error: true)
            showStartOptions = true
            return
        }
        guard target.isComplete else { show(targetWarning ?? "Objectif incomplet.", error: true); return }
        let km = target.distanceKm
        guard km >= 0.5 else { show("Distance trop courte : 500 m minimum.", error: true); return }
        guard km <= sport.maxDistanceKm else {
            show("Distance trop longue : \(Int(sport.maxDistanceKm)) km maximum pour ce sport.", error: true)
            return
        }
        generation?.cancel()
        let plan = Plan(sport: sport, type: routeType, distanceKm: km, speedKmh: target.speedKmh)
        generating = true
        progress = 0.05
        generation = Task {
            defer { generating = false }
            do {
                let found = try await generator.generate(
                    start: start.coordinate, target: km * 1000, profile: plan.sport.profile, type: plan.type,
                    onProgress: { [weak self] p in Task { @MainActor in self?.progress = max(self?.progress ?? 0, p) } }
                )
                try Task.checkCancellation()
                self.plan = plan
                showRoutes(found, title: plan.type == .loop ? "Boucles proposées" : "Allers-retours proposés", saved: false)
            } catch is CancellationError {
            } catch {
                show(error.localizedDescription, error: true)
            }
        }
    }

    private func showRoutes(_ list: [PlannedRoute], title: String, saved: Bool) {
        routes = list
        selectedID = list.first?.id
        resultsTitle = title
        viewingSaved = saved
        hoverAlong = nil
        phase = .results
        camera = CameraRequest(kind: .fit(list.flatMap(\.coords)))
        loadElevations()
    }

    func regenerate() {
        routes = []
        phase = .plan
        generate()
    }

    func backToPlan() {
        generation?.cancel()
        routes = []
        selectedID = nil
        hoverAlong = nil
        summary = nil
        phase = .plan
        fitAroundStart()
    }

    var selectedRoute: PlannedRoute? { routes.first { $0.id == selectedID } ?? routes.first }

    var alternateRoutes: [PlannedRoute] {
        phase == .results ? routes.filter { $0.id != selectedRoute?.id } : []
    }

    func select(_ route: PlannedRoute) {
        selectedID = route.id
        hoverAlong = nil
    }

    func letter(of route: PlannedRoute) -> String {
        let i = routes.firstIndex { $0.id == route.id } ?? 0
        return String(Character(Unicode.Scalar(UInt8(65 + min(i, 25)))))
    }

    func estimatedDuration(_ route: PlannedRoute) -> Double {
        route.distance / 1000 / (plan?.speedKmh ?? target.speedKmh) * 3600
    }

    var resultsSubtitle: String {
        guard let plan else { return "" }
        let pace = plan.sport.usesPace ? "\(Format.pace(Format.paceFromSpeed(plan.speedKmh))) /km" : "\(Format.speed(plan.speedKmh)) km/h"
        return "\(plan.sport.emoji) \(plan.sport.label) · objectif \(Format.distance(plan.distanceKm * 1000, digits: 1)) · \(pace)"
    }

    private func loadElevations() {
        let batch = routes.map(\.id)
        for (i, route) in routes.enumerated() where elevations[route.id] == nil {
            elevations[route.id] = .loading
            Task {
                try? await Task.sleep(nanoseconds: UInt64(i) * 350_000_000)
                guard routes.map(\.id) == batch else { return }
                do {
                    let profile = try await elevationService.profile(for: route.coords)
                    elevations[route.id] = .loaded(profile)
                } catch {
                    elevations[route.id] = .failed
                }
            }
        }
    }

    // MARK: - Repères sur la carte

    /// Bornes kilométriques espacées d'au moins ~44 points à l'écran.
    var kmMarks: [KmMark] {
        guard let route = selectedRoute, phase == .results || phase == .live else { return [] }
        let step = markStep
        let cum = Geo.cumulative(route.coords)
        let total = cum.last ?? 0
        var marks: [KmMark] = []
        var d = step
        while d < total - step * 0.15 {
            marks.append(KmMark(id: Int(d), coordinate: Geo.point(at: d, on: route.coords, cumulative: cum), label: String(Int((d / 1000).rounded()))))
            d += step
        }
        return marks
    }

    var arrowMarks: [ArrowMark] {
        guard let route = selectedRoute, phase == .results || phase == .live else { return [] }
        let step = markStep
        let cum = Geo.cumulative(route.coords)
        let total = cum.last ?? 0
        var positions = [min(250, total * 0.06)]
        var a = step / 2
        while a < total - step * 0.3 { positions.append(a); a += step }
        return positions.enumerated().compactMap { i, along in
            let p1 = Geo.point(at: along, on: route.coords, cumulative: cum)
            let p2 = Geo.point(at: min(total, along + 25), on: route.coords, cumulative: cum)
            guard Geo.distance(p1, p2) >= 2 else { return nil }
            return ArrowMark(id: i, coordinate: p1, bearing: Geo.bearing(p1, p2))
        }
    }

    private var markStep: Double {
        for km in [1.0, 2, 5, 10, 20, 50] where km * 1000 / max(metersPerPoint, 0.1) >= 44 { return km * 1000 }
        return 100_000
    }

    var hoverCoordinate: Coordinate? {
        guard let hoverAlong, let route = selectedRoute else { return nil }
        return Geo.point(at: hoverAlong, on: route.coords, cumulative: Geo.cumulative(route.coords))
    }

    // MARK: - Enregistrer / exporter

    func routeName(_ route: PlannedRoute) -> String {
        "\((plan?.sport ?? sport).label) \(Format.distance(route.distance, digits: 1)) vers \(Geo.compassName(route.heading))"
    }

    func isSaved(_ route: PlannedRoute) -> Bool { savedIDs.contains(route.id) }

    func elevation(of route: PlannedRoute) -> ElevationState { elevations[route.id] ?? .loading }

    func saveSelected() {
        guard let route = selectedRoute, let plan else { return }
        guard !isSaved(route) else { show("Ce parcours est déjà dans « Mes parcours »."); return }
        var elevation: ElevationProfile?
        if case .loaded(let e) = self.elevation(of: route) { elevation = e }
        let item = SavedRoute(
            name: routeName(route), sport: plan.sport, type: route.type, speedKmh: plan.speedKmh,
            distance: route.distance, heading: route.heading, coords: Geo.simplify(route.coords, tolerance: 1.5),
            elevation: elevation
        )
        savedRoutes.insert(item, at: 0)
        store.save(savedRoutes, to: .routes)
        savedIDs.insert(route.id)
        show("Parcours enregistré dans « Mes parcours ».")
    }

    func gpx(for route: PlannedRoute) -> GPXDocument {
        let name = routeName(route)
        return GPXDocument(filename: GPX.filename(name), content: GPX.route(name: name, coords: route.coords))
    }

    func gpx(for activity: Activity) -> GPXDocument {
        let day = activity.date.formatted(.iso8601.year().month().day())
        return GPXDocument(filename: GPX.filename("\(activity.name) \(day)"),
                           content: GPX.activity(name: activity.name, points: activity.points, type: activity.sport.gpxType))
    }

    // MARK: - Bibliothèque

    func open(_ saved: SavedRoute) {
        showLibrary = false
        guard live == nil else { show("Termine d’abord l’activité en cours."); return }
        plan = Plan(sport: saved.sport, type: saved.type, distanceKm: saved.distance / 1000, speedKmh: saved.speedKmh)
        if let first = saved.coords.first { setStart(StartPoint(coordinate: first, label: "Départ du parcours", source: .saved), fit: false) }
        let route = PlannedRoute(coords: saved.coords, distance: saved.distance, error: 0, heading: saved.heading, type: saved.type)
        if let e = saved.elevation { elevations[route.id] = .loaded(e) }
        savedIDs.insert(route.id)
        showRoutes([route], title: saved.name, saved: true)
    }

    func delete(_ saved: SavedRoute) {
        savedRoutes.removeAll { $0.id == saved.id }
        store.save(savedRoutes, to: .routes)
    }

    func open(_ activity: Activity) {
        showLibrary = false
        guard live == nil else { show("Termine d’abord l’activité en cours."); return }
        showSummary(activity)
    }

    func delete(_ activity: Activity) {
        activities.removeAll { $0.id == activity.id }
        store.save(activities, to: .activities)
        if summary?.id == activity.id { backToPlan() }
    }

    // MARK: - Suivi en direct

    var voiceEnabled: Bool {
        get { settings.voice }
        set {
            settings.voice = newValue
            speaker.isEnabled = newValue
            store.save(settings, to: .settings)
            if newValue { speaker.say("Annonces vocales activées.") }
        }
    }

    var trackCoordinates: [Coordinate] {
        if let live { return live.tracker.points.map(\.coordinate) }
        if phase == .summary, let summary { return summary.points.map(\.coordinate) }
        return []
    }

    func startLive() {
        guard let route = selectedRoute, let plan else { return }
        var tracker = Tracker(route: route.coords, targetSpeedKmh: plan.speedKmh, splitKm: plan.sport.splitKm)
        tracker.start(at: Date())
        begin(LiveSession(tracker: tracker, plan: plan, route: route))
        speaker.say("C’est parti ! \(spoken(route.distance)) à parcourir.")
    }

    func resumePending() {
        guard let snapshot = pendingResume else { return }
        pendingResume = nil
        begin(LiveSession(tracker: snapshot.tracker, plan: snapshot.plan, route: snapshot.route))
    }

    func discardPending() {
        pendingResume = nil
        store.remove(.live)
    }

    private func begin(_ session: LiveSession) {
        live = session
        plan = session.plan
        routes = [session.route]
        selectedID = session.route.id
        hoverAlong = nil
        phase = .live
        location.onUpdate = { [weak self] l in self?.handle(l) }
        location.onError = { [weak self] e in self?.handleLocationError(e) }
        location.startTracking()
        camera = CameraRequest(kind: .follow)
        persistLive(force: true)
    }

    private func handle(_ l: CLLocation) {
        guard var session = live else { return }
        let c = Coordinate(l.coordinate)
        userLocation = c
        session.lastFix = Date()
        let fix = Fix(coordinate: c, accuracy: l.horizontalAccuracy, altitude: l.verticalAccuracy >= 0 ? l.altitude : nil, time: l.timestamp)
        let events = session.tracker.add(fix)

        if session.tracker.isOffRoute && !session.offAlerted {
            session.offAlerted = true
            speaker.say("Attention, tu t’éloignes du parcours.")
        } else if !session.tracker.isOffRoute && session.offAlerted && session.tracker.offRoute < Tracker.offRouteLimit * 0.6 {
            session.offAlerted = false
        }
        let s = session.tracker.stats(at: Date())
        if !session.finishAlerted, let progress = s.progress, progress > 0.985, s.distance > session.route.distance * 0.8 {
            session.finishAlerted = true
            speaker.say("Parcours terminé, bravo ! Tu peux arrêter l’enregistrement.")
            show("Parcours bouclé ! Appuie sur « Terminer » pour enregistrer.")
        }
        live = session
        for e in events { announce(e) }
        persistLive()
    }

    private func handleLocationError(_ error: Error) {
        guard var session = live else { return }
        if let e = error as? LocationError, e == .denied {
            show("Sans accès à ta position, impossible de suivre l’activité. Autorise la localisation dans Réglages.", error: true)
            return
        }
        let now = Date()
        // on ne prévient qu'après 20 s sans position, et pas plus d'une fois par minute
        guard !session.tracker.isPaused,
              now.timeIntervalSince(session.lastFix ?? session.tracker.startedAt ?? now) > 20,
              now.timeIntervalSince(session.gpsWarnedAt) > 60 else { return }
        session.gpsWarnedAt = now
        live = session
        show("Signal GPS faible… reste à découvert si possible.", error: true)
    }

    private func spoken(_ meters: Double) -> String {
        Format.distance(meters, digits: meters < 10_000 ? 1 : 0).replacingOccurrences(of: ",", with: " virgule ").replacingOccurrences(of: "km", with: "kilomètres")
    }

    private func announce(_ e: SplitEvent) {
        guard let session = live else { return }
        splitCount += 1
        let s = session.tracker.stats(at: Date())
        let km = Int(e.km.rounded())
        var text = "\(km) kilomètre\(km > 1 ? "s" : ""). "
        if session.plan.sport.usesPace {
            let lap = Int((e.seconds / (session.tracker.splitEvery / 1000)).rounded())
            text += "Dernier kilomètre en \(lap / 60) minutes \(lap % 60 > 0 ? String(lap % 60) : ""). "
        } else {
            text += "Vitesse moyenne \(Format.speed(s.averageSpeed * 3.6).replacingOccurrences(of: ",", with: " virgule ")) kilomètres heure. "
        }
        if abs(s.delta) < 5 {
            text += "Pile dans l’objectif."
        } else {
            text += Format.spokenDuration(s.delta) + (s.delta > 0 ? " de retard." : " d’avance.")
        }
        speaker.say(text)
    }

    func liveStats(at date: Date) -> LiveStats? { live?.tracker.stats(at: date) }

    var isPaused: Bool { live?.tracker.isPaused ?? false }

    func togglePause() {
        guard var session = live else { return }
        if session.tracker.isPaused {
            session.tracker.resume(at: Date())
            speaker.say("Reprise.")
        } else {
            session.tracker.pause(at: Date())
            speaker.say("Pause.")
        }
        live = session
        persistLive(force: true)
    }

    /// Sauvegarde l'activité en cours (au plus toutes les 10 s, sauf si `force`).
    func persistLive(force: Bool = false) {
        guard var session = live else { return }
        let now = Date()
        guard force || now.timeIntervalSince(session.lastPersist) >= 10 else { return }
        session.lastPersist = now
        live = session
        store.save(LiveSnapshot(plan: session.plan, route: session.route, tracker: session.tracker), to: .live)
    }

    func finishLive() {
        guard var session = live else { return }
        location.stopTracking()
        live = nil
        store.remove(.live)
        let now = Date()
        if session.tracker.isPaused { session.tracker.resume(at: now) }
        let s = session.tracker.stats(at: now)
        guard session.tracker.distance >= 50, session.tracker.points.count >= 2 else {
            show("Activité trop courte : elle n’a pas été enregistrée.")
            backToPlan()
            return
        }
        let activity = Activity(
            date: session.tracker.startedAt ?? now,
            sport: session.plan.sport,
            duration: s.elapsed.rounded(),
            distance: session.tracker.distance.rounded(),
            targetSpeedKmh: session.plan.speedKmh,
            splitKm: session.plan.sport.splitKm,
            splits: session.tracker.splits,
            points: session.tracker.points,
            route: Geo.simplify(session.route.coords, tolerance: 3)
        )
        activities.insert(activity, at: 0)
        if !store.save(activities, to: .activities) {
            show("Stockage plein : exporte l’activité en GPX.", error: true)
        }
        speaker.say("Activité terminée. \(spoken(activity.distance)) en \(Format.spokenDuration(activity.duration)).")
        showSummary(activity)
    }

    private func showSummary(_ activity: Activity) {
        summary = activity
        routes = []
        selectedID = nil
        phase = .summary
        camera = CameraRequest(kind: .fit(activity.points.map(\.coordinate)))
    }

    func closeSummary() { backToPlan() }

    // MARK: - Mode démo (captures d'écran de l'App Store)

    /// Lancé avec `-BoucleDemo plan|results|live|summary`.
    private func runDemo(_ mode: String) async {
        let start = Coordinate(48.8708, 2.3655) // canal Saint-Martin, Paris
        setStart(StartPoint(coordinate: start, label: "Quai de Valmy, Paris", source: .search))
        if sport != .run { setSport(.run) }
        edit(.distance, "8")
        edit(.paceMin, "5")
        edit(.paceSec, "30")
        guard mode != "plan" else { return }
        let plan = Plan(sport: .run, type: .loop, distanceKm: 8, speedKmh: target.speedKmh)
        guard let found = try? await generator.generate(start: start, target: 8000, profile: .foot, type: .loop, baseBearing: 20, seed: 7),
              let route = found.first else { return }
        self.plan = plan
        showRoutes(found, title: "Boucles proposées", saved: false)
        guard mode == "live" || mode == "summary" else { return }

        // course simulée autour de 5:20/km (un peu plus ou moins vite selon les kilomètres)
        let fraction = mode == "live" ? 0.58 : 1.0
        let cum = Geo.cumulative(route.coords)
        let total = (cum.last ?? 0) * fraction
        var samples: [(along: Double, seconds: Double)] = []
        var d = 0.0, seconds = 0.0
        while d <= total {
            samples.append((d, seconds))
            let speed = 3.125 * (1 + 0.05 * sin(d / 900))
            d += 9
            seconds += 9 / speed
        }
        let t0 = Date().addingTimeInterval(-seconds)
        var tracker = Tracker(route: route.coords, targetSpeedKmh: plan.speedKmh, splitKm: 1)
        tracker.start(at: t0)
        for sample in samples {
            let p = Geo.point(at: sample.along, on: route.coords, cumulative: cum)
            tracker.add(Fix(coordinate: p, accuracy: 5, time: t0.addingTimeInterval(sample.seconds)))
        }
        if mode == "live" {
            live = LiveSession(tracker: tracker, plan: plan, route: route)
            routes = [route]
            selectedID = route.id
            phase = .live
            userLocation = tracker.points.last?.coordinate
            if let c = userLocation { camera = CameraRequest(kind: .center(c, meters: 900)) }
        } else {
            let activity = Activity(date: t0, sport: .run, duration: tracker.elapsed(at: Date()).rounded(), distance: tracker.distance.rounded(),
                                    targetSpeedKmh: plan.speedKmh, splitKm: 1, splits: tracker.splits, points: tracker.points, route: route.coords)
            showSummary(activity)
        }
    }
}

extension UTType {
    static var gpx: UTType { UTType(filenameExtension: "gpx", conformingTo: .xml) ?? .xml }
}

/// Fichier GPX partageable (écrit seulement au moment du partage).
struct GPXDocument: Transferable {
    var filename: String
    var content: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .gpx) { doc in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(doc.filename)
            try doc.content.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}
