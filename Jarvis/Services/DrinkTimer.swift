import Foundation
import Observation
import UserNotifications

/// Yanga (gym drink dispenser): one drink every 20 minutes. The timer says when the next one is available.
@Observable
final class DrinkTimer {
    static let shared = DrinkTimer()
    static let minutesKey = "jarvis.yangaMinutes"
    private static let availableKey = "jarvis.yangaAvailableAt"
    private static let countKey = "jarvis.yangaCount"
    private static let id = "jarvis.yanga"

    /// When the next drink can be taken (nil: available now).
    private(set) var availableAt: Date?
    /// Drinks taken today.
    private(set) var today: Int = 0

    var minutes: Int {
        let m = UserDefaults.standard.object(forKey: Self.minutesKey) as? Int ?? 20
        return max(1, m)
    }

    init() {
        let d = UserDefaults.standard
        if let t = d.object(forKey: Self.availableKey) as? Double {
            let date = Date(timeIntervalSince1970: t)
            availableAt = date > .now ? date : nil
        }
        if let saved = d.array(forKey: Self.countKey) as? [Double], saved.count == 2,
           Calendar.current.isDateInToday(Date(timeIntervalSince1970: saved[0])) {
            today = Int(saved[1])
        }
    }

    var isWaiting: Bool { (availableAt ?? .distantPast) > .now }

    /// "I just took my drink": starts the countdown and schedules the notification.
    func took() {
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        availableAt = end
        today += 1
        let d = UserDefaults.standard
        d.set(end.timeIntervalSince1970, forKey: Self.availableKey)
        d.set([Date().timeIntervalSince1970, Double(today)], forKey: Self.countKey)

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let c = UNMutableNotificationContent()
            c.title = "Yanga 💧"
            c.body = "Vous pouvez aller en rechercher !"
            c.sound = .default
            c.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
            center.removePendingNotificationRequests(withIdentifiers: [Self.id])
            center.add(UNNotificationRequest(identifier: Self.id, content: c, trigger: trigger))
        }
    }

    func cancel() {
        availableAt = nil
        UserDefaults.standard.removeObject(forKey: Self.availableKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.id])
    }
}
