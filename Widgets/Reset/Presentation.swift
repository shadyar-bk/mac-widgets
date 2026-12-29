import Foundation

enum ResetSize: String, CaseIterable {
    case small, medium, large, wide, tall
}

enum ResetStatus: Equatable {
    case none, announced(Date), soon, late(Date), claim(Date), estimate(String), done, loading

    init(_ report: Index.Report, _ dates: LocalDates) {
        if let end = report.claim?.until, end > dates.now {
            self = .claim(end)
        } else if report.status == .announced || report.status == .overdue {
            if let next = report.next {
                if report.status == .overdue {
                    self = .late(next)
                } else if let reset = report.last?.at, reset >= next, reset <= dates.now {
                    self = dates.isToday(reset) ? .done : .none
                } else if let checked = report.checked, checked > next {
                    self = .late(next)
                } else {
                    // Even a fresh download can contain a pre-deadline observation.
                    self = .announced(next)
                }
            } else {
                self = .soon
            }
        } else if let last = report.last?.date(dates), dates.isToday(last) {
            self = .done
        } else if report.status == .estimate, let range = report.estimate?.bounds(dates),
                  dates.calendar.startOfDay(for: range.upperBound) >= dates.today {
            let start = range.lowerBound, end = range.upperBound
            if dates.calendar.isDate(start, inSameDayAs: end) {
                self = .estimate(dates.short(end))
            } else if dates.calendar.isDate(start, equalTo: end, toGranularity: .month) {
                self = .estimate(dates.format(start, "d") + "–" + dates.short(end))
            } else {
                self = .estimate(dates.short(start) + " – " + dates.short(end))
            }
        } else {
            self = .none
        }
    }
}

struct ResetRow {
    let product: Product
    var status: ResetStatus
    var value = ""
    var label = ""
    var last = ""
    var symbol: String?
    var idle = false
    var days = Set<Int>()
    var count = 0
    var dueToday = false

    var warning: Bool {
        switch status {
        case .claim, .late: true
        default: false
        }
    }
    var prominent: Bool {
        switch status {
        case .announced, .soon, .late, .claim: true
        default: false
        }
    }
}

struct HistoryLine {
    let product: Product
    let day, month, detail: String
    let banked: Bool
}

struct Presentation {
    var title = ""
    var note = ""
    var rows = [ResetRow]()
    var history = [HistoryLine]()
    var old = false
    var loading = false
    var offline = false
    var partialHistory = false
    var showLastReset = false
    var month: ResetMonth?
    var quiet: Bool { title == "Not announced" }

    init(saved: SavedIndex?, dates: LocalDates, size: ResetSize, style: ResetStyle = .row) {
        if style == .column && size != .small && size != .medium {
            month = ResetMonth(dates: dates, events: saved?.events ?? [], tall: size == .tall)
        }
        guard let saved else {
            loading = true
            rows = Product.allCases.map { ResetRow(product: $0, status: .loading) }
            return
        }
        guard let answer = saved.answer else { offline = true; return }
        let index = answer.index
        old = dates.now >= answer.staleAt
        partialHistory = !saved.hasCalendar
        let statuses = Product.allCases.map { ResetStatus(index[$0], dates) }
        let idle = statuses.allSatisfy { $0 == .none }
        var claims = [Date](), promises = [Date]()
        var late = false, estimate: String?
        for status in statuses {
            switch status {
            case .claim(let end): claims.append(end)
            case .late: late = true
            case .announced(let date): promises.append(date)
            case .estimate(let range): estimate = range
            default: break
            }
        }
        var headlineDate: Date?
        if let end = claims.min() {
            title = "Claim by " + (dates.isToday(end) ? dates.time(end) : dates.short(end))
        } else if late {
            title = "Late"
        } else if let first = promises.min() {
            title = dates.headline(first)
            headlineDate = first
        } else if statuses.contains(.soon) {
            title = "Soon"
        } else if statuses.contains(.done) {
            title = "Reset today"
        } else {
            title = "Not announced"
        }
        if old {
            note = dates.updated(answer.received)
            showLastReset = idle && (style == .row || size == .small)
        }
        else if let estimate, size == .small {
            note = (style == .row ? "Estimate " : "Codex estimate\n") + estimate
        }
        else if idle && (style == .row || size == .small) { note = "Last reset" }

        let start = dates.adding(days: -29, to: dates.today)
        let events = saved.events.compactMap { event -> (Event, Date)? in
            guard let date = event.reset.date(dates), date >= start, date <= dates.now else { return nil }
            return (event, date)
        }.sorted { $0.1 > $1.1 }
        var previous: Date?
        for (event, date) in events.prefix(size == .tall && style == .row ? 16 : 0) {
            let sameDay = previous.map { dates.calendar.isDate($0, inSameDayAs: date) } ?? false
            let today = dates.isToday(date)
            history.append(HistoryLine(product: event.product,
                day: sameDay || today ? "" : dates.format(date, "d"),
                month: sameDay ? "" : (today ? "Today" : dates.format(date, "MMM")),
                detail: event.reset.detail(dates), banked: event.reset.type == .banked))
            previous = date
        }
        for (product, status) in zip(Product.allCases, statuses) {
            var row = ResetRow(product: product, status: status, idle: idle)
            let last = index[product].last
            let lastDay = last?.date(dates).map(dates.short)
            let detail = last?.detail(dates) ?? ""
            if !idle, status != .done, let lastDay {
                row.last = "Last " + lastDay + (size == .wide && style == .row && !detail.isEmpty ? ", " + detail : "")
            }
            let small = size == .small
            let compactDates = style == .row && size == .medium
            switch status {
            case .none where idle:
                row.value = lastDay ?? "–"
                row.label = detail
            case .none:
                row.value = small ? "–" : "Not announced"
            case .announced(let next):
                let sharedDay = headlineDate.map { dates.calendar.isDate($0, inSameDayAs: next) } ?? false
                row.value = small && !sharedDay && !dates.isToday(next) ? dates.short(next) : dates.time(next)
                row.label = sharedDay ? "Announced" : dates.headline(next)
                row.dueToday = dates.isToday(next)
            case .soon:
                row.value = "Soon"
                row.label = "Announced"
            case .claim(let end):
                row.symbol = "hourglass"
                row.value = small ? (dates.isToday(end) ? dates.time(end) : dates.short(end)) : "Claim"
                row.label = "By " + (dates.isToday(end) ? dates.time(end) : dates.format(end, compactDates ? "d MMM" : "d MMM, HH:mm"))
            case .late(let time):
                row.symbol = "exclamationmark.triangle.fill"
                row.value = small ? (dates.isToday(time) ? dates.time(time) : dates.short(time)) : "Late"
                let recent = time >= dates.adding(days: -6, to: dates.today)
                let earlier = compactDates ? (recent ? "EEE" : "d MMM") : "EEE HH:mm"
                row.label = "Since " + (dates.isToday(time) ? dates.time(time) : dates.format(time, earlier))
            case .estimate(let range):
                row.value = "Estimate"
                row.label = range
            case .done:
                row.symbol = "checkmark"
                row.value = last?.at.map(dates.time) ?? (detail.isEmpty ? "Today" : detail)
                row.label = "Reset today"
            case .loading: break
            }
            if style == .column {
                row.configureColumn(dates: dates, small: small, lastDay: last?.date(dates))
            }
            for (event, date) in events where event.product == product {
                let day = dates.calendar.dateComponents([.day], from: start, to: dates.calendar.startOfDay(for: date)).day!
                if let month, day < month.firstDay { continue }
                row.days.insert(day)
                row.count += 1
            }
            rows.append(row)
        }
    }
}
