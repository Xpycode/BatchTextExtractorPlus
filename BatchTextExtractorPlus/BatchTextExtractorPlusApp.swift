import SwiftUI
import BatchTextExtractorPlusFeature

@main
struct BatchTextExtractorPlusApp: App {
    @State private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView(state: state)
                .preferredColorScheme(.dark)
                .frame(minWidth: 940, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Images…") {
                    state.addImageItems(ImageImporter.pick())
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            CommandGroup(after: .newItem) {
                Divider()
                Button("Export CSV…") {
                    state.exportCSV()
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(!state.canExport)
            }
        }
    }
}
