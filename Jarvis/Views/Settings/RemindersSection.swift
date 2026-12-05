import SwiftUI
import SwiftData

/// Settings › Rappels: days and time of the "time to train" notifications.
struct RemindersSection: View {
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @AppStorage(TrainingReminders.enabledKey) private var on = false
    @State private var days: Set<Int> = TrainingReminders.days
    @State private var time = Date()

    /// Monday first, as in France.
    private let week: [(Int, String)] = [(2, "L"), (3, "M"), (4, "M"), (5, "J"), (6, "V"), (7, "S"), (1, "D")]

    var body: some View {
        Section {
            Toggle("Me rappeler de m'entraîner", isOn: $on)
            if on {
                HStack(spacing: 6) {
                    ForEach(week.indices, id: \.self) { i in
                        let d = week[i].0
                        let letter = week[i].1
                        Button {
                            if days.contains(d) { days.remove(d) } else { days.insert(d) }
                        } label: {
                            Text(letter).font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .foregroundStyle(days.contains(d) ? Color.black : .white)
                                .background(Circle().fill(days.contains(d) ? JarvisPalette.cyan : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Calendar.current.weekdaySymbols[d - 1])
                        .accessibilityAddTraits(days.contains(d) ? .isSelected : [])
                    }
                }
                DatePicker("Heure", selection: $time, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Rappels")
        } footer: {
            Text("Une notification avec le nom de ta prochaine séance. Pas de rappel si tu t'es déjà entraîné ce jour-là.")
        }
        .onAppear {
            let t = TrainingReminders.time
            time = Calendar.current.date(bySettingHour: t / 60, minute: t % 60, second: 0, of: .now) ?? .now
        }
        .onChange(of: on) { apply() }
        .onChange(of: days) { apply() }
        .onChange(of: time) { apply() }
    }

    private func apply() {
        TrainingReminders.days = days
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        TrainingReminders.time = (c.hour ?? 18) * 60 + (c.minute ?? 0)
        Self.reschedule(sessions: sessions, templates: templates, ask: on)
    }

    static func reschedule(sessions: [WorkoutSession], templates: [WorkoutTemplate], ask: Bool = false) {
        let next = Brain.nextTemplate(templates, sessions: sessions)?.name
        let today = sessions.contains { Calendar.current.isDateInToday($0.date) }
        if ask && TrainingReminders.enabled {
            TrainingReminders.requestAndSchedule(next: next, trainedToday: today)
        } else {
            TrainingReminders.schedule(next: next, trainedToday: today)
        }
    }
}
