import Foundation
import AppKit
import UniformTypeIdentifiers
import VTFKit

enum ItemKind: Sendable {
    case texture
    case image
    case material
}

struct VTFItem: Identifiable {
    let id = UUID()
    let url: URL
    var name: String { url.lastPathComponent }

    var kind: ItemKind
    var image: NSImage?
    var rgba: RGBAImage?
    var meta: Meta?
    var errorText: String?

    var frameCount: Int = 1
    var faceCount: Int = 1
    var currentFrame: Int = 0
    var currentFace: Int = 0

    var material: VMTMaterial?
    var resolvedTextureName: String?

    var isReady: Bool { rgba != nil }
    var hasMultiple: Bool { frameCount > 1 || faceCount > 1 }

    struct Meta: Sendable {
        let width: Int
        let height: Int
        let format: String
        let detail: String
    }
}

private struct LoadOutcome: Sendable {
    let kind: ItemKind
    let rgba: RGBAImage?
    let meta: VTFItem.Meta?
    let frameCount: Int
    let faceCount: Int
    let material: VMTMaterial?
    let resolvedTextureName: String?
    let error: String?
}

@MainActor
final class AppModel: ObservableObject {
    @Published var items: [VTFItem] = []
    @Published var selection: VTFItem.ID?
    @Published var statusMessage = "Drop .vtf, .vmt or image files here."

    @Published var imageFormat: ImageExportFormat = .png
    @Published var vtfFormat: VTFImageFormat = .dxt5
    @Published var vtfMipmaps = true

    var selectedItem: VTFItem? {
        guard let selection else { return nil }
        return items.first { $0.id == selection }
    }

    func add(urls: [URL]) {
        let files = Self.expand(urls)
        guard !files.isEmpty else {
            statusMessage = "No supported files found."
            return
        }
        for url in files {
            if items.contains(where: { $0.url == url }) { continue }
            let kind = Self.kind(for: url)
            var item = VTFItem(url: url, kind: kind)
            item.currentFrame = 0
            items.append(item)
            if selection == nil { selection = item.id }
            let id = item.id
            Task.detached(priority: .userInitiated) {
                let outcome = AppModel.load(url: url, kind: kind)
                await MainActor.run { self.apply(outcome, to: id) }
            }
        }
        statusMessage = "Loading \(files.count) file(s)…"
    }

