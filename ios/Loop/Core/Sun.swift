import Foundation

/// Position du soleil (formules approchées, précision d'environ 1°), pour passer la carte en mode nuit.
public enum Sun {
    /// Hauteur du soleil au-dessus de l'horizon (°) à cet endroit et à cette date.
    public static func elevation(at p: Coordinate, date: Date) -> Double {
        let rad = Double.pi / 180
        let d = date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545.0   // jours depuis J2000
        let g = (357.529 + 0.985_600_28 * d) * rad                                 // anomalie moyenne
        let q = 280.459 + 0.985_647_36 * d                                          // longitude moyenne
        let l = (q + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad                     // longitude écliptique
        let e = (23.439 - 0.000_000_36 * d) * rad                                    // obliquité
        let ra = atan2(cos(e) * sin(l), cos(l))
        let dec = asin(sin(e) * sin(l))
        let gmst = (18.697_374_558 + 24.065_709_824_419_08 * d).truncatingRemainder(dividingBy: 24)
        let hourAngle = (gmst * 15 + p.lng) * rad - ra
        let lat = p.lat * rad
        return asin(sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(hourAngle)) / rad
    }

    /// Il fait nuit (soleil plus de 4° sous l'horizon).
    public static func isNight(at p: Coordinate, date: Date) -> Bool { elevation(at: p, date: date) < -4 }
}
