import Foundation

enum Product: String, CaseIterable, Codable, Sendable {
    case codex = "Codex", claude = "Claude", gemini = "Gemini"
}

struct LocalDates {
    let now: Date
    let calendar: Calendar

    init(_ now: Date, zone: TimeZone = .current) {
        self.now = now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        self.calendar = calendar
    }

    var today: Date { calendar.startOfDay(for: now) }
    func adding(days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }
    func isToday(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: now) }

    // Keep a day with no time on its stated date, including west of UTC.
    func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard day.count == 10, parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              format(date, "yyyy-MM-dd") == day else { return nil }
        return date
    }

    func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = pattern
        return f.string(from: date)
    }

    func time(_ date: Date) -> String { format(date, "HH:mm") }
    func short(_ date: Date) -> String { format(date, "d MMM") }
    func headline(_ date: Date) -> String {
        if isToday(date) { return "Today" }
        if calendar.isDate(date, inSameDayAs: adding(days: 1, to: today)) { return "Tomorrow" }
        return format(date, "EEE d MMM")
    }
    func updated(_ date: Date) -> String {
        "Updated " + (date >= adding(days: -6, to: today) ? format(date, "EEE HH:mm") : short(date))
    }
}

struct ResetRecord: Codable, Equatable, Sendable {
    let at: Date?
    let day: String?
    let type: Kind
    enum Kind: String, Codable {
        case automatic, banked, unknown
        init(from decoder: Decoder) throws {
            let word = try decoder.singleValueContainer().decode(String.self)
            self = Self(rawValue: word) ?? .unknown
        }
    }

    func date(_ dates: LocalDates) -> Date? { at ?? day.flatMap(dates.date) }
    func detail(_ dates: LocalDates) -> String {
        type == .banked ? "Banked" : at.map(dates.time) ?? ""
    }
}

struct Event: Codable, Equatable, Sendable {
    let product: Product
    let reset: ResetRecord
}

struct Index: Codable, Sendable {
    let version: Int
    let checkAgainAfter: Int
    let codex, claude, antigravity: Report

    struct Report: Codable, Sendable {
        enum Status: String, Codable {
            case none, announced, overdue, estimate
            init(from decoder: Decoder) throws {
                let word = try decoder.singleValueContainer().decode(String.self)
                self = Self(rawValue: word) ?? .none
            }
        }
        struct Claim: Codable { let until: Date }
        struct Estimate: Codable {
            let from, to: String
            func bounds(_ dates: LocalDates) -> ClosedRange<Date>? {
                guard let start = Index.instant(from) ?? dates.date(from),
                      let end = Index.instant(to) ?? dates.date(to), end >= start else { return nil }
                return start...end
            }
        }
        let status: Status
        let next: Date?
        let checked: Date?
        let estimate: Estimate?
        let last: ResetRecord?
        let claim: Claim?
    }

    subscript(_ product: Product) -> Report {
        switch product {
        case .codex: codex
        case .claude: claude
        case .gemini: antigravity
        }
    }

    static func instant(_ string: String) -> Date? {
        (try? Date(string, strategy: .iso8601))
            ?? (try? Date(string, strategy: .iso8601.time(includingFractionalSeconds: true)))
    }

    enum Invalid: Error { case data }

    static func parse(_ data: Data) throws -> Index {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { d in
            let string = try d.singleValueContainer().decode(String.self)
            guard let date = instant(string) else { throw Invalid.data }
            return date
        }
        let index = try decoder.decode(Self.self, from: data)
        guard index.version == 1, index.checkAgainAfter > 0 else { throw Invalid.data }
        let dates = LocalDates(Date())
        for product in Product.allCases {
            let entry = index[product]
            if let last = entry.last, last.date(dates) == nil { throw Invalid.data }
            if entry.status == .overdue && entry.next == nil { throw Invalid.data }
            if entry.status == .estimate && entry.estimate?.bounds(dates) == nil { throw Invalid.data }
        }
        return index
    }

    // The calendar includes scheduled resets as well as confirmed events.
    // Only the exact past-event titles belong in the history.
    static func calendarEvents(_ data: Data) throws -> [Event] {
        let text = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")
        guard text.hasPrefix("BEGIN:VCALENDAR\n"), text.contains("\nEND:VCALENDAR") else {
            throw Invalid.data
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .gmt
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        var events = [Event]()
        for item in text.components(separatedBy: "BEGIN:VEVENT\n").dropFirst() {
            let lines = item.split(separator: "\n").prefix { $0 != "END:VEVENT" }
            guard let title = lines.first(where: { $0.hasPrefix("SUMMARY:") })?.dropFirst(8),
                  let start = lines.first(where: { $0.hasPrefix("DTSTART") }) else { throw Invalid.data }
            let fields = title.split(separator: " ")
            guard let name = fields.first,
                  let product = name == "Antigravity" ? .gemini : Product(rawValue: String(name)),
                  title == "\(name) reset" || title == "\(name) banked reset" else { continue }
            let type: ResetRecord.Kind = title.hasSuffix("banked reset") ? .banked : .automatic
            let reset: ResetRecord
            if start.hasPrefix("DTSTART;VALUE=DATE:"), start.suffix(8).allSatisfy(\.isNumber) {
                let d = start.suffix(8)
                let day = "\(d.prefix(4))-\(d.dropFirst(4).prefix(2))-\(d.suffix(2))"
                guard LocalDates(Date()).date(day) != nil else { throw Invalid.data }
                reset = ResetRecord(at: nil, day: day, type: type)
            } else {
                guard start.hasPrefix("DTSTART:"), let date = formatter.date(from: String(start.dropFirst(8))) else {
                    throw Invalid.data
                }
                reset = ResetRecord(at: date, day: nil, type: type)
            }
            events.append(Event(product: product, reset: reset))
        }
        guard !events.isEmpty else { throw Invalid.data }
        return events
    }

    var latest: [Event] {
        Product.allCases.compactMap { product in
            self[product].last.map { Event(product: product, reset: $0) }
        }
    }
}
