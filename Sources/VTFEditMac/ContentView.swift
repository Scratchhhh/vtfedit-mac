import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        NavigationSplitView {
            sidebar
                .frame(minWidth: 240)
        } detail: {
            detail
                .frame(minWidth: 420, minHeight: 360)
        }
        .toolbar { toolbarContent }
        .overlay(dropOverlay)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted, perform: handleDrop)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text(model.statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if !model.items.isEmpty {
                    Text("\(model.items.count) item(s)")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }

    private var sidebar: some View {
        List(selection: $model.selection) {
            ForEach(model.items) { item in
                HStack(spacing: 8) {
                    thumbnail(for: item)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let info = item.info {
                            Text("\(info.width)×\(info.height) · \(info.format)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if item.errorText != nil {
                            Text("Failed")
                                .font(.caption)
                                .foregroundStyle(.red)
                        } else {
                            Text("Loading…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .tag(item.id)
                .contextMenu {
                    Button("Export PNG…") { model.exportPNG(item) }
                        .disabled(!item.isLoaded)
                    Button("Remove") { model.remove(item.id) }
                }
            }
        }
        .overlay {
            if model.items.isEmpty {
                ContentUnavailableViewCompat(
                    title: "No textures",
                    systemImage: "photo.on.rectangle.angled",
                    description: "Drop .vtf files or a folder here."
                )
            }
        }
    }

    @ViewBuilder
    private func thumbnail(for item: VTFItem) -> some View {
        if let image = item.image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.none)
                .aspectRatio(contentMode: .fit)
                .frame(width: 32, height: 32)
                .background(CheckerboardView())
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill(.quaternary)
                .frame(width: 32, height: 32)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let item = model.selectedItem {
            VStack(spacing: 0) {
                previewArea(for: item)
                Divider()
                metadataBar(for: item)
            }
        } else {
            ContentUnavailableViewCompat(
                title: "Select a texture",
                systemImage: "photo",
                description: "Pick a file from the list to preview it."
            )
        }
    }

    @ViewBuilder
    private func previewArea(for item: VTFItem) -> some View {
        Group {
            if let image = item.image, let info = item.info {
                ZoomableImageView(
                    image: image,
                    pixelSize: CGSize(width: info.width, height: info.height)
                )
                .id(item.id)
            } else if let error = item.errorText {
                ZStack {
                    CheckerboardView()
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundStyle(.orange)
                        Text(error)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 40)
                    }
                }
            } else {
                ZStack {
                    CheckerboardView()
                    ProgressView()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func metadataBar(for item: VTFItem) -> some View {
        HStack(alignment: .center, spacing: 16) {
            if let info = item.info {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 2) {
                    GridRow {
                        metaLabel("Size"); Text("\(info.width) × \(info.height)")
                        metaLabel("Format"); Text(info.format)
                    }
                    GridRow {
                        metaLabel("Version"); Text(info.version)
                        metaLabel("Mipmaps"); Text("\(info.mipmaps)")
                    }
                    GridRow {
                        metaLabel("Frames"); Text("\(info.frames)")
                        metaLabel("Cubemap"); Text(info.isCubemap ? "Yes" : "No")
                    }
                }
                .font(.callout)
            } else {
                Text(item.name).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.exportPNG(item)
            } label: {
                Label("Export PNG…", systemImage: "square.and.arrow.down")
            }
            .controlSize(.large)
            .disabled(!item.isLoaded)
        }
        .padding(12)
    }

    private func metaLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                model.showOpenFilesPanel()
            } label: {
                Label("Open Files", systemImage: "doc.badge.plus")
            }
            Button {
                model.showOpenFolderPanel()
            } label: {
                Label("Open Folder", systemImage: "folder.badge.plus")
            }
            Button {
                model.exportAll()
            } label: {
                Label("Export All", systemImage: "square.and.arrow.down.on.square")
            }
            .disabled(!model.items.contains { $0.isLoaded })
            Button {
                model.clear()
            } label: {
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
                DispatchQueue.main.async {
                    model.add(urls: [url])
                }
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
                        .resizable()
                        .interpolation(.none)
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
                    Button { scale = clamp(current / 1.25) } label: {
                        Image(systemName: "minus")
                    }
                    Text("\(Int((current * 100).rounded()))%")
                        .font(.callout.monospacedDigit())
                        .frame(minWidth: 50)
                    Button { scale = clamp(current * 1.25) } label: {
                        Image(systemName: "plus")
                    }
                    Divider().frame(height: 16)
                    Button("Fit") { scale = fit }
                    Button("1:1") { scale = 1 }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.quaternary))
            }
        }
        .padding(14)
        .buttonStyle(.borderless)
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
                    let rect = CGRect(x: CGFloat(col) * square,
                                      y: CGFloat(row) * square,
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
            Image(systemName: systemImage)
                .font(.system(size: 42))
                .foregroundStyle(.tertiary)
            Text(title).font(.title3).foregroundStyle(.secondary)
            Text(description)
                .font(.callout)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
