import SwiftUI
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel? {
        didSet { flushPending() }
    }
    private var pending: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        if let model {
            model.add(urls: urls)
        } else {
            pending.append(contentsOf: urls)
        }
    }

    private func flushPending() {
        guard let model, !pending.isEmpty else { return }
        let urls = pending
        pending.removeAll()
        model.add(urls: urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct VTFEditApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("VTFEdit for Mac") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 720, minHeight: 480)
                .onAppear { delegate.model = model }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Files…") { model.showOpenFilesPanel() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Open Folder…") { model.showOpenFolderPanel() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
            CommandGroup(after: .saveItem) {
                Button("Export All to Folder…") { model.exportAll() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.items.isEmpty)
            }
        }
    }
}
