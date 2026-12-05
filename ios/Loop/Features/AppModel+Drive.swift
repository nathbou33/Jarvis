import SwiftUI
import CoreLocation

/// Navigation GPS plein écran : position et cap affichés, tracé devant / derrière,
/// fantôme, mode nuit, séance guidée et sécurité.
extension AppModel {
    // MARK: Position affichée

    /// Met à jour la position affichée : calée sur le tracé quand on le suit (comme un GPS de voiture),
    /// cap donné par la route devant soi, sinon par le GPS.
    func updatePose(_ l: CLLocation?) {
        guard let session = live else { return }
        let tracker = session.tracker
        let route = session.route.coords
        let cum = session.routeCum
        var coordinate = userLocation ?? tracker.points.last?.coordinate ?? route.first ?? Coordinate(0, 0)
        var heading = navPose?.heading ?? 0
        if route.count > 1, cum.count == route.count, !tracker.isOffRoute, tracker.offRoute <= 25 {
            coordinate = Geo.point(at: tracker.along, on: route, cumulative: cum)
            let ahead = Geo.point(at: tracker.along + 25, on: route, cumulative: cum)
            if Geo.distance(coordinate, ahead) > 3 { heading = Geo.bearing(coordinate, ahead) }
        } else if let l, l.course >= 0, l.speed > 0.7 {
            heading = l.course
        } else if tracker.points.count >= 2 {
            let a = tracker.points[tracker.points.count - 2].coordinate, b = tracker.points[tracker.points.count - 1].coordinate
            if Geo.distance(a, b) > 4 { heading = Geo.bearing(a, b) }
        }
        if let old = navPose?.heading { heading = Self.blend(old, heading, 0.65) }
        navPose = NavPose(coordinate: coordinate, heading: heading)
    }

    /// Mélange deux caps par le plus court chemin.
    static func blend(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let d = (b - a + 540).truncatingRemainder(dividingBy: 360) - 180
        return (a + d * t + 360).truncatingRemainder(dividingBy: 360)
    }

    // MARK: Tracé devant / derrière

    /// Ce qu'il reste à parcourir (couleur vive).
    var navAhead: [Coordinate] {
        guard let live, let total = live.routeCum.last else { return [] }
        return Geo.subpath(live.route.coords, cumulative: live.routeCum, from: live.tracker.along, to: total)
    }

    /// Ce qui est déjà fait (grisé).
    var navBehind: [Coordinate] {
        guard let live, live.tracker.along > 1 else { return [] }
        return Geo.subpath(live.route.coords, cumulative: live.routeCum, from: 0, to: live.tracker.along)
    }

    /// Flèche de la prochaine manœuvre, dessinée sur la route quand on s'en approche.
    var navTurnArrow: (path: [Coordinate], tip: Coordinate, bearing: Double)? {
        guard let live, let next = nextManeuver, next.maneuver.kind != .arrive, next.distance < 400 else { return nil }
        let m = next.maneuver
        let path = Geo.subpath(live.route.coords, cumulative: live.routeCum, from: m.along - 22, to: m.along + 16)
        guard path.count > 1, let tip = path.last else { return nil }
        let before = Geo.point(at: m.along + 8, on: live.route.coords, cumulative: live.routeCum)
        return (path, tip, Geo.bearing(before, tip))
    }

    /// Distance de la caméra selon le sport (m) : plus près à l'approche d'un virage.
    var navCameraDistance: Double {
        let sport = live?.plan.sport ?? .run
        let base: Double = sport == .bike ? 800 : 430
        if let next = nextManeuver, next.maneuver.kind != .arrive, next.distance < (sport == .bike ? 140 : 70) { return base * 0.72 }
        return base
    }

    // MARK: Fantôme

