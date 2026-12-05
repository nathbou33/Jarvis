import Foundation
import CoreLocation

/// Suivi en direct, fin d'activité, records et badges gagnés.
extension AppModel {
    var voiceEnabled: Bool {
        get { settings.voice }
        set {
            settings.voice = newValue
            speaker.isEnabled = newValue
            saveSettings()
            if newValue { speaker.say("Annonces vocales activées.") }
        }
    }

    func startLive() {
        guard let route = selectedRoute, let plan else { return }
        var tracker = Tracker(route: route.coords, targetSpeedKmh: plan.speedKmh, splitKm: plan.sport.splitKm)
        tracker.start(at: Date())
        var session = LiveSession(tracker: tracker, plan: plan, route: route)
        if let pending = pendingWorkout, plan.sport == .run {
            session.workout = pending.workout
            session.trainingRef = pending.ref
        }
        pendingWorkout = nil
        navExpanded = false
        begin(session)
        if let w = session.workout, w.isStructured {
            speaker.say("C’est parti pour ta séance : \(w.title.replacingOccurrences(of: "×", with: "fois")).")
        } else {
            speaker.say("C’est parti ! \(spoken(route.distance)) à parcourir.")
        }
        if settings.safetyNotify && hasSafetyContact {
            // Messages s'ouvre pour prévenir le proche ; la musique se lance ensuite depuis le panneau
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                notifyDeparture()
            }
        } else if settings.autoMusic {
            Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                launchMusic()
            }
        }
    }

    func resumePending() {
        guard let snapshot = pendingResume else { return }
        pendingResume = nil
        tab = .map
        var session = LiveSession(tracker: snapshot.tracker, plan: snapshot.plan, route: snapshot.route)
        session.workout = snapshot.workout
        session.trainingRef = snapshot.trainingRef
        if let w = snapshot.workout { session.stepIndex = w.position(at: snapshot.tracker.distance)?.index ?? -1 }
        begin(session)
    }

    func discardPending() {
        pendingResume = nil
        store.remove(.live)
    }

    func begin(_ session: LiveSession) {
        var session = session
        if session.maneuvers.isEmpty { session.maneuvers = session.route.guidance }
        session.routeCum = Geo.cumulative(session.route.coords)
        live = session
        navPose = nil
        updatePose(nil)
        plan = session.plan
        routes = [session.route]
        selectedID = session.route.id
        hoverAlong = nil
        phase = .live
        location.onUpdate = { [weak self] l in self?.handle(l) }
        location.onError = { [weak self] e in self?.handleLocationError(e) }
        location.startTracking()
        camera = CameraRequest(kind: .follow)
        persistLive(force: true)
        if !isDemo, let state = liveActivityState() {
            liveActivity.start(title: "\(session.plan.sport.label) · \(Format.distance(session.route.distance, digits: 1))", state: state)
        }
    }

    private func handle(_ l: CLLocation) {
        guard var session = live else { return }
        let c = Coordinate(l.coordinate)
        userLocation = c
        session.lastFix = Date()
        let fix = Fix(coordinate: c, accuracy: l.horizontalAccuracy, altitude: l.verticalAccuracy >= 0 ? l.altitude : nil, time: l.timestamp)
        let events = session.tracker.add(fix)

        if session.tracker.isOffRoute && !session.offAlerted {
            session.offAlerted = true
            // avec le guidage, le recalcul s'annonce lui-même
            if !settings.guidance { speaker.say("Attention, tu t’éloignes du parcours.") }
        } else if !session.tracker.isOffRoute && session.offAlerted && session.tracker.offRoute < Tracker.offRouteLimit * 0.6 {
            session.offAlerted = false
        }
        let s = session.tracker.stats(at: Date())
        if !session.finishAlerted, let progress = s.progress, progress > 0.985, s.distance > session.route.distance * 0.8 {
            session.finishAlerted = true
            speaker.say("Parcours terminé, bravo ! Tu peux arrêter l’enregistrement.")
            show("Parcours bouclé ! Appuie sur « Terminer » pour enregistrer.")
        }
        live = session
        for e in events { announce(e) }
        // le guidage parle en dernier : une consigne de virage passe avant le bilan du kilomètre
        if var guided = live {
            coach(&guided, at: Date())
            guide(&guided, at: c)
            checkStill(&guided, at: Date())
            live = guided
        }
        updatePose(l)
        refreshLiveActivity()
        persistLive()
    }

    private func handleLocationError(_ error: Error) {
        guard var session = live else { return }
        if let e = error as? LocationError, e == .denied {
            show("Sans accès à ta position, impossible de suivre l’activité. Autorise la localisation dans Réglages.", error: true)
            return
        }
        let now = Date()
        // on ne prévient qu'après 20 s sans position, et pas plus d'une fois par minute
        guard !session.tracker.isPaused,
              now.timeIntervalSince(session.lastFix ?? session.tracker.startedAt ?? now) > 20,
              now.timeIntervalSince(session.gpsWarnedAt) > 60 else { return }
        session.gpsWarnedAt = now
        live = session
        show("Signal GPS faible… reste à découvert si possible.", error: true)
    }

    func spoken(_ meters: Double) -> String {
        Format.distance(meters, digits: meters < 10_000 ? 1 : 0).replacingOccurrences(of: ",", with: " virgule ").replacingOccurrences(of: "km", with: "kilomètres")
    }

    private func announce(_ e: SplitEvent) {
        guard let session = live else { return }
        splitCount += 1
        let s = session.tracker.stats(at: Date())
        let km = Int(e.km.rounded())
        var text = "\(km) kilomètre\(km > 1 ? "s" : ""). "
        if session.plan.sport.usesPace {
            let lap = Int((e.seconds / (session.tracker.splitEvery / 1000)).rounded())
            text += "Dernier kilomètre en \(lap / 60) minutes \(lap % 60 > 0 ? String(lap % 60) : ""). "
        } else {
            text += "Vitesse moyenne \(Format.speed(s.averageSpeed * 3.6).replacingOccurrences(of: ",", with: " virgule ")) kilomètres heure. "
        }
        if abs(s.delta) < 5 {
            text += "Pile dans l’objectif."
        } else {
            text += Format.spokenDuration(s.delta) + (s.delta > 0 ? " de retard." : " d’avance.")
        }
        speaker.say(text)
    }

    func liveStats(at date: Date) -> LiveStats? { live?.tracker.stats(at: date) }

    var isPaused: Bool { live?.tracker.isPaused ?? false }

    func togglePause() {
        guard var session = live else { return }
        if session.tracker.isPaused {
            session.tracker.resume(at: Date())
            speaker.say("Reprise.")
        } else {
            session.tracker.pause(at: Date())
            speaker.say("Pause.")
        }
        live = session
        persistLive(force: true)
        refreshLiveActivity(force: true)
    }

    /// Sauvegarde l'activité en cours (au plus toutes les 10 s, sauf si `force`).
    func persistLive(force: Bool = false) {
        guard var session = live, !isDemo else { return }
        let now = Date()
        guard force || now.timeIntervalSince(session.lastPersist) >= 10 else { return }
        session.lastPersist = now
        live = session
        store.save(LiveSnapshot(plan: session.plan, route: session.route, tracker: session.tracker,
                                workout: session.workout, trainingRef: session.trainingRef), to: .live)
    }

    func finishLive() {
        guard var session = live else { return }
        location.stopTracking()
        liveActivity.end()
        live = nil
        store.remove(.live)
        let now = Date()
        if session.tracker.isPaused { session.tracker.resume(at: now) }
        let s = session.tracker.stats(at: now)
        guard session.tracker.distance >= 50, session.tracker.points.count >= 2 else {
            show("Activité trop courte : elle n’a pas été enregistrée.")
            backToPlan()
            return
        }
        var activity = Activity(
            date: session.tracker.startedAt ?? now,
            sport: session.plan.sport,
            duration: s.elapsed.rounded(),
            distance: session.tracker.distance.rounded(),
            targetSpeedKmh: session.plan.speedKmh,
            splitKm: session.plan.sport.splitKm,
            splits: session.tracker.splits,
            points: session.tracker.points,
            route: Geo.simplify(session.route.coords, tolerance: 3),
            gearID: defaultGear(for: session.plan.sport)?.id
        )
        activity.analyze()
        record(activity)
        // séance du plan validée si elle a été faite aux trois quarts au moins
        summaryWorkout = nil
        if let w = session.workout, activity.distance >= w.distance * 0.75 {
            summaryWorkout = w.title
            if let ref = session.trainingRef, var plan = training {
                plan.markDone(ref, activity: activity.id, at: now)
                training = plan
                persist(plan, to: .training)
            }
        }
        speaker.say(finishSpeech(for: activity))
        showSummary(activity)
    }

    /// Ajoute l'activité à l'historique et calcule records et badges gagnés.
    func record(_ activity: Activity) {
        let previous = activities
        summaryRecords = Records.improvements(by: activity, previous: previous)
        // rues jamais empruntées avant cette sortie
        summaryNewStreets = nil
        if !previous.isEmpty {
            let grid = Novelty.Grid(tracks: previous.prefix(80).map { $0.points.map(\.coordinate) })
            let fresh = (1 - grid.familiarity(of: activity.points.map(\.coordinate))) * activity.distance
            if fresh >= 200 { summaryNewStreets = fresh }
        }
        summaryBadges = Badges.newlyUnlocked(by: activity, previous: previous, context: badgeContext)
        activities.insert(activity, at: 0)
        activities.sort { $0.date > $1.date }
        if !persist(activities, to: .activities) {
            show("Stockage plein : exporte l’activité en GPX.", error: true)
        }
    }

    private func finishSpeech(for a: Activity) -> String {
        var text = "Activité terminée. \(spoken(a.distance)) en \(Format.spokenDuration(a.duration))."
        if let best = summaryRecords.filter({ $0.previous != nil }).max(by: { $0.seconds < $1.seconds }) {
            text += " Nouveau record personnel sur \(best.label.replacingOccurrences(of: "km", with: "kilomètres")) !"
        }
        if let badge = summaryBadges.first { text += " Badge débloqué : \(badge.title)." }
        if summaryWorkout != nil, training != nil { text += " Séance du plan validée." }
        return text
    }

    func showSummary(_ activity: Activity) {
        summary = activity
        routes = []
        selectedID = nil
        phase = .summary
        tab = .map
        camera = CameraRequest(kind: .fit(activity.points.map(\.coordinate)))
    }

    func closeSummary() { backToPlan() }
}
