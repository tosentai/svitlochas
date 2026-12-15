import Foundation

@main
struct ScheduleTests {
    static func main() throws {
        let groups = Array(Schedule.groups.reversed())
        let header = row(["Підчерга"] + groups)
        let today = row(["15.12.2026"] + groups.map { group in
            switch group {
            case "1.1": return "<p>06:00&nbsp;&ndash; 10:00</p><p>21:00 – 24:00</p>"
            case "1.2": return "Відключень немає"
            case "2.1": return ""
            default: return "10:00 - 14:00"
            }
        })
        let tomorrow = row(["16.12.2026"] + groups.map { _ in "Очікується" })
        let schedule = try ScheduleParser.parse("<table>\(header)\(today)\(tomorrow)</table>")
        let date = Schedule.calendar.date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let nextDay = Schedule.calendar.date(byAdding: .day, value: 1, to: date)!

        guard case let .scheduled(outages) = schedule.group("1.1", on: date) else {
            fatalError("Expected two scheduled outages")
        }
        precondition(outages.count == 2)
        precondition(Schedule.format(outages[0].start, as: "HH:mm") == "06:00")
        precondition(Schedule.format(outages[0].end, as: "HH:mm") == "10:00")
        precondition(outages[1].end == nextDay)
        precondition(schedule.group("1.2", on: date) == .scheduled([]))
        precondition(schedule.group("2.1", on: date) == .unavailable)
        precondition(schedule.group("6.2", on: nextDay) == .pending)
        precondition(schedule.group("6.2", on: nextDay.addingTimeInterval(86400)) == .unavailable)

        do {
            _ = try ScheduleParser.parse("<table>\(header)</table>")
            fatalError("Expected an error for a table without dates")
        } catch ScheduleParser.ParseError.missingSchedule {}

        let cached = try JSONDecoder().decode(Schedule.self, from: JSONEncoder().encode(schedule))
        precondition(cached.days == schedule.days)

        if CommandLine.arguments.count > 1 {
            let html = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
            let live = try ScheduleParser.parse(html)
            for group in Schedule.groups {
                guard case let .scheduled(intervals) = live.group(group, on: date), !intervals.isEmpty else {
                    fatalError("Expected live intervals for \(group)")
                }
                precondition(live.group(group, on: nextDay) == .pending)
            }
            print("Official HTML table parsed for all 12 groups")
        }
        print("Schedule checks passed")
    }

    private static func row(_ cells: [String]) -> String {
        "<tr>" + cells.map { "<td>\($0)</td>" }.joined() + "</tr>"
    }
}
