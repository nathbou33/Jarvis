import Foundation

/// Objectif : sport, mode (distance / durée / chrono), valeurs et saisie.
extension AppModel {
    var targetWarning: String? {
        guard target.isComplete else { return "Objectif incomplet." }
        return Format.plausibility(sport, speedKmh: target.speedKmh)
    }

    func setSport(_ newSport: Sport) {
        guard newSport != sport else { return }
        editing = nil
        sport = newSport
        if newSport != .run { pendingWorkout = nil }
        settings.sport = newSport
        target.speedKmh = settings.speed(for: newSport)
        target.setMode(goalMode)
        clampTarget()
        rememberTarget()
    }

    func setGoalMode(_ mode: GoalMode) {
        editing = nil
        goalMode = mode
        settings.goalMode = mode
        target.setMode(mode)
        rememberTarget()
    }

    func setRouteType(_ type: RouteType) {
        routeType = type
        settings.routeType = type
        saveSettings()
    }

    // MARK: Boutons − / +

    func step(_ field: TargetField, _ direction: Int) {
        editing = nil
        switch field {
        case .distance:
            let next = Self.nextOnGrid(target.distanceKm, grid: sport.distanceStep, up: direction > 0)
            target.apply(.distance, min(sport.maxDistanceKm, max(0.5, next)), mode: goalMode)
        case .duration:
            let minutes = Self.nextOnGrid(target.durationSec / 60, grid: 5, up: direction > 0)
            target.apply(.duration, max(5, min(600, minutes)) * 60, mode: goalMode)
        case .pace:
            if sport.usesPace {
                // « + » = plus vite = moins de secondes au km
                let spk = Self.nextOnGrid(Format.paceFromSpeed(target.speedKmh), grid: 5, up: direction < 0)
                target.apply(.pace, Format.speedFromPace(max(150, min(900, spk))), mode: goalMode)
            } else {
                let kmh = Self.nextOnGrid(target.speedKmh, grid: 0.5, up: direction > 0)
                target.apply(.pace, max(1, min(60, kmh)), mode: goalMode)
            }
        }
        rememberTarget()
    }

    /// Valeur suivante sur une grille (ex. pas de 0,5 km : 7,33 → 7,5 ou 7).
    static func nextOnGrid(_ value: Double, grid: Double, up: Bool) -> Double {
        let x = value / grid
        return (up ? (x + 1e-6).rounded(.down) + 1 : (x - 1e-6).rounded(.up) - 1) * grid
    }

    func preset(distanceKm km: Double) {
        editing = nil
        target.apply(.distance, km, mode: goalMode)
        rememberTarget()
    }

    func preset(durationMin minutes: Double) {
        editing = nil
        target.apply(.duration, minutes * 60, mode: goalMode)
        rememberTarget()
    }

    // MARK: Saisie au clavier

    func beginEdit(_ field: TargetField) {
        editing = field
        switch field {
        case .distance: editText = Self.kmText(target.distanceKm)
        case .duration: editText = Self.durationEditText(target.durationSec)
        case .pace: editText = sport.usesPace ? Format.pace(Format.paceFromSpeed(target.speedKmh)) : Format.speed(target.speedKmh)
        }
    }

    func cancelEdit() { editing = nil }

    func commitEdit() {
        guard let field = editing else { return }
        editing = nil
        switch field {
        case .distance:
            if let km = Format.parse(editText), km >= 0.5 {
                target.apply(.distance, min(km, sport.maxDistanceKm), mode: goalMode)
            } else {
                show("Distance non comprise : écris par exemple 7,5.", error: true)
            }
        case .duration:
            if let sec = Self.parseDuration(editText), sec >= 60 {
                target.apply(.duration, sec, mode: goalMode)
            } else {
                show("Durée non comprise : écris par exemple 45 ou 1:15.", error: true)
            }
        case .pace:
            if sport.usesPace, let spk = Self.parsePace(editText) {
                target.apply(.pace, Format.speedFromPace(spk), mode: goalMode)
            } else if !sport.usesPace, let kmh = Format.parse(editText), kmh > 0 {
                target.apply(.pace, kmh, mode: goalMode)
            } else {
                show(sport.usesPace ? "Allure non comprise : écris par exemple 5:30." : "Vitesse non comprise : écris par exemple 18.", error: true)
            }
        }
        rememberTarget()
    }