    /// Le fantôme court à l'allure visée depuis le départ : sa position et l'écart (m, > 0 = tu es devant).
    func ghost(at date: Date) -> (coordinate: Coordinate, gap: Double)? {
        guard settings.ghost, let live, let total = live.routeCum.last, !live.returningHome else { return nil }
        let elapsed = live.tracker.elapsed(at: date)
        guard elapsed > 15 else { return nil }
        let ghostDistance = elapsed * live.tracker.targetSpeed
        let gap = live.tracker.distance - ghostDistance
        guard abs(gap) < 3000 else { return nil }
        let along = min(total, max(0, live.tracker.along - gap))
        return (Geo.point(at: along, on: live.route.coords, cumulative: live.routeCum), gap)
    }

    // MARK: Nuit

    /// Carte sombre quand il fait nuit à l'endroit où l'on court.
    var isNightMap: Bool {
        guard settings.nightMap else { return false }
        if isDemo { return demoNight }
        guard let p = navPose?.coordinate ?? userLocation ?? start?.coordinate else { return false }
        return Sun.isNight(at: p, date: Date())
    }

    // MARK: Séance guidée

    /// Vitesse du moment (m/s). En démo, mesurée à la dernière position simulée
    /// pour ne pas dépendre du temps que met la capture à se faire.
    func liveSpeed(at date: Date) -> Double {
        guard let tracker = live?.tracker else { return 0 }
        if isDemo, let last = tracker.points.last?.time { return tracker.currentSpeed(at: last) }
        return tracker.currentSpeed(at: date)
    }

    /// Étape en cours de la séance.
    var workoutPosition: WorkoutPosition? {
        guard let live, let w = live.workout, w.isStructured else { return nil }
        return w.position(at: live.tracker.distance)
    }

    /// Allure visée en ce moment (s/km) : celle de l'étape de séance, sinon l'objectif.
    var currentTargetPace: Double? {
        if let p = workoutPosition, !p.isFinished { return p.step.pace }
        guard let live else { return nil }
        return Format.paceFromSpeed(live.plan.speedKmh)
    }

    /// Annonce chaque nouvelle étape et donne des conseils d'allure pendant les fractions.
    func coach(_ s: inout LiveSession, at date: Date) {
        guard let w = s.workout, w.isStructured, let pos = w.position(at: s.tracker.distance) else { return }
        if pos.index != s.stepIndex || (pos.isFinished && !s.workoutDone) {
            s.stepIndex = pos.index
            s.lastCueAt = s.tracker.distance
            if pos.isFinished {
                s.workoutDone = true
                speaker.say("Séance terminée, bravo ! Tu peux rentrer tranquillement ou arrêter l’enregistrement.")
                show("Séance terminée ! 🎉")
                return
            }
            stepPulse += 1
            speaker.say(stepSpeech(pos.step), interrupt: true)
            return
        }
        guard pos.step.isHard, pos.done > 120, pos.remaining > 60, s.tracker.distance - s.lastCueAt >= 250 else { return }
        s.lastCueAt = s.tracker.distance
        let speed = s.tracker.currentSpeed(at: date)
        guard speed > 0.5 else { return }
        switch Coach.paceCue(current: 1000 / speed, target: pos.step.pace) {
        case .tooSlow: speaker.say("Plus vite ! Vise \(Coach.spokenPace(pos.step.pace)).", interrupt: false)
        case .tooFast: speaker.say("Un peu trop vite, relâche légèrement.", interrupt: false)
        case .good: speaker.say("Bonne allure, continue !", interrupt: false)
        }
    }

    func stepSpeech(_ step: WorkoutStep) -> String {
        let d = spokenKm(step.distance)
        let pace = Coach.spokenPace(step.pace)
        switch step.kind {
        case .warmup: return "Échauffement : \(d) tranquille, vers \(pace) du kilomètre."
        case .cooldown: return "Retour au calme : \(d) tranquille."
        case .recovery: return "Récupère : \(d) en trottinant."
        case .steady: return "\(step.name) : \(d) à \(pace) du kilomètre."
        case .work:
            if let rep = step.rep, let reps = step.reps, reps > 1 {
                let last = rep == reps ? "Dernière ! " : ""
                return "\(last)\(step.name) \(rep) sur \(reps) : \(d) à \(pace) du kilomètre. Go !"
            }
            return "\(step.name) : \(d) à \(pace) du kilomètre. C’est parti !"
        }
    }

