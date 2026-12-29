import SwiftUI

let sampleDates = LocalDates(Index.instant("2026-12-29T12:00:00Z")!, zone: .gmt)

struct Sample {
    let name: String
    let saved: SavedIndex?
    let feed: Data

    static func all() async throws -> [Self] {
        let folder = URL(filePath: "Tests/Samples", directoryHint: .isDirectory)
        let calendar = try Data(contentsOf: folder.appending(path: "history.ics"))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }
        var samples = [Self]()
        for file in files {
            let fixture = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
            let name = file.deletingPathExtension().lastPathComponent
            var saved = SavedIndex()
            if let loading = fixture["loading"] as? Bool {
                samples.append(Self(name: name, saved: loading ? nil : saved, feed: Data()))
            } else {
                let feed = try JSONSerialization.data(withJSONObject: fixture["feed"]!)
                let received = Index.instant(fixture["received"] as! String)!
                let unavailable = fixture["calendarUnavailable"] as? Bool == true
                await saved.refresh(at: received) { file, _ in
                    if unavailable && file == "resets.ics" { throw URLError(.timedOut) }
                    return .init(status: 200, data: file == "resets.json" ? feed : calendar, tag: "sample")
                }
                samples.append(Self(name: name, saved: saved, feed: feed))
            }
        }
        return samples
    }

    func view(_ dates: LocalDates = sampleDates, _ size: ResetSize = .large) -> Presentation {
        Presentation(saved: saved, dates: dates, size: size)
    }
}

@main
struct Checks {
    @MainActor static func main() async throws {
        await styles()
        let samples = try await Sample.all()
        let expected: [(String, [String])] = [
            ("Not announced", ["28 Dec", "21 Dec", "28 Dec"]),
            ("Today", ["21:00", "Not announced", "Not announced"]),
            ("Today", ["21:00", "18:00", "15:00"]),
            ("Today", ["21:00", "18:00", "Soon"]),
            ("Thu 31 Dec", ["Not announced", "18:00", "Not announced"]),
            ("Soon", ["Soon", "Not announced", "Soon"]),
            ("Today", ["21:00", "Not announced", "09:12"]),
            ("Reset today", ["03:04", "Not announced", "09:12"]),
            ("Claim by 23:59", ["Late", "Claim", "Not announced"]),
            ("Not announced", ["Estimate", "Not announced", "Not announced"]),
            ("", ["", "", ""]),
            ("Today", ["21:00", "Not announced", "Not announced"]),
            ("", []),
            ("Today", ["21:00", "Not announced", "Not announced"]),
            ("Not announced", ["28 Dec", "21 Dec", "28 Dec"]),
            ("Late", ["Late", "Not announced", "Not announced"]),
            ("Claim by 31 Dec", ["21:00", "Claim", "Not announced"]),
            ("Thu 31 Dec", ["18:00", "18:00", "Not announced"]),
            ("Reset today", ["Not announced", "Banked", "Not announced"]),
            ("Not announced", ["Estimate", "Not announced", "Not announced"])
        ]
        precondition(samples.count == expected.count)
        for (sample, (title, values)) in zip(samples, expected) {
            let state = sample.view()
            precondition(state.title == title && state.rows.map(\.value) == values, sample.name)
            precondition(state.loading == sample.name.hasSuffix("loading"))
            precondition(state.offline == sample.name.hasSuffix("offline"))
            precondition(state.old == sample.name.hasSuffix("old"))
        }
        let idle = samples[0].view(sampleDates, .tall)
        precondition(idle.rows.map(\.count) == [7, 1, 4] && idle.history.count == 12)
        precondition(idle.rows[1].label == "Banked" && idle.history[1].day.isEmpty)
        precondition(samples[1].view().rows[0].dueToday)
        precondition(samples[3].view().rows[1].label == "Tomorrow")
        precondition(samples[3].view(sampleDates, .small).rows[1].value == "30 Dec")
        precondition(samples[7].view().rows.map(\.count) == [8, 1, 5])
        precondition(samples[8].view().rows[1].label == "By 23:59")
        precondition(samples[9].view().rows[0].label == "30 Dec – 2 Jan")
        precondition(samples[11].view().note == "Updated Mon 22:10")
        try reviewCases(samples)
        try checkColumns(samples)
        try await boundaries(samples)
        print("Passed \(samples.count) cases in Row and Column, local dates, history, deadlines and cache checks.")
        if let path = CommandLine.arguments.dropFirst().first {
            try pictures(samples, at: URL(filePath: path, directoryHint: .isDirectory))
        }
    }

