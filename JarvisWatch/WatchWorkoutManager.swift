import Foundation
import HealthKit
import Observation

/// Records the strength workout on the Watch: heart rate, calories, saved to Apple Health at the end.
@Observable
final class WatchWorkoutManager: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    var running = false
    var heartRate: Double = 0
    var calories: Double = 0
    var startDate: Date?

    @ObservationIgnored var onHeartRate: ((Double) -> Void)?
    @ObservationIgnored var onRunningChange: ((Bool) -> Void)?
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?

    func requestAuthorization() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [HKObjectType.workoutType(), HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
        store.requestAuthorization(toShare: share, read: read) { _, _ in }
    }

    func start(configuration: HKWorkoutConfiguration? = nil, cardio: Bool = false) {
        guard session == nil, HKHealthStore.isHealthDataAvailable() else { return }
        let config = configuration ?? {
            let c = HKWorkoutConfiguration()
            c.activityType = cardio ? .mixedCardio : .traditionalStrengthTraining
            c.locationType = .indoor
            return c
        }()
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: config)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
            s.delegate = self
            b.delegate = self
            session = s
            builder = b
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            startDate = now
            running = true
            onRunningChange?(true)
        } catch {
            session = nil
            builder = nil
        }
    }

    func end() {
        session?.end()
    }

    private func reset() {
        session = nil
        builder = nil
        running = false
        heartRate = 0
        calories = 0
        startDate = nil
        onRunningChange?(false)
    }

    // MARK: HKWorkoutSessionDelegate

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        let b = builder
        b?.endCollection(withEnd: date) { _, _ in
            b?.finishWorkout { _, _ in
                DispatchQueue.main.async { self.reset() }
            }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.reset() }
    }

    // MARK: HKLiveWorkoutBuilderDelegate

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hrType = HKQuantityType(.heartRate)
        let kcalType = HKQuantityType(.activeEnergyBurned)
        let bpm = collectedTypes.contains(hrType)
            ? workoutBuilder.statistics(for: hrType)?.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            : nil
        let kcal = collectedTypes.contains(kcalType)
            ? workoutBuilder.statistics(for: kcalType)?.sumQuantity()?.doubleValue(for: .kilocalorie())
            : nil
        DispatchQueue.main.async {
            if let bpm {
                self.heartRate = bpm
                self.onHeartRate?(bpm)
            }
            if let kcal { self.calories = kcal }
        }
    }
}
