import SwiftUI

extension ResetView {
    var columnLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading.frame(height: medium ? 22 : nil, alignment: .top)
            if small { Spacer(minLength: 0) }
            else { Color.clear.frame(height: tall ? 32 : compact ? (medium ? 18 : 16) : 24) }
            columns { column($0) }
            if let month = model.month {
                rule.padding(.top, compact ? 12 : 24)
                if model.partialHistory {
                    unavailable
                } else {
                    historyTitle.padding(.top, compact ? 12 : 24).padding(.bottom, compact ? 8 : 12)
                    columns { row in
                        VStack(alignment: .leading, spacing: wide && compact ? 4 : 8) {
                            if model.loading { bar(.medium, .name) }
                            else {
                                line("\(row.count) reset" + (row.count == 1 ? "" : "s"), .name, ink.primary)
                            }
                            if !tall { calendar(month, row) }
                        }
                    }
                    if tall {
                        VStack(spacing: 0) {
                            ForEach(month.weeks.indices, id: \.self) { i in
                                weekBand(month.weeks[i])
                            }
                        }.padding(.top, 12)
                    }
                }
            }
        }
    }

    private func columns<Content: View>(@ViewBuilder _ content: @escaping (ResetRow) -> Content) -> some View {
        HStack(alignment: .top, spacing: small ? 8 : wide ? 24 : narrow ? 12 : 16) {
            ForEach(model.rows, id: \.product) { row in
                content(row).frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func column(_ row: ResetRow) -> some View {
        let valueStyle: TypeStyle = small ? (row.prominent ? .name : .body)
            : row.prominent || row.idle || model.loading ? .title : .body
        let tone = ink.value(row, old: model.old)
        return VStack(alignment: .leading, spacing: 0) {
            if small {
                logo(row.product)
                line(row.product.rawValue, .caption, ink.primary).padding(.vertical, 4)
            } else {
                HStack(spacing: 8) {
                    logo(row.product)
                    line(row.product.rawValue, .name, ink.primary)
                }.padding(.bottom, 8)
            }
            HStack(spacing: 4) {
                if !small, let mark = row.symbol {
                    symbol(mark, .caption, tone)
                }
                if model.loading { bar(small ? .short : .medium, .caption) }
                else { line(row.label, .caption, ink.secondary) }
            }
            Group {
                if model.loading { bar(.short, valueStyle) }
                else { line(row.value, valueStyle, tone) }
            }.frame(height: small ? 16 : 32)
            if !small {
                Group {
                    if model.loading { bar(.medium, .caption) }
                    else { line(row.last, .caption, ink.secondary) }
                }.padding(.top, 4)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func calendar(_ month: ResetMonth, _ row: ResetRow) -> some View {
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        return VStack(spacing: 0) {
            if !wide {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        if i > 0 { Spacer(minLength: 0) }
                        line(letters[i], .caption, ink.secondary).frame(width: 8)
                    }
                }.padding(.bottom, 4)
            }
            ForEach(0..<5, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        if i > 0 && !wide { Spacer(minLength: 0) }
                        Group {
                            if let day = month.day(week: week, weekday: i) {
                                mark(month.numbers[day], past: row.days.contains(day), next: day == 29 && row.dueToday)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: wide ? nil : 8)
                        .frame(maxWidth: wide ? .infinity : 8)
                    }
                }.frame(height: wide ? 20 : 16)
            }
        }
        .accessibilityHidden(true)
    }

    private func mark(_ number: String, past: Bool, next: Bool) -> some View {
        let nextColor = model.old ? ink.secondary : ink.primary
        return ZStack {
            if next {
                Circle().strokeBorder(nextColor, lineWidth: 1)
            } else if past {
                Circle().fill(ink.primary)
            } else if !wide {
                Circle().fill(ink.separator)
            }
            if wide {
                if past && !next {
                    line(number, .label, ink.vibrant ? .white : ink.background)
                        .blendMode(ink.vibrant ? .destinationOut : .normal)
                } else {
                    line(number, next ? .label : .caption, next ? nextColor : ink.secondary)
                }
            }
        }
        .frame(width: wide ? 18 : 8, height: wide ? 18 : 8).compositingGroup()
    }

    private func weekBand(_ week: ResetMonth.Week) -> some View {
        let limit = extended ? 4 : 3
        let dense = week.entries.values.contains { $0.count >= limit }
        return VStack(alignment: .leading, spacing: 0) {
            rule
            Group {
                if model.loading { bar(.medium, .caption) }
                else { line(week.label, .label, ink.primary) }
            }
            .padding(.top, dense ? 0 : 4)
            .padding(.bottom, dense ? 2 : 4)
            columns { row in
                let entries = week.entries[row.product] ?? []
                if model.loading { bar(.long, .caption) }
                else if entries.isEmpty { line("–", .caption, ink.secondary) }
                else {
                    VStack(alignment: .leading, spacing: dense ? (extended ? 1 : 0) : 4) {
                        ForEach(0..<min(entries.count, limit), id: \.self) { i in
                            if i == limit - 1 && entries.count > limit {
                                line("+\(entries.count - i)", .caption, ink.secondary)
                            } else {
                                let item = entries[i]
                                HStack(spacing: 4) {
                                    line(item.day, .caption, ink.secondary, digits: true).frame(width: 14, alignment: .trailing)
                                    line(item.month, .caption, ink.secondary)
                                    line(item.detail, .caption, ink.secondary, digits: true).padding(.leading, 4)
                                }
                            }
                        }
                    }
                }
            }
        }.frame(height: extended ? 82 : 60, alignment: .top)
    }
}
