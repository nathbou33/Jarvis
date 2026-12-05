import Foundation
import CoreLocation

/// Points de passage, météo, musique et guidage GPS virage par virage.
extension AppModel {
    // MARK: Points de passage

    static let maxVias = 3

    func addVia(_ point: StartPoint) {
        guard vias.count < Self.maxVias else { show("3 points de passage au maximum."); return }
        vias.append(point)
        addingVia = false
        viaQuery = ""
        viaResults = []
        let index = vias.count - 1
        if point.source == .map {
            let c = point.coordinate
            Task {
                guard let name = await Places.name(for: c), index < vias.count, vias[index].coordinate == c else { return }
                vias[index].label = name
            }
        }
        // la distance doit permettre d'y aller et de revenir
        if let start, let farthest = vias.map({ Geo.distance(start.coordinate, $0.coordinate) }).max(),
           farthest * 2.4 / 1000 > target.distanceKm {
            show("Ce point est loin : le parcours fera sans doute plus de \(Format.distance(target.distanceKm * 1000, digits: 1)).")
        }
        if let start { camera = CameraRequest(kind: .fit([start.coordinate] + vias.map(\.coordinate))) }
    }

    func removeVia(at index: Int) {
        guard vias.indices.contains(index) else { return }
        vias.remove(at: index)
    }

    func searchVia() async {
        let q = viaQuery.trimmingCharacters(in: .whitespaces)
        guard q.count >= 3 else { viaResults = []; return }
        let hits = await Places.search(q, near: start?.coordinate ?? userLocation)
        if q == viaQuery.trimmingCharacters(in: .whitespaces) { viaResults = hits }
    }

    func chooseVia(_ hit: PlaceHit) {
        let city = hit.subtitle.components(separatedBy: " · ").dropFirst().first
        addVia(StartPoint(coordinate: hit.coordinate, label: [hit.title, city].compactMap { $0 }.joined(separator: ", "), source: .search))
    }

    /// Rues des sorties passées, pour proposer des parcours inédits.
    var familiarGrid: Novelty.Grid? {
        guard !activities.isEmpty else { return nil }
        return Novelty.Grid(tracks: activities.prefix(60).map { $0.points.map(\.coordinate) })
    }

    func setExplore(_ on: Bool) {
        settings.explore = on
        saveSettings()
    }

    // MARK: Météo

    /// Météo au départ, rafraîchie si on a bougé de plus de 3 km ou après 20 minutes.
    func refreshWeather() {
        guard let start else { return }
        if let last = weatherAt, Geo.distance(last.0, start.coordinate) < 3000, Date().timeIntervalSince(last.1) < 1200 { return }
        weatherAt = (start.coordinate, Date())
        let c = start.coordinate
        Task {
            if let w = try? await weatherService.current(at: c) { weather = w }
        }
    }

    var weatherAdvice: String? { weather?.advice(duration: target.durationSec) }

    // MARK: Musique

    func setMusic(app: MusicApp?, playlist: String, autoStart: Bool) {
        settings.musicApp = app ?? MusicApp.detect(playlist)
        settings.playlistURL = playlist.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.autoMusic = autoStart
        saveSettings()
    }

    var musicSummary: String {
        guard let app = settings.musicApp else { return "Aucune appli choisie" }
        return settings.playlistURL.isEmpty ? app.label : "\(app.label) · ma playlist"
    }

    func launchMusic() {
        guard settings.musicApp != nil || !settings.playlistURL.isEmpty else {
            show("Choisis ton appli de musique dans l’onglet Carte (rubrique Musique).")
            return
        }
        MusicLauncher.launch(app: settings.musicApp, playlist: settings.playlistURL)
    }

    // MARK: Guidage

    var guidanceEnabled: Bool {
        get { settings.guidance }
        set {
            settings.guidance = newValue
            saveSettings()
        }
    }

    /// Prochaine instruction et distance pour y arriver.
    var nextManeuver: (maneuver: Maneuver, distance: Double)? {
        guard let live, settings.guidance else { return nil }
        let along = live.tracker.along
        guard let m = Navigation.next(live.maneuvers, after: along) else { return nil }
        return (m, max(0, m.along - along))
    }

    /// L'instruction suivante, si elle arrive juste après la prochaine (« Puis… »).
    var thenManeuver: Maneuver? {
        guard let live, let next = nextManeuver?.maneuver,
              let after = live.maneuvers.first(where: { $0.along > next.along + 1 }),
              after.along - next.along < 150, after.kind != .arrive else { return nil }
        return after
    }

    /// Temps pour finir le parcours (s), à l'allure du moment (ou celle visée au début).
    func timeRemaining(_ s: LiveStats) -> Double? {
        guard let remaining = s.remaining, let live else { return nil }
        let speed = s.averageSpeed > 0.5 ? s.averageSpeed : live.plan.speedKmh / 3.6
        return remaining / speed
    }

