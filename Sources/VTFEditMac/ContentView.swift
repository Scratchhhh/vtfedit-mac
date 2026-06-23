import SwiftUI
import UniformTypeIdentifiers
import VTFKit

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                sidebar.frame(minWidth: 250)
            } detail: {
                detail.frame(minWidth: 440, minHeight: 380)
            }
            .toolbar { toolbarContent }
            .overlay(dropOverlay)
            .onDrop(of: [.fileURL], isTargeted: $dropTargeted, perform: handleDrop)

            Divider()
            statusBar
        }
    }

    private var statusBar: some View {
        HStack {
            Text(model.statusMessage)
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            if !model.items.isEmpty {
                Text("\(model.items.count) item(s)")
                    .font(.callout).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6).background(.bar)
    }

    private var sidebar: some View {
        List(selection: $model.selection) {
            ForEach(model.items) { item in
                HStack(spacing: 8) {
                    thumbnail(for: item)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).lineLimit(1).truncationMode(.middle)
                        Text(subtitle(for: item))
                            .font(.caption)
                            .foregroundStyle(item.errorText != nil ? .red : .secondary)
                    }
                    Spacer()
                }
                .tag(item.id)
                .contextMenu {
                    if item.kind == .image {
                        Button("Export VTF…") { model.exportVTF(item) }.disabled(!item.isReady)
                    } else {
                        Button("Export Image…") { model.exportImage(item) }.disabled(!item.isReady)
                    }
                    Button("Remove") { model.remove(item.id) }
                }
            }
        }
        .overlay {
            if model.items.isEmpty {
                ContentUnavailableViewCompat(
                    title: "Nothing loaded",
                    systemImage: "square.and.arrow.down.on.square",
                    description: "Drop .vtf, .vmt or image files here."
                )
            }
        }
    }

    private func subtitle(for item: VTFItem) -> String {
        if item.errorText != nil { return "Failed" }
        guard let meta = item.meta else { return "Loading…" }
        switch item.kind {
        case .texture: return "\(meta.width)×\(meta.height) · \(meta.format)"
        case .image: return "Image · \(meta.width)×\(meta.height)"
        case .material: return item.material?.shader ?? "Material"
        }
    }

    @ViewBuilder
    private func thumbnail(for item: VTFItem) -> some View {
        if let image = item.image {
            Image(nsImage: image)
                .resizable().interpolation(.none).aspectRatio(contentMode: .fit)
                .frame(width: 32, height: 32)
                .background(CheckerboardView())
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            RoundedRectangle(cornerRadius: 4).fill(.quaternary)
                .frame(width: 32, height: 32)
                .overlay(Image(systemName: icon(for: item.kind)).foregroundStyle(.secondary))
        }
    }

    private func icon(for kind: ItemKind) -> String {
        switch kind {
        case .texture: return "photo"
        case .image: return "photo.badge.plus"
        case .material: return "doc.plaintext"
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let item = model.selectedItem {
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    previewArea(for: item)
                    if item.kind == .texture && item.hasMultiple {
                        navOverlay(for: item).padding(14)
                    }
                }
                if item.kind == .material {
                    Divider()
                    materialFields(for: item).frame(height: 150)
                }
                Divider()
                bottomBar(for: item)
            }
        } else {
            ContentUnavailableViewCompat(
                title: "Select an item",
                systemImage: "photo",
                description: "Pick a file from the list to preview it."
            )
        }
    }

    @ViewBuilder
    private func previewArea(for item: VTFItem) -> some View {
        Group {
            if let image = item.image, let meta = item.meta, meta.width > 0 {
                ZoomableImageView(image: image,
                                  pixelSize: CGSize(width: meta.width, height: meta.height))
                    .id("\(item.id)-\(item.currentFrame)-\(item.currentFace)")
            } else if let error = item.errorText {
                messageView(systemImage: "exclamationmark.triangle", tint: .orange, text: error)
            } else if item.kind == .material {
                messageView(systemImage: "doc.plaintext", tint: .secondary,
                            text: "No texture found for this material.\nShowing its fields below.")
            } else {
                ZStack { CheckerboardView(); ProgressView() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func messageView(systemImage: String, tint: Color, text: String) -> some View {
        ZStack {
            CheckerboardView()
            VStack(spacing: 10) {
                Image(systemName: systemImage).font(.largeTitle).foregroundStyle(tint)
                Text(text).multilineTextAlignment(.center)
                    .foregroundStyle(.secondary).padding(.horizontal, 40)
            }
        }
    }

    private func navOverlay(for item: VTFItem) -> some View {
        HStack(spacing: 8) {
            if item.frameCount > 1 {
                stepper(label: "Frame \(item.currentFrame + 1)/\(item.frameCount)",
                        back: { model.step(frame: -1) }, fwd: { model.step(frame: 1) })
            }
            if item.faceCount > 1 {
                stepper(label: "Face \(item.currentFace + 1)/\(item.faceCount)",
                        back: { model.step(face: -1) }, fwd: { model.step(face: 1) })
            }
        }
        .buttonStyle(.borderless)
    }

    private func stepper(label: String, back: @escaping () -> Void, fwd: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Button(action: back) { Image(systemName: "chevron.left") }
            Text(label).font(.callout.monospacedDigit())
            Button(action: fwd) { Image(systemName: "chevron.right") }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.quaternary))
    }

    private func materialFields(for item: VTFItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                if let shader = item.material?.shader {
                    Text(shader).font(.headline)
                }
                ForEach(Array((item.material?.fields ?? []).enumerated()), id: \.offset) { _, field in
                    HStack(alignment: .top, spacing: 8) {
                        Text(field.key)
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                            .padding(.leading, CGFloat(field.depth) * 14)
                        Text(field.value).font(.callout.monospaced())
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }

    @ViewBuilder
    private func bottomBar(for item: VTFItem) -> some View {
        HStack(spacing: 14) {
            if let meta = item.meta {
                VStack(alignment: .leading, spacing: 1) {
                    if meta.width > 0 {
                        Text("\(meta.width) × \(meta.height) · \(meta.format)").font(.callout)
                    } else {
                        Text(meta.format).font(.callout)
                    }
                    Text(item.resolvedTextureName ?? meta.detail)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if item.kind == .image {
                Picker("", selection: $model.vtfFormat) {
                    ForEach(VTFEncoder.supportedFormats, id: \.self) { f in
                        Text(f.name).tag(f)
                    }
                }
                .labelsHidden().frame(width: 130)
                Toggle("Mipmaps", isOn: $model.vtfMipmaps).toggleStyle(.checkbox)
                Button { model.exportVTF(item) } label: {
                    Label("Export VTF…", systemImage: "square.and.arrow.down")
                }
                .controlSize(.large).disabled(!item.isReady)
            } else {
                if item.kind == .texture && item.hasMultiple {
                    Button { model.exportAllFrames(item) } label: {
                        Label("Export All", systemImage: "square.and.arrow.down.on.square")
                    }
                    .disabled(!item.isReady)
                }
                Button { model.exportImage(item) } label: {
                    Label("Export \(model.imageFormat.displayName)…", systemImage: "square.and.arrow.down")
                }
                .controlSize(.large).disabled(!item.isReady)
            }
        }
        .padding(12)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            Button { model.showOpenFilesPanel() } label: {
                Label("Open Files", systemImage: "doc.badge.plus")
            }
            Button { model.showOpenFolderPanel() } label: {
                Label("Open Folder", systemImage: "folder.badge.plus")
            }
            Picker("Format", selection: $model.imageFormat) {
                ForEach(ImageExportFormat.allCases, id: \.self) { f in
                    Text(f.displayName).tag(f)
                }
            }
            .help("Image export format")
            Button { model.exportAll() } label: {
                Label("Export All", systemImage: "square.and.arrow.down.on.square")
            }
            .disabled(!model.items.contains { $0.isReady && $0.kind != .image })
            Button { model.clear() } label: {
                Label("Clear", systemImage: "trash")
            }
            .disabled(model.items.isEmpty)
        }
    }

    private var dropOverlay: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10]))
            .background(Color.accentColor.opacity(0.08))
            .padding(8)
            .opacity(dropTargeted ? 1 : 0)
            .allowsHitTesting(false)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            handled = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async { model.add(urls: [url]) }
            }
        }
        return handled
    }
}

