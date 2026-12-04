import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum RouteType: String, Codable, CaseIterable, Identifiable, Sendable {
    case loop, outAndBack
    public var id: String { rawValue }
    public var label: String { self == .loop ? "Boucle" : "Aller-retour" }
}

/// Une étape renvoyée par le serveur d'itinéraires (virage, rond-point…), avec le nom de la rue.
public struct RouteStep: Codable, Equatable, Sendable {
    public var location: Coordinate
    /// turn, new name, roundabout, rotary, fork, end of road, depart, arrive…
    public var type: String
    /// left, right, slight left, sharp right, straight, uturn…
    public var modifier: String?
    public var name: String
    /// Numéro de sortie d'un rond-point.
    public var exit: Int?

    public init(location: Coordinate, type: String, modifier: String? = nil, name: String = "", exit: Int? = nil) {
        self.location = location
        self.type = type
        self.modifier = modifier
        self.name = name
        self.exit = exit
    }
}

/// Itinéraire brut : le tracé et ses étapes.
public struct RoutedPath: Sendable {
    public var coords: [Coordinate]
    public var steps: [RouteStep]
}

/// Un parcours proposé.
public struct PlannedRoute: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var coords: [Coordinate]
    public var distance: Double
    /// Écart relatif à la distance visée.
    public var error: Double
    /// Part du tracé faite deux fois.
    public var overlap: Double
    /// Direction générale (cap vers le point le plus éloigné du départ).
    public var heading: Double
    public var type: RouteType
    /// Étapes du serveur (noms de rues) et instructions de guidage. Optionnelles :
    /// les anciennes sauvegardes n'en ont pas.
    public var steps: [RouteStep]?
    public var maneuvers: [Maneuver]?
    /// Part du tracé (0…1) sur des rues déjà empruntées lors des sorties passées.
    public var familiarity: Double?
    /// Points de passage imposés.
    public var via: [Coordinate]?

    public init(coords: [Coordinate], distance: Double, error: Double, overlap: Double = 0, heading: Double = 0, type: RouteType,
                steps: [RouteStep]? = nil, via: [Coordinate]? = nil) {
        self.coords = coords
        self.distance = distance
        self.error = error
        self.overlap = overlap
        self.heading = heading
        self.type = type
        self.steps = steps
        self.via = via
    }

    public var directionText: String {
        (type == .loop ? "boucle vers " : "aller-retour vers ") + Geo.compassName(heading)
    }

    /// Instructions de guidage (calculées si absentes).
    public var guidance: [Maneuver] { maneuvers ?? Navigation.maneuvers(for: coords, steps: steps ?? [], type: type) }
}

public struct RoutingError: LocalizedError, Equatable, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Accès HTTP minimal (remplaçable dans les tests).
public protocol HTTPClient: Sendable {
    func get(_ url: URL) async throws -> (Data, Int)
}

public struct URLSessionClient: HTTPClient {
    public var timeout: TimeInterval = 15
    public init(timeout: TimeInterval = 15) { self.timeout = timeout }