    private func apply(_ outcome: LoadOutcome, to id: VTFItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].meta = outcome.meta
        items[index].errorText = outcome.error
        items[index].rgba = outcome.rgba
        items[index].frameCount = outcome.frameCount
        items[index].faceCount = outcome.faceCount
        items[index].material = outcome.material
        items[index].resolvedTextureName = outcome.resolvedTextureName
        items[index].image = outcome.rgba.flatMap(Self.nsImage)
        let ready = items.filter { $0.isReady }.count
        let failed = items.filter { $0.errorText != nil }.count
        statusMessage = "\(ready) loaded" + (failed > 0 ? ", \(failed) failed" : "")
    }

    func step(frame delta: Int) {
        guard let id = selection, let i = items.firstIndex(where: { $0.id == id }) else { return }
        let new = (items[i].currentFrame + delta + items[i].frameCount) % items[i].frameCount
        items[i].currentFrame = new
        redecode(itemAt: i)
    }

    func step(face delta: Int) {
        guard let id = selection, let i = items.firstIndex(where: { $0.id == id }) else { return }
        let new = (items[i].currentFace + delta + items[i].faceCount) % items[i].faceCount
        items[i].currentFace = new
        redecode(itemAt: i)
    }

    private func redecode(itemAt i: Int) {
        let url = items[i].url
        let frame = items[i].currentFrame
        let face = items[i].currentFace
        let id = items[i].id
        Task.detached(priority: .userInitiated) {
            let rgba = AppModel.decodeFrame(url: url, frame: frame, face: face)
            await MainActor.run {
                guard let idx = self.items.firstIndex(where: { $0.id == id }) else { return }
                if let rgba {
                    self.items[idx].rgba = rgba
                    self.items[idx].image = AppModel.nsImage(rgba)
                }
            }
        }
    }

    private nonisolated static func load(url: URL, kind: ItemKind) -> LoadOutcome {
        switch kind {
        case .texture: return loadTexture(url: url)
        case .image: return loadImage(url: url)
        case .material: return loadMaterial(url: url)
        }
    }

    private nonisolated static func loadTexture(url: URL) -> LoadOutcome {
        do {
            let data = try Data(contentsOf: url)
            let vtf = try VTFFile(data: data)
            let rgba = try vtf.decode()
            let meta = VTFItem.Meta(
                width: vtf.width, height: vtf.height,
                format: vtf.format.name,
                detail: "VTF \(vtf.versionString) · \(vtf.mipmapCount) mip"
                    + (vtf.isCubemap ? " · cubemap" : "")
            )
            return LoadOutcome(kind: .texture, rgba: rgba, meta: meta,
                               frameCount: vtf.frameCount, faceCount: vtf.faceCount,
                               material: nil, resolvedTextureName: nil, error: nil)
        } catch {
            return LoadOutcome(kind: .texture, rgba: nil, meta: nil, frameCount: 1, faceCount: 1,
                               material: nil, resolvedTextureName: nil, error: message(error))
        }
    }

    private nonisolated static func loadImage(url: URL) -> LoadOutcome {
        guard let rgba = ImageImport.loadRGBA(from: url) else {
            return LoadOutcome(kind: .image, rgba: nil, meta: nil, frameCount: 1, faceCount: 1,
                               material: nil, resolvedTextureName: nil,
                               error: "Could not read image \(url.lastPathComponent)")
        }
        let meta = VTFItem.Meta(width: rgba.width, height: rgba.height,
                                format: "Image",
                                detail: "source · export to VTF")
        return LoadOutcome(kind: .image, rgba: rgba, meta: meta, frameCount: 1, faceCount: 1,
                           material: nil, resolvedTextureName: nil, error: nil)
    }

    private nonisolated static func loadMaterial(url: URL) -> LoadOutcome {
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let material = try VMTMaterial(text: text)
            var rgba: RGBAImage?
            var meta: VTFItem.Meta?
            var resolvedName: String?
            if let texURL = resolveTexture(material: material, vmtURL: url),
               let data = try? Data(contentsOf: texURL),
               let vtf = try? VTFFile(data: data),
               let decoded = try? vtf.decode() {
                rgba = decoded
                resolvedName = texURL.lastPathComponent
                meta = VTFItem.Meta(width: vtf.width, height: vtf.height,
                                    format: vtf.format.name,
                                    detail: "from \(texURL.lastPathComponent)")
            } else {
                meta = VTFItem.Meta(width: 0, height: 0, format: material.shader,
                                    detail: "no texture found")
            }
            return LoadOutcome(kind: .material, rgba: rgba, meta: meta, frameCount: 1, faceCount: 1,
                               material: material, resolvedTextureName: resolvedName, error: nil)
        } catch {
            return LoadOutcome(kind: .material, rgba: nil, meta: nil, frameCount: 1, faceCount: 1,
                               material: nil, resolvedTextureName: nil, error: message(error))
        }
    }

    private nonisolated static func decodeFrame(url: URL, frame: Int, face: Int) -> RGBAImage? {
        guard let data = try? Data(contentsOf: url),
              let vtf = try? VTFFile(data: data) else { return nil }
        return try? vtf.decode(frame: frame, face: face)
    }

    private nonisolated static func resolveTexture(material: VMTMaterial, vmtURL: URL) -> URL? {
        let fm = FileManager.default
        let dir = vmtURL.deletingLastPathComponent()
        var candidates: [URL] = []
        if let base = material.baseTexture {
            let rel = base.replacingOccurrences(of: "\\", with: "/")
            let last = (rel as NSString).lastPathComponent
            candidates.append(dir.appendingPathComponent(last).appendingPathExtension("vtf"))
            candidates.append(dir.appendingPathComponent(rel).appendingPathExtension("vtf"))
            if let root = materialsRoot(from: vmtURL) {
                candidates.append(root.appendingPathComponent(rel).appendingPathExtension("vtf"))
            }
        }
        candidates.append(vmtURL.deletingPathExtension().appendingPathExtension("vtf"))
        return candidates.first { fm.fileExists(atPath: $0.path) }
    }

    private nonisolated static func materialsRoot(from url: URL) -> URL? {
        var dir = url.deletingLastPathComponent()
        for _ in 0..<12 {
            if dir.lastPathComponent.lowercased() == "materials" { return dir }
            let parent = dir.deletingLastPathComponent()
            if parent == dir { break }
            dir = parent
        }
        return nil
    }

    private nonisolated static func nsImage(_ rgba: RGBAImage) -> NSImage? {
        guard let cg = rgba.makeCGImage() else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: rgba.width, height: rgba.height))
    }

    private nonisolated static func message(_ error: Error) -> String {
        (error as? VTFError)?.description ?? error.localizedDescription
    }

    private nonisolated static func kind(for url: URL) -> ItemKind {
        switch url.pathExtension.lowercased() {
        case "vtf": return .texture
        case "vmt": return .material
        default: return .image
        }
    }

    private nonisolated static func expand(_ urls: [URL]) -> [URL] {
        var result: [URL] = []
        let fm = FileManager.default
        let supported = ImageImport.extensions.union(["vtf", "vmt"])
        func accept(_ u: URL) -> Bool { supported.contains(u.pathExtension.lowercased()) }
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let e = fm.enumerator(at: url, includingPropertiesForKeys: nil) {
                    for case let f as URL in e where accept(f) { result.append(f) }
                }
            } else if accept(url) {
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
        statusMessage = "Drop .vtf, .vmt or image files here."
    }

    func exportImage(_ item: VTFItem) {
        guard let rgba = item.rgba else { return }
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: imageFormat.fileExtension) {
            panel.allowedContentTypes = [type]
        }
        panel.nameFieldStringValue = item.url.deletingPathExtension().lastPathComponent
            + "." + imageFormat.fileExtension
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try rgba.write(to: url, as: imageFormat)
            statusMessage = "Exported \(url.lastPathComponent)"
        } catch {
            statusMessage = "Export failed: \(error)"
        }
    }

    func exportAllFrames(_ item: VTFItem) {
        guard item.kind == .texture, item.hasMultiple else {
            if let i = items.first(where: { $0.id == item.id }) { exportImage(i) }
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        guard panel.runModal() == .OK, let dir = panel.url else { return }

        let baseName = item.url.deletingPathExtension().lastPathComponent
        var count = 0
        for frame in 0..<item.frameCount {
            for face in 0..<item.faceCount {
                guard let rgba = Self.decodeFrame(url: item.url, frame: frame, face: face) else { continue }
                var suffix = ""
                if item.frameCount > 1 { suffix += String(format: "_f%02d", frame) }
                if item.faceCount > 1 { suffix += String(format: "_face%d", face) }
                let out = dir.appendingPathComponent(baseName + suffix + "." + imageFormat.fileExtension)
                if (try? rgba.write(to: out, as: imageFormat)) != nil { count += 1 }
            }
        }
        statusMessage = "Exported \(count) image(s)"
    }

    func exportVTF(_ item: VTFItem) {
        guard let rgba = item.rgba else { return }
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: "vtf") {
            panel.allowedContentTypes = [type]
        }
        panel.nameFieldStringValue = item.url.deletingPathExtension().lastPathComponent + ".vtf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try VTFEncoder.encode(rgba, options: .init(format: vtfFormat, generateMipmaps: vtfMipmaps))
            try data.write(to: url)
            statusMessage = "Exported \(url.lastPathComponent) (\(vtfFormat.name))"
        } catch {
            statusMessage = "VTF export failed: \(error)"
        }
    }

    func exportAll() {
        let exportable = items.filter { $0.isReady && $0.kind != .image }
        guard !exportable.isEmpty else {
            statusMessage = "Nothing to export."
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        panel.message = "Export all textures as \(imageFormat.displayName)"
        guard panel.runModal() == .OK, let dir = panel.url else { return }

        var count = 0
        for item in exportable {
            guard let rgba = item.rgba else { continue }
            let name = item.url.deletingPathExtension().lastPathComponent + "." + imageFormat.fileExtension
            let out = dir.appendingPathComponent(name)
            if (try? rgba.write(to: out, as: imageFormat)) != nil { count += 1 }
        }
        statusMessage = "Exported \(count) \(imageFormat.displayName) file(s)"
    }

    func showOpenFilesPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { add(urls: panel.urls) }
    }

    func showOpenFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { add(urls: panel.urls) }
    }
}
