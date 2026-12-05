import SwiftUI
import CoreLocation
import UniformTypeIdentifiers
import CoreTransferable

enum AppTab: Hashable {
    case map, coach, activities, progress
}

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

struct LiveSession {
    var tracker: Tracker
    var plan: Plan
    var route: PlannedRoute
    var offAlerted = false
    var finishAlerted = false
    var lastPersist = Date.distantPast
    var lastFix: Date?
    var gpsWarnedAt = Date.distantPast
    // Guidage GPS
    var maneuvers: [Maneuver] = []
    /// Annonces déjà faites pour chaque instruction : 1 = « dans 100 m », 2 = « maintenant ».
    var announced: [Int: Int] = [:]
    var offCount = 0
    var rerouting = false
    var lastReroute = Date.distantPast
    var returningHome = false
    /// Distances cumulées du parcours suivi (recalculées à chaque changement de tracé).
    var routeCum: [Double] = []
    /// Dernière instruction devenue « la prochaine » (pour annoncer les longues lignes droites).
    var lastNextID = -1
    // Séance guidée
    var workout: Workout?
    var trainingRef: UUID?
    var stepIndex = -1
    var lastCueAt = 0.0
    var workoutDone = false
    // Sécurité : immobile depuis longtemps
    var stillWarned = false
}

/// Position affichée pendant la navigation (calée sur le tracé) et sens de la marche.
struct NavPose: Equatable {
    var coordinate: Coordinate
    /// Cap (°), 0 = nord.
    var heading: Double
}

/// Séance choisie dans l'onglet Coach, en attente de son parcours.
struct PendingWorkout: Equatable {
    var workout: Workout
    /// Séance du plan (nil pour une séance à la carte).
    var ref: UUID?
}

enum PickTarget: Equatable { case start, via }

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

/// Tout l'état de l'application. Les vues affichent et appellent ses actions ;
/// les actions sont réparties dans les extensions `AppModel+…`.
@MainActor
@Observable
final class AppModel {
    // MARK: Données sauvegardées
    var settings: Settings
    var savedRoutes: [SavedRoute]
    /// Les plus récentes d'abord.
    var activities: [Activity]
    var gear: [Gear]

    // MARK: Navigation
    var tab: AppTab = .map
    var activityPath: [UUID] = []
    var panelHeight: PanelHeight = .tall

    // MARK: Objectif
    var sport: Sport
    var routeType: RouteType
    var goalMode: GoalMode
    var target: Target
    /// Valeur en cours de saisie au clavier.
    var editing: TargetField?
    var editText = ""

    // MARK: Départ et points de passage
    var start: StartPoint?
    /// Points par lesquels le parcours doit passer (3 au plus).
    var vias: [StartPoint] = []
    var pickTarget: PickTarget = .start
    var addingVia = false
    var viaQuery = ""
    var viaResults: [PlaceHit] = []
    var weather: Weather?
    var weatherAt: (Coordinate, Date)?
    var userLocation: Coordinate?
    var locating = false
    var showStartOptions = false
    var pickingOnMap = false
    var searchQuery = ""
    var searchResults: [PlaceHit] = []

    // MARK: Propositions
    var phase: Phase = .plan
    var plan: Plan?
    var routes: [PlannedRoute] = []
    var elevations: [UUID: ElevationState] = [:]
    var selectedID: UUID?
    var savedIDs: Set<UUID> = []
    var resultsTitle = ""
    var viewingSaved = false
    var generating = false
    var progress = 0.0
    var generation: Task<Void, Never>?

    // MARK: Carte
    var camera: CameraRequest?
    var hoverAlong: Double?
    var metersPerPoint = 10.0
    /// Part de la carte couverte par le panneau du bas (pour cadrer les parcours au-dessus).
    var sheetFraction = 0.6

    // MARK: Activité
    var live: LiveSession?
    var pendingResume: LiveSnapshot?
    var summary: Activity?
    var summaryRecords: [RecordImprovement] = []
    var summaryBadges: [Badge] = []
    var banner: Banner?
    var splitCount = 0
    /// Ce qu'on a retenu de la sortie qui vient de se terminer.
    var summaryNewStreets: Double?
    var summaryWorkout: String?

    // MARK: Navigation GPS
    var navPose: NavPose?
    /// Panneau du bas déplié pendant la sortie.
    var navExpanded = false
    /// Incrémentés pour faire vibrer le téléphone (virage, nouvelle étape de séance).
    var turnPulse = 0
    var stepPulse = 0

    // MARK: Coach
    var training: TrainingPlan?
    var pendingWorkout: PendingWorkout?

    /// Mode démo : rien n'est enregistré sur le téléphone.
    var isDemo = false
    /// Mode démo : carte de nuit forcée.
    var demoNight = false

    let location = LocationService()
    let speaker = Speaker()
    let store = Store()
    let generator = RouteGenerator()
    let elevationService = ElevationService()
    let weatherService = WeatherService()
    let liveActivity = LiveActivityController()

