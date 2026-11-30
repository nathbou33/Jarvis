import Foundation

/// Export GPX : parcours prévu (montres, Komoot…) ou activité horodatée (import Strava).
public enum GPX {
    static func escape(_ s: String) -> String {
        var out = ""
        for c in s {
            switch c {
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "&": out += "&amp;"
            case "'": out += "&apos;"
            case "\"": out += "&quot;"
            default: out.append(c)
            }
        }
        return out
    }

    static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func header(_ name: String, time: Date? = nil) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="Boucle" xmlns="http://www.topografix.com/GPX/1/1" \
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" \
        xsi:schemaLocation="http://www.topografix.com/GPX/1/1 http://www.topografix.com/GPX/1/1/gpx.xsd">
          <metadata><name>\(escape(name))</name>\(time.map { "<time>\(isoFormatter.string(from: $0))</time>" } ?? "")</metadata>

        """
    }

    public static func route(name: String, coords: [Coordinate]) -> String {
        let pts = coords.map { String(format: "      <trkpt lat=\"%.6f\" lon=\"%.6f\"></trkpt>", $0.lat, $0.lng) }
        return header(name) + "  <trk>\n    <name>\(escape(name))</name>\n    <trkseg>\n" +
            pts.joined(separator: "\n") + "\n    </trkseg>\n  </trk>\n</gpx>\n"
    }

    public static func activity(name: String, points: [TrackPoint], type: String) -> String {
        let pts = points.map { p -> String in
            let ele = p.ele.map { String(format: "<ele>%.1f</ele>", $0) } ?? ""
            return String(format: "      <trkpt lat=\"%.6f\" lon=\"%.6f\">", p.lat, p.lng) + ele +
                "<time>\(isoFormatter.string(from: p.time))</time></trkpt>"
        }
        return header(name, time: points.first?.time) +
            "  <trk>\n    <name>\(escape(name))</name>\n    <type>\(escape(type))</type>\n    <trkseg>\n" +
            pts.joined(separator: "\n") + "\n    </trkseg>\n  </trk>\n</gpx>\n"
    }

    /// Nom de fichier sans accents ni caractères gênants.
    public static func filename(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        var out = ""
        var lastDash = false
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) && scalar.isASCII {
                out.unicodeScalars.append(scalar)
                lastDash = false
            } else if !lastDash && !out.isEmpty {
                out += "-"
                lastDash = true
            }
        }
        if out.hasSuffix("-") { out.removeLast() }
        return (out.isEmpty ? "parcours" : out.lowercased()) + ".gpx"
    }
}