    // MARK: Textes affichés

    var distanceValueText: String { Self.kmText(target.distanceKm) }

    /// (valeur, unité) : (« 45 », « min ») ou (« 1 h 15 », « »).
    var durationValue: (String, String) {
        let m = Int((target.durationSec / 60).rounded())
        if m < 60 { return ("\(m)", "min") }
        return ("\(m / 60) h " + String(format: "%02d", m % 60), "")
    }

    var paceValue: (String, String) {
        sport.usesPace ? (Format.pace(Format.paceFromSpeed(target.speedKmh)), "/km") : (Format.speed(target.speedKmh), "km/h")
    }

    /// Ce que l'objectif donne : durée, distance ou allure, avec l'heure d'arrivée.
    var goalSummary: String {
        guard target.isComplete else { return "" }
        let arrival = Date().addingTimeInterval(target.durationSec).formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR")))
        switch goalMode {
        case .distance:
            return "≈ \(Format.duration(target.durationSec)) · retour vers \(arrival)"
        case .duration:
            return "≈ \(Format.distance(target.distanceKm * 1000, digits: target.distanceKm < 10 ? 2 : 1)) · retour vers \(arrival)"
        case .chrono:
            let pace = sport.usesPace
                ? "\(Format.pace(Format.paceFromSpeed(target.speedKmh))) /km (\(Format.speed(target.speedKmh)) km/h)"
                : "\(Format.speed(target.speedKmh)) km/h"
            return "Allure à tenir : \(pace)"
        }
    }

    static func kmText(_ km: Double) -> String {
        guard km.isFinite, km > 0 else { return "–" }
        let r = km >= 20 ? (km * 10).rounded() / 10 : (km * 100).rounded() / 100
        var s = String(r)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s.replacingOccurrences(of: ".", with: ",")
    }

    static func durationEditText(_ sec: Double) -> String {
        let m = Int((sec / 60).rounded())
        return m < 60 ? "\(m)" : "\(m / 60):" + String(format: "%02d", m % 60)
    }

    /// « 45 » (minutes), « 1:15 », « 1h15 », « 1 h 15 » → secondes.
    static func parseDuration(_ text: String) -> Double? {
        let t = text.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "h", with: ":")
        let parts = t.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 1 { return Format.parse(parts[0]).map { $0 * 60 } }
        guard parts.count == 2, let h = Format.parse(parts[0]) else { return nil }
        let m = parts[1].isEmpty ? 0 : (Format.parse(parts[1]) ?? -1)
        guard m >= 0 && m < 60 else { return nil }
        return h * 3600 + m * 60
    }

    /// « 5:30 » ou « 5 » → secondes par km.
    static func parsePace(_ text: String) -> Double? {
        let parts = text.replacingOccurrences(of: "'", with: ":").replacingOccurrences(of: ",", with: ":")
            .split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let m = Format.parse(parts[0]) else { return nil }
        let s = parts.count > 1 ? (Format.parse(parts[1]) ?? 0) : 0
        let total = m * 60 + s
        return total >= 120 && total <= 1200 ? total : nil
    }

    private func clampTarget() {
        if target.distanceKm > sport.maxDistanceKm { target.apply(.distance, sport.maxDistanceKm, mode: goalMode) }
    }

    func rememberTarget() {
        if target.distanceKm.isFinite && target.distanceKm > 0 { settings.distanceKm = (target.distanceKm * 100).rounded() / 100 }
        if target.durationSec.isFinite && target.durationSec > 0 { settings.durationMin = (target.durationSec / 60).rounded() }
        if target.speedKmh.isFinite && target.speedKmh > 0 && goalMode != .chrono { settings.speeds[sport.rawValue] = target.speedKmh }
        saveSettings()
    }
}
