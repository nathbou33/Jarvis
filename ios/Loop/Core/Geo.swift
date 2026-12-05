import Foundation

/// Point géographique en degrés décimaux.
public struct Coordinate: Codable, Hashable, Sendable {
    public var lat: Double
    public var lng: Double

    public init(_ lat: Double, _ lng: Double) {
        self.lat = lat
        self.lng = lng
    }
}

/// Projection d'un point sur un tracé.
public struct PathProjection: Sendable {
    /// Distance entre le point et le tracé (m).
    public var distance: Double
    /// Index du segment le plus proche.
    public var index: Int
    /// Abscisse curviligne du point projeté (m depuis le début).
    public var along: Double
    public var point: Coordinate
}

/// Outils de géométrie sur la sphère terrestre. Distances en mètres, caps en degrés.
public enum Geo {
    static let earthRadius = 6_371_008.8

    @inline(__always) static func rad(_ d: Double) -> Double { d * .pi / 180 }
    @inline(__always) static func deg(_ r: Double) -> Double { r * 180 / .pi }

    /// Distance orthodromique (haversine).
    public static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let dLat = rad(b.lat - a.lat)
        let dLng = rad(b.lng - a.lng)
        let s = sin(dLat / 2) * sin(dLat / 2) + cos(rad(a.lat)) * cos(rad(b.lat)) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * earthRadius * asin(min(1, s.squareRoot()))
    }

    /// Point atteint en partant de `p` dans la direction `bearing` sur `distance` mètres.
    public static func destination(_ p: Coordinate, bearing: Double, distance: Double) -> Coordinate {
        let d = distance / earthRadius
        let b = rad(bearing)
        let la1 = rad(p.lat), lo1 = rad(p.lng)
        let la2 = asin(sin(la1) * cos(d) + cos(la1) * sin(d) * cos(b))
        let lo2 = lo1 + atan2(sin(b) * sin(d) * cos(la1), cos(d) - sin(la1) * sin(la2))
        let lng = (deg(lo2) + 540).truncatingRemainder(dividingBy: 360) - 180
        return Coordinate(deg(la2), lng)
    }

    /// Cap initial de `a` vers `b`, dans [0, 360).
    public static func bearing(_ a: Coordinate, _ b: Coordinate) -> Double {
        let la1 = rad(a.lat), la2 = rad(b.lat), dLo = rad(b.lng - a.lng)
        let y = sin(dLo) * cos(la2)
        let x = cos(la1) * sin(la2) - sin(la1) * cos(la2) * cos(dLo)
        return (deg(atan2(y, x)) + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Distances cumulées le long du tracé (même nombre d'éléments que `coords`).
    public static func cumulative(_ coords: [Coordinate]) -> [Double] {
        guard !coords.isEmpty else { return [] }
        var out = [Double](repeating: 0, count: coords.count)
        for i in 1..<coords.count { out[i] = out[i - 1] + distance(coords[i - 1], coords[i]) }
        return out
    }

    public static func length(_ coords: [Coordinate]) -> Double {
        guard coords.count > 1 else { return 0 }
        var total = 0.0
        for i in 1..<coords.count { total += distance(coords[i - 1], coords[i]) }
        return total
    }

    /// Supprime les culs-de-sac : quand le tracé repart exactement par où il est venu,
    /// l'aller et le retour s'annulent. Les vraies boucles sont conservées.
    public static func removeBacktracks(_ coords: [Coordinate], tolerance: Double = 0.5) -> [Coordinate] {
        var stack: [Coordinate] = []
        stack.reserveCapacity(coords.count)
        for p in coords {
            let n = stack.count
            if n > 0, distance(stack[n - 1], p) <= tolerance { continue }
            if n >= 2, distance(stack[n - 2], p) <= tolerance { stack.removeLast(); continue }
            stack.append(p)
        }
        return stack
    }

    /// Part du tracé (0…1) parcourue deux fois, dans un sens ou dans l'autre.
    public static func overlapRatio(_ coords: [Coordinate]) -> Double {
        guard coords.count > 1 else { return 0 }
        func key(_ c: Coordinate) -> String { String(format: "%.5f,%.5f", c.lat, c.lng) }
        var counts: [String: Int] = [:]
        var keys: [String] = []
        var lengths: [Double] = []
        var total = 0.0
        for i in 1..<coords.count {
            let a = key(coords[i - 1]), b = key(coords[i])
            let k = a < b ? a + "|" + b : b + "|" + a
            let len = distance(coords[i - 1], coords[i])
            counts[k, default: 0] += 1
            keys.append(k)
            lengths.append(len)
            total += len
        }
        guard total > 0 else { return 0 }
        var dup = 0.0
        for (i, k) in keys.enumerated() where counts[k, default: 0] > 1 { dup += lengths[i] }
        return dup / total
    }

    /// Point du tracé le plus proche de `p`, en ne regardant que les segments `segments`.
    public static func nearest(on coords: [Coordinate], cumulative cum: [Double], to p: Coordinate, segments: Range<Int>? = nil) -> PathProjection {
        var best = PathProjection(distance: .infinity, index: -1, along: 0, point: coords.first ?? p)
        guard coords.count > 1 else { return best }
        let all = 0..<(coords.count - 1)
        let range = (segments ?? all).clamped(to: all)
        let kx = cos(rad(p.lat)) * 111_320
        let ky = 110_574.0
        for i in range {
            let a = coords[i], b = coords[i + 1]
            let ax = (a.lng - p.lng) * kx, ay = (a.lat - p.lat) * ky
            let bx = (b.lng - p.lng) * kx, by = (b.lat - p.lat) * ky
            let dx = bx - ax, dy = by - ay
            let len2 = dx * dx + dy * dy
            let t = len2 > 0 ? max(0, min(1, -(ax * dx + ay * dy) / len2)) : 0
            let px = ax + t * dx, py = ay + t * dy
            let d = (px * px + py * py).squareRoot()
            if d < best.distance {
                best = PathProjection(
                    distance: d,
                    index: i,
                    along: cum[i] + t * (cum[i + 1] - cum[i]),
                    point: Coordinate(a.lat + t * (b.lat - a.lat), a.lng + t * (b.lng - a.lng))
                )
            }
        }
        return best
    }

    /// Premier index `i` tel que `cum[i] >= value`.
    static func index(in cum: [Double], atLeast value: Double) -> Int {
        var lo = 0, hi = cum.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if cum[mid] < value { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    /// Dernier index `i` tel que `cum[i] <= value`.
    static func index(in cum: [Double], atMost value: Double) -> Int {
        if value <= 0 { return 0 }
        var lo = 0, hi = cum.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if cum[mid] <= value { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// Point situé à `along` mètres du début du tracé.
    public static func point(at along: Double, on coords: [Coordinate], cumulative cum: [Double]) -> Coordinate {
        guard let first = coords.first, let last = coords.last, let total = cum.last else { return Coordinate(0, 0) }
        if along <= 0 { return first }
        if along >= total { return last }
        let i = index(in: cum, atLeast: along)
        let a = coords[i - 1], b = coords[i]
        let seg = cum[i] - cum[i - 1]
        let t = seg > 0 ? (along - cum[i - 1]) / seg : 0
        return Coordinate(a.lat + t * (b.lat - a.lat), a.lng + t * (b.lng - a.lng))
    }

    /// Tronque le tracé à `length` mètres.
    public static func slice(_ coords: [Coordinate], length: Double) -> [Coordinate] {
        let cum = cumulative(coords)
        guard let total = cum.last, length < total else { return coords }
        let i = index(in: cum, atLeast: length)
        var out = Array(coords[0..<i])
        out.append(point(at: length, on: coords, cumulative: cum))
        return out
    }

    /// Portion du tracé entre les abscisses `from` et `to` (m), bouts interpolés compris.
    public static func subpath(_ coords: [Coordinate], cumulative cum: [Double], from: Double, to: Double) -> [Coordinate] {
        guard coords.count > 1, let total = cum.last else { return coords }
        let a = max(0, min(total, from)), b = max(a, min(total, to))
        guard b > a else { return [] }
        var out = [point(at: a, on: coords, cumulative: cum)]
        var i = index(in: cum, atLeast: a)
        if cum[i] <= a { i += 1 }
        while i < coords.count, cum[i] < b {
            out.append(coords[i])
            i += 1
        }
        out.append(point(at: b, on: coords, cumulative: cum))
        return out
    }

    /// `count` points régulièrement espacés le long du tracé, avec leur abscisse.
    public static func resample(_ coords: [Coordinate], count: Int) -> [(along: Double, point: Coordinate)] {
        let cum = cumulative(coords)
        let total = cum.last ?? 0
        return (0..<count).map { k in
            let along = count == 1 ? 0 : total * Double(k) / Double(count - 1)
            return (along, point(at: along, on: coords, cumulative: cum))
        }
    }

    /// Simplification de Douglas-Peucker (tolérance en mètres).
    public static func simplify(_ coords: [Coordinate], tolerance: Double) -> [Coordinate] {
        guard coords.count > 2 else { return coords }
        var keep = [Bool](repeating: false, count: coords.count)
        keep[0] = true
        keep[coords.count - 1] = true
        var stack = [(0, coords.count - 1)]
        while let (first, last) = stack.popLast() {
            guard last > first + 1 else { continue }
            let seg = [coords[first], coords[last]]
            let segCum = [0, distance(coords[first], coords[last])]
            var maxD = 0.0, idx = -1
            for i in (first + 1)..<last {
                let d = nearest(on: seg, cumulative: segCum, to: coords[i]).distance
                if d > maxD { maxD = d; idx = i }
            }
            if maxD > tolerance, idx > 0 {
                keep[idx] = true
                stack.append((first, idx))
                stack.append((idx, last))
            }
        }
        return coords.indices.filter { keep[$0] }.map { coords[$0] }
    }

    /// « le nord-est », « l'ouest »… pour un cap en degrés.
    public static func compassName(_ bearing: Double) -> String {
        let names = ["le nord", "le nord-est", "l’est", "le sud-est", "le sud", "le sud-ouest", "l’ouest", "le nord-ouest"]
        let normalized = (bearing.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return names[Int((normalized / 45).rounded()) % 8]
    }

    /// Rectangle englobant (sud-ouest, nord-est).
    public static func bounds(_ coords: [Coordinate]) -> (southWest: Coordinate, northEast: Coordinate)? {
        guard let first = coords.first else { return nil }
        var minLat = first.lat, maxLat = first.lat, minLng = first.lng, maxLng = first.lng
        for c in coords {
            minLat = min(minLat, c.lat); maxLat = max(maxLat, c.lat)
            minLng = min(minLng, c.lng); maxLng = max(maxLng, c.lng)
        }
        return (Coordinate(minLat, minLng), Coordinate(maxLat, maxLng))
    }
}
