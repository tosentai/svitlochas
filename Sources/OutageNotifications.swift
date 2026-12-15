import UserNotifications

@MainActor
final class OutageNotifications: NSObject, UNUserNotificationCenterDelegate {
    enum Status {
        case off
        case active
        case needsPermission
        case unavailable
    }

    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func synchronize(
        schedule: Schedule?, group: String, enabled: Bool, requestPermission: Bool
    ) async -> Status {
        let settings = await center.notificationSettings()
        var authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        if enabled, requestPermission, settings.authorizationStatus == .notDetermined {
            do {
                authorized = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                return .unavailable
            }
        }

        let now = Date.now
        let reminders = enabled && authorized ? OutageReminder.upcoming(in: schedule, group: group, now: now) : []
        let desired = Set(reminders.map(\.identifier))
        let pending = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(OutageReminder.identifierPrefix) }
        let outdated = pending.filter { !desired.contains($0) }
        if !outdated.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: outdated)
        }
        guard enabled else { return .off }
        guard authorized else { return .needsPermission }

        let existing = Set(pending)
        var failed = false
        for reminder in reminders where !existing.contains(reminder.identifier) && reminder.warningDate > .now {
            do {
                try await center.add(Self.request(for: reminder))
            } catch {
                failed = true
            }
        }
        return failed ? .unavailable : .active
    }

    static func request(for reminder: OutageReminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Відключення за 15 хвилин"
        let time = Schedule.format(reminder.outageStart, as: "HH:mm")
        content.body = "Підчерга \(reminder.group). За графіком Рівнеобленерго відключення почнеться о \(time) за київським часом."
        content.sound = .default

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let date = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .timeZone], from: reminder.warningDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
        return UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
