import Foundation

struct Answer: Codable, Sendable {
    let index: Index
    let received: Date
    var staleAt: Date { received.addingTimeInterval(3600) }

    // Supply changes ahead of time in case WidgetKit defers the next network update.
    func changes(_ dates: LocalDates) -> [Date] {
        // WidgetKit renders every entry before displaying the first one.
        let midnight = dates.adding(days: 1, to: dates.today)
        var boundaries = [staleAt, midnight]
        for product in Product.allCases {
            let report = index[product]
            if let until = report.claim?.until, until <= midnight { boundaries.append(until) }
        }
        return [dates.now] + Set(boundaries.filter { $0 > dates.now }).sorted()
    }
}

struct SavedIndex: Codable, Sendable {
    var answer: Answer?
    var events: [Event] = []
    var indexTag: String?
    var calendarTag: String?
    var nextCheck = Date.distantPast
    var nextCalendar = Date.distantPast
    var hasCalendar = false

    // If the next regular poll would fall just before a promise, defer that
    // poll until just after it. Never go earlier than the feed permits.
    var reloadDate: Date {
        guard let answer else { return nextCheck }
        let interval = TimeInterval(answer.index.checkAgainAfter)
        let promises = Product.allCases.compactMap { answer.index[$0].next }
        guard let due = promises.filter({ $0 >= nextCheck }).min(),
              due.timeIntervalSince(nextCheck) < interval else { return nextCheck }
        return due.addingTimeInterval(1)
    }

    struct Response: Sendable {
        let status: Int
        let data: Data
        var tag: String?
        var retryAfter: TimeInterval?
    }
    typealias Request = @Sendable (_ file: String, _ tag: String?) async throws -> Response

    mutating func refresh(at now: Date, request: Request) async {
        guard now >= nextCheck else { return }
        let wait = TimeInterval(answer?.index.checkAgainAfter ?? 300)
        nextCheck = now.addingTimeInterval(wait)
        do {
            let response = try await request("resets.json", indexTag)
            let index: Index
            switch response.status {
            case 304:
                guard let previous = answer else { return }
                index = previous.index
            case 200:
                index = try Index.parse(response.data)
                indexTag = response.tag
            default:
                nextCheck = now.addingTimeInterval(max(wait, response.retryAfter ?? 0))
                return
            }
            answer = Answer(index: index, received: now)
            nextCheck = now.addingTimeInterval(TimeInterval(index.checkAgainAfter))
            if now >= nextCalendar {
                nextCalendar = now.addingTimeInterval(3600)
                if let calendar = try? await request("resets.ics", calendarTag) {
                    if calendar.status == 200, let history = try? Index.calendarEvents(calendar.data) {
                        // The calendar omits some banked resets with no timestamp.
                        let cutoff = LocalDates(now).adding(days: -30, to: now)
                        let dayOnly = events.filter {
                            $0.reset.at == nil && ($0.reset.date(LocalDates(now)) ?? .distantPast) >= cutoff
                        }
                        events = history
                        appendMissing(dayOnly)
                        calendarTag = calendar.tag
                        hasCalendar = true
                    } else if let retry = calendar.retryAfter {
                        nextCalendar = now.addingTimeInterval(max(3600, retry))
                    }
                }
            }
            appendMissing(index.latest)
        } catch {
            // A malformed file or a transport error must not replace the saved answer.
        }
    }

    private mutating func appendMissing(_ records: [Event]) {
        let utc = LocalDates(.now, zone: .gmt)
        for event in records {
            let found = events.contains { existing in
                guard existing.product == event.product else { return false }
                if let at = event.reset.at, let other = existing.reset.at { return at == other }
                guard let date = event.reset.date(utc), let other = existing.reset.date(utc) else { return false }
                return utc.calendar.isDate(date, inSameDayAs: other)
            }
            if !found { events.append(event) }
        }
    }
}

actor ResetStore {
    static let shared = ResetStore()
    private let file: URL
    private var saved: SavedIndex
    private var pending: Task<SavedIndex, Never>?

    init() {
        file = URL.applicationSupportDirectory.appending(path: "reset-index.json")
        saved = (try? JSONDecoder().decode(SavedIndex.self, from: Data(contentsOf: file))) ?? SavedIndex()
    }

    func load() async -> SavedIndex {
        if let pending { return await pending.value }
        let now = Date()
        guard now >= saved.nextCheck else { return saved }
        let task = Task { [saved, file] in
            var result = saved
            await result.refresh(at: now, request: Self.fetch)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(result).write(to: file, options: .atomic)
            return result
        }
        pending = task
        saved = await task.value
        pending = nil
        return saved
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 12
        return URLSession(configuration: configuration)
    }()

    private static func fetch(_ name: String, tag: String?) async throws -> SavedIndex.Response {
        let url = URL(string: "https://theresetcompany.ai/api/v1/")!.appending(path: name)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue(tag, forHTTPHeaderField: "If-None-Match")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Index.Invalid.data }
        return .init(status: http.statusCode, data: data, tag: http.value(forHTTPHeaderField: "ETag"),
                     retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init))
    }
}
