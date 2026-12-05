import Foundation
import HealthKit

/// Apple Health: saves workouts and body weight, reads the latest weight, launches the Watch app.
@MainActor
final class HealthService {
    static let shared = HealthService()
    let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.bodyMass), HKQuantityType(.activeEnergyBurned)]
        let read: Set<HKObjectType> = [HKObjectType.workoutType(), HKQuantityType(.bodyMass), HKQuantityType(.heartRate)]
        do {
            try await store.requestAuthorization(toShare: share, read: read)
            return true
        } catch {
            return false
        }
    }

    /// Saves a strength-training workout (used when no Apple Watch recorded it).
    func saveWorkout(start: Date, end: Date, cardioMachine: Equipment? = nil, kcal: Double = 0) async {
        guard isAvailable else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = cardioMachine.map(Self.activityType) ?? .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                builder.beginCollection(withStart: start) { _, error in
                    if let error { c.resume(throwing: error) } else { c.resume() }
                }
            }
            if kcal > 0 {
                let sample = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                              quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: start, end: end)
                try? await builder.addSamples([sample])
            }
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                builder.endCollection(withEnd: end) { _, error in
                    if let error { c.resume(throwing: error) } else { c.resume() }
                }
            }
            builder.finishWorkout { _, _ in }
        } catch {
            // Health is optional: a refused permission must never block the app.
        }
    }

    static func activityType(_ machine: Equipment) -> HKWorkoutActivityType {
        switch machine {
        case .treadmill: .running
        case .uprightBike, .recumbentBike, .indoorCycle, .airBike: .cycling
        case .elliptical: .elliptical
        case .rower: .rowing
        case .stairClimber: .stairClimbing
        case .skiErg: .crossCountrySkiing
        default: .mixedCardio
        }
    }

    func saveBodyMass(_ kg: Double, date: Date) async {
        guard isAvailable else { return }
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass),
                                      quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
                                      start: date, end: date)
        try? await store.save(sample)
    }

    func latestBodyMass() async -> Double? {
        guard isAvailable else { return nil }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        let results = try? await descriptor.result(for: store)
        return results?.first?.quantity.doubleValue(for: .gramUnit(with: .kilo))
    }

    /// Opens Jarvis on the Apple Watch and starts the workout there (heart rate, set logging).
    func startWatchApp() {
        guard isAvailable else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        store.startWatchApp(with: config) { _, _ in }
    }
}
