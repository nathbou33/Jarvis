import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct ElevationSample: Codable, Equatable, Sendable {
    public var along: Double
    public var ele: Double
}

/// Profil altimétrique d'un parcours.
public struct ElevationProfile: Codable, Equatable, Sendable {
    public var samples: [ElevationSample]
    public var gain: Double
    public var loss: Double
    public var min: Double
    public var max: Double

    /// Lissage sur 3 points puis seuil de 2 m, pour ne pas additionner le bruit
    /// du modèle de terrain (résolution ~90 m).
    public init(raw: [ElevationSample]) {
        let smoothed = raw.indices.map { i -> ElevationSample in
            let a = raw[Swift.max(0, i - 1)].ele, c = raw[Swift.min(raw.count - 1, i + 1)].ele
            return ElevationSample(along: raw[i].along, ele: (a + raw[i].ele + c) / 3)
        }
        var gain = 0.0, loss = 0.0
        var ref = smoothed.first?.ele ?? 0
        var lo = Double.infinity, hi = -Double.infinity
        for s in smoothed {
            lo = Swift.min(lo, s.ele)
            hi = Swift.max(hi, s.ele)
            let diff = s.ele - ref
            if diff >= 2 { gain += diff; ref = s.ele } else if diff <= -2 { loss -= diff; ref = s.ele }
        }
        samples = smoothed
        self.gain = gain.rounded()
        self.loss = loss.rounded()
        self.min = lo
        self.max = hi
    }
}

/// Altitudes via l'API gratuite d'Open-Meteo (modèle Copernicus), jusqu'à 100 points.
public struct ElevationService: Sendable {
    let client: any HTTPClient
    public init(client: any HTTPClient = URLSessionClient()) { self.client = client }

    private struct Response: Decodable { let elevation: [Double] }

    public func profile(for coords: [Coordinate]) async throws -> ElevationProfile {
        let total = Geo.length(coords)
        let n = max(12, min(100, Int((total / 40).rounded(.up))))
        let samples = Geo.resample(coords, count: n)
        let lats = samples.map { String(format: "%.5f", $0.point.lat) }.joined(separator: ",")
        let lngs = samples.map { String(format: "%.5f", $0.point.lng) }.joined(separator: ",")
        guard let url = URL(string: "https://api.open-meteo.com/v1/elevation?latitude=\(lats)&longitude=\(lngs)") else {
            throw RoutingError("Altitude indisponible")
        }
        var attempt = 0
        while true {
            let (data, status) = try await client.get(url)
            if status == 429, attempt < 2 {
                attempt += 1
                try await Task.sleep(nanoseconds: UInt64(1_500_000_000 * attempt))
                continue
            }
            guard status == 200, let decoded = try? JSONDecoder().decode(Response.self, from: data),
                  decoded.elevation.count == samples.count else {
                throw RoutingError("Altitude indisponible (\(status))")
            }
            return ElevationProfile(raw: zip(samples, decoded.elevation).map { ElevationSample(along: $0.along, ele: $1) })
        }
    }
}
