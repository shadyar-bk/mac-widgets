import Foundation

extension ResetRow {
    mutating func configureColumn(dates: LocalDates, small: Bool, lastDay: Date?) {
        switch status {
        case .none where idle:
            last = label
            if small, let lastDay {
                label = dates.format(lastDay, "MMM")
                value = dates.format(lastDay, "d")
            } else {
                label = "Last reset"
            }
        case .announced(let date) where small:
            if label == "Announced" {
                label = ""
            } else if dates.isToday(date) {
                label = "Today"
            } else if date > dates.today && date < dates.adding(days: 7, to: dates.today) {
                label = dates.format(date, "EEE")
            } else {
                label = dates.short(date)
            }
            value = dates.time(date)
        case .soon where small:
            label = ""
        case .claim(let date):
            label = small ? "Claim" : "Claim by"
            value = dates.time(date)
            if !dates.isToday(date) && !small { label += " " + dates.short(date) }
        case .late(let date):
            label = small ? "Late" : "Late since"
            value = dates.time(date)
            if !dates.isToday(date) && !small { label += " " + dates.format(date, "EEE") }
        case .done where small:
            label = "Reset"
            if value == "Banked" { value = "Today" }
        case .estimate(let range):
            label = small ? "" : "Estimate"
            value = small ? "–" : range
        default: break
        }
    }
}

struct ResetMonth {
    struct Week {
        let label: String
        let entries: [Product: [HistoryLine]]
    }

    // Offsets refer to the same 30-day window as Row. Weeks start on Monday.
    let firstDay: Int
    let leading: Int
    let numbers: [String]
    var weeks = [Week]()

    init(dates: LocalDates, events: [Event], tall: Bool) {
        let start = dates.adding(days: -29, to: dates.today)
        let offset = (dates.calendar.component(.weekday, from: start) + 5) % 7
        // A Sunday start spans six weeks. Show and count only the newest five.
        firstDay = offset == 6 ? 1 : 0
        leading = offset == 6 ? 0 : offset
        let days = (0..<30).map { dates.adding(days: $0, to: start) }
        numbers = days.map { String(dates.calendar.component(.day, from: $0)) }
        guard tall else { return }
        let ordered = events.compactMap { event in
            event.reset.date(dates).map { (event, $0) }
        }.sorted { $0.1 > $1.1 }
        for index in (0..<5).reversed() {
            let from = max(firstDay, firstDay + index * 7 - leading)
            let through = min(29, firstDay + index * 7 - leading + 6)
            let begin = days[from], end = days[through]
            let sameMonth = dates.calendar.isDate(begin, equalTo: end, toGranularity: .month)
            let label = from == through ? dates.short(end) :
                (sameMonth ? numbers[from] + "–" : dates.short(begin) + " – ") + dates.short(end)
            let exclusive = dates.adding(days: 1, to: end)
            var entries = [Product: [HistoryLine]]()
            for (event, date) in ordered where date >= begin && date < exclusive && date <= dates.now {
                let item = HistoryLine(product: event.product, day: dates.format(date, "d"),
                    month: dates.format(date, "MMM"), detail: event.reset.detail(dates),
                    banked: event.reset.type == .banked)
                entries[event.product, default: []].append(item)
            }
            weeks.append(Week(label: label, entries: entries))
        }
    }

    func day(week: Int, weekday: Int) -> Int? {
        let offset = firstDay + week * 7 + weekday - leading
        return (firstDay..<30).contains(offset) ? offset : nil
    }
}
