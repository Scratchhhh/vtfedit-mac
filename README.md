<div align="center">

<img src="docs/icon.png" width="156" alt="VTFEdit for Mac" />

# VTFEdit for Mac

### Open, preview and export Valve Texture Format (`.vtf`) textures to PNG — natively on macOS.

[![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-black?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-orange?logo=swift&logoColor=white)](https://swift.org)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-ready-success)](#)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)](#)

</div>

---

`.vtf` is the texture format used by Valve's Source engine — CS:GO / CS2 skins, TF2, Garry's Mod, L4D and friends. Every decent VTF tool is **Windows-only**, so Mac users get stuck booting a VM or fighting Wine just to look at a texture.

**VTFEdit for Mac fixes that.** Drag your skins in, see them instantly, and export clean PNGs — one file or a whole folder at a time. No Wine, no VM, no command line required.

<div align="center">

<!-- Replace with your own screenshot — see "Adding screenshots" below -->
<img src="docs/screenshot.png" width="760" alt="VTFEdit for Mac screenshot" />

</div>

## ✨ Features

- 🖼️ **Instant preview** — open a `.vtf` and see the texture immediately, with a transparency checkerboard so alpha is obvious.
- 🔍 **Zoom & pan** — pinch on the trackpad or use the on-screen controls (`−` / `+` / **Fit** / **1:1**) to inspect every pixel.
- 📦 **Batch export** — drop in a whole folder and convert every texture to PNG in one click.
- 🖱️ **Drag & drop** — files, multiple files, or entire folders. Or use the Finder "Open With" menu.
- 🧩 **Broad format coverage** — DXT1/3/5 plus all the common uncompressed layouts, across VTF versions 7.1 → 7.6.
- 🪶 **Zero dependencies** — a pure-Swift VTF decoder. No VTFLib, no DevIL, no native libraries to install.
- 🍎 **Truly native** — SwiftUI app, universal on Apple Silicon and Intel, tiny footprint.

## 📥 Install

### One command — no Xcode required

```bash
curl -fsSL https://raw.githubusercontent.com/Scratchhhh/vtfedit-mac/main/install.sh | bash
```

Downloads the latest release, installs **VTFEdit.app** into your Applications folder, clears the Gatekeeper quarantine, and launches it. Requires **macOS 13 Ventura** or newer (Apple Silicon & Intel).

### Manual download

Grab `VTFEdit-macOS.zip` from the [latest release](https://github.com/Scratchhhh/vtfedit-mac/releases/latest), unzip it, and drag **VTFEdit.app** to Applications. On first launch, right-click the app → **Open** (the build is ad-hoc signed, not notarized).

<details>
<summary>Build from source</summary>

Requires Xcode 15+ (or the Command Line Tools) on macOS 13+.

```bash
git clone https://github.com/Scratchhhh/vtfedit-mac.git
cd vtfedit-mac
./scripts/build_app.sh
open dist/VTFEdit.app
```

</details>

## 🕹️ Usage

| Action | How |
| --- | --- |
| Open file(s) | Toolbar **Open Files**, `⌘O`, or drag a `.vtf` onto the window |
| Open a folder | Toolbar **Open Folder**, `⇧⌘O` (scans recursively for `.vtf`) |
| Export one texture | Select it → **Export PNG…**, or right-click → Export |
| Export everything | Toolbar **Export All**, or `⇧⌘E` → pick a destination folder |
| Zoom | Pinch on the trackpad, or the `−` / `+` / **Fit** / **1:1** controls |
| Inspect | The info bar shows size, format, version, mipmaps, frames and cubemap flag |

Exported files keep the original name with a `.png` extension (`de_dust_skin.vtf` → `de_dust_skin.png`).

## 🧬 Supported formats

**Input:** `.vtf` (Valve Texture Format), versions **7.1 – 7.6**, including the 7.3+ resource directory.
**Output:** `.png` (32-bit RGBA, straight alpha).

| Compressed | Uncompressed |
| --- | --- |
| DXT1 | RGBA8888 · ABGR8888 · ARGB8888 |
| DXT1 (1-bit alpha) | BGRA8888 · BGRX8888 |
| DXT3 | RGB888 · BGR888 |
| DXT5 | RGB565 · BGR565 |
| | I8 · IA88 · A8 · P8 |
| | UV88 · BGRA4444 · BGRA5551 · BGRX5551 |
| | RGBA16161616 / RGBA16161616F (HDR) |

For animated textures and cubemaps, the first frame / face is exported.

## 🛠️ How it works

VTFEdit for Mac is split into two pieces:

- **`VTFKit`** — a dependency-free Swift library that parses the VTF header, walks the mipmap/frame/face layout, and decodes the pixel data (including hand-rolled BC1/BC2/BC3 block decompression) into straight RGBA8. It renders to `CGImage` and writes PNG via `ImageIO`.
- **`VTFEditMac`** — the SwiftUI front-end: file management, preview, zoom and export.

Because `VTFKit` has no platform UI dependencies, it's also reusable on its own.

```swift
import VTFKit

let vtf = try VTFFile(data: Data(contentsOf: url))
let image = try vtf.decode()        // RGBAImage
try image.writePNG(to: outputURL)
```

## 🧑‍💻 Development

```bash
swift build      # build the library + app
swift run        # run the app from the terminal
swift test       # run the VTFKit decoder tests
```

The test suite validates the parser and each decoder against synthetic fixtures; drop a real `.vtf` into `Samples/` and the integration test will exercise the full pipeline on it.

## 🗺️ Roadmap

- [ ] PNG → VTF encoding (create / re-import textures)
- [ ] VMT material preview
- [ ] Per-frame / per-face navigation for animated textures and cubemaps
- [ ] Export presets (TGA, naming templates)

Ideas and PRs welcome.

## 🤝 Contributing

Issues and pull requests are welcome. If you hit a `.vtf` that fails to open, attach the file (or its header) to an issue — odd formats are exactly what makes a decoder better.

## 📄 License

Released under the [MIT License](LICENSE).

`Valve Texture Format` and the Source engine are trademarks of Valve Corporation. This project is an independent, unaffiliated tool for working with the format.
