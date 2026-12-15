import Foundation

struct OutageReminder {
    static let identifierPrefix = "outage-warning."
    private static let leadTime: TimeInterval = 15 * 60

    let group: String
    let outageStart: Date

    var identifier: String {
        Self.identifierPrefix + "\(group).\(Int(outageStart.timeIntervalSince1970))"
    }

    var warningDate: Date { outageStart.addingTimeInterval(-Self.leadTime) }

    static func upcoming(in schedule: Schedule?, group: String, now: Date) -> [OutageReminder] {
        guard let schedule, Schedule.groups.contains(group) else { return [] }

        let today = Schedule.calendar.startOfDay(for: now)
        let tomorrow = Schedule.calendar.date(byAdding: .day, value: 1, to: today)!
        let outages = [today, tomorrow].flatMap { day -> [Outage] in
            guard case let .scheduled(outages) = schedule.group(group, on: day) else { return [] }
            return outages
        }.sorted { $0.start < $1.start }

        var endOfOutage = Date.distantPast
        var reminders: [OutageReminder] = []
        for outage in outages {
            if outage.start > endOfOutage, outage.start > now {
                reminders.append(OutageReminder(group: group, outageStart: outage.start))
            }
            endOfOutage = max(endOfOutage, outage.end)
        }
        return reminders
    }
}
