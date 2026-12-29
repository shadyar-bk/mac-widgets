import AppIntents
import SwiftUI
import WidgetKit

enum ResetStyle: String, CaseIterable {
    case row, column
}

struct StyleOptions: DynamicOptionsProvider {
    func results() async -> [String] { ["Row", "Column"] }
    func defaultResult() async -> String? { "Row" }
}

struct ResetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Reset"
    // On a locally signed build, WidgetKit saved the AppEnum but returned
    // nil to the provider. The native string picker preserves both choices.
    @Parameter(title: "Style", optionsProvider: StyleOptions()) var style: String?

    var layout: ResetStyle { ResetStyle(rawValue: style?.lowercased() ?? "") ?? .row }
}

struct ResetEntry: TimelineEntry {
    let date: Date
    let saved: SavedIndex?
    let style: ResetStyle
    let displaySize: CGSize
}

struct ResetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ResetEntry {
        ResetEntry(date: .now, saved: nil, style: .row, displaySize: context.displaySize)
    }

    func snapshot(for configuration: ResetIntent, in context: Context) async -> ResetEntry {
        let now = Date()
        let saved = context.isPreview ? Self.preview(LocalDates(now)) : await ResetStore.shared.load()
        return ResetEntry(date: now, saved: saved, style: configuration.layout, displaySize: context.displaySize)
    }

    // A gallery snapshot must work offline and never populate the live cache.
    static func preview(_ dates: LocalDates) -> SavedIndex {
        func event(_ product: Product, _ daysAgo: Int) -> Event {
            let at = dates.adding(days: -daysAgo, to: dates.today).addingTimeInterval(3 * 3600)
            return Event(product: product, reset: ResetRecord(at: at, day: nil, type: .automatic))
        }
        let events = [1, 2, 3, 6, 12, 21, 27].map { event(.codex, $0) }
            + [event(.claude, 8)] + [1, 7, 13, 24].map { event(.gemini, $0) }
        func report(_ product: Product) -> Index.Report {
            let next = product == .codex ? dates.adding(days: 1, to: dates.today).addingTimeInterval(-3600) : nil
            return .init(status: next == nil ? .none : .announced, next: next, checked: nil, estimate: nil,
                         last: events.first { $0.product == product }?.reset, claim: nil)
        }
        let index = Index(version: 1, checkAgainAfter: 300, codex: report(.codex),
                          claude: report(.claude), antigravity: report(.gemini))
        return SavedIndex(answer: Answer(index: index, received: dates.now), events: events, hasCalendar: true)
    }

    func timeline(for configuration: ResetIntent, in context: Context) async -> Timeline<ResetEntry> {
        let saved = await ResetStore.shared.load()
        let dates = LocalDates(.now)
        let changes = saved.answer?.changes(dates) ?? [dates.now]
        let entries = changes.map {
            ResetEntry(date: $0, saved: saved, style: configuration.layout, displaySize: context.displaySize)
        }
        return Timeline(entries: entries, policy: .after(saved.reloadDate))
    }
}

struct ResetWidget: Widget {
    var families: [WidgetFamily] {
        var sizes: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        if #available(macOS 27, *) { sizes.append(.systemExtraLargePortrait) }
        return sizes
    }

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Reset", intent: ResetIntent.self, provider: ResetProvider()) { entry in
            ResetContent(entry: entry)
        }
        .configurationDisplayName("Reset")
        .description("Follow resets for Codex, Claude and Gemini. Data from The Reset Index")
        .supportedFamilies(families)
        .contentMarginsDisabled()
    }
}

private struct ResetContent: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var rendering
    @Environment(\.colorScheme) var scheme
    let entry: ResetEntry

    var size: ResetSize {
        if #available(macOS 27, *), family == .systemExtraLargePortrait { return .tall }
        switch family {
        case .systemSmall: return .small
        case .systemMedium: return .medium
        case .systemExtraLarge: return .wide
        default: return .large
        }
    }

    var body: some View {
        let palette = Palette(dark: scheme == .dark, vibrant: rendering != .fullColor)
        let model = Presentation(saved: entry.saved, dates: LocalDates(entry.date), size: size, style: entry.style)
        ResetView(model: model, size: size, style: entry.style, ink: palette, canvas: entry.displaySize)
            .padding(16)
            .containerBackground(for: .widget) { palette.background }
    }
}
