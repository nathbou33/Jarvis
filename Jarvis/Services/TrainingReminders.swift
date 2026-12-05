import Foundation
import UserNotifications

/// "Time to train" notifications on the chosen days, with the next workout's name.
/// Rescheduled each time the app opens or a workout is saved, so a day already trained gets no reminder.
enum TrainingReminders {
    static let enabledKey = "jarvis.reminders.on"
    static let daysKey = "jarvis.reminders.days"
    static let timeKey = "jarvis.reminders.time"

    private static let prefix = "jarvis.reminder."

    /// Weekdays (1 = Sunday … 7 = Saturday, like Calendar).
    static var days: Set<Int> {
        get { Set((UserDefaults.standard.array(forKey: daysKey) as? [Int]) ?? [2, 4, 6]) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: daysKey) }
    }

    /// Minutes after midnight.
    static var time: Int {
        get { UserDefaults.standard.object(forKey: timeKey) as? Int ?? 18 * 60 }
        set { UserDefaults.standard.set(newValue, forKey: timeKey) }
    }

    static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static func requestAndSchedule(next: String?, trainedToday: Bool) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async { schedule(next: next, trainedToday: trainedToday) }
        }
    }

    /// Plans the next 14 days.
    static func schedule(next: String?, trainedToday: Bool) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            guard enabled else { return }
            let cal = Calendar.current
            let days = self.days
            let t = time
            for offset in 0..<14 {
                guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: .now)),
                      days.contains(cal.component(.weekday, from: day)),
                      let fire = cal.date(byAdding: .minute, value: t, to: day), fire > .now else { continue }
                if offset == 0 && trainedToday { continue }
                let c = UNMutableNotificationContent()
                c.title = "C'est l'heure, Jarvis t'attend 💪"
                c.body = next.map { "Au programme : \($0). Ouvre Jarvis pour régler la durée." } ?? "Ta séance du jour t'attend."
                c.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                center.add(UNNotificationRequest(identifier: prefix + "\(offset)", content: c,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
        }
    }
}
