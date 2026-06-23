#!/usr/bin/env bash
#
# Builds Resources/AppIcon.icns.
#
# Source priority:
#   1. Resources/AppIcon.png  — a square source image; it is composited onto a
#      macOS rounded-rect with a soft shadow.
#   2. Resources/AppIcon.svg  — used as-is (already framed).
#
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -f "Resources/AppIcon.png" ]; then
    SRC="Resources/AppIcon.png"; MODE="frame"
else
    SRC="Resources/AppIcon.svg"; MODE="asis"
fi

ICONSET="$(mktemp -d)/AppIcon.iconset"
OUT="Resources/AppIcon.icns"
mkdir -p "$ICONSET"

RENDERER="$(mktemp).swift"
cat > "$RENDERER" <<'SWIFT'
import AppKit

let src = CommandLine.arguments[1]
let dir = CommandLine.arguments[2]
let mode = CommandLine.arguments[3]

let data = try! Data(contentsOf: URL(fileURLWithPath: src))
guard let image = NSImage(data: data) else { fputs("failed to load source\n", stderr); exit(1) }

let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                              isPlanar: false, colorSpaceName: .deviceRGB,
                              bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high

    let s = CGFloat(px)
    if mode == "frame" {
        let margin = s * 0.075
        let side = s - margin * 2
        let rect = NSRect(x: margin, y: margin, width: side, height: side)
        let radius = side * 0.2237

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
        shadow.shadowBlurRadius = s * 0.03
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        let caster = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSColor.black.setFill()
        caster.fill()
        NSGraphicsContext.restoreGraphicsState()

        let clip = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        clip.addClip()
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    } else {
        image.draw(in: NSRect(x: 0, y: 0, width: s, height: s),
                   from: .zero, operation: .copy, fraction: 1)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in sizes {
    try! render(px).write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
}
SWIFT

echo "==> Source: $SRC (mode: $MODE)"
swift "$RENDERER" "$SRC" "$ICONSET" "$MODE"
echo "==> Building $OUT …"
iconutil -c icns "$ICONSET" -o "$OUT"
rm -f "$RENDERER"
echo "==> Done: $OUT"
