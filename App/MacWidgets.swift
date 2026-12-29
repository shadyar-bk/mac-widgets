import SwiftUI

@main
struct MacWidgets: App {
    var body: some Scene {
        Window("Mac Widgets", id: "widgets") {
            VStack(alignment: .leading, spacing: 16) {
                Text("Add Reset to your desktop").font(.title2.bold())
                Text("Control-click the desktop, choose Edit Widgets, then search for Reset. Drag a size onto the desktop.")
                Text("Control-click Reset and choose Edit Widget to change its style.")
                Divider()
                Link("Data from The Reset Index", destination: URL(string: "https://theresetcompany.ai")!)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 320, alignment: .leading)
            .padding(28)
        }
        .windowResizability(.contentSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}