    static func styles() async {
        let options = await StyleOptions().results()
        let initial = await StyleOptions().defaultResult()
        precondition(initial == "Row" && options == ["Row", "Column"])
        let intent = ResetIntent()
        precondition(intent.layout == .row)
        let preview = ResetProvider.preview(sampleDates)
        for (choice, expected) in [("Row", ResetStyle.row), ("Column", .column), ("column", .column), ("row", .row)] {
            intent.style = choice
            precondition(intent.layout == expected)
            for size in ResetSize.allCases {
                let state = Presentation(saved: preview, dates: sampleDates, size: size, style: intent.layout)
                precondition(state.rows.count == 3 && !state.offline && !state.loading)
                precondition((state.month != nil) == (expected == .column && size != .small && size != .medium))
            }
        }
    }

    static func reviewCases(_ samples: [Sample]) throws {
        precondition(samples[19].view(sampleDates, .medium).rows[0].label == "29–31 Dec")
        let quiet = samples[14]
        precondition(samples[13].view().partialHistory && samples[13].view().title == "Today")
        for style in ResetStyle.allCases {
            for size in ResetSize.allCases {
                let state = Presentation(saved: quiet.saved, dates: sampleDates, size: size, style: style)
                precondition(state.note == "Updated Mon 22:10")
                precondition(state.showLastReset == (style == .row || size == .small))
                if !state.showLastReset { precondition(state.rows.allSatisfy { $0.label == "Last reset" }) }
            }
        }
        precondition(samples[15].view(sampleDates, .medium).rows[0].label == "Since Mon")
        let nextWeek = LocalDates(sampleDates.adding(days: 6, to: sampleDates.now), zone: .gmt)
        precondition(samples[15].view(nextWeek, .medium).rows[0].label == "Since 28 Dec")
        precondition(samples[16].view(sampleDates, .medium).rows[1].label == "By 31 Dec")
        precondition(samples[16].view(sampleDates, .small).rows[0].value == "21:00")
        precondition(samples[8].view(sampleDates, .medium).rows[0].label == "Since 08:30")
        let distant = Presentation(saved: samples[17].saved, dates: sampleDates, size: .small, style: .column)
        precondition(distant.rows.map(\.label) == ["6 Jan", "", ""])
        let banked = Presentation(saved: samples[18].saved, dates: sampleDates, size: .small, style: .column)
        precondition(banked.rows[1].label == "Reset" && banked.rows[1].value == "Today")
        let feed = String(decoding: samples[2].feed, as: UTF8.self)
        let unknown = feed.replacingOccurrences(of: "\"announced\"", with: "\"new_status\"",
                                                range: feed.range(of: "\"announced\""))
        let index = try Index.parse(Data(unknown.utf8))
        let statuses = Product.allCases.map { index[$0].status }
        precondition(statuses.filter { $0 == .none }.count == 1 && statuses.filter { $0 == .announced }.count == 2)
        let newKind = try Index.parse(Data(feed.replacingOccurrences(of: "banked", with: "other").utf8))
        precondition(newKind.codex.next != nil && newKind.claude.last?.type == .unknown)
    }

