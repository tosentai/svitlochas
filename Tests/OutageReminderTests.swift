import Foundation
import UserNotifications

@main
struct OutageReminderTests {
    @MainActor static func main() {
        let today = Schedule.calendar.date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let tomorrow = Schedule.calendar.date(byAdding: .day, value: 1, to: today)!
        let now = today.addingTimeInterval(9 * 3600)

        let current = Outage(start: today.addingTimeInterval(8 * 3600), end: today.addingTimeInterval(10 * 3600))
        let continuation = Outage(start: current.end, end: today.addingTimeInterval(11 * 3600))
        let afternoon = Outage(start: today.addingTimeInterval(14 * 3600), end: today.addingTimeInterval(15 * 3600))
        let midnight = Outage(start: tomorrow, end: tomorrow.addingTimeInterval(3600))
        let otherGroup = Outage(start: today.addingTimeInterval(16 * 3600), end: today.addingTimeInterval(17 * 3600))
        let schedule = Schedule(days: [
            today: ["2.2": .scheduled([afternoon, current, continuation, afternoon]), "3.1": .scheduled([otherGroup])],
            tomorrow: ["2.2": .scheduled([midnight]), "3.1": .pending]
        ], fetchedAt: now)

        let reminders = OutageReminder.upcoming(in: schedule, group: "2.2", now: now)
        precondition(reminders.map(\.outageStart) == [afternoon.start, midnight.start])
        precondition(reminders[0].warningDate == afternoon.start.addingTimeInterval(-900))
        precondition(Schedule.format(reminders[1].warningDate, as: "dd.MM HH:mm") == "15.12 23:45")
        let changedGroup = OutageReminder.upcoming(in: schedule, group: "3.1", now: now)
        precondition(changedGroup.map(\.outageStart) == [otherGroup.start])
        precondition(Set(changedGroup.map(\.identifier)).isDisjoint(with: reminders.map(\.identifier)))
        precondition(OutageReminder.upcoming(in: schedule, group: "", now: now).isEmpty)
        precondition(OutageReminder.upcoming(in: nil, group: "2.2", now: now).isEmpty)
        precondition(OutageReminder.upcoming(in: schedule, group: "2.2", now: midnight.end).isEmpty)

        let minutesFromEpoch = floor(Date.now.timeIntervalSince1970 / 60) + 60
        let future = OutageReminder(group: "2.2", outageStart: Date(timeIntervalSince1970: minutesFromEpoch * 60))
        let request = OutageNotifications.request(for: future)
        let trigger = request.trigger as? UNCalendarNotificationTrigger
        precondition(trigger?.nextTriggerDate() == future.warningDate)
        precondition(trigger?.repeats == false)
        precondition(request.content.body.contains("2.2"))
        print("Outage reminder checks passed")
    }
}