struct ZoomableImageView: View {
    let image: NSImage
    let pixelSize: CGSize

    @State private var scale: CGFloat = 0
    @GestureState private var pinch: CGFloat = 1

    private let minScale: CGFloat = 0.05
    private let maxScale: CGFloat = 32

    var body: some View {
        GeometryReader { geo in
            let fit = fitScale(in: geo.size)
            let base = scale == 0 ? fit : scale
            let effective = base * pinch
            let dispW = pixelSize.width * effective
            let dispH = pixelSize.height * effective

            ZStack {
                CheckerboardView()
                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: image)
                        .resizable().interpolation(.none)
                        .frame(width: dispW, height: dispH)
                        .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                }
                .gesture(
                    MagnificationGesture()
                        .updating($pinch) { value, state, _ in state = value }
                        .onEnded { value in scale = clamp(base * value) }
                )
                controls(fit: fit, current: base)
            }
            .onAppear { if scale == 0 { scale = fit } }
        }
    }

    private func fitScale(in size: CGSize) -> CGFloat {
        guard pixelSize.width > 0, pixelSize.height > 0,
              size.width > 0, size.height > 0 else { return 1 }
        let inset: CGFloat = 40
        return min((size.width - inset) / pixelSize.width,
                   (size.height - inset) / pixelSize.height)
    }

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, minScale), maxScale)
    }

    @ViewBuilder
    private func controls(fit: CGFloat, current: CGFloat) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                HStack(spacing: 4) {
                    Button { scale = clamp(current / 1.25) } label: { Image(systemName: "minus") }
                    Text("\(Int((current * 100).rounded()))%")
                        .font(.callout.monospacedDigit()).frame(minWidth: 50)
                    Button { scale = clamp(current * 1.25) } label: { Image(systemName: "plus") }
                    Divider().frame(height: 16)
                    Button("Fit") { scale = fit }
                    Button("1:1") { scale = 1 }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.quaternary))
            }
        }
        .padding(14).buttonStyle(.borderless)
    }
}

struct CheckerboardView: View {
    var square: CGFloat = 10
    var body: some View {
        Canvas { context, size in
            let cols = Int(size.width / square) + 1
            let rows = Int(size.height / square) + 1
            for row in 0..<rows {
                for col in 0..<cols {
                    let isDark = (row + col) % 2 == 0
                    let rect = CGRect(x: CGFloat(col) * square, y: CGFloat(row) * square,
                                      width: square, height: square)
                    context.fill(Path(rect),
                                 with: .color(isDark ? Color(white: 0.82) : Color(white: 0.92)))
                }
            }
        }
    }
}

struct ContentUnavailableViewCompat: View {
    let title: String
    let systemImage: String
    let description: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage).font(.system(size: 42)).foregroundStyle(.tertiary)
            Text(title).font(.title3).foregroundStyle(.secondary)
            Text(description).font(.callout).foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }
}