    /// « 400 mètres », « 1 virgule 5 kilomètres », « 1 kilomètre ».
    func spokenKm(_ m: Double) -> String {
        if m < 1000 { return "\(Int(m.rounded())) mètres" }
        let text = Format.shortKm(m)
        if text == "1 km" { return "1 kilomètre" }
        return text.replacingOccurrences(of: ",", with: " virgule ").replacingOccurrences(of: " km", with: " kilomètres")
    }

    // MARK: Sécurité

    var hasSafetyContact: Bool { !settings.safetyPhone.filter(\.isNumber).isEmpty }

    var safetySummary: String {
        var parts: [String] = []
        if hasSafetyContact { parts.append(settings.safetyName.isEmpty ? "Proche enregistré" : "Proche : \(settings.safetyName)") }
        else { parts.append("Aucun proche") }
        parts.append(settings.guidance ? "guidage vocal" : "sans guidage")
        if settings.ghost { parts.append("fantôme") }
        return parts.joined(separator: " · ")
    }

    func setSafety(name: String, phone: String, notify: Bool) {
        settings.safetyName = name.trimmingCharacters(in: .whitespaces)
        settings.safetyPhone = phone.trimmingCharacters(in: .whitespaces)
        settings.safetyNotify = notify && !phone.filter(\.isNumber).isEmpty
        saveSettings()
    }

    /// Ouvre Messages avec un texte prêt à envoyer au proche.
    func messageContact(_ text: String) {
        let phone = settings.safetyPhone.filter { $0.isNumber || $0 == "+" }
        guard !phone.isEmpty else {
            show("Ajoute d’abord un proche à prévenir (Carte › Sécurité).", error: true)
            return
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        if let url = URL(string: "sms:\(phone)&body=\(body)") { UIApplication.shared.open(url) }
    }

    func mapsLink(_ c: Coordinate) -> String {
        String(format: "https://maps.apple.com/?ll=%.5f,%.5f&q=Ma%%20position", c.lat, c.lng)
    }

    /// Message de départ : parcours, heure de retour prévue et point de départ.
    func notifyDeparture() {
        guard let live else { return }
        let back = Date().addingTimeInterval(live.route.distance / max(0.5, live.plan.speedKmh / 3.6))
        let time = back.formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR")))
        let from = live.route.coords.first.map(mapsLink) ?? ""
        messageContact("Je pars pour \(Format.distance(live.route.distance, digits: 1)) de \(live.plan.sport.label.lowercased()) avec Loop, retour prévu vers \(time). Départ : \(from)")
    }

    /// Envoie la position actuelle au proche.
    func sendSOS() {
        guard let p = userLocation ?? navPose?.coordinate ?? live?.tracker.points.last?.coordinate else {
            show("Position inconnue pour le moment.", error: true)
            return
        }
        messageContact("J’ai besoin d’aide, je suis ici : \(mapsLink(p))")
    }

    func callEmergency() {
        if let url = URL(string: "tel://112") { UIApplication.shared.open(url) }
    }

    /// Immobile depuis 5 minutes sans pause : on demande si tout va bien.
    func checkStill(_ s: inout LiveSession, at date: Date) {
        guard !s.tracker.isPaused, let last = s.tracker.points.last else { return }
        let still = date.timeIntervalSince(last.time)
        if still > 300, !s.stillWarned {
            s.stillWarned = true
            speaker.say("Tu es arrêté depuis 5 minutes. Tout va bien ? Mets l’activité en pause si tu fais une pause.")
            show(hasSafetyContact ? "Arrêté depuis 5 min. Besoin d’aide ? Bouton SOS dans le panneau du bas." : "Arrêté depuis 5 min : pense à mettre en pause.")
        } else if still < 30 {
            s.stillWarned = false
        }
    }
}
