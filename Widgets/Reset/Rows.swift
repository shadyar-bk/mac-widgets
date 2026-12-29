import SwiftUI

extension ResetView {
    @ViewBuilder var rowLayout: some View {
        if medium {
            HStack(spacing: narrow ? 8 : 16) {
                heading
                productRows.frame(width: 180)
            }
        } else if small {
            VStack(spacing: 0) {
                heading
                Spacer(minLength: 0)
                productRows
            }
        } else if tall || (size == .large && model.partialHistory) {
            VStack(alignment: .leading, spacing: 0) {
                heading
                if extended { Color.clear.frame(height: 32) }
                else if tall { Color.clear.frame(height: 35) }
                else { Color.clear.frame(height: 24) }
                productRows
                rule.padding(.top, 24)
                if model.partialHistory {
                    unavailable
                } else {
                    historyTitle.padding(.top, 24).padding(.bottom, 12)
                    historyList.frame(height: extended ? 376 : 280, alignment: .top)
                }
            }
        } else if wide && model.partialHistory {
            HStack(spacing: 16) {
                VStack(spacing: 0) {
                    heading
                    Spacer(minLength: 0)
                    productRows
                }.frame(width: 304)
                unavailable
            }
        } else {
            VStack(spacing: 0) {
                if wide {
                    HStack(spacing: 16) {
                        heading.frame(width: 304)
                        HStack {
                            if model.loading { bar(.medium, .caption) }
                            else { line("Last 30 days", .caption, ink.secondary) }
                            Spacer()
                            if model.loading { bar(.short, .caption) }
                            else { line("Today", .caption, ink.secondary) }
                        }
                        .offset(y: 6)
                    }
                } else {
                    heading
                }
                Spacer(minLength: 0)
                productRows
            }
        }
    }

    private var rowGap: CGFloat {
        if tall { return extended ? 32 : 24 }
        if medium { return compact ? 21 : 24 }
        if size == .large && model.partialHistory { return 24 }
        return compact ? 8 : 12
    }

    private var productRows: some View {
        VStack(spacing: rowGap) {
            ForEach(model.rows, id: \.product) { row in
                if (size == .large && !model.partialHistory || wide) && row.product != .codex {
                    rule.padding(.leading, 28)
                }
                if wide {
                    wideRow(row)
                } else {
                    VStack(spacing: compact ? 8 : 12) {
                        rowText(row)
                        if size == .large && !model.partialHistory { chart(row) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func brand(_ row: ResetRow) -> some View {
        HStack(spacing: 8) {
            logo(row.product, compact: small)
            line(row.product.rawValue, wide ? .headline : .name, ink.primary)
        }.frame(height: wide ? 32 : small ? 20 : row.idle ? 30 : 16)
    }

    @ViewBuilder private func value(_ row: ResetRow) -> some View {
        let type: TypeStyle = wide && (row.prominent || row.idle || model.loading) ? .title : row.prominent ? .name : .body
        let color = ink.value(row, old: model.old)
        if model.loading {
            bar(.short, type)
        } else {
            HStack(spacing: 4) {
                if let mark = row.symbol { symbol(mark, type, color) }
                line(row.value, type, color, digits: !wide)
            }
        }
    }

    private func rowText(_ row: ResetRow) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                brand(row)
                if !small && !row.idle {
                    if model.loading { bar(.medium, .caption).padding(.leading, 28) }
                    else { line(row.last, .caption, ink.secondary).padding(.leading, 28) }
                }
            }
            VStack(alignment: .trailing, spacing: 0) {
                value(row).frame(height: small ? 20 : 16)
                if !small {
                    if model.loading { bar(.medium, .caption) }
                    else { line(row.label, .caption, ink.secondary) }
                }
            }.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func wideRow(_ row: ResetRow) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                brand(row)
                if model.loading { bar(.long, .caption).padding(.leading, 28) }
                else { line(row.last, .caption, ink.secondary).padding(.leading, 28) }
            }.frame(width: 144, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                value(row).frame(height: 32)
                if model.loading { bar(.medium, .caption) }
                else { line(row.label, .caption, ink.secondary) }
            }.frame(width: 144, alignment: .trailing)
            if !model.partialHistory { chart(row) }
        }
        .frame(height: compact ? 78 : 84).accessibilityElement(children: .combine)
    }

    private func chart(_ row: ResetRow) -> some View {
        VStack(alignment: wide ? .trailing : .leading, spacing: 4) {
            HStack(spacing: 0) {
                ForEach(0..<30, id: \.self) { day in
                    if day != 0 { Spacer(minLength: 0) }
                    Group {
                        if day == 29 && row.dueToday {
                            Capsule().strokeBorder(model.old ? ink.secondary : ink.primary, lineWidth: 1)
                        } else if row.days.contains(day) {
                            Capsule().fill(ink.secondary)
                        } else {
                            ink.separator.frame(width: 1, height: 8)
                        }
                    }.frame(width: 4)
                }
            }
            .frame(height: wide ? 40 : compact ? 22 : 24).accessibilityHidden(true)
            if model.loading { bar(.long, .caption) }
            else {
                let count = "\(row.count) reset" + (row.count == 1 ? "" : "s")
                let suffix = wide ? "" : " in 30 days"
                line(count + suffix, .caption, ink.secondary)
            }
        }
    }

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.loading {
                ForEach(0..<(extended ? 16 : 12), id: \.self) { _ in
                    HStack(spacing: 0) {
                        bar(.short, .body).frame(width: 60, alignment: .leading)
                        bar(.medium, .body)
                        Spacer()
                        bar(.short, .body)
                    }
                }
            } else {
                ForEach(model.history.indices.prefix(extended ? 16 : 12), id: \.self) { i in
                    let item = model.history[i]
                    HStack(spacing: 0) {
                        HStack(spacing: 4) {
                            if !item.day.isEmpty {
                                line(item.day, .body, ink.secondary, digits: true).frame(width: 17, alignment: .trailing)
                            }
                            line(item.month, .body, ink.secondary)
                        }.frame(width: 60, alignment: .leading)
                        logo(item.product, compact: true)
                        line(item.product.rawValue, .body, ink.primary).padding(.leading, 8)
                        Spacer()
                        line(item.detail, item.banked ? .caption : .body, ink.secondary, digits: true)
                    }.accessibilityElement(children: .combine)
                }
            }
        }
    }
}