    init() {
        let disk = Store()
        let settings = disk.load(.settings, as: Settings.self) ?? Settings()
        self.settings = settings
        savedRoutes = disk.load(.routes, as: [SavedRoute].self) ?? []
        var loaded = disk.load(.activities, as: [Activity].self) ?? []
        gear = disk.load(.gear, as: [Gear].self) ?? []
        training = disk.load(.training, as: TrainingPlan.self)
        sport = settings.sport
        routeType = settings.routeType
        goalMode = settings.goalMode
        var t = Target(distanceKm: settings.distanceKm > 0 ? settings.distanceKm : 5, speedKmh: settings.speed(for: settings.sport))
        t.durationSec = max(300, settings.durationMin * 60)
        t.setMode(settings.goalMode)
        target = t
        speaker.isEnabled = settings.voice
        // anciennes activités : on calcule une fois records et dénivelé
        var changed = false
        for i in loaded.indices where loaded[i].efforts == nil {
            loaded[i].analyze()
            changed = true
        }
        activities = loaded.sorted { $0.date > $1.date }
        if changed { disk.save(activities, to: .activities) }
        pendingResume = disk.load(.live, as: LiveSnapshot.self)
        if let snapshot = pendingResume, let started = snapshot.tracker.startedAt, Date().timeIntervalSince(started) > 12 * 3600 {
            pendingResume = nil // au-delà de 12 h, l'activité est considérée comme abandonnée
            disk.remove(.live)
        }
    }

    /// Au lancement : départ du domicile s'il existe, sinon de la position actuelle.
    func onLaunch() {
        if let demo = UserDefaults.standard.string(forKey: "LoopDemo") {
            Task { await runDemo(demo) }
            return
        }
        if let home = settings.home {
            setStart(StartPoint(coordinate: home, label: "Domicile", source: .home))
        } else {
            useCurrentLocation()
        }
    }

    // MARK: - Messages et sauvegarde

    func show(_ text: String, error: Bool = false) {
        banner = Banner(text: text, isError: error)
    }

    @discardableResult
    func persist<T: Encodable>(_ value: T, to file: Store.File) -> Bool {
        isDemo ? true : store.save(value, to: file)
    }

    func saveSettings() { persist(settings, to: .settings) }

    // MARK: - Départ

    var isStartHome: Bool {
        guard let home = settings.home, let start else { return false }
        return Geo.distance(home, start.coordinate) < 5
    }

    var hasHome: Bool { settings.home != nil }

    func setStart(_ point: StartPoint, fit: Bool = true) {
        start = point
        if fit { fitAroundStart() }
        refreshWeather()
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
        saveSettings()
        self.start = StartPoint(coordinate: start.coordinate, label: "Domicile", source: .home)
        show("Domicile enregistré : tes prochains parcours partiront d’ici.")
    }

    func beginPicking(_ target: PickTarget = .start) {
        pickTarget = target
        pickingOnMap = true
        showStartOptions = false
        addingVia = false
    }

    func cancelPicking() { pickingOnMap = false }

    func pickOnMap(_ coordinate: Coordinate) {
        guard pickingOnMap else { return }
        pickingOnMap = false
        if pickTarget == .via {
            addVia(StartPoint(coordinate: coordinate, label: "Point sur la carte", source: .map))
        } else {
            setStart(StartPoint(coordinate: coordinate, label: "Point sur la carte", source: .map), fit: false)
        }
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
        let city = hit.subtitle.components(separatedBy: " · ").dropFirst().first
        setStart(StartPoint(coordinate: hit.coordinate, label: [hit.title, city].compactMap { $0 }.joined(separator: ", "), source: .search))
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

    func fitAroundStart() {
        guard let start else { return }
        let size = max(1200, (target.distanceKm.isFinite ? target.distanceKm : 5) * 1000 / 1.9)
        camera = CameraRequest(kind: .center(start.coordinate, meters: size))
    }

    // MARK: - Génération

    func generate() {
        editing = nil
        guard let start else {
            show("Choisis d’abord un point de départ.", error: true)
            showStartOptions = true
            return
        }
        guard target.isComplete else { show("Objectif incomplet.", error: true); return }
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
                    via: vias.map(\.coordinate), familiar: familiarGrid, explore: settings.explore && !activities.isEmpty,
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

    func showRoutes(_ list: [PlannedRoute], title: String, saved: Bool) {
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
        summaryRecords = []
        summaryBadges = []
        summaryNewStreets = nil
        summaryWorkout = nil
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

    func loadElevations() {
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

    func elevation(of route: PlannedRoute) -> ElevationState { elevations[route.id] ?? .loading }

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

    var trackCoordinates: [Coordinate] {
        if let live { return live.tracker.points.map(\.coordinate) }
        if phase == .summary, let summary { return summary.points.map(\.coordinate) }
        return []
    }

    // MARK: - Enregistrer / exporter un parcours

    func routeName(_ route: PlannedRoute) -> String {
        "\((plan?.sport ?? sport).label) \(Format.distance(route.distance, digits: 1)) vers \(Geo.compassName(route.heading))"
    }

    func isSaved(_ route: PlannedRoute) -> Bool { savedIDs.contains(route.id) }

    func saveSelected() {
        guard let route = selectedRoute, let plan else { return }
        guard !isSaved(route) else { show("Ce parcours est déjà dans tes parcours enregistrés."); return }
        var elevation: ElevationProfile?
        if case .loaded(let e) = self.elevation(of: route) { elevation = e }
        let item = SavedRoute(
            name: routeName(route), sport: plan.sport, type: route.type, speedKmh: plan.speedKmh,
            distance: route.distance, heading: route.heading, coords: Geo.simplify(route.coords, tolerance: 1.5),
            elevation: elevation
        )
        savedRoutes.insert(item, at: 0)
        persist(savedRoutes, to: .routes)
        savedIDs.insert(route.id)
        show("Parcours enregistré (onglet Activités › Parcours).")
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
