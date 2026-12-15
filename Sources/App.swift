import AppKit
import SwiftUI

@main
@MainActor
final class SvitloApp: NSObject, NSApplicationDelegate, ObservableObject {
    enum OutageTiming {
        case inProgress
        case laterToday
        case tomorrow
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let defaults = UserDefaults.standard
    private let notifications = OutageNotifications()
    private var notificationUpdate: Task<Void, Never>?
    @Published private(set) var schedule: Schedule?
    @Published private(set) var group = ""
    @Published private(set) var isRefreshing = false
    @Published private(set) var refreshFailed = false
    @Published private(set) var now = Date.now
    @Published private(set) var notificationsEnabled = false
    @Published private(set) var notificationStatus: OutageNotifications.Status = .off
    private var refreshTimer: Timer?
    private var displayTimer: Timer?

    var today: Date { Schedule.calendar.startOfDay(for: now) }
    var tomorrow: Date { Schedule.calendar.date(byAdding: .day, value: 1, to: today)! }

    static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let delegate = SvitloApp()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        notificationsEnabled = defaults.bool(forKey: "notificationsEnabled")
        group = defaults.string(forKey: "group") ?? ""
        if !Schedule.groups.contains(group) { group = "" }
        if let data = defaults.data(forKey: "schedule") {
            schedule = try? JSONDecoder().decode(Schedule.self, from: data)
        }

        let icon = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "Світлочас")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)

        configurePanel()

        updateDisplay()
        syncNotifications()
        refresh()
        refreshTimer = Timer.scheduledTimer(timeInterval: 300, target: self,
            selector: #selector(refresh), userInfo: nil, repeats: true)
        displayTimer = Timer.scheduledTimer(timeInterval: 30, target: self,
            selector: #selector(updateDisplay), userInfo: nil, repeats: true)
    }

    private func configurePanel() {
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: SchedulePanel(app: self))
    }

    private func resizePanel() {
        guard let controller = popover.contentViewController as? NSHostingController<SchedulePanel> else { return }
        let size = controller.sizeThatFits(in: CGSize(width: SchedulePanel.width, height: CGFloat.greatestFiniteMagnitude))
        if popover.contentSize != size {
            popover.contentSize = size
        }
    }

    @objc private func togglePanel() {
        if popover.isShown {
            popover.animates = false
            popover.close()
            return
        }
        guard let button = statusItem.button else { return }
        updateDisplay()
        resizePanel()
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        if notificationsEnabled { syncNotifications() }
    }

    @objc func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true

        Task {
            defer {
                isRefreshing = false
                updateDisplay()
            }
            do {
                let request = URLRequest(url: Schedule.source, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse,
                      (200..<300).contains(httpResponse.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                let updated = try ScheduleParser.parse(String(decoding: data, as: UTF8.self))
                schedule = updated
                if notificationsEnabled { syncNotifications() }
                defaults.set(try JSONEncoder().encode(updated), forKey: "schedule")
                refreshFailed = false
            } catch {
                refreshFailed = true
            }
        }
    }

    @objc private func updateDisplay() {
        now = .now
        let title = statusTitle()
        statusItem.button?.title = title
        statusItem.button?.toolTip = group.isEmpty ? "Світлочас · оберіть підчергу" : "Світлочас · підчерга \(group)"
        statusItem.button?.setAccessibilityLabel(title.isEmpty ? "Світлочас" : "Світлочас, за графіком \(title)")
        if popover.isShown {
            DispatchQueue.main.async { [weak self] in self?.resizePanel() }
        }
    }

    func selectGroup(_ selected: String) {
        guard Schedule.groups.contains(selected) else { return }
        group = selected
        defaults.set(selected, forKey: "group")
        updateDisplay()
        if notificationsEnabled { syncNotifications() }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        notificationsEnabled = enabled
        defaults.set(enabled, forKey: "notificationsEnabled")
        syncNotifications(requestPermission: enabled)
    }

    private func syncNotifications(requestPermission: Bool = false) {
        let previous = notificationUpdate
        notificationUpdate = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            self.notificationStatus = await self.notifications.synchronize(
                schedule: self.schedule, group: self.group,
                enabled: self.notificationsEnabled, requestPermission: requestPermission
            )
            self.updateDisplay()
        }
    }

    func schedule(on date: Date) -> GroupSchedule {
        schedule?.group(group, on: date) ?? .unavailable
    }

    var featuredOutage: (outage: Outage, timing: OutageTiming)? {
        guard case let .scheduled(outages) = schedule(on: today) else { return nil }
        if let current = outages.first(where: { $0.start <= now && now < $0.end }) {
            return (current, .inProgress)
        }
        if let next = outages.first(where: { $0.start > now }) {
            return (next, .laterToday)
        }
        if case let .scheduled(outages) = schedule(on: tomorrow), let next = outages.first {
            return (next, .tomorrow)
        }
        return nil
    }

    private func statusTitle() -> String {
        guard !group.isEmpty else { return "" }
        guard case .scheduled = schedule(on: today) else { return "?" }
        guard let featuredOutage else { return "" }
        switch featuredOutage.timing {
        case .inProgress:
            return "до \(Schedule.format(featuredOutage.outage.end, as: "HH:mm"))"
        case .laterToday:
            return Schedule.format(featuredOutage.outage.start, as: "HH:mm")
        case .tomorrow:
            return "завтра \(Schedule.format(featuredOutage.outage.start, as: "HH:mm"))"
        }
    }
}
