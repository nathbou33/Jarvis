import Foundation

/// Mode démo pour les captures d'écran de l'App Store :
/// `-LoopDemo plan|results|live|seance|nuit|coach|summary|activites|detail|progres`.
/// Rien n'est enregistré sur le téléphone.
extension AppModel {
    func runDemo(_ mode: String) async {
        isDemo = true
        activities = []
        savedRoutes = []
        gear = [
            Gear(name: "Pegasus 41", kind: .shoes, startKm: 312),
            Gear(name: "Vélo de route", kind: .bike, startKm: 1840),
        ]
        settings.weeklyGoalKm = 25
        settings.musicApp = .spotify
        settings.playlistURL = "https://open.spotify.com/playlist/37i9dQZF1DX76Wlfdnj7AP"
        settings.autoMusic = true
        settings.guidance = true
        let start = Coordinate(48.8708, 2.3655) // canal Saint-Martin, Paris
        setStart(StartPoint(coordinate: start, label: "Quai de Valmy, Paris", source: .search))
        let via = StartPoint(coordinate: Coordinate(48.8809, 2.3828), label: "Parc des Buttes-Chaumont, Paris", source: .search)
        vias = [via]
        if sport != .run { setSport(.run) }
        setGoalMode(.distance)
        target.apply(.distance, 8, mode: .distance)
        target.apply(.pace, Format.speedFromPace(330), mode: .distance)
        guard mode != "plan" else { return }

        let main = await demoRoutes("principal", {
            try await self.generator.generate(start: start, target: 8000, profile: .foot, type: .loop, baseBearing: 20, seed: 7,
                                              via: [via.coordinate])
        })
        guard let found = main, let route = found.first else { return }
        let plan = Plan(sport: .run, type: .loop, distanceKm: 8, speedKmh: target.speedKmh)

        if mode == "results" {
            self.plan = plan
            showRoutes(found, title: "Boucles proposées", saved: false)
            return
        }

        // Historique de 10 semaines sur les boucles trouvées.
        let others = await demoRoutes("historique", {
            try await self.generator.generate(start: start, target: 5000, profile: .foot, type: .loop, baseBearing: 200, seed: 11)
        }) ?? []
        let loops = found + others
        seedHistory(loops: loops.map(\.coords))
        savedRoutes = found.prefix(2).map {
            SavedRoute(name: routeName($0), sport: .run, type: .loop, speedKmh: plan.speedKmh, distance: $0.distance,
                       heading: $0.heading, coords: $0.coords, elevation: nil)
        }

        switch mode {
        case "live", "nuit":
            demoNight = mode == "nuit"
            self.plan = plan
            // dernière position « à l'instant » de la capture (l'app met quelques secondes à s'afficher)
            var session = LiveSession(tracker: simulatedTracker(on: route, fraction: 0.42, speed: 3.125, plan: plan, endingAt: Date().addingTimeInterval(40)),
                                      plan: plan, route: route)
            session.maneuvers = route.guidance
            showDemoLive(session)
        case "seance":
            // fractionné 6 × 400 m, au milieu de la 3e fraction
            let zones = PaceZones(raceMeters: 10_000, goalTime: 50 * 60)
            let workout = Coach.intervals(reps: 6, distance: 400, recovery: 200, zones: zones, level: .regular)
            let done = 2000.0 + 2 * 600 + 170
            let seancePlan = Plan(sport: .run, type: .loop, distanceKm: workout.distance / 1000, speedKmh: workout.averageSpeedKmh)
            self.plan = seancePlan
            var session = LiveSession(tracker: simulatedTracker(on: route, fraction: done / route.distance, speed: 3.6, plan: seancePlan,
                                                                endingAt: Date().addingTimeInterval(40)),
                                      plan: seancePlan, route: route)
            session.maneuvers = route.guidance
            session.workout = workout
            session.stepIndex = workout.position(at: done)?.index ?? 0
            showDemoLive(session)
        case "coach":
            // plan semi commencé il y a trois semaines, séances passées faites
            let cal = calendar
            let began = cal.date(byAdding: .day, value: -21, to: Date()) ?? Date()
            let raceDay = cal.date(byAdding: .day, value: 70, to: Date()) ?? Date()
            let sunday = cal.date(byAdding: .day, value: (8 - cal.component(.weekday, from: raceDay)) % 7, to: raceDay) ?? raceDay
            var p = Coach.makePlan(race: .half, goalTime: 105 * 60, raceDate: sunday, level: .regular, perWeek: 4, today: began, calendar: cal)
            let today = cal.startOfDay(for: Date())
            for s in p.sessions where s.date < today { p.markDone(s.id, activity: nil, at: s.date) }
            training = p
            tab = .coach
        case "summary":
            // dernière sortie, plus rapide que les autres : record et badge à la clé
            let tracker = simulatedTracker(on: route, fraction: 1, speed: 3.33, plan: plan, endingAt: Date())
            var activity = Activity(date: tracker.startedAt ?? Date(), sport: .run, duration: tracker.elapsed(at: Date()).rounded(),
                                    distance: tracker.distance.rounded(), targetSpeedKmh: plan.speedKmh, splitKm: 1,
                                    splits: tracker.splits, points: tracker.points, route: route.coords, gearID: gear.first?.id)
            activity.analyze()
            record(activity)
            showSummary(activity)
        case "activites":
            tab = .activities
        case "detail":
            if let first = activities.first { openDetail(first.id) }
        case "progres":
            tab = .progress
        default:
            break
        }
    }