    public func get(_ url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("Loop/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// Générateur pseudo-aléatoire reproductible (mulberry32).
struct SeededRandom {
    private var state: UInt32
    init(seed: UInt32) { state = seed }
    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }
}

/// Génère automatiquement des parcours autour d'un point de départ grâce aux serveurs
/// OSRM publics de FOSSGIS (ceux d'openstreetmap.org), sans clé d'API.
public struct RouteGenerator: Sendable {
    public static let routers: [RoutingProfile: String] = [
        .foot: "https://routing.openstreetmap.de/routed-foot/route/v1/driving/",
        .bike: "https://routing.openstreetmap.de/routed-bike/route/v1/driving/",
    ]
    static let tolerance = 0.04
    static let maxIterations = 5

    let client: any HTTPClient

    public init(client: any HTTPClient = URLSessionClient()) {
        self.client = client
    }

    // MARK: Itinéraire simple

    private struct OSRMResponse: Decodable {
        struct Route: Decodable {
            struct Geometry: Decodable { let coordinates: [[Double]] }
            struct Leg: Decodable {
                struct Step: Decodable {
                    struct Maneuver: Decodable {
                        let location: [Double]
                        let type: String
                        let modifier: String?
                        let exit: Int?
                    }
                    let name: String?
                    let maneuver: Maneuver
                }
                let steps: [Step]?
            }
            let geometry: Geometry
            let legs: [Leg]?
        }
        let code: String
        let message: String?
        let routes: [Route]?
    }

    /// Itinéraire passant par `points`, sous forme de coordonnées.
    public func route(_ profile: RoutingProfile, through points: [Coordinate]) async throws -> [Coordinate] {
        try await routeDetailed(profile, through: points).coords
    }

    /// Itinéraire passant par `points`, avec les étapes (virages et noms de rues).
    public func routeDetailed(_ profile: RoutingProfile, through points: [Coordinate]) async throws -> RoutedPath {
        let path = points.map { String(format: "%.6f,%.6f", $0.lng, $0.lat) }.joined(separator: ";")
        guard let base = Self.routers[profile],
              let url = URL(string: base + path + "?overview=full&geometries=geojson&steps=true&alternatives=false") else {
            throw RoutingError("Profil d’itinéraire inconnu.")
        }
        var attempt = 0
        while true {
            try Task.checkCancellation()
            let data: Data, status: Int
            do {
                (data, status) = try await client.get(url)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if attempt < 1 { attempt += 1; try await Task.sleep(nanoseconds: 600_000_000); continue }
                throw RoutingError("Pas de connexion au serveur d’itinéraires. Vérifie ta connexion internet.")
            }
            if status == 429 || status >= 500 {
                if attempt < 2 { attempt += 1; try await Task.sleep(nanoseconds: UInt64(800_000_000 * attempt)); continue }
                throw RoutingError(status == 429
                    ? "Le serveur d’itinéraires est très sollicité. Réessaie dans quelques secondes."
                    : "Le serveur d’itinéraires ne répond pas (\(status)).")
            }
            guard let decoded = try? JSONDecoder().decode(OSRMResponse.self, from: data) else {
                throw RoutingError("Réponse inattendue du serveur d’itinéraires (\(status)).")
            }
            guard decoded.code == "Ok", let route = decoded.routes?.first else {
                if decoded.code == "NoRoute" || decoded.code == "NoSegment" {
                    throw RoutingError("Aucun chemin praticable trouvé depuis ce point. Essaie un point sur une rue ou un chemin.")
                }
                throw RoutingError("Impossible de calculer l’itinéraire (\(decoded.message ?? decoded.code)).")
            }
            let coords = route.geometry.coordinates.compactMap { $0.count >= 2 ? Coordinate($0[1], $0[0]) : nil }
            let steps: [RouteStep] = (route.legs ?? []).flatMap { leg in
                (leg.steps ?? []).compactMap { s in
                    guard s.maneuver.location.count >= 2 else { return nil }
                    return RouteStep(location: Coordinate(s.maneuver.location[1], s.maneuver.location[0]),
                                     type: s.maneuver.type, modifier: s.maneuver.modifier, name: s.name ?? "", exit: s.maneuver.exit)
                }
            }
            return RoutedPath(coords: coords, steps: steps)
        }
    }

    // MARK: Boucle

    /// Points de passage sur un cercle passant par le départ, centré dans la direction `bearing`.
    static func loopWaypoints(start: Coordinate, radius: Double, bearing: Double, jitter: [Double], direction: Double) -> [Coordinate] {
        let center = Geo.destination(start, bearing: bearing, distance: radius)
        let back = (bearing + 180).truncatingRemainder(dividingBy: 360)
        let count = jitter.count
        return (1...count).map { k in
            let angle = back + direction * Double(k) * 360 / Double(count + 1)
            return Geo.destination(center, bearing: angle, distance: radius * jitter[k - 1])
        }
    }

    /// Insère les points de passage imposés dans la ronde des points du cercle, dans l'ordre de
    /// passage, en retirant les points du cercle trop proches d'eux.
    static func mergeVia(_ via: [Coordinate], into waypoints: [Coordinate], start: Coordinate, center: Coordinate, direction: Double) -> [Coordinate] {
        guard !via.isEmpty else { return waypoints }
        let startAngle = Geo.bearing(center, start)
        func progress(_ p: Coordinate) -> Double {
            let a = Geo.bearing(center, p) - startAngle
            let n = ((a * direction).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            return n == 0 ? 360 : n
        }
        let gap = 360 / Double(waypoints.count + 1) * 0.6
        let viaAngles = via.map(progress)
        let kept = waypoints.filter { w in
            let pw = progress(w)
            return !viaAngles.contains { abs($0 - pw) < gap }
        }
        return (kept + via).sorted { progress($0) < progress($1) }
    }

    static func cleanLoop(_ raw: [Coordinate]) -> [Coordinate] {
        let coords = Geo.removeBacktracks(raw)
        if coords.count < 2 || Geo.length(coords) < 0.3 * Geo.length(raw) { return raw }
        return coords
    }

    /// Boucle d'environ `target` mètres : on route à travers des points placés sur un cercle
    /// (et les points de passage imposés), puis on ajuste le rayon jusqu'à la bonne distance.
    public func loop(start: Coordinate, target: Double, profile: RoutingProfile, bearing: Double,
                     direction: Double, seed: UInt32, via: [Coordinate] = [],
                     onStep: (@Sendable () -> Void)? = nil) async throws -> PlannedRoute {
        let count = target < 2500 ? 3 : 4
        var rng = SeededRandom(seed: seed)
        let jitter = (0..<count).map { _ in 0.82 + rng.next() * 0.36 }
        // périmètre du polygone ≈ 5,9 r, et les rues allongent d'environ 30 %
        let farthestVia = via.map { Geo.distance(start, $0) }.max() ?? 0
        var radius = max(target / 7.6, farthestVia * 0.55)
        var best: PlannedRoute?
        for iteration in 0..<Self.maxIterations {
            // si ça ne converge pas, on tourne un peu le cercle pour changer de rues
            let wobble = iteration >= 2 ? Double(iteration - 1) * 14 * (iteration % 2 == 1 ? 1 : -1) : 0
            let b = bearing + wobble
            let circle = Self.loopWaypoints(start: start, radius: radius, bearing: b, jitter: jitter, direction: direction)
            let waypoints = Self.mergeVia(via, into: circle, start: start,
                                          center: Geo.destination(start, bearing: b, distance: radius), direction: direction)
            let raw = try await routeDetailed(profile, through: [start] + waypoints + [start])
            let coords = Self.cleanLoop(raw.coords)
            let d = Geo.length(coords)
            let err = abs(d - target) / target
            if best == nil || err < best!.error {
                best = PlannedRoute(coords: coords, distance: d, error: err, type: .loop, steps: raw.steps, via: via.isEmpty ? nil : via)
            }
            onStep?()
            if err <= Self.tolerance || d == 0 { break }
            radius *= max(0.5, min(2, target / d))
        }
        return best!
    }

    // MARK: Aller-retour

    /// On route vers un point lointain dans la direction choisie (en passant par les points
    /// imposés), on coupe à mi-distance et on revient par le même chemin.
    public func outAndBack(start: Coordinate, target: Double, profile: RoutingProfile, bearing: Double,
                           via: [Coordinate] = [], onStep: (@Sendable () -> Void)? = nil) async throws -> PlannedRoute {
        let half = target / 2
        func make(_ out: RoutedPath) -> PlannedRoute {
            let coords = out.coords + out.coords.dropLast().reversed()
            let d = Geo.length(coords)
            return PlannedRoute(coords: coords, distance: d, error: abs(d - target) / target, type: .outAndBack,
                                steps: out.steps, via: via.isEmpty ? nil : via)
        }
        // Les points imposés sont déjà au-delà de la mi-distance : aller jusqu'au dernier et revenir.
        var heading = bearing
        if let last = via.last {
            let toVia = try await routeDetailed(profile, through: [start] + via)
            onStep?()
            if Geo.length(toVia.coords) >= half { return make(toVia) }
            heading = Geo.bearing(start, last)
        }
        var reach = half / 1.1
        var best: PlannedRoute?
        for iteration in 1...Self.maxIterations {
            let end = Geo.destination(via.last ?? start, bearing: heading,
                                      distance: max(200, reach - (via.last.map { Geo.distance(start, $0) } ?? 0)))
            let raw = try await routeDetailed(profile, through: [start] + via + [end])
            let len = Geo.length(raw.coords)
            onStep?()
            let longEnough = len >= half * (1 - Self.tolerance / 2)
            if longEnough || iteration == Self.maxIterations {
                let out = len > half ? Geo.slice(raw.coords, length: half) : raw.coords
                let candidate = make(RoutedPath(coords: out, steps: raw.steps))
                if best == nil || candidate.error < best!.error { best = candidate }
                if longEnough { break }
            }
            reach *= max(1.2, min(3, half / max(len, 1) * 1.1))
        }
        return best!
    }

    // MARK: Propositions

    /// Plusieurs propositions de parcours dans des directions différentes, les meilleures d'abord.
    /// `via` : points de passage imposés. `familiar` : rues déjà empruntées ; si `explore` est vrai,
    /// on privilégie les parcours qui en sortent.
    public func generate(start: Coordinate, target: Double, profile: RoutingProfile, type: RouteType,
                         count: Int = 3, baseBearing: Double? = nil, seed: UInt32? = nil,
                         via: [Coordinate] = [], familiar: Novelty.Grid? = nil, explore: Bool = false,
                         onProgress: (@Sendable (Double) -> Void)? = nil) async throws -> [PlannedRoute] {
        // avec des points imposés, on part dans leur direction (± un peu pour varier)
        let viaBearing = via.isEmpty ? nil : Geo.bearing(start, Coordinate(via.map(\.lat).reduce(0, +) / Double(via.count),
                                                                             via.map(\.lng).reduce(0, +) / Double(via.count)))
        let base = viaBearing ?? baseBearing ?? Double.random(in: 0..<360)
        let seed = seed ?? UInt32.random(in: 0...UInt32.max / 2)
        let candidates = explore ? max(count, 5) : count
        let progress = ProgressCounter(expected: candidates * 3, report: onProgress)
        let results = await withTaskGroup(of: Result<PlannedRoute, Error>.self) { group in
            for i in 0..<candidates {
                let bearing: Double
                if viaBearing != nil {
                    bearing = (base + [0, 35, -35, 70, -70][i % 5] + 360).truncatingRemainder(dividingBy: 360)
                } else {
                    bearing = (base + Double(i) * 360 / Double(candidates)).truncatingRemainder(dividingBy: 360)
                }
                group.addTask {
                    do {
                        let r = type == .outAndBack
                            ? try await outAndBack(start: start, target: target, profile: profile, bearing: bearing, via: via, onStep: progress.step)
                            : try await loop(start: start, target: target, profile: profile, bearing: bearing,
                                             direction: i % 2 == 1 ? 1 : -1, seed: seed &+ UInt32(i) &* 7919, via: via, onStep: progress.step)
                        return .success(r)
                    } catch {
                        return .failure(error)
                    }
                }
            }
            var all: [Result<PlannedRoute, Error>] = []
            for await r in group { all.append(r) }
            return all
        }
        try Task.checkCancellation()
        var routes: [PlannedRoute] = []
        var firstError: Error?
        for r in results {
            switch r {
            case .success(let route): routes.append(route)
            case .failure(let error): if firstError == nil { firstError = error }
            }
        }
        guard !routes.isEmpty else { throw firstError ?? RoutingError("Aucun parcours trouvé.") }
        for i in routes.indices {
            routes[i].overlap = Geo.overlapRatio(routes[i].coords)
            var far = start, farD = 0.0
            for p in routes[i].coords {
                let d = Geo.distance(start, p)
                if d > farD { farD = d; far = p }
            }
            routes[i].heading = Geo.bearing(start, far)
            routes[i].maneuvers = Navigation.maneuvers(for: routes[i].coords, steps: routes[i].steps ?? [], type: routes[i].type)
            if let familiar { routes[i].familiarity = familiar.familiarity(of: routes[i].coords) }
        }
        routes = Self.dedupe(routes)
        routes.sort { Self.score($0, explore: explore) < Self.score($1, explore: explore) }
        // on n'affiche pas un parcours très loin de l'objectif s'il y en a de bons
        if let first = routes.first, first.error <= 0.1 { routes = routes.filter { $0.error <= 0.2 } }
        return Array(routes.prefix(count))
    }

    /// Plus c'est bas, mieux c'est : écart à la distance, allers-retours déguisés, rues connues.
    static func score(_ r: PlannedRoute, explore: Bool = false) -> Double {
        r.error + (r.type == .loop ? 0.6 * r.overlap : 0) + (explore ? 0.8 * (r.familiarity ?? 0) : 0)
    }

    /// Écarte les parcours presque identiques (même direction et même longueur).
    static func dedupe(_ list: [PlannedRoute]) -> [PlannedRoute] {
        var out: [PlannedRoute] = []
        for r in list {
            let twin = out.contains { o in
                let dh = abs((o.heading - r.heading + 540).truncatingRemainder(dividingBy: 360) - 180)
                return dh < 20 && abs(o.distance - r.distance) / r.distance < 0.03
            }
            if !twin { out.append(r) }
        }
        return out
    }

    // MARK: En cours de route

    /// Ramène sur le parcours quand on s'en est écarté : itinéraire depuis la position actuelle
    /// jusqu'à un point du parcours un peu plus loin, puis la suite du parcours.
    public func reroute(from position: Coordinate, onto route: PlannedRoute, along: Double, profile: RoutingProfile) async throws -> PlannedRoute {
        let cum = Geo.cumulative(route.coords)
        let total = cum.last ?? 0
        let joinAlong = min(total, along + 300)
        let join = Geo.point(at: joinAlong, on: route.coords, cumulative: cum)
        let leg = try await routeDetailed(profile, through: [position, join])
        let restStart = Geo.index(in: cum, atLeast: joinAlong)
        let rest = restStart < route.coords.count ? Array(route.coords[restStart...]) : []
        var coords = leg.coords
        coords.append(contentsOf: rest)
        let steps = leg.steps + (route.steps ?? [])
        var updated = PlannedRoute(coords: coords, distance: Geo.length(coords), error: 0, heading: route.heading, type: route.type,
                                   steps: steps, via: route.via)
        updated.maneuvers = Navigation.maneuvers(for: coords, steps: steps, type: route.type)
        return updated
    }

    /// Chemin le plus court pour rentrer au point de départ.
    public func returnHome(from position: Coordinate, to start: Coordinate, profile: RoutingProfile) async throws -> PlannedRoute {
        let path = try await routeDetailed(profile, through: [position, start])
        var r = PlannedRoute(coords: path.coords, distance: Geo.length(path.coords), error: 0, type: .outAndBack, steps: path.steps)
        r.heading = Geo.bearing(position, start)
        r.maneuvers = Navigation.maneuvers(for: path.coords, steps: path.steps, type: .outAndBack, uTurns: false)
        return r
    }
}

/// Compte les requêtes terminées pour afficher une progression.
final class ProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var done = 0
    private let expected: Int
    private let report: (@Sendable (Double) -> Void)?

    init(expected: Int, report: (@Sendable (Double) -> Void)?) {
        self.expected = expected
        self.report = report
    }

    var step: @Sendable () -> Void {
        { [self] in
            lock.lock()
            done += 1
            let value = min(0.95, Double(done) / Double(expected))
            lock.unlock()
            report?(value)
        }
    }
}
