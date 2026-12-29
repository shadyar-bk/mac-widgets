import SwiftUI

struct Palette {
    let dark: Bool
    var vibrant = false
    var background: Color {
        if vibrant { return .clear }
        return dark ? Color(white: 30 / 255) : .white
    }
    private var base: Color { dark || vibrant ? .white : .black }
    var primary: Color { base.opacity(vibrant ? 0.96 : 0.85) }
    var secondary: Color { base.opacity(vibrant ? 0.82 : 0.60) }
    var separator: Color { base.opacity(vibrant ? 0.20 : dark ? 0.12 : 0.10) }
    var warning: Color {
        if vibrant { return primary }
        return dark ? Color(red: 1, green: 146 / 255, blue: 48 / 255)
                    : Color(red: 197 / 255, green: 83 / 255, blue: 0)
    }
    func value(_ row: ResetRow, old: Bool) -> Color {
        if old || !row.prominent { return secondary }
        return row.warning ? warning : primary
    }
}

enum TypeStyle {
    case caption, label, body, name, headline, title
    var points: CGFloat {
        switch self {
        case .caption, .label: 11
        case .body, .name: 13
        case .headline: 17
        case .title: 26
        }
    }
    var height: CGFloat {
        switch self {
        case .caption, .label: 14
        case .body, .name: 16
        case .headline: 22
        case .title: 32
        }
    }
    var weight: Font.Weight {
        switch self {
        case .caption, .body: .regular
        case .label, .name, .headline: .semibold
        case .title: .bold
        }
    }
}

struct ResetView: View {
    let model: Presentation
    let size: ResetSize
    let style: ResetStyle
    let ink: Palette
    let canvas: CGSize

    // WidgetKit chooses the actual point size based on the desktop grid.
    var compact: Bool { canvas.height < (small || medium ? 170 : 382) }
    var narrow: Bool { !small && canvas.width < 364 }
    var extended: Bool { tall && canvas.height >= 704 }

    var small: Bool { size == .small }
    var wide: Bool { size == .wide }
    var tall: Bool { size == .tall }
    var medium: Bool { size == .medium }
    var isRow: Bool { style == .row }

    var body: some View {
        Group {
            if model.offline { disconnected }
            else if isRow { rowLayout }
            else { columnLayout }
        }
        .foregroundStyle(ink.primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: model.offline ? .center : .topLeading)
    }

    func line(_ value: String, _ type: TypeStyle, _ color: Color, digits: Bool = false) -> some View {
        let font = Font.system(size: type.points, weight: type.weight)
        return Text(verbatim: value).font(digits ? font.monospacedDigit() : font)
            .foregroundStyle(color).lineLimit(1).fixedSize().frame(height: type.height)
    }

    enum Length: CGFloat { case short = 2.9, medium = 4.6, long = 7.8 }
    func bar(_ length: Length, _ type: TypeStyle) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(ink.separator)
            .frame(width: length.rawValue * type.points, height: 0.705 * type.points)
            .frame(height: type.height).offset(y: type == .title ? 1 : 0).accessibilityHidden(true)
    }

    var rule: some View { ink.separator.frame(height: 1).accessibilityHidden(true) }

    // WidgetKit serializes images for every entry and appearance. Rasterize
    // the large vector originals only once at more than twice display size.
    private static let marks: [Product: NSImage] = {
        var result = [Product: NSImage]()
        for (product, file) in [(Product.codex, "openai-black"), (.claude, "claude-color"), (.gemini, "gemini-color")] {
            guard let url = Bundle.main.url(forResource: file, withExtension: "svg", subdirectory: "Trademarks"),
                  let original = NSImage(contentsOf: url),
                  let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 96,
                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: bitmap) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.imageInterpolation = .high
            original.draw(in: NSRect(x: 0, y: 0, width: 96, height: 96))
            NSGraphicsContext.restoreGraphicsState()
            if let cg = bitmap.cgImage { result[product] = NSImage(cgImage: cg, size: bitmap.size) }
        }
        return result
    }()

    func logo(_ product: Product, compact: Bool = false) -> some View {
        let side: CGFloat = compact ? 16 : 20
        let scale: CGFloat = product == .codex ? 0.90 : product == .gemini ? 1.11 : 1
        let template = ink.vibrant || (product == .codex && ink.dark)
        return Group {
            if let image = Self.marks[product] {
                Image(nsImage: image).renderingMode(template ? .template : .original)
                    .resizable().interpolation(.high).foregroundStyle(.white)
                    .frame(width: side * scale, height: side * scale)
            }
        }
        .frame(width: side, height: side).accessibilityHidden(true)
    }

    func symbol(_ name: String, _ type: TypeStyle, _ color: Color) -> some View {
        let height: CGFloat = switch name {
        case "checkmark": 10
        case "hourglass": type.points * 0.90
        default: type.points * 0.94
        }
        return Image(systemName: name).resizable().scaledToFit()
            .font(.system(size: type.points, weight: type.weight))
            .frame(width: type == .title ? 24 : 12, height: height)
            .foregroundStyle(color)
            .accessibilityLabel(name == "hourglass" ? "Claim by" : name == "checkmark" ? "Reset" : "Late since")
    }

    @ViewBuilder var heading: some View {
        let type: TypeStyle = model.quiet || small || (medium && !isRow) ? .headline : .title
        let side = isRow || small || model.old ? model.note : ""
        if small || medium {
            VStack(alignment: .leading, spacing: 0) {
                if model.loading {
                    bar(.short, type)
                } else if medium && isRow {
                    Text(verbatim: model.title).font(.system(size: type.points, weight: type.weight))
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                } else {
                    line(model.title, type, ink.primary)
                }
                if !side.isEmpty {
                    ForEach(side.components(separatedBy: "\n"), id: \.self) { part in
                        line(part, .caption, ink.secondary).offset(y: medium && isRow ? 1 : 0)
                    }
                }
                if model.showLastReset {
                    line("Last reset", .caption, ink.secondary)
                        .frame(maxWidth: .infinity, alignment: small && isRow ? .trailing : .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if model.loading { bar(.short, .title) }
                else { line(model.title, type, ink.primary).offset(y: model.quiet ? 4 : 0) }
                if wide && isRow && model.old || model.showLastReset { Color.clear.frame(width: 8, height: 0) }
                else { Spacer(minLength: 0) }
                if !side.isEmpty { line(side, .caption, ink.secondary).offset(y: model.quiet ? 4 : 0) }
                if wide && isRow && model.old || model.showLastReset { Spacer(minLength: 0) }
                if model.showLastReset { line("Last reset", .caption, ink.secondary).offset(y: 4) }
            }
            .frame(height: 32)
        }
    }

    var unavailable: some View {
        VStack(spacing: 4) {
            line("Last 30 days", .name, ink.primary)
            line("History unavailable", .caption, ink.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var historyTitle: some View {
        HStack {
            if model.loading { bar(.long, .name) }
            else { line("Last 30 days", .name, ink.primary) }
            Spacer(minLength: 0)

        }
    }

    private var disconnected: some View {
        VStack(spacing: 0) {
            Image(systemName: "wifi.slash").resizable().scaledToFit()
                .frame(width: 28, height: 30).offset(y: -2).foregroundStyle(ink.secondary).padding(.bottom, 8)
                .accessibilityHidden(true)
            line("No connection", .headline, ink.primary)
            if !small { line("Resets show once it is back", .caption, ink.secondary).padding(.top, 4) }
        }
    }
}