    /// Annonces vocales à l'approche d'un virage, recalcul si on s'est écarté.
    func guide(_ session: inout LiveSession, at position: Coordinate) {
        guard settings.guidance else { return }
        let bike = session.plan.sport == .bike
        let far = bike ? 300.0 : 150.0
        let near = bike ? 50.0 : 25.0
        let along = session.tracker.along
        if let m = Navigation.next(session.maneuvers, after: along), m.kind != .arrive {
            let d = m.along - along
            let stage = session.announced[m.id] ?? 0
            // nouvelle instruction loin devant : on annonce la ligne droite, comme un GPS
            if session.lastNextID != m.id {
                session.lastNextID = m.id
                if d > (bike ? 1500 : 700), along > 40, stage == 0 {
                    speaker.say("Continue tout droit pendant \(Navigation.spokenDistance(d)).", interrupt: false)
                }
            }
            if d <= near, stage < 2 {
                session.announced[m.id] = 2
                var text = m.instruction
                if let then = session.maneuvers.first(where: { $0.along > m.along + 1 }), then.kind != .arrive,
                   then.along - m.along < (bike ? 120 : 60) {
                    text += ", puis " + then.action.prefix(1).lowercased() + then.action.dropFirst()
                }
                speaker.say(text + ".")
                turnPulse += 1
            } else if d <= far, d > near * 1.8, stage < 1 {
                session.announced[m.id] = 1
                let action = m.instruction.prefix(1).lowercased() + m.instruction.dropFirst()
                speaker.say("Dans \(Navigation.spokenDistance(d)), \(action).")
            }
        }
        // écarté du parcours pendant 3 positions : on recalcule
        session.offCount = session.tracker.isOffRoute ? session.offCount + 1 : 0
        if session.offCount >= 3, !session.rerouting, Date().timeIntervalSince(session.lastReroute) > 25 {
            session.rerouting = true
            session.lastReroute = Date()
            speaker.say("Recalcul de l’itinéraire.")
            reroute(from: position)
        }
    }

    private func reroute(from position: Coordinate) {
        guard let session = live else { return }
        let route = session.route
        let along = session.tracker.along
        let profile = session.plan.sport.profile
        Task {
            let updated = try? await generator.reroute(from: position, onto: route, along: along, profile: profile)
            guard var s = live else { return }
            s.rerouting = false
            if let updated {
                apply(updated, to: &s)
            } else {
                show("Recalcul impossible pour le moment : reviens vers le tracé.", error: true)
            }
            live = s
            updatePose(nil)
            persistLive(force: true)
            refreshLiveActivity(force: true)
        }
    }

    /// Rentrer au départ au plus court, depuis la position actuelle.
    func returnHome() {
        guard let session = live, let position = userLocation ?? session.tracker.points.last?.coordinate,
              let home = session.route.coords.first ?? start?.coordinate else { return }
        let profile = session.plan.sport.profile
        live?.rerouting = true
        Task {
            do {
                let route = try await generator.returnHome(from: position, to: home, profile: profile)
                guard var s = live else { return }
                s.rerouting = false
                s.returningHome = true
                apply(route, to: &s)
                live = s
                updatePose(nil)
                persistLive(force: true)
                refreshLiveActivity(force: true)
                speaker.say("Retour au départ : \(spoken(route.distance)).")
                show("Retour au départ : \(Format.distance(route.distance, digits: 1)).")
            } catch {
                live?.rerouting = false
                show(error.localizedDescription, error: true)
            }
        }
    }

    private func apply(_ route: PlannedRoute, to s: inout LiveSession) {
        s.route = route
        s.routeCum = Geo.cumulative(route.coords)
        s.lastNextID = -1
        s.tracker.replaceRoute(route.coords)
        s.maneuvers = route.guidance
        s.announced = [:]
        s.offCount = 0
        s.offAlerted = false
        routes = [route]
        selectedID = route.id
    }

    // MARK: Écran verrouillé

    /// État affiché sur l'écran verrouillé et dans la Dynamic Island.
    func liveActivityState(at date: Date = Date()) -> LoopNavAttributes.ContentState? {
        guard let live else { return nil }
        let s = live.tracker.stats(at: date)
        let next = settings.guidance ? Navigation.next(live.maneuvers, after: live.tracker.along) : nil
        let left = timeRemaining(s)
        let instruction: String
        if let next, next.kind != .arrive { instruction = next.instruction }
        else if live.returningHome { instruction = "Retour au départ" }
        else { instruction = "Suis le tracé" }
        return LoopNavAttributes.ContentState(
            instruction: instruction,
            symbol: next.map { $0.kind == .arrive ? "flag.checkered" : $0.symbol } ?? "figure.run",
            turnDistance: next.map { Navigation.shortDistance(max(0, $0.along - live.tracker.along)) } ?? "",
            remaining: s.remaining.map { Format.distance($0, digits: 1) } ?? Format.distance(s.distance, digits: 2),
            arrival: left.map { date.addingTimeInterval($0).formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR"))) } ?? "–",
            timerStart: date.addingTimeInterval(-s.elapsed),
            paused: live.tracker.isPaused,
            elapsed: Format.clock(s.elapsed),
            progress: s.progress ?? 0
        )
    }

    func refreshLiveActivity(force: Bool = false) {
        guard !isDemo, let state = liveActivityState() else { return }
        liveActivity.update(state, force: force)
    }
}