    private func showDemoLive(_ session: LiveSession) {
        var session = session
        session.routeCum = Geo.cumulative(session.route.coords)
        live = session
        routes = [session.route]
        selectedID = session.route.id
        phase = .live
        userLocation = session.tracker.points.last?.coordinate
        navPose = nil
        updatePose(nil)
        // le cap se stabilise sur quelques positions, comme en vrai
        updatePose(nil)
        updatePose(nil)
    }

    /// Parcours de démonstration : gardés en cache entre deux lancements (les captures relancent
    /// l'app plusieurs fois) et redemandés en cas de refus temporaire du serveur.
    private func demoRoutes(_ key: String, _ make: () async throws -> [PlannedRoute]) async -> [PlannedRoute]? {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let url = dir.appendingPathComponent("demo-\(key).json")
        if let data = try? Data(contentsOf: url), let cached = try? JSONDecoder().decode([PlannedRoute].self, from: data), !cached.isEmpty {
            return cached
        }
        for attempt in 0..<4 {
            if let routes = try? await make(), !routes.isEmpty {
                if let data = try? JSONEncoder().encode(routes) { try? data.write(to: url) }
                return routes
            }
            try? await Task.sleep(nanoseconds: UInt64(4 + attempt * 4) * 1_000_000_000)
        }
        return nil
    }

    /// Trace simulée le long d'un parcours, autour d'une vitesse moyenne (m/s).
    func simulatedTracker(on route: PlannedRoute, fraction: Double, speed: Double, plan: Plan, endingAt end: Date) -> Tracker {
        simulatedTracker(on: route.coords, fraction: fraction, speed: speed, targetSpeedKmh: plan.speedKmh, splitKm: plan.sport.splitKm, endingAt: end)
    }

    func simulatedTracker(on coords: [Coordinate], fraction: Double, speed: Double, targetSpeedKmh: Double, splitKm: Double, endingAt end: Date) -> Tracker {
        let cum = Geo.cumulative(coords)
        let total = (cum.last ?? 0) * fraction
        var samples: [(along: Double, seconds: Double)] = []
        var d = 0.0, seconds = 0.0
        while d <= total {
            samples.append((d, seconds))
            let v = speed * (1 + 0.05 * sin(d / 900))
            d += 9
            seconds += 9 / v
        }
        let t0 = end.addingTimeInterval(-seconds)
        var tracker = Tracker(route: coords, targetSpeedKmh: targetSpeedKmh, splitKm: splitKm)
        tracker.start(at: t0)
        for s in samples {
            let p = Geo.point(at: s.along, on: coords, cumulative: cum)
            let ele = 45 + 12 * sin(s.along / 700) + 6 * sin(s.along / 230)
            tracker.add(Fix(coordinate: p, accuracy: 5, altitude: ele, time: t0.addingTimeInterval(s.seconds)))
        }
        return tracker
    }

    /// Une vingtaine de sorties réparties sur 10 semaines, de plus en plus rapides.
    private func seedHistory(loops: [[Coordinate]]) {
        guard !loops.isEmpty else { return }
        let cal = calendar
        let now = Date()
        var list: [Activity] = []
        let plan: [(daysAgo: Int, hour: Int, sport: Sport, loop: Int, speed: Double)] = [
            (69, 7, .run, 1, 2.85), (66, 18, .run, 0, 2.9), (62, 9, .walk, 2, 1.4), (59, 19, .run, 3, 2.95),
            (55, 7, .run, 0, 3.0), (52, 18, .run, 4, 3.0), (48, 10, .bike, 0, 6.5), (45, 6, .run, 1, 3.05),
            (41, 19, .run, 0, 3.05), (38, 18, .run, 5, 3.1), (34, 9, .walk, 3, 1.45), (31, 7, .run, 0, 3.1),
            (27, 19, .run, 2, 3.15), (24, 18, .run, 0, 3.12), (20, 11, .bike, 1, 6.8), (17, 7, .run, 4, 3.18),
            (13, 19, .run, 0, 3.2), (10, 18, .run, 1, 3.22), (6, 7, .run, 0, 3.25), (3, 19, .run, 2, 3.22),
        ]
        for item in plan {
            guard let day = cal.date(byAdding: .day, value: -item.daysAgo, to: now),
                  let start = cal.date(bySettingHour: item.hour, minute: 12, second: 0, of: day) else { continue }
            let base = loops[item.loop % loops.count]
            let coords = item.sport == .bike ? base + base + base : base   // à vélo : trois tours
            let tracker = simulatedTracker(on: coords, fraction: 1, speed: item.speed,
                                           targetSpeedKmh: item.sport == .run ? 10.9 : item.sport == .walk ? 5 : 22,
                                           splitKm: item.sport.splitKm, endingAt: start)
            var a = Activity(date: tracker.startedAt ?? start, sport: item.sport, duration: tracker.elapsed(at: start).rounded(),
                             distance: tracker.distance.rounded(), targetSpeedKmh: item.sport == .run ? 10.9 : item.sport == .walk ? 5 : 22,
                             splitKm: item.sport.splitKm, splits: tracker.splits, points: tracker.points, route: coords,
                             feeling: [3, 4, 4, 5, 3][item.daysAgo % 5],
                             gearID: item.sport == .bike ? gear.last?.id : gear.first?.id)
            a.analyze()
            list.append(a)
        }
        activities = list.sorted { $0.date > $1.date }
    }
}