    static func checkColumns(_ samples: [Sample]) throws {
        let columnValues: [[String]] = [
            ["28 Dec", "21 Dec", "28 Dec"],
            ["21:00", "Not announced", "Not announced"],
            ["21:00", "18:00", "15:00"],
            ["21:00", "18:00", "Soon"],
            ["Not announced", "18:00", "Not announced"],
            ["Soon", "Not announced", "Soon"],
            ["21:00", "Not announced", "09:12"],
            ["03:04", "Not announced", "09:12"],
            ["08:30", "23:59", "Not announced"],
            ["30 Dec – 2 Jan", "Not announced", "Not announced"],
            ["", "", ""],
            ["21:00", "Not announced", "Not announced"],
            [],
            ["21:00", "Not announced", "Not announced"], ["28 Dec", "21 Dec", "28 Dec"],
            ["08:30", "Not announced", "Not announced"], ["21:00", "18:00", "Not announced"],
            ["18:00", "18:00", "Not announced"], ["Not announced", "Banked", "Not announced"],
            ["29–31 Dec", "Not announced", "Not announced"]
        ]
        let small: [[String]] = [
            ["28", "21", "28"], ["21:00", "–", "–"], ["21:00", "18:00", "15:00"],
            ["21:00", "18:00", "Soon"], ["–", "18:00", "–"], ["Soon", "–", "Soon"],
            ["21:00", "–", "09:12"], ["03:04", "–", "09:12"], ["08:30", "23:59", "–"],
            ["–", "–", "–"], ["", "", ""], ["21:00", "–", "–"], [],
            ["21:00", "–", "–"], ["28", "21", "28"], ["08:30", "–", "–"],
            ["21:00", "18:00", "–"], ["18:00", "18:00", "–"], ["–", "Today", "–"], ["–", "–", "–"]
        ]
        for (i, sample) in samples.enumerated() {
            let row = sample.view()
            for size in ResetSize.allCases {
                let model = Presentation(saved: sample.saved, dates: sampleDates, size: size, style: .column)
                precondition(row.title == model.title && model.old == row.old)
                precondition(model.rows.map(\.value) == (size == .small ? small[i] : columnValues[i]))
                if size == .small && i == 3 { precondition(model.rows[1].label == "Wed") }
                if size == .small && i == 9 { precondition(model.note == "Codex estimate\n30 Dec – 2 Jan") }
                if size == .tall && !model.offline {
                    precondition(model.month?.weeks.count == 5)
                    precondition(model.month?.weeks.last?.label == "30 Nov – 6 Dec")
                    precondition(model.rows.map(\.count) == row.rows.map(\.count))
                }
                if size == .large {
                    precondition(model.rows.map(\.days) == row.rows.map(\.days))
                    precondition(model.rows.map(\.dueToday) == row.rows.map(\.dueToday))
                }
            }
        }
        // Exercise every weekday, the six-week edge and a year boundary.
        for day in -366...0 {
            let dates = LocalDates(sampleDates.adding(days: day, to: sampleDates.today), zone: .gmt)
            let month = ResetMonth(dates: dates, events: [], tall: false)
            let visible = (0..<35).compactMap { month.day(week: $0 / 7, weekday: $0 % 7) }
            precondition(visible == Array(month.firstDay..<30) && visible.count >= 29)
            precondition(month.numbers[29] == String(dates.calendar.component(.day, from: dates.today)))
        }
    }

