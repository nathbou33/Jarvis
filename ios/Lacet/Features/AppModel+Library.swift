import Foundation

/// Historique, parcours enregistrés, matériel, statistiques et badges.
extension AppModel {
    // MARK: Activités

    func activity(_ id: UUID) -> Activity? { activities.first { $0.id == id } }

    func update(_ id: UUID, _ change: (inout Activity) -> Void) {
        guard let i = activities.firstIndex(where: { $0.id == id }) else { return }
        change(&activities[i])
        persist(activities, to: .activities)
        if summary?.id == id { summary = activities[i] }
    }

    func delete(_ activity: Activity) {
        activities.removeAll { $0.id == activity.id }
        persist(activities, to: .activities)
        activityPath.removeAll { $0 == activity.id }
        if summary?.id == activity.id { backToPlan() }
    }

    /// Ouvre la fiche d'une activité dans l'onglet Activités.
    func openDetail(_ id: UUID) {
        tab = .activities
        activityPath = [id]
    }

    /// Activités qui détiennent au moins un record personnel actuel.
    var recordHolders: Set<UUID> {
        var ids = Set<UUID>()
        for sport in Sport.allCases {
            for r in Records.personal(activities, sport: sport) { ids.insert(r.activityID) }
        }
        return ids
    }

    /// Records de cette activité qui sont aussi les records actuels.
    func currentRecords(in activity: Activity) -> Set<String> {
        Set(Records.personal(activities, sport: activity.sport).filter { $0.activityID == activity.id }.map(\.key))
    }

    // MARK: Parcours enregistrés

    func open(_ saved: SavedRoute) {
        guard live == nil else { show("Termine d’abord l’activité en cours."); return }
        tab = .map
        plan = Plan(sport: saved.sport, type: saved.type, distanceKm: saved.distance / 1000, speedKmh: saved.speedKmh)
        if let first = saved.coords.first { setStart(StartPoint(coordinate: first, label: "Départ du parcours", source: .saved), fit: false) }
        let route = PlannedRoute(coords: saved.coords, distance: saved.distance, error: 0, heading: saved.heading, type: saved.type)
        if let e = saved.elevation { elevations[route.id] = .loaded(e) }
        savedIDs.insert(route.id)
        showRoutes([route], title: saved.name, saved: true)
    }

    func delete(_ saved: SavedRoute) {
        savedRoutes.removeAll { $0.id == saved.id }
        persist(savedRoutes, to: .routes)
    }

    // MARK: Matériel

    var activeGear: [Gear] { gear.filter { !$0.retired } }

    func gearItem(_ id: UUID?) -> Gear? { id.flatMap { id in gear.first { $0.id == id } } }

    func defaultGear(for sport: Sport) -> Gear? {
        if let id = settings.defaultGear[sport.rawValue], let g = gearItem(id), !g.retired { return g }
        return activeGear.first { $0.kind == GearKind.forSport(sport) }
    }

    func save(_ item: Gear) {
        if let i = gear.firstIndex(where: { $0.id == item.id }) { gear[i] = item } else { gear.append(item) }
        persist(gear, to: .gear)
    }

    func delete(_ item: Gear) {
        gear.removeAll { $0.id == item.id }
        for i in activities.indices where activities[i].gearID == item.id { activities[i].gearID = nil }
        settings.defaultGear = settings.defaultGear.filter { $0.value != item.id }
        persist(gear, to: .gear)
        persist(activities, to: .activities)
        saveSettings()
    }

    func setDefaultGear(_ item: Gear, for sport: Sport) {
        settings.defaultGear[sport.rawValue] = item.id
        saveSettings()
    }

    // MARK: Statistiques

    var calendar: Calendar { Stats.calendar() }

    var badgeContext: Badges.Context { Badges.Context(savedRoutes: savedRoutes.count, calendar: calendar) }

    var badges: [Badge] { Badges.evaluate(activities, context: badgeContext) }

    func weeks(sport: Sport?, count: Int = 12) -> [WeekSummary] {
        Stats.weeks(Stats.filter(activities, sport: sport), count: count, now: Date(), calendar: calendar)
    }

    func totals(sport: Sport?, since: Date?) -> Totals {
        Stats.totals(Stats.filter(activities, sport: sport), since: since)
    }

    var weekStreak: Int { Stats.weekStreak(activities, now: Date(), calendar: calendar) }

    var startOfMonth: Date { calendar.dateInterval(of: .month, for: Date())?.start ?? Date() }
    var startOfYear: Date { calendar.dateInterval(of: .year, for: Date())?.start ?? Date() }

    func setWeeklyGoal(_ km: Double) {
        settings.weeklyGoalKm = max(5, min(300, km))
        saveSettings()
    }
}
