import Foundation
import AppKit
import UniformTypeIdentifiers
import VTFKit

struct VTFItem: Identifiable {
    let id = UUID()
    let url: URL
    var name: String { url.lastPathComponent }

    var image: NSImage?
    var rgba: RGBAImage?
    var info: Info?
    var errorText: String?

    var isLoaded: Bool { rgba != nil }

    struct Info: Sendable {
        let width: Int
        let height: Int
        let format: String
        let version: String
        let frames: Int
        let mipmaps: Int
        let isCubemap: Bool
    }
}

private struct LoadOutcome: Sendable {
    let info: VTFItem.Info?
    let rgba: RGBAImage?
    let error: String?
}

@MainActor
final class AppModel: ObservableObject {
    @Published var items: [VTFItem] = []
    @Published var selection: VTFItem.ID?
    @Published var statusMessage: String = "Drop .vtf files here, or use File ▸ Open."

    var selectedItem: VTFItem? {
        guard let selection else { return nil }
        return items.first { $0.id == selection }
    }

    func add(urls: [URL]) {
        let files = Self.expand(urls)
        guard !files.isEmpty else {
            statusMessage = "No .vtf files found in the dropped items."
            return
        }
        for url in files {
            if items.contains(where: { $0.url == url }) { continue }
            let item = VTFItem(url: url)
            items.append(item)
            if selection == nil { selection = item.id }
            let id = item.id
            Task.detached(priority: .userInitiated) {
                let outcome = AppModel.decode(url: url)
                await MainActor.run { self.apply(outcome, to: id) }
            }
        }
        statusMessage = "Loading \(files.count) file(s)…"
    }

    private func apply(_ outcome: LoadOutcome, to id: VTFItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].info = outcome.info
        items[index].errorText = outcome.error
        items[index].rgba = outcome.rgba
        if let rgba = outcome.rgba, let cg = rgba.makeCGImage() {
            items[index].image = NSImage(cgImage: cg,
                                         size: NSSize(width: rgba.width, height: rgba.height))
        }
        let loaded = items.filter { $0.isLoaded }.count
        let failed = items.filter { $0.errorText != nil }.count
        statusMessage = "\(loaded) loaded" + (failed > 0 ? ", \(failed) failed" : "")
    }

    private nonisolated static func decode(url: URL) -> LoadOutcome {
        do {
            let data = try Data(contentsOf: url)
            let vtf = try VTFFile(data: data)
            let rgba = try vtf.decode()
            let info = VTFItem.Info(
                width: vtf.width,
                height: vtf.height,
                format: vtf.format.name,
                version: vtf.versionString,
                frames: vtf.frameCount,
                mipmaps: vtf.mipmapCount,
                isCubemap: vtf.isCubemap
            )
            return LoadOutcome(info: info, rgba: rgba, error: nil)
        } catch {
            let message = (error as? VTFError)?.description ?? error.localizedDescription
            return LoadOutcome(info: nil, rgba: nil, error: message)
        }
    }

    private nonisolated static func expand(_ urls: [URL]) -> [URL] {
        var result: [URL] = []
        let fm = FileManager.default
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: nil) {
                    for case let file as URL in enumerator
                    where file.pathExtension.lowercased() == "vtf" {
                        result.append(file)
                    }
                }
            } else if url.pathExtension.lowercased() == "vtf" {
                result.append(url)
            }
        }
        return result.sorted { $0.path < $1.path }
    }

    func remove(_ id: VTFItem.ID) {
        items.removeAll { $0.id == id }
        if selection == id { selection = items.first?.id }
    }

    func clear() {
        items.removeAll()
        selection = nil
        statusMessage = "Drop .vtf files here, or use File ▸ Open."
    }

    func exportPNG(_ item: VTFItem) {
        guard let rgba = item.rgba else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = item.url.deletingPathExtension().lastPathComponent + ".png"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try rgba.writePNG(to: url)
            statusMessage = "Exported \(url.lastPathComponent)"
        } catch {
            statusMessage = "Export failed: \(error)"
        }
    }

    func exportAll() {
        let loaded = items.filter { $0.isLoaded }
        guard !loaded.isEmpty else {
            statusMessage = "Nothing to export yet."
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        panel.message = "Choose a folder for the exported PNG files"
        guard panel.runModal() == .OK, let dir = panel.url else { return }

        var ok = 0
        var failed = 0
        for item in loaded {
            guard let rgba = item.rgba else { continue }
            let name = item.url.deletingPathExtension().lastPathComponent + ".png"
            let out = dir.appendingPathComponent(name)
            do {
                try rgba.writePNG(to: out)
                ok += 1
            } catch {
                failed += 1
            }
        }
        statusMessage = "Exported \(ok) PNG file(s)" + (failed > 0 ? ", \(failed) failed" : "")
    }

    func showOpenFilesPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        if let vtfType = UTType(filenameExtension: "vtf") {
            panel.allowedContentTypes = [vtfType]
        }
        if panel.runModal() == .OK {
            add(urls: panel.urls)
        }
    }

    func showOpenFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            add(urls: panel.urls)
        }
    }
}
