import Foundation

/// Coach : plan d'entraînement, séances guidées.
extension AppModel {
    /// Records de course à pied (distance, temps), pour proposer un chrono réaliste.
    var runBests: [(meters: Double, seconds: Double)] {
        Records.personal(activities, sport: .run).map { ($0.meters, $0.seconds) }
    }

    func suggestedGoal(_ race: RaceDistance, level: RunnerLevel) -> Double {
        Coach.suggestedGoal(for: race, level: level, bests: runBests)
    }

    func createPlan(race: RaceDistance, goalTime: Double, raceDate: Date, level: RunnerLevel, perWeek: Int) {
        let plan = Coach.makePlan(race: race, goalTime: goalTime, raceDate: raceDate, level: level, perWeek: perWeek,
                                  today: Date(), calendar: calendar)
        training = plan
        persist(plan, to: .training)
        show("Plan créé : \(plan.sessions.count) séances jusqu’au jour J.")
    }

    func deletePlan() {
        training = nil
        if !isDemo { store.remove(.training) }
    }

    func toggleDone(_ session: TrainingSession) {
        guard var plan = training else { return }
        if session.isDone { plan.markUndone(session.id) } else { plan.markDone(session.id, activity: nil, at: Date()) }
        training = plan
        persist(plan, to: .training)
    }

    /// Prépare une séance : objectif réglé sur sa distance et son allure moyenne,
    /// retour sur la carte et calcul des parcours.
    func prepare(_ workout: Workout, ref: UUID?) {
        guard phase != .live else { show("Termine d’abord la sortie en cours."); return }
        if phase != .plan { backToPlan() }
        if sport != .run { setSport(.run) }
        setGoalMode(.distance)
        target.apply(.distance, (workout.distance / 100).rounded() / 10, mode: .distance)
        target.apply(.pace, workout.averageSpeedKmh, mode: .distance)
        rememberTarget()
        pendingWorkout = PendingWorkout(workout: workout, ref: ref)
        tab = .map
        panelHeight = .tall
        if start != nil {
            generate()
        } else {
            show("Choisis ton point de départ, puis « Tracer mes parcours ».")
        }
    }

    /// Allures des séances à la carte : celles du plan, sinon d'après les records.
    var libraryZones: PaceZones {
        training?.zones ?? PaceZones(raceMeters: 10_000, goalTime: suggestedGoal(.k10, level: .regular))
    }

    var coachLibrary: [Workout] { Coach.library(zones: libraryZones, level: training?.level ?? .regular) }

    /// « Aujourd'hui », « Demain », « jeudi 11 déc. ».
    func dayLabel(_ date: Date) -> String {
        let cal = calendar
        if cal.isDateInToday(date) { return "Aujourd’hui" }
        if cal.isDateInTomorrow(date) { return "Demain" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Locale(identifier: "fr_FR")))
    }
}