    static func boundaries(_ samples: [Sample]) async throws {
        let today = samples[1]
        let answer = today.saved!.answer!
        let changes = answer.changes(sampleDates)
        let due = answer.index.codex.next!
        let midnight = sampleDates.adding(days: 1, to: sampleDates.today)
        precondition(changes.contains(midnight) && !changes.contains(due) && changes.contains(answer.staleAt))
        func at(_ when: Date) -> LocalDates { LocalDates(when, zone: .gmt) }
        precondition(today.view(at(due.addingTimeInterval(-1))).title == "Today")
        precondition(today.view(at(due)).title == "Today")
        precondition(today.view(at(due.addingTimeInterval(1))).title == "Today")
        let received = due.addingTimeInterval(1)
        var refreshed = today.saved!
        refreshed.nextCheck = due.addingTimeInterval(-10)
        precondition(refreshed.reloadDate == received)
        await refreshed.refresh(at: received) { _, _ in .init(status: 304, data: Data()) }
        precondition(refreshed.answer?.received == received)
        precondition(Presentation(saved: refreshed, dates: at(received), size: .large).title == "Today")

        // The same download time must give different results depending on when
        // the source checked this product. Missing timestamps include old caches.
        var feed = try JSONSerialization.jsonObject(with: today.feed) as! [String: Any]
        var codex = feed["codex"] as! [String: Any]
        let checks: [Date?] = [nil, due.addingTimeInterval(-1), due, received]
        for checked in checks {
            codex["checked"] = checked?.ISO8601Format()
            feed["codex"] = codex
            let data = try JSONSerialization.data(withJSONObject: feed)
            var saved = today.saved!
            await saved.refresh(at: received) { file, _ in
                file == "resets.json" ? .init(status: 200, data: data) : .init(status: 304, data: Data())
            }
            precondition(saved.answer?.received == received && saved.answer?.index.codex.checked == checked)
            for style in ResetStyle.allCases {
                let view = Presentation(saved: saved, dates: at(received), size: .large, style: style)
                if checked == received {
                    precondition(view.title == "Late" && view.rows[0].status == .late(due))
                } else {
                    precondition(view.title == "Today" && view.rows[0].value == "21:00")
                }
            }
        }
        precondition(samples[4].view(at(midnight)).title == "Tomorrow")
        precondition(samples[7].view(at(midnight)).title == "Not announced")
        precondition(!today.view(at(answer.staleAt.addingTimeInterval(-1))).old)
        precondition(today.view(at(answer.staleAt)).old)
        let deadline = samples[8].saved!.answer!.index.claude.claim!.until
        precondition(samples[8].view(at(deadline)).title == "Late")
        let zone = LocalDates(sampleDates.now, zone: TimeZone(secondsFromGMT: -7 * 3600)!)
        precondition(samples[0].view(zone).rows[2].value == "27 Dec")
        precondition(samples[0].view(zone).rows[1].value == "21 Dec")
        precondition(zone.time(due) == "14:00")
        let dst = LocalDates(Index.instant("2026-03-08T12:00:00Z")!, zone: TimeZone(identifier: "America/New_York")!)
        precondition(dst.adding(days: 1, to: dst.today).timeIntervalSince(dst.today) == 23 * 3600)
        var cache = today.saved!
        precondition(cache.nextCheck.timeIntervalSince(answer.received) == 300)
        await cache.refresh(at: sampleDates.now) { _, _ in fatalError("Early request") }
        let second = cache.nextCheck
        await cache.refresh(at: second) { file, tag in
            precondition(file == "resets.json" && tag == "sample")
            return .init(status: 304, data: Data())
        }
        precondition(cache.answer?.received == second)
        for code in [200, 500, 429] {
            let check = cache.nextCheck
            await cache.refresh(at: check) { _, _ in
                .init(status: code, data: Data("{}".utf8), retryAfter: 900)
            }
            precondition(cache.answer?.received == second)
            if code == 429 { precondition(cache.nextCheck.timeIntervalSince(check) == 900) }
        }
        var first = SavedIndex()
        await first.refresh(at: sampleDates.now) { _, _ in throw URLError(.notConnectedToInternet) }
        precondition(first.answer == nil)
        await first.refresh(at: first.nextCheck) { name, _ in
            if name == "resets.ics" { throw URLError(.timedOut) }
            return .init(status: 200, data: today.feed)
        }
        let partial = Presentation(saved: first, dates: sampleDates, size: .large)
        precondition(partial.partialHistory && partial.title == "Today" && !partial.offline)
        let events = cache.events
        await cache.refresh(at: cache.nextCalendar) { name, _ in
            .init(status: 200, data: name == "resets.ics" ? Data("invalid".utf8) : today.feed)
        }
        precondition(cache.hasCalendar && cache.events == events)
        let restored = try JSONDecoder().decode(SavedIndex.self, from: JSONEncoder().encode(cache))
        precondition(restored.events == cache.events && restored.answer?.received == cache.answer?.received)
    }
}
