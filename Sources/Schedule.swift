import Foundation

struct Outage: Codable, Equatable {
    let start: Date
    let end: Date
}

enum GroupSchedule: Codable, Equatable {
    case scheduled([Outage])
    case pending
    case unavailable
}

struct Schedule: Codable {
    static let groups = (1...6).flatMap { queue in (1...2).map { "\(queue).\($0)" } }
    static let source = URL(string: "https://www.roe.vsei.ua/disconnections/")!
    static let timeZone = TimeZone(identifier: "Europe/Kyiv")!
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    let days: [Date: [String: GroupSchedule]]
    let fetchedAt: Date

    func group(_ group: String, on date: Date) -> GroupSchedule {
        days[Self.calendar.startOfDay(for: date)]?[group] ?? .unavailable
    }

    static func format(_ date: Date, as pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uk_UA")
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

enum ScheduleParser {
    enum ParseError: Error { case missingSchedule }

    static func parse(_ html: String, fetchedAt: Date = .now) throws -> Schedule {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "uk_UA")
        dateFormatter.calendar = Schedule.calendar
        dateFormatter.timeZone = Schedule.timeZone
        dateFormatter.dateFormat = "dd.MM.yyyy"

        for table in matches(#"<table\b[^>]*>(.*?)</table\s*>"#, in: html) {
            let rows = matches(#"<tr\b[^>]*>(.*?)</tr\s*>"#, in: table[0]).map { row in
                matches(#"<t[dh]\b[^>]*>(.*?)</t[dh]\s*>"#, in: row[0]).map { cell in
                    clean(cell[0])
                }
            }
            guard let header = rows.firstIndex(where: {
                $0.count == Schedule.groups.count + 1 && Set($0.dropFirst()) == Set(Schedule.groups)
            }) else { continue }

            let groups = rows[header].dropFirst()
            var days: [Date: [String: GroupSchedule]] = [:]
            for row in rows.dropFirst(header + 1) {
                guard row.count == groups.count + 1,
                      let day = dateFormatter.date(from: row[0]) else { continue }
                days[day] = Dictionary(uniqueKeysWithValues: zip(groups, row.dropFirst()).map { group, cell in
                    (group, parseCell(cell, day: day))
                })
            }
            if !days.isEmpty {
                return Schedule(days: days, fetchedAt: fetchedAt)
            }
        }
        throw ParseError.missingSchedule
    }

    private static func parseCell(_ cell: String, day: Date) -> GroupSchedule {
        let text = cell.lowercased()
        if text.contains("очікується") || text.contains("уточнюється") { return .pending }
        if ["відключень немає", "відключення не заплановані", "без відключень",
            "не застосовується", "графіки не застосовуються"].contains(text) {
            return .scheduled([])
        }

        let intervals = matches(#"(?<!\d)([01]?\d|2[0-4]):([0-5]\d)\s*[-–—−]\s*([01]?\d|2[0-4]):([0-5]\d)(?!\d)"#, in: text)
        guard !intervals.isEmpty else { return .unavailable }

        var outages: [Outage] = []
        for interval in intervals {
            guard let start = time(hour: interval[0], minute: interval[1], on: day),
                  let end = time(hour: interval[2], minute: interval[3], on: day),
                  end > start else { return .unavailable }
            outages.append(Outage(start: start, end: end))
        }
        return .scheduled(outages.sorted { $0.start < $1.start })
    }

    private static func time(hour: String, minute: String, on day: Date) -> Date? {
        guard let hour = Int(hour), let minute = Int(minute) else { return nil }
        if hour == 24 {
            guard minute == 0 else { return nil }
            return Schedule.calendar.date(byAdding: .day, value: 1, to: day)
        }
        return Schedule.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    private static func clean(_ html: String) -> String {
        html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)&(?:nbsp|#160|#xa0);"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)&(?:ndash|mdash|minus|#8211|#8212|#8722|#x2013|#x2014|#x2212);"#, with: "–", options: .regularExpression)
            .replacingOccurrences(of: #"[\s\u00a0]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func matches(_ pattern: String, in input: String) -> [[String]] {
        let regex = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
        return regex.matches(in: input, range: NSRange(input.startIndex..., in: input)).map { match in
            (1..<match.numberOfRanges).compactMap { index in
                Range(match.range(at: index), in: input).map { String(input[$0]) }
            }
        }
    }
}
