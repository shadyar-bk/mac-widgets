import SwiftUI

extension ResetSize {
    var desktop: CGSize {
        switch self {
        case .small: CGSize(width: 164, height: 164)
        case .medium: CGSize(width: 344, height: 164)
        case .large: CGSize(width: 344, height: 344)
        case .wide: CGSize(width: 704, height: 344)
        case .tall: CGSize(width: 344, height: 704)
        }
    }

    var points: CGSize {
        switch self {
        case .small: CGSize(width: 170, height: 170)
        case .medium: CGSize(width: 364, height: 170)
        case .large: CGSize(width: 364, height: 382)
        case .wide: CGSize(width: 752, height: 382)
        case .tall: CGSize(width: 364, height: 594)
        }
    }
}

@MainActor
func pictures(_ samples: [Sample], at output: URL) throws {
    var count = 0
    for desktop in [false, true] {
        count += try render(samples, at: desktop ? output.appending(path: "desktop") : output, desktop: desktop)
    }
    print("Rendered \(count) pictures.")
}

@MainActor
private func render(_ samples: [Sample], at output: URL, desktop: Bool) throws -> Int {
    var count = 0
    for style in ResetStyle.allCases {
        for dark in [false, true] {
            let folder = output.appending(path: style.rawValue).appending(path: dark ? "dark" : "light")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for sample in samples {
                for size in ResetSize.allCases {
                    try autoreleasepool {
                        let canvas = desktop ? size.desktop : size.points
                        let ink = Palette(dark: dark)
                        let content = ResetView(model: Presentation(saved: sample.saved, dates: sampleDates, size: size, style: style), size: size, style: style, ink: ink, canvas: canvas)
                            .padding(16)
                            .frame(width: canvas.width, height: canvas.height)
                            .background(ink.background)
                            .clipShape(RoundedRectangle(cornerRadius: desktop ? 27.88 : 22, style: .continuous))
                            .environment(\.colorScheme, dark ? .dark : .light)
                            .environment(\.displayScale, 2)
                        let renderer = ImageRenderer(content: content)
                        renderer.scale = 2
                        guard let cg = renderer.cgImage,
                              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
                        else { throw CocoaError(.fileWriteUnknown) }
                        try data.write(to: folder.appending(path: "\(sample.name)-\(size.rawValue).png"))
                        count += 1
                    }
                }
            }
        }
    }
    return count
}
