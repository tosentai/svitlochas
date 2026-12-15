import SwiftUI

struct SchedulePanel: View {
    static let width: CGFloat = 378

    @ObservedObject var app: SvitloApp
    @Environment(\.colorScheme) private var colorScheme

    private var accent: Color {
        colorScheme == .dark ? Color(red: 1, green: 0.76, blue: 0.35)
            : Color(red: 0.49, green: 0.28, blue: 0.05)
    }

    private var todaySchedule: GroupSchedule { app.schedule(on: app.today) }
    private var tomorrowSchedule: GroupSchedule { app.schedule(on: app.tomorrow) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if app.group.isEmpty {
                emptyState
            } else {
                featuredSchedule
                scheduleDetails
            }
            Divider()
            footer
        }
        .padding(18)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .tint(accent)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 38, height: 38)
                .background(accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Світлочас")
                    .font(.system(size: 18, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Рівненська область")
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.70))
            }

            Spacer(minLength: 8)
            groupMenu
        }
    }

    private var groupMenu: some View {
        Menu {
            ForEach(Schedule.groups, id: \.self) { group in
                Button {
                    app.selectGroup(group)
                } label: {
                    if group == app.group {
                        Label("Підчерга \(group)", systemImage: "checkmark")
                    } else {
                        Text("Підчерга \(group)")
                    }
                }
            }
        } label: {
            Text(app.group.isEmpty ? "Обрати підчергу" : "Підчерга \(app.group)")
                .fontWeight(.medium)
        }
        .fixedSize()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Оберіть свою підчергу")
                .font(.system(size: 21, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text("У меню вище виберіть підчергу від 1.1 до 6.2, щоб побачити графік.")
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.70))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
    }

    private var featuredSchedule: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let featured = app.featuredOutage {
                let day = featured.timing == .tomorrow ? app.tomorrow : app.today
                Label(outageTitle(featured.timing), systemImage: featured.timing == .inProgress ? "bolt.slash.fill" : "clock")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                Text(timeRange(featured.outage, on: day))
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Text("\(Schedule.format(day, as: "d MMMM")) · плановий графік")
                    .font(.system(size: 12))
                    .foregroundStyle(.primary.opacity(0.70))
            } else {
                let info = status
                Label(info.title, systemImage: info.icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                Text(info.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary.opacity(0.70))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
        .accessibilityElement(children: .combine)
    }

    private var scheduleDetails: some View {
        let content = VStack(alignment: .leading, spacing: 12) {
            daySection("Сьогодні", date: app.today, schedule: todaySchedule)
            Divider()
            daySection("Завтра", date: app.tomorrow, schedule: tomorrowSchedule)
        }
        return ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }
        }
        .frame(maxHeight: 246)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func daySection(_ title: String, date: Date, schedule: GroupSchedule) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(Schedule.format(date, as: "d MMMM"))
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.70))
            }

            switch schedule {
            case .scheduled(let outages):
                if outages.isEmpty {
                    scheduleMessage("Відключень за графіком немає", icon: "checkmark.circle")
                } else {
                    ScheduleTimeline(outages: outages, date: date, now: app.now, accent: accent)
                        .accessibilityHidden(true)
                    let rows = [GridItem(.adaptive(minimum: 98), spacing: 6, alignment: .leading)]
                    LazyVGrid(columns: rows, alignment: .leading, spacing: 6) {
                        ForEach(outages.indices, id: \.self) { index in
                            Label(timeRange(outages[index], on: date), systemImage: "bolt.slash")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                }
            case .pending:
                scheduleMessage("Графік очікується", icon: "clock")
            case .unavailable:
                scheduleMessage("Графік недоступний", icon: "calendar.badge.exclamationmark")
            }
        }
    }

    private func scheduleMessage(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 12))
            .foregroundStyle(.primary.opacity(0.70))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                if app.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                }
                Text(refreshStatus)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.70))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button {
                    app.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 22)
                }
                .buttonStyle(.borderless)
                .disabled(app.isRefreshing)
                .help("Оновити графік")
                .accessibilityLabel("Оновити графік")

                Menu {
                    Toggle("Сповіщення за 15 хв", isOn: Binding(
                        get: { app.notificationsEnabled },
                        set: { app.setNotificationsEnabled($0) }
                    ))
                    Divider()
                    Button {
                        NSWorkspace.shared.open(Schedule.source)
                    } label: {
                        Label("Відкрити сайт Рівнеобленерго", systemImage: "arrow.up.right")
                    }
                    Divider()
                    Button("Вийти") { NSApp.terminate(nil) }
                        .keyboardShortcut("q")
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 26, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Додаткові дії")
                .accessibilityLabel("Додаткові дії")
            }
            if app.notificationsEnabled, let notificationMessage {
                Text(notificationMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.70))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Зроблено tosentai")
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.70))
        }
    }

    private var notificationMessage: String? {
        switch app.notificationStatus {
        case .needsPermission: return "Дозвольте сповіщення в параметрах macOS."
        case .unavailable: return "Сповіщення не вдалося запланувати."
        case .off, .active: return nil
        }
    }

    private var refreshStatus: String {
        if app.isRefreshing { return "Оновлення графіка…" }
        if app.refreshFailed {
            return app.schedule == nil ? "Оновлення недоступне" : "Оновлення недоступне · збережений графік"
        }
        if let schedule = app.schedule {
            return "Отримано \(Schedule.format(schedule.fetchedAt, as: "dd.MM HH:mm")) · київський час"
        }
        return "Київський час"
    }

    private func outageTitle(_ timing: SvitloApp.OutageTiming) -> String {
        switch timing {
        case .inProgress: return "Планове відключення зараз"
        case .laterToday: return "Наступне відключення"
        case .tomorrow: return "Відключення завтра"
        }
    }

    private var status: (title: String, detail: String, icon: String) {
        switch todaySchedule {
        case .scheduled:
            return ("На сьогодні все", "Більше відключень за графіком немає.", "checkmark.circle")
        case .pending:
            return ("Графік очікується", "Рівнеобленерго ще не оприлюднило години.", "clock")
        case .unavailable:
            if app.isRefreshing {
                return ("Завантажуємо графік", "Запитуємо дані в Рівнеобленерго.", "arrow.clockwise")
            }
            return ("Графік недоступний", "Спробуйте оновити дані або відкрийте сайт Рівнеобленерго.", "calendar.badge.exclamationmark")
        }
    }

    private func timeRange(_ outage: Outage, on date: Date) -> String {
        let start = Schedule.format(outage.start, as: "HH:mm")
        let end = Schedule.calendar.isDate(outage.end, inSameDayAs: date)
            ? Schedule.format(outage.end, as: "HH:mm") : "24:00"
        return "\(start)–\(end)"
    }
}

