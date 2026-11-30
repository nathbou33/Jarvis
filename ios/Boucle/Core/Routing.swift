import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum RouteType: String, Codable, CaseIterable, Identifiable, Sendable {
    case loop, outAndBack
    public var id: String { rawValue }
    public var label: String { self == .loop ? "Boucle" : "Aller-retour" }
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

    public init(coords: [Coordinate], distance: Double, error: Double, overlap: Double = 0, heading: Double = 0, type: RouteType) {
        self.coords = coords
        self.distance = distance
        self.error = error
        self.overlap = overlap
        self.heading = heading
        self.type = type
    }

    public var directionText: String {
        (type == .loop ? "boucle vers " : "aller-retour vers ") + Geo.compassName(heading)
    }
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
        request.setValue("Boucle/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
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
            let geometry: Geometry
        }
        let code: String
        let message: String?
        let routes: [Route]?
    }

    /// Itinéraire passant par `points`, sous forme de coordonnées.
    public func route(_ profile: RoutingProfile, through points: [Coordinate]) async throws -> [Coordinate] {
        let path = points.map { String(format: "%.6f,%.6f", $0.lng, $0.lat) }.joined(separator: ";")
        guard let base = Self.routers[profile],
              let url = URL(string: base + path + "?overview=full&geometries=geojson&steps=false&alternatives=false") else {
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
                    throw RoutingError("Aucun chemin praticable trouvé depuis ce point de départ. Essaie un départ sur une rue ou un chemin.")
                }
                throw RoutingError("Impossible de calculer l’itinéraire (\(decoded.message ?? decoded.code)).")
            }
            return route.geometry.coordinates.compactMap { $0.count >= 2 ? Coordinate($0[1], $0[0]) : nil }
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

    static func cleanLoop(_ raw: [Coordinate]) -> [Coordinate] {
        let coords = Geo.removeBacktracks(raw)
        if coords.count < 2 || Geo.length(coords) < 0.3 * Geo.length(raw) { return raw }
        return coords
    }

    /// Boucle d'environ `target` mètres : on route à travers des points placés sur un cercle,
    /// puis on ajuste le rayon jusqu'à tomber sur la bonne distance.
    public func loop(start: Coordinate, target: Double, profile: RoutingProfile, bearing: Double,
                     direction: Double, seed: UInt32, onStep: (@Sendable () -> Void)? = nil) async throws -> PlannedRoute {
        let count = target < 2500 ? 3 : 4
        var rng = SeededRandom(seed: seed)
        let jitter = (0..<count).map { _ in 0.82 + rng.next() * 0.36 }
        // périmètre du polygone ≈ 5,9 r, et les rues allongent d'environ 30 %
        var radius = target / 7.6
        var best: PlannedRoute?
        for iteration in 0..<Self.maxIterations {
            // si ça ne converge pas, on tourne un peu le cercle pour changer de rues
            let wobble = iteration >= 2 ? Double(iteration - 1) * 14 * (iteration % 2 == 1 ? 1 : -1) : 0
            let waypoints = Self.loopWaypoints(start: start, radius: radius, bearing: bearing + wobble, jitter: jitter, direction: direction)
            let raw = try await route(profile, through: [start] + waypoints + [start])
            let coords = Self.cleanLoop(raw)
            let d = Geo.length(coords)
            let err = abs(d - target) / target
            if best == nil || err < best!.error {
                best = PlannedRoute(coords: coords, distance: d, error: err, type: .loop)
            }
            onStep?()
            if err <= Self.tolerance || d == 0 { break }
            radius *= max(0.5, min(2, target / d))
        }
        return best!
    }

    // MARK: Aller-retour

    /// On route vers un point lointain dans la direction choisie, on coupe à mi-distance
    /// et on revient par le même chemin.
    public func outAndBack(start: Coordinate, target: Double, profile: RoutingProfile, bearing: Double,
                           onStep: (@Sendable () -> Void)? = nil) async throws -> PlannedRoute {
        let half = target / 2
        var reach = half / 1.1
        var best: PlannedRoute?
        for iteration in 1...Self.maxIterations {
            let end = Geo.destination(start, bearing: bearing, distance: reach)
            let raw = try await route(profile, through: [start, end])
            let len = Geo.length(raw)
            onStep?()
            let longEnough = len >= half * (1 - Self.tolerance / 2)
            if longEnough || iteration == Self.maxIterations {
                let out = len > half ? Geo.slice(raw, length: half) : raw
                let coords = out + out.dropLast().reversed()
                let d = Geo.length(coords)
                let candidate = PlannedRoute(coords: coords, distance: d, error: abs(d - target) / target, type: .outAndBack)
                if best == nil || candidate.error < best!.error { best = candidate }
                if longEnough { break }
            }
            reach *= max(1.2, min(3, half / max(len, 1) * 1.1))
        }
        return best!
    }

    // MARK: Propositions

    /// Plusieurs propositions de parcours dans des directions différentes, les meilleures d'abord.
    public func generate(start: Coordinate, target: Double, profile: RoutingProfile, type: RouteType,
                         count: Int = 3, baseBearing: Double? = nil, seed: UInt32? = nil,
                         onProgress: (@Sendable (Double) -> Void)? = nil) async throws -> [PlannedRoute] {
        let base = baseBearing ?? Double.random(in: 0..<360)
        let seed = seed ?? UInt32.random(in: 0...UInt32.max / 2)
        let progress = ProgressCounter(expected: count * 3, report: onProgress)
        let results = await withTaskGroup(of: Result<PlannedRoute, Error>.self) { group in
            for i in 0..<count {
                let bearing = (base + Double(i) * 360 / Double(count)).truncatingRemainder(dividingBy: 360)
                group.addTask {
                    do {
                        let r = type == .outAndBack
                            ? try await outAndBack(start: start, target: target, profile: profile, bearing: bearing, onStep: progress.step)
                            : try await loop(start: start, target: target, profile: profile, bearing: bearing,
                                             direction: i % 2 == 1 ? 1 : -1, seed: seed &+ UInt32(i) &* 7919, onStep: progress.step)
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
        }
        routes = Self.dedupe(routes)
        routes.sort { Self.score($0) < Self.score($1) }
        // on n'affiche pas un parcours très loin de l'objectif s'il y en a de bons
        if let first = routes.first, first.error <= 0.1 { routes = routes.filter { $0.error <= 0.2 } }
        return routes
    }

    /// Plus c'est bas, mieux c'est : écart à la distance, puis allers-retours déguisés.
    static func score(_ r: PlannedRoute) -> Double {
        r.error + (r.type == .loop ? 0.6 * r.overlap : 0)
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