private struct ScheduleTimeline: View {
    let outages: [Outage]
    let date: Date
    let now: Date
    let accent: Color

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.primary.opacity(0.10))
                    ForEach(outages.indices, id: \.self) { index in
                        let start = fraction(at: outages[index].start) * width
                        let end = fraction(at: outages[index].end) * width
                        Capsule()
                            .fill(accent)
                            .frame(width: max(end - start, 0))
                            .offset(x: start)
                    }
                    if Schedule.calendar.isDate(now, inSameDayAs: date) {
                        Capsule()
                            .fill(.primary)
                            .frame(width: 2, height: 13)
                            .offset(x: min(max(fraction(at: now) * width - 1, 0), width - 2))
                    }
                }
            }
            .frame(height: 7)
            .padding(.vertical, 3)

            HStack {
                Text("00")
                Spacer()
                Text("06")
                Spacer()
                Text("12")
                Spacer()
                Text("18")
                Spacer()
                Text("24")
            }
            .font(.system(size: 10))
            .monospacedDigit()
            .foregroundStyle(.primary.opacity(0.70))
        }
    }

    private func fraction(at time: Date) -> CGFloat {
        guard Schedule.calendar.isDate(time, inSameDayAs: date) else {
            return time < date ? 0 : 1
        }
        let clock = Schedule.calendar.dateComponents([.hour, .minute], from: time)
        return CGFloat((clock.hour ?? 0) * 60 + (clock.minute ?? 0)) / 1440
    }
}
